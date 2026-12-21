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
import 'appearance_screen.dart';
import 'settings_widgets.dart';
import '../../theme/tsuzuri_tokens.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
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
          const SettingsSectionHeader(title: 'Appearance'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.palette_outlined,
                badgeBackground: scheme.primaryContainer,
                badgeForeground: scheme.onPrimaryContainer,
                title: 'Theme and color',
                subtitle: 'Theme, dynamic color, and palette',
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AppearanceScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: TsuzuriSpacing.xxl),
          const SettingsSectionHeader(title: 'Player and reader'),
          SettingsGroup(
            children: [
              SettingsRow(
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
              SettingsRow(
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
              SettingsRow(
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
          const SettingsSectionHeader(title: 'About'),
          const SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.info_outline_rounded,
                title: AppConfig.appName,
                subtitle: 'Version ${AppConfig.appVersion}',
              ),
              Divider(indent: 70, endIndent: 16),
              SettingsRow(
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
