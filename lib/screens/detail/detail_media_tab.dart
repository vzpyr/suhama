import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/enums.dart';
import '../../core/formatters.dart';
import '../../core/models.dart';
import '../../extensions/extension_mappers.dart';
import '../../extensions/extension_models.dart';
import '../../extensions/extension_providers.dart';
import '../../extensions/extension_service.dart';
import '../../players/image/image_reader_screen.dart';
import '../../players/text/text_reader_screen.dart';
import '../../players/video/video_player_screen.dart';
import '../../widgets/expressive_loader.dart';
import '../../widgets/media_image.dart';
import '../../widgets/state_views.dart';
import '../../widgets/suhama_search_field.dart';
import '../extensions/extensions_screen.dart';
import '../../theme/suhama_tokens.dart';

class DetailMediaTab extends ConsumerStatefulWidget {
  const DetailMediaTab({super.key, required this.detail});

  final MediaDetail detail;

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

class _DetailMediaTabState extends ConsumerState<DetailMediaTab> {
  int? _selectedSeason;
  final Set<String> _expandedEntries = {};
  ExtensionRecord? _selectedExtension;
  ExtensionDetail? _extensionDetail;
  ExtensionPagedResult? _searchResult;
  String? _searchQuery;
  String? _selectedItemId;
  bool _loadingExtension = false;
  bool _didAutoSelectExtension = false;
  String? _extensionError;
  String? _loadingEntryId;
  int _loadToken = 0;

  @override
  Widget build(BuildContext context) {
    final MediaDetail detail = widget.detail;
    final MediaDomain domain = detail.summary.domain;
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
    final ExtensionRecord? selectedExtension = _selectedExtension;
    final bool hasSelectedExtension = selectedExtension != null;
    final List<_DisplayEntry> entries = hasSelectedExtension
        ? _extensionDetail == null
              ? const []
              : [
                  for (int i = 0; i < _extensionDetail!.entries.length; i++)
                    _DisplayEntry(
                      episode: extensionEntryToEpisode(
                        _extensionDetail!.entries[i],
                        i,
                      ),
                      entry: _extensionDetail!.entries[i],
                    ),
                ]
        : [
            for (final EpisodeInfo episode in detail.episodes)
              _DisplayEntry(episode: episode),
          ];
    final List<int> seasons = _collectSeasons(entries);
    final int? activeSeason =
        _selectedSeason != null && seasons.contains(_selectedSeason)
        ? _selectedSeason
        : null;
    final List<_DisplayEntry> filteredEntries = activeSeason == null
        ? entries
        : entries
              .where(
                (_DisplayEntry entry) => entry.episode.season == activeSeason,
              )
              .toList();

    return ListView(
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
          else if (filteredEntries.isNotEmpty)
            ..._buildEntriesSection(
              context,
              domain,
              filteredEntries,
              seasons,
              activeSeason,
              isExtensionContent: true,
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
            filteredEntries,
            seasons,
            activeSeason,
            isExtensionContent: false,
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
    );
  }

  List<Widget> _buildEntriesSection(
    BuildContext context,
    MediaDomain domain,
    List<_DisplayEntry> filteredEntries,
    List<int> seasons,
    int? activeSeason, {
    required bool isExtensionContent,
  }) {
    final bool isVideo = domain.medium == MediaMedium.video;
    return [
      if (seasons.length > 1) ...[
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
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
          ),
        ),
        const SizedBox(height: 14),
      ],
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 12),
        child: Text(
          filteredEntries.length == 1
              ? '1 ${isVideo ? 'episode' : 'chapter'}'
              : '${filteredEntries.length} ${domain.unitPlural.toLowerCase()}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      for (int i = 0; i < filteredEntries.length; i++) ...[
        if (i > 0) const SizedBox(height: 14),
        _EpisodeCard(
          domain: domain,
          episode: filteredEntries[i].episode,
          isExpanded: _expandedEntries.contains(filteredEntries[i].key),
          isLoading:
              isExtensionContent &&
              filteredEntries[i].entry != null &&
              _loadingEntryId == filteredEntries[i].entry!.id,
          onTap: () {
            if (isExtensionContent) {
              _openEntryContent(filteredEntries[i]);
            } else {
              _showSnackBar(
                'Select an extension to ${domain.actionLabel.toLowerCase()}',
              );
            }
          },
          onToggleExpand: () {
            final String key = filteredEntries[i].key;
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

  ExtensionRecord? _findExtension(List<ExtensionRecord> records, String id) {
    for (final ExtensionRecord record in records) {
      if (record.metadata.id == id) {
        return record;
      }
    }
    return null;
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
        setState(() {
          _searchResult = paged;
          _selectedItemId = null;
          _extensionDetail = null;
          _extensionError = 'No results found';
          _loadingExtension = false;
        });
        return;
      }
      final ExtensionMediaItem first = paged.items.first;
      setState(() {
        _searchResult = paged;
        _selectedItemId = first.id;
      });
      await _loadDetail(record, first.id, token);
    } catch (error) {
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _extensionDetail = null;
        _extensionError = _reason(error);
        _loadingExtension = false;
      });
    }
  }

