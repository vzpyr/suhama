import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../catalogs/catalog_registry.dart';
import '../../core/catalog_provider.dart';
import '../../core/enums.dart';
import '../../core/models.dart';
import '../../widgets/expressive_loader.dart';
import '../../widgets/hero_banner.dart';
import '../../widgets/media_card.dart';
import '../../widgets/media_carousel.dart';
import '../../widgets/state_views.dart';
import '../detail/detail_screen.dart';

class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({
    super.key,
    required this.domain,
    required this.onOpenSources,
    required this.onOpenSettings,
  });

  final MediaDomain domain;
  final VoidCallback onOpenSources;
  final VoidCallback onOpenSettings;

  @override
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends ConsumerState<BrowseScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  Timer? _debounce;
  CatalogFilter _selectedFilter = CatalogFilter.all;
  String _debouncedQuery = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onQueryChanged(String raw) {
    setState(() {});
    _debounce?.cancel();
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      if (_debouncedQuery.isNotEmpty) {
        setState(() => _debouncedQuery = '');
      }
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) {
        return;
      }
      setState(() => _debouncedQuery = trimmed);
    });
  }

  void _onQuerySubmitted(String raw) {
    _debounce?.cancel();
    final String trimmed = raw.trim();
    setState(() => _debouncedQuery = trimmed);
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    setState(() => _debouncedQuery = '');
  }

  void _openDetail(MediaSummary item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => DetailScreen(summary: item)),
    );
  }

  Future<void> _refresh(CatalogFilter activeFilter) async {
    try {
      if (_debouncedQuery.isEmpty) {
        final key = (domain: widget.domain, filter: activeFilter);
        ref.invalidate(browseFeedProvider(key));
        await ref.read(browseFeedProvider(key).future);
      } else {
        final key = (
          domain: widget.domain,
          query: _debouncedQuery,
          filter: activeFilter,
          page: 1,
        );
        ref.invalidate(searchResultsProvider(key));
        await ref.read(searchResultsProvider(key).future);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final CatalogProvider provider = ref.watch(
      catalogProviderFor(widget.domain),
    );
    final List<CatalogFilter> filters = provider.supportedFilters;
    final CatalogFilter activeFilter = filters.contains(_selectedFilter)
        ? _selectedFilter
        : (filters.isNotEmpty ? filters.first : CatalogFilter.all);

    final bool isSearching = _debouncedQuery.isNotEmpty;

    return RefreshIndicator(
      color: scheme.primary,
      backgroundColor: scheme.surfaceContainerHigh,
      onRefresh: () => _refresh(activeFilter),
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverAppBar(
            floating: true,
            snap: true,
            titleSpacing: 16,
            toolbarHeight: 64,
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    widget.domain.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    widget.domain.catalogAttribution,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Sources',
                onPressed: widget.onOpenSources,
                icon: const Icon(Icons.extension_outlined),
              ),
              IconButton(
                tooltip: 'Settings',
                onPressed: widget.onOpenSettings,
                icon: const Icon(Icons.settings_outlined),
              ),
              const SizedBox(width: 4),
            ],
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: SearchBar(
                controller: _searchController,
                focusNode: _searchFocusNode,
                hintText: widget.domain.searchHint,
                textInputAction: TextInputAction.search,
                leading: const Icon(Icons.search_rounded),
                onChanged: _onQueryChanged,
                onSubmitted: _onQuerySubmitted,
                trailing: [
                  if (_searchController.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Clear search',
                      onPressed: _clearSearch,
                      icon: const Icon(Icons.close_rounded),
                    ),
                ],
              ),
            ),
          ),
          if (filters.isNotEmpty)
            SliverToBoxAdapter(
              child: SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  itemCount: filters.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final CatalogFilter filter = filters[index];
                    final bool selected = filter == activeFilter;
                    return ChoiceChip(
                      label: Text(filter.label),
                      selected: selected,
                      showCheckmark: false,
                      onSelected: (_) {
                        if (selected) {
                          return;
                        }
                        HapticFeedback.selectionClick();
                        setState(() => _selectedFilter = filter);
                      },
                    );
                  },
                ),
              ),
            ),
          if (isSearching)
            ..._buildSearchSlivers(context, activeFilter)
          else
            ..._buildFeedSlivers(context, activeFilter),
          const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],
      ),
    );
  }

  List<Widget> _buildFeedSlivers(
    BuildContext context,
    CatalogFilter activeFilter,
  ) {
    final key = (domain: widget.domain, filter: activeFilter);
    final AsyncValue<BrowseFeed> feedAsync = ref.watch(browseFeedProvider(key));

    if (feedAsync.isLoading && !feedAsync.hasValue) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: LoadingStateView(message: 'Loading catalog'),
        ),
      ];
    }

    if (feedAsync.hasError && !feedAsync.hasValue) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: ErrorStateView(
            message: 'Could not load data: ${feedAsync.error}',
            onRetry: () => ref.invalidate(browseFeedProvider(key)),
          ),
        ),
      ];
    }

    final BrowseFeed? feed = feedAsync.value;
    if (feed == null) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyStateView(
            icon: Icons.explore_outlined,
            title: 'No titles available',
          ),
        ),
      ];
    }

    final Set<String> seenHeroTags = <String>{};
    final bool showWavy = feedAsync.isLoading;

    return [
      if (showWavy)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 6, 16, 2),
            child: ExpressiveWavyBar(),
          ),
        ),
      if (feed.featured.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: HeroBannerCarousel(
              items: feed.featured,
              onItemTap: _openDetail,
            ),
          ),
        ),
      for (final MediaSection section in feed.sections)
        if (section.items.isNotEmpty)
          SliverToBoxAdapter(
            child: MediaCarousel(
              title: section.title,
              items: section.items,
              showRanks: _isTopRatedSection(section),
              seenHeroTags: seenHeroTags,
              onItemTap: _openDetail,
            ),
          ),
      if (feed.featured.isEmpty &&
          feed.sections.every((section) => section.items.isEmpty))
        const SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyStateView(
            icon: Icons.explore_outlined,
            title: 'No titles available',
          ),
        ),
    ];
  }

  List<Widget> _buildSearchSlivers(
    BuildContext context,
    CatalogFilter activeFilter,
  ) {
    final key = (
      domain: widget.domain,
      query: _debouncedQuery,
      filter: activeFilter,
      page: 1,
    );
    final AsyncValue<SearchResponse> searchAsync = ref.watch(
      searchResultsProvider(key),
    );

    if (searchAsync.isLoading && !searchAsync.hasValue) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: LoadingStateView(message: 'Searching'),
        ),
      ];
    }

    if (searchAsync.hasError && !searchAsync.hasValue) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: ErrorStateView(
            message: 'Could not load data: ${searchAsync.error}',
            onRetry: () => ref.invalidate(searchResultsProvider(key)),
          ),
        ),
      ];
    }

    final SearchResponse? response = searchAsync.value;
    if (response == null) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyStateView(
            icon: Icons.search_off_rounded,
            title: 'No matching results',
          ),
        ),
      ];
    }

    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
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

    final Set<String> seenHeroTags = <String>{};
    final List<bool> heroFlags = List<bool>.generate(
      response.items.length,
      (index) => seenHeroTags.add(response.items[index].heroTag),
    );

    return [
      if (searchAsync.isLoading)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 6, 16, 2),
            child: ExpressiveWavyBar(),
          ),
        ),
      if (response.isPartialLocal)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 20,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      response.notice?.trim().isNotEmpty == true
                          ? response.notice!.trim()
                          : 'Showing partial local results',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: widget.onOpenSettings,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                    ),
                    child: const Text('Sign in'),
                  ),
                ],
              ),
            ),
          ),
        ),
      if (response.items.isEmpty)
        const SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyStateView(
            icon: Icons.search_off_rounded,
            title: 'No matching results',
            subtitle: 'Try another title or filter',
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            horizontalPadding,
            14,
            horizontalPadding,
            8,
          ),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: crossAxisSpacing,
              mainAxisSpacing: mainAxisSpacing,
              childAspectRatio: childAspectRatio,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final MediaSummary item = response.items[index];
              return MediaCard(
                item: item,
                width: cardWidth,
                aspectRatio: aspectRatio,
                enableHero: heroFlags[index],
                onTap: () => _openDetail(item),
              );
            }, childCount: response.items.length),
          ),
        ),
    ];
  }

  bool _isTopRatedSection(MediaSection section) {
    final String id = section.id.toLowerCase();
    final String title = section.title.toLowerCase();
    return id.contains('top') || title.contains('top rated');
  }
}
