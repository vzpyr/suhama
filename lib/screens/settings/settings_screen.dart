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
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const _SectionHeader(title: 'Appearance'),
          SwitchListTile(
            value: themeSettings.useDynamicColor,
            onChanged: (value) {
              ref.read(themeSettingsProvider.notifier).setDynamicColor(value);
            },
            secondary: const Icon(Icons.palette_outlined),
            title: const Text('Dynamic color'),
            subtitle: const Text('Use wallpaper colors when supported'),
          ),
          ListTile(
            leading: const Icon(Icons.brightness_6_outlined),
            title: const Text('Theme'),
            subtitle: const Text('Choose how Tsuzuri appears'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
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
          const _SectionHeader(title: 'Player and reader'),
          ListTile(
            leading: const Icon(Icons.play_circle_outline_rounded),
            title: const Text('Video player'),
            subtitle: Text(
              '${playerSettings.fitMode.label} · Anime4K ${playerSettings.anime4k.label}',
            ),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => VideoPlayerScreen(
                    title: 'Test player',
                    episodes: SampleStreams.demoEpisodes(title: 'Test player'),
                  ),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.menu_book_outlined),
            title: const Text('Manga reader'),
            subtitle: Text(
              '${readerSettings.layoutMode.label} · ${readerSettings.direction.label}',
            ),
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
          ListTile(
            leading: const Icon(Icons.article_outlined),
            title: const Text('Novel reader'),
            subtitle: Text(
              '${textReaderSettings.layoutMode.label} · ${textReaderSettings.direction.label}',
            ),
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
          const _SectionHeader(title: 'About'),
          const ListTile(
            leading: Icon(Icons.info_outline_rounded),
            title: Text(AppConfig.appName),
            subtitle: Text('Version ${AppConfig.appVersion}'),
          ),
          const ListTile(
            leading: Icon(Icons.explore_outlined),
            title: Text('Catalog providers'),
            subtitle: Text('AniList and Simkl'),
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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}
