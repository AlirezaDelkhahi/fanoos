import 'package:delfan_linux/app.dart';
import 'package:delfan_linux/core/api/delfan_exceptions.dart';
import 'package:delfan_linux/core/api/models/account_info.dart';
import 'package:delfan_linux/core/api/models/filter_options.dart';
import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/api/models/media_item.dart';
import 'package:delfan_linux/core/api/models/search_query.dart';
import 'package:delfan_linux/core/api/models/vitrin_data.dart';
import 'package:delfan_linux/core/l10n/app_strings.dart';
import 'package:delfan_linux/core/storage/config_store_interface.dart';
import 'package:delfan_linux/features/settings/settings_screen.dart';
import 'package:delfan_linux/features/shell/app_state_controller.dart';
import 'package:delfan_linux/features/shell/widgets/media_poster_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'details_selection_test.dart';

class VitrinStubApi extends StubApi {
  VitrinStubApi()
    : super(
        initialSession: const UserSession(
          loggedIn: true,
          userName: '09120000000',
          name: 'Test User',
          steteAccount: 'T',
          tosal: '1406/01/01',
        ),
      );

  SearchQuery? lastSearchQuery;
  final List<String> requestedDetails = <String>[];
  final List<String> requestedCollections = <String>[];

  @override
  Future<VitrinData> getVitrin() async {
    return const VitrinData(
      genres: [
        GenreOption(id: '7', name: 'Sci-Fi'),
      ],
      vige: [
        MediaItem(
          videoId: '100',
          title: 'Featured Cinema',
          year: '2026',
          imdb: '8.7',
        ),
      ],
      collections: [
        CollectionItem(id: 'col-1', title: 'Sci-Fi Classics'),
      ],
    );
  }

  @override
  Future<MediaPage> getCollectionMovies(
    String collectionId, {
    int page = 1,
  }) async {
    requestedCollections.add(collectionId);
    return const MediaPage(
      items: [
        MediaItem(
          videoId: '300',
          title: 'Collection Film',
          year: '2020',
          imdb: '8.2',
        ),
      ],
      isEnd: true,
    );
  }

  @override
  Future<MediaPage> search(SearchQuery query) async {
    lastSearchQuery = query;
    return const MediaPage(
      items: [
        MediaItem(
          videoId: '200',
          title: 'Sci-Fi Result',
          year: '2026',
          imdb: '8.5',
        ),
      ],
      isEnd: true,
    );
  }

  @override
  Future<VideoDetails> getDetails(String videoId) async {
    requestedDetails.add(videoId);
    return VideoDetails(
      videoId: videoId,
      title: 'Featured Cinema',
      isMovie: true,
      cdn: const CdnRewriteParts(),
      movieLinks: const [
        MediaLink(
          id: 'l100',
          name: '1080p',
          link: 'https://cdn.test/100.mp4',
          btnPlayOnline: 'TFF',
        ),
      ],
    );
  }
}

