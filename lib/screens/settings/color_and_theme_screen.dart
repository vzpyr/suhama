import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/suhama_tokens.dart';
import 'settings_widgets.dart';

class ColorAndThemeScreen extends ConsumerWidget {
  const ColorAndThemeScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeSettings settings = ref.watch(themeSettingsProvider);
    final bool dynamicColor = settings.useDynamicColor;

    return SettingsPage(
      title: 'Color and theme',
      embedded: embedded,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          SuhamaSpacing.lg,
          SuhamaSpacing.sm,
          SuhamaSpacing.lg,
          SuhamaSpacing.xxxl,
        ),
        children: [
          const SettingsSectionHeader(title: 'Color'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.palette_outlined,
                title: 'Dynamic color',
                subtitle: 'Use wallpaper colors when supported',
                trailing: Switch(
                  value: dynamicColor,
                  onChanged: (value) {
                    ref
                        .read(themeSettingsProvider.notifier)
                        .setDynamicColor(value);
                  },
                ),
                onTap: () {
                  ref
                      .read(themeSettingsProvider.notifier)
                      .setDynamicColor(!dynamicColor);
                },
              ),
              const Divider(indent: 70, endIndent: 16),
              AnimatedOpacity(
                opacity: dynamicColor ? 0.45 : 1,
                duration: SuhamaMotion.fast,
                curve: SuhamaMotion.enter,
                child: SettingsRow(
                  icon: Icons.colorize_outlined,
                  title: 'Palette color',
                  subtitle: settings.useCustomColor
                      ? 'Custom · ${_hex(settings.customColor)}'
                      : '${settings.paletteColor.label} · ${_hex(settings.paletteColor.color)}',
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  SuhamaSpacing.lg,
                  0,
                  SuhamaSpacing.lg,
                  SuhamaSpacing.md,
                ),
                child: Wrap(
                  spacing: SuhamaSpacing.sm,
                  runSpacing: SuhamaSpacing.sm,
                  children: [
                    for (final SuhamaPaletteSwatch swatch
                        in SuhamaPaletteSwatch.values)
                      _SwatchButton(
                        color: swatch.color,
                        label: swatch.label,
                        selected:
                            !settings.useCustomColor &&
                            settings.paletteColor == swatch,
                        onTap: dynamicColor
                            ? null
                            : () {
                                ref
                                    .read(themeSettingsProvider.notifier)
                                    .setPaletteColor(swatch);
                              },
                      ),
                    _SwatchButton(
                      color: settings.customColor,
                      label: 'Custom color',
                      selected: settings.useCustomColor,
                      icon: Icons.colorize_rounded,
                      onTap: dynamicColor
                          ? null
                          : () {
                              _pickCustomColor(
                                context,
                                ref,
                                settings.customColor,
                              );
                            },
                    ),
                  ],
                ),
              ),
              const Divider(indent: 70, endIndent: 16),
              AnimatedOpacity(
                opacity: dynamicColor ? 0.45 : 1,
                duration: SuhamaMotion.fast,
                curve: SuhamaMotion.enter,
                child: SettingsRow(
                  icon: Icons.tune_rounded,
                  title: 'Palette style',
                  subtitle: settings.paletteVariant.label,
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: dynamicColor
                      ? null
                      : () {
                          _pickPaletteVariant(
                            context,
                            ref,
                            settings.paletteVariant,
                          );
                        },
                ),
              ),
            ],
          ),
          const SettingsSectionHeader(title: 'Theme'),
          SettingsGroup(
            children: [
              const SettingsRow(
                icon: Icons.brightness_6_outlined,
                title: 'Theme',
                subtitle: 'Choose how Suhama appears',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  SuhamaSpacing.lg,
                  0,
                  SuhamaSpacing.lg,
                  SuhamaSpacing.lg,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.system,
                        label: Text('System'),
                      ),
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.light,
                        label: Text('Light'),
                      ),
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.dark,
                        label: Text('Dark'),
                      ),
                    ],
                    selected: {settings.mode},
                    onSelectionChanged: (selection) {
                      if (selection.isNotEmpty) {
                        ref
                            .read(themeSettingsProvider.notifier)
                            .setMode(selection.first);
                      }
                    },
                  ),
                ),
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.contrast_rounded,
                title: 'AMOLED dark mode',
                subtitle: 'Use pure black surfaces in dark theme',
                trailing: Switch(
                  value: settings.useAmoledDark,
                  onChanged: (value) {
                    ref
                        .read(themeSettingsProvider.notifier)
                        .setAmoledDark(value);
                  },
                ),
                onTap: () {
                  ref
                      .read(themeSettingsProvider.notifier)
                      .setAmoledDark(!settings.useAmoledDark);
                },
              ),
            ],
          ),
          const SizedBox(height: SuhamaSpacing.xxl),
        ],
      ),
    );
  }

  Future<void> _pickPaletteVariant(
    BuildContext context,
    WidgetRef ref,
    DynamicSchemeVariant current,
  ) async {
    final DynamicSchemeVariant? selected =
        await showModalBottomSheet<DynamicSchemeVariant>(
          context: context,
          showDragHandle: true,
          builder: (BuildContext sheetContext) {
            final ThemeData theme = Theme.of(sheetContext);
            final ColorScheme scheme = theme.colorScheme;
            return SafeArea(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: SuhamaSpacing.xxl),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      SuhamaSpacing.xl,
                      0,
                      SuhamaSpacing.xl,
                      SuhamaSpacing.md,
                    ),
                    child: Text(
                      'Palette style',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  for (final DynamicSchemeVariant variant
                      in DynamicSchemeVariant.values)
                    ListTile(
                      selected: variant == current,
                      leading: Icon(
                        variant == current
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: variant == current
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                      title: Text(variant.label),
                      onTap: () => Navigator.of(sheetContext).pop(variant),
                    ),
                ],
              ),
            );
          },
        );
    if (selected == null) {
      return;
    }
    await ref.read(themeSettingsProvider.notifier).setPaletteVariant(selected);
  }

  Future<void> _pickCustomColor(
    BuildContext context,
    WidgetRef ref,
    Color current,
  ) async {
    final Color? selected = await showDialog<Color>(
      context: context,
      builder: (_) => _CustomColorDialog(initialColor: current),
    );
    if (selected == null) {
      return;
    }
    await ref.read(themeSettingsProvider.notifier).setCustomColor(selected);
  }
}

