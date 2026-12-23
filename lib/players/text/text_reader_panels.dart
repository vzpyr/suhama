import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/ai_settings.dart';
import '../../screens/settings/font_picker_screen.dart';
import '../../theme/app_theme.dart';
import '../../theme/suhama_tokens.dart';
import 'text_ai_settings_screen.dart';
import 'text_page_model.dart';
import 'text_reader_settings.dart';

String _aiSettingsSummary(AiSettings settings) {
  if (!settings.enabled) {
    return 'Off';
  }
  if (settings.configurationError != null) {
    return 'Setup incomplete';
  }
  final String model = settings.model.trim();
  return switch (settings.promptMode) {
    AiPromptMode.translation =>
      'Translation · ${settings.targetLanguage.trim()} · $model',
    AiPromptMode.custom => 'Custom · $model',
  };
}

Future<void> showTextReaderSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext sheetContext) => const TextReaderSettingsSheet(),
  );
}

Future<void> showTextReaderSourceSheet(
  BuildContext context, {
  required List<ReaderTextSource> sources,
  required int activeIndex,
  required ValueChanged<int> onSelectSource,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext sheetContext) => TextReaderSourceSheet(
      sources: sources,
      activeIndex: activeIndex,
      onSelectSource: onSelectSource,
    ),
  );
}

class TextReaderSettingsSheet extends ConsumerWidget {
  const TextReaderSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TextReaderSettings settings = ref.watch(textReaderSettingsProvider);
    final ThemeSettings appSettings = ref.watch(themeSettingsProvider);
    final AiSettings aiSettings = ref.watch(aiSettingsProvider);
    final TextReaderSettingsNotifier notifier = ref.read(
      textReaderSettingsProvider.notifier,
    );
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final String aiSummary = _aiSettingsSummary(aiSettings);

