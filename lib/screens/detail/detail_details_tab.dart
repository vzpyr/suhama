import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/enums.dart';
import '../../core/formatters.dart';
import '../../core/models.dart';
import '../../theme/suhama_scroll.dart';
import '../../widgets/expressive_loader.dart';
import '../../widgets/media_carousel.dart';
import '../../widgets/media_image.dart';
import '../../widgets/suhama_reveal.dart';
import 'character_sheet.dart';
import 'detail_screen.dart';
import '../../theme/suhama_tokens.dart';

class DetailDetailsTabState {
  bool synopsisExpanded = false;
  bool showSpoilers = false;
  String? selectedLanguage;
}

class DetailDetailsTab extends StatefulWidget {
  const DetailDetailsTab({
    super.key,
    required this.detail,
    this.state,
    this.controller,
  });

  final MediaDetail detail;
  final DetailDetailsTabState? state;
  final ScrollController? controller;

  @override
  State<DetailDetailsTab> createState() => _DetailDetailsTabState();
}

class _DetailDetailsTabState extends State<DetailDetailsTab> {
  late DetailDetailsTabState _state;

  @override
  void initState() {
    super.initState();
    _state = widget.state ?? DetailDetailsTabState();
  }

  @override
  void didUpdateWidget(covariant DetailDetailsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state != null && widget.state != oldWidget.state) {
      _state = widget.state!;
    }
  }

  @override
  Widget build(BuildContext context) {
    final MediaDetail detail = widget.detail;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final String cleanedSynopsis = _cleanText(
      detail.description ?? detail.summary.overview ?? '',
    );
    final List<String> availableLanguages = _collectLanguages(
      detail.characters,
    );
    final String? activeLanguage =
        _state.selectedLanguage != null &&
            availableLanguages.contains(_state.selectedLanguage)
        ? _state.selectedLanguage
        : (availableLanguages.isNotEmpty ? availableLanguages.first : null);
    final bool hasSpoilers = detail.tags.any((tag) => tag.isSpoiler);
    final List<MediaTag> visibleTags = detail.tags
        .where((tag) => _state.showSpoilers || !tag.isSpoiler)
        .toList();
    final List<_InfoEntry> infoEntries = _buildInfoEntries(detail);
    final bool hasStatsStrip =
        detail.ratings.isNotEmpty ||
        detail.stats.isNotEmpty ||
        (detail.dropRate != null && detail.dropRate!.isNotEmpty) ||
        detail.statusCounts.isNotEmpty;

    return SuhamaReveal(
      child: ListView(
        controller: widget.controller,
        key: PageStorageKey<String>('detail_details_${detail.summary.heroTag}'),
        padding: const EdgeInsets.fromLTRB(0, 16, 0, 40),
        children: [
          if (detail.nextAiring != null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _NextAiringCard(info: detail.nextAiring!),
            ),
            const SizedBox(height: 16),
          ],
          if (cleanedSynopsis.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Synopsis', style: text.titleMedium),
                    const SizedBox(height: 10),
                    AnimatedSize(
                      duration: SuhamaMotion.medium,
                      curve: SuhamaMotion.enter,
                      alignment: Alignment.topLeft,
                      child: Text(
                        cleanedSynopsis,
                        maxLines: _state.synopsisExpanded ? null : 5,
                        overflow: _state.synopsisExpanded
                            ? TextOverflow.visible
                            : TextOverflow.ellipsis,
                        style: text.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (cleanedSynopsis.length > 220 ||
                        cleanedSynopsis.split('\n').length > 4) ...[
                      const SizedBox(height: 4),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () {
                            setState(() {
                              _state.synopsisExpanded =
                                  !_state.synopsisExpanded;
                            });
                          },
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: Text(
                            _state.synopsisExpanded ? 'Show less' : 'Show more',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (hasStatsStrip) ...[
            _StatsStrip(detail: detail),
            const SizedBox(height: 16),
          ],
          if (detail.rankings.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final MediaRanking ranking in detail.rankings)
                    _RankingBadge(ranking: ranking),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (infoEntries.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Information', style: text.titleMedium),
                    const SizedBox(height: 12),
                    for (int i = 0; i < infoEntries.length; i++) ...[
                      if (i > 0)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Divider(
                            color: scheme.outlineVariant.withValues(
                              alpha: 0.35,
                            ),
                          ),
                        ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 112,
                            child: Text(
                              infoEntries[i].label,
                              style: text.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              infoEntries[i].value,
                              style: text.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
          if (detail.genres.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: _SectionTitle(title: 'Genres'),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final String genre in detail.genres)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: SuhamaRadii.pill,
                      ),
                      child: Text(
                        genre,
                        style: text.labelLarge?.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
          if (detail.tags.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Expanded(child: _SectionTitle(title: 'Tags')),
                  if (hasSpoilers)
                    FilterChip(
                      selected: _state.showSpoilers,
                      showCheckmark: false,
                      chipAnimationStyle: SuhamaMotion.instant,
                      label: Text(
                        _state.showSpoilers ? 'Hide spoilers' : 'Show spoilers',
                      ),
                      onSelected: (selected) {
                        setState(() {
                          _state.showSpoilers = selected;
                        });
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final MediaTag tag in visibleTags)
                    _TagChip(
                      tag: tag,
                      onTap: () => _showTagSheet(context, tag),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
          if (detail.characters.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Expanded(child: _SectionTitle(title: 'Characters')),
                  if (availableLanguages.length > 1)
                    _LanguagePickerButton(
                      languages: availableLanguages,
                      selected: activeLanguage ?? availableLanguages.first,
                      onSelected: (value) {
                        setState(() {
                          _state.selectedLanguage = value;
                        });
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 230,
              child: SuhamaHorizontalScroll(
                builder: (BuildContext context, ScrollController scroll) {
                  return ListView.separated(
                    controller: scroll,
                    scrollDirection: Axis.horizontal,
                    physics: suhamaScrollPhysics(context),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: detail.characters.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      final CharacterRole character = detail.characters[index];
                      final VoiceActorInfo? actor = _pickVoiceActor(
                        character,
                        activeLanguage,
                      );
                      return _CharacterCard(
                        character: character,
                        voiceActor: actor,
                        onTap: () => showCharacterSheet(context, character),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
          ],
          if (detail.staff.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: _SectionTitle(title: 'Staff'),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 174,
              child: SuhamaHorizontalScroll(
                builder: (BuildContext context, ScrollController scroll) {
                  return ListView.separated(
                    controller: scroll,
                    scrollDirection: Axis.horizontal,
                    physics: suhamaScrollPhysics(context),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: detail.staff.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      return _StaffCard(member: detail.staff[index]);
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
          ],
          if (detail.relations.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: _SectionTitle(title: 'Relations'),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 244,
              child: SuhamaHorizontalScroll(
                builder: (BuildContext context, ScrollController scroll) {
                  return ListView.separated(
                    controller: scroll,
                    scrollDirection: Axis.horizontal,
                    physics: suhamaScrollPhysics(context),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: detail.relations.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      final MediaRelation relation = detail.relations[index];
                      return _RelationCard(
                        relation: relation,
                        onTap: () => _openDetail(context, relation.summary),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
          ],
          if (detail.recommendations.isNotEmpty) ...[
            MediaCarousel(
              title: 'Recommendations',
              items: detail.recommendations,
              cardWidth: 126,
              aspectRatio: 126 / 178,
              titleStyle: text.titleMedium,
              headerPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              onItemTap: (item) => _openDetail(context, item),
            ),
            const SizedBox(height: 20),
          ],
          if (detail.externalLinks.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: _SectionTitle(title: 'Links'),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final ExternalLinkInfo link in detail.externalLinks)
                    ActionChip(
                      avatar: const Icon(Icons.open_in_new_rounded, size: 16),
                      label: Text(link.label),
                      onPressed: () => _launchExternalUrl(context, link.url),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _openDetail(BuildContext context, MediaSummary summary) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => DetailScreen(summary: summary)),
    );
  }

  Future<void> _launchExternalUrl(BuildContext context, String rawUrl) async {
    final Uri? uri = Uri.tryParse(rawUrl);
    if (uri == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Could not open link')));
      return;
    }
    final bool ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Could not open link')));
    }
  }

  Future<void> _showTagSheet(BuildContext context, MediaTag tag) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final String description = _cleanText(tag.description ?? '');

    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Text(tag.name, style: text.headlineSmall)),
                  if (tag.rank != null) ...[
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: SuhamaRadii.pill,
                      ),
                      child: Text(
                        '${tag.rank}%',
                        style: text.labelLarge?.copyWith(
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if ((tag.category != null && tag.category!.isNotEmpty) ||
                  tag.isSpoiler) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (tag.category != null && tag.category!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.secondaryContainer,
                          borderRadius: SuhamaRadii.pill,
                        ),
                        child: Text(
                          tag.category!,
                          style: text.labelMedium?.copyWith(
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                    if (tag.isSpoiler)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.errorContainer,
                          borderRadius: SuhamaRadii.pill,
                        ),
                        child: Text(
                          'Spoiler',
                          style: text.labelMedium?.copyWith(
                            color: scheme.onErrorContainer,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              if (tag.rank != null) ...[
                const SizedBox(height: 16),
                ExpressiveWavyBar(value: (tag.rank! / 100).clamp(0.0, 1.0)),
              ],
              const SizedBox(height: 16),
              Text(
                description.isNotEmpty
                    ? description
                    : 'No description available',
                style: text.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<_InfoEntry> _buildInfoEntries(MediaDetail detail) {
    final List<_InfoEntry> entries = [];
    void add(String label, String? value) {
      final String trimmed = value?.trim() ?? '';
      if (trimmed.isNotEmpty) {
        entries.add(_InfoEntry(label, trimmed));
      }
    }

    add(
      'Format',
      detail.format != null
          ? AppFormatters.humanizeEnum(detail.format!)
          : detail.summary.format != null
          ? AppFormatters.humanizeEnum(detail.summary.format!)
          : null,
    );
    add(
      'Status',
      detail.status != null
          ? AppFormatters.humanizeEnum(detail.status!)
          : detail.summary.status != null
          ? AppFormatters.humanizeEnum(detail.summary.status!)
          : null,
    );
    add(
      'Source',
      detail.sourceMaterial != null
          ? AppFormatters.humanizeEnum(detail.sourceMaterial!)
          : null,
    );
    add('Season', detail.seasonLabel);
    add(
      detail.summary.domain == MediaDomain.books ? 'Published' : 'Started',
      detail.startDate,
    );
    add('Ended', detail.endDate);
    if (detail.runtimeMinutes != null && detail.runtimeMinutes! > 0) {
      add('Runtime', AppFormatters.runtime(detail.runtimeMinutes!));
    }
    if (detail.episodeCount != null && detail.episodeCount! > 0) {
      add('Episodes', '${detail.episodeCount}');
    }
    if (detail.chapterCount != null && detail.chapterCount! > 0) {
      add('Chapters', '${detail.chapterCount}');
    }
    if (detail.volumeCount != null && detail.volumeCount! > 0) {
      add('Volumes', '${detail.volumeCount}');
    }
    if (detail.studios.isNotEmpty) {
      add(
        detail.summary.domain == MediaDomain.books ? 'Authors' : 'Studios',
        detail.studios.join(', '),
      );
    }
    add('Network', detail.network);
    add('Country', detail.countryOfOrigin);
    add('Rating', detail.certification);
    add('Native title', detail.nativeTitle);
    add('Romaji title', detail.romajiTitle);
    if (detail.synonyms.isNotEmpty) {
      add('Synonyms', detail.synonyms.join(', '));
    }
    return entries;
  }

  List<String> _collectLanguages(List<CharacterRole> characters) {
    final Set<String> found = {};
    for (final CharacterRole character in characters) {
      for (final VoiceActorInfo actor in character.voiceActors) {
        final String lang = actor.language?.trim() ?? '';
        if (lang.isNotEmpty) {
          found.add(AppFormatters.sentenceCase(lang));
        }
      }
    }
    final List<String> list = found.toList();
    list.sort((a, b) {
      const List<String> priority = ['Japanese', 'English'];
      final int ia = priority.indexOf(a);
      final int ib = priority.indexOf(b);
      if (ia != -1 && ib != -1) {
        return ia.compareTo(ib);
      }
      if (ia != -1) {
        return -1;
      }
      if (ib != -1) {
        return 1;
      }
      return a.compareTo(b);
    });
    return list;
  }

  VoiceActorInfo? _pickVoiceActor(CharacterRole character, String? language) {
    if (character.voiceActors.isEmpty) {
      return null;
    }
    if (language != null) {
      for (final VoiceActorInfo actor in character.voiceActors) {
        final String actorLang = AppFormatters.sentenceCase(
          actor.language ?? '',
        );
        if (actorLang == language) {
          return actor;
        }
      }
    }
    return character.voiceActors.first;
  }

  String _cleanText(String raw) {
    return raw
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#039;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }
}

class _InfoEntry {
  const _InfoEntry(this.label, this.value);

  final String label;
  final String value;
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(title, style: Theme.of(context).textTheme.titleMedium);
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: SuhamaRadii.xl,
      ),
      child: child,
    );
  }
}

class _NextAiringCard extends StatelessWidget {
  const _NextAiringCard({required this.info});

  final AiringScheduleInfo info;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final String countdown = AppFormatters.countdown(info.airingAt);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: SuhamaRadii.xl,
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.16),
              borderRadius: SuhamaRadii.md,
            ),
            child: Icon(
              Icons.schedule_rounded,
              color: scheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  countdown == 'Aired'
                      ? 'Episode ${info.episode} aired'
                      : 'Episode ${info.episode} airs in $countdown',
                  style: text.titleSmall?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  AppFormatters.date(info.airingAt),
                  style: text.bodySmall?.copyWith(
                    color: scheme.onPrimaryContainer.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatsStrip extends StatelessWidget {
  const _StatsStrip({required this.detail});

  final MediaDetail detail;

  @override
  Widget build(BuildContext context) {
    final List<Widget> items = [];

    for (final RatingEntry rating in detail.ratings) {
      items.add(
        _StatPill(
          label: rating.source,
          value: AppFormatters.scoreOutOfTen(rating.score),
          sublabel: rating.votes != null && rating.votes! > 0
              ? '${AppFormatters.compactCount(rating.votes!)} votes'
              : null,
          icon: Icons.star_rounded,
        ),
      );
    }
    for (final MediaStat stat in detail.stats) {
      items.add(_StatPill(label: stat.label, value: stat.value));
    }
    if (detail.dropRate != null && detail.dropRate!.isNotEmpty) {
      items.add(_StatPill(label: 'Drop rate', value: detail.dropRate!));
    }
    for (final MapEntry<String, int> entry in detail.statusCounts.entries) {
      if (entry.value > 0) {
        items.add(
          _StatPill(
            label: AppFormatters.humanizeEnum(entry.key),
            value: AppFormatters.compactCount(entry.value),
          ),
        );
      }
    }

    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      height: 76,
      child: SuhamaHorizontalScroll(
        builder: (BuildContext context, ScrollController scroll) {
          return ListView.separated(
            controller: scroll,
            scrollDirection: Axis.horizontal,
            physics: suhamaScrollPhysics(context),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: items.length,
            separatorBuilder: (context, index) => const SizedBox(width: 10),
            itemBuilder: (context, index) => items[index],
          );
        },
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.label,
    required this.value,
    this.sublabel,
    this.icon,
  });

  final String label;
  final String value;
  final String? sublabel;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;

    return Container(
      constraints: const BoxConstraints(minWidth: 104),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: SuhamaRadii.lg,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 17, color: scheme.primary),
                const SizedBox(width: 4),
              ],
              Text(
                value,
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            sublabel != null ? '$label · $sublabel' : label,
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _RankingBadge extends StatelessWidget {
  const _RankingBadge({required this.ranking});

  final MediaRanking ranking;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final String suffix = ranking.allTime
        ? 'all time'
        : [
            if (ranking.season != null && ranking.season!.isNotEmpty)
              AppFormatters.sentenceCase(ranking.season!),
            if (ranking.year != null) '${ranking.year}',
          ].join(' ');
    final String contextLabel = AppFormatters.sentenceCase(ranking.context);
    final String fullLabel = suffix.isNotEmpty
        ? '$contextLabel $suffix'
        : contextLabel;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: SuhamaRadii.md,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '#${ranking.rank}',
            style: text.labelLarge?.copyWith(
              color: scheme.onSecondaryContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            fullLabel,
            style: text.labelMedium?.copyWith(
              color: scheme.onSecondaryContainer.withValues(alpha: 0.88),
            ),
          ),
        ],
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.tag, required this.onTap});

  final MediaTag tag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final Color background = tag.isSpoiler
        ? scheme.errorContainer.withValues(alpha: 0.65)
        : scheme.surfaceContainerHigh;
    final Color foreground = tag.isSpoiler
        ? scheme.onErrorContainer
        : scheme.onSurface;

    return Material(
      color: background,
      borderRadius: SuhamaRadii.md,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (tag.isSpoiler) ...[
                Icon(
                  Icons.visibility_off_outlined,
                  size: 14,
                  color: foreground,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                tag.name,
                style: text.labelLarge?.copyWith(color: foreground),
              ),
              if (tag.rank != null) ...[
                const SizedBox(width: 6),
                Text(
                  '${tag.rank}%',
                  style: text.labelSmall?.copyWith(
                    color: foreground.withValues(alpha: 0.72),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LanguagePickerButton extends StatelessWidget {
  const _LanguagePickerButton({
    required this.languages,
    required this.selected,
    required this.onSelected,
  });

  final List<String> languages;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return PopupMenuButton<String>(
      initialValue: selected,
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final String language in languages)
          PopupMenuItem<String>(value: language, child: Text(language)),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: SuhamaRadii.pill,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              selected,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.expand_more_rounded,
              size: 16,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _CharacterCard extends StatelessWidget {
  const _CharacterCard({
    required this.character,
    required this.voiceActor,
    required this.onTap,
  });

  final CharacterRole character;
  final VoiceActorInfo? voiceActor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final String roleLabel = character.role != null
        ? AppFormatters.humanizeEnum(character.role!)
        : '';

    return SizedBox(
      width: 126,
      child: InkWell(
        onTap: onTap,
        borderRadius: SuhamaRadii.lg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                MediaImage(
                  url: character.imageUrl,
                  width: 126,
                  height: 150,
                  borderRadius: SuhamaRadii.lg,
                  memCacheWidth: 320,
                ),
                if (roleLabel.isNotEmpty)
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surface.withValues(alpha: 0.88),
                        borderRadius: SuhamaRadii.pill,
                      ),
                      child: Text(
                        roleLabel,
                        style: text.labelSmall?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              character.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.labelLarge?.copyWith(height: 1.2),
            ),
            if (voiceActor != null) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  MediaImage(
                    url: voiceActor!.imageUrl,
                    width: 18,
                    height: 18,
                    borderRadius: SuhamaRadii.xs,
                    memCacheWidth: 64,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      voiceActor!.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StaffCard extends StatelessWidget {
  const _StaffCard({required this.member});

  final StaffCredit member;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;

    return SizedBox(
      width: 108,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MediaImage(
            url: member.imageUrl,
            width: 108,
            height: 118,
            borderRadius: SuhamaRadii.lg,
            memCacheWidth: 280,
          ),
          const SizedBox(height: 8),
          Text(
            member.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.labelLarge,
          ),
          if (member.role != null && member.role!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              member.role!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.2,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RelationCard extends StatelessWidget {
  const _RelationCard({required this.relation, required this.onTap});

  final MediaRelation relation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final String label = AppFormatters.humanizeEnum(relation.relationType);

    return SizedBox(
      width: 126,
      child: InkWell(
        onTap: onTap,
        borderRadius: SuhamaRadii.lg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                MediaImage(
                  url: relation.summary.coverUrl,
                  width: 126,
                  height: 178,
                  borderRadius: SuhamaRadii.lg,
                  memCacheWidth: 320,
                ),
                if (label.isNotEmpty)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer.withValues(
                          alpha: 0.94,
                        ),
                        borderRadius: SuhamaRadii.pill,
                      ),
                      child: Text(
                        label,
                        style: text.labelSmall?.copyWith(
                          color: scheme.onSecondaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              relation.summary.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.labelLarge?.copyWith(height: 1.22),
            ),
          ],
        ),
      ),
    );
  }
}
