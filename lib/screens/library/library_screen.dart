import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/enums.dart';
import '../../core/formatters.dart';
import '../../core/models.dart';
import '../../library/library_models.dart';
import '../../library/library_providers.dart';
import '../../library/library_queries.dart';
import '../../widgets/media_card.dart';
import '../../widgets/media_carousel.dart';
import '../../widgets/media_image.dart';
import '../../widgets/state_views.dart';
import '../detail/detail_screen.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  MediaDomain _domain = MediaDomain.anime;
  LibraryTrackingStatus? _statusFilter;
  LibrarySort _sort = LibrarySort.updated;
  LibraryViewMode _viewMode = LibraryViewMode.grid;
  int _slideDirection = 1;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: MediaDomain.values.length,
      vsync: this,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double topInset = MediaQuery.paddingOf(context).top;
    final AsyncValue<List<LibraryEntry>> libraryAsync = ref.watch(
      libraryProvider,
    );

    return RefreshIndicator(
      edgeOffset: topInset,
      onRefresh: _refresh,
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverAppBar(
            pinned: true,
            title: const Text('Library'),
            bottom: TabBar(
              controller: _tabController,
              tabs: [
                for (final MediaDomain domain in MediaDomain.values)
                  Tab(text: domain.label),
              ],
              onTap: (int index) {
                final MediaDomain next = MediaDomain.values[index];
                if (next == _domain) {
                  return;
                }
                HapticFeedback.selectionClick();
                setState(() {
                  _slideDirection = index > _domain.index ? 1 : -1;
                  _domain = next;
                });
              },
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                itemCount: LibraryTrackingStatus.values.length + 1,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (BuildContext context, int index) {
                  final LibraryTrackingStatus? status = index == 0
                      ? null
                      : LibraryTrackingStatus.values[index - 1];
                  final bool selected = status == _statusFilter;
                  final String label = status == null
                      ? 'All'
                      : status.labelFor(_domain);
                  return ChoiceChip(
                    label: Text(label),
                    selected: selected,
                    onSelected: (_) {
                      if (selected) {
                        return;
                      }
                      HapticFeedback.selectionClick();
                      setState(() => _statusFilter = status);
                    },
                  );
                },
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: MenuAnchor(
                      menuChildren: [
                        for (final LibrarySort sort in LibrarySort.values)
                          MenuItemButton(
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              setState(() => _sort = sort);
                            },
                            child: Text(sort.label),
                          ),
                      ],
                      builder:
                          (
                            BuildContext context,
                            MenuController controller,
                            Widget? child,
                          ) {
                            return FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                              ),
                              onPressed: () {
                                if (controller.isOpen) {
                                  controller.close();
                                } else {
                                  controller.open();
                                }
                              },
                              icon: const Icon(Icons.sort_rounded),
                              label: Text(
                                _sort.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          },
                    ),
                  ),
                  const SizedBox(width: 10),
                  _ViewModeSwitcher(
                    selected: _viewMode,
                    onChanged: (LibraryViewMode mode) {
                      HapticFeedback.selectionClick();
                      setState(() => _viewMode = mode);
                    },
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: AnimatedSwitcher(
              duration: Durations.medium2,
              switchInCurve: Easing.emphasizedDecelerate,
              switchOutCurve: Easing.emphasizedAccelerate,
              layoutBuilder:
                  (Widget? currentChild, List<Widget> previousChildren) =>
                      Stack(
                        alignment: Alignment.topCenter,
                        children: [...previousChildren, ?currentChild],
                      ),
              transitionBuilder: (Widget child, Animation<double> animation) {
                final Animation<Offset> slide = Tween<Offset>(
                  begin: Offset(0.14 * _slideDirection, 0),
                  end: Offset.zero,
                ).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(position: slide, child: child),
                );
              },
              child: KeyedSubtree(
                key: ValueKey<String>(
                  '${_domain.name}|${_statusFilter?.name ?? 'all'}|${_sort.name}|${_viewMode.name}',
                ),
                child: _buildContent(context, libraryAsync),
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],
      ),
    );
  }

  Future<void> _refresh() async {
    ref.invalidate(libraryProvider);
    try {
      await ref.read(libraryProvider.future);
    } catch (_) {}
  }

  void _openEntry(LibraryEntry entry) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DetailScreen(summary: entry.toMediaSummary()),
      ),
    );
  }

  Widget _stateView(Widget child) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.55,
      child: child,
    );
  }

  Widget _buildContent(
    BuildContext context,
    AsyncValue<List<LibraryEntry>> libraryAsync,
  ) {
    if (libraryAsync.isLoading && !libraryAsync.hasValue) {
      return _stateView(const LoadingStateView(message: 'Loading library'));
    }
    if (libraryAsync.hasError && !libraryAsync.hasValue) {
      return _stateView(
        ErrorStateView(
          message: 'Could not load library: ${libraryAsync.error}',
          onRetry: () => ref.invalidate(libraryProvider),
        ),
      );
    }
    final List<LibraryEntry> all = libraryAsync.value ?? const [];
    final bool hasDomainEntries = all.any(
      (LibraryEntry entry) => entry.domain == _domain,
    );
    if (!hasDomainEntries) {
      return _stateView(
        const EmptyStateView(
          icon: Icons.bookmark_border_rounded,
          title: 'Saved titles appear here',
          subtitle: 'Add titles from their details screen.',
        ),
      );
    }
    final List<LibraryEntry> entries = queryLibraryEntries(
      all,
      domain: _domain,
      status: _statusFilter,
      sort: _sort,
    );
    if (entries.isEmpty) {
      return _stateView(
        const EmptyStateView(
          icon: Icons.filter_alt_outlined,
          title: 'No matching titles',
          subtitle: 'Try another status filter.',
        ),
      );
    }
    return switch (_viewMode) {
      LibraryViewMode.grid => _buildGrid(context, entries),
      LibraryViewMode.list => _buildList(entries),
      LibraryViewMode.carousels => _buildCarousels(entries),
    };
  }

  Widget _buildGrid(BuildContext context, List<LibraryEntry> entries) {
    final double screenWidth = MediaQuery.sizeOf(context).width;
    final int crossAxisCount = screenWidth >= 900
        ? 5
        : screenWidth >= 640
        ? 4
        : 3;
    const double horizontalPadding = 16;
    const double crossAxisSpacing = 12;
    const double mainAxisSpacing = 16;
    const double aspectRatio = 0.68;
    final double availableWidth =
        screenWidth -
        (horizontalPadding * 2) -
        ((crossAxisCount - 1) * crossAxisSpacing);
    final double cardWidth = availableWidth / crossAxisCount;
    final double posterHeight = cardWidth / aspectRatio;
    final double textHeight = MediaQuery.textScalerOf(context).scale(64) + 18;
    final double itemHeight = posterHeight + textHeight;
    final double childAspectRatio = cardWidth / itemHeight;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        horizontalPadding,
        4,
        horizontalPadding,
        8,
      ),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: crossAxisSpacing,
        mainAxisSpacing: mainAxisSpacing,
        childAspectRatio: childAspectRatio,
      ),
      itemCount: entries.length,
      itemBuilder: (BuildContext context, int index) {
        final LibraryEntry entry = entries[index];
        return MediaCard(
          item: entry.toMediaSummary(),
          width: cardWidth,
          aspectRatio: aspectRatio,
          enableHero: true,
          onTap: () => _openEntry(entry),
        );
      },
    );
  }

  Widget _buildList(List<LibraryEntry> entries) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      itemCount: entries.length,
      itemBuilder: (BuildContext context, int index) {
        final LibraryEntry entry = entries[index];
        return Padding(
          padding: EdgeInsets.only(
            bottom: index == entries.length - 1 ? 0 : 12,
          ),
          child: _LibraryListTile(entry: entry, onTap: () => _openEntry(entry)),
        );
      },
    );
  }

  Widget _buildCarousels(List<LibraryEntry> entries) {
    final Map<LibraryTrackingStatus, List<LibraryEntry>> groups =
        groupLibraryEntriesByStatus(entries);
    final Map<String, LibraryEntry> byKey = {
      for (final LibraryEntry entry in entries) entry.key: entry,
    };
    return Column(
      children: [
        for (final MapEntry<LibraryTrackingStatus, List<LibraryEntry>> group
            in groups.entries)
          MediaCarousel(
            title: group.key.labelFor(_domain),
            items: [
              for (final LibraryEntry entry in group.value)
                entry.toMediaSummary(),
            ],
            enableHero: true,
            onItemTap: (MediaSummary summary) {
              final LibraryEntry? entry =
                  byKey[libraryEntryKey(
                    domain: summary.domain,
                    provider: summary.provider,
                    catalogId: summary.id,
                  )];
              if (entry != null) {
                _openEntry(entry);
              }
            },
          ),
      ],
    );
  }
}

