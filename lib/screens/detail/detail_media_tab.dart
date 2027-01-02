import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/enums.dart';
import '../../core/formatters.dart';
import '../../core/models.dart';
import '../../extensions/extension_mappers.dart';
import '../../extensions/extension_models.dart';
import '../../extensions/extension_providers.dart';
import '../../extensions/extension_service.dart';
import '../../library/library_models.dart';
import '../../library/library_providers.dart';
import '../../players/image/image_page_model.dart';
import '../../players/image/image_reader_screen.dart';
import '../../players/text/text_page_model.dart';
import '../../players/text/text_reader_screen.dart';
import '../../players/video/video_player_screen.dart';
import '../../theme/suhama_scroll.dart';
import '../../progress/playback_progress_models.dart';
import '../../progress/playback_progress_providers.dart';
import '../../sync/sync_providers.dart';
import '../../tracker/anilist_tracker_models.dart';
import '../../tracker/anilist_tracker_providers.dart';
import '../../tracker/simkl_tracker_models.dart';
import '../../tracker/native_tracker.dart';
import '../../tracker/simkl_tracker_providers.dart';
import '../../tracker/yamtrack_tracker_models.dart';
import '../../tracker/yamtrack_tracker_providers.dart';
import '../../widgets/expressive_loader.dart';
import '../../widgets/media_image.dart';
import '../../widgets/state_views.dart';
import '../../widgets/suhama_reveal.dart';
import '../../widgets/suhama_search_field.dart';
import '../extensions/extensions_screen.dart';
import '../../theme/suhama_tokens.dart';

Widget _mediaFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
      child: child,
    ),
  );
}

class DetailMediaTabState extends ChangeNotifier {
  int? selectedSeason;
  bool newestFirst = false;
  final Set<String> expandedEntries = {};
  ExtensionRecord? selectedExtension;
  ExtensionDetail? extensionDetail;
  ExtensionPagedResult? searchResult;
  String? searchQuery;
  String? selectedItemId;
  bool loadingExtension = false;
  bool didAutoSelectExtension = false;
  String? extensionError;
  String? loadingEntryId;
  int loadToken = 0;
  bool _disposed = false;

  void notify() {
    if (_disposed) {
      return;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class DetailMediaTab extends ConsumerStatefulWidget {
  const DetailMediaTab({
    super.key,
    required this.detail,
    this.state,
    this.controller,
  });

  final MediaDetail detail;
  final DetailMediaTabState? state;
  final ScrollController? controller;

  @override
  ConsumerState<DetailMediaTab> createState() => _DetailMediaTabState();
}

class _DisplayEntry {
  const _DisplayEntry({required this.episode, this.entry});

  final EpisodeInfo episode;
  final ExtensionEntry? entry;

  String get key => entry != null
      ? 'extension_${entry!.id}'
      : 'catalog_${episode.season ?? 0}_${episode.number}';
}

class _ContinueTarget {
  const _ContinueTarget({required this.label, required this.display});

  final String label;
  final _DisplayEntry display;
}

class _DetailMediaTabState extends ConsumerState<DetailMediaTab> {
  late DetailMediaTabState _state;
  bool _ownsState = false;

  @override
  void initState() {
    super.initState();
    _ownsState = widget.state == null;
    _state = widget.state ?? DetailMediaTabState();
    _state.addListener(_onStateChanged);
  }

  @override
  void didUpdateWidget(covariant DetailMediaTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state != oldWidget.state) {
      _state.removeListener(_onStateChanged);
      if (_ownsState) {
        _state.dispose();
      }
      _ownsState = widget.state == null;
      _state = widget.state ?? DetailMediaTabState();
      _state.addListener(_onStateChanged);
    }
  }

  @override
  void dispose() {
    _state.removeListener(_onStateChanged);
    if (_ownsState) {
      _state.dispose();
    }
    super.dispose();
  }

  void _onStateChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  int? get _selectedSeason => _state.selectedSeason;
  set _selectedSeason(int? value) => _state.selectedSeason = value;

  bool get _newestFirst => _state.newestFirst;
  set _newestFirst(bool value) => _state.newestFirst = value;

  Set<String> get _expandedEntries => _state.expandedEntries;

  ExtensionRecord? get _selectedExtension => _state.selectedExtension;
  set _selectedExtension(ExtensionRecord? value) =>
      _state.selectedExtension = value;

  ExtensionDetail? get _extensionDetail => _state.extensionDetail;
  set _extensionDetail(ExtensionDetail? value) =>
      _state.extensionDetail = value;

  ExtensionPagedResult? get _searchResult => _state.searchResult;
  set _searchResult(ExtensionPagedResult? value) => _state.searchResult = value;

  String? get _searchQuery => _state.searchQuery;
  set _searchQuery(String? value) => _state.searchQuery = value;

  String? get _selectedItemId => _state.selectedItemId;
  set _selectedItemId(String? value) => _state.selectedItemId = value;

  bool get _loadingExtension => _state.loadingExtension;
  set _loadingExtension(bool value) => _state.loadingExtension = value;

  bool get _didAutoSelectExtension => _state.didAutoSelectExtension;
  set _didAutoSelectExtension(bool value) =>
      _state.didAutoSelectExtension = value;

  String? get _extensionError => _state.extensionError;
  set _extensionError(String? value) => _state.extensionError = value;

  String? get _loadingEntryId => _state.loadingEntryId;
  set _loadingEntryId(String? value) => _state.loadingEntryId = value;

  int get _loadToken => _state.loadToken;
  set _loadToken(int value) => _state.loadToken = value;

  @override
  Widget build(BuildContext context) {
    final MediaDetail detail = widget.detail;
    final MediaSummary summary = detail.summary;
    final MediaDomain domain = summary.domain;
    final AsyncValue<List<ExtensionRecord>> installedAsync = ref.watch(
      installedExtensionsProvider,
    );
    final List<ExtensionRecord> domainExtensions =
        installedAsync.value
            ?.where(
              (ExtensionRecord record) => record.metadata.domain == domain,
            )
            .toList() ??
        const [];
    if (!installedAsync.isLoading &&
        !_didAutoSelectExtension &&
        _selectedExtension == null &&
        domainExtensions.isNotEmpty) {
      _didAutoSelectExtension = true;
      final ExtensionRecord firstExtension = domainExtensions.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedExtension == null) {
          _selectExtension(firstExtension);
        }
      });
    }

    final List<LibraryEntry> libraryEntries =
        ref.watch(libraryProvider).value ?? const [];
    final String entryKey = libraryEntryKey(
      domain: summary.domain,
      provider: summary.provider,
      catalogId: summary.id,
    );
    final PlaybackProgress? savedProgress = ref
        .watch(playbackProgressProvider)
        .value?[entryKey];
    LibraryEntry? savedEntry;
    for (final LibraryEntry entry in libraryEntries) {
      if (entry.key == entryKey) {
        savedEntry = entry;
        break;
      }
    }
    final NativeTrackerService nativeService = nativeTrackerForSummary(summary);
    final bool isSimklDomain = nativeService == NativeTrackerService.simkl;
    final int? trackerMediaId = int.tryParse(summary.id);
    final AniListMediaListEntry? anilistEntry =
        nativeService == NativeTrackerService.anilist &&
            trackerMediaId != null &&
            !summary.isMovie
        ? ref.watch(anilistEntryProvider(trackerMediaId)).value?.entry
        : null;
    final SimklMediaListEntry? simklEntry =
        isSimklDomain && trackerMediaId != null
        ? ref
              .watch(
                simklEntryProvider((
                  simklId: trackerMediaId,
                  isMovie: summary.isMovie,
                )),
              )
              .value
        : null;
    final bool yamtrackConnected =
        ref.watch(yamtrackAuthProvider).value?.isLoggedIn ?? false;
    final YamtrackTarget? yamtrackTarget = yamtrackConnected
        ? resolveYamtrackTarget(summary, detail: detail)
        : null;
    final YamtrackMediaEntry? yamtrackEntry = yamtrackTarget != null
        ? ref.watch(yamtrackEntryProvider(yamtrackTarget)).value
        : null;
    final Map<int, Set<int>> yamtrackWatched =
        yamtrackTarget != null && yamtrackTarget.isTv && yamtrackEntry != null
        ? (ref
                  .watch(
                    yamtrackWatchedEpisodesProvider(yamtrackTarget.mediaId),
                  )
                  .value ??
              const {})
        : const {};
    final PrimaryTracker primaryTracker = ref.watch(primaryTrackerProvider);

