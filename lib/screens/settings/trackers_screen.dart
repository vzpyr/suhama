import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/suhama_tokens.dart';
import '../../tracker/anilist_auth_sheet.dart';
import '../../tracker/anilist_tracker_models.dart';
import '../../tracker/anilist_tracker_providers.dart';
import 'settings_widgets.dart';

class TrackersScreen extends ConsumerStatefulWidget {
  const TrackersScreen({super.key, this.oauthLauncher});

  final AniListOAuthLauncher? oauthLauncher;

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
      final String? previousToken = ref.read(anilistAuthProvider).value?.token;
      await ref.read(anilistAuthProvider.notifier).refreshViewer();
      if (!mounted || previousToken == null) {
        return;
      }
      final AniListAuthState after =
          ref.read(anilistAuthProvider).value ?? AniListAuthState.loggedOut;
      if (!after.isLoggedIn && after.errorMessage != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(after.errorMessage!)));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<AniListAuthState> authAsync = ref.watch(
      anilistAuthProvider,
    );
    final AniListAuthState auth = authAsync.value ?? AniListAuthState.loggedOut;
    final bool isLoading = authAsync.isLoading && !authAsync.hasValue;
    final String subtitle = isLoading
        ? 'Checking account'
        : auth.isLoggedIn
        ? auth.viewer?.name ?? auth.errorMessage ?? 'Connected'
        : auth.errorMessage ?? 'Not connected';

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
                subtitle: subtitle,
                trailing: isLoading
                    ? null
                    : auth.isLoggedIn
                    ? OutlinedButton(
                        onPressed: () => _confirmLogout(context),
                        child: const Text('Log out'),
                      )
                    : FilledButton.tonal(
                        onPressed: () => _login(context),
                        child: const Text('Log in'),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _login(BuildContext context) async {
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

  Future<void> _confirmLogout(BuildContext context) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Log out of AniList?'),
          content: const Text(
            'This removes your saved AniList token from this device.',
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
    await ref.read(anilistAuthProvider.notifier).logout();
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Logged out of AniList')));
  }
}
