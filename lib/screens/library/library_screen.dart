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
import '../../tracker/hardcover_tracker_client.dart';
import '../../tracker/hardcover_tracker_models.dart';
import '../../tracker/hardcover_tracker_providers.dart';
import '../../tracker/simkl_tracker_client.dart';
import '../../tracker/simkl_tracker_models.dart';
import '../../tracker/simkl_tracker_providers.dart';
import '../../tracker/tracker_icons.dart';
import '../../tracker/yamtrack_tracker_client.dart';
import '../../tracker/yamtrack_tracker_models.dart';
import '../../tracker/yamtrack_tracker_providers.dart';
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
  String? _statusFilterKey;
  bool _statusFilterChosen = false;
  LibrarySort _sort = LibrarySort.updated;
  bool _sortChosen = false;
  LibraryViewMode _viewMode = LibraryViewMode.grid;
  bool _viewModeChosen = false;
  int _slideDirection = 1;
  bool _resolvingYamtrackItem = false;

  bool get _isMangaDomain =>
      _domain == MediaDomain.manga || _domain == MediaDomain.books;

  bool get _isSimklDomain => _domain == MediaDomain.tv;

  bool get _isBooksDomain => _domain == MediaDomain.books;

  LibrarySource _effectiveSource({
    required MediaDomain domain,
    required bool nativeConnected,
    required bool hardcoverConnected,
    required bool yamtrackConnected,
  }) {
    if (_source == LibrarySource.native && nativeConnected) {
      return LibrarySource.native;
    }
    if (_source == LibrarySource.hardcover &&
        hardcoverConnected &&
        domain == MediaDomain.books) {
      return LibrarySource.hardcover;
    }
    if (_source == LibrarySource.yamtrack && yamtrackConnected) {
      return LibrarySource.yamtrack;
    }
    return LibrarySource.local;
  }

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
    final String? savedStatus = hasSavedStatus
        ? prefs.getString(_statusFilterPrefKey)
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
        savedStatus != _statusFilterKey) {
      _statusFilterKey = savedStatus;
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
    final AsyncValue<AniListAuthState> anilistAuthAsync = ref.watch(
      anilistAuthProvider,
    );
    final AniListAuthState anilistAuth =
        anilistAuthAsync.value ?? AniListAuthState.loggedOut;
    final AsyncValue<SimklAuthState> simklAuthAsync = ref.watch(
      simklAuthProvider,
    );
    final SimklAuthState simklAuth =
        simklAuthAsync.value ?? SimklAuthState.loggedOut;
    final AsyncValue<HardcoverAuthState> hardcoverAuthAsync = ref.watch(
      hardcoverAuthProvider,
    );
    final HardcoverAuthState hardcoverAuth =
        hardcoverAuthAsync.value ?? HardcoverAuthState.loggedOut;
    final AsyncValue<YamtrackAuthState> yamtrackAuthAsync = ref.watch(
      yamtrackAuthProvider,
    );
    final YamtrackAuthState yamtrackAuth =
        yamtrackAuthAsync.value ?? YamtrackAuthState.loggedOut;
    final bool nativeConnected = _isSimklDomain
        ? simklAuth.isLoggedIn
        : anilistAuth.isLoggedIn;
    final bool hardcoverConnected = _isBooksDomain && hardcoverAuth.isLoggedIn;
    final List<LibrarySource> availableSources = [
      LibrarySource.local,
      if (nativeConnected) LibrarySource.native,
      if (hardcoverConnected) LibrarySource.hardcover,
      if (yamtrackAuth.isLoggedIn) LibrarySource.yamtrack,
    ];
    final LibrarySource activeSource = _effectiveSource(
      domain: _domain,
      nativeConnected: nativeConnected,
      hardcoverConnected: hardcoverConnected,
      yamtrackConnected: yamtrackAuth.isLoggedIn,
    );
    final List<LibraryStatusOption> statusOptions = libraryStatusOptionsFor(
      activeSource,
      _domain,
    );
    final String? activeStatusKey =
        statusOptions.any((LibraryStatusOption option) {
          return option.key == _statusFilterKey;
        })
        ? _statusFilterKey
        : null;
    final bool isRemote = activeSource != LibrarySource.local;
    final bool isYamtrackRemote = activeSource == LibrarySource.yamtrack;
    final bool isSimklRemote =
        activeSource == LibrarySource.native && _isSimklDomain;
    final bool isAniListRemote =
        activeSource == LibrarySource.native && !_isSimklDomain;
    final bool isHardcoverRemote = activeSource == LibrarySource.hardcover;
    final bool showAniListControls =
        isAniListRemote && anilistAuth.isLoggedIn && anilistAuth.viewer != null;
    final bool showSimklControls =
        isSimklRemote && simklAuth.isLoggedIn && simklAuth.viewer != null;
    final bool showHardcoverControls =
        isHardcoverRemote &&
        hardcoverAuth.isLoggedIn &&
        hardcoverAuth.viewer != null;
    final bool showYamtrackControls =
        isYamtrackRemote &&
        yamtrackAuth.isLoggedIn &&
        yamtrackAuth.credentials != null;
    final bool showControls =
        !isRemote ||
        showAniListControls ||
        showSimklControls ||
        showHardcoverControls ||
        showYamtrackControls;
    final AsyncValue<List<AniListCollectionItem>>? anilistRemoteAsync =
        showAniListControls
        ? ref.watch(anilistCollectionProvider(_isMangaDomain))
        : null;
    final AsyncValue<List<SimklCollectionItem>>? simklRemoteAsync =
        showSimklControls ? ref.watch(simklCollectionProvider) : null;
    final AsyncValue<List<HardcoverCollectionItem>>? hardcoverRemoteAsync =
        showHardcoverControls ? ref.watch(hardcoverCollectionProvider) : null;
    final AsyncValue<List<YamtrackMediaEntry>>? yamtrackRemoteAsync =
        showYamtrackControls
        ? ref.watch(yamtrackCollectionProvider(_domain))
        : null;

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
              padding: EdgeInsets.fromLTRB(
                16,
                4,
                16,
                availableSources.length > 1 ? 8 : 12,
              ),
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
                    final bool nextSimklDomain = next == MediaDomain.tv;
                    final LibrarySource nextSource = _effectiveSource(
                      domain: next,
                      nativeConnected: nextSimklDomain
                          ? simklAuth.isLoggedIn
                          : anilistAuth.isLoggedIn,
                      hardcoverConnected:
                          next == MediaDomain.books && hardcoverAuth.isLoggedIn,
                      yamtrackConnected: yamtrackAuth.isLoggedIn,
                    );
                    final String? nextStatusKey = mapLibraryStatusFilterKey(
                      key: _statusFilterKey,
                      fromSource: activeSource,
                      fromDomain: _domain,
                      toSource: nextSource,
                      toDomain: next,
                    );
                    setState(() {
                      _slideDirection = index > _domain.index ? 1 : -1;
                      _domain = next;
                      _statusFilterKey = nextStatusKey;
                    });
                    _saveStringPref(_domainPrefKey, next.name);
                    _saveStringPref(_statusFilterPrefKey, nextStatusKey);
                  },
                ),
              ),
            ),
          ),
          if (availableSources.length > 1)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  SuhamaSpacing.lg,
                  0,
                  SuhamaSpacing.lg,
                  SuhamaSpacing.md,
                ),
                child: _SourceSwitcher(
                  domain: _domain,
                  sources: availableSources,
                  selected: activeSource,
                  onChanged: (LibrarySource next) {
                    if (next == activeSource) {
                      return;
                    }
                    HapticFeedback.selectionClick();
                    _sourceChosen = true;
                    final int prevIndex = availableSources.indexOf(
                      activeSource,
                    );
                    final int nextIndex = availableSources.indexOf(next);
                    final String? nextStatusKey = mapLibraryStatusFilterKey(
                      key: _statusFilterKey,
                      fromSource: activeSource,
                      fromDomain: _domain,
                      toSource: next,
                      toDomain: _domain,
                    );
                    setState(() {
                      _slideDirection = nextIndex >= prevIndex ? 1 : -1;
                      _source = next;
                      _statusFilterKey = nextStatusKey;
                    });
                    _saveStringPref(_sourcePrefKey, next.name);
                    _saveStringPref(_statusFilterPrefKey, nextStatusKey);
                  },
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
                  itemCount: statusOptions.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (BuildContext context, int index) {
                    final LibraryStatusOption? option = index == 0
                        ? null
                        : statusOptions[index - 1];
                    final String? key = option?.key;
                    final bool selected = key == activeStatusKey;
                    final String label = option?.label ?? 'All';
                    return ChoiceChip(
                      label: Text(label),
                      selected: selected,
                      showCheckmark: false,
                      chipAnimationStyle: SuhamaMotion.instant,
                      onSelected: (_) {
                        if (key == _statusFilterKey) {
                          return;
                        }
                        HapticFeedback.selectionClick();
                        _statusFilterChosen = true;
                        setState(() => _statusFilterKey = key);
                        _saveStringPref(_statusFilterPrefKey, key);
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
                  '${activeSource.name}|${_domain.name}|${activeStatusKey ?? 'all'}|${_sort.name}|${_viewMode.name}',
                ),
                child: isRemote
                    ? (isYamtrackRemote
                          ? _buildYamtrackRemoteContent(
                              context,
                              yamtrackAuthAsync,
                              yamtrackRemoteAsync,
                            )
                          : isHardcoverRemote
                          ? _buildHardcoverRemoteContent(
                              context,
                              hardcoverAuthAsync,
                              hardcoverRemoteAsync,
                            )
                          : isSimklRemote
                          ? _buildSimklRemoteContent(
                              context,
                              simklAuthAsync,
                              simklRemoteAsync,
                            )
                          : _buildRemoteContent(
                              context,
                              anilistAuthAsync,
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
    final bool yamtrackConnected =
        ref.read(yamtrackAuthProvider).value?.isLoggedIn ?? false;
    final bool nativeConnected = _isSimklDomain
        ? (ref.read(simklAuthProvider).value?.isLoggedIn ?? false)
        : (ref.read(anilistAuthProvider).value?.isLoggedIn ?? false);
    final bool hardcoverConnected =
        _isBooksDomain &&
        (ref.read(hardcoverAuthProvider).value?.isLoggedIn ?? false);
    final LibrarySource activeSource = _effectiveSource(
      domain: _domain,
      nativeConnected: nativeConnected,
      hardcoverConnected: hardcoverConnected,
      yamtrackConnected: yamtrackConnected,
    );
    if (activeSource == LibrarySource.local) {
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
    if (activeSource == LibrarySource.hardcover) {
      final HardcoverAuthState auth =
          ref.read(hardcoverAuthProvider).value ?? HardcoverAuthState.loggedOut;
      if (!auth.isLoggedIn) {
        return;
      }
      if (auth.viewer == null) {
        await ref.read(hardcoverAuthProvider.notifier).refreshViewer();
        return;
      }
      ref.invalidate(hardcoverCollectionProvider);
      try {
        await ref.read(hardcoverCollectionProvider.future);
      } on HardcoverAuthException {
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
    if (activeSource == LibrarySource.yamtrack) {
      ref.invalidate(yamtrackCollectionProvider(_domain));
      try {
        await ref.read(yamtrackCollectionProvider(_domain).future);
      } on YamtrackAuthException {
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

  Future<void> _openYamtrackItem(YamtrackMediaEntry entry) async {
    if (entry.canOpenDirectly) {
      _openSummary(entry.toMediaSummary());
      return;
    }
    if (!entry.needsSimklLookup) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open title: unsupported source'),
        ),
      );
      return;
    }
    final SimklAuthState simklAuth =
        ref.read(simklAuthProvider).value ?? SimklAuthState.loggedOut;
    if (!simklAuth.isLoggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Log in to Simkl in settings to open this title'),
        ),
      );
      return;
    }
    if (_resolvingYamtrackItem) {
      return;
    }
    _resolvingYamtrackItem = true;
    try {
      final YamtrackTrackerClient client = ref.read(
        yamtrackTrackerClientProvider,
      );
      final int? simklId = await ref
          .read(simklAuthProvider.notifier)
          .runAuthorized(
            (String accessToken) => client.resolveSimklIdFromTmdb(
              entry.mediaId,
              isMovie: entry.isMovie,
              simklAccessToken: accessToken,
            ),
          );
      if (!mounted) {
        return;
      }
      if (simklId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not find matching title on Simkl'),
          ),
        );
        return;
      }
      _openSummary(
        MediaSummary(
          id: '$simklId',
          domain: MediaDomain.tv,
          provider: 'Simkl',
          title: entry.title,
          coverUrl: entry.imageUrl,
          format: entry.isMovie ? 'Movie' : 'TV series',
          isMovie: entry.isMovie,
          mediaTypeTag: entry.isMovie ? 'movie' : 'tv',
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not open title: ${describeAppError(error)}'),
        ),
      );
    } finally {
      _resolvingYamtrackItem = false;
    }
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
      status: _enumByName(LibraryTrackingStatus.values, _statusFilterKey),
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
      status: _enumByName(AniListListStatus.values, _statusFilterKey),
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
      LibraryViewMode.grid => _buildRemoteGrid(context, items, scoreFormat),
      LibraryViewMode.list => _buildRemoteList(items, scoreFormat),
      LibraryViewMode.carousels => _buildRemoteCarousels(items, scoreFormat),
    };
  }

  Widget _buildRemoteGrid(
    BuildContext context,
    List<AniListCollectionItem> items,
    AniListScoreFormat scoreFormat,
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
          scoreText: scoreFormat.formatScoreBadge(item.entry.score),
          badgeText: _aniListProgressLabel(item),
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

  Widget _buildRemoteCarousels(
    List<AniListCollectionItem> items,
    AniListScoreFormat scoreFormat,
  ) {
    final Map<AniListListStatus, List<AniListCollectionItem>> groups =
        groupRemoteItemsByStatus(items);
    final Map<String, String> scoreLabels = {
      for (final AniListCollectionItem item in items)
        '${item.summary.domain.name}|${item.summary.id}': scoreFormat
            .formatScoreBadge(item.entry.score),
    };
    final Map<String, String> progressLabels = {
      for (final AniListCollectionItem item in items)
        '${item.summary.domain.name}|${item.summary.id}': _aniListProgressLabel(
          item,
        ),
    };
    return Column(
      children: [
        for (final MapEntry<AniListListStatus, List<AniListCollectionItem>>
            group
            in groups.entries)
          MediaCarousel(
            title: group.key.labelFor(_domain),
            items: [
              for (final AniListCollectionItem item in group.value)
                item.summary,
            ],
            enableHero: false,
            scoreTextBuilder: (MediaSummary summary) {
              return scoreLabels['${summary.domain.name}|${summary.id}'] ?? '';
            },
            badgeTextBuilder: (MediaSummary summary) {
              return progressLabels['${summary.domain.name}|${summary.id}'] ??
                  '';
            },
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
      status: _enumByName(SimklListStatus.values, _statusFilterKey),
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
          scoreText: AppFormatters.ratingOutOfTen(
            item.entry.rating?.toDouble(),
          ),
          badgeText: _simklProgressLabel(item),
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
    final Map<SimklListStatus, List<SimklCollectionItem>> groups =
        groupSimklItemsByStatus(items);
    final Map<String, SimklCollectionItem> byKey = {
      for (final SimklCollectionItem item in items)
        '${item.summary.isMovie ? 'movie' : 'tv'}|${item.summary.id}': item,
    };
    String keyForSummary(MediaSummary summary) {
      return '${summary.isMovie ? 'movie' : 'tv'}|${summary.id}';
    }

    return Column(
      children: [
        for (final MapEntry<SimklListStatus, List<SimklCollectionItem>> group
            in groups.entries)
          MediaCarousel(
            title: group.key.label,
            items: [
              for (final SimklCollectionItem item in group.value) item.summary,
            ],
            enableHero: false,
            scoreTextBuilder: (MediaSummary summary) {
              return AppFormatters.ratingOutOfTen(
                byKey[keyForSummary(summary)]?.entry.rating?.toDouble(),
              );
            },
            badgeTextBuilder: (MediaSummary summary) {
              final SimklCollectionItem? item = byKey[keyForSummary(summary)];
              return item == null ? '' : _simklProgressLabel(item);
            },
            onItemTap: (MediaSummary summary) {
              final SimklCollectionItem? item = byKey[keyForSummary(summary)];
              if (item != null) {
                _openSummary(item.summary);
              }
            },
          ),
      ],
    );
  }

  Widget _buildHardcoverRemoteContent(
    BuildContext context,
    AsyncValue<HardcoverAuthState> authAsync,
    AsyncValue<List<HardcoverCollectionItem>>? remoteAsync,
  ) {
    if (authAsync.isLoading && !authAsync.hasValue) {
      return _stateView(
        const LoadingStateView(message: 'Loading remote library'),
      );
    }
    final HardcoverAuthState auth =
        authAsync.value ?? HardcoverAuthState.loggedOut;
    if (!auth.isLoggedIn) {
      return _stateView(
        _RemoteAuthPrompt(
          title: auth.errorMessage ?? 'Hardcover not connected',
          message: auth.errorMessage != null
              ? 'Log in again in settings to view your remote library.'
              : 'Log in to Hardcover in settings to view your remote library.',
          onOpenSettings: _openTrackersSettings,
        ),
      );
    }
    if (auth.viewer == null) {
      return _stateView(
        ErrorStateView(
          title: 'Could not load Hardcover account',
          message: auth.errorMessage ?? 'Network unavailable',
          onRetry: () =>
              ref.read(hardcoverAuthProvider.notifier).refreshViewer(),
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
      if (error is HardcoverAuthException) {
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
          onRetry: () => ref.invalidate(hardcoverCollectionProvider),
        ),
      );
    }
    final List<HardcoverCollectionItem> all = remoteAsync.value ?? const [];
    if (all.isEmpty) {
      return _stateView(
        const EmptyStateView(
          icon: Icons.cloud_outlined,
          title: 'Tracked titles appear here',
          subtitle: 'Track titles from their details screen',
        ),
      );
    }
    final List<HardcoverCollectionItem> items = queryHardcoverCollectionItems(
      all,
      status: _enumByName(HardcoverListStatus.values, _statusFilterKey),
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
      LibraryViewMode.grid => _buildHardcoverGrid(context, items),
      LibraryViewMode.list => _buildHardcoverList(items),
      LibraryViewMode.carousels => _buildHardcoverCarousels(items),
    };
  }

  Widget _buildHardcoverGrid(
    BuildContext context,
    List<HardcoverCollectionItem> items,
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
        final HardcoverCollectionItem item = items[index];
        return MediaCard(
          item: item.summary,
          scoreText: AppFormatters.ratingOutOfTen((item.entry.rating ?? 0) * 2),
          badgeText: _hardcoverProgressLabel(item),
          width: cardWidth,
          aspectRatio: aspectRatio,
          enableHero: false,
          onTap: () => _openSummary(item.summary),
        );
      },
    );
  }

  Widget _buildHardcoverList(List<HardcoverCollectionItem> items) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      itemCount: items.length,
      itemBuilder: (BuildContext context, int index) {
        final HardcoverCollectionItem item = items[index];
        return Padding(
          padding: EdgeInsets.only(bottom: index == items.length - 1 ? 0 : 12),
          child: _HardcoverRemoteListTile(
            item: item,
            onTap: () => _openSummary(item.summary),
          ),
        );
      },
    );
  }

  Widget _buildHardcoverCarousels(List<HardcoverCollectionItem> items) {
    final Map<HardcoverListStatus, List<HardcoverCollectionItem>> groups =
        groupHardcoverItemsByStatus(items);
    final Map<String, HardcoverCollectionItem> byKey = {
      for (final HardcoverCollectionItem item in items)
        '${item.summary.domain.name}|${item.summary.id}': item,
    };
    return Column(
      children: [
        for (final MapEntry<HardcoverListStatus, List<HardcoverCollectionItem>>
            group
            in groups.entries)
          MediaCarousel(
            title: group.key.label,
            items: [
              for (final HardcoverCollectionItem item in group.value)
                item.summary,
            ],
            enableHero: false,
            scoreTextBuilder: (MediaSummary summary) {
              final HardcoverCollectionItem? item =
                  byKey['${summary.domain.name}|${summary.id}'];
              return item == null
                  ? ''
                  : AppFormatters.ratingOutOfTen((item.entry.rating ?? 0) * 2);
            },
            badgeTextBuilder: (MediaSummary summary) {
              final HardcoverCollectionItem? item =
                  byKey['${summary.domain.name}|${summary.id}'];
              return item == null ? '' : _hardcoverProgressLabel(item);
            },
            onItemTap: (MediaSummary summary) {
              final HardcoverCollectionItem? item =
                  byKey['${summary.domain.name}|${summary.id}'];
              if (item != null) {
                _openSummary(item.summary);
              }
            },
          ),
      ],
    );
  }

  Widget _buildYamtrackRemoteContent(
    BuildContext context,
    AsyncValue<YamtrackAuthState> authAsync,
    AsyncValue<List<YamtrackMediaEntry>>? remoteAsync,
  ) {
    if (authAsync.isLoading && !authAsync.hasValue) {
      return _stateView(
        const LoadingStateView(message: 'Loading remote library'),
      );
    }
    final YamtrackAuthState auth =
        authAsync.value ?? YamtrackAuthState.loggedOut;
    if (!auth.isLoggedIn) {
      return _stateView(
        _RemoteAuthPrompt(
          title: auth.errorMessage ?? 'Yamtrack not connected',
          message: auth.errorMessage != null
              ? 'Log in again in settings to view your remote library.'
              : 'Log in to Yamtrack in settings to view your remote library.',
          onOpenSettings: _openTrackersSettings,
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
      if (error is YamtrackAuthException) {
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
          onRetry: () => ref.invalidate(yamtrackCollectionProvider(_domain)),
        ),
      );
    }
    final List<YamtrackMediaEntry> all = remoteAsync.value ?? const [];
    if (all.isEmpty) {
      return _stateView(
        const EmptyStateView(
          icon: Icons.cloud_outlined,
          title: 'Tracked titles appear here',
          subtitle: 'Track titles from their details screen',
        ),
      );
    }
    final List<YamtrackMediaEntry> items = queryYamtrackCollectionItems(
      all,
      status: _enumByName(YamtrackListStatus.values, _statusFilterKey),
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
      LibraryViewMode.grid => _buildYamtrackGrid(context, items),
      LibraryViewMode.list => _buildYamtrackList(items),
      LibraryViewMode.carousels => _buildYamtrackCarousels(items),
    };
  }

  Widget _buildYamtrackGrid(
    BuildContext context,
    List<YamtrackMediaEntry> items,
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
        final YamtrackMediaEntry item = items[index];
        return MediaCard(
          item: item.toMediaSummary(),
          scoreText: AppFormatters.ratingOutOfTen(item.score),
          badgeText: _yamtrackProgressLabel(item),
          width: cardWidth,
          aspectRatio: aspectRatio,
          enableHero: false,
          onTap: () => _openYamtrackItem(item),
        );
      },
    );
  }

  Widget _buildYamtrackList(List<YamtrackMediaEntry> items) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      itemCount: items.length,
      itemBuilder: (BuildContext context, int index) {
        final YamtrackMediaEntry item = items[index];
        return Padding(
          padding: EdgeInsets.only(bottom: index == items.length - 1 ? 0 : 12),
          child: _YamtrackRemoteListTile(
            item: item,
            onTap: () => _openYamtrackItem(item),
          ),
        );
      },
    );
  }

  Widget _buildYamtrackCarousels(List<YamtrackMediaEntry> items) {
    final Map<YamtrackListStatus, List<YamtrackMediaEntry>> groups =
        groupYamtrackItemsByStatus(items);
    final Map<String, YamtrackMediaEntry> byKey = {
      for (final YamtrackMediaEntry item in items)
        '${item.mediaType}|${item.mediaId}': item,
    };
    String keyForSummary(MediaSummary summary) {
      final String mediaType = summary.domain == MediaDomain.tv
          ? (summary.isMovie ? 'movie' : 'tv')
          : summary.domain == MediaDomain.anime
          ? 'anime'
          : 'manga';
      return '$mediaType|${summary.id}';
    }

    return Column(
      children: [
        for (final MapEntry<YamtrackListStatus, List<YamtrackMediaEntry>> group
            in groups.entries)
          MediaCarousel(
            title: group.key.label,
            items: [
              for (final YamtrackMediaEntry item in group.value)
                item.toMediaSummary(),
            ],
            enableHero: false,
            scoreTextBuilder: (MediaSummary summary) {
              return AppFormatters.ratingOutOfTen(
                byKey[keyForSummary(summary)]?.score,
              );
            },
            badgeTextBuilder: (MediaSummary summary) {
              final YamtrackMediaEntry? item = byKey[keyForSummary(summary)];
              return item == null ? '' : _yamtrackProgressLabel(item);
            },
            onItemTap: (MediaSummary summary) {
              final YamtrackMediaEntry? matched = byKey[keyForSummary(summary)];
              if (matched != null) {
                _openYamtrackItem(matched);
              }
            },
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
          scoreText: AppFormatters.ratingOutOfTen(
            entry.tracking.rating?.toDouble(),
          ),
          badgeText: _libraryProgressLabel(entry),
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
    LibraryEntry? entryForSummary(MediaSummary summary) {
      return byKey[libraryEntryKey(
        domain: summary.domain,
        provider: summary.provider,
        catalogId: summary.id,
      )];
    }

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
            scoreTextBuilder: (MediaSummary summary) {
              return AppFormatters.ratingOutOfTen(
                entryForSummary(summary)?.tracking.rating?.toDouble(),
              );
            },
            badgeTextBuilder: (MediaSummary summary) {
              final LibraryEntry? entry = entryForSummary(summary);
              return entry == null ? '' : _libraryProgressLabel(entry);
            },
            onItemTap: (MediaSummary summary) {
              final LibraryEntry? entry = entryForSummary(summary);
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
  const _SourceSwitcher({
    required this.domain,
    required this.sources,
    required this.selected,
    required this.onChanged,
  });

  final MediaDomain domain;
  final List<LibrarySource> sources;
  final LibrarySource selected;
  final ValueChanged<LibrarySource> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final int selectedIndex = sources
        .indexOf(selected)
        .clamp(0, sources.length - 1);
    final bool showIcons = sources.length <= 3;

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: SuhamaRadii.pill,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(SuhamaSpacing.xs),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double segmentWidth = constraints.maxWidth / sources.length;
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
                    for (final LibrarySource source in sources)
                      Expanded(
                        child: InkWell(
                          borderRadius: SuhamaRadii.pill,
                          onTap: () => onChanged(source),
                          child: SizedBox(
                            height: 36,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (showIcons) ...[
                                  _buildIcon(
                                    source,
                                    selected: source == selected,
                                    color: source == selected
                                        ? scheme.onSecondaryContainer
                                        : scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: SuhamaSpacing.sm),
                                ],
                                Flexible(
                                  child: Text(
                                    source.labelFor(domain),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: source == selected
                                          ? scheme.onSecondaryContainer
                                          : scheme.onSurfaceVariant,
                                    ),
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

  Widget _buildIcon(
    LibrarySource source, {
    required bool selected,
    required Color color,
  }) {
    return switch (source) {
      LibrarySource.local => Icon(
        selected ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
        size: SuhamaSizes.iconSmall,
        color: color,
      ),
      LibrarySource.native =>
        domain == MediaDomain.tv
            ? SimklIcon(size: SuhamaSizes.iconSmall, color: color)
            : AniListIcon(size: SuhamaSizes.iconSmall, color: color),
      LibrarySource.hardcover => HardcoverIcon(
        size: SuhamaSizes.iconSmall,
        color: color,
      ),
      LibrarySource.yamtrack => YamtrackIcon(
        size: SuhamaSizes.iconSmall,
        color: color,
      ),
    };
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
    final String progressLabel = _aniListProgressLabel(item);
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
      if (progressLabel.isNotEmpty)
        _LibraryChip(
          label: progressLabel,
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
    final String scoreLabel = AppFormatters.ratingOutOfTen(
      entry.rating?.toDouble(),
    );
    final String progressLabel = _simklProgressLabel(item);
    final List<Widget> chips = [
      _LibraryChip(
        label: entry.status.label,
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
      if (progressLabel.isNotEmpty)
        _LibraryChip(
          label: progressLabel,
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

class _YamtrackRemoteListTile extends StatelessWidget {
  const _YamtrackRemoteListTile({required this.item, required this.onTap});

  final YamtrackMediaEntry item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final MediaSummary summary = item.toMediaSummary();
    final List<String> metaParts = [
      if (summary.format != null && summary.format!.trim().isNotEmpty)
        AppFormatters.humanizeEnum(summary.format!),
      AppFormatters.humanizeEnum(item.source),
    ];
    final String scoreLabel = AppFormatters.ratingOutOfTen(item.score);
    final String progressLabel = _yamtrackProgressLabel(item);
    final List<Widget> chips = [
      _LibraryChip(
        label: item.status.label,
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
      if (progressLabel.isNotEmpty)
        _LibraryChip(
          label: progressLabel,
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
    final String scoreLabel = AppFormatters.ratingOutOfTen(
      entry.tracking.rating?.toDouble(),
    );
    final String progressLabel = _libraryProgressLabel(entry);
    final List<Widget> chips = [
      _LibraryChip(
        label: entry.tracking.status.labelFor(entry.domain),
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
      if (progressLabel.isNotEmpty)
        _LibraryChip(
          label: progressLabel,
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

class _HardcoverRemoteListTile extends StatelessWidget {
  const _HardcoverRemoteListTile({required this.item, required this.onTap});

  final HardcoverCollectionItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final MediaSummary summary = item.summary;
    final HardcoverMediaListEntry entry = item.entry;
    final List<String> metaParts = [
      if (summary.year != null && summary.year! > 0) '${summary.year}',
      if (summary.format != null && summary.format!.trim().isNotEmpty)
        AppFormatters.humanizeEnum(summary.format!),
    ];
    final String scoreLabel = AppFormatters.ratingOutOfTen(
      (entry.rating ?? 0) * 2,
    );
    final String progressLabel = _hardcoverProgressLabel(item);
    final List<Widget> chips = [
      _LibraryChip(
        label: entry.status.label,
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
      if (progressLabel.isNotEmpty)
        _LibraryChip(
          label: progressLabel,
          background: scheme.surfaceContainerHigh,
          foreground: scheme.onSurface,
        ),
      if (entry.privacySetting != HardcoverPrivacySetting.public)
        _LibraryChip(
          label: entry.privacySetting.label,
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

String _aniListProgressLabel(AniListCollectionItem item) {
  final AniListMediaListEntry entry = item.entry;
  if (entry.progress <= 0) {
    return '';
  }
  final bool isVideo = item.summary.domain.medium == MediaMedium.video;
  final int? total = item.totalProgress;
  final String unit = isVideo ? 'ep' : 'ch';
  return total != null && total > 0
      ? '${entry.progress}/$total $unit'
      : '${entry.progress} $unit';
}

String _simklProgressLabel(SimklCollectionItem item) {
  final SimklMediaListEntry entry = item.entry;
  if (entry.isMovie) {
    return '';
  }
  final int watched = entry.watchedEpisodeCount;
  if (watched <= 0) {
    return '';
  }
  final int? total = item.totalEpisodes;
  return total != null && total > 0 ? '$watched/$total ep' : '$watched ep';
}

String _hardcoverProgressLabel(HardcoverCollectionItem item) {
  final HardcoverMediaListEntry entry = item.entry;
  final int? pages = entry.progressPages;
  if (pages == null || pages <= 0) {
    return '';
  }
  final int? total = item.totalPages;
  return total != null && total > 0 ? '$pages/$total pages' : '$pages pages';
}

String _yamtrackProgressLabel(YamtrackMediaEntry item) {
  if (item.isMovie || item.progress <= 0) {
    return '';
  }
  final bool isVideo = item.mediaType == 'anime' || item.mediaType == 'tv';
  final String unit = isVideo ? 'ep' : 'ch';
  return item.maxProgress != null && item.maxProgress! > 0
      ? '${item.progress}/${item.maxProgress} $unit'
      : '${item.progress} $unit';
}

String _libraryProgressLabel(LibraryEntry entry) {
  if (!entry.showProgress || entry.tracking.progress <= 0) {
    return '';
  }
  final bool isVideo = entry.domain.medium == MediaMedium.video;
  return '${entry.tracking.progress} ${isVideo ? 'ep' : 'ch'}';
}