    final ExtensionRecord? selectedExtension = _selectedExtension;
    final bool hasSelectedExtension = selectedExtension != null;
    final List<_DisplayEntry> entries = hasSelectedExtension
        ? _extensionDetail == null
              ? const []
              : _extensionDisplayEntries(_extensionDetail!)
        : [
            for (final EpisodeInfo episode in detail.episodes)
              _DisplayEntry(episode: episode),
          ];
    final List<_DisplayEntry> sortedEntries = _sortedDisplayEntries(entries);
    final List<int> seasons = _collectSeasons(sortedEntries);
    final int? activeSeason =
        _selectedSeason != null && seasons.contains(_selectedSeason)
        ? _selectedSeason
        : null;
    final List<_DisplayEntry> filteredEntries = activeSeason == null
        ? sortedEntries
        : sortedEntries
              .where(
                (_DisplayEntry entry) => entry.episode.season == activeSeason,
              )
              .toList();
    final List<_DisplayEntry> orderedEntries = _newestFirst
        ? filteredEntries.reversed.toList()
        : filteredEntries;
    final bool hasMultipleSeasons = seasons.length > 1;
    final int? localProgress =
        savedEntry != null && savedEntry.tracking.progress > 0
        ? savedEntry.tracking.progress
        : null;
    final int? anilistProgress =
        anilistEntry != null && anilistEntry.progress > 0
        ? anilistEntry.progress
        : null;
    final int? yamtrackProgress =
        yamtrackEntry != null && !isSimklDomain && yamtrackEntry.progress > 0
        ? yamtrackEntry.progress
        : null;
    final _ContinueTarget? localTarget =
        summary.isMovie || localProgress == null
        ? null
        : _findLinearNextTarget(
            label: 'Local',
            entries: sortedEntries,
            progress: localProgress,
            hasMultipleSeasons: hasMultipleSeasons,
          );
    final _ContinueTarget? nativeTrackerTarget = summary.isMovie
        ? null
        : isSimklDomain
        ? (simklEntry != null && simklEntry.watchedEpisodeCount > 0
              ? (simklEntry.watchedEpisodes.isNotEmpty
                    ? _findSimklNextTarget(
                        label: 'Simkl',
                        entries: sortedEntries,
                        entry: simklEntry,
                      )
                    : _findLinearNextTarget(
                        label: 'Simkl',
                        entries: sortedEntries,
                        progress: simklEntry.watchedEpisodeCount,
                        hasMultipleSeasons: hasMultipleSeasons,
                      ))
              : null)
        : (anilistProgress != null
              ? _findLinearNextTarget(
                  label: 'AniList',
                  entries: sortedEntries,
                  progress: anilistProgress,
                  hasMultipleSeasons: hasMultipleSeasons,
                )
              : null);
    final _ContinueTarget? yamtrackTrackerTarget = summary.isMovie
        ? null
        : isSimklDomain
        ? (yamtrackWatched.isNotEmpty
              ? _findEpisodeMapNextTarget(
                  label: 'Yamtrack',
                  entries: sortedEntries,
                  watched: yamtrackWatched,
                )
              : null)
        : (yamtrackProgress != null
              ? _findLinearNextTarget(
                  label: 'Yamtrack',
                  entries: sortedEntries,
                  progress: yamtrackProgress,
                  hasMultipleSeasons: hasMultipleSeasons,
                )
              : null);
    final _ContinueTarget? continueTarget = _selectContinueTarget(
      primaryTracker,
      {
        PrimaryTracker.local: localTarget,
        PrimaryTracker.native: nativeTrackerTarget,
        PrimaryTracker.yamtrack: yamtrackTrackerTarget,
      },
    );
    bool movieWatched = false;
    if (summary.isMovie) {
      final Map<PrimaryTracker, bool?> movieStates = {
        PrimaryTracker.local: savedEntry != null
            ? savedEntry.tracking.status == LibraryTrackingStatus.completed
            : null,
        PrimaryTracker.native: switch (nativeService) {
          NativeTrackerService.simkl =>
            simklEntry != null
                ? simklEntry.status == SimklListStatus.completed
                : null,
          NativeTrackerService.anilist =>
            anilistEntry != null
                ? anilistEntry.status == AniListListStatus.completed
                : null,
          NativeTrackerService.hardcover => null,
        },
        PrimaryTracker.yamtrack: yamtrackEntry != null
            ? yamtrackEntry.status == YamtrackListStatus.completed
            : null,
      };
      for (final PrimaryTracker tracker in primaryTracker.priorityOrder) {
        final bool? state = movieStates[tracker];
        if (state != null) {
          movieWatched = state;
          break;
        }
      }
    }
    final Set<String> upNextKeys = {
      if (continueTarget != null) continueTarget.display.key,
    };
    final Map<String, int> entryIndices = {
      for (int i = 0; i < sortedEntries.length; i++) sortedEntries[i].key: i,
    };

