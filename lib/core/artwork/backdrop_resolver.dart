import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../storage/backdrop_cache_store.dart';
import 'backdrop_metadata.dart';

class BackdropLookupResult {
  const BackdropLookupResult({
    this.metadata,
    this.isTransientFailure = false,
  });

  final BackdropMetadata? metadata;
  final bool isTransientFailure;
}

abstract interface class BackdropResolverInterface {
  BackdropMetadata? getCached(String videoId, {String? title});

  Future<BackdropLookupResult> resolve({
    required String videoId,
    required String title,
    String year = '',
    bool? isMovie,
  });

  void close();
}

class NoopBackdropResolver implements BackdropResolverInterface {
  const NoopBackdropResolver();

  @override
  BackdropMetadata? getCached(String videoId, {String? title}) => null;

  @override
  Future<BackdropLookupResult> resolve({
    required String videoId,
    required String title,
    String year = '',
    bool? isMovie,
  }) async => const BackdropLookupResult();

  @override
  void close() {}
}

class _HostTransientException implements Exception {
  const _HostTransientException(this.host, this.cause);
  final String host;
  final Object cause;
}

enum _HeadCheckStatus { ok, invalid, transientFailure }

class CinemetaBackdropResolver implements BackdropResolverInterface {
  CinemetaBackdropResolver({
    BackdropCacheStoreInterface? cacheStore,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 6),
    this.cacheSaveDelay = const Duration(milliseconds: 500),
    DateTime Function()? nowProvider,
  }) : _cacheStore = cacheStore ?? InMemoryBackdropCacheStore(),
       _http = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null,
       _now = nowProvider ?? DateTime.now {
    try {
      _cache.addAll(_cacheStore.loadAll());
    } on Object {
      // Fail open if disk cache cannot be read.
    }
  }

  static const Duration positiveTtl = Duration(days: 30);
  static const Duration negativeTtl = Duration(hours: 24);
  static const int minBackdropBytes = 4096;
  static const int maxHeadRedirectHops = 3;
  static const int circuitFailureThreshold = 3;
  static const Duration circuitOpenDuration = Duration(minutes: 5);

  static final RegExp _parenYearRegex = RegExp(r'\(\s*(?:19|20)\d{2}\s*\)');
  static final RegExp _nonAlnumRegex = RegExp(r'[^a-zA-Z0-9]+');
  static final RegExp _asciiLetterRegex = RegExp(r'[a-zA-Z]');
  static final RegExp _imdbIdRegex = RegExp(r'^tt\d{5,}$');
  static final RegExp _yearDigitsRegex = RegExp(r'(19|20)\d{2}');
  static const List<String> _editionSuffixes = <String>[
    'director s cut',
    'directors cut',
    'extended edition',
    'special edition',
    're release',
    'remastered',
    'extended',
    'unrated',
    'encore',
    'imax',
    '3d',
    'cut',
  ];

  final BackdropCacheStoreInterface _cacheStore;
  final http.Client _http;
  final bool _ownsHttpClient;
  final Duration timeout;
  final Duration cacheSaveDelay;
  final DateTime Function() _now;

  final Map<String, BackdropMetadata> _cache = <String, BackdropMetadata>{};
  final Map<String, Future<BackdropLookupResult>> _inFlight =
      <String, Future<BackdropLookupResult>>{};
  final Map<String, ({int failures, DateTime? openUntil})> _hostCircuits =
      <String, ({int failures, DateTime? openUntil})>{};

  Timer? _saveTimer;
  bool _cacheDirty = false;
  bool _isClosed = false;

  static String normalizeTitle(String raw) {
    final strippedYear = raw.replaceAll(_parenYearRegex, ' ');
    return strippedYear
        .replaceAll(_nonAlnumRegex, ' ')
        .trim()
        .toLowerCase();
  }

  static bool isEligibleEnglishTitle(String normalized) {
    var count = 0;
    for (final _ in _asciiLetterRegex.allMatches(normalized)) {
      count++;
      if (count >= 2) return true;
    }
    return false;
  }

  static String _stripEditionSuffix(String normalized) {
    var current = normalized;
    var changed = true;
    while (changed && current.isNotEmpty) {
      changed = false;
      for (final suffix in _editionSuffixes) {
        final marker = ' $suffix';
        if (current.endsWith(marker)) {
          current = current.substring(0, current.length - marker.length).trim();
          changed = true;
          break;
        }
      }
    }
    return current;
  }

  static int? _extractYear(String raw) {
    final match = _yearDigitsRegex.firstMatch(raw);
    if (match == null) return null;
    return int.tryParse(match.group(0)!);
  }

  static bool _isRetryableStatus(int statusCode) =>
      statusCode == 429 || statusCode >= 500;

  bool _isHostCircuitOpen(String host) {
    final key = host.toLowerCase();
    final state = _hostCircuits[key];
    if (state == null || state.openUntil == null) return false;
    if (_now().isBefore(state.openUntil!)) {
      return true;
    }
    _hostCircuits.remove(key);
    return false;
  }

  void _recordHostFailure(String host) {
    final key = host.toLowerCase();
    final current = _hostCircuits[key];
    final nextFailures = (current?.failures ?? 0) + 1;
    final openUntil = nextFailures >= circuitFailureThreshold
        ? _now().add(circuitOpenDuration)
        : current?.openUntil;
    _hostCircuits[key] = (failures: nextFailures, openUntil: openUntil);
  }

  void _recordHostHealthy(String host) {
    _hostCircuits.remove(host.toLowerCase());
  }

  void _scheduleSaveCache() {
    _cacheDirty = true;
    if (cacheSaveDelay <= Duration.zero) {
      flushCache();
      return;
    }
    _saveTimer?.cancel();
    _saveTimer = Timer(cacheSaveDelay, flushCache);
  }

  void flushCache() {
    _saveTimer?.cancel();
    _saveTimer = null;
    if (!_cacheDirty) return;
    _cacheDirty = false;
    try {
      _cacheStore.saveAll(_cache);
    } on Object {
      // Never break UI playback or rendering on cache write errors.
    }
  }

  @override
  BackdropMetadata? getCached(String videoId, {String? title}) {
    final cleanId = videoId.trim();
    if (cleanId.isEmpty) return null;
    final entry = _cache[cleanId];
    if (entry == null) return null;

    if (title != null && title.trim().isNotEmpty) {
      final normalized = normalizeTitle(title);
      if (isEligibleEnglishTitle(normalized) &&
          entry.queryTitle != normalized) {
        return null;
      }
    }

    if (entry.hasBackdrop ||
        entry.description.isNotEmpty ||
        entry.genres.isNotEmpty) {
      return entry;
    }
    return null;
  }

  @override
  Future<BackdropLookupResult> resolve({
    required String videoId,
    required String title,
    String year = '',
    bool? isMovie,
  }) {
    final cleanId = videoId.trim();
    final normalized = normalizeTitle(title);
    if (_isClosed || cleanId.isEmpty || !isEligibleEnglishTitle(normalized)) {
      return Future<BackdropLookupResult>.value(const BackdropLookupResult());
    }

    final nowMs = _now().millisecondsSinceEpoch;
    final cached = _cache[cleanId];
    if (cached != null && cached.queryTitle == normalized) {
      final ageMs = nowMs - cached.fetchedAtMs;
      if (cached.hasBackdrop &&
          ageMs >= 0 &&
          ageMs < positiveTtl.inMilliseconds) {
        return Future<BackdropLookupResult>.value(
          BackdropLookupResult(metadata: cached),
        );
      }
      if (!cached.hasBackdrop &&
          ageMs >= 0 &&
          ageMs < negativeTtl.inMilliseconds) {
        final usable =
            (cached.description.isNotEmpty || cached.genres.isNotEmpty)
            ? cached
            : null;
        return Future<BackdropLookupResult>.value(
          BackdropLookupResult(metadata: usable),
        );
      }
    }

    if (_isHostCircuitOpen('v3-cinemeta.strem.io')) {
      return Future<BackdropLookupResult>.value(
        BackdropLookupResult(
          metadata: getCached(cleanId, title: title),
          isTransientFailure: true,
        ),
      );
    }

    final flightKey = '$cleanId|$normalized|${year.trim()}|$isMovie';
    final existing = _inFlight[flightKey];
    if (existing != null) {
      return existing;
    }

    final future = _resolveInternal(
      videoId: cleanId,
      normalizedTitle: normalized,
      year: year,
      isMovie: isMovie,
      nowMs: nowMs,
    );
    _inFlight[flightKey] = future;
    return future.whenComplete(() {
      _inFlight.remove(flightKey);
    });
  }

  Future<http.Response> _safeGet(Uri uri) async {
    final host = uri.host.toLowerCase();
    if (_isHostCircuitOpen(host)) {
      throw _HostTransientException(host, 'Circuit open');
    }
    try {
      final response = await _http.get(uri).timeout(timeout);
      if (_isRetryableStatus(response.statusCode)) {
        _recordHostFailure(host);
        throw _HostTransientException(host, 'HTTP ${response.statusCode}');
      }
      _recordHostHealthy(host);
      return response;
    } on _HostTransientException {
      rethrow;
    } on Object catch (exc) {
      _recordHostFailure(host);
      throw _HostTransientException(host, exc);
    }
  }

  Future<BackdropLookupResult> _resolveInternal({
    required String videoId,
    required String normalizedTitle,
    required String year,
    required bool? isMovie,
    required int nowMs,
  }) async {
    final strippedTitle = _stripEditionSuffix(normalizedTitle);
    final queries = <String>[
      normalizedTitle,
      if (strippedTitle.isNotEmpty &&
          strippedTitle != normalizedTitle &&
          isEligibleEnglishTitle(strippedTitle))
        strippedTitle,
    ];
    final types = isMovie == true
        ? const <String>['movie']
        : isMovie == false
        ? const <String>['series']
        : const <String>['movie', 'series'];
    final targetYear = _extractYear(year);

    try {
      ({String type, String imdbId, String fallbackBg})? matched;

      for (final query in queries) {
        for (final type in types) {
          final found = await _searchCinemeta(
            type: type,
            query: query,
            normalizedTitle: normalizedTitle,
            strippedTitle: strippedTitle,
            targetYear: targetYear,
          );
          if (_isClosed) return const BackdropLookupResult();
          if (found != null) {
            matched = found;
            break;
          }
        }
        if (matched != null) break;
      }

      if (matched == null) {
        _cache[videoId] = BackdropMetadata(
          videoId: videoId,
          queryTitle: normalizedTitle,
          fetchedAtMs: nowMs,
        );
        _scheduleSaveCache();
        return const BackdropLookupResult();
      }

      final metaDetails = await _fetchMeta(matched.type, matched.imdbId);
      if (_isClosed) return const BackdropLookupResult();

      final candidates = <String>[
        if (isAllowedBackdropUrl(metaDetails.background))
          metaDetails.background,
        if (isAllowedBackdropUrl(matched.fallbackBg) &&
            matched.fallbackBg != metaDetails.background)
          matched.fallbackBg,
      ];

      var verifiedBackdropUrl = '';
      var hadHeadTransientFailure = false;
      for (final candidate in candidates) {
        final status = await _verifyBackdropHead(Uri.parse(candidate));
        if (_isClosed) return const BackdropLookupResult();
        if (status == _HeadCheckStatus.ok) {
          verifiedBackdropUrl = candidate;
          break;
        }
        if (status == _HeadCheckStatus.transientFailure) {
          hadHeadTransientFailure = true;
        }
      }

      final result = BackdropMetadata(
        videoId: videoId,
        queryTitle: normalizedTitle,
        imdbId: matched.imdbId,
        backdropUrl: verifiedBackdropUrl,
        description: metaDetails.description,
        genres: metaDetails.genres,
        fetchedAtMs: nowMs,
      );
      final hasPartialMeta =
          result.description.isNotEmpty || result.genres.isNotEmpty;

      // Avoid caching a 24h backdrop miss when an image CDN suffered a transient failure.
      if (hadHeadTransientFailure && verifiedBackdropUrl.isEmpty) {
        return BackdropLookupResult(
          metadata: hasPartialMeta ? result : getCached(videoId),
          isTransientFailure: true,
        );
      }

      _cache[videoId] = result;
      _scheduleSaveCache();
      return BackdropLookupResult(
        metadata: (result.hasBackdrop || hasPartialMeta) ? result : null,
      );
    } on _HostTransientException {
      if (_isClosed) return const BackdropLookupResult();
      final cached = _cache[videoId];
      final usableCached =
          (cached != null &&
              cached.queryTitle == normalizedTitle &&
              (cached.hasBackdrop ||
                  cached.description.isNotEmpty ||
                  cached.genres.isNotEmpty))
          ? cached
          : null;
      return BackdropLookupResult(
        metadata: usableCached,
        isTransientFailure: true,
      );
    } on Object {
      if (_isClosed) return const BackdropLookupResult();
      return BackdropLookupResult(
        metadata: getCached(videoId, title: normalizedTitle),
        isTransientFailure: true,
      );
    }
  }

  Future<({String type, String imdbId, String fallbackBg})?> _searchCinemeta({
    required String type,
    required String query,
    required String normalizedTitle,
    required String strippedTitle,
    required int? targetYear,
  }) async {
    final uri = Uri.parse(
      'https://v3-cinemeta.strem.io/catalog/$type/top/search=${Uri.encodeComponent(query)}.json',
    );
    final response = await _safeGet(uri);
    if (response.statusCode != 200) {
      return null;
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
    } on FormatException {
      return null;
    }
    if (decoded is! Map) return null;
    final metas = decoded['metas'];
    if (metas is! List) return null;

    var bestScore = -1;
    ({String type, String imdbId, String fallbackBg})? best;

    final limit = metas.length < 10 ? metas.length : 10;
    for (var i = 0; i < limit; i++) {
      final entry = metas[i];
      if (entry is! Map) continue;
      final imdbId = (entry['id'] ?? '').toString().trim();
      if (!_imdbIdRegex.hasMatch(imdbId)) continue;

      final candidateName = normalizeTitle((entry['name'] ?? '').toString());
      if (candidateName.isEmpty) continue;

      int score;
      if (candidateName == normalizedTitle) {
        score = 100;
      } else if (strippedTitle.isNotEmpty && candidateName == strippedTitle) {
        score = 90;
      } else {
        continue;
      }

      if (targetYear != null) {
        final candidateYear = _extractYear(
          (entry['releaseInfo'] ?? entry['year'] ?? '').toString(),
        );
        if (candidateYear != null) {
          final diff = (candidateYear - targetYear).abs();
          if (diff > 2) continue;
          if (diff == 0) {
            score += 40;
          } else if (diff == 1) {
            score += 25;
          }
        }
      }

      // Strictly greater preserves Cinemeta popularity order on ties.
      if (score > bestScore) {
        bestScore = score;
        final rawBg = (entry['background'] ?? '').toString().trim();
        best = (
          type: type,
          imdbId: imdbId,
          fallbackBg: isAllowedBackdropUrl(rawBg) ? rawBg : '',
        );
      }
    }
    return best;
  }

  Future<({String background, String description, List<String> genres})>
  _fetchMeta(String type, String imdbId) async {
    final uri = Uri.parse(
      'https://v3-cinemeta.strem.io/meta/$type/$imdbId.json',
    );
    final response = await _safeGet(uri);
    if (response.statusCode != 200) {
      return (background: '', description: '', genres: const <String>[]);
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
    } on FormatException {
      return (background: '', description: '', genres: const <String>[]);
    }
    if (decoded is! Map) {
      return (background: '', description: '', genres: const <String>[]);
    }
    final meta = decoded['meta'];
    if (meta is! Map) {
      return (background: '', description: '', genres: const <String>[]);
    }
    final bg = (meta['background'] ?? '').toString().trim();
    final desc = capBackdropDescription((meta['description'] ?? '').toString());
    final rawGenres = meta['genres'];
    final genres = <String>[];
    if (rawGenres is List) {
      for (final g in rawGenres) {
        final cleaned = (g ?? '').toString().trim();
        if (cleaned.isNotEmpty) {
          genres.add(cleaned);
          if (genres.length >= 3) break;
        }
      }
    }
    return (
      background: isAllowedBackdropUrl(bg) ? bg : '',
      description: desc,
      genres: List<String>.unmodifiable(genres),
    );
  }

  Future<_HeadCheckStatus> _verifyBackdropHead(Uri initialUri) async {
    var currentUri = initialUri;
    for (var hop = 0; hop <= maxHeadRedirectHops; hop++) {
      final host = currentUri.host.toLowerCase();
      if (!isAllowedBackdropUrl(currentUri.toString())) {
        return _HeadCheckStatus.invalid;
      }
      if (_isHostCircuitOpen(host)) {
        return _HeadCheckStatus.transientFailure;
      }

      final http.Response response;
      try {
        final request = http.Request('HEAD', currentUri)
          ..followRedirects = false;
        final streamed = await _http.send(request).timeout(timeout);
        response = await http.Response.fromStream(streamed).timeout(timeout);
      } on Object {
        _recordHostFailure(host);
        return _HeadCheckStatus.transientFailure;
      }

      final status = response.statusCode;
      if (_isRetryableStatus(status)) {
        _recordHostFailure(host);
        return _HeadCheckStatus.transientFailure;
      }
      _recordHostHealthy(host);

      if (status == 301 ||
          status == 302 ||
          status == 303 ||
          status == 307 ||
          status == 308) {
        final location = response.headers['location']?.trim() ?? '';
        if (location.isEmpty || hop == maxHeadRedirectHops) {
          return _HeadCheckStatus.invalid;
        }
        final Uri nextUri;
        try {
          nextUri = currentUri.resolve(location);
        } on FormatException {
          return _HeadCheckStatus.invalid;
        }
        if (!isAllowedBackdropUrl(nextUri.toString())) {
          return _HeadCheckStatus.invalid;
        }
        currentUri = nextUri;
        continue;
      }

      if (status != 200) {
        return _HeadCheckStatus.invalid;
      }
      final contentType = (response.headers['content-type'] ?? '')
          .trim()
          .toLowerCase();
      if (!contentType.startsWith('image/')) {
        return _HeadCheckStatus.invalid;
      }
      final rawLength = response.headers['content-length'];
      if (rawLength != null && rawLength.trim().isNotEmpty) {
        final bytes = int.tryParse(rawLength.trim());
        if (bytes != null && bytes < minBackdropBytes) {
          return _HeadCheckStatus.invalid;
        }
      }
      return _HeadCheckStatus.ok;
    }
    return _HeadCheckStatus.invalid;
  }

  @override
  void close() {
    _isClosed = true;
    flushCache();
    if (_ownsHttpClient) {
      _http.close();
    }
  }
}
