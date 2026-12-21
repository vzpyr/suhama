import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/simkl_auth.dart';
import '../../theme/app_theme.dart';
import '../../widgets/expressive_loader.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final ThemeSettings themeSettings = ref.watch(themeSettingsProvider);
    final SimklAuthState simklAuth = ref.watch(simklAuthProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const _SectionHeader(title: 'Accounts'),
          _SettingsGroup(
            children: [
              _SimklAccountTile(
                auth: simklAuth,
                onSignIn: () {
                  ref.read(simklAuthProvider.notifier).startSignIn();
                },
                onSignOut: () => _confirmSignOut(context, ref),
              ),
              const Divider(indent: 68, endIndent: 16),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    _LeadingIconBadge(
                      icon: Icons.auto_awesome_outlined,
                      background: scheme.surfaceContainerHigh,
                      foreground: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('AniList', style: text.titleMedium),
                          const SizedBox(height: 2),
                          Text(
                            'Not connected',
                            style: text.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Planned',
                        style: text.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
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
              _InfoTile(
                icon: Icons.play_circle_outline_rounded,
                title: 'Video player',
                subtitle: 'Not configured yet',
              ),
              const Divider(indent: 68, endIndent: 16),
              _InfoTile(
                icon: Icons.menu_book_outlined,
                title: 'Manga reader',
                subtitle: 'Not configured yet',
              ),
              const Divider(indent: 68, endIndent: 16),
              _InfoTile(
                icon: Icons.article_outlined,
                title: 'Novel reader',
                subtitle: 'Not configured yet',
              ),
            ],
          ),
          const SizedBox(height: 24),
          const _SectionHeader(title: 'About'),
          _SettingsGroup(
            children: [
              _InfoTile(
                icon: Icons.info_outline_rounded,
                title: AppConfig.appName,
                subtitle: 'Version ${AppConfig.appVersion}',
              ),
              const Divider(indent: 68, endIndent: 16),
              _InfoTile(
                icon: Icons.explore_outlined,
                title: 'Catalog providers',
                subtitle: 'AniList and Simkl',
              ),
              const Divider(indent: 68, endIndent: 16),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                child: Row(
                  children: [
                    _LeadingIconBadge(
                      icon: Icons.link_rounded,
                      background: scheme.surfaceContainerHigh,
                      foreground: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Simkl redirect URI', style: text.titleMedium),
                          const SizedBox(height: 2),
                          Text(
                            AppConfig.simklRedirectUri,
                            style: text.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy URI',
                      icon: const Icon(Icons.copy_rounded, size: 20),
                      onPressed: () async {
                        await Clipboard.setData(
                          const ClipboardData(text: AppConfig.simklRedirectUri),
                        );
                        if (!context.mounted) {
                          return;
                        }
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Redirect URI copied')),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out of Simkl?'),
        content: const Text(
          'This removes your saved Simkl session from this device. You can sign in again at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(simklAuthProvider.notifier).signOut();
    }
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

class _SimklAccountTile extends StatelessWidget {
  const _SimklAccountTile({
    required this.auth,
    required this.onSignIn,
    required this.onSignOut,
  });

  final SimklAuthState auth;
  final VoidCallback onSignIn;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final bool signedIn = auth.isSignedIn;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _LeadingIconBadge(
                icon: signedIn ? Icons.cloud_done_outlined : Icons.tv_rounded,
                background: signedIn
                    ? scheme.tertiaryContainer
                    : scheme.primaryContainer,
                foreground: signedIn
                    ? scheme.onTertiaryContainer
                    : scheme.onPrimaryContainer,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Simkl', style: text.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      signedIn ? 'Signed in' : 'Not signed in',
                      style: text.bodySmall?.copyWith(
                        color: signedIn
                            ? scheme.tertiary
                            : scheme.onSurfaceVariant,
                        fontWeight: signedIn
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              if (auth.isBusy)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: ExpressiveLoader(size: 28),
                )
              else if (signedIn)
                OutlinedButton(
                  onPressed: onSignOut,
                  child: const Text('Sign out'),
                )
              else
                FilledButton(onPressed: onSignIn, child: const Text('Sign in')),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Signing in enables full Simkl search across TV and movies. Watchlist syncing will be added in a future update.',
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (auth.error != null && auth.error!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                auth.error!,
                style: text.bodySmall?.copyWith(color: scheme.onErrorContainer),
              ),
            ),
          ],
        ],
      ),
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
