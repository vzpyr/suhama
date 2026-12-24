import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/suhama_tokens.dart';
import '../../tracker/anilist_auth_sheet.dart';
import '../../tracker/anilist_tracker_models.dart';
import '../../tracker/anilist_tracker_providers.dart';
import '../../tracker/hardcover_auth_sheet.dart';
import '../../tracker/hardcover_tracker_models.dart';
import '../../tracker/hardcover_tracker_providers.dart';
import '../../tracker/simkl_auth_sheet.dart';
import '../../tracker/simkl_tracker_models.dart';
import '../../tracker/simkl_tracker_providers.dart';
import '../../tracker/tracker_icons.dart';
import '../../tracker/yamtrack_auth_sheet.dart';
import '../../tracker/yamtrack_tracker_models.dart';
import '../../tracker/yamtrack_tracker_providers.dart';
import 'settings_widgets.dart';

Widget _trackersFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
      child: child,
    ),
  );
}

class TrackersScreen extends ConsumerStatefulWidget {
  const TrackersScreen({
    super.key,
    this.oauthLauncher,
    this.simklLauncher,
    this.hardcoverLauncher,
    this.embedded = false,
  });

  final AniListOAuthLauncher? oauthLauncher;
  final SimklOAuthLauncher? simklLauncher;
  final HardcoverApiKeyLauncher? hardcoverLauncher;
  final bool embedded;

  @override
  ConsumerState<TrackersScreen> createState() => _TrackersScreenState();
}

