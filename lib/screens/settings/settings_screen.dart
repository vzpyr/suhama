import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/network_settings.dart';
import '../../security/app_lock_models.dart';
import '../../security/app_lock_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/suhama_tokens.dart';
import '../../widgets/suhama_adaptive.dart';
import 'about_screen.dart';
import 'app_lock_screen.dart';
import 'backup_screen.dart';
import 'color_and_theme_screen.dart';
import 'discord_screen.dart';
import 'font_picker_screen.dart';
import 'licenses_screen.dart';
import 'network_screen.dart';
import 'settings_widgets.dart';
import 'sync_screen.dart';
import 'trackers_screen.dart';

class _SettingsDestination {
  const _SettingsDestination({
    required this.index,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.builder,
  });

  final int index;
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget Function(bool embedded) builder;
}

class _SettingsSection {
  const _SettingsSection({required this.title, required this.rows});

  final String title;
  final List<_SettingsDestination> rows;
}

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  int _selectedIndex = 0;
  final Set<int> _visited = {0};

  void _selectDestination(int index) {
    if (index == _selectedIndex) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _selectedIndex = index;
      _visited.add(index);
    });
  }

  List<_SettingsSection> _sections(
    ThemeSettings settings,
    AppLockState appLockState,
    NetworkSettings networkSettings,
  ) {
    return [
      _SettingsSection(
        title: 'Appearance',
        rows: [
          _SettingsDestination(
            index: 0,
            icon: Icons.palette_outlined,
            title: 'Color and theme',
            subtitle: 'Theme mode, dynamic color, and palette',
            builder: (bool embedded) => ColorAndThemeScreen(embedded: embedded),
          ),
          _SettingsDestination(
            index: 1,
            icon: Icons.font_download_outlined,
            title: 'Font',
            subtitle: settings.fontName,
            builder: (bool embedded) => FontPickerScreen(embedded: embedded),
          ),
        ],
      ),
      _SettingsSection(
        title: 'Tracking',
        rows: [
          _SettingsDestination(
            index: 2,
            icon: Icons.sync_rounded,
            title: 'Trackers',
            subtitle: 'AniList, Simkl, Hardcover, and Yamtrack',
            builder: (bool embedded) => TrackersScreen(embedded: embedded),
          ),
          _SettingsDestination(
            index: 3,
            icon: Icons.sports_esports_outlined,
            title: 'Discord',
            subtitle: 'Rich Presence for watching and reading',
            builder: (bool embedded) => DiscordScreen(embedded: embedded),
          ),
        ],
      ),
      _SettingsSection(
        title: 'Security',
        rows: [
          _SettingsDestination(
            index: 4,
            icon: Icons.lock_outline_rounded,
            title: 'App lock',
            subtitle: appLockState.settings.statusLabel,
            builder: (bool embedded) => AppLockScreen(embedded: embedded),
          ),
        ],
      ),
      _SettingsSection(
        title: 'Network',
        rows: [
          _SettingsDestination(
            index: 5,
            icon: Icons.dns_outlined,
            title: 'DNS and user agent',
            subtitle:
                '${networkSettings.dohSummary} · ${networkSettings.userAgentSummary}',
            builder: (bool embedded) => NetworkScreen(embedded: embedded),
          ),
        ],
      ),
      _SettingsSection(
        title: 'Data',
        rows: [
          _SettingsDestination(
            index: 6,
            icon: Icons.cloud_sync_outlined,
            title: 'Sync',
            subtitle: 'Encrypted sync across devices',
            builder: (bool embedded) => SyncScreen(embedded: embedded),
          ),
          _SettingsDestination(
            index: 7,
            icon: Icons.backup_outlined,
            title: 'Backup',
            subtitle: 'Export and import data archives',
            builder: (bool embedded) => BackupScreen(embedded: embedded),
          ),
        ],
      ),
      _SettingsSection(
        title: 'About',
        rows: [
          _SettingsDestination(
            index: 8,
            icon: Icons.info_outline_rounded,
            title: AppConfig.appName,
            subtitle: 'Version ${AppConfig.appVersion}',
            builder: (bool embedded) => AboutScreen(embedded: embedded),
          ),
          _SettingsDestination(
            index: 9,
            icon: Icons.description_outlined,
            title: 'Licenses',
            subtitle: 'Open source licenses and notices',
            builder: (bool embedded) => LicensesScreen(embedded: embedded),
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ThemeSettings settings = ref.watch(themeSettingsProvider);
    final AppLockState appLockState = ref.watch(appLockProvider);
    final NetworkSettings networkSettings = ref.watch(networkSettingsProvider);
    final List<_SettingsSection> sections = _sections(
      settings,
      appLockState,
      networkSettings,
    );
    final List<_SettingsDestination> destinations = [
      for (final _SettingsSection section in sections) ...section.rows,
    ];

    if (suhamaIsWide(context)) {
      return _buildWide(context, sections, destinations);
    }
    return _buildCompact(context, sections);
  }

  Widget _buildCompact(BuildContext context, List<_SettingsSection> sections) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SuhamaAdaptiveContent(
        maxWidth: SuhamaSizes.settingsContentMaxWidth,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            SuhamaSpacing.lg,
            SuhamaSpacing.sm,
            SuhamaSpacing.lg,
            SuhamaSpacing.xxxl,
          ),
          children: [
            for (
              int sectionIndex = 0;
              sectionIndex < sections.length;
              sectionIndex++
            ) ...[
              if (sectionIndex > 0) const SizedBox(height: SuhamaSpacing.xxl),
              SettingsSectionHeader(title: sections[sectionIndex].title),
              SettingsGroup(
                children: [
                  for (
                    int rowIndex = 0;
                    rowIndex < sections[sectionIndex].rows.length;
                    rowIndex++
                  ) ...[
                    if (rowIndex > 0) const Divider(indent: 70, endIndent: 16),
                    _buildCompactRow(
                      context,
                      sections[sectionIndex].rows[rowIndex],
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCompactRow(
    BuildContext context,
    _SettingsDestination destination,
  ) {
    return SettingsRow(
      icon: destination.icon,
      title: destination.title,
      subtitle: destination.subtitle,
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => destination.builder(false)),
        );
      },
    );
  }

  Widget _buildWide(
    BuildContext context,
    List<_SettingsSection> sections,
    List<_SettingsDestination> destinations,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final _SettingsDestination selected = destinations.firstWhere(
      (_SettingsDestination destination) => destination.index == _selectedIndex,
    );
    final List<int> visited = _visited.toList()..sort();

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: SuhamaSizes.settingsListWidth,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                SuhamaSpacing.md,
                SuhamaSpacing.sm,
                SuhamaSpacing.md,
                SuhamaSpacing.xxxl,
              ),
              children: [
                for (
                  int sectionIndex = 0;
                  sectionIndex < sections.length;
                  sectionIndex++
                ) ...[
                  if (sectionIndex > 0)
                    const SizedBox(height: SuhamaSpacing.xl),
                  SettingsSectionHeader(title: sections[sectionIndex].title),
                  SettingsGroup(
                    children: [
                      for (
                        int rowIndex = 0;
                        rowIndex < sections[sectionIndex].rows.length;
                        rowIndex++
                      ) ...[
                        if (rowIndex > 0)
                          const Divider(indent: 70, endIndent: 16),
                        _buildWideRow(sections[sectionIndex].rows[rowIndex]),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
          VerticalDivider(
            width: 1,
            thickness: 1,
            color: scheme.outlineVariant.withValues(alpha: 0.4),
          ),
          Expanded(
            child: SuhamaAdaptiveContent(
              maxWidth: SuhamaSizes.settingsContentMaxWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      SuhamaSpacing.xl,
                      SuhamaSpacing.md,
                      SuhamaSpacing.xl,
                      SuhamaSpacing.sm,
                    ),
                    child: Text(
                      selected.title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Stack(
                      children: [
                        for (final int index in visited)
                          Offstage(
                            offstage: index != _selectedIndex,
                            child: TickerMode(
                              enabled: index == _selectedIndex,
                              child: KeyedSubtree(
                                key: ValueKey<int>(index),
                                child: destinations
                                    .firstWhere(
                                      (_SettingsDestination destination) =>
                                          destination.index == index,
                                    )
                                    .builder(true),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWideRow(_SettingsDestination destination) {
    return SettingsRow(
      icon: destination.icon,
      title: destination.title,
      subtitle: destination.subtitle,
      selected: destination.index == _selectedIndex,
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => _selectDestination(destination.index),
    );
  }
}
