import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../catalogs/catalog_registry.dart';
import '../../core/catalog_provider.dart';
import '../../core/enums.dart';
import '../../core/models.dart';
import '../../core/network.dart';
import '../../storage/data_scopes.dart';
import '../../sync/sync_providers.dart';
import '../../tracker/hardcover_tracker_models.dart';
import '../../tracker/hardcover_tracker_providers.dart';
import '../../widgets/expressive_loader.dart';
import '../../widgets/hero_banner.dart';
import '../../widgets/media_card.dart';
import '../../widgets/media_carousel.dart';
import '../../widgets/state_views.dart';
import '../../widgets/suhama_search_field.dart';
import '../../widgets/suhama_tab_header.dart';
import '../../widgets/suhama_adaptive.dart';
import '../detail/detail_screen.dart';
import '../settings/trackers_screen.dart';
import '../../theme/suhama_scroll.dart';
import '../../theme/suhama_tokens.dart';

Widget _browseFadeTransition(Widget child, Animation<double> animation) {
  return FadeTransition(opacity: animation, child: child);
}

class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({
    super.key,
    required this.domain,
    required this.active,
    required this.onOpenHistory,
    required this.onOpenExtensions,
    required this.onOpenSettings,
  });

  final MediaDomain domain;
  final bool active;
  final VoidCallback onOpenHistory;
  final VoidCallback onOpenExtensions;
  final VoidCallback onOpenSettings;

  @override
  ConsumerState<BrowseScreen> createState() => BrowseScreenState();
}

class BrowseScreenState extends ConsumerState<BrowseScreen> {
  static const String _catalogPrefKey = 'books_catalog';

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  Timer? _debounce;
  CatalogFilter _selectedFilter = CatalogFilter.all;
  String _catalogProvider = 'AniList';
  String _debouncedQuery = '';
  final List<MediaSummary> _searchExtraItems = [];
  bool _searchHasMore = false;
  bool _searchExtrasLoaded = false;
  bool _loadingMoreSearch = false;
  String? _searchMoreError;
  int _searchNextPage = 2;
  int _searchRequestToken = 0;

  @override
  void initState() {
    super.initState();
    _catalogProvider = defaultCatalogProviderFor(widget.domain);
    if (widget.domain == MediaDomain.books) {
      _loadCatalogProvider();
    }
  }