void main() {
  testWidgets(
    'switches live between Persian RTL and English LTR, opens Collection via collection_show, preserves Search input across filter toggles, and validates custom player via interface',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final api = VitrinStubApi();
      final controller = AppStateController(
        api: api,
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );
      await controller.initialize();

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateController>.value(
          value: controller,
          child: const DelfanApp(enableNativePlayerEngine: false),
        ),
      );
      await tester.pumpAndSettle();

      // Default locale is Persian ('fa') -> RTL
      expect(controller.isPersian, isTrue);
      expect(find.text('Featured Cinema'), findsWidgets);

      // Scroll Home vertical ListView so Collections section is visible
      await tester.drag(find.byType(ListView).first, const Offset(0, -350));
      await tester.pumpAndSettle();

      // Tapping Home collection opens CollectionScreen via collection_show (NOT openDetails)
      final colFinder = find.byKey(const ValueKey('home_collection_col-1'));
      await tester.tap(colFinder);
      await tester.pumpAndSettle();
      expect(api.requestedCollections, ['col-1']);
      expect(api.requestedDetails, isEmpty);
      expect(find.byKey(const ValueKey('collection_back_btn')), findsOneWidget);
      expect(find.text('Collection Film'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('collection_back_btn')));
      await tester.pumpAndSettle();
      expect(controller.activeCollection, isNull);

      // Scroll Home back up before tapping card and genre chip
      await tester.drag(find.byType(ListView).first, const Offset(0, 350));
      await tester.pumpAndSettle();

      // Open Details via card tap, verify Offstage details works and Back closes it
      final cardFinder = find.byKey(const ValueKey('card_open_100'));
      await tester.ensureVisible(cardFinder);
      await tester.tap(cardFinder);
      await tester.pumpAndSettle();
      expect(controller.activeDetails?.videoId, '100');
      expect(find.byKey(const ValueKey('details_back_btn')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('details_back_btn')));
      await tester.pumpAndSettle();
      expect(controller.activeDetails, isNull);

      // Tap Home genre chip -> sends genre_id '7' (not 'Sci-Fi') to filter_search
      final chipFinder = find.byKey(const ValueKey('home_genre_chip_7'));
      await tester.ensureVisible(chipFinder);
      await tester.tap(chipFinder);
      await tester.pumpAndSettle();
      expect(controller.currentSection, AppSection.search);
      expect(api.lastSearchQuery?.genre, '7');
      expect(find.text('Sci-Fi Result'), findsWidgets);

      // Typing in Search input is preserved when toggling filters before submitting
      final searchField = find.byKey(const ValueKey('search_input_field'));
      await tester.enterText(searchField, 'Inception');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('search_exact_chip')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(searchField).controller?.text,
        'Inception',
      );

      // External TopBar quick search syncs into Search input
      final topSearch = find.byKey(const ValueKey('topbar_quick_search'));
      await tester.enterText(topSearch, 'Matrix');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(searchField).controller?.text,
        'Matrix',
      );

      // Click TopBar locale switch button to flip to English ('en') -> LTR
      await tester.tap(find.byKey(const ValueKey('topbar_locale_switch_btn')));
      await tester.pumpAndSettle();
      expect(controller.isPersian, isFalse);

      // Navigate to Settings via desktop top-bar gear button and verify no account UI is shown and custom executable validation works
      await tester.tap(find.byKey(const ValueKey('desktop_settings_btn')));
      await tester.pumpAndSettle();

      expect(controller.currentSection, AppSection.settings);
      expect(find.text('Optional VIP Account'), findsNothing);
      expect(find.byKey(const ValueKey('topbar_account_btn')), findsNothing);
      expect(find.text('Preferences & Player'), findsOneWidget);
      final settingsScrollable = find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.textContaining('••••••••cdef'),
        300,
        scrollable: settingsScrollable,
      );
      expect(find.textContaining('••••••••cdef'), findsOneWidget);

      controller.setDefaultPlayer('custom');
      await tester.pumpAndSettle();
      final customField = find.byKey(
        const ValueKey('settings_custom_player_field'),
      );
      await tester.ensureVisible(customField);
      await tester.enterText(customField, '/stub/bin/celluloid');
      await tester.pumpAndSettle();
      expect(
        find.text(const AppStrings('en').customPlayerFound),
        findsOneWidget,
      );
    },
  );

  testWidgets('Concept E desktop top bar fits 760..1120px in FA/EN and opens Search filters, tablet 680px clears floating dock', (
    WidgetTester tester,
  ) async {
    final api = VitrinStubApi();
    final cfgStore = InMemoryConfigStore();
    final controller = AppStateController(
      api: api,
      configStore: cfgStore,
      historyStore: InMemoryHistoryStore(),
      externalPlayer: StubExternalPlayer(),
    );
    await controller.initialize();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateController>.value(
        value: controller,
        child: const DelfanApp(),
      ),
    );
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final width in const [760.0, 840.0, 900.0, 980.0, 1120.0]) {
      tester.view.physicalSize = Size(width, 760);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'FA width=$width');
      expect(find.byKey(const ValueKey('desktop_top_nav_pill')), findsOneWidget);
    }

    // Open SearchScreen directly via the top-bar Filters tune button.
    await tester.tap(find.byKey(const ValueKey('topbar_open_search_filters_btn')));
    await tester.pumpAndSettle();
    expect(controller.currentSection, AppSection.search);

    // Switch to EN and re-verify widths.
    await tester.tap(find.byKey(const ValueKey('topbar_locale_switch_btn')));
    await tester.pumpAndSettle();
    for (final width in const [760.0, 840.0, 900.0, 980.0, 1120.0]) {
      tester.view.physicalSize = Size(width, 760);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'EN width=$width');
    }

    // Tablet 680px uses compact floating bottom nav with bottom clearance.
    tester.view.physicalSize = const Size(680, 800);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mobile_bottom_nav')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home hero hides promo homeMsg URLs, switches slides, and quick-plays', (
    tester,
  ) async {
    final api = _HeroSpotlightStubApi();
    final cfg = InMemoryConfigStore()
      ..current = const DelfanConfig(androidId: 'id123456', uiLocale: 'en');
    final controller = AppStateController(
      api: api,
      configStore: cfg,
      historyStore: InMemoryHistoryStore(),
      externalPlayer: StubExternalPlayer(),
    );
    await controller.initialize();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateController>.value(
        value: controller,
        child: const DelfanApp(enableNativePlayerEngine: false),
      ),
    );
    await tester.pumpAndSettle();

    // Server promo homeMsg must never appear in the hero banner.
    expect(find.textContaining('zaya.io'), findsNothing);
    expect(find.text('Spotlight One'), findsWidgets);

    // Switching hero slide indicator updates the featured title.
    await tester.tap(find.byKey(const ValueKey('hero_slide_1')));
    await tester.pumpAndSettle();
    expect(find.text('Spotlight Two'), findsWidgets);

    // State preservation: opening Details and returning keeps slide index 1!
    await tester.tap(find.byKey(const ValueKey('home_hero_details_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('details_back_btn')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('details_back_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Spotlight Two'), findsWidgets);

    // Active error banner on Home pushes content down cleanly while preserving hero slide index 1!
    await controller.openDetails('hero-error');
    await tester.pumpAndSettle();
    expect(find.textContaining('Banner check error'), findsOneWidget);
    expect(find.text('Spotlight Two'), findsWidgets);
    expect(tester.takeException(), isNull);
    controller.clearMessages();
    await tester.pumpAndSettle();
    expect(find.text('Spotlight Two'), findsWidgets);

    // Primary Play pill triggers quickPlayFromHome for the active spotlight item.
    await tester.tap(find.byKey(const ValueKey('home_hero_play_btn')));
    await tester.pumpAndSettle();
    expect(api.requestedDetails, contains('hero-2'));
    expect(controller.activePlayback, isNotNull);
  });

  testWidgets('quickPlayFromHome handles VIP/disabled links and MediaPosterCard avoids Android 48dp collision', (
    tester,
  ) async {
    final api = _HeroSpotlightStubApi();
    final cfg = InMemoryConfigStore()
      ..current = const DelfanConfig(androidId: 'id123456', uiLocale: 'en');
    final controller = AppStateController(
      api: api,
      configStore: cfg,
      historyStore: InMemoryHistoryStore(),
      externalPlayer: StubExternalPlayer(),
    );
    await controller.initialize();
    addTearDown(controller.dispose);

    // Disabled link falls back to Details with message and does not start playback.
    await controller.quickPlayFromHome('hero-disabled');
    expect(controller.activeDetails?.videoId, 'hero-disabled');
    expect(controller.activePlayback, isNull);
    expect(controller.statusMessage, isNotNull);

    // Empty videoId is ignored safely.
    controller.clearMessages();
    await controller.quickPlayFromHome('   ');
    expect(controller.statusMessage, isNull);

    // Compact 132px card on TargetPlatform.android keeps buttons inside 28x28 circles without overlap.
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark().copyWith(platform: TargetPlatform.android),
        home: Scaffold(
          body: SizedBox(
            width: 132,
            height: 196,
            child: MediaPosterCard(
              item: const MediaItem(
                videoId: 'm-android',
                title: 'Long Cinema Title Here',
                year: '2026',
                imdb: '10.0',
              ),
              width: 132,
              isFavorite: false,
              isSaved: true,
              onTap: () {},
              onToggleFavorite: () {},
              onToggleSaved: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final favSize = tester.getSize(find.byKey(const ValueKey('card_fav_m-android')));
    final saveSize = tester.getSize(find.byKey(const ValueKey('card_save_m-android')));
    expect(favSize.width, 28);
    expect(favSize.height, 28);
    expect(saveSize.width, 28);
    expect(saveSize.height, 28);
    expect(tester.takeException(), isNull);
  });
}

class _HeroSpotlightStubApi extends VitrinStubApi {
  @override
  Future<VideoDetails> getDetails(String videoId) async {
    requestedDetails.add(videoId);
    if (videoId == 'hero-error') {
      throw const DelfanApiException('Banner check error');
    }
    if (videoId == 'hero-disabled') {
      return VideoDetails(
        videoId: videoId,
        title: 'Disabled Film',
        isMovie: true,
        cdn: const CdnRewriteParts(),
        movieLinks: const [
          MediaLink(
            id: 'ldis',
            name: '1080p',
            link: 'https://cdn.test/dis.mp4',
            btnPlayOnline: 'FFF',
          ),
        ],
      );
    }
    return super.getDetails(videoId);
  }

  @override
  Future<VitrinData> getVitrin() async {
    return const VitrinData(
      homeMsg: 'https://zaya.io/delfan',
      vige: [
        MediaItem(
          videoId: 'hero-1',
          title: 'Spotlight One',
          year: '2026',
          imdb: '8.7',
          isMovie: true,
        ),
        MediaItem(
          videoId: 'hero-2',
          title: 'Spotlight Two',
          year: '2025',
          imdb: '8.4',
          isMovie: true,
        ),
      ],
    );
  }
}
