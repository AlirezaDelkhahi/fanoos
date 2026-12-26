const Set<String> kAllowedBackdropHosts = <String>{
  'images.metahub.space',
  'live.metahub.space',
  'image.tmdb.org',
  'm.media-amazon.com',
};

const int kMaxBackdropDescriptionLength = 600;

final RegExp _backdropWhitespaceRegex = RegExp(r'\s+');

String capBackdropDescription(String raw) {
  final collapsed = raw.replaceAll(_backdropWhitespaceRegex, ' ').trim();
  if (collapsed.length <= kMaxBackdropDescriptionLength) {
    return collapsed;
  }
  return collapsed.substring(0, kMaxBackdropDescriptionLength).trimRight();
}

bool isAllowedBackdropUrl(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return false;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.scheme.toLowerCase() != 'https') {
    return false;
  }
  if (uri.userInfo.isNotEmpty) {
    return false;
  }
  if (uri.hasPort && uri.port != 443) {
    return false;
  }
  final host = uri.host.toLowerCase();
  return kAllowedBackdropHosts.contains(host);
}

class BackdropMetadata {
  const BackdropMetadata({
    required this.videoId,
    required this.queryTitle,
    this.imdbId = '',
    this.backdropUrl = '',
    this.description = '',
    this.genres = const <String>[],
    this.fetchedAtMs = 0,
  });

  final String videoId;
  final String queryTitle;
  final String imdbId;
  final String backdropUrl;
  final String description;
  final List<String> genres;
  final int fetchedAtMs;

  bool get hasBackdrop => backdropUrl.isNotEmpty;

  BackdropMetadata copyWith({
    String? videoId,
    String? queryTitle,
    String? imdbId,
    String? backdropUrl,
    String? description,
    List<String>? genres,
    int? fetchedAtMs,
  }) {
    return BackdropMetadata(
      videoId: videoId ?? this.videoId,
      queryTitle: queryTitle ?? this.queryTitle,
      imdbId: imdbId ?? this.imdbId,
      backdropUrl: backdropUrl ?? this.backdropUrl,
      description: description ?? this.description,
      genres: genres ?? this.genres,
      fetchedAtMs: fetchedAtMs ?? this.fetchedAtMs,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'video_id': videoId,
      'query_title': queryTitle,
      'imdb_id': imdbId,
      'backdrop_url': isAllowedBackdropUrl(backdropUrl) ? backdropUrl : '',
      'description': capBackdropDescription(description),
      'genres': genres,
      'fetched_at_ms': fetchedAtMs,
    };
  }

  factory BackdropMetadata.fromJson(Map<String, dynamic> json) {
    final videoId = (json['video_id'] ?? '').toString().trim();
    final queryTitle = (json['query_title'] ?? '').toString().trim();
    final imdbId = (json['imdb_id'] ?? '').toString().trim();
    final rawUrl = (json['backdrop_url'] ?? '').toString().trim();
    final backdropUrl = isAllowedBackdropUrl(rawUrl) ? rawUrl : '';
    final description = capBackdropDescription(
      (json['description'] ?? '').toString(),
    );
    final rawGenres = json['genres'];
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
    final rawTs = json['fetched_at_ms'];
    final fetchedAtMs = rawTs is int
        ? rawTs
        : (rawTs is num
              ? rawTs.toInt()
              : int.tryParse((rawTs ?? '').toString()) ?? 0);

    return BackdropMetadata(
      videoId: videoId,
      queryTitle: queryTitle,
      imdbId: imdbId,
      backdropUrl: backdropUrl,
      description: description,
      genres: List<String>.unmodifiable(genres),
      fetchedAtMs: fetchedAtMs,
    );
  }
}
