import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/enums.dart';
import '../../core/formatters.dart';
import '../../core/models.dart';
import '../../core/network.dart';
import '../../library/library_models.dart';
import '../../library/library_providers.dart';
import '../../library/library_queries.dart';
import '../../tracker/anilist_tracker_client.dart';
import '../../tracker/anilist_tracker_models.dart';
import '../../tracker/anilist_tracker_providers.dart';
import '../../tracker/simkl_tracker_client.dart';
import '../../tracker/simkl_tracker_models.dart';
import '../../tracker/simkl_tracker_providers.dart';
import '../../widgets/media_card.dart';
import '../../widgets/media_carousel.dart';
import '../../widgets/media_image.dart';
import '../../widgets/state_views.dart';
import '../../widgets/suhama_tab_header.dart';
import '../../theme/suhama_tokens.dart';
import '../detail/detail_screen.dart';
import '../settings/trackers_screen.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({
    super.key,
    required this.onOpenHistory,
    required this.onOpenExtensions,
    required this.onOpenSettings,
  });

  final VoidCallback onOpenHistory;
  final VoidCallback onOpenExtensions;
  final VoidCallback onOpenSettings;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen>
    with SingleTickerProviderStateMixin {
  static const String _sourcePrefKey = 'library_source';
  static const String _domainPrefKey = 'library_domain';
  static const String _statusFilterPrefKey = 'library_status_filter';
  static const String _sortPrefKey = 'library_sort';
  static const String _viewModePrefKey = 'library_view_mode';

  late final TabController _tabController;
  LibrarySource _source = LibrarySource.local;
  bool _sourceChosen = false;
  MediaDomain _domain = MediaDomain.anime;
  bool _domainChosen = false;
  LibraryTrackingStatus? _statusFilter;
  bool _statusFilterChosen = false;
  LibrarySort _sort = LibrarySort.updated;
  bool _sortChosen = false;
  LibraryViewMode _viewMode = LibraryViewMode.grid;
  bool _viewModeChosen = false;
  int _slideDirection = 1;

  bool get _isMangaDomain =>
      _domain == MediaDomain.manga || _domain == MediaDomain.novels;

  bool get _isSimklDomain => _domain == MediaDomain.tv;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: MediaDomain.values.length,
      vsync: this,
    );
    _loadSavedState();
  }

  T? _enumByName<T extends Enum>(List<T> values, String? name) {
    if (name == null) {
      return null;
    }
    for (final T value in values) {
      if (value.name == name) {
        return value;
      }
    }
    return null;
  }

  Future<void> _loadSavedState() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!mounted) {
      return;
    }
    final LibrarySource? savedSource = _enumByName(
      LibrarySource.values,
      prefs.getString(_sourcePrefKey),
    );
    final MediaDomain? savedDomain = _enumByName(
      MediaDomain.values,
      prefs.getString(_domainPrefKey),
    );
    final bool hasSavedStatus = prefs.containsKey(_statusFilterPrefKey);
    final LibraryTrackingStatus? savedStatus = hasSavedStatus
        ? _enumByName(
            LibraryTrackingStatus.values,
            prefs.getString(_statusFilterPrefKey),
          )
        : null;
    final LibrarySort? savedSort = _enumByName(
      LibrarySort.values,
      prefs.getString(_sortPrefKey),
    );
    final LibraryViewMode? savedViewMode = _enumByName(
      LibraryViewMode.values,
      prefs.getString(_viewModePrefKey),
    );

    bool changed = false;
    if (!_sourceChosen && savedSource != null && savedSource != _source) {
      _source = savedSource;
      changed = true;
    }
    if (!_domainChosen && savedDomain != null && savedDomain != _domain) {
      _domain = savedDomain;
      _tabController.index = savedDomain.index;
      changed = true;
    }
    if (!_statusFilterChosen &&
        hasSavedStatus &&
        savedStatus != _statusFilter) {
      _statusFilter = savedStatus;
      changed = true;
    }
    if (!_sortChosen && savedSort != null && savedSort != _sort) {
      _sort = savedSort;
      changed = true;
    }
    if (!_viewModeChosen &&
        savedViewMode != null &&
        savedViewMode != _viewMode) {
      _viewMode = savedViewMode;
      changed = true;
    }
    if (changed) {
      setState(() {});
    }
  }

  Future<void> _saveStringPref(String key, String? value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (value == null) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, value);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double topInset = MediaQuery.paddingOf(context).top;
    final AsyncValue<List<LibraryEntry>> libraryAsync = ref.watch(
      libraryProvider,
    );
    final bool isRemote = _source == LibrarySource.remote;
    final bool isSimklRemote = isRemote && _isSimklDomain;
    final bool isAniListRemote = isRemote && !_isSimklDomain;
    final AsyncValue<AniListAuthState>? anilistAuthAsync = isAniListRemote
        ? ref.watch(anilistAuthProvider)
        : null;
    final AniListAuthState anilistAuth =
        anilistAuthAsync?.value ?? AniListAuthState.loggedOut;
    final AsyncValue<SimklAuthState>? simklAuthAsync = isSimklRemote
        ? ref.watch(simklAuthProvider)
        : null;
    final SimklAuthState simklAuth =
        simklAuthAsync?.value ?? SimklAuthState.loggedOut;
    final bool showAniListControls =
        isAniListRemote && anilistAuth.isLoggedIn && anilistAuth.viewer != null;
    final bool showSimklControls =
        isSimklRemote && simklAuth.isLoggedIn && simklAuth.viewer != null;
    final bool showControls =
        !isRemote || showAniListControls || showSimklControls;
    final AsyncValue<List<AniListCollectionItem>>? anilistRemoteAsync =
        showAniListControls
        ? ref.watch(anilistCollectionProvider(_isMangaDomain))
        : null;
    final AsyncValue<List<SimklCollectionItem>>? simklRemoteAsync =
        showSimklControls ? ref.watch(simklCollectionProvider) : null;

    return RefreshIndicator(
      color: scheme.primary,
      backgroundColor: scheme.surfaceContainerHigh,
      edgeOffset: topInset,
      displacement: 32,
      onRefresh: _refresh,
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SuhamaTabHeader(
            onOpenHistory: widget.onOpenHistory,
            onOpenExtensions: widget.onOpenExtensions,
            onOpenSettings: widget.onOpenSettings,
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                SuhamaSpacing.lg,
                SuhamaSpacing.xs,
                SuhamaSpacing.lg,
                SuhamaSpacing.sm,
              ),
              child: _SourceSwitcher(
                selected: _source,
                onChanged: (LibrarySource next) {
                  if (next == _source) {
                    return;
                  }
                  HapticFeedback.selectionClick();
                  _sourceChosen = true;
                  setState(() {
                    _slideDirection = next == LibrarySource.remote ? 1 : -1;
                    _source = next;
                  });
                  _saveStringPref(_sourcePrefKey, next.name);
                },
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Container(
                height: 46,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: SuhamaRadii.pill,
                ),
                child: TabBar(
                  controller: _tabController,
                  indicator: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: SuhamaRadii.pill,
                  ),
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  labelColor: scheme.onSecondaryContainer,
                  unselectedLabelColor: scheme.onSurfaceVariant,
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
                    _domainChosen = true;
                    setState(() {
                      _slideDirection = index > _domain.index ? 1 : -1;
                      _domain = next;
                    });
                    _saveStringPref(_domainPrefKey, next.name);
                  },
                ),
              ),
            ),
          ),
          if (showControls) ...[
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
                      showCheckmark: false,
                      chipAnimationStyle: SuhamaMotion.instant,
                      onSelected: (_) {
                        if (selected) {
                          return;
                        }
                        HapticFeedback.selectionClick();
                        _statusFilterChosen = true;
                        setState(() => _statusFilter = status);
                        _saveStringPref(_statusFilterPrefKey, status?.name);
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
                      child: PopupMenuButton<LibrarySort>(
                        initialValue: _sort,
                        tooltip: '',
                        onSelected: (LibrarySort sort) {
                          HapticFeedback.selectionClick();
                          _sortChosen = true;
                          setState(() => _sort = sort);
                          _saveStringPref(_sortPrefKey, sort.name);
                        },
                        itemBuilder: (BuildContext context) => [
                          for (final LibrarySort sort in LibrarySort.values)
                            PopupMenuItem<LibrarySort>(
                              value: sort,
                              child: Text(sort.label),
                            ),
                        ],
                        child: Container(
                          height: SuhamaSizes.controlHeight,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHigh,
                            borderRadius: SuhamaRadii.md,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.sort_rounded,
                                size: 18,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _sort.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelLarge,
                                ),
                              ),
                              Icon(
                                Icons.expand_more_rounded,
                                size: 18,
                                color: scheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _ViewModeSwitcher(
                      selected: _viewMode,
                      onChanged: (LibraryViewMode mode) {
                        HapticFeedback.selectionClick();
                        _viewModeChosen = true;
                        setState(() => _viewMode = mode);
                        _saveStringPref(_viewModePrefKey, mode.name);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
          SliverToBoxAdapter(
            child: AnimatedSwitcher(
              duration: SuhamaMotion.slide,
              switchInCurve: SuhamaMotion.enter,
              switchOutCurve: SuhamaMotion.exit,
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
                  '${_source.name}|${_domain.name}|${_statusFilter?.name ?? 'all'}|${_sort.name}|${_viewMode.name}',
                ),
                child: isRemote
                    ? (isSimklRemote
                          ? _buildSimklRemoteContent(
                              context,
                              simklAuthAsync!,
                              simklRemoteAsync,
                            )
                          : _buildRemoteContent(
                              context,
                              anilistAuthAsync!,
                              anilistRemoteAsync,
                            ))
                    : _buildContent(context, libraryAsync),
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],
      ),
    );
  }

  Future<void> _refresh() async {
    if (_source == LibrarySource.local) {
      ref.invalidate(libraryProvider);
      try {
        await ref.read(libraryProvider.future);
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
      return;
    }
    if (_isSimklDomain) {
      final SimklAuthState auth =
          ref.read(simklAuthProvider).value ?? SimklAuthState.loggedOut;
      if (!auth.isLoggedIn) {
        return;
      }
      if (auth.viewer == null) {
        await ref.read(simklAuthProvider.notifier).refreshViewer();
        return;
      }
      ref.invalidate(simklCollectionProvider);
      try {
        await ref.read(simklCollectionProvider.future);
      } on SimklAuthException {
        return;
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
      return;
    }
    final AniListAuthState auth =
        ref.read(anilistAuthProvider).value ?? AniListAuthState.loggedOut;
    if (!auth.isLoggedIn) {
      return;
    }
    if (auth.viewer == null) {
      await ref.read(anilistAuthProvider.notifier).refreshViewer();
      return;
    }
    final bool isManga = _isMangaDomain;
    ref.invalidate(anilistCollectionProvider(isManga));
    try {
      await ref.read(anilistCollectionProvider(isManga).future);
    } on AniListAuthException {
      return;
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

  void _openEntry(LibraryEntry entry) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DetailScreen(summary: entry.toMediaSummary()),
      ),
    );
  }

  void _openSummary(MediaSummary summary) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => DetailScreen(summary: summary)),
    );
  }

  void _openTrackersSettings() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const TrackersScreen()));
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
          title: 'Could not load library',
          message: describeAppError(libraryAsync.error!),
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
          subtitle: 'Add titles from their details screen',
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
          subtitle: 'Try another status filter',
        ),
      );
    }
    return switch (_viewMode) {
      LibraryViewMode.grid => _buildGrid(context, entries),
      LibraryViewMode.list => _buildList(entries),
      LibraryViewMode.carousels => _buildCarousels(entries),
    };
  }

  Widget _buildRemoteContent(
    BuildContext context,
    AsyncValue<AniListAuthState> authAsync,
    AsyncValue<List<AniListCollectionItem>>? remoteAsync,
  ) {
    if (authAsync.isLoading && !authAsync.hasValue) {
      return _stateView(
        const LoadingStateView(message: 'Loading remote library'),
      );
    }
    final AniListAuthState auth = authAsync.value ?? AniListAuthState.loggedOut;
    if (!auth.isLoggedIn) {
      return _stateView(
        _RemoteAuthPrompt(
          title: auth.errorMessage ?? 'AniList not connected',
          message: auth.errorMessage != null
              ? 'Log in again in settings to view your remote library.'
              : 'Log in to AniList in settings to view your remote library.',
          onOpenSettings: _openTrackersSettings,
        ),
      );
    }
    if (auth.viewer == null) {
      return _stateView(
        ErrorStateView(
          title: 'Could not load AniList account',
          message: auth.errorMessage ?? 'Network unavailable',
          onRetry: () => ref.read(anilistAuthProvider.notifier).refreshViewer(),
        ),
      );
    }
    if (remoteAsync == null ||
        (remoteAsync.isLoading && !remoteAsync.hasValue)) {
      return _stateView(
        const LoadingStateView(message: 'Loading remote library'),
      );
    }
    if (remoteAsync.hasError && !remoteAsync.hasValue) {
      final Object error = remoteAsync.error!;
      if (error is AniListAuthException) {
        return _stateView(
          _RemoteAuthPrompt(
            title: 'Session expired or revoked',
            message: 'Log in again in settings to view your remote library.',
            onOpenSettings: _openTrackersSettings,
          ),
        );
      }
      return _stateView(
        ErrorStateView(
          title: 'Could not load remote library',
          message: describeAppError(error),
          onRetry: () =>
              ref.invalidate(anilistCollectionProvider(_isMangaDomain)),
        ),
      );
    }
    final List<AniListCollectionItem> all = remoteAsync.value ?? const [];
    final bool hasDomainItems = all.any(
      (AniListCollectionItem item) => item.summary.domain == _domain,
    );
    if (!hasDomainItems) {
      return _stateView(
        const EmptyStateView(
          icon: Icons.cloud_outlined,
          title: 'Tracked titles appear here',
          subtitle: 'Track titles from their details screen',
        ),
      );
    }
    final List<AniListCollectionItem> items = queryRemoteCollectionItems(
      all,
      domain: _domain,
      status: _statusFilter,
      sort: _sort,
    );
    if (items.isEmpty) {
      return _stateView(
        const EmptyStateView(
          icon: Icons.filter_alt_outlined,
          title: 'No matching titles',
          subtitle: 'Try another status filter',
        ),
      );
    }
    final AniListScoreFormat scoreFormat =
        auth.viewer!.mediaListOptions.scoreFormat;
    return switch (_viewMode) {
      LibraryViewMode.grid => _buildRemoteGrid(context, items),
      LibraryViewMode.list => _buildRemoteList(items, scoreFormat),
      LibraryViewMode.carousels => _buildRemoteCarousels(items),
    };
  }

  Widget _buildRemoteGrid(
    BuildContext context,
    List<AniListCollectionItem> items,
  ) {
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
      itemCount: items.length,
      itemBuilder: (BuildContext context, int index) {
        final AniListCollectionItem item = items[index];
        return MediaCard(
          item: item.summary,
          width: cardWidth,
          aspectRatio: aspectRatio,
          enableHero: false,
          onTap: () => _openSummary(item.summary),
        );
      },
    );
  }

  Widget _buildRemoteList(
    List<AniListCollectionItem> items,
    AniListScoreFormat scoreFormat,
  ) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      itemCount: items.length,
      itemBuilder: (BuildContext context, int index) {
        final AniListCollectionItem item = items[index];
        return Padding(
          padding: EdgeInsets.only(bottom: index == items.length - 1 ? 0 : 12),
          child: _RemoteListTile(
            item: item,
            scoreFormat: scoreFormat,
            onTap: () => _openSummary(item.summary),
          ),
        );
      },
    );
  }

  Widget _buildRemoteCarousels(List<AniListCollectionItem> items) {
    final Map<LibraryTrackingStatus, List<AniListCollectionItem>> groups =
        groupRemoteItemsByStatus(items);
    return Column(
      children: [
        for (final MapEntry<LibraryTrackingStatus, List<AniListCollectionItem>>
            group
            in groups.entries)
          MediaCarousel(
            title: group.key.labelFor(_domain),
            items: [
              for (final AniListCollectionItem item in group.value)
                item.summary,
            ],
            enableHero: false,
            onItemTap: _openSummary,
          ),
      ],
    );
  }

  Widget _buildSimklRemoteContent(
    BuildContext context,
    AsyncValue<SimklAuthState> authAsync,
    AsyncValue<List<SimklCollectionItem>>? remoteAsync,
  ) {
    if (authAsync.isLoading && !authAsync.hasValue) {
      return _stateView(
        const LoadingStateView(message: 'Loading remote library'),
      );
    }
    final SimklAuthState auth = authAsync.value ?? SimklAuthState.loggedOut;
    if (!auth.isLoggedIn) {
      return _stateView(
        _RemoteAuthPrompt(
          title: auth.errorMessage ?? 'Simkl not connected',
          message: auth.errorMessage != null
              ? 'Log in again in settings to view your remote library.'
              : 'Log in to Simkl in settings to view your remote library.',
          onOpenSettings: _openTrackersSettings,
        ),
      );
    }
    if (auth.viewer == null) {
      return _stateView(
        ErrorStateView(
          title: 'Could not load Simkl account',
          message: auth.errorMessage ?? 'Network unavailable',
          onRetry: () => ref.read(simklAuthProvider.notifier).refreshViewer(),
        ),
      );
    }
    if (remoteAsync == null ||
        (remoteAsync.isLoading && !remoteAsync.hasValue)) {
      return _stateView(
        const LoadingStateView(message: 'Loading remote library'),
      );
    }
    if (remoteAsync.hasError && !remoteAsync.hasValue) {
      final Object error = remoteAsync.error!;
      if (error is SimklAuthException) {
        return _stateView(
          _RemoteAuthPrompt(
            title: 'Session expired or revoked',
            message: 'Log in again in settings to view your remote library.',
            onOpenSettings: _openTrackersSettings,
          ),
        );
      }
      return _stateView(
        ErrorStateView(
          title: 'Could not load remote library',
          message: describeAppError(error),
          onRetry: () => ref.invalidate(simklCollectionProvider),
        ),
      );
    }
    final List<SimklCollectionItem> all = remoteAsync.value ?? const [];
    if (all.isEmpty) {
      return _stateView(
        const EmptyStateView(
          icon: Icons.cloud_outlined,
          title: 'Tracked titles appear here',
          subtitle: 'Track titles from their details screen',
        ),
      );
    }
    final List<SimklCollectionItem> items = querySimklCollectionItems(
      all,
      status: _statusFilter,
      sort: _sort,
    );
    if (items.isEmpty) {
      return _stateView(
        const EmptyStateView(
          icon: Icons.filter_alt_outlined,
          title: 'No matching titles',
          subtitle: 'Try another status filter',
        ),
      );
    }
    return switch (_viewMode) {
      LibraryViewMode.grid => _buildSimklGrid(context, items),
      LibraryViewMode.list => _buildSimklList(items),
      LibraryViewMode.carousels => _buildSimklCarousels(items),
    };
  }

  Widget _buildSimklGrid(
    BuildContext context,
    List<SimklCollectionItem> items,
  ) {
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
      itemCount: items.length,
      itemBuilder: (BuildContext context, int index) {
        final SimklCollectionItem item = items[index];
        return MediaCard(
          item: item.summary,
          width: cardWidth,
          aspectRatio: aspectRatio,
          enableHero: false,
          onTap: () => _openSummary(item.summary),
        );
      },
    );
  }

  Widget _buildSimklList(List<SimklCollectionItem> items) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      itemCount: items.length,
      itemBuilder: (BuildContext context, int index) {
        final SimklCollectionItem item = items[index];
        return Padding(
          padding: EdgeInsets.only(bottom: index == items.length - 1 ? 0 : 12),
          child: _SimklRemoteListTile(
            item: item,
            onTap: () => _openSummary(item.summary),
          ),
        );
      },
    );
  }

  Widget _buildSimklCarousels(List<SimklCollectionItem> items) {
    final Map<LibraryTrackingStatus, List<SimklCollectionItem>> groups =
        groupSimklItemsByStatus(items);
    return Column(
      children: [
        for (final MapEntry<LibraryTrackingStatus, List<SimklCollectionItem>>
            group
            in groups.entries)
          MediaCarousel(
            title: group.key.labelFor(_domain),
            items: [
              for (final SimklCollectionItem item in group.value) item.summary,
            ],
            enableHero: false,
            onItemTap: _openSummary,
          ),
      ],
    );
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
          enableHero: false,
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
            enableHero: false,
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

class _SourceSwitcher extends StatelessWidget {
  const _SourceSwitcher({required this.selected, required this.onChanged});

  final LibrarySource selected;
  final ValueChanged<LibrarySource> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final int selectedIndex = LibrarySource.values.indexOf(selected);

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: SuhamaRadii.pill,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(SuhamaSpacing.xs),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double segmentWidth =
                constraints.maxWidth / LibrarySource.values.length;
            return Stack(
              children: [
                AnimatedPositioned(
                  duration: SuhamaMotion.medium,
                  curve: SuhamaMotion.enter,
                  left: selectedIndex * segmentWidth,
                  top: 0,
                  bottom: 0,
                  width: segmentWidth,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: SuhamaRadii.pill,
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final LibrarySource source in LibrarySource.values)
                      Expanded(
                        child: InkWell(
                          borderRadius: SuhamaRadii.pill,
                          onTap: () => onChanged(source),
                          child: SizedBox(
                            height: 36,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  source == LibrarySource.local
                                      ? (source == selected
                                            ? Icons.bookmark_rounded
                                            : Icons.bookmark_border_rounded)
                                      : (source == selected
                                            ? Icons.cloud_rounded
                                            : Icons.cloud_outlined),
                                  size: SuhamaSizes.iconSmall,
                                  color: source == selected
                                      ? scheme.onSecondaryContainer
                                      : scheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: SuhamaSpacing.sm),
                                Text(
                                  source.label,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: source == selected
                                        ? scheme.onSecondaryContainer
                                        : scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RemoteAuthPrompt extends StatelessWidget {
  const _RemoteAuthPrompt({
    required this.title,
    required this.message,
    required this.onOpenSettings,
  });

  final String title;
  final String message;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: SuhamaSpacing.xxxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 40,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: SuhamaSpacing.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: SuhamaSpacing.xs),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: SuhamaSpacing.lg),
            FilledButton(
              onPressed: onOpenSettings,
              child: const Text('Go to settings'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RemoteListTile extends StatelessWidget {
  const _RemoteListTile({
    required this.item,
    required this.scoreFormat,
    required this.onTap,
  });

  final AniListCollectionItem item;
  final AniListScoreFormat scoreFormat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final MediaSummary summary = item.summary;
    final AniListMediaListEntry entry = item.entry;
    final List<String> metaParts = [
      if (summary.year != null && summary.year! > 0) '${summary.year}',
      if (summary.format != null && summary.format!.trim().isNotEmpty)
        AppFormatters.humanizeEnum(summary.format!),
    ];
    final bool isVideo = summary.domain.medium == MediaMedium.video;
    final String scoreLabel = scoreFormat.formatScoreBadge(entry.score);
    final int? totalProgress = item.totalProgress;
    final List<Widget> chips = [
      _LibraryChip(
        label: entry.status.labelFor(summary.domain),
        background: scheme.secondaryContainer,
        foreground: scheme.onSecondaryContainer,
      ),
      if (scoreLabel.isNotEmpty)
        _LibraryChip(
          label: scoreLabel,
          icon: Icons.star_rounded,
          background: scheme.primaryContainer,
          foreground: scheme.onPrimaryContainer,
        ),
      if (entry.progress > 0)
        _LibraryChip(
          label: totalProgress != null && totalProgress > 0
              ? '${entry.progress}/$totalProgress ${isVideo ? 'ep' : 'ch'}'
              : '${entry.progress} ${isVideo ? 'ep' : 'ch'}',
          background: scheme.surfaceContainerHigh,
          foreground: scheme.onSurface,
        ),
      if (!isVideo &&
          entry.progressVolumes != null &&
          entry.progressVolumes! > 0)
        _LibraryChip(
          label: '${entry.progressVolumes} vol',
          background: scheme.surfaceContainerHigh,
          foreground: scheme.onSurface,
        ),
      if (entry.isPrivate)
        _LibraryChip(
          label: 'Private',
          icon: Icons.lock_outline_rounded,
          background: scheme.surfaceContainerHigh,
          foreground: scheme.onSurfaceVariant,
        ),
    ];

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: SuhamaRadii.xl,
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
                child: MediaImage(
                  url: summary.coverUrl,
                  width: 62,
                  height: 88,
                  memCacheWidth: 186,
                  borderRadius: SuhamaRadii.md,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summary.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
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

class _SimklRemoteListTile extends StatelessWidget {
  const _SimklRemoteListTile({required this.item, required this.onTap});

  final SimklCollectionItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final MediaSummary summary = item.summary;
    final SimklMediaListEntry entry = item.entry;
    final List<String> metaParts = [
      if (summary.year != null && summary.year! > 0) '${summary.year}',
      if (summary.format != null && summary.format!.trim().isNotEmpty)
        AppFormatters.humanizeEnum(summary.format!),
    ];
    final int watched = entry.watchedEpisodeCount;
    final int? total = item.totalEpisodes;
    final List<Widget> chips = [
      _LibraryChip(
        label: entry.status.label,
        background: scheme.secondaryContainer,
        foreground: scheme.onSecondaryContainer,
      ),
      if (entry.rating != null && entry.rating! > 0)
        _LibraryChip(
          label: '${entry.rating}/10',
          icon: Icons.star_rounded,
          background: scheme.primaryContainer,
          foreground: scheme.onPrimaryContainer,
        ),
      if (!entry.isMovie && watched > 0)
        _LibraryChip(
          label: total != null && total > 0
              ? '$watched/$total ep'
              : '$watched ep',
          background: scheme.surfaceContainerHigh,
          foreground: scheme.onSurface,
        ),
      if (entry.memo != null && entry.memo!.isPrivate)
        _LibraryChip(
          label: 'Private',
          icon: Icons.lock_outline_rounded,
          background: scheme.surfaceContainerHigh,
          foreground: scheme.onSurfaceVariant,
        ),
    ];

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: SuhamaRadii.xl,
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
                child: MediaImage(
                  url: summary.coverUrl,
                  width: 62,
                  height: 88,
                  memCacheWidth: 186,
                  borderRadius: SuhamaRadii.md,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summary.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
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

class _ViewModeSwitcher extends StatelessWidget {
  const _ViewModeSwitcher({required this.selected, required this.onChanged});

  final LibraryViewMode selected;
  final ValueChanged<LibraryViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: SuhamaRadii.md,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: SuhamaSpacing.xs),
        child: Stack(
          children: [
            AnimatedPositioned(
              duration: SuhamaMotion.medium,
              curve: SuhamaMotion.enter,
              left:
                  LibraryViewMode.values.indexOf(selected) *
                  SuhamaSizes.switcherSegmentWidth,
              top:
                  (SuhamaSizes.switcherSegmentHeight -
                      SuhamaSizes.switcherIndicatorHeight) /
                  2,
              width: SuhamaSizes.switcherSegmentWidth,
              height: SuhamaSizes.switcherIndicatorHeight,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: SuhamaRadii.sm,
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final LibraryViewMode mode in LibraryViewMode.values)
                  Tooltip(
                    message: mode.tooltip,
                    child: Semantics(
                      button: true,
                      selected: mode == selected,
                      label: mode.tooltip,
                      excludeSemantics: true,
                      onTap: mode == selected ? null : () => onChanged(mode),
                      child: InkWell(
                        borderRadius: SuhamaRadii.sm,
                        onTap: () {
                          if (mode != selected) {
                            onChanged(mode);
                          }
                        },
                        child: SizedBox(
                          width: SuhamaSizes.switcherSegmentWidth,
                          height: SuhamaSizes.switcherSegmentHeight,
                          child: Icon(
                            _iconFor(mode),
                            size: SuhamaSizes.switcherIcon,
                            color: mode == selected
                                ? scheme.onSecondaryContainer
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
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

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: SuhamaRadii.xl,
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
                child: MediaImage(
                  url: entry.coverUrl,
                  width: 62,
                  height: 88,
                  memCacheWidth: 186,
                  borderRadius: SuhamaRadii.md,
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
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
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
        borderRadius: SuhamaRadii.pill,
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
