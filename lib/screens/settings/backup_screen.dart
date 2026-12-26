import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backup/backup_providers.dart';
import '../../backup/backup_service.dart';
import '../../core/network.dart';
import '../../core/network_settings.dart';
import '../../discord/discord_providers.dart';
import '../../extensions/extension_providers.dart';
import '../../extensions/extension_repo_providers.dart';
import '../../history/history_providers.dart';
import '../../library/library_providers.dart';
import '../../players/image/image_reader_settings.dart';
import '../../players/text/text_reader_settings.dart';
import '../../players/video/player_settings.dart';
import '../../theme/app_theme.dart';
import '../../theme/suhama_tokens.dart';
import '../../tracker/yamtrack_tracker_providers.dart';
import '../../widgets/expressive_loader.dart';
import 'settings_widgets.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  final Set<BackupCategory> _selected = {...BackupCategory.values};
  bool _exporting = false;
  bool _importing = false;

  bool get _busy => _exporting || _importing;

  void _toggle(BackupCategory category) {
    setState(() {
      if (_selected.contains(category)) {
        _selected.remove(category);
      } else {
        _selected.add(category);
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
        '${two(now.hour)}${two(now.minute)}${two(now.second)}.json';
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
      final String encoded = await service.encode({..._selected}, now: now);
      final Uri? uri = await FilePicker.saveFile(
        fileName: _fileName(now),
        bytes: Uint8List.fromList(utf8.encode(encoded)),
        mimeType: 'application/json',
        dialogTitle: 'Export backup',
        darwinOptions: const DarwinOptions(saveExtensions: ['json']),
        linuxOptions: const LinuxOptions(saveExtensions: ['json']),
        windowsOptions: const WindowsOptions(saveExtensions: ['json']),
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
        allowedExtensions: const ['json'],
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
    final BackupPayload payload;
    try {
      final BackupService service = await ref.read(
        backupServiceProvider.future,
      );
      final Uint8List bytes = await file.readAsBytes();
      final String raw;
      try {
        raw = utf8.decode(bytes);
      } on FormatException {
        throw const FormatException('File is not valid UTF-8');
      }
      payload = service.decode(raw);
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
          _ImportBackupDialog(payload: payload),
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
      await service.import(
        payload,
        categories: choice.categories,
        mode: choice.mode,
      );
      if (choice.categories.contains(BackupCategory.library)) {
        ref.invalidate(libraryProvider);
      }
      if (choice.categories.contains(BackupCategory.history)) {
        ref.invalidate(historyProvider);
      }
      if (choice.categories.contains(BackupCategory.extensions)) {
        ref.invalidate(installedExtensionsProvider);
        ref.invalidate(extensionReposProvider);
      }
      if (choice.categories.contains(BackupCategory.settings)) {
        await _reloadSettings();
      }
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

  Future<void> _reloadSettings() async {
    await Future.wait<void>([
      ref.read(themeSettingsProvider.notifier).reload(),
      ref.read(networkSettingsProvider.notifier).reload(),
      ref.read(textReaderSettingsProvider.notifier).reload(),
      ref.read(playerSettingsProvider.notifier).reload(),
      ref.read(imageReaderSettingsProvider.notifier).reload(),
      ref.read(discordSettingsProvider.notifier).reload(),
      ref.read(primaryTrackerProvider.notifier).reload(),
    ]);
  }

  IconData _iconFor(BackupCategory category) {
    return switch (category) {
      BackupCategory.library => Icons.collections_bookmark_outlined,
      BackupCategory.history => Icons.history_rounded,
      BackupCategory.settings => Icons.settings_outlined,
      BackupCategory.extensions => Icons.extension_outlined,
    };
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
          const SettingsSectionHeader(title: 'Export data'),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              SuhamaSpacing.sm,
              0,
              SuhamaSpacing.sm,
              SuhamaSpacing.md,
            ),
            child: Text(
              'Choose what to include in the backup file.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          SettingsGroup(
            children: [
              for (
                int index = 0;
                index < BackupCategory.values.length;
                index++
              ) ...[
                if (index > 0) const Divider(indent: 70, endIndent: 16),
                SettingsRow(
                  icon: _iconFor(BackupCategory.values[index]),
                  title: BackupCategory.values[index].title,
                  subtitle: BackupCategory.values[index].description,
                  trailing: Checkbox(
                    value: _selected.contains(BackupCategory.values[index]),
                    onChanged: _busy
                        ? null
                        : (_) => _toggle(BackupCategory.values[index]),
                  ),
                  onTap: _busy
                      ? null
                      : () => _toggle(BackupCategory.values[index]),
                ),
              ],
            ],
          ),
          const SizedBox(height: SuhamaSpacing.xl),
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
          const SizedBox(height: SuhamaSpacing.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: SuhamaSpacing.sm),
            child: Text(
              'Backups use a single JSON file. Importing lets you choose categories and whether to merge or replace existing data.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ImportChoice {
  const _ImportChoice({required this.categories, required this.mode});

  final Set<BackupCategory> categories;
  final BackupImportMode mode;
}

class _ImportBackupDialog extends StatefulWidget {
  const _ImportBackupDialog({required this.payload});

  final BackupPayload payload;

  @override
  State<_ImportBackupDialog> createState() => _ImportBackupDialogState();
}

class _ImportBackupDialogState extends State<_ImportBackupDialog> {
  late final List<BackupCategory> _categories;
  late final Set<BackupCategory> _selected;
  BackupImportMode _mode = BackupImportMode.merge;

  @override
  void initState() {
    super.initState();
    _categories = [
      for (final BackupCategory category in BackupCategory.values)
        if (widget.payload.presentCategories.contains(category)) category,
    ];
    _selected = {..._categories};
  }

  void _toggle(BackupCategory category) {
    setState(() {
      if (_selected.contains(category)) {
        _selected.remove(category);
      } else {
        _selected.add(category);
      }
    });
  }

  IconData _iconFor(BackupCategory category) {
    return switch (category) {
      BackupCategory.library => Icons.collections_bookmark_outlined,
      BackupCategory.history => Icons.history_rounded,
      BackupCategory.settings => Icons.settings_outlined,
      BackupCategory.extensions => Icons.extension_outlined,
    };
  }

  String _countFor(BackupCategory category) {
    final BackupPayload payload = widget.payload;
    String plural(int count, String singular, String pluralForm) =>
        '$count ${count == 1 ? singular : pluralForm}';
    return switch (category) {
      BackupCategory.library => plural(
        payload.library?.length ?? 0,
        'entry',
        'entries',
      ),
      BackupCategory.history => plural(
        payload.history?.length ?? 0,
        'entry',
        'entries',
      ),
      BackupCategory.settings => plural(
        payload.settings?.length ?? 0,
        'preference',
        'preferences',
      ),
      BackupCategory.extensions =>
        '${plural(payload.extensions?.installed.length ?? 0, 'extension', 'extensions')}, '
            '${plural(payload.extensions?.repositories.length ?? 0, 'repository', 'repositories')}',
    };
  }

  String get _modeDescription => switch (_mode) {
    BackupImportMode.merge => 'Keeps existing data, prefers newer entries on conflicts, and applies imported settings.',
    BackupImportMode.replace =>
      'Replaces existing data in the selected categories.',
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
              for (final BackupCategory category in _categories)
                _ImportOptionRow(
                  icon: _iconFor(category),
                  title: category.title,
                  subtitle: _countFor(category),
                  selected: _selected.contains(category),
                  onTap: () => _toggle(category),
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
              ? () => Navigator.of(context)
                    .pop(_ImportChoice(categories: {..._selected}, mode: _mode))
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
