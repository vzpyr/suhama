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

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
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
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const _SectionHeader(title: 'Appearance'),
          _SettingsGroup(
            children: [
              SwitchListTile(
                value: themeSettings.useDynamicColor,
                onChanged: (value) {
                  ref
                      .read(themeSettingsProvider.notifier)
                      .setDynamicColor(value);
                },
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                secondary: _LeadingIconBadge(
                  icon: Icons.palette_outlined,
                  background: scheme.primaryContainer,
                  foreground: scheme.onPrimaryContainer,
                ),
                title: Text('Dynamic color', style: text.titleMedium),
                subtitle: Text(
                  'Use wallpaper colors when supported',
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Divider(indent: 68, endIndent: 16),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _LeadingIconBadge(
                          icon: Icons.brightness_6_outlined,
                          background: scheme.secondaryContainer,
                          foreground: scheme.onSecondaryContainer,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Theme', style: text.titleMedium),
                              const SizedBox(height: 2),
                              Text(
                                'Choose how Tsuzuri appears',
                                style: text.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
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
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const _SectionHeader(title: 'Player and reader'),
          _SettingsGroup(
            children: [
              InkWell(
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
                child: _InfoTile(
                  icon: Icons.play_circle_outline_rounded,
                  title: 'Video player',
                  subtitle:
                      '${playerSettings.fitMode.label} · Anime4K ${playerSettings.anime4k.label}',
                ),
              ),
              const Divider(indent: 68, endIndent: 16),
              InkWell(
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
                child: _InfoTile(
                  icon: Icons.menu_book_outlined,
                  title: 'Manga reader',
                  subtitle:
                      '${readerSettings.layoutMode.label} · ${readerSettings.direction.label}',
                ),
              ),
              const Divider(indent: 68, endIndent: 16),
              InkWell(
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
                child: _InfoTile(
                  icon: Icons.article_outlined,
                  title: 'Novel reader',
                  subtitle:
                      '${textReaderSettings.layoutMode.label} · ${textReaderSettings.direction.label}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const _SectionHeader(title: 'About'),
          _SettingsGroup(
            children: const [
              _InfoTile(
                icon: Icons.info_outline_rounded,
                title: AppConfig.appName,
                subtitle: 'Version ${AppConfig.appVersion}',
              ),
              Divider(indent: 68, endIndent: 16),
              _InfoTile(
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
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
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
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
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
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon, size: 22, color: foreground),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          _LeadingIconBadge(
            icon: icon,
            background: scheme.surfaceContainerHigh,
            foreground: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleMedium),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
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
