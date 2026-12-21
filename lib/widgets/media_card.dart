import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/enums.dart';
import '../core/formatters.dart';
import '../core/models.dart';
import '../theme/tsuzuri_tokens.dart';
import 'media_image.dart';

class MediaCard extends StatefulWidget {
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

  @override
  State<MediaCard> createState() => _MediaCardState();
}

class _MediaCardState extends State<MediaCard> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) {
      return;
    }
    setState(() => _pressed = value);
  }

  String _subtitleText() {
    final List<String> parts = [];
    if (widget.item.year != null && widget.item.year! > 0) {
      parts.add('${widget.item.year}');
    }
    final String? format = widget.item.format;
    if (format != null && format.trim().isNotEmpty) {
      parts.add(AppFormatters.humanizeEnum(format));
    } else if (widget.item.unitCount != null && widget.item.unitCount! > 0) {
      final String unit = widget.item.domain.medium == MediaMedium.video
          ? 'ep'
          : 'ch';
      parts.add('${widget.item.unitCount} $unit');
    }
    return parts.join(' · ');
  }

  String _bottomBadgeText() {
    if (widget.item.unitCount != null && widget.item.unitCount! > 0) {
      final String unit = widget.item.domain.medium == MediaMedium.video
          ? 'ep'
          : 'ch';
      return '${widget.item.unitCount} $unit';
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme textTheme = theme.textTheme;
    final String scoreText = AppFormatters.scoreOutOfTen(widget.item.score);
    final String subtitle = _subtitleText();
    final String bottomBadge = _bottomBadgeText();
    final bool hasRank = widget.showRank && widget.rank != null;

    final Widget imageWidget = MediaImage(
      url: widget.item.coverUrl,
      fit: BoxFit.cover,
      borderRadius: TsuzuriRadii.lg,
      memCacheWidth: (widget.width * 3).round(),
    );

    final Widget poster = ClipRRect(
      borderRadius: TsuzuriRadii.lg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.enableHero
              ? Hero(
                  tag: widget.item.heroTag,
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
                      TsuzuriColors.scrim.withValues(alpha: 0.65),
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
                  borderRadius: TsuzuriRadii.sm,
                ),
                child: Text(
                  '#${widget.rank}',
                  style: textTheme.labelSmall?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w800,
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
                  color: TsuzuriColors.scrim.withValues(alpha: 0.64),
                  borderRadius: TsuzuriRadii.pill,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      size: 12,
                      color: TsuzuriColors.rating,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      scoreText,
                      style: textTheme.labelSmall?.copyWith(
                        color: TsuzuriColors.onMedia,
                        fontWeight: FontWeight.w700,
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
                  color: TsuzuriColors.scrim.withValues(alpha: 0.56),
                  borderRadius: TsuzuriRadii.xs,
                ),
                child: Text(
                  bottomBadge,
                  style: textTheme.labelSmall?.copyWith(
                    color: TsuzuriColors.onMedia,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return SizedBox(
      width: widget.width,
      child: Stack(
        children: [
          AnimatedScale(
            scale: _pressed ? 0.96 : 1,
            duration: TsuzuriMotion.fast,
            curve: _pressed ? TsuzuriMotion.enter : TsuzuriMotion.press,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: widget.aspectRatio,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: TsuzuriRadii.lg,
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.25),
                      ),
                    ),
                    child: poster,
                  ),
                ),
                const SizedBox(height: TsuzuriSpacing.sm),
                Text(
                  widget.item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(height: 1.2),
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
          ),
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              clipBehavior: Clip.antiAlias,
              borderRadius: TsuzuriRadii.lg,
              child: InkWell(
                borderRadius: TsuzuriRadii.lg,
                onHighlightChanged: _setPressed,
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onTap();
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
