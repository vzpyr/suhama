import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/network_settings.dart';
import '../../players/image/manga_upscaler.dart';
import '../../security/app_lock_models.dart';
import '../../security/app_lock_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/suhama_tokens.dart';
import 'about_screen.dart';
import 'app_lock_screen.dart';
import 'color_and_theme_screen.dart';
import 'font_picker_screen.dart';
import 'network_screen.dart';
import 'settings_widgets.dart';
import 'trackers_screen.dart';
import 'upscaler_settings_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeSettings settings = ref.watch(themeSettingsProvider);
    final AppLockState appLockState = ref.watch(appLockProvider);
    final NetworkSettings networkSettings = ref.watch(networkSettingsProvider);
    final MangaUpscalerStorageInfo upscalerStorage =
        ref.watch(mangaUpscalerStorageProvider).value ??
        const MangaUpscalerStorageInfo();
    final String upscalerSummary = upscalerStorage.downloadedModels.isEmpty
        ? 'No models downloaded'
        : '${MangaUpscalerStorageInfo.formatBytes(upscalerStorage.modelsBytes)} models · ${MangaUpscalerStorageInfo.formatBytes(upscalerStorage.cacheBytes)} cache';

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          SuhamaSpacing.lg,
          SuhamaSpacing.sm,
          SuhamaSpacing.lg,
          SuhamaSpacing.xxxl,
        ),
        children: [
          const SettingsSectionHeader(title: 'Appearance'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.palette_outlined,
                title: 'Color and theme',
                subtitle: 'Theme mode, dynamic color, and palette',
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ColorAndThemeScreen(),
                    ),
                  );
                },
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.font_download_outlined,
                title: 'Font',
                subtitle: settings.fontName,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const FontPickerScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: SuhamaSpacing.xxl),
          const SettingsSectionHeader(title: 'Tracking'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.sync_rounded,
                title: 'Trackers',
                subtitle: 'AniList, Simkl, and Yamtrack',
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const TrackersScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: SuhamaSpacing.xxl),
          const SettingsSectionHeader(title: 'Security'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.lock_outline_rounded,
                title: 'App lock',
                subtitle: appLockState.settings.statusLabel,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AppLockScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: SuhamaSpacing.xxl),
          const SettingsSectionHeader(title: 'Network'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.dns_outlined,
                title: 'DNS and user agent',
                subtitle:
                    '${networkSettings.dohSummary} · ${networkSettings.userAgentSummary}',
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const NetworkScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: SuhamaSpacing.xxl),
          const SettingsSectionHeader(title: 'Storage'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.auto_awesome_outlined,
                title: 'Manga upscaler',
                subtitle: upscalerSummary,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const UpscalerSettingsScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: SuhamaSpacing.xxl),
          const SettingsSectionHeader(title: 'About'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.info_outline_rounded,
                title: AppConfig.appName,
                subtitle: 'Version ${AppConfig.appVersion}',
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AboutScreen(),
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
