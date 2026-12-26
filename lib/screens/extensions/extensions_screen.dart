import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/enums.dart';
import '../../core/network.dart';
import '../../extensions/extension_models.dart';
import '../../extensions/extension_providers.dart';
import '../../extensions/extension_repo_models.dart';
import '../../extensions/extension_repo_providers.dart';
import '../../extensions/extension_service.dart';
import '../../extensions/mangayomi_translator.dart';
import '../../theme/suhama_scroll.dart';
import '../../theme/suhama_tokens.dart';
import '../../widgets/media_image.dart';
import '../../widgets/state_views.dart';
import '../../widgets/suhama_adaptive.dart';
import '../../widgets/suhama_search_field.dart';
import 'extension_repos_screen.dart';

Widget _extensionsFadeScaleTransition(
  Widget child,
  Animation<double> animation,
) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
      child: child,
    ),
  );
}

class ExtensionsScreen extends ConsumerStatefulWidget {
  const ExtensionsScreen({super.key});

  @override
  ConsumerState<ExtensionsScreen> createState() => _ExtensionsScreenState();
}

class _ExtensionsScreenState extends ConsumerState<ExtensionsScreen>
    with TickerProviderStateMixin {
  late final TabController _modeController;
  late final TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  int _modeIndex = 0;
  bool _importing = false;
  bool _importingMangayomi = false;
  bool _refreshingRepos = false;
  bool _updatingAll = false;
  String _searchQuery = '';
  final Map<MediaDomain, String?> _selectedLanguageByDomain = {};
  final Set<String> _busyEntryIds = {};

  bool get _isDownloadable => _modeIndex == 1;
  bool get _busy => _importing || _importingMangayomi;

  @override
  void initState() {
    super.initState();
    _modeController = TabController(length: 2, vsync: this);
    _modeController.addListener(_handleModeChanged);
    _tabController = TabController(
      length: MediaDomain.values.length,
      vsync: this,
    );
    Future.microtask(_refreshReposSilently);
  }

  @override
  void dispose() {
    _modeController.removeListener(_handleModeChanged);
    _modeController.dispose();
    _tabController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _handleModeChanged() {
    if (_modeController.index != _modeIndex && mounted) {
      setState(() {
        _modeIndex = _modeController.index;
      });
    }
  }

  Future<void> _refreshReposSilently() async {
    if (!mounted || _refreshingRepos) {
      return;
    }
    List<ExtensionRepoRecord> repos;
    try {
      repos = await ref.read(extensionReposProvider.future);
    } catch (_) {
      return;
    }
    if (repos.isEmpty || !mounted) {
      return;
    }
    setState(() {
      _refreshingRepos = true;
    });
    try {
      await ref.read(extensionReposProvider.notifier).refreshAll();
    } catch (_) {
    } finally {
      if (mounted) {
        setState(() {
          _refreshingRepos = false;
        });
      }
    }
  }

  Future<void> _refreshRepos() async {
    if (_refreshingRepos) {
      return;
    }
    setState(() {
      _refreshingRepos = true;
    });
    try {
      final int failures = await ref
          .read(extensionReposProvider.notifier)
          .refreshAll();
      if (!mounted) {
        return;
      }
      if (failures == 0) {
        _showSnackBar('Repositories refreshed');
      } else if (failures == 1) {
        _showSnackBar('Could not refresh 1 repository');
      } else {
        _showSnackBar('Could not refresh $failures repositories');
      }
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not refresh repositories: ${_reason(error)}');
      }
    } finally {
      if (mounted) {
        setState(() {
          _refreshingRepos = false;
        });
      }
    }
  }

  void _openReposScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ExtensionReposScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AsyncValue<List<ExtensionRecord>> installedAsync = ref.watch(
      installedExtensionsProvider,
    );
    final AsyncValue<List<ExtensionRepoRecord>> reposAsync = ref.watch(
      extensionReposProvider,
    );
    final List<ExtensionRepoEntry> downloadable = ref.watch(
      downloadableExtensionsProvider,
    );
    final Map<String, ExtensionRepoEntry> updates = ref.watch(
      availableExtensionUpdatesProvider,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Extensions'),
        actions: [
          AnimatedSwitcher(
            duration: SuhamaMotion.label,
            switchInCurve: SuhamaMotion.enter,
            switchOutCurve: SuhamaMotion.exit,
            transitionBuilder: _extensionsFadeScaleTransition,
            child: _isDownloadable
                ? Row(
                    key: const ValueKey<String>('downloadable-actions'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Refresh repositories',
                        onPressed:
                            _refreshingRepos ||
                                (reposAsync.value ?? const []).isEmpty
                            ? null
                            : _refreshRepos,
                        icon: AnimatedSwitcher(
                          duration: SuhamaMotion.label,
                          switchInCurve: SuhamaMotion.enter,
                          switchOutCurve: SuhamaMotion.exit,
                          transitionBuilder: _extensionsFadeScaleTransition,
                          child: _refreshingRepos
                              ? const SizedBox(
                                  key: ValueKey<String>('repos-refreshing'),
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : const Icon(
                                  Icons.refresh_rounded,
                                  key: ValueKey<String>('repos-idle'),
                                ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Manage repositories',
                        onPressed: _openReposScreen,
                        icon: const Icon(Icons.inventory_2_outlined),
                      ),
                    ],
                  )
                : Row(
                    key: const ValueKey<String>('installed-actions'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Import Mangayomi extension',
                        icon: AnimatedSwitcher(
                          duration: SuhamaMotion.label,
                          switchInCurve: SuhamaMotion.enter,
                          switchOutCurve: SuhamaMotion.exit,
                          transitionBuilder: _extensionsFadeScaleTransition,
                          child: _importingMangayomi
                              ? const SizedBox(
                                  key: ValueKey<String>('mangayomi-busy'),
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : const Icon(
                                  Icons.swap_horiz_rounded,
                                  key: ValueKey<String>('mangayomi-idle'),
                                ),
                        ),
                        onPressed: _busy ? null : _importMangayomiExtension,
                      ),
                      IconButton(
                        tooltip: 'Import extension',
                        icon: AnimatedSwitcher(
                          duration: SuhamaMotion.label,
                          switchInCurve: SuhamaMotion.enter,
                          switchOutCurve: SuhamaMotion.exit,
                          transitionBuilder: _extensionsFadeScaleTransition,
                          child: _importing
                              ? const SizedBox(
                                  key: ValueKey<String>('extension-busy'),
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : const Icon(
                                  Icons.add_rounded,
                                  key: ValueKey<String>('extension-idle'),
                                ),
                        ),
                        onPressed: _busy ? null : _importExtension,
                      ),
                    ],
                  ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(116),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              SuhamaSpacing.lg,
              SuhamaSpacing.xs,
              SuhamaSpacing.lg,
              SuhamaSpacing.md,
            ),
            child: Column(
              children: [
                _PillTabBar(
                  controller: _modeController,
                  scheme: scheme,
                  labels: const ['Installed', 'Downloadable'],
                ),
                const SizedBox(height: SuhamaSpacing.sm),
                _PillTabBar(
                  controller: _tabController,
                  scheme: scheme,
                  labels: [
                    for (final MediaDomain domain in MediaDomain.values)
                      domain.label,
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      body: SuhamaAdaptiveContent(
        maxWidth: SuhamaSizes.narrowContentMaxWidth,
        child: _isDownloadable
            ? _buildDownloadableBody(
                installedAsync: installedAsync,
                reposAsync: reposAsync,
                downloadable: downloadable,
              )
            : installedAsync.when(
                loading: () =>
                    const LoadingStateView(message: 'Loading extensions'),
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
                        updates: updates,
                        totalUpdatesCount: updates.length,
                        busyEntryIds: _busyEntryIds,
                        updatingAll: _updatingAll,
                        onImport: _importExtension,
                        onDelete: _confirmDelete,
                        onUpdate: _installOrUpdateEntry,
                        onUpdateAll: () => _updateAll(updates.values.toList()),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildDownloadableBody({
    required AsyncValue<List<ExtensionRecord>> installedAsync,
    required AsyncValue<List<ExtensionRepoRecord>> reposAsync,
    required List<ExtensionRepoEntry> downloadable,
  }) {
    if (reposAsync.isLoading && !reposAsync.hasValue) {
      return const LoadingStateView(message: 'Loading repositories');
    }
    if (reposAsync.hasError && !reposAsync.hasValue) {
      return ErrorStateView(
        title: 'Could not load repositories',
        message: describeAppError(reposAsync.error!),
        onRetry: () => ref.invalidate(extensionReposProvider),
      );
    }
    final List<ExtensionRepoRecord> repos = reposAsync.value ?? const [];
    if (repos.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: SuhamaSpacing.xxl),
        child: EmptyStateView(
          icon: Icons.inventory_2_outlined,
          title: 'No repositories added',
          subtitle: 'Add a repository to browse downloadable extensions',
          actionLabel: 'Manage repositories',
          onAction: _openReposScreen,
        ),
      );
    }

    final Map<String, ExtensionRecord> installedById = {
      for (final ExtensionRecord record in installedAsync.value ?? const [])
        record.metadata.id: record,
    };

    return TabBarView(
      controller: _tabController,
      children: [
        for (final MediaDomain domain in MediaDomain.values)
          _DownloadableDomainTab(
            domain: domain,
            entries: downloadable
                .where((ExtensionRepoEntry entry) => entry.domain == domain)
                .toList(),
            installedById: installedById,
            busyEntryIds: _busyEntryIds,
            searchController: _searchController,
            searchFocusNode: _searchFocusNode,
            searchQuery: _searchQuery,
            selectedLanguage: _selectedLanguageByDomain[domain],
            onSearchChanged: (String value) {
              setState(() {
                _searchQuery = value;
              });
            },
            onSearchClear: () {
              _searchController.clear();
              setState(() {
                _searchQuery = '';
              });
            },
            onLanguageChanged: (String? lang) {
              setState(() {
                _selectedLanguageByDomain[domain] = lang;
              });
            },
            onRefresh: _refreshRepos,
            onInstall: _installOrUpdateEntry,
          ),
      ],
    );
  }

  ExtensionRecord? _installedRecordFor(String id) {
    final List<ExtensionRecord> installed =
        ref.read(installedExtensionsProvider).value ?? const [];
    for (final ExtensionRecord record in installed) {
      if (record.metadata.id == id) return record;
    }
    return null;
  }

  Future<void> _installOrUpdateEntry(ExtensionRepoEntry entry) async {
    if (_busyEntryIds.contains(entry.id) || _updatingAll) {
      return;
    }
    setState(() {
      _busyEntryIds.add(entry.id);
    });
    try {
      MediaDomain? domain;
      if (entry.isMangayomi && entry.domain == MediaDomain.anime) {
        final ExtensionRecord? existing = _installedRecordFor(entry.id);
        if (existing != null &&
            (existing.metadata.domain == MediaDomain.anime ||
                existing.metadata.domain == MediaDomain.tv)) {
          domain = existing.metadata.domain;
        } else {
          final MediaDomain? picked = await _pickMangayomiDomain();
          if (picked == null || !mounted) {
            return;
          }
          domain = picked;
        }
      }
      final ExtensionImportResult result = await ref
          .read(extensionReposProvider.notifier)
          .installEntry(entry, domain: domain);
      if (!mounted) {
        return;
      }
      _showSnackBar(
        result.updated
            ? 'Updated ${result.record.metadata.title}'
            : 'Installed ${result.record.metadata.title}',
      );
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not install ${entry.title}: ${_reason(error)}');
      }
    } finally {
      if (mounted) {
        setState(() {
          _busyEntryIds.remove(entry.id);
        });
      }
    }
  }

  Future<void> _updateAll(List<ExtensionRepoEntry> entries) async {
    if (_updatingAll || entries.isEmpty) {
      return;
    }
    setState(() {
      _updatingAll = true;
      for (final ExtensionRepoEntry entry in entries) {
        _busyEntryIds.add(entry.id);
      }
    });
    int updated = 0;
    int failed = 0;
    final ExtensionReposNotifier notifier = ref.read(
      extensionReposProvider.notifier,
    );
    final List<ExtensionRecord> installed =
        ref.read(installedExtensionsProvider).value ?? const [];
    final Map<String, ExtensionRecord> installedById = {
      for (final ExtensionRecord record in installed)
        record.metadata.id: record,
    };
    try {
      for (final ExtensionRepoEntry entry in entries) {
        try {
          MediaDomain? domain;
          if (entry.isMangayomi && entry.domain == MediaDomain.anime) {
            final ExtensionRecord? existing = installedById[entry.id];
            if (existing != null &&
                (existing.metadata.domain == MediaDomain.anime ||
                    existing.metadata.domain == MediaDomain.tv)) {
              domain = existing.metadata.domain;
            }
          }
          await notifier.installEntry(entry, domain: domain);
          updated++;
        } catch (_) {
          failed++;
        } finally {
          if (mounted) {
            setState(() {
              _busyEntryIds.remove(entry.id);
            });
          }
        }
      }
      if (!mounted) {
        return;
      }
      if (failed == 0) {
        _showSnackBar(
          updated == 1 ? 'Updated 1 extension' : 'Updated $updated extensions',
        );
      } else {
        _showSnackBar('Updated $updated, failed $failed');
      }
    } finally {
      if (mounted) {
        setState(() {
          _updatingAll = false;
          _busyEntryIds.clear();
        });
      }
    }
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
      final MangayomiSourceCandidate selected =
          inspection.sources[selectedIndex];
      MediaDomain? domain;
      if (selected.domain == MediaDomain.anime) {
        final MediaDomain? picked = await _pickMangayomiDomain();
        if (picked == null || !mounted) {
          return;
        }
        domain = picked;
      }
      final ExtensionImportResult result = await notifier
          .importMangayomiExtension(
            fileName: file.name,
            bytes: bytes,
            sourceIndex: selectedIndex,
            inspection: inspection,
            domain: domain,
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

  Future<MediaDomain?> _pickMangayomiDomain() {
    const List<MediaDomain> options = [MediaDomain.anime, MediaDomain.tv];
    return showDialog<MediaDomain>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ThemeData theme = Theme.of(dialogContext);
        final ColorScheme scheme = theme.colorScheme;
        final TextTheme text = theme.textTheme;
        return AlertDialog(
          title: const Text('Choose extension type'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final MediaDomain domain in options) ...[
                if (domain != options.first)
                  const SizedBox(height: SuhamaSpacing.sm),
                Material(
                  color: scheme.surfaceContainerLow,
                  borderRadius: SuhamaRadii.lg,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.of(dialogContext).pop(domain),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: SuhamaSpacing.lg,
                        vertical: SuhamaSizes.rowVerticalPadding,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            domain == MediaDomain.anime
                                ? Icons.movie_filter_outlined
                                : Icons.tv_outlined,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: SuhamaSpacing.md),
                          Expanded(
                            child: Text(
                              domain.label,
                              style: text.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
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
                ),
              ],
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

class _PillTabBar extends StatelessWidget {
  const _PillTabBar({
    required this.controller,
    required this.scheme,
    required this.labels,
  });

  final TabController controller;
  final ColorScheme scheme;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.all(SuhamaSpacing.xs),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: SuhamaRadii.pill,
      ),
      child: TabBar(
        controller: controller,
        indicator: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: SuhamaRadii.pill,
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelColor: scheme.onSecondaryContainer,
        unselectedLabelColor: scheme.onSurfaceVariant,
        tabs: [for (final String label in labels) Tab(text: label)],
      ),
    );
  }
}

class _DomainExtensionsTab extends StatelessWidget {
  const _DomainExtensionsTab({
    required this.domain,
    required this.extensions,
    required this.updates,
    required this.totalUpdatesCount,
    required this.busyEntryIds,
    required this.updatingAll,
    required this.onImport,
    required this.onDelete,
    required this.onUpdate,
    required this.onUpdateAll,
  });

  final MediaDomain domain;
  final List<ExtensionRecord> extensions;
  final Map<String, ExtensionRepoEntry> updates;
  final int totalUpdatesCount;
  final Set<String> busyEntryIds;
  final bool updatingAll;
  final VoidCallback onImport;
  final ValueChanged<ExtensionRecord> onDelete;
  final ValueChanged<ExtensionRepoEntry> onUpdate;
  final VoidCallback onUpdateAll;

  @override
  Widget build(BuildContext context) {
    if (extensions.isEmpty) {
      final IconData icon = switch (domain) {
        MediaDomain.anime => Icons.movie_filter_outlined,
        MediaDomain.tv => Icons.tv_outlined,
        MediaDomain.manga => Icons.menu_book_outlined,
        MediaDomain.books => Icons.article_outlined,
      };
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: SuhamaSpacing.xxl),
        child: EmptyStateView(
          icon: icon,
          title: domain.emptyExtensionsMessage,
          subtitle: 'Import a JavaScript extension file to attach it here',
          actionLabel: 'Import extension',
          onAction: onImport,
        ),
      );
    }

    final bool showUpdateAll = totalUpdatesCount >= 2;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        SuhamaSpacing.lg,
        SuhamaSpacing.lg,
        SuhamaSpacing.lg,
        28,
      ),
      itemCount: extensions.length + (showUpdateAll ? 1 : 0),
      separatorBuilder: (BuildContext context, int index) =>
          const SizedBox(height: SuhamaSpacing.md),
      itemBuilder: (BuildContext context, int index) {
        if (showUpdateAll && index == 0) {
          return _UpdateAllBanner(
            count: totalUpdatesCount,
            updating: updatingAll,
            onUpdateAll: onUpdateAll,
          );
        }
        final ExtensionRecord record =
            extensions[showUpdateAll ? index - 1 : index];
        final ExtensionRepoEntry? update = updates[record.metadata.id];
        return _ExtensionCard(
          record: record,
          update: update,
          updating: update != null && busyEntryIds.contains(update.id),
          onUpdate: update == null ? null : () => onUpdate(update),
          onDelete: () => onDelete(record),
        );
      },
    );
  }
}

class _UpdateAllBanner extends StatelessWidget {
  const _UpdateAllBanner({
    required this.count,
    required this.updating,
    required this.onUpdateAll,
  });

  final int count;
  final bool updating;
  final VoidCallback onUpdateAll;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: SuhamaRadii.xl,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: SuhamaSpacing.lg,
          vertical: SuhamaSpacing.md,
        ),
        child: Row(
          children: [
            Icon(
              Icons.system_update_alt_rounded,
              color: scheme.primary,
              size: SuhamaSizes.icon,
            ),
            const SizedBox(width: SuhamaSpacing.md),
            Expanded(
              child: Text(
                '$count updates available',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: SuhamaSpacing.sm),
            FilledButton.tonal(
              onPressed: updating ? null : onUpdateAll,
              child: AnimatedSwitcher(
                duration: SuhamaMotion.label,
                switchInCurve: SuhamaMotion.enter,
                switchOutCurve: SuhamaMotion.exit,
                transitionBuilder: _extensionsFadeScaleTransition,
                child: updating
                    ? const SizedBox(
                        key: ValueKey<String>('update-all-busy'),
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text(
                        'Update all',
                        key: ValueKey<String>('update-all-idle'),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DownloadableDomainTab extends StatelessWidget {
  const _DownloadableDomainTab({
    required this.domain,
    required this.entries,
    required this.installedById,
    required this.busyEntryIds,
    required this.searchController,
    required this.searchFocusNode,
    required this.searchQuery,
    required this.selectedLanguage,
    required this.onSearchChanged,
    required this.onSearchClear,
    required this.onLanguageChanged,
    required this.onRefresh,
    required this.onInstall,
  });

  final MediaDomain domain;
  final List<ExtensionRepoEntry> entries;
  final Map<String, ExtensionRecord> installedById;
  final Set<String> busyEntryIds;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final String searchQuery;
  final String? selectedLanguage;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSearchClear;
  final ValueChanged<String?> onLanguageChanged;
  final Future<void> Function() onRefresh;
  final ValueChanged<ExtensionRepoEntry> onInstall;

  @override
  Widget build(BuildContext context) {
    final List<String> languages =
        entries
            .map((ExtensionRepoEntry entry) => entry.language.trim())
            .where((String lang) => lang.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final String? activeLanguage =
        selectedLanguage != null && languages.contains(selectedLanguage)
        ? selectedLanguage
        : null;
    final String needle = searchQuery.trim().toLowerCase();
    final List<ExtensionRepoEntry> filtered = entries.where((
      ExtensionRepoEntry entry,
    ) {
      if (activeLanguage != null && entry.language.trim() != activeLanguage) {
        return false;
      }
      if (needle.isEmpty) {
        return true;
      }
      return entry.title.toLowerCase().contains(needle) ||
          entry.id.toLowerCase().contains(needle) ||
          entry.description.toLowerCase().contains(needle) ||
          entry.language.toLowerCase().contains(needle);
    }).toList();

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: suhamaAlwaysScrollablePhysics(context),
        padding: const EdgeInsets.fromLTRB(
          SuhamaSpacing.lg,
          SuhamaSpacing.lg,
          SuhamaSpacing.lg,
          28,
        ),
        children: [
          SuhamaSearchField(
            controller: searchController,
            focusNode: searchFocusNode,
            hintText: 'Search extensions',
            onChanged: onSearchChanged,
            onSubmitted: onSearchChanged,
            onClear: onSearchClear,
          ),
          if (languages.isNotEmpty) ...[
            const SizedBox(height: SuhamaSpacing.md),
            SizedBox(
              height: 40,
              child: SuhamaHorizontalScroll(
                builder: (BuildContext context, ScrollController scroll) {
                  return ListView.separated(
                    controller: scroll,
                    scrollDirection: Axis.horizontal,
                    physics: suhamaScrollPhysics(context),
                    itemCount: languages.length + 1,
                    separatorBuilder: (BuildContext context, int index) =>
                        const SizedBox(width: SuhamaSpacing.sm),
                    itemBuilder: (BuildContext context, int index) {
                      if (index == 0) {
                        return ChoiceChip(
                          label: const Text('All'),
                          selected: activeLanguage == null,
                          chipAnimationStyle: SuhamaMotion.instant,
                          shape: const StadiumBorder(),
                          onSelected: (_) => onLanguageChanged(null),
                        );
                      }
                      final String language = languages[index - 1];
                      return ChoiceChip(
                        label: Text(language),
                        selected: activeLanguage == language,
                        chipAnimationStyle: SuhamaMotion.instant,
                        shape: const StadiumBorder(),
                        onSelected: (_) => onLanguageChanged(
                          activeLanguage == language ? null : language,
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: SuhamaSpacing.lg),
          if (entries.isEmpty)
            EmptyStateView(
              icon: _domainIcon(domain),
              title: domain.emptyExtensionsMessage,
              subtitle: 'No downloadable extensions for ${domain.label}',
            )
          else if (filtered.isEmpty)
            const EmptyStateView(
              icon: Icons.search_off_rounded,
              title: 'No matching extensions',
              subtitle: 'Try another search or language filter',
            )
          else
            for (int i = 0; i < filtered.length; i++) ...[
              if (i > 0) const SizedBox(height: SuhamaSpacing.md),
              _DownloadableExtensionCard(
                entry: filtered[i],
                installed: installedById[filtered[i].id],
                busy: busyEntryIds.contains(filtered[i].id),
                onInstall: () => onInstall(filtered[i]),
              ),
            ],
        ],
      ),
    );
  }

  IconData _domainIcon(MediaDomain domain) => switch (domain) {
    MediaDomain.anime => Icons.movie_filter_outlined,
    MediaDomain.tv => Icons.tv_outlined,
    MediaDomain.manga => Icons.menu_book_outlined,
    MediaDomain.books => Icons.article_outlined,
  };
}

class _ExtensionCard extends StatelessWidget {
  const _ExtensionCard({
    required this.record,
    required this.update,
    required this.updating,
    required this.onUpdate,
    required this.onDelete,
  });

  final ExtensionRecord record;
  final ExtensionRepoEntry? update;
  final bool updating;
  final VoidCallback? onUpdate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final ExtensionMetadata metadata = record.metadata;
    final String? description = metadata.description?.trim();
    final String? language = metadata.language?.trim();
    final bool isMangayomi = isMangayomiExtensionId(metadata.id);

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
                      if (isMangayomi)
                        const _ExtensionChip(
                          label: 'Mangayomi',
                          tertiary: true,
                        ),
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
            if (update != null) ...[
              FilledButton.tonal(
                onPressed: updating ? null : onUpdate,
                child: AnimatedSwitcher(
                  duration: SuhamaMotion.label,
                  switchInCurve: SuhamaMotion.enter,
                  switchOutCurve: SuhamaMotion.exit,
                  transitionBuilder: _extensionsFadeScaleTransition,
                  child: updating
                      ? const SizedBox(
                          key: ValueKey<String>('update-busy'),
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text(
                          'Update',
                          key: ValueKey<String>('update-idle'),
                        ),
                ),
              ),
              const SizedBox(width: SuhamaSpacing.xs),
            ],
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

class _DownloadableExtensionCard extends StatelessWidget {
  const _DownloadableExtensionCard({
    required this.entry,
    required this.installed,
    required this.busy,
    required this.onInstall,
  });

  final ExtensionRepoEntry entry;
  final ExtensionRecord? installed;
  final bool busy;
  final VoidCallback onInstall;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final String description = entry.description.trim();
    final String language = entry.language.trim();
    final bool supported = entry.apiVersion == 1;
    final bool hasUpdate =
        installed != null &&
        entry.versionCode > installed!.metadata.versionCode;
    final bool upToDate = installed != null && !hasUpdate;

    Widget action;
    if (busy) {
      action = const Padding(
        padding: EdgeInsets.symmetric(horizontal: SuhamaSpacing.md),
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      );
    } else if (!supported) {
      action = const OutlinedButton(
        onPressed: null,
        child: Text('Unsupported'),
      );
    } else if (hasUpdate) {
      action = FilledButton.tonal(
        onPressed: onInstall,
        child: const Text('Update'),
      );
    } else if (upToDate) {
      action = const OutlinedButton(onPressed: null, child: Text('Installed'));
    } else {
      action = FilledButton.tonal(
        onPressed: onInstall,
        child: const Text('Install'),
      );
    }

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
                url: entry.iconUrl.isEmpty ? null : entry.iconUrl,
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
                    entry.title,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: SuhamaSpacing.xs),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _ExtensionChip(label: 'Version ${entry.version}'),
                      if (entry.isMangayomi)
                        const _ExtensionChip(
                          label: 'Mangayomi',
                          tertiary: true,
                        ),
                      if (language.isNotEmpty)
                        _ExtensionChip(label: 'Language: $language'),
                      if (entry.nsfw)
                        const _ExtensionChip(label: 'NSFW', emphasized: true),
                      if (!supported)
                        _ExtensionChip(
                          label: 'API ${entry.apiVersion}',
                          emphasized: true,
                        ),
                    ],
                  ),
                  if (description.isNotEmpty) ...[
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
            const SizedBox(width: SuhamaSpacing.sm),
            AnimatedSwitcher(
              duration: SuhamaMotion.label,
              switchInCurve: SuhamaMotion.enter,
              switchOutCurve: SuhamaMotion.exit,
              transitionBuilder: _extensionsFadeScaleTransition,
              child: KeyedSubtree(
                key: ValueKey<String>(
                  busy
                      ? 'busy'
                      : !supported
                      ? 'unsupported'
                      : hasUpdate
                      ? 'update'
                      : upToDate
                      ? 'installed'
                      : 'install',
                ),
                child: action,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExtensionChip extends StatelessWidget {
  const _ExtensionChip({
    required this.label,
    this.emphasized = false,
    this.tertiary = false,
  });

  final String label;
  final bool emphasized;
  final bool tertiary;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color background = emphasized
        ? scheme.errorContainer
        : tertiary
        ? scheme.tertiaryContainer
        : scheme.secondaryContainer;
    final Color foreground = emphasized
        ? scheme.onErrorContainer
        : tertiary
        ? scheme.onTertiaryContainer
        : scheme.onSecondaryContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: SuhamaRadii.pill,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: foreground, fontWeight: FontWeight.w600),
      ),
    );
  }
}
