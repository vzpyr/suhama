import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/network.dart';
import '../../extensions/extension_models.dart';
import '../../extensions/extension_repo_models.dart';
import '../../extensions/extension_repo_providers.dart';
import '../../theme/suhama_tokens.dart';
import '../../widgets/state_views.dart';
import '../../widgets/suhama_adaptive.dart';
import '../settings/settings_widgets.dart';

Widget _reposFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
      child: child,
    ),
  );
}

class ExtensionReposScreen extends ConsumerStatefulWidget {
  const ExtensionReposScreen({super.key});

  @override
  ConsumerState<ExtensionReposScreen> createState() =>
      _ExtensionReposScreenState();
}

class _ExtensionReposScreenState extends ConsumerState<ExtensionReposScreen> {
  bool _refreshingAll = false;
  final Set<String> _refreshingUrls = {};

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<ExtensionRepoRecord>> reposAsync = ref.watch(
      extensionReposProvider,
    );
    final List<ExtensionRepoRecord> repos = reposAsync.value ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Repositories'),
        actions: [
          IconButton(
            tooltip: 'Refresh repositories',
            onPressed: repos.isEmpty || _refreshingAll ? null : _refreshAll,
            icon: AnimatedSwitcher(
              duration: SuhamaMotion.label,
              switchInCurve: SuhamaMotion.enter,
              switchOutCurve: SuhamaMotion.exit,
              transitionBuilder: _reposFadeScaleTransition,
              child: _refreshingAll
                  ? const SizedBox(
                      key: ValueKey<String>('repos-all-busy'),
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : const Icon(
                      Icons.refresh_rounded,
                      key: ValueKey<String>('repos-all-idle'),
                    ),
            ),
          ),
          IconButton(
            tooltip: 'Add repository',
            onPressed: _showAddDialog,
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: SuhamaSpacing.xs),
        ],
      ),
      body: SuhamaAdaptiveContent(
        maxWidth: SuhamaSizes.narrowContentMaxWidth,
        child: reposAsync.when(
          loading: () =>
              const LoadingStateView(message: 'Loading repositories'),
          error: (Object error, StackTrace stackTrace) => ErrorStateView(
            title: 'Could not load repositories',
            message: describeAppError(error),
            onRetry: () => ref.invalidate(extensionReposProvider),
          ),
          data: (List<ExtensionRepoRecord> items) {
            if (items.isEmpty) {
              return EmptyStateView(
                icon: Icons.inventory_2_outlined,
                title: 'Repositories appear here',
                subtitle: 'Add a raw JSON repository URL to browse downloadable extensions',
                actionLabel: 'Add repository',
                onAction: _showAddDialog,
              );
            }
            return RefreshIndicator(
              onRefresh: _refreshAll,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  SuhamaSpacing.lg,
                  SuhamaSpacing.md,
                  SuhamaSpacing.lg,
                  SuhamaSpacing.xxxl,
                ),
                children: [
                  SettingsGroup(
                    children: [
                      for (int i = 0; i < items.length; i++) ...[
                        if (i > 0) const Divider(indent: 70, endIndent: 16),
                        _RepoRow(
                          repo: items[i],
                          refreshing:
                              _refreshingAll ||
                              _refreshingUrls.contains(items[i].url),
                          onRefresh: () => _refreshOne(items[i]),
                          onRemove: () => _confirmRemove(items[i]),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _refreshAll() async {
    if (_refreshingAll) {
      return;
    }
    setState(() {
      _refreshingAll = true;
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
          _refreshingAll = false;
        });
      }
    }
  }

  Future<void> _refreshOne(ExtensionRepoRecord repo) async {
    if (_refreshingAll || _refreshingUrls.contains(repo.url)) {
      return;
    }
    setState(() {
      _refreshingUrls.add(repo.url);
    });
    try {
      await ref
          .read(extensionReposProvider.notifier)
          .refreshRepository(repo.url);
      if (mounted) {
        _showSnackBar('Repository refreshed');
      }
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not refresh repository: ${_reason(error)}');
      }
    } finally {
      if (mounted) {
        setState(() {
          _refreshingUrls.remove(repo.url);
        });
      }
    }
  }

  Future<void> _showAddDialog() async {
    final ExtensionRepoRecord? added = await showDialog<ExtensionRepoRecord>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => _AddRepoDialog(
        onAdd: (String url) =>
            ref.read(extensionReposProvider.notifier).addRepository(url),
      ),
    );
    if (added != null && mounted) {
      _showSnackBar('Added ${added.name}');
    }
  }

  Future<void> _confirmRemove(ExtensionRepoRecord repo) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Remove repository?'),
          content: Text(
            'This will remove ${repo.name} from your repositories. Installed extensions remain on your device.',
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
              child: const Text('Remove'),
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
          .read(extensionReposProvider.notifier)
          .removeRepository(repo.url);
      if (mounted) {
        _showSnackBar('Repository removed');
      }
    } catch (error) {
      if (mounted) {
        _showSnackBar('Could not remove repository: ${_reason(error)}');
      }
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _reason(Object error) {
    return cleanExtensionError(error).replaceFirst(RegExp(r'\.+$'), '');
  }
}

class _RepoRow extends StatelessWidget {
  const _RepoRow({
    required this.repo,
    required this.refreshing,
    required this.onRefresh,
    required this.onRemove,
  });

  final ExtensionRepoRecord repo;
  final bool refreshing;
  final VoidCallback onRefresh;
  final VoidCallback onRemove;

  String _metaLine() {
    final int count = repo.entries.length;
    final String countLabel = count == 1 ? '1 extension' : '$count extensions';
    final DateTime? fetched = repo.lastFetchedAt?.toLocal();
    if (fetched == null) {
      return countLabel;
    }
    final String time =
        '${fetched.hour.toString().padLeft(2, '0')}:${fetched.minute.toString().padLeft(2, '0')}';
    return '$countLabel · ${AppFormatters.date(fetched)}, $time';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final String? error = repo.lastError?.trim();

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SuhamaSpacing.lg,
        vertical: SuhamaSizes.rowVerticalPadding,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SettingsIconBadge(
            icon: Icons.inventory_2_outlined,
            background: scheme.surfaceContainerHigh,
            foreground: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: SuhamaSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: SuhamaSpacing.sm,
                  runSpacing: SuhamaSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      repo.name,
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (repo.isMangayomi)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: SuhamaSpacing.sm,
                          vertical: SuhamaSpacing.xxs,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.tertiaryContainer,
                          borderRadius: SuhamaRadii.pill,
                        ),
                        child: Text(
                          'Mangayomi',
                          style: text.labelSmall?.copyWith(
                            color: scheme.onTertiaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: SuhamaSpacing.xxs),
                Text(
                  _metaLine(),
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: SuhamaSpacing.xxs),
                Text(
                  repo.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                AnimatedSize(
                  duration: SuhamaMotion.medium,
                  curve: SuhamaMotion.enter,
                  alignment: Alignment.topLeft,
                  child: AnimatedSwitcher(
                    duration: SuhamaMotion.fast,
                    switchInCurve: SuhamaMotion.enter,
                    switchOutCurve: SuhamaMotion.exit,
                    child: error != null && error.isNotEmpty
                        ? Padding(
                            key: ValueKey<String>('repo-error-$error'),
                            padding: const EdgeInsets.only(
                              top: SuhamaSpacing.xs,
                            ),
                            child: Text(
                              'Could not refresh: $error',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall?.copyWith(
                                color: scheme.error,
                              ),
                            ),
                          )
                        : const SizedBox.shrink(
                            key: ValueKey<String>('repo-error-hidden'),
                          ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: SuhamaSpacing.xs),
          IconButton(
            tooltip: 'Refresh repository',
            onPressed: refreshing ? null : onRefresh,
            icon: AnimatedSwitcher(
              duration: SuhamaMotion.label,
              switchInCurve: SuhamaMotion.enter,
              switchOutCurve: SuhamaMotion.exit,
              transitionBuilder: _reposFadeScaleTransition,
              child: refreshing
                  ? const SizedBox(
                      key: ValueKey<String>('repo-busy'),
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(
                      Icons.refresh_rounded,
                      key: ValueKey<String>('repo-idle'),
                    ),
            ),
          ),
          IconButton(
            tooltip: 'Remove repository',
            onPressed: onRemove,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    );
  }
}

class _AddRepoDialog extends StatefulWidget {
  const _AddRepoDialog({required this.onAdd});

  final Future<ExtensionRepoRecord> Function(String url) onAdd;

  @override
  State<_AddRepoDialog> createState() => _AddRepoDialogState();
}

class _AddRepoDialogState extends State<_AddRepoDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) {
      return;
    }
    final String raw = _controller.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _error = 'Enter a repository URL';
      });
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final ExtensionRepoRecord added = await widget.onAdd(raw);
      if (mounted) {
        Navigator.of(context).pop(added);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = cleanExtensionError(error).replaceFirst(RegExp(r'\.+$'), '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add repository'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        enabled: !_submitting,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: 'Repository URL',
          hintText:
              'https://raw.githubusercontent.com/user/repo/main/index.json',
          errorText: _error,
          border: const OutlineInputBorder(borderRadius: SuhamaRadii.md),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: AnimatedSwitcher(
            duration: SuhamaMotion.label,
            switchInCurve: SuhamaMotion.enter,
            switchOutCurve: SuhamaMotion.exit,
            transitionBuilder: _reposFadeScaleTransition,
            child: _submitting
                ? const SizedBox(
                    key: ValueKey<String>('repo-submitting'),
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Add', key: ValueKey<String>('repo-idle-add')),
          ),
        ),
      ],
    );
  }
}
