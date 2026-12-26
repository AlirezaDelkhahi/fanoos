import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api/models/filter_options.dart';
import '../../core/api/models/media_item.dart';
import '../../core/api/models/search_query.dart';
import '../../core/l10n/bidi_text.dart';
import '../../core/l10n/catalog_labels.dart';
import '../../core/storage/history_store_interface.dart';
import '../../core/theme/delfan_theme.dart';
import '../../core/theme/obsidian_glass.dart';
import '../shell/app_state_controller.dart';
import '../shell/widgets/media_poster_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    final strings = controller.strings;
    final vitrin = controller.vitrin;

    if (controller.isBootstrapping && vitrin == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (vitrin == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 48,
                color: DelfanColors.textMuted,
              ),
              const SizedBox(height: 12),
              Text(
                controller.errorMessage ?? strings.noResults,
                textAlign: TextAlign.center,
                style: const TextStyle(color: DelfanColors.textSecondary),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: controller.initialize,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(strings.retry),
              ),
            ],
          ),
        ),
      );
    }

    final heroPool = <MediaItem>[
      ...vitrin.vige,
      ...vitrin.newMovies,
      ...vitrin.updatedSerie,
    ];
    final seenHeroIds = <String>{};
    final heroItems = <MediaItem>[];
    for (final item in heroPool) {
      final id = item.videoId.trim();
      if (id.isEmpty) continue;
      if (seenHeroIds.add(id)) {
        heroItems.add(item);
        if (heroItems.length >= 5) break;
      }
    }

    final size = MediaQuery.sizeOf(context);
    final isCompact = size.width < 600;
    final isCompactShell = size.width < kCompactShellBreakpoint;
    final hasAnyBanner =
        (controller.hasVisibleUpdateBanner &&
            controller.latestReleaseInfo != null) ||
        controller.isVpnBlocked ||
        controller.errorMessage != null ||
        controller.statusMessage != null;
    final hPad = isCompact ? 16.0 : 28.0;
    final sectionGap = isCompact ? 14.0 : 26.0;

    Widget padded(Widget child) => Padding(
      padding: EdgeInsets.symmetric(horizontal: hPad),
      child: child,
    );

    return ListView(
      padding: EdgeInsets.only(
        bottom: (isCompact ? 16 : 32) + floatingBottomNavPadding(context),
      ),
      children: [
        if (heroItems.isNotEmpty) ...[
          _HeroBanner(
            items: heroItems,
            isCompact: isCompact,
            isCompactShell: isCompactShell,
            overlayActive: !hasAnyBanner,
            viewportHeight: size.height,
            onPlay: (item) => controller.quickPlayFromHome(item.videoId),
            onViewDetails: (item) => controller.openDetails(item.videoId),
            onSurpriseMe: controller.surpriseMeFromHome,
            isSavedFor: (item) => controller.isSaved(item.videoId),
            onToggleSaved: controller.toggleSavedFor,
          ),
          SizedBox(height: isCompact ? 12 : 16),
        ],
        if (controller.watchlistUpdatedSeries.isNotEmpty) ...[
          padded(
            _NewEpisodesShelf(
              key: const ValueKey('home_new_episodes_shelf'),
              title: strings.newEpisodesInLibrary,
              badgeLabel: strings.newEpisodeBadge,
              dismissTooltip: strings.dismissLabel,
              items: controller.watchlistUpdatedSeries,
              isCompact: isCompact,
              onOpenDetails: controller.openDetails,
              onDismiss: controller.dismissEpisodeAlert,
            ),
          ),
          SizedBox(height: sectionGap),
        ],
        if (controller.continueWatching.isNotEmpty) ...[
          padded(
            _ContinueWatchingShelf(
              title: strings.continueWatching,
              entries: controller.continueWatching,
              isCompact: isCompact,
              onResume: (entry) => controller.openDetails(
                entry.mediaId,
                preferredLinkId: entry.linkId,
              ),
              onRemove: controller.removeContinueWatching,
            ),
          ),
          SizedBox(height: sectionGap),
        ],
        if (vitrin.vige.isNotEmpty) ...[
          padded(
            _MediaCarouselSection(
              title: strings.featuredSection,
              items: vitrin.vige,
              isCompact: isCompact,
              seeAllKey: 'home_see_all_${HomeCategoryKind.featured.name}',
              onSeeAll: () =>
                  controller.openHomeCategory(HomeCategoryKind.featured),
            ),
          ),
          SizedBox(height: sectionGap),
        ],
        if (vitrin.genres.isNotEmpty) ...[
          padded(
            _GenreExplorerRail(
              title: strings.exploreGenres,
              genres: vitrin.genres,
              isPersian: controller.isPersian,
              onSelectGenre: (filterId) {
                controller.updateSearchQuery(SearchQuery(genre: filterId));
                controller.selectSection(AppSection.search);
                controller.runSearch(reset: true);
              },
            ),
          ),
          SizedBox(height: sectionGap),
        ],
        if (vitrin.updatedSerie.isNotEmpty) ...[
          padded(
            _MediaCarouselSection(
              title: strings.updatedSeriesSection,
              items: vitrin.updatedSerie,
              isCompact: isCompact,
              seeAllKey: 'home_see_all_${HomeCategoryKind.updatedSeries.name}',
              onSeeAll: () =>
                  controller.openHomeCategory(HomeCategoryKind.updatedSeries),
            ),
          ),
          SizedBox(height: sectionGap),
        ],
        if (vitrin.newMovies.isNotEmpty) ...[
          padded(
            _MediaCarouselSection(
              title: strings.newMoviesSection,
              items: vitrin.newMovies,
              isCompact: isCompact,
              seeAllKey: 'home_see_all_${HomeCategoryKind.newMovies.name}',
              onSeeAll: () =>
                  controller.openHomeCategory(HomeCategoryKind.newMovies),
            ),
          ),
          SizedBox(height: sectionGap),
        ],
        if (vitrin.newSeries.isNotEmpty) ...[
          padded(
            _MediaCarouselSection(
              title: strings.newSeriesSection,
              items: vitrin.newSeries,
              isCompact: isCompact,
              seeAllKey: 'home_see_all_${HomeCategoryKind.newSeries.name}',
              onSeeAll: () =>
                  controller.openHomeCategory(HomeCategoryKind.newSeries),
            ),
          ),
          SizedBox(height: sectionGap),
        ],
        if (vitrin.nostalgy.isNotEmpty) ...[
          padded(
            _MediaCarouselSection(
              title: strings.nostalgySection,
              items: vitrin.nostalgy,
              isCompact: isCompact,
              seeAllKey: 'home_see_all_${HomeCategoryKind.nostalgia.name}',
              onSeeAll: () =>
                  controller.openHomeCategory(HomeCategoryKind.nostalgia),
            ),
          ),
          SizedBox(height: sectionGap),
        ],
        if (vitrin.collections.isNotEmpty) ...[
          padded(
            _CollectionsSection(
              title: strings.collectionsSection,
              collections: vitrin.collections,
              isCompact: isCompact,
              onTapCollection: controller.openCollection,
              seeAllKey: 'home_see_all_${HomeCategoryKind.collections.name}',
              onSeeAll: () =>
                  controller.openHomeCategory(HomeCategoryKind.collections),
            ),
          ),
          SizedBox(height: sectionGap),
        ],
      ],
    );
  }
}