class _ViewModeSwitcher extends StatelessWidget {
  const _ViewModeSwitcher({required this.selected, required this.onChanged});

  final LibraryViewMode selected;
  final ValueChanged<LibraryViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<LibraryViewMode>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(44, 40),
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      segments: [
        for (final LibraryViewMode mode in LibraryViewMode.values)
          ButtonSegment<LibraryViewMode>(
            value: mode,
            icon: Tooltip(message: mode.tooltip, child: Icon(_iconFor(mode))),
          ),
      ],
      selected: {selected},
      onSelectionChanged: (Set<LibraryViewMode> values) {
        if (values.isNotEmpty) {
          onChanged(values.first);
        }
      },
    );
  }

  IconData _iconFor(LibraryViewMode mode) {
    return switch (mode) {
      LibraryViewMode.grid => Icons.grid_view_rounded,
      LibraryViewMode.list => Icons.view_list_rounded,
      LibraryViewMode.carousels => Icons.view_carousel_rounded,
    };
  }
}

class _LibraryListTile extends StatelessWidget {
  const _LibraryListTile({required this.entry, required this.onTap});

  final LibraryEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final List<String> metaParts = [
      if (entry.year != null && entry.year! > 0) '${entry.year}',
      if (entry.format != null && entry.format!.trim().isNotEmpty)
        AppFormatters.humanizeEnum(entry.format!),
    ];
    final bool isVideo = entry.domain.medium == MediaMedium.video;
    final List<Widget> chips = [
      _LibraryChip(
        label: entry.tracking.status.labelFor(entry.domain),
        background: scheme.secondaryContainer,
        foreground: scheme.onSecondaryContainer,
      ),
      if (entry.tracking.rating != null)
        _LibraryChip(
          label: '${entry.tracking.rating}/10',
          icon: Icons.star_rounded,
          background: scheme.primaryContainer,
          foreground: scheme.onPrimaryContainer,
        ),
      if (entry.showProgress && entry.tracking.progress > 0)
        _LibraryChip(
          label: '${entry.tracking.progress} ${isVideo ? 'ep' : 'ch'}',
          background: scheme.surfaceContainerHigh,
          foreground: scheme.onSurface,
        ),
      if (entry.showProgressVolumes &&
          entry.tracking.progressVolumes != null &&
          entry.tracking.progressVolumes! > 0)
        _LibraryChip(
          label: '${entry.tracking.progressVolumes} vol',
          background: scheme.surfaceContainerHigh,
          foreground: scheme.onSurface,
        ),
    ];

    return Card.filled(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 62,
                height: 88,
                child: Hero(
                  tag: entry.toMediaSummary().heroTag,
                  transitionOnUserGestures: true,
                  child: MediaImage(
                    url: entry.coverUrl,
                    width: 62,
                    height: 88,
                    memCacheWidth: 186,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium?.copyWith(height: 1.2),
                    ),
                    if (metaParts.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        metaParts.join(' · '),
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (chips.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(spacing: 6, runSpacing: 6, children: chips),
                    ],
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

class _LibraryChip extends StatelessWidget {
  const _LibraryChip({
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: foreground),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: text.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
