import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../players/image/image_reader_screen.dart';
import '../../players/image/image_reader_settings.dart';
import '../../players/text/text_reader_screen.dart';
import '../../players/text/text_reader_settings.dart';
import '../../players/video/player_settings.dart';
import '../../players/video/sample_streams.dart';
import '../../players/video/video_player_screen.dart';
import '../../theme/tsuzuri_tokens.dart';
import 'settings_widgets.dart';

class PlayerReaderTestScreen extends ConsumerWidget {
  const PlayerReaderTestScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlayerSettings playerSettings = ref.watch(playerSettingsProvider);
    final ImageReaderSettings readerSettings = ref.watch(
      imageReaderSettingsProvider,
    );
    final TextReaderSettings textReaderSettings = ref.watch(
      textReaderSettingsProvider,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Player and reader tests')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          TsuzuriSpacing.lg,
          TsuzuriSpacing.sm,
          TsuzuriSpacing.lg,
          TsuzuriSpacing.xxxl,
        ),
        children: [
          const SettingsSectionHeader(title: 'Sample content'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.play_circle_outline_rounded,
                title: 'Test video player',
                subtitle:
                    'Sample streams · ${playerSettings.fitMode.label} · Anime4K ${playerSettings.anime4k.label}',
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => VideoPlayerScreen(
                        title: 'Test video player',
                        episodes: SampleStreams.demoEpisodes(
                          title: 'Test video player',
                        ),
                      ),
                    ),
                  );
                },
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.menu_book_outlined,
                title: 'Test manga reader',
                subtitle:
                    'Sample pages · ${readerSettings.layoutMode.label} · ${readerSettings.direction.label}',
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ImageReaderScreen(
                        title: 'Test manga reader',
                        chapterLabel: 'Chapter 1',
                      ),
                    ),
                  );
                },
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.article_outlined,
                title: 'Test novel reader',
                subtitle:
                    'Sample text · ${textReaderSettings.layoutMode.label} · ${textReaderSettings.direction.label}',
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const TextReaderScreen(
                        title: 'Test novel reader',
                        chapterLabel: 'Chapter 1',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
