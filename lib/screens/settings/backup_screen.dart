import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backup/backup_providers.dart';
import '../../backup/backup_service.dart';
import '../../core/network.dart';
import '../../storage/data_reload.dart';
import '../../storage/data_scopes.dart';
import '../../sync/sync_providers.dart';
import '../../theme/suhama_tokens.dart';
import '../../widgets/expressive_loader.dart';
import 'settings_widgets.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  final Set<DataScope> _selected = {...DataScope.values};
  bool _exporting = false;
  bool _importing = false;

  bool get _busy => _exporting || _importing;

  void _toggle(DataScope scope) {
    setState(() {
      if (_selected.contains(scope)) {
        _selected.remove(scope);
      } else {
        _selected.add(scope);
      }
    });
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _fileReason(Object error) => cleanErrorText(error.toString());

  String _fileName(DateTime now) {
    String two(int value) => value.toString().padLeft(2, '0');
    return 'suhama-backup-${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}.zip';
  }

  Future<void> _export() async {
    if (_busy || _selected.isEmpty) {
      return;
    }
    setState(() {
      _exporting = true;
    });
    try {
      final BackupService service = await ref.read(
        backupServiceProvider.future,
      );
      final DateTime now = DateTime.now();
      final Uint8List encoded = await service.encode({..._selected}, now: now);
      final Uri? uri = await FilePicker.saveFile(
        fileName: _fileName(now),
        bytes: encoded,
        mimeType: 'application/zip',
        dialogTitle: 'Export backup',
        darwinOptions: const DarwinOptions(saveExtensions: ['zip']),
        linuxOptions: const LinuxOptions(saveExtensions: ['zip']),
        windowsOptions: const WindowsOptions(saveExtensions: ['zip']),
      );
      if (!mounted || uri == null) {
        return;
      }
      _showSnackBar('Backup exported');
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not export backup: ${_fileReason(error)}');
      }
    } finally {
      if (mounted) {
        setState(() {
          _exporting = false;
        });
      }
    }
  }

  Future<void> _import() async {
    if (_busy) {
      return;
    }
    PlatformFile? file;
    try {
      file = await FilePicker.pickFile(
        dialogTitle: 'Select backup file',
        type: FileType.custom,
        allowedExtensions: const ['zip'],
      );
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not import backup: ${_fileReason(error)}');
      }
      return;
    }
    if (file == null || !mounted) {
      return;
    }
    final BackupArchive archive;
    try {
      final BackupService service = await ref.read(
        backupServiceProvider.future,
      );
      final Uint8List bytes = await file.readAsBytes();
      archive = service.decode(bytes);
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not import backup: ${_fileReason(error)}');
      }
      return;
    }
    if (!mounted) {
      return;
    }
    final _ImportChoice? choice = await showDialog<_ImportChoice>(
      context: context,
      builder: (BuildContext dialogContext) =>
          _ImportBackupDialog(archive: archive),
    );
    if (choice == null || !mounted) {
      return;
    }
    setState(() {
      _importing = true;
    });
    try {
      final BackupService service = await ref.read(
        backupServiceProvider.future,
      );
      await service.import(archive, scopes: choice.scopes, mode: choice.mode);
      await reloadForScopes(ref, choice.scopes);
      unawaited(
        ref
            .read(syncControllerProvider.notifier)
            .triggerImmediate(scopes: choice.scopes),
      );
      if (!mounted) {
        return;
      }
      _showSnackBar('Backup imported');
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not import backup: ${_fileReason(error)}');
      }
    } finally {
      if (mounted) {
        setState(() {
          _importing = false;
        });
      }
    }
  }

  Widget _busyIcon() {
    return ExpressiveLoader(size: SuhamaSizes.iconSmall);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return SettingsPage(
      title: 'Backup',
      embedded: widget.embedded,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          SuhamaSpacing.lg,
          SuhamaSpacing.sm,
          SuhamaSpacing.lg,
          SuhamaSpacing.xxxl,
        ),
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy || _selected.isEmpty ? null : _export,
                  icon: _exporting
                      ? _busyIcon()
                      : const Icon(Icons.file_upload_outlined, size: 20),
                  label: const Text('Export'),
                ),
              ),
              const SizedBox(width: SuhamaSpacing.md),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _import,
                  icon: _importing
                      ? _busyIcon()
                      : const Icon(Icons.file_download_outlined, size: 20),
                  label: const Text('Import'),
                ),
              ),
            ],
          ),
          const SizedBox(height: SuhamaSpacing.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: SuhamaSpacing.sm),
            child: Text(
              'Backups export a zip archive matching the app data folder and sync layout. Importing lets you choose items and whether to merge or replace existing data.',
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
                    trailing: Checkbox(
                      value: _selected.contains(scopesInGroup(group)[index]),
                      onChanged: _busy
                          ? null
                          : (_) => _toggle(scopesInGroup(group)[index]),
                    ),
                    onTap: _busy
                        ? null
                        : () => _toggle(scopesInGroup(group)[index]),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ImportChoice {
  const _ImportChoice({required this.scopes, required this.mode});

  final Set<DataScope> scopes;
  final BackupImportMode mode;
}

class _ImportBackupDialog extends StatefulWidget {
  const _ImportBackupDialog({required this.archive});

  final BackupArchive archive;

  @override
  State<_ImportBackupDialog> createState() => _ImportBackupDialogState();
}

class _ImportBackupDialogState extends State<_ImportBackupDialog> {
  late final List<DataScope> _scopes;
  late final Set<DataScope> _selected;
  BackupImportMode _mode = BackupImportMode.merge;

  @override
  void initState() {
    super.initState();
    _scopes = [
      for (final DataScope scope in DataScope.values)
        if (widget.archive.presentScopes.contains(scope)) scope,
    ];
    _selected = {..._scopes};
  }

  void _toggle(DataScope scope) {
    setState(() {
      if (_selected.contains(scope)) {
        _selected.remove(scope);
      } else {
        _selected.add(scope);
      }
    });
  }

  String _sizeLabel(DataScope scope) {
    int totalBytes =
        widget.archive.manifest.slices[scope.relativePath]?.bytes ?? 0;
    if (scope == DataScope.extensions) {
      for (final MapEntry<String, dynamic> entry
          in widget.archive.manifest.slices.entries) {
        if (entry.key.startsWith('blobs/extensions/')) {
          totalBytes += entry.value.bytes as int;
        }
      }
    }
    if (totalBytes < 1024) {
      return '$totalBytes B';
    }
    final double kb = totalBytes / 1024;
    if (kb < 1024) {
      return '${kb.toStringAsFixed(1)} KB';
    }
    return '${(kb / 1024).toStringAsFixed(1)} MB';
  }

  String get _modeDescription => switch (_mode) {
    BackupImportMode.merge => 'Keeps existing data and prefers newer entries and setting changes on conflicts.',
    BackupImportMode.replace => 'Replaces existing data in the selected items.',
  };

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool canImport = _selected.isNotEmpty;
    return AlertDialog(
      title: const Text('Import backup?'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Choose what to import and how to handle existing data.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: SuhamaSpacing.md),
              for (final DataScope scope in _scopes)
                _ImportOptionRow(
                  icon: iconForDataScope(scope),
                  title: scope.title,
                  subtitle: _sizeLabel(scope),
                  selected: _selected.contains(scope),
                  onTap: () => _toggle(scope),
                ),
              const SizedBox(height: SuhamaSpacing.lg),
              Text('Import mode', style: theme.textTheme.labelLarge),
              const SizedBox(height: SuhamaSpacing.sm),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<BackupImportMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment<BackupImportMode>(
                      value: BackupImportMode.merge,
                      label: Text('Merge'),
                    ),
                    ButtonSegment<BackupImportMode>(
                      value: BackupImportMode.replace,
                      label: Text('Replace'),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (Set<BackupImportMode> selection) {
                    if (selection.isNotEmpty) {
                      setState(() {
                        _mode = selection.first;
                      });
                    }
                  },
                ),
              ),
              const SizedBox(height: SuhamaSpacing.sm),
              Text(
                _modeDescription,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: canImport
              ? () =>
                    Navigator.of(context)
                        .pop(_ImportChoice(scopes: {..._selected}, mode: _mode))
              : null,
          child: const Text('Import'),
        ),
      ],
    );
  }
}

class _ImportOptionRow extends StatelessWidget {
  const _ImportOptionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Material(
      color: Colors.transparent,
      borderRadius: SuhamaRadii.md,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: SuhamaSpacing.xs),
          child: Row(
            children: [
              Icon(icon, size: SuhamaSizes.icon, color: scheme.primary),
              const SizedBox(width: SuhamaSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Checkbox(value: selected, onChanged: (_) => onTap()),
            ],
          ),
        ),
      ),
    );
  }
}
