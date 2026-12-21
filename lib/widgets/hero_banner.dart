import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/enums.dart';
import '../core/formatters.dart';
import '../core/models.dart';
import '../theme/tsuzuri_tokens.dart';
import 'media_image.dart';

class HeroBannerCarousel extends StatefulWidget {
  const HeroBannerCarousel({
    super.key,
    required this.items,
    required this.onItemTap,
  });

  final List<MediaSummary> items;
  final ValueChanged<MediaSummary> onItemTap;

  @override
  State<HeroBannerCarousel> createState() => _HeroBannerCarouselState();
}

class _HeroBannerCarouselState extends State<HeroBannerCarousel> {
  late final PageController _controller;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _controller = PageController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<MediaSummary> featured = widget.items.take(6).toList();
    if (featured.isEmpty) {
      return const SizedBox.shrink();
    }

    final int safeIndex = _currentIndex.clamp(0, featured.length - 1);
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: TsuzuriSpacing.lg),
          child: SizedBox(
            height: TsuzuriSizes.heroHeight,
            child: PageView.builder(
              controller: _controller,
              physics: const BouncingScrollPhysics(),
              itemCount: featured.length,
              onPageChanged: (index) {
                setState(() => _currentIndex = index);
              },
              itemBuilder: (context, index) {
                final MediaSummary item = featured[index];
                return AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    double delta = 0;
                    if (_controller.position.haveDimensions) {
                      final double page =
                          _controller.page ??
                          _controller.initialPage.toDouble();
                      delta = (page - index).abs().clamp(0, 1);
                    } else {
                      delta = index == safeIndex ? 0 : 1;
                    }
                    final double scale = 1 - (delta * 0.055);
                    return Transform.scale(scale: scale, child: child);
                  },
                  child: _HeroBannerCard(
                    item: item,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onItemTap(item);
                    },
                  ),
                );
              },
            ),
          ),
        ),
        if (featured.length > 1) ...[
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List<Widget>.generate(featured.length, (index) {
              final bool active = index == safeIndex;
              return AnimatedContainer(
                duration: TsuzuriMotion.medium,
                curve: TsuzuriMotion.enter,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 24 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: active
                      ? scheme.primary
                      : scheme.surfaceContainerHighest,
                  borderRadius: TsuzuriRadii.pill,
                ),
              );
            }),
          ),
        ],
      ],
    );
  }
}

class _HeroBannerCard extends StatelessWidget {
  const _HeroBannerCard({required this.item, required this.onTap});

  final MediaSummary item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextTheme textTheme = theme.textTheme;
    final String scoreText = AppFormatters.scoreOutOfTen(item.score);
    final String? rawFormat = item.format;
    final String formatLabel = rawFormat != null && rawFormat.trim().isNotEmpty
        ? AppFormatters.humanizeEnum(rawFormat)
        : '';
    final String overview = item.overview?.trim() ?? '';
    final IconData actionIcon = item.domain.medium == MediaMedium.video
        ? Icons.play_arrow_rounded
        : Icons.menu_book_rounded;

    return ClipRRect(
      borderRadius: TsuzuriRadii.xxl,
      child: Stack(
        fit: StackFit.expand,
        children: [
          MediaImage(
            url: item.bannerUrl ?? item.coverUrl,
            fit: BoxFit.cover,
            memCacheWidth: 1200,
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.34, 0.68, 1],
                colors: [
                  TsuzuriColors.scrim.withValues(alpha: 0.16),
                  TsuzuriColors.scrim.withValues(alpha: 0.08),
                  TsuzuriColors.scrim.withValues(alpha: 0.70),
                  TsuzuriColors.scrim.withValues(alpha: 0.94),
                ],
              ),
            ),
          ),
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(onTap: onTap, child: const SizedBox.expand()),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (formatLabel.isNotEmpty) _MetaPill(label: formatLabel),
                    if (item.year != null && item.year! > 0)
                      _MetaPill(label: '${item.year}'),
                    if (scoreText.isNotEmpty)
                      _MetaPill(
                        label: scoreText,
                        icon: Icons.star_rounded,
                        iconColor: TsuzuriColors.rating,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.headlineSmall?.copyWith(
                    color: TsuzuriColors.onMedia,
                    fontWeight: FontWeight.w800,
                    height: 1.12,
                  ),
                ),
                if (overview.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    overview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: TsuzuriColors.onMedia.withValues(alpha: 0.84),
                      height: 1.38,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: onTap,
                      icon: Icon(actionIcon),
                      label: Text(item.domain.actionLabel),
                    ),
                    if (item.genres.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      Flexible(
                        child: _MetaPill(
                          label: AppFormatters.sentenceCase(item.genres.first),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.label, this.icon, this.iconColor});

  final String label;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: TsuzuriColors.onMedia.withValues(alpha: 0.16),
        borderRadius: TsuzuriRadii.pill,
        border: Border.all(
          color: TsuzuriColors.onMedia.withValues(alpha: 0.14),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: iconColor ?? TsuzuriColors.onMedia),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: TsuzuriColors.onMedia,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
