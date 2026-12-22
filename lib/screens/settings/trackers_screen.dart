import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/suhama_tokens.dart';
import '../../tracker/anilist_auth_sheet.dart';
import '../../tracker/anilist_tracker_models.dart';
import '../../tracker/anilist_tracker_providers.dart';
import '../../tracker/simkl_auth_sheet.dart';
import '../../tracker/simkl_tracker_models.dart';
import '../../tracker/simkl_tracker_providers.dart';
import 'settings_widgets.dart';

class TrackersScreen extends ConsumerStatefulWidget {
  const TrackersScreen({super.key, this.oauthLauncher, this.simklLauncher});

  final AniListOAuthLauncher? oauthLauncher;
  final SimklOAuthLauncher? simklLauncher;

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
      await Future.wait([
        ref.read(anilistAuthProvider.notifier).refreshViewer(),
        ref.read(simklAuthProvider.notifier).refreshViewer(),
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

    return Scaffold(
      appBar: AppBar(title: const Text('Trackers')),
      body: ListView(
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
                icon: Icons.fact_check_outlined,
                title: 'AniList',
                subtitle: anilistSubtitle,
                trailing: anilistLoading
                    ? null
                    : anilistAuth.isLoggedIn
                    ? OutlinedButton(
                        onPressed: () => _confirmLogoutAniList(context),
                        child: const Text('Log out'),
                      )
                    : FilledButton.tonal(
                        onPressed: () => _loginAniList(context),
                        child: const Text('Log in'),
                      ),
              ),
              const Divider(indent: 70, endIndent: 16),
              SettingsRow(
                icon: Icons.fact_check_outlined,
                title: 'Simkl',
                subtitle: simklSubtitle,
                trailing: simklLoading
                    ? null
                    : simklAuth.isLoggedIn
                    ? OutlinedButton(
                        onPressed: () => _confirmLogoutSimkl(context),
                        child: const Text('Log out'),
                      )
                    : FilledButton.tonal(
                        onPressed: () => _loginSimkl(context),
                        child: const Text('Log in'),
                      ),
              ),
            ],
          ),
        ],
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