    return _ReaderModalShell(
      title: 'Reader settings',
      child: Flexible(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            _SettingsGroup(
              children: [
                Text(
                  'Theme',
                  style: text.labelLarge?.copyWith(color: scheme.primary),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final TextReaderTheme readerTheme
                        in TextReaderTheme.values)
                      ChoiceChip(
                        label: Text(readerTheme.label),
                        selected: settings.theme == readerTheme,
                        showCheckmark: false,
                        chipAnimationStyle: SuhamaMotion.instant,
                        onSelected: (_) => notifier.setTheme(readerTheme),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'Reading direction',
                  style: text.labelLarge?.copyWith(color: scheme.primary),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final TextReaderDirection direction
                        in TextReaderDirection.values)
                      ChoiceChip(
                        label: Text(direction.label),
                        selected: settings.direction == direction,
                        showCheckmark: false,
                        chipAnimationStyle: SuhamaMotion.instant,
                        onSelected: (_) => notifier.setDirection(direction),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'Layout mode',
                  style: text.labelLarge?.copyWith(color: scheme.primary),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<TextReaderLayoutMode>(
                    showSelectedIcon: false,
                    segments: [
                      for (final TextReaderLayoutMode mode
                          in TextReaderLayoutMode.values)
                        ButtonSegment<TextReaderLayoutMode>(
                          value: mode,
                          label: Text(mode.label),
                        ),
                    ],
                    selected: {settings.layoutMode},
                    onSelectionChanged: (Set<TextReaderLayoutMode> selection) {
                      if (selection.isNotEmpty) {
                        notifier.setLayoutMode(selection.first);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Text align',
                  style: text.labelLarge?.copyWith(color: scheme.primary),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final TextReaderAlignment alignment
                        in TextReaderAlignment.values)
                      ChoiceChip(
                        label: Text(alignment.label),
                        selected: settings.textAlign == alignment,
                        showCheckmark: false,
                        chipAnimationStyle: SuhamaMotion.instant,
                        onSelected: (_) => notifier.setTextAlign(alignment),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Reader font'),
                  subtitle: Text(
                    settings.fontId.isEmpty
                        ? 'App font · ${appSettings.fontName}'
                        : settings.fontName,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            const FontPickerScreen(mode: FontPickerMode.reader),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            _SettingsGroup(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Font size',
                        style: text.bodyLarge?.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    Text(
                      '${settings.fontSize.round()} pt',
                      style: text.labelLarge?.copyWith(
                        color: scheme.primary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: settings.fontSize.clamp(
                    textReaderMinFontSize,
                    textReaderMaxFontSize,
                  ),
                  min: textReaderMinFontSize,
                  max: textReaderMaxFontSize,
                  divisions: 18,
                  label: '${settings.fontSize.round()} pt',
                  onChanged: (double value) =>
                      notifier.setFontSize(value.roundToDouble()),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Line height',
                        style: text.bodyLarge?.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    Text(
                      settings.lineHeight.toStringAsFixed(1),
                      style: text.labelLarge?.copyWith(
                        color: scheme.primary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: settings.lineHeight.clamp(
                    textReaderMinLineHeight,
                    textReaderMaxLineHeight,
                  ),
                  min: textReaderMinLineHeight,
                  max: textReaderMaxLineHeight,
                  divisions: 8,
                  label: settings.lineHeight.toStringAsFixed(1),
                  onChanged: (double value) =>
                      notifier.setLineHeight((value * 10).round() / 10),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Text padding',
                        style: text.bodyLarge?.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    Text(
                      '${settings.textPadding.round()} dp',
                      style: text.labelLarge?.copyWith(
                        color: scheme.primary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: settings.textPadding.clamp(
                    textReaderMinTextPadding,
                    textReaderMaxTextPadding,
                  ),
                  min: textReaderMinTextPadding,
                  max: textReaderMaxTextPadding,
                  divisions: 16,
                  label: '${settings.textPadding.round()} dp',
                  onChanged: (double value) =>
                      notifier.setTextPadding((value / 2).round() * 2.0),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _SettingsGroup(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Two columns'),
                  subtitle: const Text('Activates on wide screens'),
                  value: settings.twoColumns,
                  onChanged: notifier.setTwoColumns,
                ),
              ],
            ),
            const SizedBox(height: 12),
            _SettingsGroup(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Page counter pill'),
                  subtitle: const Text(
                    'Show current page when bars are hidden',
                  ),
                  value: settings.showPageCounter,
                  onChanged: notifier.setShowPageCounter,
                ),
                const Divider(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Keep screen on'),
                  subtitle: const Text(
                    'Prevent display from sleeping while reading',
                  ),
                  value: settings.keepScreenOn,
                  onChanged: notifier.setKeepScreenOn,
                ),
              ],
            ),
            const SizedBox(height: 12),
            _SettingsGroup(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('AI processing'),
                  subtitle: Text(
                    aiSummary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const TextAiSettingsScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class TextReaderSourceSheet extends StatelessWidget {
  const TextReaderSourceSheet({
    super.key,
    required this.sources,
    required this.activeIndex,
    required this.onSelectSource,
  });

  final List<ReaderTextSource> sources;
  final int activeIndex;
  final ValueChanged<int> onSelectSource;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;

    return _ReaderModalShell(
      title: 'Source',
      child: Flexible(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            _SettingsGroup(
              children: [
                Text(
                  'Available sources',
                  style: text.labelLarge?.copyWith(color: scheme.primary),
                ),
                const SizedBox(height: 10),
                if (sources.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: Text(
                        'No sources available',
                        style: text.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                else
                  for (int i = 0; i < sources.length; i++) ...[
                    _SourceOptionTile(
                      title: sources[i].label,
                      subtitle: sources[i].description?.trim() ?? '',
                      selected: i == activeIndex,
                      onTap: () {
                        onSelectSource(i);
                        Navigator.of(context).pop();
                      },
                    ),
                    if (i < sources.length - 1) const SizedBox(height: 8),
                  ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReaderModalShell extends StatelessWidget {
  const _ReaderModalShell({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final double maxHeight = MediaQuery.sizeOf(context).height * 0.86;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: SuhamaRadii.sheet,
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 4),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: SuhamaRadii.pill,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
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
            Divider(height: 1, color: scheme.outlineVariant),
            child,
          ],
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      borderRadius: SuhamaRadii.lg,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }
}

class _SourceOptionTile extends StatelessWidget {
  const _SourceOptionTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;

    return Material(
      color: selected
          ? scheme.secondaryContainer
          : scheme.surfaceContainerHighest.withValues(alpha: 0.6),
      borderRadius: SuhamaRadii.md,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(
                        color: selected
                            ? scheme.onSecondaryContainer
                            : scheme.onSurface,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: selected
                              ? scheme.onSecondaryContainer.withValues(
                                  alpha: 0.8,
                                )
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.check_circle_rounded,
                  size: 20,
                  color: scheme.primary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
