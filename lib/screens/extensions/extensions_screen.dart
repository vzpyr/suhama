import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/enums.dart';
import '../../core/network.dart';
import '../../extensions/extension_models.dart';
import '../../extensions/extension_providers.dart';
import '../../extensions/extension_service.dart';
import '../../extensions/mangayomi_translator.dart';
import '../../widgets/media_image.dart';
import '../../widgets/state_views.dart';
import '../../theme/suhama_tokens.dart';

class ExtensionsScreen extends ConsumerStatefulWidget {
  const ExtensionsScreen({super.key});

  @override
  ConsumerState<ExtensionsScreen> createState() => _ExtensionsScreenState();
}

class _ExtensionsScreenState extends ConsumerState<ExtensionsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  bool _importing = false;
  bool _importingMangayomi = false;

  bool get _busy => _importing || _importingMangayomi;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: MediaDomain.values.length,
      vsync: this,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AsyncValue<List<ExtensionRecord>> installedAsync = ref.watch(
      installedExtensionsProvider,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Extensions'),
        actions: [
          IconButton(
            tooltip: 'Import Mangayomi extension',
            icon: _importingMangayomi
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : const Icon(Icons.swap_horiz_rounded),
            onPressed: _busy ? null : _importMangayomiExtension,
          ),
          IconButton(
            tooltip: 'Import extension',
            icon: _importing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : const Icon(Icons.add_rounded),
            onPressed: _busy ? null : _importExtension,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(62),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Container(
              height: 46,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: SuhamaRadii.pill,
              ),
              child: TabBar(
                controller: _tabController,
                indicator: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: SuhamaRadii.pill,
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: scheme.onSecondaryContainer,
                unselectedLabelColor: scheme.onSurfaceVariant,
                tabs: [
                  for (final MediaDomain domain in MediaDomain.values)
                    Tab(text: domain.label),
                ],
              ),
            ),
          ),
        ),
      ),
      body: installedAsync.when(
        loading: () => const LoadingStateView(message: 'Loading extensions'),
        error: (Object error, StackTrace stackTrace) => ErrorStateView(
          title: 'Could not load extensions',
          message: describeAppError(error),
          onRetry: () => ref.invalidate(installedExtensionsProvider),
        ),
        data: (List<ExtensionRecord> extensions) => TabBarView(
          controller: _tabController,
          children: [
            for (final MediaDomain domain in MediaDomain.values)
              _DomainExtensionsTab(
                domain: domain,
                extensions: extensions
                    .where(
                      (ExtensionRecord record) =>
                          record.metadata.domain == domain,
                    )
                    .toList(),
                onImport: _importExtension,
                onDelete: _confirmDelete,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _importExtension() async {
    if (_busy) {
      return;
    }
    PlatformFile? file;
    try {
      file = await FilePicker.pickFile(
        dialogTitle: 'Select extension file',
        type: FileType.custom,
        allowedExtensions: const ['js'],
      );
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not import extension: ${_reason(error)}');
      }
      return;
    }
    if (file == null || !mounted) {
      return;
    }
    setState(() {
      _importing = true;
    });
    try {
      final Uint8List bytes = await file.readAsBytes();
      final ExtensionImportResult result = await ref
          .read(installedExtensionsProvider.notifier)
          .importExtension(fileName: file.name, bytes: bytes);
      if (!mounted) {
        return;
      }
      _tabController.animateTo(result.record.metadata.domain.index);
      _showSnackBar(
        result.updated ? 'Extension updated' : 'Extension imported',
      );
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not import extension: ${_reason(error)}');
      }
    } finally {
      if (mounted) {
        setState(() {
          _importing = false;
        });
      }
    }
  }

  Future<void> _importMangayomiExtension() async {
    if (_busy) {
      return;
    }
    PlatformFile? file;
    try {
      file = await FilePicker.pickFile(
        dialogTitle: 'Select Mangayomi extension file',
        type: FileType.custom,
        allowedExtensions: const ['js'],
      );
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not import extension: ${_reason(error)}');
      }
      return;
    }
    if (file == null || !mounted) {
      return;
    }
    setState(() {
      _importingMangayomi = true;
    });
    try {
      final Uint8List bytes = await file.readAsBytes();
      final InstalledExtensionsNotifier notifier = ref.read(
        installedExtensionsProvider.notifier,
      );
      final MangayomiInspectionResult inspection = await notifier
          .inspectMangayomi(fileName: file.name, bytes: bytes);
      if (!mounted) {
        return;
      }
      if (inspection.unsupportedApis.isNotEmpty) {
        throw ExtensionException(
          'unsupported Mangayomi API: ${inspection.unsupportedApis.join(', ')}',
        );
      }
      int selectedIndex = 0;
      if (inspection.sources.length > 1) {
        final int? picked = await _pickMangayomiSource(inspection.sources);
        if (picked == null || !mounted) {
          return;
        }
        selectedIndex = picked;
      }
      final ExtensionImportResult result = await notifier
          .importMangayomiExtension(
            fileName: file.name,
            bytes: bytes,
            sourceIndex: selectedIndex,
            inspection: inspection,
          );
      if (!mounted) {
        return;
      }
      _tabController.animateTo(result.record.metadata.domain.index);
      _showSnackBar(
        result.updated
            ? 'Extension translated and updated'
            : 'Extension translated and imported',
      );
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not import extension: ${_reason(error)}');
      }
    } finally {
      if (mounted) {
        setState(() {
          _importingMangayomi = false;
        });
      }
    }
  }

  Future<int?> _pickMangayomiSource(List<MangayomiSourceCandidate> sources) {
    return showDialog<int>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ThemeData theme = Theme.of(dialogContext);
        final ColorScheme scheme = theme.colorScheme;
        final TextTheme text = theme.textTheme;
        return AlertDialog(
          title: const Text('Choose source'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: sources.length,
              separatorBuilder: (BuildContext context, int index) =>
                  const SizedBox(height: SuhamaSpacing.sm),
              itemBuilder: (BuildContext context, int index) {
                final MangayomiSourceCandidate candidate = sources[index];
                final List<String> details = [
                  candidate.domain.label,
                  if (candidate.language != null) candidate.language!,
                  'Version ${candidate.version}',
                ];
                return Material(
                  color: scheme.surfaceContainerLow,
                  borderRadius: SuhamaRadii.lg,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.of(dialogContext).pop(index),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: SuhamaSpacing.lg,
                        vertical: SuhamaSizes.rowVerticalPadding,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  candidate.title,
                                  style: text.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: SuhamaSpacing.xxs),
                                Text(
                                  details.join(' · '),
                                  style: text.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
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
  }

  Future<void> _confirmDelete(ExtensionRecord record) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Delete extension?'),
          content: Text(
            'This will remove ${record.metadata.title} and its stored cookies. This action cannot be undone.',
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
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) {
      return;
    }
    try {
      await ref
          .read(installedExtensionsProvider.notifier)
          .deleteExtension(record);
      if (mounted) {
        _showSnackBar('Extension deleted');
      }
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not delete extension: ${_reason(error)}');
      }
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _reason(Object error) {
    final String message = cleanExtensionError(error);
    return message.replaceFirst(RegExp(r'\.+$'), '');
  }
}

class _DomainExtensionsTab extends StatelessWidget {
  const _DomainExtensionsTab({
    required this.domain,
    required this.extensions,
    required this.onImport,
    required this.onDelete,
  });

  final MediaDomain domain;
  final List<ExtensionRecord> extensions;
  final VoidCallback onImport;
  final ValueChanged<ExtensionRecord> onDelete;

  @override
  Widget build(BuildContext context) {
    if (extensions.isEmpty) {
      final IconData icon = switch (domain) {
        MediaDomain.anime => Icons.movie_filter_outlined,
        MediaDomain.tv => Icons.tv_outlined,
        MediaDomain.manga => Icons.menu_book_outlined,
        MediaDomain.novels => Icons.article_outlined,
      };
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: EmptyStateView(
          icon: icon,
          title: domain.emptyExtensionsMessage,
          subtitle: 'Import a JavaScript extension file to attach it here',
          actionLabel: 'Import extension',
          onAction: onImport,
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      itemCount: extensions.length,
      separatorBuilder: (BuildContext context, int index) =>
          const SizedBox(height: 12),
      itemBuilder: (BuildContext context, int index) {
        final ExtensionRecord record = extensions[index];
        return _ExtensionCard(record: record, onDelete: () => onDelete(record));
      },
    );
  }
}

class _ExtensionCard extends StatelessWidget {
  const _ExtensionCard({required this.record, required this.onDelete});

  final ExtensionRecord record;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final ExtensionMetadata metadata = record.metadata;
    final String? description = metadata.description?.trim();
    final String? language = metadata.language?.trim();

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: SuhamaRadii.xl,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 54,
              height: 54,
              child: MediaImage(
                url: metadata.iconUrl,
                width: 54,
                height: 54,
                memCacheWidth: 162,
                borderRadius: SuhamaRadii.md,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    metadata.title,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: SuhamaSpacing.xs),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _ExtensionChip(label: 'Version ${metadata.version}'),
                      if (language != null && language.isNotEmpty)
                        _ExtensionChip(label: 'Language: $language'),
                      if (metadata.nsfw)
                        const _ExtensionChip(label: 'NSFW', emphasized: true),
                    ],
                  ),
                  if (description != null && description.isNotEmpty) ...[
                    const SizedBox(height: SuhamaSpacing.sm),
                    Text(
                      description,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: SuhamaSpacing.xs),
            IconButton(
              tooltip: 'Delete extension',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExtensionChip extends StatelessWidget {
  const _ExtensionChip({required this.label, this.emphasized = false});

  final String label;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: emphasized ? scheme.errorContainer : scheme.secondaryContainer,
        borderRadius: SuhamaRadii.pill,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: emphasized
              ? scheme.onErrorContainer
              : scheme.onSecondaryContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