class _HeroBanner extends StatefulWidget {
  const _HeroBanner({
    required this.items,
    required this.isCompact,
    required this.isCompactShell,
    required this.overlayActive,
    required this.viewportHeight,
    required this.onPlay,
    required this.onViewDetails,
    required this.onSurpriseMe,
    required this.isSavedFor,
    required this.onToggleSaved,
  });

  final List<MediaItem> items;
  final bool isCompact;
  final bool isCompactShell;
  final bool overlayActive;
  final double viewportHeight;
  final void Function(MediaItem item) onPlay;
  final void Function(MediaItem item) onViewDetails;
  final VoidCallback onSurpriseMe;
  final bool Function(MediaItem item) isSavedFor;
  final void Function(MediaItem item) onToggleSaved;

  @override
  State<_HeroBanner> createState() => _HeroBannerState();
}

class _HeroBannerState extends State<_HeroBanner> {
  int _activeIndex = 0;

  @override
  void didUpdateWidget(covariant _HeroBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_activeIndex >= widget.items.length) {
      _activeIndex = 0;
    }
  }

  void _selectIndex(int index) {
    if (widget.items.length <= 1) return;
    final wrapped =
        ((index % widget.items.length) + widget.items.length) %
        widget.items.length;
    if (wrapped != _activeIndex) {
      setState(() => _activeIndex = wrapped);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.read<AppStateController>();
    final strings = controller.strings;
    final isCompact = widget.isCompact;
    final items = widget.items;
    final safeIdx = _activeIndex.clamp(0, items.length - 1);
    final item = items[safeIdx];
    final isSaved = widget.isSavedFor(item);
    final backdrop = controller.getBackdropFor(item.videoId, title: item.title);
    final hasHdBackdrop = backdrop != null && backdrop.hasBackdrop;
    final baseHeight = isCompact
        ? 336.0
        : (widget.viewportHeight >= 860 ? 460.0 : 395.0);
    final topInset = widget.overlayActive ? MediaQuery.paddingOf(context).top : 0.0;
    final topBarOffset = widget.overlayActive
        ? (widget.isCompactShell ? 46.0 : kDesktopTopBarHeight)
        : 12.0;
    final heroHeight =
        baseHeight + (widget.overlayActive ? topInset : -topBarOffset.clamp(0.0, 44.0));
    final hasArtwork = item.thumbnailUrl.trim().isNotEmpty;
    final dir = Directionality.of(context);
    final isRtl = dir == TextDirection.rtl;
    final typeLabel = item.isMovie == null
        ? ''
        : (item.isMovie! ? strings.movieLabel : strings.seriesLabel);
    final fallbackPosterHeight = isCompact
        ? 102.0
        : (widget.viewportHeight >= 860 ? 252.0 : 216.0);
    final fallbackPosterWidth = fallbackPosterHeight * (2 / 3);
    final genresLabel = (backdrop != null && backdrop.genres.isNotEmpty)
        ? backdrop.genres.take(3).join(', ')
        : '';
    final synopsisText = backdrop?.description.trim() ?? '';
    final genresDir = detectStrongTextDirection(genresLabel, dir);
    final synopsisDir = detectStrongTextDirection(synopsisText, dir);

    return SizedBox(
      height: heroHeight,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Dual-layer animated cinema backdrop (16:9 HD Cinemeta or deep ambient portrait wash)
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: Stack(
              key: ValueKey(
                'hero_bg_${item.videoId}_${safeIdx}_${hasHdBackdrop ? 'hd' : 'fb'}',
              ),
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: DelfanColors.canvas),
                if (hasHdBackdrop)
                  Positioned.fill(
                    child: Image.network(
                      backdrop.backdropUrl,
                      key: ValueKey('hero_hd_backdrop_${item.videoId}'),
                      fit: BoxFit.cover,
                      alignment: const Alignment(0, -0.18),
                      cacheWidth: 1600,
                      errorBuilder: (_, _, _) => hasArtwork
                          ? _AmbientPosterWash(
                              url: item.thumbnailUrl,
                              sigma: 28,
                              modulateColor: const Color(0x8AFFFFFF),
                              cacheWidth: 640,
                            )
                          : const SizedBox.shrink(),
                    ),
                  )
                else if (hasArtwork)
                  Positioned.fill(
                    child: _AmbientPosterWash(
                      url: item.thumbnailUrl,
                      sigma: 28,
                      modulateColor: const Color(0x8AFFFFFF),
                      cacheWidth: 640,
                    ),
                  ),
              ],
            ),
          ),
          // Subtle warm Fanoos ambient glow behind title area
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: AlignmentDirectional(-0.62, 0.45).resolve(dir),
                    radius: 0.75,
                    colors: const [
                      Color(0x1FF59E0B),
                      Color(0x0007090E),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Start-side readability scrim
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: AlignmentDirectional.centerStart,
                    end: AlignmentDirectional.centerEnd,
                    stops: [0.0, 0.44, 0.78, 1.0],
                    colors: [
                      Color(0xF007090E),
                      Color(0xBA07090E),
                      Color(0x3307090E),
                      Color(0x1207090E),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Top floating-bar scrim + bottom seamless melt into obsidian canvas
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.0, 0.24, 0.62, 0.88, 1.0],
                    colors: [
                      Color(0x8807090E),
                      Color(0x0007090E),
                      Color(0x1407090E),
                      Color(0xC907090E),
                      Color(0xFF07090E),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Foreground Hero Content anchored at bottom-start
          PositionedDirectional(
            start: isCompact ? 16 : 28,
            end: isCompact ? 16 : 28,
            bottom: isCompact ? 14 : 26,
            top: topInset + topBarOffset,
            child: Builder(
              builder: (context) {
                final metaAndTitleBlock = Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Metadata row (NO server promo URLs)
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (item.imdb.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xCC0D111C),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: DelfanColors.accentAmber.withValues(
                                  alpha: 0.55,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  size: 13,
                                  color: DelfanColors.accentAmber,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  'IMDb ${item.imdb}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: DelfanColors.accentAmber,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (item.year.isNotEmpty)
                          Text(
                            item.year,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFD6DEE9),
                            ),
                          ),
                        if (typeLabel.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0x1FFFFFFF),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0x2EFFFFFF),
                              ),
                            ),
                            child: Text(
                              typeLabel,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFE2E8F0),
                              ),
                            ),
                          ),
                        if (genresLabel.isNotEmpty)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                '•',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0x99D6DEE9),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Directionality(
                                  textDirection: genresDir,
                                  child: Text(
                                    genresLabel,
                                    key: ValueKey('hero_genres_${item.videoId}'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: Color(0xFFD6DEE9),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    SizedBox(height: isCompact ? 6 : 12),
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: isCompact ? 22 : 44,
                        height: 1.08,
                        fontWeight: FontWeight.w800,
                        letterSpacing: isCompact ? -0.3 : -0.8,
                        color: DelfanColors.textPrimary,
                        shadows: const [
                          Shadow(
                            color: Color(0xAA000000),
                            blurRadius: 20,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                    ),
                    if (synopsisText.isNotEmpty) ...[
                      SizedBox(height: isCompact ? 4 : 8),
                      Text(
                        synopsisText,
                        key: ValueKey('hero_synopsis_${item.videoId}'),
                        textDirection: synopsisDir,
                        textAlign: TextAlign.start,
                        maxLines: isCompact ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: isCompact ? 12 : 14,
                          height: 1.38,
                          color: const Color(0xCCCBD5E1),
                          shadows: const [
                            Shadow(
                              color: Color(0x99000000),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                );

                final actionsWrap = Wrap(
                  spacing: isCompact ? 6 : 10,
                  runSpacing: isCompact ? 6 : 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.icon(
                      key: const ValueKey('home_hero_play_btn'),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: DelfanColors.canvas,
                        minimumSize: Size(0, isCompact ? 34 : 42),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompact ? 13 : 22,
                          vertical: isCompact ? 5 : 10,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => widget.onPlay(item),
                      icon: Icon(
                        Icons.play_arrow_rounded,
                        size: isCompact ? 18 : 20,
                      ),
                      label: Text(
                        strings.playLabel,
                        style: TextStyle(
                          fontSize: isCompact ? 12.5 : 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    ObsidianGlassPill(
                      key: const ValueKey('home_hero_details_btn'),
                      blurSigma: 18,
                      color: const Color(0x7A111827),
                      borderColor: const Color(0x33FFFFFF),
                      padding: EdgeInsets.symmetric(
                        horizontal: isCompact ? 10 : 18,
                        vertical: isCompact ? 7 : 10,
                      ),
                      onTap: () => widget.onViewDetails(item),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: isCompact ? 15 : 16,
                            color: DelfanColors.textPrimary,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              strings.viewDetails,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: isCompact ? 12 : 13.5,
                                fontWeight: FontWeight.w700,
                                color: DelfanColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Tooltip(
                      message: strings.pickForMe,
                      child: ObsidianGlassPill(
                        key: const ValueKey('home_surprise_btn'),
                        blurSigma: 18,
                        color: const Color(0x66111827),
                        borderColor: const Color(0x2BFFFFFF),
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompact ? 8 : 16,
                          vertical: isCompact ? 7 : 10,
                        ),
                        onTap: widget.onSurpriseMe,
                        child: isCompact
                            ? const Icon(
                                Icons.casino_outlined,
                                size: 16,
                                color: DelfanColors.accentAmber,
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.casino_outlined,
                                    size: 16,
                                    color: DelfanColors.accentAmber,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    strings.pickForMe,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: DelfanColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    Tooltip(
                      message: isSaved
                          ? strings.inLibrary
                          : strings.addToLibrary,
                      child: ObsidianGlassPill(
                        key: const ValueKey('home_hero_save_btn'),
                        blurSigma: 18,
                        color: const Color(0x7A111827),
                        borderColor: isSaved
                            ? DelfanColors.accentAmber.withValues(alpha: 0.65)
                            : const Color(0x2EFFFFFF),
                        padding: EdgeInsets.all(isCompact ? 7 : 10),
                        onTap: () => widget.onToggleSaved(item),
                        child: Icon(
                          isSaved
                              ? Icons.bookmark_rounded
                              : Icons.bookmark_border_rounded,
                          size: isCompact ? 16 : 19,
                          color: isSaved
                              ? DelfanColors.accentAmber
                              : DelfanColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                );

                final dotsControls = Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!isCompact) ...[
                      _CarouselArrowButton(
                        tooltip: strings.tr('Previous', 'قبلی'),
                        icon: isRtl
                            ? Icons.chevron_right_rounded
                            : Icons.chevron_left_rounded,
                        onTap: () => _selectIndex(safeIdx - 1),
                      ),
                      const SizedBox(width: 8),
                    ],
                    ObsidianGlassPill(
                      blurSigma: 16,
                      color: const Color(0x800D111C),
                      borderColor: const Color(0x24FFFFFF),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < items.length; i++)
                            Material(
                              type: MaterialType.transparency,
                              child: InkWell(
                                key: ValueKey('hero_slide_$i'),
                                borderRadius: BorderRadius.circular(999),
                                onTap: () => _selectIndex(i),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                    vertical: 7,
                                  ),
                                  child: AnimatedContainer(
                                    duration: const Duration(
                                      milliseconds: 220,
                                    ),
                                    width: i == safeIdx ? 20 : 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(999),
                                      color: i == safeIdx
                                          ? Colors.white
                                          : const Color(0x5EFFFFFF),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (!isCompact) ...[
                      const SizedBox(width: 8),
                      _CarouselArrowButton(
                        tooltip: strings.tr('Next', 'بعدی'),
                        icon: isRtl
                            ? Icons.chevron_left_rounded
                            : Icons.chevron_right_rounded,
                        onTap: () => _selectIndex(safeIdx + 1),
                      ),
                    ],
                  ],
                );

                final fallbackPoster = _ShowcasePosterCard(
                  key: ValueKey('hero_fallback_poster_${item.videoId}'),
                  url: item.thumbnailUrl,
                  width: fallbackPosterWidth,
                  height: fallbackPosterHeight,
                  radius: isCompact ? 10 : 14,
                );

                if (isCompact) {
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(child: metaAndTitleBlock),
                          if (!hasHdBackdrop && hasArtwork) ...[
                            const SizedBox(width: 12),
                            fallbackPoster,
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      actionsWrap,
                      if (items.length > 1) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: dotsControls,
                        ),
                      ],
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 620),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            metaAndTitleBlock,
                            const SizedBox(height: 16),
                            actionsWrap,
                          ],
                        ),
                      ),
                    ),
                    if ((!hasHdBackdrop && hasArtwork) || items.length > 1) ...[
                      const SizedBox(width: 12),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (!hasHdBackdrop && hasArtwork) ...[
                            fallbackPoster,
                            if (items.length > 1) const SizedBox(height: 12),
                          ],
                          if (items.length > 1) dotsControls,
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _GenreExplorerRail extends StatelessWidget {
  const _GenreExplorerRail({
    required this.title,
    required this.genres,
    required this.isPersian,
    required this.onSelectGenre,
  });

  final String title;
  final List<GenreOption> genres;
  final bool isPersian;
  final void Function(String filterId) onSelectGenre;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: DelfanColors.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: genres.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final g = genres[index];
              final id = g.id.trim();
              final name = g.name.trim();
              final filterId = id.isNotEmpty ? id : name;
              return Center(
                child: ObsidianGlassPill(
                  key: ValueKey('home_genre_chip_$filterId'),
                  blurSigma: 0,
                  color: const Color(0xCC111623),
                  borderColor: const Color(0x22FFFFFF),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  onTap: () => onSelectGenre(filterId),
                  child: Text(
                    localizeGenreName(name, isPersian: isPersian),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFD6DEE9),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _NewEpisodesShelf extends StatelessWidget {
  const _NewEpisodesShelf({
    super.key,
    required this.title,
    required this.badgeLabel,
    required this.dismissTooltip,
    required this.items,
    required this.isCompact,
    required this.onOpenDetails,
    required this.onDismiss,
  });

  final String title;
  final String badgeLabel;
  final String dismissTooltip;
  final List<MediaItem> items;
  final bool isCompact;
  final void Function(String videoId) onOpenDetails;
  final void Function(String videoId) onDismiss;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: DelfanColors.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 92,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final item = items[index];
              return Container(
                width: isCompact ? 220 : 250,
                decoration: BoxDecoration(
                  color: DelfanColors.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: DelfanColors.accentAmber.withValues(alpha: 0.45),
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => onOpenDetails(item.videoId),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: DelfanColors.accentAmber.withValues(
                                      alpha: 0.16,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.fiber_new_rounded,
                                        size: 14,
                                        color: DelfanColors.accentAmber,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          badgeLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: DelfanColors.accentAmber,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              key: ValueKey(
                                'dismiss_episode_alert_${item.videoId}',
                              ),
                              tooltip: dismissTooltip,
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 24,
                                minHeight: 24,
                              ),
                              iconSize: 16,
                              onPressed: () => onDismiss(item.videoId),
                              icon: const Icon(
                                Icons.close_rounded,
                                color: DelfanColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: DelfanColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ContinueWatchingShelf extends StatefulWidget {
  const _ContinueWatchingShelf({
    required this.title,
    required this.entries,
    required this.isCompact,
    required this.onResume,
    required this.onRemove,
  });

  final String title;
  final List<WatchProgressEntry> entries;
  final bool isCompact;
  final void Function(WatchProgressEntry) onResume;
  final void Function(String mediaId) onRemove;

  @override
  State<_ContinueWatchingShelf> createState() => _ContinueWatchingShelfState();
}

class _ContinueWatchingShelfState extends State<_ContinueWatchingShelf> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollBy(double delta) {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    final target = (_scrollCtrl.offset + delta).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    _scrollCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = widget.isCompact;
    final cardWidth = isCompact ? 216.0 : 282.0;
    final cardHeight = isCompact ? 124.0 : 158.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: DelfanColors.textPrimary,
                ),
              ),
            ),
            if (!isCompact && widget.entries.length > 3) ...[
              _CarouselArrowButton(
                tooltip: context.read<AppStateController>().strings.tr(
                  'Previous',
                  'قبلی',
                ),
                icon: Directionality.of(context) == TextDirection.rtl
                    ? Icons.chevron_right_rounded
                    : Icons.chevron_left_rounded,
                onTap: () => _scrollBy(-(cardWidth + 14) * 2),
              ),
              const SizedBox(width: 6),
              _CarouselArrowButton(
                tooltip: context.read<AppStateController>().strings.tr(
                  'Next',
                  'بعدی',
                ),
                icon: Directionality.of(context) == TextDirection.rtl
                    ? Icons.chevron_left_rounded
                    : Icons.chevron_right_rounded,
                onTap: () => _scrollBy((cardWidth + 14) * 2),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: cardHeight,
          child: ListView.separated(
            controller: _scrollCtrl,
            scrollDirection: Axis.horizontal,
            itemCount: widget.entries.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final entry = widget.entries[index];
              return _ContinueWatchingCard(
                entry: entry,
                width: cardWidth,
                isCompact: isCompact,
                onResume: () => widget.onResume(entry),
                onRemove: () => widget.onRemove(entry.mediaId),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ContinueWatchingCard extends StatefulWidget {
  const _ContinueWatchingCard({
    required this.entry,
    required this.width,
    required this.isCompact,
    required this.onResume,
    required this.onRemove,
  });

  final WatchProgressEntry entry;
  final double width;
  final bool isCompact;
  final VoidCallback onResume;
  final VoidCallback onRemove;

  @override
  State<_ContinueWatchingCard> createState() => _ContinueWatchingCardState();
}

class _ContinueWatchingCardState extends State<_ContinueWatchingCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final controller = context.read<AppStateController>();
    final entry = widget.entry;
    final pct = (entry.progressFraction * 100).round();
    final remainingSecs = entry.durationSeconds - entry.positionSeconds;
    final progressText = remainingSecs > 60
        ? controller.strings.remainingTimeShort((remainingSecs / 60).ceil())
        : '$pct%';
    final displayTitle = controller.resolveDisplayTitle(
      entry.mediaId,
      entry.title,
    );
    final backdrop = controller.getBackdropFor(
      entry.mediaId,
      title: displayTitle,
    );
    final hasHdBackdrop = backdrop != null && backdrop.hasBackdrop;
    final hasPoster = entry.posterUrl.trim().isNotEmpty;

    return SizedBox(
      width: widget.width,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: DelfanColors.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _hovered
                  ? const Color(0x47FFFFFF)
                  : DelfanColors.glassBorder,
            ),
            boxShadow: _hovered
                ? const [
                    BoxShadow(
                      color: Color(0x66000000),
                      blurRadius: 20,
                      offset: Offset(0, 8),
                    ),
                  ]
                : const [
                    BoxShadow(
                      color: Color(0x3D000000),
                      blurRadius: 12,
                      offset: Offset(0, 5),
                    ),
                  ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Vivid 16:9 Cinemeta HD backdrop OR deeply blurred ambient wash + crisp mini poster
              if (hasHdBackdrop)
                AnimatedScale(
                  scale: _hovered ? 1.045 : 1.0,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: Image.network(
                    backdrop.backdropUrl,
                    key: ValueKey('cw_hd_backdrop_${entry.mediaId}'),
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, -0.18),
                    cacheWidth: 640,
                    errorBuilder: (_, _, _) => hasPoster
                        ? _AmbientPosterWash(
                            url: entry.posterUrl,
                            sigma: 16,
                            modulateColor: const Color(0x8AFFFFFF),
                            cacheWidth: 320,
                          )
                        : const SizedBox.shrink(),
                  ),
                )
              else if (hasPoster)
                _AmbientPosterWash(
                  url: entry.posterUrl,
                  sigma: 16,
                  modulateColor: const Color(0x8AFFFFFF),
                  cacheWidth: 320,
                ),
              // Subtle cinema vignette so pill, play button & title pop
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.0, 0.45, 1.0],
                    colors: [
                      Color(0x6607090E),
                      Color(0x2E07090E),
                      Color(0xDB07090E),
                    ],
                  ),
                ),
              ),
              if (!hasHdBackdrop && hasPoster)
                PositionedDirectional(
                  end: 10,
                  bottom: 10,
                  child: IgnorePointer(
                    child: _ShowcasePosterCard(
                      key: ValueKey('cw_fallback_poster_${entry.mediaId}'),
                      url: entry.posterUrl,
                      width: widget.isCompact ? 48 : 66,
                      height: widget.isCompact ? 72 : 99,
                      radius: 8,
                    ),
                  ),
                ),
              // Tap surface covering card
              Positioned.fill(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(onTap: widget.onResume),
                ),
              ),
              // Center frosted glass Play circle
              Center(
                child: IgnorePointer(
                  child: AnimatedScale(
                    scale: _hovered ? 1.08 : 1.0,
                    duration: const Duration(milliseconds: 180),
                    child: Container(
                      width: widget.isCompact ? 38 : 46,
                      height: widget.isCompact ? 38 : 46,
                      decoration: BoxDecoration(
                        color: const Color(0x660D111C),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(
                            alpha: _hovered ? 0.72 : 0.48,
                          ),
                          width: 1.2,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x55000000),
                            blurRadius: 14,
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: widget.isCompact ? 22 : 26,
                      ),
                    ),
                  ),
                ),
              ),
              // Top-start dark frosted time/episode pill
              PositionedDirectional(
                top: 8,
                start: 8,
                end: 40,
                child: Align(
                  alignment: AlignmentDirectional.topStart,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xB807090E),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0x26FFFFFF)),
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final dir = Directionality.of(context);
                          final textScaler = MediaQuery.textScalerOf(context);
                          const pillStyle = TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFE2E8F0),
                          );
                          const sepStyle = TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0x99E2E8F0),
                          );
                          double measure(
                            String text,
                            TextStyle style,
                            TextDirection textDir,
                          ) {
                            final tp = TextPainter(
                              text: TextSpan(text: text, style: style),
                              textDirection: textDir,
                              textScaler: textScaler,
                              maxLines: 1,
                            )..layout();
                            final w = tp.width;
                            tp.dispose();
                            return w;
                          }

                          final maxInner = constraints.maxWidth.isFinite
                              ? constraints.maxWidth
                              : 160.0;
                          final seasonDir = detectStrongTextDirection(
                            entry.seasonTitle,
                            dir,
                          );
                          final progressDir = detectStrongTextDirection(
                            progressText,
                            dir,
                          );
                          final hasSeason = entry.seasonTitle.isNotEmpty;
                          final dotW = hasSeason
                              ? measure(' • ', sepStyle, dir) + 1.0
                              : 0.0;
                          final avail = (maxInner - dotW).clamp(0.0, maxInner);
                          final rawProgW =
                              measure(progressText, pillStyle, progressDir) +
                              2.0;
                          final maxProgW = hasSeason ? avail * 0.62 : avail;
                          final progW = rawProgW.clamp(0.0, maxProgW);
                          final seasonW = (avail - progW).clamp(0.0, avail);

                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (hasSeason) ...[
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: seasonW,
                                  ),
                                  child: Text(
                                    entry.seasonTitle,
                                    key: ValueKey(
                                      'cw_pill_season_${entry.mediaId}',
                                    ),
                                    textDirection: seasonDir,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: pillStyle,
                                  ),
                                ),
                                const Text(' • ', style: sepStyle),
                              ],
                              ConstrainedBox(
                                constraints: BoxConstraints(maxWidth: progW),
                                child: Text(
                                  progressText,
                                  key: ValueKey(
                                    'cw_pill_progress_${entry.mediaId}',
                                  ),
                                  textDirection: progressDir,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: pillStyle,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              // Top-end dismiss button (explicit 26×26 target avoids Android 48dp collision)
              PositionedDirectional(
                top: 6,
                end: 6,
                child: Tooltip(
                  message: controller.strings.removeContinueWatching,
                  child: Material(
                    color: const Color(0x9907090E),
                    shape: const CircleBorder(
                      side: BorderSide(color: Color(0x24FFFFFF)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: ValueKey('continue_watching_remove_${entry.mediaId}'),
                      customBorder: const CircleBorder(),
                      onTap: widget.onRemove,
                      child: const SizedBox(
                        width: 26,
                        height: 26,
                        child: Center(
                          child: Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: Color(0xFFD6DEE9),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Bottom title flush above cyan-to-amber progress bar
              PositionedDirectional(
                start: 10,
                end: (!hasHdBackdrop && hasPoster)
                    ? (widget.isCompact ? 66 : 84)
                    : 10,
                bottom: 9,
                child: IgnorePointer(
                  child: Text(
                    displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: DelfanColors.textPrimary,
                      shadows: [
                        Shadow(
                          color: Color(0xB3000000),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Flush full-width cyan-to-amber progress bar
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ObsidianProgressBar(
                  value: entry.progressFraction,
                  height: 3.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AmbientPosterWash extends StatelessWidget {
  const _AmbientPosterWash({
    required this.url,
    required this.sigma,
    required this.modulateColor,
    required this.cacheWidth,
  });

  final String url;
  final double sigma;
  final Color modulateColor;
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ClipRect(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: Image.network(
            url,
            fit: BoxFit.cover,
            alignment: const Alignment(0, -0.18),
            cacheWidth: cacheWidth,
            color: modulateColor,
            colorBlendMode: BlendMode.modulate,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

class _ShowcasePosterCard extends StatelessWidget {
  const _ShowcasePosterCard({
    super.key,
    required this.url,
    required this.width,
    required this.height,
    required this.radius,
  });

  final String url;
  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: DelfanColors.card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: const Color(0x3DFFFFFF)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x88000000),
            blurRadius: 22,
            offset: Offset(0, 10),
          ),
          BoxShadow(
            color: Color(0x22F59E0B),
            blurRadius: 18,
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.network(
        url,
        fit: BoxFit.cover,
        cacheWidth: 420,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      ),
    );
  }
}

class _CarouselArrowButton extends StatelessWidget {
  const _CarouselArrowButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final btn = Material(
      color: const Color(0x18FFFFFF),
      shape: const CircleBorder(
        side: BorderSide(color: DelfanColors.glassBorder),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(
            icon,
            size: 18,
            color: DelfanColors.textPrimary,
          ),
        ),
      ),
    );
    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: btn);
    }
    return btn;
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.seeAllLabel,
    required this.seeAllKey,
    required this.onSeeAll,
    this.onScrollPrev,
    this.onScrollNext,
  });

  final String title;
  final String seeAllLabel;
  final String seeAllKey;
  final VoidCallback onSeeAll;
  final VoidCallback? onScrollPrev;
  final VoidCallback? onScrollNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: DelfanColors.textPrimary,
            ),
          ),
        ),
        if (onScrollPrev != null && onScrollNext != null) ...[
          const SizedBox(width: 8),
          _CarouselArrowButton(
            tooltip: context.read<AppStateController>().strings.tr(
              'Previous',
              'قبلی',
            ),
            icon: Directionality.of(context) == TextDirection.rtl
                ? Icons.chevron_right_rounded
                : Icons.chevron_left_rounded,
            onTap: onScrollPrev!,
          ),
          const SizedBox(width: 6),
          _CarouselArrowButton(
            tooltip: context.read<AppStateController>().strings.tr(
              'Next',
              'بعدی',
            ),
            icon: Directionality.of(context) == TextDirection.rtl
                ? Icons.chevron_left_rounded
                : Icons.chevron_right_rounded,
            onTap: onScrollNext!,
          ),
        ],
        const SizedBox(width: 8),
        TextButton(
          key: ValueKey(seeAllKey),
          style: TextButton.styleFrom(
            foregroundColor: DelfanColors.textPrimary,
            backgroundColor: const Color(0x14FFFFFF),
            side: const BorderSide(color: DelfanColors.glassBorder),
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: onSeeAll,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                seeAllLabel,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Directionality.of(context) == TextDirection.rtl
                    ? Icons.chevron_left_rounded
                    : Icons.chevron_right_rounded,
                size: 15,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MediaCarouselSection extends StatefulWidget {
  const _MediaCarouselSection({
    required this.title,
    required this.items,
    required this.isCompact,
    required this.seeAllKey,
    required this.onSeeAll,
  });

  final String title;
  final List<MediaItem> items;
  final bool isCompact;
  final String seeAllKey;
  final VoidCallback onSeeAll;

  @override
  State<_MediaCarouselSection> createState() => _MediaCarouselSectionState();
}

class _MediaCarouselSectionState extends State<_MediaCarouselSection> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollBy(double delta) {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    final target = (_scrollCtrl.offset + delta).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    _scrollCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    final cardWidth = widget.isCompact ? 132.0 : 168.0;
    final cardHeight = widget.isCompact ? 196.0 : 248.0;
    final showArrows = !widget.isCompact && widget.items.length > 4;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: widget.title,
          seeAllLabel: controller.strings.seeAll,
          seeAllKey: widget.seeAllKey,
          onSeeAll: widget.onSeeAll,
          onScrollPrev:
              showArrows ? () => _scrollBy(-(cardWidth + 14) * 3) : null,
          onScrollNext:
              showArrows ? () => _scrollBy((cardWidth + 14) * 3) : null,
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: cardHeight,
          child: ListView.separated(
            controller: _scrollCtrl,
            scrollDirection: Axis.horizontal,
            itemCount: widget.items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final item = widget.items[index];
              return MediaPosterCard(
                item: item,
                width: cardWidth,
                isFavorite: controller.isFavorite(item.videoId),
                isSaved: controller.isSaved(item.videoId),
                isWatched: controller.isMediaWatched(item.videoId),
                watchedLabel: controller.strings.watchedTag,
                onTap: () => controller.openDetails(item.videoId),
                onToggleFavorite: () => controller.toggleFavoriteFor(item),
                onToggleSaved: () => controller.toggleSavedFor(item),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CollectionsSection extends StatelessWidget {
  const _CollectionsSection({
    required this.title,
    required this.collections,
    required this.isCompact,
    required this.onTapCollection,
    required this.seeAllKey,
    required this.onSeeAll,
  });

  final String title;
  final List<CollectionItem> collections;
  final bool isCompact;
  final void Function(CollectionItem) onTapCollection;
  final String seeAllKey;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final strings = context.read<AppStateController>().strings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: title,
          seeAllLabel: strings.seeAll,
          seeAllKey: seeAllKey,
          onSeeAll: onSeeAll,
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: isCompact ? 140 : 164,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: collections.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final c = collections[index];
              return SizedBox(
                width: isCompact ? 200 : 240,
                child: Material(
                  color: DelfanColors.card,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: DelfanColors.glassBorder),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: ValueKey('home_collection_${c.id}'),
                    onTap: () => onTapCollection(c),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (c.thumbnailUrl.trim().isNotEmpty)
                          Image.network(
                            c.thumbnailUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              color: DelfanColors.cardElevated,
                              child: const Icon(
                                Icons.collections_bookmark_rounded,
                                size: 36,
                                color: DelfanColors.textMuted,
                              ),
                            ),
                          )
                        else
                          Container(
                            color: DelfanColors.cardElevated,
                            child: const Icon(
                              Icons.collections_bookmark_rounded,
                              size: 36,
                              color: DelfanColors.textMuted,
                            ),
                          ),
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.85),
                              ],
                            ),
                          ),
                        ),
                        PositionedDirectional(
                          bottom: 12,
                          start: 12,
                          end: 12,
                          child: Text(
                            c.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: DelfanColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
