import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../theme/tsuzuri_tokens.dart';
import 'appearance_screen.dart';
import 'player_reader_test_screen.dart';
import 'settings_widgets.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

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
          const SettingsSectionHeader(title: 'Testing'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.science_outlined,
                title: 'Player and reader tests',
                subtitle: 'Try the player and readers with sample content',
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const PlayerReaderTestScreen(),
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
