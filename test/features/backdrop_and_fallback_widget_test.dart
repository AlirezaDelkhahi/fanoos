import 'package:delfan_linux/app.dart';
import 'package:delfan_linux/core/api/models/account_info.dart';
import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/api/models/media_item.dart';
import 'package:delfan_linux/core/api/models/vitrin_data.dart';
import 'package:delfan_linux/core/artwork/backdrop_metadata.dart';
import 'package:delfan_linux/core/artwork/backdrop_resolver.dart';
import 'package:delfan_linux/core/storage/config_store_interface.dart';
import 'package:delfan_linux/core/storage/history_store_interface.dart';
import 'package:delfan_linux/features/shell/app_state_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'details_selection_test.dart';

class _FakeBackdropResolver implements BackdropResolverInterface {
  _FakeBackdropResolver(
    this._entries, {
    this.transientIds = const <String>{},
  });

  final Map<String, BackdropMetadata> _entries;
  final Set<String> transientIds;
  final List<String> resolvedIds = <String>[];

  @override
  BackdropMetadata? getCached(String videoId, {String? title}) =>
      _entries[videoId.trim()];

  @override
  Future<BackdropLookupResult> resolve({
    required String videoId,
    required String title,
    String year = '',
    bool? isMovie,
  }) async {
    final cleanId = videoId.trim();
    resolvedIds.add(cleanId);
    if (transientIds.contains(cleanId)) {
      return const BackdropLookupResult(isTransientFailure: true);
    }
    return BackdropLookupResult(metadata: _entries[cleanId]);
  }

  @override
  void close() {}
}

class _BackdropTestApi extends StubApi {
  _BackdropTestApi({List<MediaItem>? vige})
    : _vige = vige ??
          const <MediaItem>[
            MediaItem(
              videoId: 'hd-1',
              title: 'Avengers: Endgame',
              year: '2019',
              imdb: '8.4',
              thumbnailUrl: 'https://example.invalid/poster-hd.jpg',
              isMovie: true,
            ),
            MediaItem(
              videoId: 'fb-1',
              title: 'Local Drama',
              year: '2026',
              imdb: '7.5',
              thumbnailUrl: 'https://example.invalid/poster-fb.jpg',
              isMovie: true,
            ),
          ],
      super(
        initialSession: const UserSession(
          loggedIn: true,
          userName: '09120000000',
          name: 'Test',
          steteAccount: 'T',
          tosal: '1406/01/01',
        ),
      );

  final List<MediaItem> _vige;

  @override
  Future<VitrinData> getVitrin() async {
    return VitrinData(vige: _vige);
  }

  @override
  Future<VideoDetails> getDetails(String videoId) async {
    return VideoDetails(
      videoId: videoId,
      title: videoId == 'hd-1' ? 'Avengers: Endgame' : 'Local Drama',
      isMovie: true,
      cdn: const CdnRewriteParts(),
      year: videoId == 'hd-1' ? '2019' : '2026',
      imdb: videoId == 'hd-1' ? '8.4' : '7.5',
      thumbnailUrl: 'https://example.invalid/poster-$videoId.jpg',
      movieLinks: const <MediaLink>[
        MediaLink(
          id: 'l1',
          name: '1080p',
          link: 'https://cdn.example.invalid/m.mp4',
          btnPlayOnline: 'TFF',
        ),
      ],
    );
  }
}

