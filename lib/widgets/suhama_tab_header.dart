import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/network.dart';
import '../screens/settings/sync_screen.dart';
import '../sync/sync_providers.dart';
import '../sync/sync_service.dart';
import '../theme/suhama_tokens.dart';
import 'expressive_loader.dart';
import 'suhama_logo.dart';

class SuhamaTabHeader extends ConsumerWidget {
  const SuhamaTabHeader({
    super.key,
    required this.onOpenHistory,
    required this.onOpenExtensions,
    required this.onOpenSettings,
  });

  final VoidCallback onOpenHistory;
  final VoidCallback onOpenExtensions;
  final VoidCallback onOpenSettings;

  Future<void> _onTapSync(
    BuildContext context,
    WidgetRef ref,
    SyncSnapshot? snapshot,
  ) async {
    if (snapshot == null || !snapshot.hasKey) {
      await Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const SyncScreen()));
      return;
    }
    if (snapshot.syncing) {
      return;
    }
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final SyncResult result = await ref
          .read(syncControllerProvider.notifier)
          .syncNow();
      if (result.pulledSlices == 0 && result.pushedSlices == 0) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Already up to date')),
        );
      } else {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Synced (${result.pulledSlices} pulled, ${result.pushedSlices} pushed)',
            ),
          ),
        );
      }
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Could not sync: ${cleanErrorText(error.toString())}'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SyncSnapshot? syncSnapshot = ref.watch(syncControllerProvider).value;
    final bool syncing = syncSnapshot?.syncing ?? false;

    return SliverAppBar(
      floating: true,
      snap: true,
      titleSpacing: SuhamaSpacing.lg,
      toolbarHeight: SuhamaSizes.headerHeight,
      title: Semantics(
        header: true,
        label: AppConfig.appName,
        child: const SuhamaLogoPill(),
      ),
      actions: [
        IconButton(
          tooltip: 'Sync',
          onPressed: syncing
              ? null
              : () => _onTapSync(context, ref, syncSnapshot),
          icon: syncing
              ? const ExpressiveLoader(size: SuhamaSizes.iconSmall)
              : const Icon(Icons.sync_rounded),
        ),
        IconButton(
          tooltip: 'History',
          onPressed: onOpenHistory,
          icon: const Icon(Icons.history_rounded),
        ),
        IconButton(
          tooltip: 'Extensions',
          onPressed: onOpenExtensions,
          icon: const Icon(Icons.extension_outlined),
        ),
        IconButton(
          tooltip: 'Settings',
          onPressed: onOpenSettings,
          icon: const Icon(Icons.settings_outlined),
        ),
        const SizedBox(width: SuhamaSpacing.xs),
      ],
    );
  }
}