  Future<void> _loadCatalogProvider() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!mounted) {
      return;
    }
    final String? saved = prefs.getString(_catalogPrefKey);
    final List<String> options = catalogProvidersFor(widget.domain);
    if (saved != null && options.contains(saved) && saved != _catalogProvider) {
      setState(() => _catalogProvider = saved);
    }
  }

  Future<void> _saveCatalogProvider(String provider) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_catalogPrefKey, provider);
    if (mounted) {
      ref
          .read(syncControllerProvider.notifier)
          .scheduleScopeChange(DataScope.browseUi);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _resetSearchPagination() {
    _searchExtraItems.clear();
    _searchHasMore = false;
    _searchExtrasLoaded = false;
    _loadingMoreSearch = false;
    _searchMoreError = null;
    _searchNextPage = 2;
    _searchRequestToken += 1;
  }

  void focusSearch() {
    _searchFocusNode.requestFocus();
  }

  void _setSearchQuery(String query) {
    _debouncedQuery = query;
    _resetSearchPagination();
  }

  void _onQueryChanged(String raw) {
    setState(() {});
    _debounce?.cancel();
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      if (_debouncedQuery.isNotEmpty) {
        setState(() => _setSearchQuery(''));
      }
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) {
        return;
      }
      setState(() => _setSearchQuery(trimmed));
    });
  }

  void _onQuerySubmitted(String raw) {
    _debounce?.cancel();
    final String trimmed = raw.trim();
    if (trimmed == _debouncedQuery) {
      return;
    }
    setState(() => _setSearchQuery(trimmed));
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    setState(() => _setSearchQuery(''));
  }

  void _openDetail(MediaSummary item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => DetailScreen(summary: item)),
    );
  }

  Future<void> _refresh(CatalogFilter activeFilter, String providerName) async {
    final bool isHardcover = providerName == 'Hardcover';
    if (isHardcover &&
        !(ref.read(hardcoverAuthProvider).value?.isLoggedIn ?? false)) {
      return;
    }
    try {
      if (_debouncedQuery.isEmpty) {
        final key = (
          domain: widget.domain,
          provider: providerName,
          filter: activeFilter,
        );
        ref.invalidate(browseFeedProvider(key));
        await ref.read(browseFeedProvider(key).future);
      } else {
        final key = (
          domain: widget.domain,
          provider: providerName,
          query: _debouncedQuery,
          filter: activeFilter,
          page: 1,
        );
        if (mounted) {
          setState(_resetSearchPagination);
        }
        ref.invalidate(searchResultsProvider(key));
        await ref.read(searchResultsProvider(key).future);
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not refresh: ${describeAppError(error)}'),
        ),
      );
    }
  }

  void _selectCatalogProvider(String provider) {
    if (provider == _catalogProvider) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _catalogProvider = provider;
      _selectedFilter = CatalogFilter.all;
      _resetSearchPagination();
    });
    _saveCatalogProvider(provider);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<String> providerOptions = catalogProvidersFor(widget.domain);
    final String providerName = providerOptions.contains(_catalogProvider)
        ? _catalogProvider
        : providerOptions.first;
    final CatalogProvider provider = ref.watch(
      catalogProviderFor((domain: widget.domain, provider: providerName)),
    );
    final AsyncValue<HardcoverAuthState> hardcoverAuthAsync = ref.watch(
      hardcoverAuthProvider,
    );
    final HardcoverAuthState hardcoverAuth =
        hardcoverAuthAsync.value ?? HardcoverAuthState.loggedOut;
    final bool hardcoverSelected = providerName == 'Hardcover';
    final bool hardcoverLoading =
        hardcoverSelected &&
        hardcoverAuthAsync.isLoading &&
        !hardcoverAuthAsync.hasValue;
    final bool hardcoverConnected =
        !hardcoverSelected || hardcoverAuth.isLoggedIn;
    final List<CatalogFilter> filters = provider.supportedFilters;
    final CatalogFilter activeFilter = filters.contains(_selectedFilter)
        ? _selectedFilter
        : (filters.isNotEmpty ? filters.first : CatalogFilter.all);

    final bool isSearching = _debouncedQuery.isNotEmpty;
    final double topInset = MediaQuery.paddingOf(context).top;

    return SuhamaAdaptiveContent(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double contentWidth = constraints.maxWidth;
          return RefreshIndicator(
            color: scheme.primary,
            backgroundColor: scheme.surfaceContainerHigh,
            edgeOffset: topInset,
            displacement: 32,
            onRefresh: () => _refresh(activeFilter, providerName),
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: suhamaAlwaysScrollablePhysics(context),
              slivers: [
                SuhamaTabHeader(
                  onOpenHistory: widget.onOpenHistory,
                  onOpenExtensions: widget.onOpenExtensions,
                  onOpenSettings: widget.onOpenSettings,
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                    child: SuhamaSearchField(
                      controller: _searchController,
                      focusNode: _searchFocusNode,
                      hintText: widget.domain.searchHint,
                      onChanged: _onQueryChanged,
                      onSubmitted: _onQuerySubmitted,
                      onClear: _clearSearch,
                    ),
                  ),
                ),
                if (providerOptions.length > 1)
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 48,
                      child: SuhamaHorizontalScroll(
                        builder:
                            (BuildContext context, ScrollController scroll) {
                              return ListView.separated(
                                controller: scroll,
                                scrollDirection: Axis.horizontal,
                                physics: suhamaScrollPhysics(context),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 4,
                                ),
                                itemCount: providerOptions.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 8),
                                itemBuilder: (context, index) {
                                  final String option = providerOptions[index];
                                  final bool selected = option == providerName;
                                  return ChoiceChip(
                                    label: Text(option),
                                    selected: selected,
                                    showCheckmark: false,
                                    chipAnimationStyle: SuhamaMotion.instant,
                                    onSelected: (_) =>
                                        _selectCatalogProvider(option),
                                  );
                                },
                              );
                            },
                      ),
                    ),
                  ),
                if (filters.isNotEmpty)
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 48,
                      child: SuhamaHorizontalScroll(
                        builder:
                            (BuildContext context, ScrollController scroll) {
                              return ListView.separated(
                                controller: scroll,
                                scrollDirection: Axis.horizontal,
                                physics: suhamaScrollPhysics(context),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 4,
                                ),
                                itemCount: filters.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 8),
                                itemBuilder: (context, index) {
                                  final CatalogFilter filter = filters[index];
                                  final bool selected = filter == activeFilter;
                                  return ChoiceChip(
                                    label: Text(filter.label),
                                    selected: selected,
                                    showCheckmark: false,
                                    chipAnimationStyle: SuhamaMotion.instant,
                                    onSelected: (_) {
                                      if (selected) {
                                        return;
                                      }
                                      HapticFeedback.selectionClick();
                                      setState(() {
                                        _selectedFilter = filter;
                                        _resetSearchPagination();
                                      });
                                    },
                                  );
                                },
                              );
                            },
                      ),
                    ),
                  ),
                if (hardcoverLoading)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: LoadingStateView(
                      message: 'Checking Hardcover account',
                    ),
                  )
                else if (!hardcoverConnected)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyStateView(
                      icon: Icons.lock_outline_rounded,
                      title: 'Hardcover not connected',
                      subtitle:
                          hardcoverAuth.errorMessage ??
                          'Log in to Hardcover in settings',
                      actionLabel: 'Go to settings',
                      onAction: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const TrackersScreen(),
                          ),
                        );
                      },
                    ),
                  )
                else if (isSearching)
                  ..._buildSearchSlivers(
                    context,
                    activeFilter,
                    providerName,
                    contentWidth,
                  )
                else
                  ..._buildFeedSlivers(context, activeFilter, providerName),
                const SliverToBoxAdapter(child: SizedBox(height: 28)),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _buildFeedSlivers(
    BuildContext context,
    CatalogFilter activeFilter,
    String providerName,
  ) {
    final key = (
      domain: widget.domain,
      provider: providerName,
      filter: activeFilter,
    );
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
            title: 'Could not load catalog',
            message: describeAppError(feedAsync.error!),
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
      SliverToBoxAdapter(
        child: AnimatedSize(
          duration: SuhamaMotion.medium,
          curve: SuhamaMotion.enter,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: SuhamaMotion.fast,
            switchInCurve: SuhamaMotion.enter,
            switchOutCurve: SuhamaMotion.exit,
            transitionBuilder: _browseFadeTransition,
            child: showWavy
                ? const Padding(
                    key: ValueKey<String>('wavy-visible'),
                    padding: EdgeInsets.fromLTRB(16, 6, 16, 2),
                    child: ExpressiveWavyBar(),
                  )
                : const SizedBox.shrink(key: ValueKey<String>('wavy-hidden')),
          ),
        ),
      ),
      if (feed.featured.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: HeroBannerCarousel(
              items: feed.featured,
              onItemTap: _openDetail,
              active: widget.active,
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
    String providerName,
    double contentWidth,
  ) {
    final key = (
      domain: widget.domain,
      provider: providerName,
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
            title: 'Could not search catalog',
            message: describeAppError(searchAsync.error!),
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
    final double screenWidth = contentWidth;
    final int crossAxisCount = screenWidth >= 1200
        ? 6
        : screenWidth >= 900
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

    final List<MediaSummary> items = [...response.items, ..._searchExtraItems];
    final bool hasMore = _searchExtrasLoaded
        ? _searchHasMore
        : response.hasMore;
    final Set<String> seenHeroTags = <String>{};
    final List<bool> heroFlags = List<bool>.generate(
      items.length,
      (index) => seenHeroTags.add(items[index].heroTag),
    );

    return [
      if (searchAsync.isLoading)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 6, 16, 2),
            child: ExpressiveWavyBar(),
          ),
        ),
      if (response.notice != null && response.notice!.trim().isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: SuhamaRadii.lg,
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
                      response.notice!.trim(),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      if (items.isEmpty)
        const SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyStateView(
            icon: Icons.search_off_rounded,
            title: 'No matching results',
            subtitle: 'Try another title or filter',
          ),
        )
      else ...[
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
              final MediaSummary item = items[index];
              return MediaCard(
                item: item,
                width: cardWidth,
                aspectRatio: aspectRatio,
                enableHero: heroFlags[index],
                onTap: () => _openDetail(item),
              );
            }, childCount: items.length),
          ),
        ),
        SliverToBoxAdapter(
          child: AnimatedSize(
            duration: SuhamaMotion.medium,
            curve: SuhamaMotion.enter,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: SuhamaMotion.fast,
              switchInCurve: SuhamaMotion.enter,
              switchOutCurve: SuhamaMotion.exit,
              transitionBuilder: _browseFadeTransition,
              child: _loadingMoreSearch || _searchMoreError != null || hasMore
                  ? Padding(
                      key: ValueKey<String>(
                        _loadingMoreSearch
                            ? 'footer-loading'
                            : _searchMoreError != null
                            ? 'footer-error'
                            : 'footer-load-more',
                      ),
                      padding: const EdgeInsets.fromLTRB(
                        horizontalPadding,
                        SuhamaSpacing.sm,
                        horizontalPadding,
                        SuhamaSpacing.xxl,
                      ),
                      child: _buildSearchFooter(
                        activeFilter,
                        providerName,
                        hasMore,
                      ),
                    )
                  : const SizedBox.shrink(
                      key: ValueKey<String>('footer-hidden'),
                    ),
            ),
          ),
        ),
      ],
    ];
  }

  Widget _buildSearchFooter(
    CatalogFilter activeFilter,
    String providerName,
    bool hasMore,
  ) {
    if (_loadingMoreSearch) {
      return const Center(child: ExpressiveLoader(contained: true, size: 28));
    }
    if (_searchMoreError != null) {
      final ThemeData theme = Theme.of(context);
      return Column(
        children: [
          Text(
            'Could not load more: ${_searchMoreError!}',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: SuhamaSpacing.sm),
          TextButton(
            onPressed: () => _loadMoreSearch(activeFilter, providerName),
            child: const Text('Retry'),
          ),
        ],
      );
    }
    if (hasMore) {
      return Center(
        child: OutlinedButton(
          onPressed: () => _loadMoreSearch(activeFilter, providerName),
          child: const Text('Load more'),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Future<void> _loadMoreSearch(
    CatalogFilter activeFilter,
    String providerName,
  ) async {
    if (_loadingMoreSearch || _debouncedQuery.isEmpty) {
      return;
    }
    final int token = _searchRequestToken;
    final String query = _debouncedQuery;
    final int nextPage = _searchNextPage;
    final key = (
      domain: widget.domain,
      provider: providerName,
      query: query,
      filter: activeFilter,
      page: nextPage,
    );
    setState(() {
      _loadingMoreSearch = true;
      _searchMoreError = null;
    });
    try {
      ref.invalidate(searchResultsProvider(key));
      final SearchResponse response = await ref.read(
        searchResultsProvider(key).future,
      );
      if (!mounted || token != _searchRequestToken) {
        return;
      }
      setState(() {
        _searchExtraItems.addAll(response.items);
        _searchNextPage = nextPage + 1;
        _searchExtrasLoaded = true;
        _searchHasMore = response.hasMore;
        _loadingMoreSearch = false;
      });
    } catch (error) {
      if (!mounted || token != _searchRequestToken) {
        return;
      }
      setState(() {
        _loadingMoreSearch = false;
        _searchMoreError = describeAppError(error);
      });
    }
  }

  bool _isTopRatedSection(MediaSection section) {
    final String id = section.id.toLowerCase();
    final String title = section.title.toLowerCase();
    return id.contains('top') || title.contains('top rated');
  }
}