class _SwatchButton extends StatelessWidget {
  const _SwatchButton({
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool enabled = onTap != null;
    final Color iconColor = color.computeLuminance() > 0.45
        ? SuhamaColors.canvas
        : SuhamaColors.onMedia;
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: selected,
        enabled: enabled,
        label: label,
        child: AnimatedOpacity(
          opacity: enabled ? 1 : 0.35,
          duration: SuhamaMotion.fast,
          curve: SuhamaMotion.enter,
          child: SizedBox(
            width: SuhamaSizes.paletteSwatchRing,
            height: SuhamaSizes.paletteSwatchRing,
            child: Material(
              color: scheme.surface,
              shape: CircleBorder(
                side: BorderSide(
                  color: selected ? scheme.onSurface : scheme.outlineVariant,
                  width: selected ? 2 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                customBorder: const CircleBorder(),
                child: Padding(
                  padding: const EdgeInsets.all(SuhamaSpacing.xs),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                    child: icon == null
                        ? const SizedBox.expand()
                        : Icon(
                            icon,
                            size: SuhamaSizes.iconSmall,
                            color: iconColor,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomColorDialog extends StatefulWidget {
  const _CustomColorDialog({required this.initialColor});

  final Color initialColor;

  @override
  State<_CustomColorDialog> createState() => _CustomColorDialogState();
}

class _CustomColorDialogState extends State<_CustomColorDialog> {
  late HSVColor _color;

  @override
  void initState() {
    super.initState();
    _color = HSVColor.fromColor(widget.initialColor);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return AlertDialog(
      scrollable: true,
      title: const Text('Custom color'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: _color.toColor(),
                shape: BoxShape.circle,
                border: Border.all(color: scheme.outlineVariant, width: 2),
              ),
            ),
            const SizedBox(height: SuhamaSpacing.sm),
            Text(_hex(_color.toColor()), style: theme.textTheme.titleMedium),
            const SizedBox(height: SuhamaSpacing.lg),
            _ChannelSlider(
              label: 'Hue',
              value: _color.hue,
              max: 360,
              valueLabel: '${_color.hue.round()}°',
              onChanged: (value) {
                setState(() => _color = _color.withHue(value));
              },
            ),
            _ChannelSlider(
              label: 'Saturation',
              value: _color.saturation * 100,
              max: 100,
              valueLabel: '${(_color.saturation * 100).round()}%',
              onChanged: (value) {
                setState(() => _color = _color.withSaturation(value / 100));
              },
            ),
            _ChannelSlider(
              label: 'Value',
              value: _color.value * 100,
              max: 100,
              valueLabel: '${(_color.value * 100).round()}%',
              onChanged: (value) {
                setState(() => _color = _color.withValue(value / 100));
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_color.toColor()),
          child: const Text('Use color'),
        ),
      ],
    );
  }
}

class _ChannelSlider extends StatelessWidget {
  const _ChannelSlider({
    required this.label,
    required this.value,
    required this.max,
    required this.valueLabel,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double max;
  final String valueLabel;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: theme.textTheme.labelLarge)),
            Text(valueLabel, style: theme.textTheme.bodySmall),
          ],
        ),
        Slider(value: value, max: max, onChanged: onChanged),
      ],
    );
  }
}

String _hex(Color color) {
  final String hex = (color.toARGB32() & 0xFFFFFF)
      .toRadixString(16)
      .padLeft(6, '0')
      .toUpperCase();
  return '#$hex';
}