Future<AppStateController> _pumpApp(
  WidgetTester tester, {
  required Size size,
  required Map<String, BackdropMetadata> backdrops,
  List<MediaItem>? vige,
  String uiLocale = 'en',
  List<WatchProgressEntry> continueWatching = const <WatchProgressEntry>[],
  String? initialWarning,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final history = InMemoryHistoryStore();
  for (final e in continueWatching) {
    history.saveProgress(e);
  }
  final controller = AppStateController(
    api: _BackdropTestApi(vige: vige),
    configStore: InMemoryConfigStore()
      ..current = DelfanConfig(
        androidId: 'test-android-id',
        uiLocale: uiLocale,
        titleLanguage: uiLocale,
      ),
    historyStore: history,
    externalPlayer: StubExternalPlayer(),
    backdropResolver: _FakeBackdropResolver(backdrops),
    supportsExternalPlayers: false,
    initialWarning: initialWarning,
  );
  addTearDown(controller.dispose);
  await controller.initialize();

  await tester.pumpWidget(
    ChangeNotifierProvider<AppStateController>.value(
      value: controller,
      child: const DelfanApp(enableNativePlayerEngine: false),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return controller;
}

void main() {
  const hdEntry = BackdropMetadata(
    videoId: 'hd-1',
    queryTitle: 'avengers endgame',
    imdbId: 'tt4154796',
    backdropUrl:
        'https://images.metahub.space/background/medium/tt4154796/img',
    description: 'The Avengers assemble one final time to reverse the snap.',
    genres: <String>['Action', 'Adventure', 'Sci-Fi'],
    fetchedAtMs: 1700000000000,
  );

  testWidgets(
    'Hero renders HD backdrop, genres, and synopsis when resolved, and fallback poster otherwise',
    (tester) async {
      await _pumpApp(
        tester,
        size: const Size(1280, 900),
        backdrops: <String, BackdropMetadata>{'hd-1': hdEntry},
      );

      expect(find.byKey(const ValueKey('hero_hd_backdrop_hd-1')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('hero_fallback_poster_hd-1')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('hero_genres_hd-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('hero_synopsis_hd-1')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('hero_slide_1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(
        find.byKey(const ValueKey('hero_fallback_poster_fb-1')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('hero_hd_backdrop_fb-1')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Compact 360x740 hero with 5 slides, genres, synopsis, fallback poster, and banner has zero overflow',
    (tester) async {
      final fiveSlides = <MediaItem>[
        for (var i = 0; i < 5; i++)
          MediaItem(
            videoId: 's-$i',
            title: 'Spotlight Title Number $i',
            year: '2026',
            imdb: '8.$i',
            thumbnailUrl: 'https://example.invalid/p-$i.jpg',
            isMovie: true,
          ),
      ];
      await _pumpApp(
        tester,
        size: const Size(360, 740),
        vige: fiveSlides,
        initialWarning: 'Status banner active',
        backdrops: const <String, BackdropMetadata>{
          's-0': BackdropMetadata(
            videoId: 's-0',
            queryTitle: 'spotlight title number 0',
            description: 'A long synopsis text displayed in compact hero mode.',
            genres: <String>['Action', 'Sci-Fi', 'Thriller'],
          ),
        },
      );

      expect(
        find.byKey(const ValueKey('hero_fallback_poster_s-0')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('hero_genres_s-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('hero_synopsis_s-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('hero_slide_4')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'RTL (fa) hero sets LTR direction for English synopsis and CW pill renders mixed FA/EN cleanly',
    (tester) async {
      final now = DateTime.utc(2026, 12, 27);
      await _pumpApp(
        tester,
        size: const Size(1280, 900),
        uiLocale: 'fa',
        backdrops: <String, BackdropMetadata>{'hd-1': hdEntry},
        continueWatching: <WatchProgressEntry>[
          WatchProgressEntry(
            mediaId: 'fb-series',
            title: 'آیریس',
            posterUrl: 'https://example.invalid/cw-fb.jpg',
            isMovie: false,
            linkId: 'ep1',
            qualityLabel: '720p',
            seasonTitle: 'فصل 1 زیرنویس',
            positionSeconds: 600,
            durationSeconds: 3000,
            updatedAt: now,
          ),
        ],
      );

      final synopsis = tester.widget<Text>(
        find.byKey(const ValueKey('hero_synopsis_hd-1')),
      );
      expect(synopsis.textDirection, TextDirection.ltr);

      final seasonText = tester.widget<Text>(
        find.byKey(const ValueKey('cw_pill_season_fb-series')),
      );
      final progressText = tester.widget<Text>(
        find.byKey(const ValueKey('cw_pill_progress_fb-series')),
      );
      expect(seasonText.textDirection, TextDirection.rtl);
      expect(progressText.data, '40 دقیقه مانده');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Continue Watching separates season and remaining-time bidi pills in EN and swaps HD/fallback art',
    (tester) async {
      final now = DateTime.utc(2026, 12, 27);
      await _pumpApp(
        tester,
        size: const Size(1280, 900),
        backdrops: <String, BackdropMetadata>{'hd-1': hdEntry},
        continueWatching: <WatchProgressEntry>[
          WatchProgressEntry(
            mediaId: 'hd-1',
            title: 'Avengers: Endgame',
            posterUrl: 'https://example.invalid/cw-hd.jpg',
            isMovie: true,
            linkId: 'l1',
            qualityLabel: '1080p',
            positionSeconds: 1200,
            durationSeconds: 3600,
            updatedAt: now,
          ),
          WatchProgressEntry(
            mediaId: 'fb-series',
            title: 'آیریس',
            posterUrl: 'https://example.invalid/cw-fb.jpg',
            isMovie: false,
            linkId: 'ep1',
            qualityLabel: '720p',
            seasonTitle: 'فصل 1 زیرنویس',
            positionSeconds: 600,
            durationSeconds: 3000,
            updatedAt: now.subtract(const Duration(minutes: 5)),
          ),
        ],
      );

      expect(find.byKey(const ValueKey('cw_hd_backdrop_hd-1')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('cw_fallback_poster_hd-1')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('cw_fallback_poster_fb-series')),
        findsOneWidget,
      );

      final seasonText = tester.widget<Text>(
        find.byKey(const ValueKey('cw_pill_season_fb-series')),
      );
      final progressText = tester.widget<Text>(
        find.byKey(const ValueKey('cw_pill_progress_fb-series')),
      );
      expect(seasonText.data, 'فصل 1 زیرنویس');
      expect(progressText.data, '40m left');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Details renders HD backdrop when resolved and omits it when unresolved',
    (tester) async {
      final controller = await _pumpApp(
        tester,
        size: const Size(1280, 900),
        backdrops: <String, BackdropMetadata>{'hd-1': hdEntry},
      );

      await controller.openDetails('hd-1');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.byKey(const ValueKey('details_hd_backdrop_hd-1')),
        findsOneWidget,
      );

      await controller.openDetails('fb-1');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.byKey(const ValueKey('details_hd_backdrop_fb-1')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'AppStateController retries backdrop lookup after transient failure',
    () async {
      final transientIds = <String>{'hd-1'};
      final resolver = _FakeBackdropResolver(
        <String, BackdropMetadata>{'hd-1': hdEntry},
        transientIds: transientIds,
      );
      final controller = AppStateController(
        api: _BackdropTestApi(),
        configStore: InMemoryConfigStore()
          ..current = const DelfanConfig(
            androidId: 'test-android-id',
            uiLocale: 'en',
            titleLanguage: 'en',
          ),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
        backdropResolver: resolver,
        supportsExternalPlayers: false,
      );
      addTearDown(controller.dispose);

      await controller.initialize();
      await Future<void>.delayed(Duration.zero);
      expect(resolver.resolvedIds.where((id) => id == 'hd-1').length, 1);

      // Recovery: transient error clears, opening Details retries cleanly!
      transientIds.clear();
      await controller.openDetails('hd-1');
      await Future<void>.delayed(Duration.zero);
      expect(resolver.resolvedIds.where((id) => id == 'hd-1').length, 2);
    },
  );
}
