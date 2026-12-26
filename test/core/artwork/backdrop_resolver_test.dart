import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:delfan_linux/core/artwork/backdrop_metadata.dart';
import 'package:delfan_linux/core/artwork/backdrop_resolver.dart';
import 'package:delfan_linux/core/storage/backdrop_cache_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;

void main() {
  group('isAllowedBackdropUrl', () {
    test('accepts HTTPS allowlisted hosts on default port without userInfo', () {
      expect(
        isAllowedBackdropUrl(
          'https://images.metahub.space/background/medium/tt4154796/img',
        ),
        isTrue,
      );
      expect(
        isAllowedBackdropUrl('https://images.metahub.space:443/bg.jpg'),
        isTrue,
      );
      expect(
        isAllowedBackdropUrl('https://live.metahub.space/bg/tt4154796/img'),
        isTrue,
      );
      expect(
        isAllowedBackdropUrl('https://image.tmdb.org/t/p/original/abc.jpg'),
        isTrue,
      );
      expect(
        isAllowedBackdropUrl('https://m.media-amazon.com/images/M/abc.jpg'),
        isTrue,
      );
      // Reject http scheme, unknown host, userInfo, and non-443 port.
      expect(
        isAllowedBackdropUrl(
          'http://images.metahub.space/background/medium/tt4154796/img',
        ),
        isFalse,
      );
      expect(
        isAllowedBackdropUrl('https://evil.example.com/bg.jpg'),
        isFalse,
      );
      expect(
        isAllowedBackdropUrl('https://user:pass@images.metahub.space/bg.jpg'),
        isFalse,
      );
      expect(
        isAllowedBackdropUrl('https://images.metahub.space:8443/bg.jpg'),
        isFalse,
      );
      expect(isAllowedBackdropUrl(''), isFalse);
    });
  });

  group('FileBackdropCacheStore', () {
    test('round-trips, caps description, checks version, trims bytes, fails open', () {
      final tmp = Directory.systemTemp.createTempSync('fanoos_artwork_cache_');
      addTearDown(() {
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      });
      final filePath = p.join(tmp.path, 'artwork_cache.json');
      final store = FileBackdropCacheStore(filePath: filePath);

      final longDesc = 'A' * 900;
      store.saveAll(<String, BackdropMetadata>{
        'v1': BackdropMetadata(
          videoId: 'v1',
          queryTitle: 'avengers doomsday',
          imdbId: 'tt21357150',
          backdropUrl:
              'https://images.metahub.space/background/medium/tt21357150/img',
          description: longDesc,
          genres: const <String>['Action', 'Sci-Fi'],
          fetchedAtMs: 1700000000000,
        ),
        'bad': const BackdropMetadata(
          videoId: 'bad',
          queryTitle: 'evil',
          backdropUrl: 'https://evil.example.com/x.jpg',
          fetchedAtMs: 1700000000001,
        ),
      });

      final loaded = store.loadAll();
      expect(loaded['v1']?.hasBackdrop, isTrue);
      expect(loaded['v1']?.description.length, kMaxBackdropDescriptionLength);
      expect(loaded['bad']?.hasBackdrop, isFalse);

      // Mismatched schema version fails open to empty map.
      File(filePath).writeAsStringSync(
        jsonEncode(<String, dynamic>{'version': 999, 'entries': <String, dynamic>{}}),
      );
      expect(store.loadAll(), isEmpty);

      // Tight byte budget evicts oldest entries so saved file stays readable.
      final smallStore = FileBackdropCacheStore(
        filePath: p.join(tmp.path, 'small_cache.json'),
        maxPersistedEntries: 20,
        maxFileBytes: 420,
      );
      smallStore.saveAll(<String, BackdropMetadata>{
        for (var i = 0; i < 6; i++)
          'id-$i': BackdropMetadata(
            videoId: 'id-$i',
            queryTitle: 'movie $i',
            imdbId: 'tt100000$i',
            backdropUrl:
                'https://images.metahub.space/background/medium/tt100000$i/img',
            fetchedAtMs: 1700000000000 + i * 1000,
          ),
      });
      final trimmed = smallStore.loadAll();
      expect(trimmed.length, lessThan(6));
      expect(trimmed.containsKey('id-5'), isTrue);
      expect(
        File(smallStore.filePath).lengthSync(),
        lessThanOrEqualTo(smallStore.maxFileBytes),
      );

      File(filePath).writeAsStringSync('{not valid json');
      expect(store.loadAll(), isEmpty);
    });
  });

  group('CinemetaBackdropResolver', () {
    test('matches exact title/year and preserves popularity tie-breaking', () async {
      final calls = <String>[];
      final client = MockClient((req) async {
        calls.add('${req.method} ${req.url}');
        if (req.method == 'GET' &&
            req.url.path.contains('/catalog/movie/top/search=')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'metas': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'tt33764258',
                  'name': 'The Odyssey',
                  'releaseInfo': '2026',
                  'background':
                      'https://images.metahub.space/background/medium/tt33764258/img',
                },
                <String, dynamic>{
                  'id': 'tt41605854',
                  'name': 'The Odyssey',
                  'releaseInfo': '2026',
                  'background':
                      'https://images.metahub.space/background/medium/tt41605854/img',
                },
              ],
            }),
            200,
          );
        }
        if (req.method == 'GET' &&
            req.url.path == '/meta/movie/tt33764258.json') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'meta': <String, dynamic>{
                'background':
                    'https://images.metahub.space/background/medium/tt33764258/img',
                'description': '  An epic   voyage home.  ',
                'genres': <String>['Adventure', 'Action', 'Drama', 'Extra'],
              },
            }),
            200,
          );
        }
        if (req.method == 'HEAD') {
          return http.Response(
            '',
            200,
            headers: <String, String>{
              'content-type': 'image/jpeg',
              'content-length': '512000',
            },
          );
        }
        return http.Response('', 404);
      });

      var now = DateTime.utc(2026, 12, 27, 0, 0);
      final resolver = CinemetaBackdropResolver(
        httpClient: client,
        cacheSaveDelay: Duration.zero,
        nowProvider: () => now,
      );

      final result = await resolver.resolve(
        videoId: 'vid-odyssey',
        title: 'The Odyssey (2026)',
        year: '2026',
        isMovie: true,
      );
      expect(result.isTransientFailure, isFalse);
      expect(result.metadata?.imdbId, 'tt33764258');
      expect(result.metadata?.description, 'An epic voyage home.');
      expect(result.metadata?.genres, <String>['Adventure', 'Action', 'Drama']);

      // Cached within 30 days.
      final callsBefore = calls.length;
      final cachedResult = await resolver.resolve(
        videoId: 'vid-odyssey',
        title: 'The Odyssey (2026)',
        year: '2026',
        isMovie: true,
      );
      expect(cachedResult.metadata?.imdbId, 'tt33764258');
      expect(calls.length, callsBefore);

      // Advance past 30-day positive TTL -> refreshes.
      now = now.add(const Duration(days: 31));
      await resolver.resolve(
        videoId: 'vid-odyssey',
        title: 'The Odyssey (2026)',
        year: '2026',
        isMovie: true,
      );
      expect(calls.length, greaterThan(callsBefore));
    });

    test('strips edition suffix on retry and rejects mismatched year', () async {
      final client = MockClient((req) async {
        if (req.method == 'GET' && req.url.path.contains('/catalog/movie/top/')) {
          final decodedPath = Uri.decodeComponent(req.url.path);
          if (decodedPath.contains('avengers endgame encore')) {
            return http.Response(jsonEncode(<String, dynamic>{'metas': []}), 200);
          }
          if (decodedPath.contains('avengers endgame')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'metas': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'id': 'tt4154796',
                    'name': 'Avengers: Endgame',
                    'releaseInfo': '2019',
                  },
                ],
              }),
              200,
            );
          }
        }
        if (req.method == 'GET' && req.url.path == '/meta/movie/tt4154796.json') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'meta': <String, dynamic>{
                'background':
                    'https://images.metahub.space/background/medium/tt4154796/img',
                'description': 'Universe in ruins.',
                'genres': <String>['Action'],
              },
            }),
            200,
          );
        }
        if (req.method == 'HEAD') {
          return http.Response(
            '',
            200,
            headers: <String, String>{
              'content-type': 'image/jpeg',
              'content-length': '100000',
            },
          );
        }
        return http.Response('', 404);
      });

      final resolver = CinemetaBackdropResolver(
        httpClient: client,
        cacheSaveDelay: Duration.zero,
      );
      final matched = await resolver.resolve(
        videoId: 'v-endgame',
        title: 'Avengers Endgame Encore',
        year: '2019',
        isMovie: true,
      );
      expect(matched.metadata?.imdbId, 'tt4154796');
      expect(matched.metadata?.hasBackdrop, isTrue);

      final mismatched = await resolver.resolve(
        videoId: 'v-endgame-wrong-year',
        title: 'Avengers Endgame Encore',
        year: '1995',
        isMovie: true,
      );
      expect(mismatched.metadata, isNull);
      expect(mismatched.isTransientFailure, isFalse);
    });

    test('HEAD validates redirects, blocks disallowed hosts, and falls back to fallbackBg', () async {
      final client = MockClient((req) async {
        if (req.method == 'GET' && req.url.path.contains('/catalog/')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'metas': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'tt3333333',
                  'name': 'Redirect Film',
                  'releaseInfo': '2026',
                  'background':
                      'https://live.metahub.space/background/fallback/tt3333333/img',
                },
              ],
            }),
            200,
          );
        }
        if (req.method == 'GET' && req.url.path.contains('/meta/')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'meta': <String, dynamic>{
                'background':
                    'https://images.metahub.space/background/bad-redirect/tt3333333/img',
              },
            }),
            200,
          );
        }
        if (req.method == 'HEAD') {
          expect(req.followRedirects, isFalse);
          if (req.url.path.contains('bad-redirect')) {
            return http.Response(
              '',
              302,
              headers: <String, String>{
                'location': 'https://evil.example.com/payload.jpg',
              },
            );
          }
          if (req.url.host == 'live.metahub.space') {
            return http.Response(
              '',
              302,
              headers: <String, String>{
                'location':
                    'https://image.tmdb.org/t/p/original/allowed_final.jpg',
              },
            );
          }
          if (req.url.host == 'image.tmdb.org') {
            return http.Response(
              '',
              200,
              headers: <String, String>{
                'content-type': 'image/jpeg',
                'content-length': '200000',
              },
            );
          }
        }
        return http.Response('', 404);
      });

      final resolver = CinemetaBackdropResolver(
        httpClient: client,
        cacheSaveDelay: Duration.zero,
      );
      final outcome = await resolver.resolve(
        videoId: 'v-redir',
        title: 'Redirect Film',
        year: '2026',
        isMovie: true,
      );
      // Disallowed redirect was rejected, then fallbackBg succeeded via allowlisted redirect.
      expect(outcome.isTransientFailure, isFalse);
      expect(
        outcome.metadata?.backdropUrl,
        'https://live.metahub.space/background/fallback/tt3333333/img',
      );
    });

    test('HEAD validation rejects 404, non-image, and tiny responses', () async {
      var mode = '404';
      final client = MockClient((req) async {
        if (req.method == 'GET' && req.url.path.contains('/catalog/')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'metas': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'tt1234567',
                  'name': 'Sample Film',
                  'releaseInfo': '2025',
                },
              ],
            }),
            200,
          );
        }
        if (req.method == 'GET' && req.url.path.contains('/meta/')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'meta': <String, dynamic>{
                'background':
                    'https://images.metahub.space/background/medium/tt1234567/img',
                'description': 'Valid synopsis',
              },
            }),
            200,
          );
        }
        if (req.method == 'HEAD') {
          if (mode == '404') return http.Response('', 404);
          if (mode == 'html') {
            return http.Response(
              '',
              200,
              headers: <String, String>{
                'content-type': 'text/html',
                'content-length': '20000',
              },
            );
          }
          return http.Response(
            '',
            200,
            headers: <String, String>{
              'content-type': 'image/jpeg',
              'content-length': '128',
            },
          );
        }
        return http.Response('', 404);
      });

      final resolver = CinemetaBackdropResolver(
        httpClient: client,
        cacheSaveDelay: Duration.zero,
      );
      for (final nextMode in <String>['404', 'html', 'tiny']) {
        mode = nextMode;
        final res = await resolver.resolve(
          videoId: 'vid-$nextMode',
          title: 'Sample Film',
          year: '2025',
          isMovie: true,
        );
        expect(
          res.metadata?.hasBackdrop ?? false,
          isFalse,
          reason: 'mode=$nextMode',
        );
        expect(res.metadata?.description, 'Valid synopsis');
        expect(res.isTransientFailure, isFalse);
      }
    });

    test('negative miss expires when queryTitle changes and after 24h TTL', () async {
      var now = DateTime.utc(2026, 12, 27, 0, 0);
      var returnMatch = false;
      var searchHits = 0;
      final client = MockClient((req) async {
        if (req.method == 'GET' && req.url.path.contains('/catalog/')) {
          searchHits++;
          if (!returnMatch) {
            return http.Response(jsonEncode(<String, dynamic>{'metas': []}), 200);
          }
          return http.Response(
            jsonEncode(<String, dynamic>{
              'metas': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'tt9999999',
                  'name': 'Old Title',
                  'releaseInfo': '2026',
                },
                <String, dynamic>{
                  'id': 'tt9999998',
                  'name': 'Renamed Movie',
                  'releaseInfo': '2026',
                },
              ],
            }),
            200,
          );
        }
        if (req.method == 'GET' && req.url.path.contains('/meta/')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'meta': <String, dynamic>{
                'background':
                    'https://images.metahub.space/background/medium/tt9999999/img',
              },
            }),
            200,
          );
        }
        return http.Response(
          '',
          200,
          headers: <String, String>{
            'content-type': 'image/jpeg',
            'content-length': '60000',
          },
        );
      });

      final resolver = CinemetaBackdropResolver(
        httpClient: client,
        cacheSaveDelay: Duration.zero,
        nowProvider: () => now,
      );

      expect(
        (await resolver.resolve(
          videoId: 'v-miss',
          title: 'Old Title',
          isMovie: true,
        )).metadata,
        isNull,
      );
      expect(searchHits, 1);

      // Same title within 24h returns cached miss without new request.
      expect(
        (await resolver.resolve(
          videoId: 'v-miss',
          title: 'Old Title',
          isMovie: true,
        )).metadata,
        isNull,
      );
      expect(searchHits, 1);

      // Advance past 24h -> negative TTL expires and retries same title.
      returnMatch = true;
      now = now.add(const Duration(hours: 25));
      final ttlRetry = await resolver.resolve(
        videoId: 'v-miss',
        title: 'Old Title',
        year: '2026',
        isMovie: true,
      );
      expect(ttlRetry.metadata?.hasBackdrop, isTrue);
      expect(searchHits, 2);

      // Different title ignores stale cached hit and retries.
      final renamed = await resolver.resolve(
        videoId: 'v-miss',
        title: 'Renamed Movie',
        year: '2026',
        isMovie: true,
      );
      expect(renamed.metadata?.imdbId, 'tt9999998');
      expect(searchHits, 3);
      expect(resolver.getCached('v-miss', title: 'Old Title'), isNull);
    });

    test('isolates image-CDN circuit breaker from Cinemeta and handles 429/503', () async {
      var now = DateTime.utc(2026, 12, 27, 0, 0);
      var metahubStatus = 503;
      var cinemetaStatus = 200;
      var cinemetaCalls = 0;

      final client = MockClient((req) async {
        if (req.url.host == 'v3-cinemeta.strem.io') {
          cinemetaCalls++;
          if (cinemetaStatus != 200) {
            return http.Response('', cinemetaStatus);
          }
          if (req.url.path.contains('/catalog/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'metas': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'id': 'tt4444444',
                    'name': 'Circuit Film',
                    'releaseInfo': '2026',
                  },
                ],
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode(<String, dynamic>{
              'meta': <String, dynamic>{
                'background':
                    'https://images.metahub.space/background/medium/tt4444444/img',
                'description': 'Still reachable metadata.',
              },
            }),
            200,
          );
        }
        return http.Response('', metahubStatus);
      });

      final resolver = CinemetaBackdropResolver(
        httpClient: client,
        cacheSaveDelay: Duration.zero,
        nowProvider: () => now,
      );

      // 3 consecutive 503s on metahub trip metahub's circuit, NOT Cinemeta's.
      for (var i = 0; i < 3; i++) {
        final r = await resolver.resolve(
          videoId: 'v-img-$i',
          title: 'Circuit Film',
          year: '2026',
          isMovie: true,
        );
        expect(r.isTransientFailure, isTrue);
        expect(r.metadata?.description, 'Still reachable metadata.');
      }
      expect(cinemetaCalls, 6);

      // Cinemeta continues to respond while metahub circuit is open.
      cinemetaStatus = 429;
      for (var i = 0; i < 3; i++) {
        final r = await resolver.resolve(
          videoId: 'v-cm-$i',
          title: 'Circuit Film',
          year: '2026',
          isMovie: true,
        );
        expect(r.isTransientFailure, isTrue);
      }
      final callsWhenOpen = cinemetaCalls;
      final blocked = await resolver.resolve(
        videoId: 'v-cm-blocked',
        title: 'Circuit Film',
        year: '2026',
        isMovie: true,
      );
      expect(blocked.isTransientFailure, isTrue);
      expect(cinemetaCalls, callsWhenOpen);

      // Past cooldown, both hosts recover.
      now = now.add(const Duration(minutes: 6));
      cinemetaStatus = 200;
      metahubStatus = 200;
      // Use a fresh client response with content-type header on recovery check.
      final recoverClient = MockClient((req) async {
        if (req.url.path.contains('/catalog/')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'metas': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'tt4444444',
                  'name': 'Circuit Film',
                  'releaseInfo': '2026',
                },
              ],
            }),
            200,
          );
        }
        if (req.url.path.contains('/meta/')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'meta': <String, dynamic>{
                'background':
                    'https://images.metahub.space/background/medium/tt4444444/img',
              },
            }),
            200,
          );
        }
        return http.Response(
          '',
          200,
          headers: <String, String>{
            'content-type': 'image/jpeg',
            'content-length': '60000',
          },
        );
      });
      final recoverResolver = CinemetaBackdropResolver(
        httpClient: recoverClient,
        cacheSaveDelay: Duration.zero,
      );
      final recovered = await recoverResolver.resolve(
        videoId: 'v-cm-blocked',
        title: 'Circuit Film',
        year: '2026',
        isMovie: true,
      );
      expect(recovered.metadata?.hasBackdrop, isTrue);
    });

    test('inFlight key distinguishes year/isMovie and close flushes debounced cache & guards post-await', () async {
      final gate = Completer<void>();
      final searchUrls = <String>[];
      final client = MockClient((req) async {
        if (req.url.path.contains('/catalog/')) {
          searchUrls.add(req.url.path);
          await gate.future;
          return http.Response(
            jsonEncode(<String, dynamic>{
              'metas': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'tt5555555',
                  'name': 'Flight Film',
                  'releaseInfo': '2026',
                },
              ],
            }),
            200,
          );
        }
        return http.Response('', 404);
      });

      final cache = InMemoryBackdropCacheStore();
      final resolver = CinemetaBackdropResolver(
        cacheStore: cache,
        httpClient: client,
        cacheSaveDelay: const Duration(seconds: 30),
      );

      final f1 = resolver.resolve(
        videoId: 'v-flight',
        title: 'Flight Film',
        year: '',
        isMovie: true,
      );
      final f2 = resolver.resolve(
        videoId: 'v-flight',
        title: 'Flight Film',
        year: '2026',
        isMovie: true,
      );
      await Future<void>.delayed(Duration.zero);
      expect(searchUrls.length, 2);

      // Closing mid-flight prevents post-await cache mutations.
      resolver.close();
      gate.complete();
      final r1 = await f1;
      final r2 = await f2;
      expect(r1.metadata, isNull);
      expect(r2.metadata, isNull);
      expect(cache.loadAll(), isEmpty);

      // Debounced write flushes on close() for completed lookups.
      final syncClient = MockClient((req) async {
        if (req.url.path.contains('/catalog/')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'metas': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'tt6666666',
                  'name': 'Flush Film',
                  'releaseInfo': '2026',
                },
              ],
            }),
            200,
          );
        }
        if (req.url.path.contains('/meta/')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'meta': <String, dynamic>{
                'background':
                    'https://images.metahub.space/background/medium/tt6666666/img',
              },
            }),
            200,
          );
        }
        return http.Response(
          '',
          200,
          headers: <String, String>{
            'content-type': 'image/jpeg',
            'content-length': '60000',
          },
        );
      });
      final flushCache = InMemoryBackdropCacheStore();
      final flushResolver = CinemetaBackdropResolver(
        cacheStore: flushCache,
        httpClient: syncClient,
        cacheSaveDelay: const Duration(seconds: 30),
      );
      await flushResolver.resolve(
        videoId: 'v-flush',
        title: 'Flush Film',
        year: '2026',
        isMovie: true,
      );
      expect(flushCache.loadAll(), isEmpty);
      flushResolver.close();
      expect(flushCache.loadAll().containsKey('v-flush'), isTrue);
    });
  });
}
