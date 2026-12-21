import 'package:material_ui/material_ui.dart';

import '../../core/enums.dart';
import '../../core/formatters.dart';
import '../../core/models.dart';
import '../../players/image/image_reader_screen.dart';
import '../../players/text/text_reader_screen.dart';
import '../../players/video/sample_streams.dart';
import '../../players/video/video_player_screen.dart';
import '../../widgets/media_image.dart';
import '../../widgets/state_views.dart';
import '../sources/sources_screen.dart';

class DetailMediaTab extends StatefulWidget {
  const DetailMediaTab({super.key, required this.detail});

  final MediaDetail detail;

  @override
  State<DetailMediaTab> createState() => _DetailMediaTabState();
}

class _DetailMediaTabState extends State<DetailMediaTab> {
  int? _selectedSeason;
  final Set<String> _expandedEpisodes = {};

  @override
  Widget build(BuildContext context) {
    final MediaDetail detail = widget.detail;
    final MediaDomain domain = detail.summary.domain;
    final bool isVideo = domain.medium == MediaMedium.video;
    final bool isImage = domain.medium == MediaMedium.image;
    final bool isText = domain.medium == MediaMedium.text;
    final List<int> seasons = _collectSeasons(detail.episodes);
    final int? activeSeason =
        _selectedSeason != null && seasons.contains(_selectedSeason)
        ? _selectedSeason
        : null;
    final List<EpisodeInfo> filteredEpisodes = activeSeason == null
        ? detail.episodes
        : detail.episodes
              .where((episode) => episode.season == activeSeason)
              .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        _SourceSelectorCard(
          domain: domain,
          onSwitch: () => _showExtensionPicker(context, domain),
          onTestPlayer: isVideo
              ? () => _openTestPlayer(context, title: detail.summary.title)
              : isImage
              ? () => _openTestReader(context, title: detail.summary.title)
              : isText
              ? () => _openTestTextReader(context, title: detail.summary.title)
              : null,
          testLabel: isVideo ? 'Open test player' : 'Open test reader',
          testIcon: isVideo
              ? Icons.play_arrow_rounded
              : isText
              ? Icons.article_rounded
              : Icons.menu_book_rounded,
        ),
        const SizedBox(height: 20),
        if (detail.episodes.isNotEmpty) ...[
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
              filteredEpisodes.length == 1
                  ? '1 ${isVideo ? 'episode' : 'chapter'}'
                  : '${filteredEpisodes.length} ${domain.unitPlural.toLowerCase()}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          for (int i = 0; i < filteredEpisodes.length; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            _EpisodeCard(
              episode: filteredEpisodes[i],
              isExpanded: _expandedEpisodes.contains(
                _episodeKey(filteredEpisodes[i]),
              ),
              onTap: () {
                if (isVideo) {
                  final EpisodeInfo episode = filteredEpisodes[i];
                  final String epSub = episode.season != null
                      ? 'S${episode.season} E${episode.number} · ${episode.title}'
                      : 'Episode ${episode.number}';
                  _openTestPlayer(
                    context,
                    title: detail.summary.title,
                    subtitle: epSub,
                    episodeNumber: episode.number,
                  );
                  return;
                }
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Install an extension to read')),
                );
              },
              onToggleExpand: () {
                final String key = _episodeKey(filteredEpisodes[i]);
                setState(() {
                  if (_expandedEpisodes.contains(key)) {
                    _expandedEpisodes.remove(key);
                  } else {
                    _expandedEpisodes.add(key);
                  }
                });
              },
            ),
          ],
        ] else if (detail.summary.isMovie) ...[
          _ReadyToPlayCard(
            domain: domain,
            onManageSources: () => _openSources(context),
            onTestPlayer: isVideo
                ? () => _openTestPlayer(
                    context,
                    title: detail.summary.title,
                    subtitle: 'Test stream',
                  )
                : null,
          ),
        ] else ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: EmptyStateView(
              icon: isVideo
                  ? Icons.video_library_outlined
                  : isText
                  ? Icons.article_outlined
                  : Icons.menu_book_outlined,
              title: isVideo ? 'No episodes loaded' : 'No chapters loaded',
              subtitle:
                  'Install an extension to load ${domain.unitPlural.toLowerCase()} for this title.',
              actionLabel: 'Manage sources',
              onAction: () => _openSources(context),
            ),
          ),
        ],
      ],
    );
  }

  String _episodeKey(EpisodeInfo episode) {
    return '${episode.season ?? 0}_${episode.number}';
  }

  List<int> _collectSeasons(List<EpisodeInfo> episodes) {
    final Set<int> seasons = {};
    for (final EpisodeInfo episode in episodes) {
      if (episode.season != null) {
        seasons.add(episode.season!);
      }
    }
    final List<int> sorted = seasons.toList()..sort();
    return sorted;
  }

  void _openSources(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SourcesScreen()));
  }

  void _openTestPlayer(
    BuildContext context, {
    required String title,
    String? subtitle,
    int episodeNumber = 1,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VideoPlayerScreen(
          title: title,
          episodes: [
            PlayerEpisodeItem(
              number: episodeNumber,
              title: title,
              subtitle: subtitle ?? 'Test stream',
              sources: SampleStreams.testSources,
            ),
          ],
        ),
      ),
    );
  }

  void _openTestReader(BuildContext context, {required String title}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ImageReaderScreen(title: title, chapterLabel: 'Chapter 1'),
      ),
    );
  }

  void _openTestTextReader(BuildContext context, {required String title}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            TextReaderScreen(title: title, chapterLabel: 'Chapter 1'),
      ),
    );
  }

  Future<void> _showExtensionPicker(BuildContext context, MediaDomain domain) {
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Select extension', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 16),
              EmptyStateView(
                icon: Icons.extension_off_outlined,
                title: domain.emptyExtensionsMessage,
                subtitle: 'Install a compatible extension to browse and load this title from an external source.',
                actionLabel: 'Manage sources',
                onAction: () {
                  Navigator.of(sheetContext).pop();
                  _openSources(context);
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SourceSelectorCard extends StatelessWidget {
  const _SourceSelectorCard({
    required this.domain,
    required this.onSwitch,
    this.onTestPlayer,
    this.testLabel = 'Open test player',
    this.testIcon = Icons.play_arrow_rounded,
  });

  final MediaDomain domain;
  final VoidCallback onSwitch;
  final VoidCallback? onTestPlayer;
  final String testLabel;
  final IconData testIcon;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.extension_outlined,
                  color: scheme.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Source', style: text.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      'No extension selected',
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton(onPressed: onSwitch, child: const Text('Switch')),
            ],
          ),
          if (onTestPlayer != null) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: onTestPlayer,
                icon: Icon(testIcon),
                label: Text(testLabel),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReadyToPlayCard extends StatelessWidget {
  const _ReadyToPlayCard({
    required this.domain,
    required this.onManageSources,
    this.onTestPlayer,
  });

  final MediaDomain domain;
  final VoidCallback onManageSources;
  final VoidCallback? onTestPlayer;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(20),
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
            'No extension installed for ${domain.label}. Install an extension package to load streams.',
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              if (onTestPlayer != null)
                FilledButton.icon(
                  onPressed: onTestPlayer,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Open test player'),
                ),
              FilledButton.tonal(
                onPressed: onManageSources,
                child: const Text('Manage sources'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard({
    required this.episode,
    required this.isExpanded,
    required this.onTap,
    required this.onToggleExpand,
  });

  final EpisodeInfo episode;
  final bool isExpanded;
  final VoidCallback onTap;
  final VoidCallback onToggleExpand;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final String badge = episode.season != null
        ? 'S${episode.season} E${episode.number}'
        : 'Ep ${episode.number}';
    final String score = AppFormatters.scoreOutOfTen(episode.rating);
    final List<String> metaParts = [
      if (episode.airDate != null) AppFormatters.date(episode.airDate!),
      if (episode.runtimeMinutes != null && episode.runtimeMinutes! > 0)
        AppFormatters.runtime(episode.runtimeMinutes!),
    ];
    final String description = episode.description?.trim() ?? '';

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (episode.thumbnailUrl != null &&
                episode.thumbnailUrl!.isNotEmpty)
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
                        borderRadius: BorderRadius.circular(999),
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
                          borderRadius: BorderRadius.circular(999),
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
                          borderRadius: BorderRadius.circular(999),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (episode.thumbnailUrl == null ||
                      episode.thumbnailUrl!.isEmpty) ...[
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(999),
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
                              borderRadius: BorderRadius.circular(999),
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
                    const SizedBox(height: 8),
                  ],
                  Text(
                    episode.title.isNotEmpty ? episode.title : badge,
                    style: text.titleMedium,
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
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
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
                      const SizedBox(height: 2),
                      GestureDetector(
                        onTap: onToggleExpand,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            isExpanded ? 'Show less' : 'Show more',
                            style: text.labelMedium?.copyWith(
                              color: scheme.primary,
                            ),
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
    );
  }
}
