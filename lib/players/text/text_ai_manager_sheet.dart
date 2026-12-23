import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/ai_job.dart';
import '../../ai/ai_settings.dart';
import '../../core/network.dart';
import '../../theme/suhama_tokens.dart';
import '../../widgets/state_views.dart';

Future<bool?> showTextAiManagerSheet(
  BuildContext context, {
  required AiTextJob? job,
  required VoidCallback onStart,
  required VoidCallback onOpenSettings,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => TextAiManagerSheet(
      job: job,
      onStart: onStart,
      onOpenSettings: onOpenSettings,
    ),
  );
}

class TextAiManagerSheet extends ConsumerWidget {
  const TextAiManagerSheet({
    super.key,
    required this.job,
    required this.onStart,
    required this.onOpenSettings,
  });

  final AiTextJob? job;
  final VoidCallback onStart;
  final VoidCallback onOpenSettings;

  Future<void> _changeConcurrency(
    BuildContext context,
    WidgetRef ref,
    AiTextJob job,
    int value,
  ) async {
    final AiSettings current = ref.read(aiSettingsProvider);
    final int nextValue = value.clamp(aiMaxConcurrencyMin, aiMaxConcurrencyMax);
    if (nextValue == current.maxConcurrency) {
      return;
    }
    final AiSettings next = current.copyWith(maxConcurrency: nextValue);
    job.setConcurrency(nextValue);
    try {
      await ref.read(aiSettingsProvider.notifier).update(next);
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Could not save AI settings: ${describeAppError(error)}',
            ),
          ),
        );
    }
  }

  Future<void> _confirmClearCache(BuildContext context) async {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Clear AI cache?'),
          content: const Text(
            'This removes the processed AI text and saved results for this chapter.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Clear'),
            ),
          ],
        );
      },
    );
    if (confirmed == true && context.mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _openUnitDetail(
    BuildContext context,
    AiTextJob job,
    int unitIndex,
  ) {
    return showDialog<void>(
      context: context,
      builder: (_) => _AiUnitDetailDialog(job: job, unitIndex: unitIndex),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AiSettings settings = ref.watch(aiSettingsProvider);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    final AiTextJob? activeJob = job;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Material(
        color: scheme.surfaceContainerLow,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'AI manager',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Flexible(
              child: activeJob == null
                  ? _NoJobBody(
                      settings: settings,
                      onStart: () {
                        Navigator.of(context).pop();
                        onStart();
                      },
                      onOpenSettings: () {
                        Navigator.of(context).pop();
                        onOpenSettings();
                      },
                    )
                  : ListenableBuilder(
                      listenable: activeJob,
                      builder: (BuildContext context, Widget? child) {
                        return _ManagerBody(
                          job: activeJob,
                          settings: settings,
                          onOpenUnit: (int index) =>
                              _openUnitDetail(context, activeJob, index),
                          onConcurrencyChanged: (int value) =>
                              _changeConcurrency(
                                context,
                                ref,
                                activeJob,
                                value,
                              ),
                          onClearCache: () => _confirmClearCache(context),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoJobBody extends StatelessWidget {
  const _NoJobBody({
    required this.settings,
    required this.onStart,
    required this.onOpenSettings,
  });

  final AiSettings settings;
  final VoidCallback onStart;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final String? configurationError = settings.configurationError;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        SuhamaSpacing.lg,
        SuhamaSpacing.md,
        SuhamaSpacing.lg,
        SuhamaSpacing.xxxl,
      ),
      child: configurationError != null
          ? EmptyStateView(
              icon: Icons.auto_awesome_outlined,
              title: 'AI is not ready',
              subtitle: configurationError,
              actionLabel: 'Open AI settings',
              onAction: onOpenSettings,
            )
          : EmptyStateView(
              icon: Icons.auto_awesome_outlined,
              title: 'No AI task',
              subtitle: 'Start AI text to process this chapter',
              actionLabel: 'Start AI text',
              onAction: onStart,
            ),
    );
  }
}

class _ManagerBody extends StatelessWidget {
  const _ManagerBody({
    required this.job,
    required this.settings,
    required this.onOpenUnit,
    required this.onConcurrencyChanged,
    required this.onClearCache,
  });

  final AiTextJob job;
  final AiSettings settings;
  final ValueChanged<int> onOpenUnit;
  final ValueChanged<int> onConcurrencyChanged;
  final VoidCallback onClearCache;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final bool running = job.phase == AiJobPhase.running;
    final bool done = job.phase == AiJobPhase.done;
    final bool error = job.phase == AiJobPhase.error;
    final double progress = job.totalCount == 0
        ? 0
        : job.completedCount / job.totalCount;
    final String? errorMessage = job.errorMessage;
    final int concurrency = settings.maxConcurrency.clamp(
      aiMaxConcurrencyMin,
      aiMaxConcurrencyMax,
    );

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(
        SuhamaSpacing.lg,
        SuhamaSpacing.md,
        SuhamaSpacing.lg,
        SuhamaSpacing.xxxl,
      ),
      children: [
        Material(
          color: scheme.surfaceContainer,
          borderRadius: SuhamaRadii.xl,
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(SuhamaSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        job.statusLabel,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      '${job.completedCount}/${job.totalCount}',
                      style: text.labelLarge?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: SuhamaSpacing.md),
                LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  borderRadius: SuhamaRadii.pill,
                ),
                if (errorMessage != null) ...[
                  const SizedBox(height: SuhamaSpacing.md),
                  Text(
                    errorMessage,
                    style: text.bodySmall?.copyWith(color: scheme.error),
                  ),
                ],
                const SizedBox(height: SuhamaSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Parallel requests',
                        style: text.bodyMedium?.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Fewer parallel requests',
                      onPressed: concurrency > aiMaxConcurrencyMin
                          ? () => onConcurrencyChanged(concurrency - 1)
                          : null,
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    Text(
                      '$concurrency',
                      style: text.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    IconButton(
                      tooltip: 'More parallel requests',
                      onPressed: concurrency < aiMaxConcurrencyMax
                          ? () => onConcurrencyChanged(concurrency + 1)
                          : null,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: SuhamaSpacing.md),
                Wrap(
                  spacing: SuhamaSpacing.sm,
                  runSpacing: SuhamaSpacing.sm,
                  children: [
                    if (running)
                      FilledButton.tonalIcon(
                        onPressed: job.stop,
                        icon: const Icon(Icons.stop_rounded),
                        label: const Text('Stop'),
                      )
                    else if (!done)
                      FilledButton.icon(
                        onPressed: job.start,
                        icon: Icon(
                          error
                              ? Icons.refresh_rounded
                              : Icons.play_arrow_rounded,
                        ),
                        label: Text(error ? 'Retry' : 'Resume'),
                      ),
                    OutlinedButton.icon(
                      onPressed: job.regenerateAll,
                      icon: const Icon(Icons.restart_alt_rounded),
                      label: const Text('Regenerate all'),
                    ),
                    TextButton.icon(
                      onPressed: onClearCache,
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Clear cache'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: SuhamaSpacing.lg),
        Padding(
          padding: const EdgeInsets.only(
            left: SuhamaSpacing.xs,
            bottom: SuhamaSpacing.sm,
          ),
          child: Text(
            'Units',
            style: text.labelLarge?.copyWith(color: scheme.primary),
          ),
        ),
        for (final AiTextUnit unit in job.units)
          Padding(
            padding: const EdgeInsets.only(bottom: SuhamaSpacing.sm),
            child: _AiUnitTile(
              job: job,
              unit: unit,
              onTap: () => onOpenUnit(unit.index),
            ),
          ),
      ],
    );
  }
}

class _AiUnitTile extends StatelessWidget {
  const _AiUnitTile({
    required this.job,
    required this.unit,
    required this.onTap,
  });

  final AiTextJob job;
  final AiTextUnit unit;
  final VoidCallback onTap;

  String _preview() {
    final String raw;
    if (unit.status == AiUnitStatus.running) {
      if (unit.partial.trim().isNotEmpty) {
        raw = unit.partial;
      } else if (unit.reasoning.trim().isNotEmpty) {
        raw = unit.reasoning;
      } else {
        raw = unit.sourceText;
      }
    } else {
      raw = unit.result.trim().isNotEmpty ? unit.result : unit.sourceText;
    }
    final String collapsed = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.length <= 140) {
      return collapsed;
    }
    return collapsed.substring(0, 140);
  }

  String _subtitle() {
    switch (unit.status) {
      case AiUnitStatus.pending:
        return 'Waiting';
      case AiUnitStatus.running:
        final String preview = _preview();
        if (unit.partial.trim().isNotEmpty) {
          return 'Streaming: $preview';
        }
        if (unit.reasoning.trim().isNotEmpty) {
          return 'Thinking: $preview';
        }
        return 'Generating';
      case AiUnitStatus.done:
        final String preview = _preview();
        return preview.isEmpty ? 'Done' : 'Done: $preview';
      case AiUnitStatus.stopped:
        return 'Stopped';
      case AiUnitStatus.error:
        return unit.error ?? 'Failed';
    }
  }

  Widget _statusIcon(ColorScheme scheme) {
    switch (unit.status) {
      case AiUnitStatus.pending:
        return Icon(
          Icons.radio_button_unchecked_rounded,
          size: SuhamaSizes.iconSmall,
          color: scheme.onSurfaceVariant,
        );
      case AiUnitStatus.running:
        return const SizedBox(
          width: SuhamaSizes.iconSmall,
          height: SuhamaSizes.iconSmall,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      case AiUnitStatus.done:
        return Icon(
          Icons.check_circle_rounded,
          size: SuhamaSizes.iconSmall,
          color: scheme.primary,
        );
      case AiUnitStatus.stopped:
        return Icon(
          Icons.stop_circle_outlined,
          size: SuhamaSizes.iconSmall,
          color: scheme.onSurfaceVariant,
        );
      case AiUnitStatus.error:
        return Icon(
          Icons.error_outline_rounded,
          size: SuhamaSizes.iconSmall,
          color: scheme.error,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final bool running = unit.status == AiUnitStatus.running;
    final bool canRegenerate = !running && unit.status != AiUnitStatus.pending;
    return Material(
      color: scheme.surfaceContainer,
      borderRadius: SuhamaRadii.lg,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: SuhamaSpacing.lg,
            vertical: SuhamaSpacing.md,
          ),
          child: Row(
            children: [
              SizedBox(
                width: SuhamaSizes.iconLarge,
                child: Center(child: _statusIcon(scheme)),
              ),
              const SizedBox(width: SuhamaSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      unit.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: SuhamaSpacing.xxs),
                    Text(
                      _subtitle(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(
                        color: unit.status == AiUnitStatus.error
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (running)
                IconButton(
                  tooltip: 'Stop unit',
                  onPressed: () => job.stopUnit(unit.index),
                  icon: const Icon(Icons.stop_circle_outlined),
                )
              else if (canRegenerate)
                IconButton(
                  tooltip: 'Regenerate',
                  onPressed: () => job.regenerateUnit(unit.index),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

class _AiUnitDetailDialog extends StatelessWidget {
  const _AiUnitDetailDialog({required this.job, required this.unitIndex});

  final AiTextJob job;
  final int unitIndex;

  String _statusLabel(AiTextUnit unit) {
    switch (unit.status) {
      case AiUnitStatus.pending:
        return 'Waiting';
      case AiUnitStatus.running:
        return 'Generating';
      case AiUnitStatus.done:
        return 'Done';
      case AiUnitStatus.stopped:
        return 'Stopped';
      case AiUnitStatus.error:
        return 'Failed';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: job,
      builder: (BuildContext context, Widget? child) {
        if (unitIndex < 0 || unitIndex >= job.units.length) {
          return AlertDialog(
            title: const Text('AI unit'),
            content: const Text('This unit is no longer available.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ],
          );
        }
        final AiTextUnit unit = job.units[unitIndex];
        final String partial = unit.partial.trim();
        final String result = unit.result.trim();
        final String reasoning = unit.reasoning.trim();
        final double maxHeight = MediaQuery.sizeOf(context).height * 0.55;

        return AlertDialog(
          title: Text(unit.label),
          content: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _DetailSection(
                    title: 'Status',
                    content: _statusLabel(unit),
                    isError: unit.status == AiUnitStatus.error,
                  ),
                  if (unit.error != null && unit.error!.trim().isNotEmpty)
                    _DetailSection(
                      title: 'Error',
                      content: unit.error!.trim(),
                      isError: true,
                    ),
                  if (reasoning.isNotEmpty)
                    _DetailSection(
                      title: unit.status == AiUnitStatus.running
                          ? 'Streaming reasoning'
                          : 'Reasoning',
                      content: reasoning,
                    ),
                  _DetailSection(
                    title: 'Prompt',
                    content: buildAiPrompt(job.settings, unit.sourceText),
                  ),
                  _DetailSection(
                    title: 'Source text',
                    content: unit.sourceText,
                  ),
                  if (unit.status == AiUnitStatus.running) ...[
                    _DetailSection(
                      title: 'Streaming response',
                      content: partial.isEmpty
                          ? 'Waiting for response'
                          : partial,
                    ),
                    if (result.isNotEmpty)
                      _DetailSection(
                        title: 'Previous response',
                        content: result,
                      ),
                  ] else
                    _DetailSection(
                      title: 'Response',
                      content: result.isEmpty ? 'No response' : result,
                    ),
                ],
              ),
            ),
          ),
          actions: [
            if (unit.status == AiUnitStatus.running)
              FilledButton.tonalIcon(
                onPressed: () => job.stopUnit(unitIndex),
                icon: const Icon(Icons.stop_circle_outlined),
                label: const Text('Stop unit'),
              )
            else if (unit.status != AiUnitStatus.pending)
              FilledButton.tonalIcon(
                onPressed: () => job.regenerateUnit(unitIndex),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Regenerate'),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({
    required this.title,
    required this.content,
    this.isError = false,
  });

  final String title;
  final String content;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: SuhamaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: text.labelLarge?.copyWith(
              color: isError ? scheme.error : scheme.primary,
            ),
          ),
          const SizedBox(height: SuhamaSpacing.xs),
          SelectableText(
            content,
            style: text.bodySmall?.copyWith(
              color: isError ? scheme.error : scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
