import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../artwork/backdrop_metadata.dart';
import 'file_permissions.dart';

abstract interface class BackdropCacheStoreInterface {
  Map<String, BackdropMetadata> loadAll();
  void saveAll(Map<String, BackdropMetadata> entries);
}

String defaultArtworkCacheFilePath() {
  final home = Platform.environment['HOME'] ?? Directory.current.path;
  return p.join(home, '.config', 'delfan-linux', 'artwork_cache.json');
}

class FileBackdropCacheStore implements BackdropCacheStoreInterface {
  FileBackdropCacheStore({
    String? filePath,
    this.maxPersistedEntries = defaultMaxPersistedEntries,
    this.maxFileBytes = defaultMaxFileBytes,
  }) : filePath = filePath ?? defaultArtworkCacheFilePath();

  static const int schemaVersion = 1;
  static const int defaultMaxPersistedEntries = 500;
  static const int defaultMaxFileBytes = 2 * 1024 * 1024;

  final String filePath;
  final int maxPersistedEntries;
  final int maxFileBytes;
  bool _dirSecured = false;

  @override
  Map<String, BackdropMetadata> loadAll() {
    final file = File(filePath);
    if (!file.existsSync()) {
      return <String, BackdropMetadata>{};
    }
    try {
      if (file.lengthSync() > maxFileBytes) {
        return <String, BackdropMetadata>{};
      }
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map || decoded['version'] != schemaVersion) {
        return <String, BackdropMetadata>{};
      }
      final rawEntries = decoded['entries'];
      if (rawEntries is! Map) {
        return <String, BackdropMetadata>{};
      }
      final result = <String, BackdropMetadata>{};
      for (final entry in rawEntries.entries) {
        final key = entry.key.toString().trim();
        final value = entry.value;
        if (key.isEmpty || value is! Map) continue;
        final meta = BackdropMetadata.fromJson(
          Map<String, dynamic>.from(value),
        );
        if (meta.videoId.isEmpty) continue;
        result[key] = meta;
      }
      if (result.length > maxPersistedEntries) {
        final sorted = result.entries.toList()
          ..sort((a, b) => b.value.fetchedAtMs.compareTo(a.value.fetchedAtMs));
        return Map<String, BackdropMetadata>.fromEntries(
          sorted.take(maxPersistedEntries),
        );
      }
      return result;
    } on Object {
      // Fail open on corrupt or unreadable cache so startup never crashes.
      return <String, BackdropMetadata>{};
    }
  }

  @override
  void saveAll(Map<String, BackdropMetadata> entries) {
    final cleaned = <MapEntry<String, BackdropMetadata>>[];
    for (final entry in entries.entries) {
      final key = entry.key.trim();
      final meta = entry.value;
      if (key.isEmpty || meta.videoId.trim().isEmpty) continue;
      cleaned.add(
        MapEntry<String, BackdropMetadata>(
          key,
          meta.copyWith(
            description: capBackdropDescription(meta.description),
          ),
        ),
      );
    }
    cleaned.sort((a, b) => b.value.fetchedAtMs.compareTo(a.value.fetchedAtMs));
    final kept = cleaned.take(maxPersistedEntries).toList();

    String encode(List<MapEntry<String, BackdropMetadata>> list) {
      final serialized = <String, dynamic>{
        for (final entry in list) entry.key: entry.value.toJson(),
      };
      final payload = <String, dynamic>{
        'version': schemaVersion,
        'entries': serialized,
      };
      return '${jsonEncode(payload)}\n';
    }

    var encoded = encode(kept);
    while (kept.isNotEmpty && utf8.encode(encoded).length > maxFileBytes) {
      kept.removeLast();
      encoded = encode(kept);
    }

    writeAtomicPrivateFile(
      File(filePath),
      encoded,
      isDirSecured: () => _dirSecured,
      markDirSecured: () => _dirSecured = true,
      tmpPrefix: '.artwork_cache.',
    );
  }
}

class InMemoryBackdropCacheStore implements BackdropCacheStoreInterface {
  InMemoryBackdropCacheStore([Map<String, BackdropMetadata>? initial])
    : _entries = Map<String, BackdropMetadata>.from(
        initial ?? const <String, BackdropMetadata>{},
      );

  Map<String, BackdropMetadata> _entries;

  @override
  Map<String, BackdropMetadata> loadAll() =>
      Map<String, BackdropMetadata>.from(_entries);

  @override
  void saveAll(Map<String, BackdropMetadata> entries) {
    _entries = Map<String, BackdropMetadata>.from(entries);
  }
}
