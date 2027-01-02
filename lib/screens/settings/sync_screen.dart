import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/network.dart';
import '../../core/platform.dart';
import '../../storage/data_reload.dart';
import '../../storage/data_scopes.dart';
import '../../sync/sync_providers.dart';
import '../../sync/sync_service.dart';
import '../../theme/suhama_tokens.dart';
import '../../widgets/expressive_loader.dart';
import 'settings_widgets.dart';
import 'sync_qr_scanner_screen.dart';

class SyncScreen extends ConsumerStatefulWidget {
  const SyncScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends ConsumerState<SyncScreen> {
  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _reason(Object error) => cleanErrorText(error.toString());

  String _formatLastSync(DateTime? timestamp) {
    if (timestamp == null) {
      return 'Never synced';
    }
    final DateTime local = timestamp.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return 'Last synced ${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Future<void> _generateKey() async {
    try {
      await ref.read(syncControllerProvider.notifier).generateKey();
      if (!mounted) {
        return;
      }
      _showSnackBar('Sync key created');
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not create sync key: ${_reason(error)}');
      }
    }
  }

  Future<void> _scanKey() async {
    final String? scanned = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const SyncQrScannerScreen()),
    );
    if (scanned == null || scanned.isEmpty || !mounted) {
      return;
    }
    try {
      await ref.read(syncControllerProvider.notifier).importKey(scanned);
      if (!mounted) {
        return;
      }
      _showSnackBar('Sync key saved');
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not save sync key: ${_reason(error)}');
      }
    }
  }

  Future<void> _importKey() async {
    final TextEditingController controller = TextEditingController();
    final String? entered = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Enter sync key'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: '64-character hex key'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (entered == null || entered.isEmpty || !mounted) {
      return;
    }
    try {
      await ref.read(syncControllerProvider.notifier).importKey(entered);
      if (!mounted) {
        return;
      }
      _showSnackBar('Sync key saved');
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not save sync key: ${_reason(error)}');
      }
    }
  }

  Future<void> _showKey(String keyHex) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ThemeData theme = Theme.of(dialogContext);
        final ColorScheme scheme = theme.colorScheme;
        return AlertDialog(
          title: const Text('Sync key'),
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Use this key on your other devices to connect them. Anyone with this key can read and update your synced data.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: SuhamaSpacing.lg),
                Container(
                  padding: const EdgeInsets.all(SuhamaSpacing.md),
                  decoration: const BoxDecoration(
                    color: SuhamaColors.onMedia,
                    borderRadius: SuhamaRadii.lg,
                  ),
                  child: QrImageView(
                    data: keyHex,
                    size: 180,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: SuhamaColors.canvas,
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: SuhamaColors.canvas,
                    ),
                  ),
                ),
                const SizedBox(height: SuhamaSpacing.md),
                SelectableText(
                  keyHex,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: keyHex));
                Navigator.of(dialogContext).pop();
                _showSnackBar('Sync key copied');
              },
              child: const Text('Copy'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _removeKey() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Remove sync key?'),
          content: const Text(
            'This disconnects sync on this device. Your local data and remote synced data are kept.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Remove'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await ref.read(syncControllerProvider.notifier).removeKey();
    if (mounted) {
      _showSnackBar('Sync key removed');
    }
  }

  Future<void> _syncNow() async {
    try {
      final SyncResult result = await ref
          .read(syncControllerProvider.notifier)
          .syncNow();
      if (!mounted) {
        return;
      }
      if (result.pulledSlices == 0 && result.pushedSlices == 0) {
        _showSnackBar('Already up to date');
      } else {
        _showSnackBar(
          'Synced (${result.pulledSlices} pulled, ${result.pushedSlices} pushed)',
        );
      }
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not sync: ${_reason(error)}');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AsyncValue<SyncSnapshot> syncAsync = ref.watch(
      syncControllerProvider,
    );

    return SettingsPage(
      title: 'Sync',
      embedded: widget.embedded,
      child: syncAsync.when(
        loading: () => const Center(child: ExpressiveLoader()),
        error: (Object error, StackTrace stackTrace) => Center(
          child: Text('Could not load sync settings: ${_reason(error)}'),
        ),
        data: (SyncSnapshot snapshot) {
          final bool hasKey = snapshot.hasKey;
          final bool syncing = snapshot.syncing;
          final Set<DataScope> enabled = snapshot.state.enabledScopes;

          return ListView(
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
                    icon: hasKey ? Icons.sync_rounded : Icons.sync_disabled,
                    title: hasKey ? 'Sync enabled' : 'Not set up',
                    subtitle: hasKey
                        ? _formatLastSync(snapshot.state.lastSyncAt)
                        : 'Create or enter a sync key to enable encrypted sync',
                    trailing: syncing
                        ? const ExpressiveLoader(size: SuhamaSizes.iconSmall)
                        : null,
                  ),
                  if (snapshot.state.lastError != null) ...[
                    const Divider(indent: 70, endIndent: 16),
                    SettingsRow(
                      icon: Icons.error_outline_rounded,
                      title: 'Last error',
                      subtitle: _reason(snapshot.state.lastError!),
                    ),
                  ],
                  const Divider(indent: 70, endIndent: 16),
                  if (!hasKey) ...[
                    SettingsRow(
                      icon: Icons.key_rounded,
                      title: 'Create sync key',
                      subtitle: 'Generate a new encrypted sync key',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _generateKey,
                    ),
                    if (suhamaIsMobilePlatform) ...[
                      const Divider(indent: 70, endIndent: 16),
                      SettingsRow(
                        icon: Icons.qr_code_scanner_rounded,
                        title: 'Scan QR code',
                        subtitle: 'Scan a sync key using the camera',
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _scanKey,
                      ),
                    ],
                    const Divider(indent: 70, endIndent: 16),
                    SettingsRow(
                      icon: Icons.qr_code_rounded,
                      title: 'Enter existing key',
                      subtitle: 'Connect this device to an existing sync',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _importKey,
                    ),
                  ] else ...[
                    SettingsRow(
                      icon: Icons.qr_code_2_rounded,
                      title: 'Show sync key',
                      subtitle: 'View QR code or copy recovery key',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _showKey(snapshot.syncKeyHex!),
                    ),
                    const Divider(indent: 70, endIndent: 16),
                    SettingsRow(
                      icon: Icons.link_off_rounded,
                      title: 'Remove sync key',
                      subtitle: 'Disconnect sync on this device',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: syncing ? null : _removeKey,
                    ),
                  ],
                ],
              ),
              if (hasKey) ...[
                const SizedBox(height: SuhamaSpacing.lg),
                FilledButton.icon(
                  onPressed: syncing || enabled.isEmpty ? null : _syncNow,
                  icon: syncing
                      ? const ExpressiveLoader(size: SuhamaSizes.iconSmall)
                      : const Icon(Icons.sync_rounded, size: 20),
                  label: Text(syncing ? 'Syncing' : 'Sync now'),
                ),
              ],
              const SizedBox(height: SuhamaSpacing.md),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: SuhamaSpacing.sm,
                ),
                child: Text(
                  'All synced data is encrypted on your device before leaving it. Only selected items are pushed or pulled; disabled items are left untouched.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              for (final DataScopeGroup group in DataScopeGroup.values) ...[
                const SizedBox(height: SuhamaSpacing.xxl),
                SettingsSectionHeader(title: group.title),
                SettingsGroup(
                  children: [
                    for (
                      int index = 0;
                      index < scopesInGroup(group).length;
                      index++
                    ) ...[
                      if (index > 0) const Divider(indent: 70, endIndent: 16),
                      SettingsRow(
                        icon: iconForDataScope(scopesInGroup(group)[index]),
                        title: scopesInGroup(group)[index].title,
                        subtitle: scopesInGroup(group)[index].description,
                        trailing: Switch(
                          value: enabled.contains(scopesInGroup(group)[index]),
                          onChanged: syncing
                              ? null
                              : (_) => ref
                                    .read(syncControllerProvider.notifier)
                                    .toggleScope(scopesInGroup(group)[index]),
                        ),
                        onTap: syncing
                            ? null
                            : () => ref
                                  .read(syncControllerProvider.notifier)
                                  .toggleScope(scopesInGroup(group)[index]),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
