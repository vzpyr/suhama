import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/models.dart';
import '../../widgets/media_image.dart';

Future<void> showCharacterSheet(BuildContext context, CharacterRole character) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => CharacterSheet(character: character),
  );
}

class CharacterSheet extends StatelessWidget {
  const CharacterSheet({super.key, required this.character});

  final CharacterRole character;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final String roleLabel = character.role != null
        ? AppFormatters.humanizeEnum(character.role!)
        : '';
    final Map<String, List<VoiceActorInfo>> grouped = _groupByLanguage(
      character.voiceActors,
    );
    final List<String> languages = grouped.keys.toList()
      ..sort(_compareLanguages);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.62,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      builder: (context, scrollController) {
        return ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 80,
                  height: 112,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: scheme.shadow.withValues(alpha: 0.14),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: MediaImage(
                    url: character.imageUrl,
                    width: 80,
                    height: 112,
                    borderRadius: BorderRadius.circular(18),
                    memCacheWidth: 240,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(character.name, style: text.headlineSmall),
                        if (roleLabel.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              roleLabel,
                              style: text.labelMedium?.copyWith(
                                color: scheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Text(
                          character.voiceActors.isEmpty
                              ? 'No voice actors listed'
                              : character.voiceActors.length == 1
                              ? '1 voice actor'
                              : '${character.voiceActors.length} voice actors',
                          style: text.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text('Voice actors', style: text.titleMedium),
            const SizedBox(height: 12),
            if (grouped.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 28,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.record_voice_over_outlined,
                      size: 32,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Voice actors appear here',
                      style: text.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            else
              for (int i = 0; i < languages.length; i++) ...[
                if (i > 0) const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 8),
                  child: Text(
                    languages[i],
                    style: text.labelLarge?.copyWith(color: scheme.primary),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (
                        int j = 0;
                        j < grouped[languages[i]]!.length;
                        j++
                      ) ...[
                        if (j > 0) const Divider(indent: 72, endIndent: 16),
                        _VoiceActorRow(actor: grouped[languages[i]]![j]),
                      ],
                    ],
                  ),
                ),
              ],
          ],
        );
      },
    );
  }

  Map<String, List<VoiceActorInfo>> _groupByLanguage(
    List<VoiceActorInfo> actors,
  ) {
    final Map<String, List<VoiceActorInfo>> map = {};
    for (final VoiceActorInfo actor in actors) {
      final String raw = actor.language?.trim() ?? '';
      final String label = raw.isEmpty
          ? 'Other'
          : AppFormatters.sentenceCase(raw);
      map.putIfAbsent(label, () => []).add(actor);
    }
    return map;
  }

  int _compareLanguages(String a, String b) {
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
  }
}

class _VoiceActorRow extends StatelessWidget {
  const _VoiceActorRow({required this.actor});

  final VoiceActorInfo actor;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final String language = actor.language?.trim() ?? '';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.surfaceContainerHighest,
            ),
            clipBehavior: Clip.antiAlias,
            child: MediaImage(
              url: actor.imageUrl,
              width: 44,
              height: 44,
              borderRadius: BorderRadius.circular(22),
              memCacheWidth: 132,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(actor.name, style: text.titleSmall),
                if (language.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    AppFormatters.sentenceCase(language),
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