class _TrackersScreenState extends ConsumerState<TrackersScreen> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() async {
      if (!mounted) {
        return;
      }
      final String? prevAniList = ref.read(anilistAuthProvider).value?.token;
      final SimklSessionTokens? prevSimkl = ref
          .read(simklAuthProvider)
          .value
          ?.tokens;
      final String? prevHardcover = ref
          .read(hardcoverAuthProvider)
          .value
          ?.token;
      final YamtrackCredentials? prevYamtrack = ref
          .read(yamtrackAuthProvider)
          .value
          ?.credentials;
      await Future.wait([
        ref.read(anilistAuthProvider.notifier).refreshViewer(),
        ref.read(simklAuthProvider.notifier).refreshViewer(),
        ref.read(hardcoverAuthProvider.notifier).refreshViewer(),
        ref.read(yamtrackAuthProvider.notifier).refresh(),
      ]);
      if (!mounted) {
        return;
      }
      final AniListAuthState afterAniList =
          ref.read(anilistAuthProvider).value ?? AniListAuthState.loggedOut;
      if (prevAniList != null &&
          !afterAniList.isLoggedIn &&
          afterAniList.errorMessage != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('AniList: ${afterAniList.errorMessage!}')),
        );
      }
      final SimklAuthState afterSimkl =
          ref.read(simklAuthProvider).value ?? SimklAuthState.loggedOut;
      if (prevSimkl != null &&
          !afterSimkl.isLoggedIn &&
          afterSimkl.errorMessage != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Simkl: ${afterSimkl.errorMessage!}')),
        );
      }
      final HardcoverAuthState afterHardcover =
          ref.read(hardcoverAuthProvider).value ?? HardcoverAuthState.loggedOut;
      if (prevHardcover != null &&
          !afterHardcover.isLoggedIn &&
          afterHardcover.errorMessage != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Hardcover: ${afterHardcover.errorMessage!}')),
        );
      }
      final YamtrackAuthState afterYamtrack =
          ref.read(yamtrackAuthProvider).value ?? YamtrackAuthState.loggedOut;
      if (prevYamtrack != null &&
          !afterYamtrack.isLoggedIn &&
          afterYamtrack.errorMessage != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Yamtrack: ${afterYamtrack.errorMessage!}')),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<AniListAuthState> anilistAsync = ref.watch(
      anilistAuthProvider,
    );
    final AniListAuthState anilistAuth =
        anilistAsync.value ?? AniListAuthState.loggedOut;
    final bool anilistLoading =
        anilistAsync.isLoading && !anilistAsync.hasValue;
    final String anilistSubtitle = anilistLoading
        ? 'Checking account'
        : anilistAuth.isLoggedIn
        ? anilistAuth.viewer?.name ?? anilistAuth.errorMessage ?? 'Connected'
        : anilistAuth.errorMessage ?? 'Not connected';

    final AsyncValue<SimklAuthState> simklAsync = ref.watch(simklAuthProvider);
    final SimklAuthState simklAuth =
        simklAsync.value ?? SimklAuthState.loggedOut;
    final bool simklLoading = simklAsync.isLoading && !simklAsync.hasValue;
    final String simklSubtitle = simklLoading
        ? 'Checking account'
        : simklAuth.isLoggedIn
        ? simklAuth.viewer?.name ?? simklAuth.errorMessage ?? 'Connected'
        : simklAuth.errorMessage ?? 'Not connected';

    final AsyncValue<HardcoverAuthState> hardcoverAsync = ref.watch(
      hardcoverAuthProvider,
    );
    final HardcoverAuthState hardcoverAuth =
        hardcoverAsync.value ?? HardcoverAuthState.loggedOut;
    final bool hardcoverLoading =
        hardcoverAsync.isLoading && !hardcoverAsync.hasValue;
    final String hardcoverSubtitle = hardcoverLoading
        ? 'Checking account'
        : hardcoverAuth.isLoggedIn
        ? hardcoverAuth.viewer?.displayName ??
              hardcoverAuth.errorMessage ??
              'Connected'
        : hardcoverAuth.errorMessage ?? 'Not connected';

    final AsyncValue<YamtrackAuthState> yamtrackAsync = ref.watch(
      yamtrackAuthProvider,
    );
    final YamtrackAuthState yamtrackAuth =
        yamtrackAsync.value ?? YamtrackAuthState.loggedOut;
    final bool yamtrackLoading =
        yamtrackAsync.isLoading && !yamtrackAsync.hasValue;
    final String? yamtrackHost = yamtrackAuth.credentials?.displayHost;
    final String? yamtrackVersion = yamtrackAuth.serverVersion;
    final String yamtrackSubtitle = yamtrackLoading
        ? 'Checking server'
        : yamtrackAuth.isLoggedIn
        ? (yamtrackHost != null
              ? (yamtrackVersion != null
                    ? '$yamtrackHost · $yamtrackVersion'
                    : yamtrackHost)
              : yamtrackAuth.errorMessage ?? 'Connected')
        : yamtrackAuth.errorMessage ?? 'Not connected';

    final PrimaryTracker storedPrimaryTracker = ref.watch(
      primaryTrackerProvider,
    );
    final bool nativeConnected =
        anilistAuth.isLoggedIn ||
        simklAuth.isLoggedIn ||
        hardcoverAuth.isLoggedIn;
    final List<PrimaryTracker> primaryOptions = availablePrimaryTrackers(
      nativeConnected: nativeConnected,
      yamtrackConnected: yamtrackAuth.isLoggedIn,
    );
    final PrimaryTracker primaryTracker = resolvePrimaryTracker(
      storedPrimaryTracker,
      nativeConnected: nativeConnected,
      yamtrackConnected: yamtrackAuth.isLoggedIn,
    );
    final bool showPrimaryTracker = primaryOptions.length > 1;

    final ColorScheme scheme = Theme.of(context).colorScheme;
    return SettingsPage(
      title: 'Trackers',
      embedded: widget.embedded,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          SuhamaSpacing.lg,
          SuhamaSpacing.sm,
          SuhamaSpacing.lg,
          SuhamaSpacing.xxxl,
        ),
        children: [
          const SettingsSectionHeader(title: 'Services'),
          SettingsGroup(
            children: [
              SettingsRow(
                iconWidget: AniListIcon(
                  size: SuhamaSizes.iconSmall,
                  color: scheme.onSurfaceVariant,
                ),
                title: 'AniList',
                subtitle: anilistSubtitle,
                trailing: _accountAction(
                  loading: anilistLoading,
                  loggedIn: anilistAuth.isLoggedIn,
                  onLogout: () => _confirmLogoutAniList(context),
                  onLogin: () => _loginAniList(context),
                ),
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                iconWidget: SimklIcon(
                  size: SuhamaSizes.iconSmall,
                  color: scheme.onSurfaceVariant,
                ),
                title: 'Simkl',
                subtitle: simklSubtitle,
                trailing: _accountAction(
                  loading: simklLoading,
                  loggedIn: simklAuth.isLoggedIn,
                  onLogout: () => _confirmLogoutSimkl(context),
                  onLogin: () => _loginSimkl(context),
                ),
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                iconWidget: HardcoverIcon(
                  size: SuhamaSizes.iconSmall,
                  color: scheme.onSurfaceVariant,
                ),
                title: 'Hardcover',
                subtitle: hardcoverSubtitle,
                trailing: _accountAction(
                  loading: hardcoverLoading,
                  loggedIn: hardcoverAuth.isLoggedIn,
                  onLogout: () => _confirmLogoutHardcover(context),
                  onLogin: () => _loginHardcover(context),
                ),
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                iconWidget: YamtrackIcon(
                  size: SuhamaSizes.iconSmall,
                  color: scheme.onSurfaceVariant,
                ),
                title: 'Yamtrack',
                subtitle: yamtrackSubtitle,
                trailing: _accountAction(
                  loading: yamtrackLoading,
                  loggedIn: yamtrackAuth.isLoggedIn,
                  onLogout: () => _confirmLogoutYamtrack(context),
                  onLogin: () => _loginYamtrack(context),
                ),
              ),
            ],
          ),
          AnimatedSwitcher(
            duration: SuhamaMotion.medium,
            switchInCurve: SuhamaMotion.enter,
            switchOutCurve: SuhamaMotion.exit,
            transitionBuilder: _trackersFadeScaleTransition,
            child: showPrimaryTracker
                ? Column(
                    key: const ValueKey<String>('primary-tracker'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: SuhamaSpacing.xl),
                      const SettingsSectionHeader(title: 'Preferences'),
                      SettingsGroup(
                        children: [
                          SettingsRow(
                            icon: Icons.cloud_outlined,
                            title: 'Primary tracker',
                            subtitle: primaryTracker.label,
                            trailing: const Icon(Icons.expand_more_rounded),
                            onTap: () => _pickPrimaryTracker(
                              context,
                              current: primaryTracker,
                              options: primaryOptions,
                            ),
                          ),
                        ],
                      ),
                    ],
                  )
                : const SizedBox.shrink(
                    key: ValueKey<String>('primary-tracker-hidden'),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _accountAction({
    required bool loading,
    required bool loggedIn,
    required VoidCallback onLogout,
    required VoidCallback onLogin,
  }) {
    return AnimatedSwitcher(
      duration: SuhamaMotion.label,
      switchInCurve: SuhamaMotion.enter,
      switchOutCurve: SuhamaMotion.exit,
      transitionBuilder: _trackersFadeScaleTransition,
      child: loading
          ? const SizedBox.shrink(key: ValueKey<String>('account-loading'))
          : loggedIn
          ? OutlinedButton(
              key: const ValueKey<String>('account-logout'),
              onPressed: onLogout,
              child: const Text('Log out'),
            )
          : FilledButton.tonal(
              key: const ValueKey<String>('account-login'),
              onPressed: onLogin,
              child: const Text('Log in'),
            ),
    );
  }

  Future<void> _loginAniList(BuildContext context) async {
    final AniListViewer? viewer = await showAniListAuthSheet(
      context,
      launcher: widget.oauthLauncher,
    );
    if (viewer == null || !context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Logged in as ${viewer.name}')));
  }

  Future<void> _loginSimkl(BuildContext context) async {
    final SimklViewer? viewer = await showSimklAuthSheet(
      context,
      launcher: widget.simklLauncher,
    );
    if (viewer == null || !context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Logged in as ${viewer.name}')));
  }

  Future<void> _loginHardcover(BuildContext context) async {
    final HardcoverViewer? viewer = await showHardcoverAuthSheet(
      context,
      launcher: widget.hardcoverLauncher,
    );
    if (viewer == null || !context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Logged in as ${viewer.displayName}')),
    );
  }

  Future<void> _loginYamtrack(BuildContext context) async {
    final YamtrackAuthState? auth = await showYamtrackAuthSheet(context);
    if (auth == null || !context.mounted) {
      return;
    }
    final String host = auth.credentials?.displayHost ?? 'Yamtrack';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Logged in to $host')));
  }

  Future<void> _pickPrimaryTracker(
    BuildContext context, {
    required PrimaryTracker current,
    required List<PrimaryTracker> options,
  }) async {
    final PrimaryTracker? next = await showDialog<PrimaryTracker>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Primary tracker'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final PrimaryTracker option in options)
                ListTile(
                  leading: Icon(
                    option == current
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: option == current
                        ? Theme.of(dialogContext).colorScheme.primary
                        : null,
                  ),
                  title: Text(option.label),
                  onTap: () => Navigator.of(dialogContext).pop(option),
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
    if (next == null || next == current) {
      return;
    }
    await ref.read(primaryTrackerProvider.notifier).setPrimary(next);
  }

  Future<void> _confirmLogoutAniList(BuildContext context) async {
    final bool? confirmed = await _showLogoutDialog(
      context,
      serviceName: 'AniList',
    );
    if (confirmed != true) {
      return;
    }
    await ref.read(anilistAuthProvider.notifier).logout();
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Logged out of AniList')));
  }

  Future<void> _confirmLogoutSimkl(BuildContext context) async {
    final bool? confirmed = await _showLogoutDialog(
      context,
      serviceName: 'Simkl',
    );
    if (confirmed != true) {
      return;
    }
    await ref.read(simklAuthProvider.notifier).logout();
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Logged out of Simkl')));
  }

  Future<void> _confirmLogoutHardcover(BuildContext context) async {
    final bool? confirmed = await _showLogoutDialog(
      context,
      serviceName: 'Hardcover',
    );
    if (confirmed != true) {
      return;
    }
    await ref.read(hardcoverAuthProvider.notifier).logout();
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Logged out of Hardcover')));
  }

  Future<void> _confirmLogoutYamtrack(BuildContext context) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Log out of Yamtrack?'),
          content: const Text(
            'This removes your saved Yamtrack server URL and API token from this device.',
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
    await ref.read(yamtrackAuthProvider.notifier).logout();
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Logged out of Yamtrack')));
  }

  Future<bool?> _showLogoutDialog(
    BuildContext context, {
    required String serviceName,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: Text('Log out of $serviceName?'),
          content: Text(
            'This removes your saved $serviceName token from this device.',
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
  }
}