    return SuhamaReveal(
      child: ListView(
        controller: widget.controller,
        key: PageStorageKey<String>('detail_media_${summary.heroTag}'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          _ExtensionSelectorCard(
            extensions: domainExtensions,
            selectedExtension: selectedExtension,
            loadingExtensions: installedAsync.isLoading,
            onSelectExtension: (String? id) {
              if (id == null) {
                return;
              }
              final ExtensionRecord? record = _findExtension(
                domainExtensions,
                id,
              );
              if (record != null) {
                _selectExtension(record);
              }
            },
            onOpenSearchResults:
                hasSelectedExtension &&
                    domainExtensions.any(
                      (ExtensionRecord record) =>
                          record.metadata.id == selectedExtension.metadata.id,
                    )
                ? _openSearchResults
                : null,
            onManageExtensions: () => _openExtensions(context),
          ),
          const SizedBox(height: 20),
          if (hasSelectedExtension) ...[
            if (_loadingExtension ||
                (_extensionDetail == null && _extensionError == null))
              LoadingStateView(
                message: 'Loading from ${selectedExtension.metadata.title}',
              )
            else if (_extensionError != null)
              _ExtensionErrorCard(
                message: _extensionError!,
                onRetry: _loadingExtension ? null : _retryExtension,
              )
            else if (orderedEntries.isNotEmpty)
              ..._buildEntriesSection(
                context,
                domain,
                orderedEntries,
                seasons,
                activeSeason,
                isExtensionContent: true,
                continueTarget: continueTarget,
                upNextKeys: upNextKeys,
                entryIndices: entryIndices,
                hasMultipleSeasons: hasMultipleSeasons,
                localProgress: localProgress,
                anilistProgress: anilistProgress,
                simklEntry: simklEntry,
                yamtrackProgress: yamtrackProgress,
                yamtrackWatched: yamtrackWatched,
                primaryTracker: primaryTracker,
                savedProgress: savedProgress,
                isMovie: summary.isMovie,
                movieWatched: movieWatched,
              )
            else
              EmptyStateView(
                icon: domain.medium == MediaMedium.video
                    ? Icons.video_library_outlined
                    : Icons.menu_book_outlined,
                title: domain.medium == MediaMedium.video
                    ? 'No episodes loaded'
                    : 'No chapters loaded',
                subtitle: 'Choose another extension to load content',
              ),
          ] else if (detail.episodes.isNotEmpty)
            ..._buildEntriesSection(
              context,
              domain,
              orderedEntries,
              seasons,
              activeSeason,
              isExtensionContent: false,
              continueTarget: continueTarget,
              upNextKeys: upNextKeys,
              entryIndices: entryIndices,
              hasMultipleSeasons: hasMultipleSeasons,
              localProgress: localProgress,
              anilistProgress: anilistProgress,
              simklEntry: simklEntry,
              yamtrackProgress: yamtrackProgress,
              yamtrackWatched: yamtrackWatched,
              primaryTracker: primaryTracker,
              savedProgress: savedProgress,
              isMovie: summary.isMovie,
              movieWatched: movieWatched,
            )
          else if (detail.summary.isMovie)
            _ReadyToPlayCard(domain: domain)
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: EmptyStateView(
                icon: domain.medium == MediaMedium.video
                    ? Icons.video_library_outlined
                    : domain.medium == MediaMedium.text
                    ? Icons.article_outlined
                    : Icons.menu_book_outlined,
                title: domain.medium == MediaMedium.video
                    ? 'No episodes loaded'
                    : 'No chapters loaded',
                subtitle:
                    'Select an extension above to load ${domain.unitPlural.toLowerCase()} for this title',
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildEntriesSection(
    BuildContext context,
    MediaDomain domain,
    List<_DisplayEntry> orderedEntries,
    List<int> seasons,
    int? activeSeason, {
    required bool isExtensionContent,
    required _ContinueTarget? continueTarget,
    required Set<String> upNextKeys,
    required Map<String, int> entryIndices,
    required bool hasMultipleSeasons,
    required int? localProgress,
    required int? anilistProgress,
    required SimklMediaListEntry? simklEntry,
    required int? yamtrackProgress,
    required Map<int, Set<int>> yamtrackWatched,
    required PrimaryTracker primaryTracker,
    required PlaybackProgress? savedProgress,
    required bool isMovie,
    required bool movieWatched,
  }) {
    final bool isVideo = domain.medium == MediaMedium.video;
    final bool hasContinue = continueTarget != null;
    final String countLabel = isMovie
        ? (orderedEntries.length == 1
              ? 'Movie'
              : '${orderedEntries.length} streams')
        : orderedEntries.length == 1
        ? '1 ${isVideo ? 'episode' : 'chapter'}'
        : '${orderedEntries.length} ${domain.unitPlural.toLowerCase()}';
    void openTarget(_DisplayEntry target) {
      if (isExtensionContent) {
        _openEntryContent(target);
      } else {
        _showSnackBar(
          'Select an extension to ${domain.actionLabel.toLowerCase()}',
        );
      }
    }

    return [
      AnimatedSize(
        duration: SuhamaMotion.medium,
        curve: SuhamaMotion.enter,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: SuhamaMotion.fast,
          switchInCurve: SuhamaMotion.enter,
          switchOutCurve: SuhamaMotion.exit,
          transitionBuilder: _mediaFadeScaleTransition,
          child: hasContinue
              ? Padding(
                  key: const ValueKey<String>('continue-visible'),
                  padding: const EdgeInsets.only(bottom: SuhamaSpacing.lg),
                  child: _ContinueBar(
                    domain: domain,
                    target: continueTarget,
                    hasMultipleSeasons: hasMultipleSeasons,
                    loadingEntryId: isExtensionContent ? _loadingEntryId : null,
                    onTapTarget: openTarget,
                  ),
                )
              : const SizedBox.shrink(key: ValueKey<String>('continue-hidden')),
        ),
      ),
      if (seasons.length > 1) ...[
        SizedBox(
          height: 44,
          child: SuhamaHorizontalScroll(
            builder: (BuildContext context, ScrollController scroll) {
              return ListView(
                controller: scroll,
                scrollDirection: Axis.horizontal,
                physics: suhamaScrollPhysics(context),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('All seasons'),
                      selected: activeSeason == null,
                      showCheckmark: false,
                      chipAnimationStyle: SuhamaMotion.instant,
                      onSelected: (_) {
                        setState(() {
                          _selectedSeason = null;
                        });
                      },
                    ),
                  ),
                  for (final int season in seasons)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('Season $season'),
                        selected: activeSeason == season,
                        showCheckmark: false,
                        chipAnimationStyle: SuhamaMotion.instant,
                        onSelected: (_) {
                          setState(() {
                            _selectedSeason = season;
                          });
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: SuhamaSpacing.md),
      ],
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                countLabel,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (orderedEntries.length > 1)
              IconButton(
                tooltip: _newestFirst ? 'Oldest first' : 'Newest first',
                onPressed: () {
                  setState(() {
                    _newestFirst = !_newestFirst;
                  });
                },
                icon: AnimatedSwitcher(
                  duration: SuhamaMotion.label,
                  switchInCurve: SuhamaMotion.enter,
                  switchOutCurve: SuhamaMotion.exit,
                  child: Icon(
                    _newestFirst ? Icons.north_rounded : Icons.south_rounded,
                    key: ValueKey<bool>(_newestFirst),
                    size: SuhamaSizes.iconSmall,
                  ),
                ),
              ),
          ],
        ),
      ),
      for (int i = 0; i < orderedEntries.length; i++) ...[
        if (i > 0) const SizedBox(height: SuhamaSpacing.md),
        _EpisodeCard(
          domain: domain,
          episode: orderedEntries[i].episode,
          isMovie: isMovie,
          resumeLabel: _resumeLabelForEpisode(
            domain: domain,
            episode: orderedEntries[i].episode,
            isMovie: isMovie,
            savedProgress: savedProgress,
          ),
          isExpanded: _expandedEntries.contains(orderedEntries[i].key),
          isLoading:
              isExtensionContent &&
              orderedEntries[i].entry != null &&
              _loadingEntryId == orderedEntries[i].entry!.id,
          isWatched: isMovie
              ? movieWatched
              : _isEntryWatched(
                  orderedEntries[i],
                  entryIndex: entryIndices[orderedEntries[i].key] ?? i,
                  hasMultipleSeasons: hasMultipleSeasons,
                  localProgress: localProgress,
                  anilistProgress: anilistProgress,
                  simklEntry: simklEntry,
                  yamtrackProgress: yamtrackProgress,
                  yamtrackWatched: yamtrackWatched,
                  primaryTracker: primaryTracker,
                ),
          isUpNext: upNextKeys.contains(orderedEntries[i].key),
          onTap: () => openTarget(orderedEntries[i]),
          onToggleExpand: () {
            final String key = orderedEntries[i].key;
            setState(() {
              if (_expandedEntries.contains(key)) {
                _expandedEntries.remove(key);
              } else {
                _expandedEntries.add(key);
              }
            });
          },
        ),
      ],
    ];
  }

  String? _resumeLabelForEpisode({
    required MediaDomain domain,
    required EpisodeInfo episode,
    required bool isMovie,
    required PlaybackProgress? savedProgress,
  }) {
    if (savedProgress == null) {
      return null;
    }
    final String episodeKey = playbackEpisodeKey(
      season: episode.season,
      number: episode.number,
      isMovie: isMovie,
    );
    if (savedProgress.episodeKey != episodeKey) {
      return null;
    }
    if (domain.medium == MediaMedium.video) {
      if (savedProgress.position < 1000) {
        return null;
      }
      final String current = formatPlaybackTimestamp(savedProgress.position);
      final int? total = savedProgress.total;
      if (total != null && total > 0) {
        return '$current / ${formatPlaybackTimestamp(total)}';
      }
      return current;
    }
    if (savedProgress.position <= 0) {
      return null;
    }
    final int? total = savedProgress.total;
    if (total != null && total > 0) {
      return 'Page ${savedProgress.position + 1}/$total';
    }
    return 'Page ${savedProgress.position + 1}';
  }

  _ContinueTarget? _findLinearNextTarget({
    required String label,
    required List<_DisplayEntry> entries,
    required int progress,
    required bool hasMultipleSeasons,
  }) {
    if (entries.isEmpty || progress <= 0) {
      return null;
    }
    if (hasMultipleSeasons) {
      if (progress < entries.length) {
        return _ContinueTarget(label: label, display: entries[progress]);
      }
      return null;
    }
    for (final _DisplayEntry item in entries) {
      if (item.episode.number > progress) {
        return _ContinueTarget(label: label, display: item);
      }
    }
    return null;
  }

  _ContinueTarget? _findSimklNextTarget({
    required String label,
    required List<_DisplayEntry> entries,
    required SimklMediaListEntry entry,
  }) {
    if (entries.isEmpty) {
      return null;
    }
    for (final _DisplayEntry item in entries) {
      final int season = item.episode.season ?? 1;
      if (!entry.isEpisodeWatched(season, item.episode.number)) {
        return _ContinueTarget(label: label, display: item);
      }
    }
    return null;
  }

  _ContinueTarget? _findEpisodeMapNextTarget({
    required String label,
    required List<_DisplayEntry> entries,
    required Map<int, Set<int>> watched,
  }) {
    if (entries.isEmpty) {
      return null;
    }
    for (final _DisplayEntry item in entries) {
      final int season = item.episode.season ?? 1;
      if (!(watched[season]?.contains(item.episode.number) ?? false)) {
        return _ContinueTarget(label: label, display: item);
      }
    }
    return null;
  }

  bool _isEntryWatched(
    _DisplayEntry item, {
    required int entryIndex,
    required bool hasMultipleSeasons,
    required int? localProgress,
    required int? anilistProgress,
    required SimklMediaListEntry? simklEntry,
    required int? yamtrackProgress,
    required Map<int, Set<int>> yamtrackWatched,
    required PrimaryTracker primaryTracker,
  }) {
    bool? checkLocal() {
      if (localProgress == null || localProgress <= 0) {
        return null;
      }
      return hasMultipleSeasons
          ? entryIndex < localProgress
          : item.episode.number <= localProgress;
    }

    bool? checkSimkl() {
      if (simklEntry == null || simklEntry.watchedEpisodeCount <= 0) {
        return null;
      }
      if (simklEntry.watchedEpisodes.isNotEmpty) {
        return simklEntry.isEpisodeWatched(
          item.episode.season ?? 1,
          item.episode.number,
        );
      }
      return hasMultipleSeasons
          ? entryIndex < simklEntry.watchedEpisodeCount
          : item.episode.number <= simklEntry.watchedEpisodeCount;
    }

    bool? checkAniList() {
      if (anilistProgress == null || anilistProgress <= 0) {
        return null;
      }
      return hasMultipleSeasons
          ? entryIndex < anilistProgress
          : item.episode.number <= anilistProgress;
    }

    bool? checkYamtrack() {
      if (yamtrackWatched.isNotEmpty) {
        return yamtrackWatched[item.episode.season ?? 1]?.contains(
              item.episode.number,
            ) ??
            false;
      }
      if (yamtrackProgress != null && yamtrackProgress > 0) {
        return hasMultipleSeasons
            ? entryIndex < yamtrackProgress
            : item.episode.number <= yamtrackProgress;
      }
      return null;
    }

    bool? checkNative() => checkSimkl() ?? checkAniList();
    final Map<PrimaryTracker, bool? Function()> checks = {
      PrimaryTracker.local: checkLocal,
      PrimaryTracker.native: checkNative,
      PrimaryTracker.yamtrack: checkYamtrack,
    };
    for (final PrimaryTracker tracker in primaryTracker.priorityOrder) {
      final bool? result = checks[tracker]!();
      if (result != null) {
        return result;
      }
    }
    return false;
  }

  EpisodeInfo _mergeCatalogEpisode(
    EpisodeInfo extensionEpisode,
    List<EpisodeInfo> catalogEpisodes,
  ) {
    if (catalogEpisodes.isEmpty) {
      return extensionEpisode;
    }
    EpisodeInfo? match;
    if (extensionEpisode.season != null) {
      for (final EpisodeInfo candidate in catalogEpisodes) {
        if (candidate.season == extensionEpisode.season &&
            candidate.number == extensionEpisode.number) {
          match = candidate;
          break;
        }
      }
    }
    if (match == null) {
      final List<EpisodeInfo> byNumber = [
        for (final EpisodeInfo candidate in catalogEpisodes)
          if (candidate.number == extensionEpisode.number) candidate,
      ];
      if (byNumber.length == 1 &&
          (extensionEpisode.season == null || byNumber.first.season == null)) {
        match = byNumber.first;
      }
    }
    if (match == null) {
      return extensionEpisode;
    }
    final String extTitle = extensionEpisode.title.trim();
    final String badge = extensionEpisode.season != null
        ? 'S${extensionEpisode.season} E${extensionEpisode.number}'
        : 'Ep ${extensionEpisode.number}';
    final bool useCatalogTitle =
        extTitle.isEmpty ||
        _isRedundantEpisodeTitle(extTitle, extensionEpisode.number, badge);
    final String catTitle = match.title.trim();
    final String mergedTitle = useCatalogTitle && catTitle.isNotEmpty
        ? catTitle
        : extTitle;
    final String? extThumb = extensionEpisode.thumbnailUrl?.trim();
    final String? catThumb = match.thumbnailUrl?.trim();
    final String? extDesc = extensionEpisode.description?.trim();
    final String? catDesc = match.description?.trim();
    return EpisodeInfo(
      number: extensionEpisode.number,
      title: mergedTitle,
      season: extensionEpisode.season ?? match.season,
      description: (extDesc != null && extDesc.isNotEmpty) ? extDesc : catDesc,
      thumbnailUrl: (extThumb != null && extThumb.isNotEmpty)
          ? extThumb
          : catThumb,
      airDate: extensionEpisode.airDate ?? match.airDate,
      runtimeMinutes: extensionEpisode.runtimeMinutes ?? match.runtimeMinutes,
      rating: extensionEpisode.rating ?? match.rating,
      isAired: extensionEpisode.airDate == null && match.airDate != null
          ? match.isAired
          : extensionEpisode.isAired,
    );
  }

  ExtensionRecord? _findExtension(List<ExtensionRecord> records, String id) {
    for (final ExtensionRecord record in records) {
      if (record.metadata.id == id) {
        return record;
      }
    }
    return null;
  }

  List<_DisplayEntry> _extensionDisplayEntries(ExtensionDetail detail) {
    return [
      for (int i = 0; i < detail.entries.length; i++)
        _DisplayEntry(
          episode: _mergeCatalogEpisode(
            extensionEntryToEpisode(detail.entries[i], i),
            widget.detail.episodes,
          ),
          entry: detail.entries[i],
        ),
    ];
  }

  List<_DisplayEntry> _sortedDisplayEntries(List<_DisplayEntry> entries) {
    return [...entries]..sort((_DisplayEntry a, _DisplayEntry b) {
      final int seasonCompare = (a.episode.season ?? 0).compareTo(
        b.episode.season ?? 0,
      );
      if (seasonCompare != 0) {
        return seasonCompare;
      }
      return a.episode.number.compareTo(b.episode.number);
    });
  }

  String _videoEpisodeTitle(EpisodeInfo episode) {
    return episode.title.trim().isNotEmpty
        ? episode.title.trim()
        : 'Episode ${episode.number}';
  }

  String _videoEpisodeSubtitle(EpisodeInfo episode, String title) {
    return episode.season != null
        ? 'S${episode.season} E${episode.number} · $title'
        : title;
  }

  String _entryChapterLabel(_DisplayEntry item) {
    final String title = item.entry?.title.trim() ?? '';
    return title.isNotEmpty ? title : 'Chapter ${item.episode.number}';
  }

  List<int> _collectSeasons(List<_DisplayEntry> entries) {
    final Set<int> seasons = {};
    for (final _DisplayEntry entry in entries) {
      if (entry.episode.season != null) {
        seasons.add(entry.episode.season!);
      }
    }
    final List<int> sorted = seasons.toList()..sort();
    return sorted;
  }

  Future<void> _selectExtension(ExtensionRecord record) async {
    final int token = ++_loadToken;
    setState(() {
      _selectedExtension = record;
      _extensionDetail = null;
      _searchResult = null;
      _searchQuery = null;
      _selectedItemId = null;
      _extensionError = null;
      _loadingExtension = true;
      _selectedSeason = null;
      _expandedEntries.clear();
    });
    await _loadFirstResult(record, token);
  }

  Future<void> _loadFirstResult(ExtensionRecord record, int token) async {
    final String query = widget.detail.summary.title.trim();
    try {
      final ExtensionService service = await ref.read(
        extensionServiceProvider.future,
      );
      final ExtensionPagedResult paged = await service.search(record, query, 1);
      if (!mounted || token != _loadToken) {
        return;
      }
      if (paged.items.isEmpty) {
        _searchResult = paged;
        _selectedItemId = null;
        _extensionDetail = null;
        _extensionError = 'No results found';
        _loadingExtension = false;
        _state.notify();
        return;
      }
      final ExtensionMediaItem first = paged.items.first;
      _searchResult = paged;
      _selectedItemId = first.id;
      _state.notify();
      await _loadDetail(record, first.id, token, service: service);
    } catch (error) {
      if (!mounted || token != _loadToken) {
        return;
      }
      _extensionDetail = null;
      _extensionError = _reason(error);
      _loadingExtension = false;
      _state.notify();
    }
  }

  Future<void> _loadDetail(
    ExtensionRecord record,
    String itemId,
    int token, {
    ExtensionService? service,
  }) async {
    final Future<ExtensionService> serviceFuture = service != null
        ? Future<ExtensionService>.value(service)
        : ref.read(extensionServiceProvider.future);
    _selectedItemId = itemId;
    _extensionDetail = null;
    _extensionError = null;
    _loadingExtension = true;
    _selectedSeason = null;
    _expandedEntries.clear();
    _state.notify();
    try {
      final ExtensionService resolvedService = await serviceFuture;
      final ExtensionDetail detail = await resolvedService.details(
        record,
        itemId,
      );
      if (token != _loadToken) {
        return;
      }
      final String emptyMessage =
          widget.detail.summary.domain.medium == MediaMedium.video
          ? 'No episodes found'
          : 'No chapters found';
      _extensionDetail = detail;
      _loadingExtension = false;
      _extensionError = detail.entries.isEmpty ? emptyMessage : null;
      _state.notify();
    } catch (error) {
      if (!mounted || token != _loadToken) {
        return;
      }
      _extensionDetail = null;
      _extensionError = _reason(error);
      _loadingExtension = false;
      _state.notify();
    }
  }

  Future<void> _retryExtension() async {
    final ExtensionRecord? record = _selectedExtension;
    if (record == null) {
      return;
    }
    final int token = ++_loadToken;
    final String? itemId = _selectedItemId;
    if (itemId != null) {
      await _loadDetail(record, itemId, token);
      return;
    }
    setState(() {
      _extensionDetail = null;
      _searchResult = null;
      _extensionError = null;
      _loadingExtension = true;
      _selectedSeason = null;
      _expandedEntries.clear();
    });
    await _loadFirstResult(record, token);
  }

  Future<void> _openSearchResults() async {
    final ExtensionRecord? record = _selectedExtension;
    if (record == null) {
      return;
    }
    final String initialQuery =
        _searchQuery ?? widget.detail.summary.title.trim();
    final ExtensionPagedResult? initial =
        (_searchResult?.items.isNotEmpty ?? false) ? _searchResult : null;
    final ExtensionMediaItem? selected =
        await showModalBottomSheet<ExtensionMediaItem>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (BuildContext sheetContext) {
            return _SearchResultsSheet(
              extension: record,
              query: initialQuery,
              initialResult: initial,
              onSearchUpdated: (String query, ExtensionPagedResult result) {
                if (mounted &&
                    _selectedExtension?.metadata.id == record.metadata.id) {
                  _searchQuery = query;
                  _searchResult = result;
                }
              },
              loadPage: (String query, int page) async {
                final ExtensionService service = await ref.read(
                  extensionServiceProvider.future,
                );
                return service.search(record, query, page);
              },
            );
          },
        );
    if (selected == null || !mounted) {
      return;
    }
    final int token = ++_loadToken;
    await _loadDetail(record, selected.id, token);
  }

  Future<void> _openEntryContent(_DisplayEntry display) async {
    final ExtensionRecord? record = _selectedExtension;
    final ExtensionEntry? entry = display.entry;
    if (record == null || entry == null || _loadingEntryId != null) {
      return;
    }
    final MediaSummary summary = widget.detail.summary;
    final MediaDomain domain = summary.domain;
    final String mediaKey = libraryEntryKey(
      domain: summary.domain,
      provider: summary.provider,
      catalogId: summary.id,
    );
    final String episodeKey = playbackEpisodeKey(
      season: display.episode.season,
      number: display.episode.number,
      isMovie: summary.isMovie,
    );
    final PlaybackProgressNotifier progressNotifier = ref.read(
      playbackProgressProvider.notifier,
    );
    final ExtensionDetail? extensionDetail = _extensionDetail;
    final List<_DisplayEntry> allEntries = extensionDetail == null
        ? [display]
        : _extensionDisplayEntries(extensionDetail);
    final List<_DisplayEntry> playableEntries = [
      for (final _DisplayEntry item in _sortedDisplayEntries(allEntries))
        if (item.entry != null) item,
    ];
    int initialIndex = playableEntries.indexWhere(
      (_DisplayEntry item) => item.entry!.id == entry.id,
    );
    if (initialIndex < 0) {
      playableEntries.insert(0, display);
      initialIndex = 0;
    }
    setState(() {
      _loadingEntryId = entry.id;
    });
    try {
      final ExtensionService service = await ref.read(
        extensionServiceProvider.future,
      );
      switch (domain.medium) {
        case MediaMedium.video:
          final ExtensionVideoContent content = await service.streams(
            record,
            entry.id,
          );
          if (!mounted) {
            return;
          }
          if (content.sources.isEmpty) {
            throw const ExtensionException('No streams found');
          }
          final List<StreamOption> sources = streamOptionsFromVideoContent(
            content,
          );
          final List<PlaybackSource> sourceEntries = [
            for (final StreamOption option in sources)
              PlaybackSource(
                label: option.label,
                hoster: option.hoster,
                quality: option.quality,
              ),
          ];
          final PlaybackProgress? saved = ref
              .read(playbackProgressProvider)
              .value?[mediaKey];
          Duration? initialPosition;
          int initialSourceIndex = 0;
          if (saved != null && saved.episodeKey == episodeKey) {
            if (saved.position >= 1000) {
              initialPosition = Duration(milliseconds: saved.position);
            }
            initialSourceIndex = saved.resolveSourceIndex(sourceEntries) ?? 0;
          } else if (saved != null) {
            progressNotifier.clearForMedia(mediaKey);
          }
          Future<List<StreamOption>> loadVideoSources(int index) async {
            final ExtensionEntry target = playableEntries[index].entry!;
            final ExtensionVideoContent fetched = await service.streams(
              record,
              target.id,
            );
            if (fetched.sources.isEmpty) {
              throw const ExtensionException('No streams found');
            }
            return streamOptionsFromVideoContent(fetched);
          }

          final List<PlayerEpisodeItem> episodes = [
            for (int i = 0; i < playableEntries.length; i++)
              PlayerEpisodeItem(
                number: playableEntries[i].episode.number,
                title: _videoEpisodeTitle(playableEntries[i].episode),
                subtitle: _videoEpisodeSubtitle(
                  playableEntries[i].episode,
                  _videoEpisodeTitle(playableEntries[i].episode),
                ),
                sources: i == initialIndex ? sources : const [],
                loadSources: () => loadVideoSources(i),
              ),
          ];
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => VideoPlayerScreen(
                title: summary.title,
                initialEpisodeIndex: initialIndex,
                initialSourceIndex: initialSourceIndex,
                initialPosition: initialPosition,
                isAnime: domain == MediaDomain.anime && !summary.isMovie,
                malId: int.tryParse(widget.detail.externalIds['mal'] ?? ''),
                coverUrl: summary.coverUrl,
                onEpisodeProgressChanged:
                    (
                      int episodeIndex,
                      Duration position,
                      Duration duration,
                      List<StreamOption> episodeSources,
                      int activeSourceIndex,
                    ) {
                      if (episodeIndex < 0 ||
                          episodeIndex >= playableEntries.length) {
                        return;
                      }
                      final int positionMs = position.inMilliseconds;
                      if (positionMs < 1000) {
                        progressNotifier.clearForMedia(mediaKey);
                        return;
                      }
                      final EpisodeInfo episode =
                          playableEntries[episodeIndex].episode;
                      final List<PlaybackSource> savedSources =
                          List<PlaybackSource>.unmodifiable([
                            for (final StreamOption option in episodeSources)
                              PlaybackSource(
                                label: option.label,
                                hoster: option.hoster,
                                quality: option.quality,
                              ),
                          ]);
                      final int? savedActiveSourceIndex =
                          savedSources.isNotEmpty &&
                              activeSourceIndex >= 0 &&
                              activeSourceIndex < savedSources.length
                          ? activeSourceIndex
                          : null;
                      progressNotifier.save(
                        PlaybackProgress(
                          mediaKey: mediaKey,
                          episodeKey: playbackEpisodeKey(
                            season: episode.season,
                            number: episode.number,
                            isMovie: summary.isMovie,
                          ),
                          position: positionMs,
                          total: duration > Duration.zero
                              ? duration.inMilliseconds
                              : null,
                          sources: savedActiveSourceIndex == null
                              ? const []
                              : savedSources,
                          activeSourceIndex: savedActiveSourceIndex,
                          updatedAt: DateTime.now().toUtc(),
                        ),
                      );
                    },
                episodes: episodes,
              ),
            ),
          );
          if (mounted) {
            unawaited(
              ref.read(syncControllerProvider.notifier).flushIfDirtyAfterExit(),
            );
          }
        case MediaMedium.image:
          final ExtensionMangaContent content = await service.pages(
            record,
            entry.id,
          );
          if (!mounted) {
            return;
          }
          if (content.pages.isEmpty) {
            throw const ExtensionException('No pages found');
          }
          final PlaybackProgress? saved = ref
              .read(playbackProgressProvider)
              .value?[mediaKey];
          int initialPageIndex = 0;
          if (saved != null && saved.episodeKey == episodeKey) {
            initialPageIndex = saved.position;
          } else if (saved != null) {
            progressNotifier.clearForMedia(mediaKey);
          }
          final String label = _entryChapterLabel(display);
          final ReaderChapterSource initialChapter = mangaChapterFromContent(
            idPrefix: '${record.metadata.id}_${entry.id}',
            label: label,
            content: content,
            description: record.metadata.title,
          );
          Future<ReaderChapterSource> loadMangaChapter(int index) async {
            final _DisplayEntry target = playableEntries[index];
            final ExtensionEntry targetEntry = target.entry!;
            final ExtensionMangaContent fetched = await service.pages(
              record,
              targetEntry.id,
            );
            if (fetched.pages.isEmpty) {
              throw const ExtensionException('No pages found');
            }
            return mangaChapterFromContent(
              idPrefix: '${record.metadata.id}_${targetEntry.id}',
              label: _entryChapterLabel(target),
              content: fetched,
              description: record.metadata.title,
            );
          }

          final List<ReaderChapterSource> sources = [
            for (int i = 0; i < playableEntries.length; i++)
              if (i == initialIndex)
                initialChapter
              else
                ReaderChapterSource(
                  label: _entryChapterLabel(playableEntries[i]),
                  pages: const [],
                  description: record.metadata.title,
                  load: () => loadMangaChapter(i),
                ),
          ];
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ImageReaderScreen(
                title: summary.title,
                chapterLabel: label,
                coverUrl: summary.coverUrl,
                initialSourceIndex: initialIndex,
                initialPageIndex: initialPageIndex,
                onChapterProgressChanged:
                    (int chapterIndex, int pageIndex, int pageCount) {
                      if (chapterIndex < 0 ||
                          chapterIndex >= playableEntries.length) {
                        return;
                      }
                      if (pageIndex <= 0) {
                        progressNotifier.clearForMedia(mediaKey);
                        return;
                      }
                      final EpisodeInfo episode =
                          playableEntries[chapterIndex].episode;
                      progressNotifier.save(
                        PlaybackProgress(
                          mediaKey: mediaKey,
                          episodeKey: playbackEpisodeKey(
                            season: episode.season,
                            number: episode.number,
                            isMovie: summary.isMovie,
                          ),
                          position: pageIndex,
                          total: pageCount > 0 ? pageCount : null,
                          updatedAt: DateTime.now().toUtc(),
                        ),
                      );
                    },
                sources: sources,
              ),
            ),
          );
          if (mounted) {
            unawaited(
              ref.read(syncControllerProvider.notifier).flushIfDirtyAfterExit(),
            );
          }
        case MediaMedium.text:
          final ExtensionChapterContent content = await service.chapter(
            record,
            entry.id,
          );
          if (!mounted) {
            return;
          }
          if (content.content.trim().isEmpty) {
            throw const ExtensionException('Chapter content is empty');
          }
          final PlaybackProgress? saved = ref
              .read(playbackProgressProvider)
              .value?[mediaKey];
          int initialPageIndex = 0;
          if (saved != null && saved.episodeKey == episodeKey) {
            initialPageIndex = saved.position;
          } else if (saved != null) {
            progressNotifier.clearForMedia(mediaKey);
          }
          final String label = content.title?.trim().isNotEmpty == true
              ? content.title!.trim()
              : _entryChapterLabel(display);
          final ReaderTextSource initialSource = textSourceFromChapter(
            label: label,
            content: content,
            description: record.metadata.title,
          );
          Future<ReaderTextSource> loadTextChapter(int index) async {
            final _DisplayEntry target = playableEntries[index];
            final ExtensionEntry targetEntry = target.entry!;
            final String chapterLabel = _entryChapterLabel(target);
            final ExtensionChapterContent fetched = await service.chapter(
              record,
              targetEntry.id,
            );
            if (fetched.content.trim().isEmpty) {
              throw const ExtensionException('Chapter content is empty');
            }
            final String loadedLabel = fetched.title?.trim().isNotEmpty == true
                ? fetched.title!.trim()
                : chapterLabel;
            return textSourceFromChapter(
              label: loadedLabel,
              content: fetched,
              description: record.metadata.title,
            );
          }

