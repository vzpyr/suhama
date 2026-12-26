import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../discord/discord_gateway_transport.dart';
import '../../discord/discord_login_sheet.dart';
import '../../discord/discord_models.dart';
import '../../discord/discord_providers.dart';
import '../../theme/suhama_tokens.dart';
import '../../tracker/tracker_icons.dart';
import 'settings_widgets.dart';

Widget _discordFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
      child: child,
    ),
  );
}

class DiscordScreen extends ConsumerStatefulWidget {
  const DiscordScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<DiscordScreen> createState() => _DiscordScreenState();
}

class _DiscordScreenState extends ConsumerState<DiscordScreen> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() async {
      if (!mounted) {
        return;
      }
      final String? prevToken = ref.read(discordAuthProvider).value?.token;
      await ref.read(discordAuthProvider.notifier).refreshProfile();
      if (!mounted) {
        return;
      }
      final DiscordAuthState after =
          ref.read(discordAuthProvider).value ?? DiscordAuthState.loggedOut;
      if (prevToken != null &&
          !after.isLoggedIn &&
          after.errorMessage != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Discord: ${after.errorMessage!}')),
        );
      }
    });
  }

  String _statusSubtitle(
    DiscordSettings settings,
    DiscordConnectionState connection,
    DiscordAuthState auth,
  ) {
    if (!settings.enabled) {
      return 'Off';
    }
    if (connection.message != null && connection.message!.isNotEmpty) {
      return connection.message!;
    }
    final DiscordMode mode = settings.effectiveMode;
    return switch (connection.status) {
      DiscordConnectionStatus.disabled => 'Off',
      DiscordConnectionStatus.connecting => 'Connecting',
      DiscordConnectionStatus.connected =>
        connection.username != null && connection.username!.isNotEmpty
            ? 'Connected as ${connection.username}'
            : 'Connected',
      DiscordConnectionStatus.error => 'Connection error',
      DiscordConnectionStatus.disconnected =>
        mode == DiscordMode.gateway && !auth.isLoggedIn
            ? 'Log in to enable direct gateway presence'
            : mode == DiscordMode.ipc
            ? 'Ready when Discord desktop app is running'
            : 'Ready during playback and reading',
    };
  }

  Future<void> _setEnabled(bool value) async {
    final DiscordSettings settings = ref.read(discordSettingsProvider);
    if (value &&
        settings.effectiveMode == DiscordMode.gateway &&
        !settings.gatewayWarningAccepted) {
      final bool accepted = await showDiscordGatewayWarningDialog(context);
      if (!accepted || !mounted) {
        return;
      }
      await ref.read(discordSettingsProvider.notifier).acceptGatewayWarning();
    }
    await ref.read(discordSettingsProvider.notifier).setEnabled(value);
  }

  Future<void> _pickMode(DiscordSettings settings) async {
    final bool desktop = suhamaIsDesktopPlatform;
    final DiscordMode current = settings.effectiveMode;
    final DiscordMode? selected = await showDialog<DiscordMode>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Connection mode'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final DiscordMode mode in DiscordMode.values)
                ListTile(
                  enabled: desktop || mode != DiscordMode.ipc,
                  leading: Icon(
                    mode == current
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: mode == current
                        ? Theme.of(dialogContext).colorScheme.primary
                        : null,
                  ),
                  title: Text(mode.label),
                  subtitle: Text(
                    !desktop && mode == DiscordMode.ipc
                        ? 'Available on Linux and Windows'
                        : mode.description,
                  ),
                  onTap: (!desktop && mode == DiscordMode.ipc)
                      ? null
                      : () => Navigator.of(dialogContext).pop(mode),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );
    if (selected == null || selected == current || !mounted) {
      return;
    }
    if (selected == DiscordMode.gateway && !settings.gatewayWarningAccepted) {
      final bool accepted = await showDiscordGatewayWarningDialog(context);
      if (!accepted || !mounted) {
        return;
      }
      await ref.read(discordSettingsProvider.notifier).acceptGatewayWarning();
    }
    await ref.read(discordSettingsProvider.notifier).setMode(selected);
  }

  Future<void> _login() async {
    final DiscordSettings settings = ref.read(discordSettingsProvider);
    if (!settings.gatewayWarningAccepted) {
      final bool accepted = await showDiscordGatewayWarningDialog(context);
      if (!accepted || !mounted) {
        return;
      }
      await ref.read(discordSettingsProvider.notifier).acceptGatewayWarning();
      if (!mounted) {
        return;
      }
    }
    final DiscordUserProfile? profile = await showDiscordLoginSheet(context);
    if (profile == null || !mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Logged in as ${profile.displayName}')),
    );
  }

  Future<void> _confirmLogout() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Log out of Discord?'),
          content: const Text(
            'This removes your saved Discord token from this device.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(dialogContext).colorScheme.error,
                foregroundColor: Theme.of(dialogContext).colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Log out'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) {
      return;
    }
    await ref.read(discordAuthProvider.notifier).logout();
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Logged out of Discord')));
  }

  @override
  Widget build(BuildContext context) {
    final DiscordSettings settings = ref.watch(discordSettingsProvider);
    final DiscordConnectionState connection = ref.watch(
      discordPresenceControllerProvider,
    );
    final AsyncValue<DiscordAuthState> authAsync = ref.watch(
      discordAuthProvider,
    );
    final DiscordAuthState auth = authAsync.value ?? DiscordAuthState.loggedOut;
    final bool authLoading = authAsync.isLoading && !authAsync.hasValue;
    final DiscordMode effectiveMode = settings.effectiveMode;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String accountSubtitle = authLoading
        ? 'Checking account'
        : auth.isLoggedIn
        ? auth.profile?.displayName ?? auth.errorMessage ?? 'Connected'
        : auth.errorMessage ?? 'Not connected';

    return SettingsPage(
      title: 'Discord',
      embedded: widget.embedded,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          SuhamaSpacing.lg,
          SuhamaSpacing.sm,
          SuhamaSpacing.lg,
          SuhamaSpacing.xxxl,
        ),
        children: [
          const SettingsSectionHeader(title: 'Connection'),
          SettingsGroup(
            children: [
              SettingsRow(
                iconWidget: DiscordIcon(
                  size: SuhamaSizes.iconSmall,
                  color: scheme.onSurfaceVariant,
                ),
                title: 'Enable Rich Presence',
                subtitle: _statusSubtitle(settings, connection, auth),
                trailing: Switch(
                  value: settings.enabled,
                  onChanged: (bool value) => unawaited(_setEnabled(value)),
                ),
                onTap: () => unawaited(_setEnabled(!settings.enabled)),
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.hub_outlined,
                title: 'Connection mode',
                subtitle: effectiveMode.label,
                trailing: const Icon(Icons.expand_more_rounded),
                onTap: () => unawaited(_pickMode(settings)),
              ),
              if (effectiveMode == DiscordMode.gateway) ...[
                const Divider(indent: 70, endIndent: 16),
                SettingsRow(
                  icon: Icons.person_outline_rounded,
                  title: 'Account',
                  subtitle: accountSubtitle,
                  trailing: AnimatedSwitcher(
                    duration: SuhamaMotion.label,
                    switchInCurve: SuhamaMotion.enter,
                    switchOutCurve: SuhamaMotion.exit,
                    transitionBuilder: _discordFadeScaleTransition,
                    child: authLoading
                        ? const SizedBox.shrink(
                            key: ValueKey<String>('discord-auth-loading'),
                          )
                        : auth.isLoggedIn
                        ? OutlinedButton(
                            key: const ValueKey<String>('discord-auth-logout'),
                            onPressed: _confirmLogout,
                            child: const Text('Log out'),
                          )
                        : FilledButton.tonal(
                            key: const ValueKey<String>('discord-auth-login'),
                            onPressed: _login,
                            child: const Text('Log in'),
                          ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: SuhamaSpacing.xxl),
          const SettingsSectionHeader(title: 'Display'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.schedule_rounded,
                title: 'Show timestamps',
                subtitle: 'Display elapsed or remaining time',
                trailing: Switch(
                  value: settings.showTimestamps,
                  onChanged: (bool value) => ref
                      .read(discordSettingsProvider.notifier)
                      .setShowTimestamps(value),
                ),
                onTap: () => ref
                    .read(discordSettingsProvider.notifier)
                    .setShowTimestamps(!settings.showTimestamps),
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.image_outlined,
                title: 'Show cover art',
                subtitle: 'Display media artwork in your status',
                trailing: Switch(
                  value: settings.showCoverArt,
                  onChanged: (bool value) => ref
                      .read(discordSettingsProvider.notifier)
                      .setShowCoverArt(value),
                ),
                onTap: () => ref
                    .read(discordSettingsProvider.notifier)
                    .setShowCoverArt(!settings.showCoverArt),
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.visibility_off_outlined,
                title: 'Hide titles',
                subtitle: 'Show only the activity type without media names',
                trailing: Switch(
                  value: settings.hideTitles,
                  onChanged: (bool value) => ref
                      .read(discordSettingsProvider.notifier)
                      .setHideTitles(value),
                ),
                onTap: () => ref
                    .read(discordSettingsProvider.notifier)
                    .setHideTitles(!settings.hideTitles),
              ),
            ],
          ),
          if (effectiveMode == DiscordMode.gateway) ...[
            const SizedBox(height: SuhamaSpacing.lg),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: SuhamaSpacing.sm),
              child: Text(
                'Direct gateway mode connects using your Discord account token without a local Discord client. Automating a user account violates Discord Terms of Service and may lead to account suspension.',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
