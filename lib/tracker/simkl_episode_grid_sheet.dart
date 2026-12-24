import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../theme/suhama_scroll.dart';
import '../theme/suhama_tokens.dart';

Future<Map<int, Set<int>>?> showSimklEpisodeGridSheet(
  BuildContext context, {
  required String title,
  required List<EpisodeInfo> catalogEpisodes,
  required Map<int, Set<int>> initialWatched,
  int? fallbackTotalEpisodes,
}) {
  return showModalBottomSheet<Map<int, Set<int>>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) {
      final double maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.85;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SimklEpisodeGridSheet(
          title: title,
          catalogEpisodes: catalogEpisodes,
          initialWatched: initialWatched,
          fallbackTotalEpisodes: fallbackTotalEpisodes,
        ),
      );
    },
  );
}

class SimklEpisodeGridSheet extends StatefulWidget {
  const SimklEpisodeGridSheet({
    super.key,
    required this.title,
    required this.catalogEpisodes,
    required this.initialWatched,
    this.fallbackTotalEpisodes,
  });

  final String title;
  final List<EpisodeInfo> catalogEpisodes;
  final Map<int, Set<int>> initialWatched;
  final int? fallbackTotalEpisodes;

  @override
  State<SimklEpisodeGridSheet> createState() => _SimklEpisodeGridSheetState();
}

class _SimklEpisodeGridSheetState extends State<SimklEpisodeGridSheet> {
  late final Map<int, List<int>> _seasonEpisodes;
  late final List<int> _seasons;
  late final Map<int, Set<int>> _watched;
  late int _selectedSeason;

  @override
  void initState() {
    super.initState();
    _watched = {
      for (final MapEntry<int, Set<int>> entry in widget.initialWatched.entries)
        entry.key: Set<int>.of(entry.value),
    };
    final Map<int, Set<int>> buckets = {};
    for (final EpisodeInfo ep in widget.catalogEpisodes) {
      final int season = ep.season ?? 1;
      buckets.putIfAbsent(season, () => <int>{}).add(ep.number);
    }
    for (final MapEntry<int, Set<int>> entry in _watched.entries) {
      buckets.putIfAbsent(entry.key, () => <int>{}).addAll(entry.value);
    }
    if (buckets.isEmpty) {
      final int count = widget.fallbackTotalEpisodes ?? 12;
      buckets[1] = {for (int i = 1; i <= count; i++) i};
    }
    _seasonEpisodes = {
      for (final MapEntry<int, Set<int>> entry in buckets.entries)
        entry.key: (entry.value.toList()..sort()),
    };
    final List<int> sortedSeasons = _seasonEpisodes.keys.toList()..sort();
    _seasons = sortedSeasons;
    _selectedSeason = sortedSeasons.contains(1) ? 1 : sortedSeasons.first;
  }

  void _toggle(int season, int episode) {
    HapticFeedback.selectionClick();
    setState(() {
      final Set<int> set = _watched.putIfAbsent(season, () => <int>{});
      if (!set.add(episode)) {
        set.remove(episode);
      }
      if (set.isEmpty) {
        _watched.remove(season);
      }
    });
  }

  void _markSeason(int season) {
    HapticFeedback.selectionClick();
    setState(() {
      _watched[season] = Set<int>.of(_seasonEpisodes[season] ?? const []);
    });
  }

  void _clearSeason(int season) {
    HapticFeedback.selectionClick();
    setState(() => _watched.remove(season));
  }

  String _seasonLabel(int season) =>
      season == 0 ? 'Specials' : 'Season $season';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<int> episodes = _seasonEpisodes[_selectedSeason] ?? const [];
    final Set<int> seasonWatched = _watched[_selectedSeason] ?? const {};
    final int watchedInSeason = episodes
        .where((int ep) => seasonWatched.contains(ep))
        .length;
    final bool allWatched =
        episodes.isNotEmpty && watchedInSeason == episodes.length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            SuhamaSpacing.xl,
            0,
            SuhamaSpacing.sm,
            SuhamaSpacing.sm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Episodes', style: theme.textTheme.headlineSmall),
                    const SizedBox(height: SuhamaSpacing.xxs),
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        if (_seasons.length > 1)
          SizedBox(
            height: 44,
            child: SuhamaHorizontalScroll(
              builder: (BuildContext context, ScrollController scroll) {
                return ListView.separated(
                  controller: scroll,
                  scrollDirection: Axis.horizontal,
                  physics: suhamaScrollPhysics(context),
                  padding: const EdgeInsets.symmetric(
                    horizontal: SuhamaSpacing.xl,
                  ),
                  itemCount: _seasons.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: SuhamaSpacing.sm),
                  itemBuilder: (BuildContext context, int index) {
                    final int season = _seasons[index];
                    final bool selected = season == _selectedSeason;
                    return ChoiceChip(
                      label: Text(_seasonLabel(season)),
                      selected: selected,
                      showCheckmark: false,
                      chipAnimationStyle: SuhamaMotion.instant,
                      onSelected: (_) {
                        if (!selected) {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedSeason = season);
                        }
                      },
                    );
                  },
                );
              },
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            SuhamaSpacing.xl,
            SuhamaSpacing.sm,
            SuhamaSpacing.sm,
            SuhamaSpacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${_seasonLabel(_selectedSeason)} · $watchedInSeason/${episodes.length} watched',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (!allWatched)
                TextButton(
                  onPressed: () => _markSeason(_selectedSeason),
                  child: const Text('Mark all'),
                ),
              if (watchedInSeason > 0)
                TextButton(
                  onPressed: () => _clearSeason(_selectedSeason),
                  child: const Text('Clear'),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Flexible(
          child: GridView.builder(
            padding: const EdgeInsets.all(SuhamaSpacing.xl),
            physics: suhamaScrollPhysics(context),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              crossAxisSpacing: SuhamaSpacing.sm,
              mainAxisSpacing: SuhamaSpacing.sm,
              childAspectRatio: 1.2,
            ),
            itemCount: episodes.length,
            itemBuilder: (BuildContext context, int index) {
              final int ep = episodes[index];
              final bool watched = seasonWatched.contains(ep);
              return Material(
                color: watched
                    ? scheme.primaryContainer
                    : scheme.surfaceContainerHigh,
                borderRadius: SuhamaRadii.md,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _toggle(_selectedSeason, ep),
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (watched) ...[
                          Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: scheme.onPrimaryContainer,
                          ),
                          const SizedBox(width: 2),
                        ],
                        Text(
                          '$ep',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: watched
                                ? scheme.onPrimaryContainer
                                : scheme.onSurface,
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
        Padding(
          padding: const EdgeInsets.fromLTRB(
            SuhamaSpacing.xl,
            SuhamaSpacing.sm,
            SuhamaSpacing.xl,
            SuhamaSpacing.xxl,
          ),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(_watched),
              child: const Text('Done'),
            ),
          ),
        ),
      ],
    );
  }
}