          final List<ReaderTextSource> sources = [
            for (int i = 0; i < playableEntries.length; i++)
              if (i == initialIndex)
                initialSource
              else
                ReaderTextSource(
                  label: _entryChapterLabel(playableEntries[i]),
                  content: '',
                  description: record.metadata.title,
                  load: () => loadTextChapter(i),
                ),
          ];
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => TextReaderScreen(
                title: summary.title,
                chapterLabel: label,
                coverUrl: summary.coverUrl,
                initialSourceIndex: initialIndex,
                initialPageIndex: initialPageIndex,
                onChapterProgressChanged:
                    (int chapterIndex, int pageIndex, int pageCount) {
                      if (chapterIndex < 0 ||
                          chapterIndex >= playableEntries.length) {
                        return;
                      }
                      if (pageIndex <= 0) {
                        progressNotifier.clearForMedia(mediaKey);
                        return;
                      }
                      final EpisodeInfo episode =
                          playableEntries[chapterIndex].episode;
                      progressNotifier.save(
                        PlaybackProgress(
                          mediaKey: mediaKey,
                          episodeKey: playbackEpisodeKey(
                            season: episode.season,
                            number: episode.number,
                            isMovie: summary.isMovie,
                          ),
                          position: pageIndex,
                          total: pageCount > 0 ? pageCount : null,
                          updatedAt: DateTime.now().toUtc(),
                        ),
                      );
                    },
                sources: sources,
              ),
            ),
          );
          if (mounted) {
            unawaited(
              ref.read(syncControllerProvider.notifier).flushIfDirtyAfterExit(),
            );
          }
      }
    } catch (error) {
      if (mounted) {
        final String action = switch (domain.medium) {
          MediaMedium.video => 'load streams',
          MediaMedium.image => 'load pages',
          MediaMedium.text => 'load chapter',
        };
        _showSnackBar('Could not $action: ${_reason(error)}');
      }
    } finally {
      if (_loadingEntryId == entry.id) {
        _loadingEntryId = null;
        _state.notify();
      }
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _reason(Object error) {
    final String message = cleanExtensionError(error);
    return message.replaceFirst(RegExp(r'\.+$'), '');
  }

  void _openExtensions(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const ExtensionsScreen()));
  }
}

