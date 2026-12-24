import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../theme/suhama_scroll.dart';
import 'media_card.dart';

class MediaCarousel extends StatelessWidget {
  const MediaCarousel({
    super.key,
    required this.title,
    required this.items,
    required this.onItemTap,
    this.showRanks = false,
    this.onSeeAll,
    this.seenHeroTags,
    this.enableHero = true,
    this.cardWidth = 136,
    this.aspectRatio = 0.68,
    this.titleStyle,
    this.headerPadding = const EdgeInsets.fromLTRB(16, 22, 12, 10),
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 16),
    this.scoreTextBuilder,
    this.badgeTextBuilder,
  });

  final String title;
  final List<MediaSummary> items;
  final ValueChanged<MediaSummary> onItemTap;
  final bool showRanks;
  final VoidCallback? onSeeAll;
  final Set<String>? seenHeroTags;
  final bool enableHero;
  final double cardWidth;
  final double aspectRatio;
  final TextStyle? titleStyle;
  final EdgeInsetsGeometry headerPadding;
  final EdgeInsetsGeometry contentPadding;
  final String? Function(MediaSummary item)? scoreTextBuilder;
  final String? Function(MediaSummary item)? badgeTextBuilder;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    final double posterHeight = cardWidth / aspectRatio;
    final double textHeight = MediaQuery.textScalerOf(context).scale(64) + 18;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final List<bool> heroFlags = List<bool>.generate(items.length, (index) {
      final Set<String>? tracker = seenHeroTags;
      if (tracker == null) {
        return true;
      }
      return tracker.add(items[index].heroTag);
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: headerPadding,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      titleStyle ??
                      textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              if (onSeeAll != null)
                TextButton(onPressed: onSeeAll, child: const Text('See all')),
            ],
          ),
        ),
        SizedBox(
          height: posterHeight + textHeight,
          child: SuhamaHorizontalScroll(
            builder: (BuildContext context, ScrollController scroll) {
              return ListView.separated(
                controller: scroll,
                scrollDirection: Axis.horizontal,
                physics: suhamaScrollPhysics(context),
                padding: contentPadding,
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final MediaSummary item = items[index];
                  return MediaCard(
                    item: item,
                    width: cardWidth,
                    aspectRatio: aspectRatio,
                    showRank: showRanks,
                    rank: showRanks ? index + 1 : null,
                    enableHero: enableHero && heroFlags[index],
                    scoreText: scoreTextBuilder?.call(item),
                    badgeText: badgeTextBuilder?.call(item),
                    onTap: () => onItemTap(item),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