  Future<void> _loadDetail(
    ExtensionRecord record,
    String itemId,
    int token,
  ) async {
    setState(() {
      _selectedItemId = itemId;
      _extensionDetail = null;
      _extensionError = null;
      _loadingExtension = true;
      _selectedSeason = null;
      _expandedEntries.clear();
    });
    try {
      final ExtensionService service = await ref.read(
        extensionServiceProvider.future,
      );
      final ExtensionDetail detail = await service.details(record, itemId);
      if (!mounted || token != _loadToken) {
        return;
      }
      final String emptyMessage =
          widget.detail.summary.domain.medium == MediaMedium.video
          ? 'No episodes found'
          : 'No chapters found';
      setState(() {
        _extensionDetail = detail;
        _loadingExtension = false;
        _extensionError = detail.entries.isEmpty ? emptyMessage : null;
      });
    } catch (error) {
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _extensionDetail = null;
        _extensionError = _reason(error);
        _loadingExtension = false;
      });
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
    final MediaDomain domain = widget.detail.summary.domain;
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
          final EpisodeInfo episode = display.episode;
          final String episodeTitle = episode.title.trim().isNotEmpty
              ? episode.title.trim()
              : 'Episode ${episode.number}';
          final String subtitle = episode.season != null
              ? 'S${episode.season} E${episode.number} · $episodeTitle'
              : episodeTitle;
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => VideoPlayerScreen(
                title: widget.detail.summary.title,
                episodes: [
                  PlayerEpisodeItem(
                    number: episode.number,
                    title: episodeTitle,
                    subtitle: subtitle,
                    sources: sources,
                  ),
                ],
              ),
            ),
          );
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
          final String label = entry.title.trim().isNotEmpty
              ? entry.title.trim()
              : 'Chapter ${display.episode.number}';
          final chapter = mangaChapterFromContent(
            idPrefix: '${record.metadata.id}_${entry.id}',
            label: label,
            content: content,
            description: record.metadata.title,
          );
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ImageReaderScreen(
                title: widget.detail.summary.title,
                chapterLabel: label,
                sources: [chapter],
              ),
            ),
          );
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
          final String label = content.title?.trim().isNotEmpty == true
              ? content.title!.trim()
              : entry.title.trim().isNotEmpty
              ? entry.title.trim()
              : 'Chapter ${display.episode.number}';
          final source = textSourceFromChapter(
            label: label,
            content: content,
            description: record.metadata.title,
          );
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => TextReaderScreen(
                title: widget.detail.summary.title,
                chapterLabel: label,
                sources: [source],
              ),
            ),
          );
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
      if (mounted) {
        setState(() {
          if (_loadingEntryId == entry.id) {
            _loadingEntryId = null;
          }
        });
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

class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard({
    required this.domain,
    required this.episode,
    required this.isExpanded,
    required this.isLoading,
    required this.onTap,
    required this.onToggleExpand,
  });

  final MediaDomain domain;
  final EpisodeInfo episode;
  final bool isExpanded;
  final bool isLoading;
  final VoidCallback onTap;
  final VoidCallback onToggleExpand;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final bool isVideo = domain.medium == MediaMedium.video;
    final String badge = episode.season != null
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
    final bool hasBodyContent =
        !hasThumbnail ||
        showTitle ||
        metaParts.isNotEmpty ||
        description.isNotEmpty;

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: SuhamaRadii.xl,
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasThumbnail)
                  Stack(
                    children: [
                      AspectRatio(
                        aspectRatio: 16 / 9,
                        child: MediaImage(
                          url: episode.thumbnailUrl,
                          memCacheWidth: 720,
                        ),
                      ),
                      Positioned(
                        left: 12,
                        bottom: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.surface.withValues(alpha: 0.9),
                            borderRadius: SuhamaRadii.pill,
                          ),
                          child: Text(
                            badge,
                            style: text.labelMedium?.copyWith(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      if (score.isNotEmpty)
                        Positioned(
                          right: 12,
                          top: 12,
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
                                const SizedBox(width: 4),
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
                          left: 12,
                          top: 12,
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
                        ),
                    ],
                  ),
                if (hasBodyContent)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!hasThumbnail) ...[
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.secondaryContainer,
                                  borderRadius: SuhamaRadii.pill,
                                ),
                                child: Text(
                                  badge,
                                  style: text.labelMedium?.copyWith(
                                    color: scheme.onSecondaryContainer,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (score.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Icon(
                                  Icons.star_rounded,
                                  size: 15,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 3),
                                Text(score, style: text.labelMedium),
                              ],
                              if (!episode.isAired) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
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
                          if (showTitle ||
                              metaParts.isNotEmpty ||
                              description.isNotEmpty)
                            const SizedBox(height: 8),
                        ],
                        if (showTitle) Text(rawTitle, style: text.titleMedium),
                        if (metaParts.isNotEmpty) ...[
                          if (showTitle) const SizedBox(height: 4),
                          Text(
                            metaParts.join(' · '),
                            style: text.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (description.isNotEmpty) ...[
                          if (showTitle || metaParts.isNotEmpty)
                            const SizedBox(height: 8),
                          AnimatedSize(
                            duration: SuhamaMotion.label,
                            curve: SuhamaMotion.enter,
                            alignment: Alignment.topLeft,
                            child: Text(
                              description,
                              maxLines: isExpanded ? null : 2,
                              overflow: isExpanded
                                  ? TextOverflow.visible
                                  : TextOverflow.ellipsis,
                              style: text.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                height: 1.45,
                              ),
                            ),
                          ),
                          if (description.length > 110) ...[
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                onPressed: onToggleExpand,
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),
                                child: Text(
                                  isExpanded ? 'Show less' : 'Show more',
                                ),
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (isLoading)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: scheme.surface.withValues(alpha: 0.52),
                  child: Center(
                    child: ExpressiveLoader(size: 32, color: scheme.primary),
                  ),
                ),
              ),
            ),
        ],
      ),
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