class _ExtensionSelectorCard extends StatelessWidget {
  const _ExtensionSelectorCard({
    required this.extensions,
    required this.selectedExtension,
    required this.loadingExtensions,
    required this.onSelectExtension,
    required this.onOpenSearchResults,
    required this.onManageExtensions,
  });

  final List<ExtensionRecord> extensions;
  final ExtensionRecord? selectedExtension;
  final bool loadingExtensions;
  final ValueChanged<String?> onSelectExtension;
  final VoidCallback? onOpenSearchResults;
  final VoidCallback onManageExtensions;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String? selectedId = selectedExtension?.metadata.id;
    final String? validSelectedId =
        selectedId != null &&
            extensions.any(
              (ExtensionRecord record) => record.metadata.id == selectedId,
            )
        ? selectedId
        : null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: SuhamaRadii.xl,
      ),
      child: Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              key: ValueKey<String?>(validSelectedId),
              initialValue: validSelectedId,
              isExpanded: true,
              decoration: const InputDecoration(
                hintText: 'Select extension',
                isDense: true,
              ),
              items: [
                for (final ExtensionRecord record in extensions)
                  DropdownMenuItem<String>(
                    value: record.metadata.id,
                    child: Text(
                      record.metadata.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: loadingExtensions || extensions.isEmpty
                  ? null
                  : onSelectExtension,
            ),
          ),
          const SizedBox(width: SuhamaSpacing.sm),
          IconButton.filledTonal(
            tooltip: 'Search results',
            onPressed: onOpenSearchResults,
            icon: const Icon(Icons.manage_search_rounded),
          ),
          const SizedBox(width: SuhamaSpacing.sm),
          IconButton.filledTonal(
            tooltip: 'Extensions',
            onPressed: onManageExtensions,
            icon: const Icon(Icons.extension_outlined),
          ),
        ],
      ),
    );
  }
}

