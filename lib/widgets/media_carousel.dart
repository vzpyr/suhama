import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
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
  });

  final String title;
  final List<MediaSummary> items;
  final ValueChanged<MediaSummary> onItemTap;
  final bool showRanks;
  final VoidCallback? onSeeAll;
  final Set<String>? seenHeroTags;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    const double cardWidth = 136;
    const double aspectRatio = 0.68;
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
          padding: const EdgeInsets.fromLTRB(16, 22, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleLarge?.copyWith(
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
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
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
                enableHero: heroFlags[index],
                onTap: () => onItemTap(item),
              );
            },
          ),
        ),
      ],
    );
  }
}
