import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../players/image/image_reader_screen.dart';
import '../../players/image/image_reader_settings.dart';
import '../../players/text/text_reader_screen.dart';
import '../../players/text/text_reader_settings.dart';
import '../../players/video/player_settings.dart';
import '../../players/video/sample_streams.dart';
import '../../players/video/video_player_screen.dart';
import '../../theme/app_theme.dart';
import '../../theme/tsuzuri_tokens.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final ThemeSettings themeSettings = ref.watch(themeSettingsProvider);
    final PlayerSettings playerSettings = ref.watch(playerSettingsProvider);
    final ImageReaderSettings readerSettings = ref.watch(
      imageReaderSettingsProvider,
    );
    final TextReaderSettings textReaderSettings = ref.watch(
      textReaderSettingsProvider,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          TsuzuriSpacing.lg,
          TsuzuriSpacing.sm,
          TsuzuriSpacing.lg,
          TsuzuriSpacing.xxxl,
        ),
        children: [
          const _SectionHeader(title: 'Appearance'),
          _SettingsGroup(
            children: [
              _SettingsRow(
                icon: Icons.palette_outlined,
                badgeBackground: scheme.primaryContainer,
                badgeForeground: scheme.onPrimaryContainer,
                title: 'Dynamic color',
                subtitle: 'Use wallpaper colors when supported',
                trailing: Switch(
                  value: themeSettings.useDynamicColor,
                  onChanged: (value) {
                    ref
                        .read(themeSettingsProvider.notifier)
                        .setDynamicColor(value);
                  },
                ),
                onTap: () {
                  ref
                      .read(themeSettingsProvider.notifier)
                      .setDynamicColor(!themeSettings.useDynamicColor);
                },
              ),
              const Divider(indent: 70, endIndent: 16),
              _SettingsRow(
                icon: Icons.brightness_6_outlined,
                badgeBackground: scheme.secondaryContainer,
                badgeForeground: scheme.onSecondaryContainer,
                title: 'Theme',
                subtitle: 'Choose how Tsuzuri appears',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  TsuzuriSpacing.lg,
                  0,
                  TsuzuriSpacing.lg,
                  TsuzuriSpacing.lg,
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
                    selected: {themeSettings.mode},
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
            ],
          ),
          const SizedBox(height: TsuzuriSpacing.xxl),
          const _SectionHeader(title: 'Player and reader'),
          _SettingsGroup(
            children: [
              _SettingsRow(
                icon: Icons.play_circle_outline_rounded,
                title: 'Video player',
                subtitle:
                    '${playerSettings.fitMode.label} · Anime4K ${playerSettings.anime4k.label}',
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => VideoPlayerScreen(
                        title: 'Test player',
                        episodes: SampleStreams.demoEpisodes(
                          title: 'Test player',
                        ),
                      ),
                    ),
                  );
                },
              ),
              const Divider(indent: 70, endIndent: 16),
              _SettingsRow(
                icon: Icons.menu_book_outlined,
                title: 'Manga reader',
                subtitle:
                    '${readerSettings.layoutMode.label} · ${readerSettings.direction.label}',
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ImageReaderScreen(
                        title: 'Test reader',
                        chapterLabel: 'Chapter 1',
                      ),
                    ),
                  );
                },
              ),
              const Divider(indent: 70, endIndent: 16),
              _SettingsRow(
                icon: Icons.article_outlined,
                title: 'Novel reader',
                subtitle:
                    '${textReaderSettings.layoutMode.label} · ${textReaderSettings.direction.label}',
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const TextReaderScreen(
                        title: 'Test reader',
                        chapterLabel: 'Chapter 1',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: TsuzuriSpacing.xxl),
          const _SectionHeader(title: 'About'),
          const _SettingsGroup(
            children: [
              _SettingsRow(
                icon: Icons.info_outline_rounded,
                title: AppConfig.appName,
                subtitle: 'Version ${AppConfig.appVersion}',
              ),
              Divider(indent: 70, endIndent: 16),
              _SettingsRow(
                icon: Icons.explore_outlined,
                title: 'Catalog providers',
                subtitle: 'AniList and Simkl',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TsuzuriSpacing.sm,
        0,
        TsuzuriSpacing.sm,
        10,
      ),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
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
      color: scheme.surfaceContainerLow,
      borderRadius: TsuzuriRadii.card,
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.badgeBackground,
    this.badgeForeground,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? badgeBackground;
  final Color? badgeForeground;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final Widget content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: TsuzuriSpacing.lg,
        vertical: TsuzuriSizes.rowVerticalPadding,
      ),
      child: Row(
        children: [
          _LeadingIconBadge(
            icon: icon,
            background: badgeBackground ?? scheme.surfaceContainerHigh,
            foreground: badgeForeground ?? scheme.onSurfaceVariant,
          ),
          const SizedBox(width: TsuzuriSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleMedium),
                if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: TsuzuriSpacing.md),
            IconTheme(
              data: IconThemeData(
                color: scheme.onSurfaceVariant,
                size: TsuzuriSizes.icon,
              ),
              child: trailing!,
            ),
          ],
        ],
      ),
    );
    if (onTap == null) {
      return content;
    }
    return InkWell(onTap: onTap, child: content);
  }
}

class _LeadingIconBadge extends StatelessWidget {
  const _LeadingIconBadge({
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: TsuzuriSizes.badge,
      height: TsuzuriSizes.badge,
      decoration: BoxDecoration(
        color: background,
        borderRadius: TsuzuriRadii.badge,
      ),
      child: Icon(icon, size: TsuzuriSizes.icon, color: foreground),
    );
  }
}