class _ExtensionErrorCard extends StatelessWidget {
  const _ExtensionErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: SuhamaRadii.xl,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, color: scheme.onErrorContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadyToPlayCard extends StatelessWidget {
  const _ReadyToPlayCard({required this.domain});

  final MediaDomain domain;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: SuhamaRadii.xl,
      ),
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: SuhamaRadii.lg,
            ),
            child: Icon(
              Icons.movie_outlined,
              size: 30,
              color: scheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Ready to ${domain.actionLabel.toLowerCase()}',
            style: text.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Select an extension above to load streams for this movie',
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

_ContinueTarget? _selectContinueTarget(
  PrimaryTracker primary,
  Map<PrimaryTracker, _ContinueTarget?> targets,
) {
  for (final PrimaryTracker tracker in primary.priorityOrder) {
    final _ContinueTarget? target = targets[tracker];
    if (target != null) {
      return target;
    }
  }
  return null;
}

class _ContinueBar extends StatelessWidget {
  const _ContinueBar({
    required this.domain,
    required this.target,
    required this.hasMultipleSeasons,
    required this.loadingEntryId,
    required this.onTapTarget,
  });

  final MediaDomain domain;
  final _ContinueTarget target;
  final bool hasMultipleSeasons;
  final String? loadingEntryId;
  final ValueChanged<_DisplayEntry> onTapTarget;

  bool get _isLoading {
    final String? id = target.display.entry?.id;
    return loadingEntryId != null && id != null && id == loadingEntryId;
  }

  @override
  Widget build(BuildContext context) {
    return _ContinueCard(
      domain: domain,
      eyebrow: 'Continue from ${target.label}',
      episode: target.display.episode,
      hasMultipleSeasons: hasMultipleSeasons,
      emphasized: true,
      isLoading: _isLoading,
      onTap: () => onTapTarget(target.display),
    );
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({
    required this.domain,
    required this.eyebrow,
    required this.episode,
    required this.hasMultipleSeasons,
    required this.emphasized,
    required this.isLoading,
    required this.onTap,
  });

  final MediaDomain domain;
  final String eyebrow;
  final EpisodeInfo episode;
  final bool hasMultipleSeasons;
  final bool emphasized;
  final bool isLoading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final bool isVideo = domain.medium == MediaMedium.video;
    final Color container = emphasized
        ? scheme.primaryContainer
        : scheme.secondaryContainer;
    final Color onContainer = emphasized
        ? scheme.onPrimaryContainer
        : scheme.onSecondaryContainer;
    final String unitLabel = _episodeShortLabel(
      episode,
      isVideo: isVideo,
      hasMultipleSeasons: hasMultipleSeasons,
      full: true,
    );
    final String rawTitle = episode.title.trim();
    final String badge = episode.season != null
        ? (isVideo
              ? 'S${episode.season} E${episode.number}'
              : 'S${episode.season} Ch${episode.number}')
        : (isVideo ? 'Ep ${episode.number}' : 'Ch ${episode.number}');
    final bool showTitle =
        rawTitle.isNotEmpty &&
        !_isRedundantEpisodeTitle(rawTitle, episode.number, badge);
    final String headline = showTitle ? '$unitLabel · $rawTitle' : unitLabel;

    return Material(
      color: container,
      borderRadius: SuhamaRadii.xl,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isLoading ? null : onTap,
        borderRadius: SuhamaRadii.xl,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: SuhamaSpacing.lg,
            vertical: SuhamaSpacing.md,
          ),
          child: Row(
            children: [
              Container(
                width: SuhamaSizes.badgeSmall,
                height: SuhamaSizes.badgeSmall,
                decoration: BoxDecoration(
                  color: onContainer.withValues(alpha: 0.14),
                  borderRadius: SuhamaRadii.md,
                ),
                child: AnimatedSwitcher(
                  duration: SuhamaMotion.label,
                  switchInCurve: SuhamaMotion.enter,
                  switchOutCurve: SuhamaMotion.exit,
                  transitionBuilder: _mediaFadeScaleTransition,
                  child: isLoading
                      ? Center(
                          key: const ValueKey<String>('continue-loading'),
                          child: ExpressiveLoader(size: 20, color: onContainer),
                        )
                      : Icon(
                          isVideo
                              ? Icons.play_arrow_rounded
                              : Icons.menu_book_rounded,
                          key: const ValueKey<String>('continue-idle'),
                          size: SuhamaSizes.icon,
                          color: onContainer,
                        ),
                ),
              ),
              const SizedBox(width: SuhamaSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      eyebrow,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.labelSmall?.copyWith(
                        color: onContainer.withValues(alpha: 0.78),
                      ),
                    ),
                    const SizedBox(height: SuhamaSpacing.xxs),
                    Text(
                      headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(
                        color: onContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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

String _episodeShortLabel(
  EpisodeInfo episode, {
  required bool isVideo,
  required bool hasMultipleSeasons,
  required bool full,
}) {
  if (hasMultipleSeasons && episode.season != null) {
    return isVideo
        ? 'S${episode.season} E${episode.number}'
        : 'S${episode.season} Ch ${episode.number}';
  }
  if (full) {
    return isVideo ? 'Episode ${episode.number}' : 'Chapter ${episode.number}';
  }
  return isVideo ? 'Ep ${episode.number}' : 'Ch ${episode.number}';
}

class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard({
    required this.domain,
    required this.episode,
    required this.isMovie,
    required this.resumeLabel,
    required this.isExpanded,
    required this.isLoading,
    required this.isWatched,
    required this.isUpNext,
    required this.onTap,
    required this.onToggleExpand,
  });

  final MediaDomain domain;
  final EpisodeInfo episode;
  final bool isMovie;
  final String? resumeLabel;
  final bool isExpanded;
  final bool isLoading;
  final bool isWatched;
  final bool isUpNext;
  final VoidCallback onTap;
  final VoidCallback onToggleExpand;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final bool isVideo = domain.medium == MediaMedium.video;
    final String badge = isMovie
        ? 'Movie'
        : episode.season != null
        ? (isVideo
              ? 'S${episode.season} E${episode.number}'
              : 'S${episode.season} Ch${episode.number}')
        : (isVideo ? 'Ep ${episode.number}' : 'Ch ${episode.number}');
    final String score = AppFormatters.scoreOutOfTen(episode.rating);
    final List<String> metaParts = [
      if (episode.airDate != null) AppFormatters.date(episode.airDate!),
      if (episode.runtimeMinutes != null && episode.runtimeMinutes! > 0)
        AppFormatters.runtime(episode.runtimeMinutes!),
    ];
    final String description = episode.description?.trim() ?? '';
    final String rawTitle = episode.title.trim();
    final bool hasThumbnail =
        episode.thumbnailUrl != null && episode.thumbnailUrl!.isNotEmpty;
    final bool showTitle =
        rawTitle.isNotEmpty &&
        !_isRedundantEpisodeTitle(rawTitle, episode.number, badge);
    final RoundedRectangleBorder shape = RoundedRectangleBorder(
      borderRadius: SuhamaRadii.xl,
      side: isUpNext
          ? BorderSide(color: scheme.primary, width: 1.5)
          : BorderSide.none,
    );

    if (!hasThumbnail) {
      final String fallbackTitle = isMovie
          ? 'Full movie'
          : isVideo
          ? 'Episode ${episode.number}'
          : 'Chapter ${episode.number}';
      final String displayTitle = showTitle ? rawTitle : fallbackTitle;
      final List<String> compactMeta = [
        if (!isMovie && episode.season != null) 'Season ${episode.season}',
        ...metaParts,
      ];
      final Color emblemColor = isUpNext
          ? scheme.primaryContainer
          : isWatched
          ? scheme.surfaceContainerHigh
          : scheme.secondaryContainer;
      final Color onEmblemColor = isUpNext
          ? scheme.onPrimaryContainer
          : isWatched
          ? scheme.onSurfaceVariant
          : scheme.onSecondaryContainer;
      final IconData trailingIcon = !episode.isAired
          ? Icons.schedule_rounded
          : isWatched
          ? Icons.check_rounded
          : isVideo
          ? Icons.play_arrow_rounded
          : Icons.menu_book_rounded;

      return Material(
        color: scheme.surfaceContainerLow,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: SuhamaRadii.xl,
          child: Padding(
            padding: const EdgeInsets.all(SuhamaSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: SuhamaSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: emblemColor,
                        borderRadius: SuhamaRadii.md,
                      ),
                      alignment: Alignment.center,
                      child: isMovie
                          ? Icon(
                              Icons.movie_outlined,
                              size: SuhamaSizes.icon,
                              color: onEmblemColor,
                            )
                          : Text(
                              '${episode.number}',
                              style: text.titleMedium?.copyWith(
                                color: onEmblemColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                    const SizedBox(width: SuhamaSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  displayTitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.titleSmall?.copyWith(
                                    color: isWatched
                                        ? scheme.onSurfaceVariant
                                        : scheme.onSurface,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (isUpNext && episode.isAired) ...[
                                const SizedBox(width: SuhamaSpacing.sm),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: SuhamaSpacing.sm,
                                    vertical: SuhamaSpacing.xxs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: scheme.primary,
                                    borderRadius: SuhamaRadii.pill,
                                  ),
                                  child: Text(
                                    'Up next',
                                    style: text.labelSmall?.copyWith(
                                      color: scheme.onPrimary,
                                    ),
                                  ),
                                ),
                              ] else if (!episode.isAired) ...[
                                const SizedBox(width: SuhamaSpacing.sm),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: SuhamaSpacing.sm,
                                    vertical: SuhamaSpacing.xxs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: scheme.tertiaryContainer,
                                    borderRadius: SuhamaRadii.pill,
                                  ),
                                  child: Text(
                                    'Upcoming',
                                    style: text.labelSmall?.copyWith(
                                      color: scheme.onTertiaryContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (compactMeta.isNotEmpty ||
                              score.isNotEmpty ||
                              resumeLabel != null) ...[
                            const SizedBox(height: SuhamaSpacing.xxs),
                            Row(
                              children: [
                                if (resumeLabel != null) ...[
                                  Text(
                                    resumeLabel!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.labelSmall?.copyWith(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (compactMeta.isNotEmpty ||
                                      score.isNotEmpty)
                                    const SizedBox(width: SuhamaSpacing.sm),
                                ],
                                if (compactMeta.isNotEmpty)
                                  Flexible(
                                    child: Text(
                                      compactMeta.join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.bodySmall?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                if (compactMeta.isNotEmpty && score.isNotEmpty)
                                  const SizedBox(width: SuhamaSpacing.sm),
                                if (score.isNotEmpty) ...[
                                  Icon(
                                    Icons.star_rounded,
                                    size: SuhamaSizes.iconTiny + 2,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(width: SuhamaSpacing.xxs),
                                  Text(
                                    score,
                                    style: text.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: SuhamaSpacing.sm),
                    SizedBox(
                      width: SuhamaSizes.badgeSmall,
                      height: SuhamaSizes.badgeSmall,
                      child: Center(
                        child: isLoading
                            ? ExpressiveLoader(size: 22, color: scheme.primary)
                            : Icon(
                                trailingIcon,
                                size: SuhamaSizes.icon,
                                color: isUpNext
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                              ),
                      ),
                    ),
                  ],
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: SuhamaSpacing.sm),
                  _ExpandableEpisodeDescription(
                    description: description,
                    isExpanded: isExpanded,
                    onToggleExpand: onToggleExpand,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final bool hasBodyContent =
        showTitle ||
        metaParts.isNotEmpty ||
        description.isNotEmpty ||
        resumeLabel != null;

    return Material(
      color: scheme.surfaceContainerLow,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          InkWell(
            onTap: onTap,
            borderRadius: SuhamaRadii.xl,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: MediaImage(
                        url: episode.thumbnailUrl,
                        memCacheWidth: 720,
                      ),
                    ),
                    Positioned(
                      left: -1,
                      top: -1,
                      right: -1,
                      bottom: -1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.45, 1.0],
                            colors: [
                              Colors.transparent,
                              SuhamaColors.scrim.withValues(alpha: 0.68),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: SuhamaSpacing.md,
                      bottom: SuhamaSpacing.md,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: isUpNext
                              ? scheme.primaryContainer
                              : isWatched
                              ? scheme.surfaceContainerHighest.withValues(
                                  alpha: 0.94,
                                )
                              : scheme.surface.withValues(alpha: 0.9),
                          borderRadius: SuhamaRadii.pill,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isWatched) ...[
                              Icon(
                                Icons.check_rounded,
                                size: 14,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: SuhamaSpacing.xs),
                            ],
                            Text(
                              badge,
                              style: text.labelMedium?.copyWith(
                                color: isUpNext
                                    ? scheme.onPrimaryContainer
                                    : isWatched
                                    ? scheme.onSurfaceVariant
                                    : scheme.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (episode.isAired)
                      Positioned(
                        right: SuhamaSpacing.md,
                        bottom: SuhamaSpacing.md,
                        child: Container(
                          width: SuhamaSizes.badgeSmall,
                          height: SuhamaSizes.badgeSmall,
                          decoration: BoxDecoration(
                            color: SuhamaColors.scrim.withValues(alpha: 0.64),
                            borderRadius: SuhamaRadii.pill,
                          ),
                          child: Icon(
                            isVideo
                                ? Icons.play_arrow_rounded
                                : Icons.menu_book_rounded,
                            size: SuhamaSizes.icon,
                            color: SuhamaColors.onMedia,
                          ),
                        ),
                      ),
                    if (score.isNotEmpty)
                      Positioned(
                        right: SuhamaSpacing.md,
                        top: SuhamaSpacing.md,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.surface.withValues(alpha: 0.9),
                            borderRadius: SuhamaRadii.pill,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.star_rounded,
                                size: 14,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: SuhamaSpacing.xs),
                              Text(
                                score,
                                style: text.labelMedium?.copyWith(
                                  color: scheme.onSurface,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (!episode.isAired)
                      Positioned(
                        left: SuhamaSpacing.md,
                        top: SuhamaSpacing.md,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.tertiaryContainer,
                            borderRadius: SuhamaRadii.pill,
                          ),
                          child: Text(
                            'Upcoming',
                            style: text.labelMedium?.copyWith(
                              color: scheme.onTertiaryContainer,
                            ),
                          ),
                        ),
                      )
                    else if (isUpNext)
                      Positioned(
                        left: SuhamaSpacing.md,
                        top: SuhamaSpacing.md,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: SuhamaRadii.pill,
                          ),
                          child: Text(
                            'Up next',
                            style: text.labelMedium?.copyWith(
                              color: scheme.onPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (hasBodyContent)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (showTitle)
                          Text(
                            rawTitle,
                            style: text.titleMedium?.copyWith(
                              color: isWatched
                                  ? scheme.onSurfaceVariant
                                  : scheme.onSurface,
                            ),
                          ),
                        if (metaParts.isNotEmpty || resumeLabel != null) ...[
                          if (showTitle)
                            const SizedBox(height: SuhamaSpacing.xs),
                          Row(
                            children: [
                              if (resumeLabel != null) ...[
                                Text(
                                  resumeLabel!,
                                  style: text.labelMedium?.copyWith(
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (metaParts.isNotEmpty)
                                  const SizedBox(width: SuhamaSpacing.sm),
                              ],
                              if (metaParts.isNotEmpty)
                                Flexible(
                                  child: Text(
                                    metaParts.join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                        if (description.isNotEmpty) ...[
                          if (showTitle ||
                              metaParts.isNotEmpty ||
                              resumeLabel != null)
                            const SizedBox(height: SuhamaSpacing.sm),
                          _ExpandableEpisodeDescription(
                            description: description,
                            isExpanded: isExpanded,
                            onToggleExpand: onToggleExpand,
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedSwitcher(
                duration: SuhamaMotion.fast,
                switchInCurve: SuhamaMotion.enter,
                switchOutCurve: SuhamaMotion.exit,
                transitionBuilder: _mediaFadeScaleTransition,
                child: isLoading
                    ? ColoredBox(
                        key: const ValueKey<String>('episode-loading'),
                        color: scheme.surface.withValues(alpha: 0.52),
                        child: Center(
                          child: ExpressiveLoader(
                            size: 32,
                            color: scheme.primary,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(
                        key: ValueKey<String>('episode-idle'),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpandableEpisodeDescription extends StatelessWidget {
  const _ExpandableEpisodeDescription({
    required this.description,
    required this.isExpanded,
    required this.onToggleExpand,
  });

  final String description;
  final bool isExpanded;
  final VoidCallback onToggleExpand;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedSize(
          duration: SuhamaMotion.label,
          curve: SuhamaMotion.enter,
          alignment: Alignment.topLeft,
          child: Text(
            description,
            maxLines: isExpanded ? null : 2,
            overflow: isExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
            style: text.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ),
        if (description.length > 110)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onToggleExpand,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: Text(isExpanded ? 'Show less' : 'Show more'),
            ),
          ),
      ],
    );
  }
}

bool _isRedundantEpisodeTitle(String title, int number, String badge) {
  final String normalized = title.trim().toLowerCase();
  if (normalized.isEmpty || normalized == badge.toLowerCase()) {
    return true;
  }
  final RegExp pattern = RegExp(
    r'^(?:ep\.?|episode|ch\.?|chapter)\s*0*' + number.toString() + r'$',
  );
  return pattern.hasMatch(normalized);
}

class _SearchResultsSheet extends StatefulWidget {
  const _SearchResultsSheet({
    required this.extension,
    required this.query,
    required this.initialResult,
    required this.loadPage,
    required this.onSearchUpdated,
  });

  final ExtensionRecord extension;
  final String query;
  final ExtensionPagedResult? initialResult;
  final Future<ExtensionPagedResult> Function(String query, int page) loadPage;
  final void Function(String query, ExtensionPagedResult result)
  onSearchUpdated;

  @override
  State<_SearchResultsSheet> createState() => _SearchResultsSheetState();
}

class _SearchResultsSheetState extends State<_SearchResultsSheet> {
  final List<ExtensionMediaItem> _items = [];
  final ScrollController _scrollController = ScrollController();
  late final TextEditingController _queryController;
  final FocusNode _queryFocusNode = FocusNode();
  late String _activeQuery;
  int _requestToken = 0;
  int _page = 0;
  bool _hasMore = false;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _activeQuery = widget.query.trim();
    _queryController = TextEditingController(text: _activeQuery);
    _scrollController.addListener(_onScroll);
    final ExtensionPagedResult? initial = widget.initialResult;
    if (initial != null) {
      _items.addAll(initial.items);
      _page = 1;
      _hasMore = initial.hasMore;
    } else if (_activeQuery.isNotEmpty) {
      _loading = true;
      Future.microtask(_loadFirstPage);
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _queryController.dispose();
    _queryFocusNode.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) {
      return;
    }
    final ScrollPosition position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  void _submitSearch(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return;
    }
    _queryFocusNode.unfocus();
    _activeQuery = trimmed;
    _items.clear();
    _page = 0;
    _hasMore = false;
    _loadingMore = false;
    _loadFirstPage();
  }

  Future<void> _loadFirstPage() async {
    final String query = _activeQuery;
    if (query.isEmpty) {
      return;
    }
    final int token = ++_requestToken;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final ExtensionPagedResult result = await widget.loadPage(query, 1);
      if (!mounted || token != _requestToken) {
        return;
      }
      widget.onSearchUpdated(query, result);
      setState(() {
        _items
          ..clear()
          ..addAll(result.items);
        _page = 1;
        _hasMore = result.hasMore;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || token != _requestToken) {
        return;
      }
      setState(() {
        _loading = false;
        _error = cleanExtensionError(error);
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore || _activeQuery.isEmpty) {
      return;
    }
    final String query = _activeQuery;
    final int token = _requestToken;
    setState(() {
      _loadingMore = true;
      _error = null;
    });
    final int nextPage = _page + 1;
    try {
      final ExtensionPagedResult result = await widget.loadPage(
        query,
        nextPage,
      );
      if (!mounted || token != _requestToken) {
        return;
      }
      setState(() {
        _items.addAll(result.items);
        _page = nextPage;
        _hasMore = result.hasMore;
        _loadingMore = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || token != _requestToken) {
        return;
      }
      setState(() {
        _loadingMore = false;
        _error = cleanExtensionError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final double viewInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: viewInset),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.82,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Search results',
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: SuhamaSpacing.xxs),
                        Text(
                          widget.extension.metadata.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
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
            Padding(
              padding: const EdgeInsets.fromLTRB(
                SuhamaSpacing.lg,
                0,
                SuhamaSpacing.lg,
                SuhamaSpacing.md,
              ),
              child: SuhamaSearchField(
                controller: _queryController,
                focusNode: _queryFocusNode,
                hintText: 'Search',
                onChanged: (_) => setState(() {}),
                onSubmitted: _submitSearch,
                onClear: () {
                  _queryController.clear();
                  _queryFocusNode.requestFocus();
                  setState(() {});
                },
              ),
            ),
            const Divider(height: 1),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading && _items.isEmpty) {
      return const LoadingStateView(message: 'Searching');
    }
    if (_error != null && _items.isEmpty) {
      return ErrorStateView(
        title: 'Could not search',
        message: _error!,
        onRetry: _loadFirstPage,
      );
    }
    if (_items.isEmpty) {
      return const EmptyStateView(
        icon: Icons.search_off_rounded,
        title: 'No matching results',
      );
    }
    return ListView.separated(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: _items.length + 1,
      separatorBuilder: (BuildContext context, int index) =>
          const SizedBox(height: 10),
      itemBuilder: (BuildContext context, int index) {
        if (index == _items.length) {
          return _buildFooter(context);
        }
        final ExtensionMediaItem item = _items[index];
        return _SearchResultTile(
          item: item,
          onTap: () => Navigator.of(context).pop(item),
        );
      },
    );
  }

  Widget _buildFooter(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Center(child: ExpressiveLoader(size: 28)),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: _loadMore, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (_hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: OutlinedButton(
            onPressed: _loadMore,
            child: const Text('Load more'),
          ),
        ),
      );
    }
    return const SizedBox(height: 8);
  }
}

class _SearchResultTile extends StatelessWidget {
  const _SearchResultTile({required this.item, required this.onTap});

  final ExtensionMediaItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String description = item.description?.trim() ?? '';
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: SuhamaRadii.lg,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 52,
                height: 74,
                child: MediaImage(
                  url: item.coverUrl,
                  width: 52,
                  height: 74,
                  memCacheWidth: 156,
                  borderRadius: SuhamaRadii.sm,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
