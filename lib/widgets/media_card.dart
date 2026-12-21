import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/enums.dart';
import '../core/formatters.dart';
import '../core/models.dart';
import 'media_image.dart';

class MediaCard extends StatelessWidget {
  const MediaCard({
    super.key,
    required this.item,
    required this.onTap,
    this.width = 138,
    this.aspectRatio = 0.68,
    this.showRank = false,
    this.rank,
    this.enableHero = true,
  });

  final MediaSummary item;
  final VoidCallback onTap;
  final double width;
  final double aspectRatio;
  final bool showRank;
  final int? rank;
  final bool enableHero;

  String _subtitleText() {
    final List<String> parts = [];
    if (item.year != null && item.year! > 0) {
      parts.add('${item.year}');
    }
    final String? format = item.format;
    if (format != null && format.trim().isNotEmpty) {
      parts.add(AppFormatters.humanizeEnum(format));
    } else if (item.unitCount != null && item.unitCount! > 0) {
      final String unit = item.domain.medium == MediaMedium.video ? 'ep' : 'ch';
      parts.add('${item.unitCount} $unit');
    }
    return parts.join(' · ');
  }

  String _bottomBadgeText() {
    if (item.unitCount != null && item.unitCount! > 0) {
      final String unit = item.domain.medium == MediaMedium.video ? 'ep' : 'ch';
      return '${item.unitCount} $unit';
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme textTheme = theme.textTheme;
    final String scoreText = AppFormatters.scoreOutOfTen(item.score);
    final String subtitle = _subtitleText();
    final String bottomBadge = _bottomBadgeText();
    final bool hasRank = showRank && rank != null;

    final Widget imageWidget = MediaImage(
      url: item.coverUrl,
      fit: BoxFit.cover,
      memCacheWidth: (width * 3).round(),
    );

    final Widget poster = Stack(
      fit: StackFit.expand,
      children: [
        enableHero
            ? Hero(
                tag: item.heroTag,
                transitionOnUserGestures: true,
                child: imageWidget,
              )
            : imageWidget,
        if (bottomBadge.isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 52,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.65),
                  ],
                ),
              ),
            ),
          ),
        if (hasRank)
          Positioned(
            top: 8,
            left: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '#$rank',
                style: textTheme.labelSmall?.copyWith(
                  color: scheme.onPrimaryContainer,
                  height: 1.15,
                ),
              ),
            ),
          ),
        if (scoreText.isNotEmpty)
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.64),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.star_rounded,
                    size: 12,
                    color: Color(0xFFFFCA28),
                  ),
                  const SizedBox(width: 2),
                  Text(
                    scoreText,
                    style: textTheme.labelSmall?.copyWith(
                      color: Colors.white,
                      height: 1.15,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (bottomBadge.isNotEmpty)
          Positioned(
            left: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.56),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                bottomBadge,
                style: textTheme.labelSmall?.copyWith(
                  color: Colors.white,
                  height: 1.15,
                ),
              ),
            ),
          ),
      ],
    );

    return SizedBox(
      width: width,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              AspectRatio(
                aspectRatio: aspectRatio,
                child: Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: poster,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleSmall?.copyWith(
                  color: scheme.onSurface,
                  height: 1.2,
                ),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              clipBehavior: Clip.antiAlias,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTap();
                },
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
