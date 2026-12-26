import 'package:flutter/material.dart';

import '../../../core/api/models/media_item.dart';
import '../../../core/theme/delfan_theme.dart';

class MediaPosterCard extends StatefulWidget {
  const MediaPosterCard({
    super.key,
    required this.item,
    required this.isFavorite,
    required this.onTap,
    required this.onToggleFavorite,
    this.isSaved = false,
    this.onToggleSaved,
    this.isWatched = false,
    this.watchedLabel = '',
    this.progressLabel = '',
    this.width = 168,
  });

  final MediaItem item;
  final bool isFavorite;
  final bool isSaved;
  final VoidCallback? onToggleSaved;
  final bool isWatched;
  final String watchedLabel;
  final String progressLabel;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;
  final double width;

  @override
  State<MediaPosterCard> createState() => _MediaPosterCardState();
}

class _MediaPosterCardState extends State<MediaPosterCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final hasStatusBadge =
        widget.progressLabel.isNotEmpty || widget.isWatched;
    final badgeText = widget.progressLabel.isNotEmpty
        ? widget.progressLabel
        : widget.watchedLabel;

    return SizedBox(
      width: widget.width,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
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
                      blurRadius: 22,
                      offset: Offset(0, 10),
                    ),
                    BoxShadow(
                      color: Color(0x1CF59E0B),
                      blurRadius: 16,
                    ),
                  ]
                : const [
                    BoxShadow(
                      color: Color(0x3D000000),
                      blurRadius: 14,
                      offset: Offset(0, 6),
                    ),
                  ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Full-bleed poster artwork with subtle desktop hover zoom
              Positioned.fill(
                child: AnimatedScale(
                  scale: _hovered ? 1.035 : 1.0,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: _PosterArtwork(
                    url: item.thumbnailUrl,
                    title: item.title,
                  ),
                ),
              ),
              // Subtle bottom gradient scrim so title/year stay crisp over artwork
              const Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.0, 0.45, 0.72, 1.0],
                        colors: [
                          Color(0x2E07090E),
                          Color(0x0007090E),
                          Color(0x8A07090E),
                          Color(0xF207090E),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Primary tap surface spanning full card
              Positioned.fill(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: ValueKey('card_open_${item.videoId}'),
                    onTap: widget.onTap,
                  ),
                ),
              ),
              // Bottom title / year + status badge
              PositionedDirectional(
                start: 10,
                end: 10,
                bottom: 9,
                child: IgnorePointer(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasStatusBadge) ...[
                        Container(
                          key: ValueKey(
                            widget.progressLabel.isNotEmpty
                                ? 'card_progress_${item.videoId}'
                                : 'card_watched_${item.videoId}',
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: widget.progressLabel.isNotEmpty
                                ? const Color(0xCC07090E)
                                : const Color(0xE610B981),
                            borderRadius: BorderRadius.circular(999),
                            border: widget.progressLabel.isNotEmpty
                                ? Border.all(
                                    color: DelfanColors.accentAmber.withValues(
                                      alpha: 0.65,
                                    ),
                                  )
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                widget.progressLabel.isNotEmpty
                                    ? Icons.playlist_play_rounded
                                    : Icons.check_rounded,
                                size: 12,
                                color: widget.progressLabel.isNotEmpty
                                    ? DelfanColors.accentAmber
                                    : const Color(0xFF042F1E),
                              ),
                              if (badgeText.isNotEmpty) ...[
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    badgeText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color: widget.progressLabel.isNotEmpty
                                          ? DelfanColors.accentAmber
                                          : const Color(0xFF042F1E),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 5),
                      ],
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: DelfanColors.textPrimary,
                          shadows: [
                            Shadow(
                              color: Color(0xB3000000),
                              blurRadius: 6,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                      if (item.year.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          item.year,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            color: Color(0xCCCBD5E1),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              // Top-start IMDb pill (protected against overflowing into buttons)
              if (item.imdb.isNotEmpty)
                PositionedDirectional(
                  top: 7,
                  start: 7,
                  end: widget.width < 150 ? 40 : 74,
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6.5,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xC207090E),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: DelfanColors.accentAmber.withValues(
                              alpha: 0.48,
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 11.5,
                              color: DelfanColors.accentAmber,
                            ),
                            const SizedBox(width: 2.5),
                            Flexible(
                              child: Text(
                                item.imdb,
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
                ),
              // Top-end compact bookmark + heart buttons (stacked on narrow cards to prevent collision)
              PositionedDirectional(
                top: 6,
                end: 6,
                child: widget.width < 150
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _CardMicroIconButton(
                            buttonKey: ValueKey('card_fav_${item.videoId}'),
                            icon: widget.isFavorite
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            color: widget.isFavorite
                                ? DelfanColors.accentCrimson
                                : Colors.white.withValues(alpha: 0.9),
                            onPressed: widget.onToggleFavorite,
                          ),
                          if (widget.onToggleSaved != null) ...[
                            const SizedBox(height: 5),
                            _CardMicroIconButton(
                              buttonKey: ValueKey('card_save_${item.videoId}'),
                              icon: widget.isSaved
                                  ? Icons.bookmark_rounded
                                  : Icons.bookmark_border_rounded,
                              color: widget.isSaved
                                  ? DelfanColors.accentAmber
                                  : Colors.white.withValues(alpha: 0.9),
                              onPressed: widget.onToggleSaved!,
                            ),
                          ],
                        ],
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.onToggleSaved != null) ...[
                            _CardMicroIconButton(
                              buttonKey: ValueKey('card_save_${item.videoId}'),
                              icon: widget.isSaved
                                  ? Icons.bookmark_rounded
                                  : Icons.bookmark_border_rounded,
                              color: widget.isSaved
                                  ? DelfanColors.accentAmber
                                  : Colors.white.withValues(alpha: 0.9),
                              onPressed: widget.onToggleSaved!,
                            ),
                            const SizedBox(width: 5),
                          ],
                          _CardMicroIconButton(
                            buttonKey: ValueKey('card_fav_${item.videoId}'),
                            icon: widget.isFavorite
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            color: widget.isFavorite
                                ? DelfanColors.accentCrimson
                                : Colors.white.withValues(alpha: 0.9),
                            onPressed: widget.onToggleFavorite,
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardMicroIconButton extends StatelessWidget {
  const _CardMicroIconButton({
    required this.buttonKey,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final Key buttonKey;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xA607090E),
      shape: const CircleBorder(
        side: BorderSide(color: Color(0x2EFFFFFF)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: buttonKey,
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox(
          width: 28,
          height: 28,
          child: Center(
            child: Icon(icon, size: 15, color: color),
          ),
        ),
      ),
    );
  }
}

class _PosterArtwork extends StatelessWidget {
  const _PosterArtwork({
    required this.url,
    required this.title,
  });

  final String url;
  final String title;

  @override
  Widget build(BuildContext context) {
    if (url.trim().isEmpty) {
      return _FallbackPoster(title: title);
    }
    return Image.network(
      url,
      fit: BoxFit.cover,
      alignment: const Alignment(0, -0.15),
      errorBuilder: (_, _, _) => _FallbackPoster(title: title),
    );
  }
}

class _FallbackPoster extends StatelessWidget {
  const _FallbackPoster({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF161E2E),
            Color(0xFF0A0D16),
          ],
        ),
      ),
      padding: const EdgeInsets.all(12),
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.movie_filter_rounded,
            size: 32,
            color: DelfanColors.textMuted,
          ),
          const SizedBox(height: 8),
          Text(
            title,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: DelfanColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
