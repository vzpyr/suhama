import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/enums.dart';
import '../core/formatters.dart';
import '../core/models.dart';
import '../core/network.dart';
import '../screens/settings/trackers_screen.dart';
import '../theme/suhama_tokens.dart';
import '../widgets/expressive_loader.dart';
import 'simkl_episode_grid_sheet.dart';
import 'yamtrack_tracker_client.dart';
import 'yamtrack_tracker_models.dart';
import 'yamtrack_tracker_providers.dart';

Widget _yamtrackEntryFadeScaleTransition(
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

Future<void> showYamtrackEntrySheet(
  BuildContext context, {
  required MediaSummary summary,
  MediaDetail? detail,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) {
      final Size size = MediaQuery.sizeOf(sheetContext);
      final double keyboardInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
      final double maxHeight = (size.height - keyboardInset) * 0.92;
      return Padding(
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: YamtrackEntrySheet(summary: summary, detail: detail),
        ),
      );
    },
  );
}

class YamtrackEntrySheet extends ConsumerWidget {
  const YamtrackEntrySheet({super.key, required this.summary, this.detail});

  final MediaSummary summary;
  final MediaDetail? detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final YamtrackTarget? target = resolveYamtrackTarget(
      summary,
      detail: detail,
    );
    if (target == null) {
      return _YamtrackSheetMessage(
        title: 'Track on Yamtrack',
        subtitle: summary.title,
        message: 'Could not match this title on Yamtrack: missing TMDB ID',
      );
    }

    final AsyncValue<YamtrackAuthState> authAsync = ref.watch(
      yamtrackAuthProvider,
    );
    if (authAsync.isLoading && !authAsync.hasValue) {
      return const _YamtrackSheetLoading();
    }
    final YamtrackAuthState auth =
        authAsync.value ?? YamtrackAuthState.loggedOut;
    if (!auth.isLoggedIn || auth.credentials == null) {
      return _YamtrackLoggedOutSheet(
        title: summary.title,
        message: auth.errorMessage != null
            ? 'Your Yamtrack session expired or was revoked. Log in again in settings.'
            : 'Log in to Yamtrack in settings to track this title.',
      );
    }

    final AsyncValue<YamtrackMediaEntry?> entryAsync = ref.watch(
      yamtrackEntryProvider(target),
    );
    return entryAsync.when(
      loading: () => const _YamtrackSheetLoading(),
      error: (Object error, _) {
        if (error is YamtrackAuthException) {
          return _YamtrackLoggedOutSheet(
            title: summary.title,
            message: 'Your Yamtrack session expired or was revoked. Log in again in settings.',
          );
        }
        return _YamtrackSheetMessage(
          title: 'Track on Yamtrack',
          subtitle: summary.title,
          message: 'Could not load Yamtrack entry: ${describeAppError(error)}',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(yamtrackCollectionProvider),
        );
      },
      data: (YamtrackMediaEntry? existing) {
        final AsyncValue<Map<int, Set<int>>>? watchedAsync =
            target.isTv && existing != null
            ? ref.watch(yamtrackWatchedEpisodesProvider(target.mediaId))
            : null;
        return _YamtrackEntryForm(
          summary: summary,
          detail: detail,
          target: target,
          credentials: auth.credentials!,
          existing: existing,
          initialWatchedEpisodes: watchedAsync?.value ?? const {},
          watchedLoading:
              watchedAsync != null &&
              watchedAsync.isLoading &&
              !watchedAsync.hasValue,
        );
      },
    );
  }
}

class _YamtrackEntryForm extends ConsumerStatefulWidget {
  const _YamtrackEntryForm({
    required this.summary,
    required this.detail,
    required this.target,
    required this.credentials,
    required this.existing,
    required this.initialWatchedEpisodes,
    required this.watchedLoading,
  });

  final MediaSummary summary;
  final MediaDetail? detail;
  final YamtrackTarget target;
  final YamtrackCredentials credentials;
  final YamtrackMediaEntry? existing;
  final Map<int, Set<int>> initialWatchedEpisodes;
  final bool watchedLoading;

  @override
  ConsumerState<_YamtrackEntryForm> createState() => _YamtrackEntryFormState();
}

class _YamtrackEntryFormState extends ConsumerState<_YamtrackEntryForm> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late YamtrackListStatus _status;
  late final TextEditingController _scoreController;
  late final TextEditingController _progressController;
  late final TextEditingController _notesController;
  late DateTime? _startDate;
  late DateTime? _endDate;
  late Map<int, Set<int>> _watchedEpisodes;
  bool _watchedEdited = false;
  bool _busy = false;
  String? _actionError;

  int? get _maxProgress =>
      widget.existing?.maxProgress ??
      widget.detail?.episodeCount ??
      widget.detail?.chapterCount ??
      widget.summary.unitCount;

  int get _watchedCount {
    int total = 0;
    for (final Set<int> eps in _watchedEpisodes.values) {
      total += eps.length;
    }
    return total;
  }

  @override
  void initState() {
    super.initState();
    final YamtrackMediaEntry? entry = widget.existing;
    _status = entry?.status ?? YamtrackListStatus.planning;
    final double? existingScore = entry?.score;
    _scoreController = TextEditingController(
      text: existingScore != null && existingScore > 0
          ? _formatScore(existingScore)
          : '',
    );
    _watchedEpisodes = _cloneWatched(widget.initialWatchedEpisodes);
    final int initialProgress = widget.target.isTv
        ? _watchedCount
        : (entry?.progress ?? 0);
    _progressController = TextEditingController(
      text: initialProgress.toString(),
    );
    _startDate = entry?.startDate;
    _endDate = entry?.endDate;
    _notesController = TextEditingController(text: entry?.notes ?? '');
  }

  @override
  void didUpdateWidget(covariant _YamtrackEntryForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.target.isTv &&
        !_watchedEdited &&
        oldWidget.initialWatchedEpisodes != widget.initialWatchedEpisodes) {
      _watchedEpisodes = _cloneWatched(widget.initialWatchedEpisodes);
      _progressController.text = _watchedCount.toString();
    }
  }

  @override
  void dispose() {
    _scoreController.dispose();
    _progressController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String _formatScore(double score) {
    if (score == score.roundToDouble()) {
      return score.toInt().toString();
    }
    return score.toStringAsFixed(1);
  }

  Map<int, Set<int>> _cloneWatched(Map<int, Set<int>> source) {
    return {
      for (final MapEntry<int, Set<int>> entry in source.entries)
        entry.key: Set<int>.of(entry.value),
    };
  }

  List<({int season, int episode})> _orderedEpisodes() {
    final List<EpisodeInfo> episodes = widget.detail?.episodes ?? const [];
    final List<({int season, int episode})> result = [
      for (final EpisodeInfo ep in episodes)
        (season: ep.season ?? 1, episode: ep.number),
    ];
    result.sort((a, b) {
      final int seasonCompare = a.season.compareTo(b.season);
      if (seasonCompare != 0) {
        return seasonCompare;
      }
      return a.episode.compareTo(b.episode);
    });
    return result;
  }

  void _applyCounterToEpisodes(String raw) {
    final int? count = int.tryParse(raw.trim());
    if (count == null || count < 0) {
      return;
    }
    final Map<int, Set<int>> next = {};
    final List<({int season, int episode})> ordered = _orderedEpisodes();
    if (ordered.isNotEmpty) {
      final int take = count.clamp(0, ordered.length);
      for (int i = 0; i < take; i++) {
        next
            .putIfAbsent(ordered[i].season, () => <int>{})
            .add(ordered[i].episode);
      }
      if (count > ordered.length) {
        final int lastSeason = ordered.last.season;
        int ep = ordered.last.episode + 1;
        for (int i = ordered.length; i < count; i++) {
          next.putIfAbsent(lastSeason, () => <int>{}).add(ep++);
        }
      }
    } else if (count > 0) {
      next[1] = {for (int ep = 1; ep <= count; ep++) ep};
    }
    setState(() {
      _watchedEpisodes = next;
      _watchedEdited = true;
    });
  }

  void _incrementProgress() {
    final int current = int.tryParse(_progressController.text.trim()) ?? 0;
    final String next = (current + 1).toString();
    _progressController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    if (widget.target.isTv) {
      _applyCounterToEpisodes(next);
    }
  }

  String? _validateScore(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    final double? parsed = double.tryParse(trimmed);
    if (parsed == null || parsed < 0 || parsed > 10) {
      return 'Enter a score from 0 to 10';
    }
    return null;
  }

  String? _validateWholeNumber(String? value) {
    final int? parsed = int.tryParse(value?.trim() ?? '');
    if (parsed == null || parsed < 0) {
      return 'Enter a whole number of 0 or more';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isTracked = widget.existing != null;
    final bool isTv = widget.target.isTv;
    final bool showProgress = widget.target.supportsLinearProgress || isTv;
    final int? maxProgress = _maxProgress;
    final String progressLabel = isTv || widget.target.mediaType == 'anime'
        ? 'Episodes watched'
        : 'Chapters read';
    final String incrementTooltip = isTv || widget.target.mediaType == 'anime'
        ? 'Add 1 episode'
        : 'Add 1 chapter';
    final DateTime? updatedAt = widget.existing?.progressedAt;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            SuhamaSpacing.xl,
            0,
            SuhamaSpacing.sm,
            SuhamaSpacing.sm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isTracked ? 'Edit Yamtrack entry' : 'Track on Yamtrack',
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: SuhamaSpacing.xxs),
                    Text(
                      widget.summary.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Flexible(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(
              SuhamaSpacing.xl,
              SuhamaSpacing.lg,
              SuhamaSpacing.xl,
              SuhamaSpacing.xxl,
            ),
            child: Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<YamtrackListStatus>(
                    initialValue: _status,
                    decoration: const InputDecoration(
                      labelText: 'Status',
                      isDense: true,
                    ),
                    items: [
                      for (final YamtrackListStatus option
                          in YamtrackListStatus.values)
                        DropdownMenuItem<YamtrackListStatus>(
                          value: option,
                          child: Text(option.label),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (YamtrackListStatus? value) {
                            if (value != null) {
                              setState(() => _status = value);
                            }
                          },
                  ),
                  const SizedBox(height: SuhamaSpacing.lg),
                  TextFormField(
                    controller: _scoreController,
                    enabled: !_busy,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.next,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Score',
                      hintText: '0.0 to 10.0',
                      isDense: true,
                    ),
                    validator: _validateScore,
                  ),
                  if (showProgress) ...[
                    const SizedBox(height: SuhamaSpacing.lg),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _progressController,
                            enabled: !_busy,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.next,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: InputDecoration(
                              labelText: progressLabel,
                              suffixText: maxProgress != null && maxProgress > 0
                                  ? '/ $maxProgress'
                                  : null,
                              isDense: true,
                            ),
                            onChanged: isTv ? _applyCounterToEpisodes : null,
                            validator: _validateWholeNumber,
                          ),
                        ),
                        const SizedBox(width: SuhamaSpacing.sm),
                        IconButton.filledTonal(
                          tooltip: incrementTooltip,
                          onPressed: _busy ? null : _incrementProgress,
                          icon: const Icon(Icons.add_rounded),
                        ),
                      ],
                    ),
                    if (isTv) ...[
                      const SizedBox(height: SuhamaSpacing.sm),
                      OutlinedButton.icon(
                        onPressed: _busy || widget.watchedLoading
                            ? null
                            : _openEpisodeGrid,
                        icon: widget.watchedLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: ExpressiveLoader(),
                              )
                            : const Icon(Icons.grid_view_rounded),
                        label: Text(
                          maxProgress != null && maxProgress > 0
                              ? 'Manage episodes ($_watchedCount/$maxProgress)'
                              : 'Manage episodes ($_watchedCount)',
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: SuhamaSpacing.lg),
                  _YamtrackDateField(
                    label: 'Start date',
                    value: _startDate,
                    enabled: !_busy,
                    onPick: () => _pickDate(isStart: true),
                    onClear: () => setState(() => _startDate = null),
                  ),
                  const SizedBox(height: SuhamaSpacing.lg),
                  _YamtrackDateField(
                    label: 'Finish date',
                    value: _endDate,
                    enabled: !_busy,
                    onPick: () => _pickDate(isStart: false),
                    onClear: () => setState(() => _endDate = null),
                  ),
                  const SizedBox(height: SuhamaSpacing.lg),
                  TextFormField(
                    controller: _notesController,
                    enabled: !_busy,
                    minLines: 2,
                    maxLines: 4,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Notes',
                      alignLabelWithHint: true,
                    ),
                  ),
                  if (updatedAt != null) ...[
                    const SizedBox(height: SuhamaSpacing.lg),
                    Text(
                      'Last updated ${AppFormatters.date(updatedAt)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  AnimatedSize(
                    duration: SuhamaMotion.medium,
                    curve: SuhamaMotion.enter,
                    alignment: Alignment.topCenter,
                    child: AnimatedSwitcher(
                      duration: SuhamaMotion.fast,
                      switchInCurve: SuhamaMotion.enter,
                      switchOutCurve: SuhamaMotion.exit,
                      transitionBuilder: _yamtrackEntryFadeScaleTransition,
                      child: _actionError == null
                          ? const SizedBox.shrink(
                              key: ValueKey<String>('yamtrack-error-hidden'),
                            )
                          : Padding(
                              key: ValueKey<String>(
                                'yamtrack-error-$_actionError',
                              ),
                              padding: const EdgeInsets.only(
                                top: SuhamaSpacing.lg,
                              ),
                              child: Container(
                                padding: const EdgeInsets.all(SuhamaSpacing.md),
                                decoration: BoxDecoration(
                                  color: scheme.errorContainer,
                                  borderRadius: SuhamaRadii.md,
                                ),
                                child: Text(
                                  _actionError!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onErrorContainer,
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: SuhamaSpacing.xl),
                  FilledButton(
                    onPressed: _busy ? null : _save,
                    child: AnimatedSwitcher(
                      duration: SuhamaMotion.label,
                      switchInCurve: SuhamaMotion.enter,
                      switchOutCurve: SuhamaMotion.exit,
                      transitionBuilder: _yamtrackEntryFadeScaleTransition,
                      child: _busy
                          ? const SizedBox(
                              key: ValueKey<String>('yamtrack-saving'),
                              height: 22,
                              width: 22,
                              child: ExpressiveLoader(),
                            )
                          : const Text(
                              'Save',
                              key: ValueKey<String>('yamtrack-save-idle'),
                            ),
                    ),
                  ),
                  if (isTracked) ...[
                    const SizedBox(height: SuhamaSpacing.sm),
                    OutlinedButton(
                      onPressed: _busy ? null : _confirmDelete,
                      child: const Text('Remove from Yamtrack'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openEpisodeGrid() async {
    final Map<int, Set<int>>? next = await showSimklEpisodeGridSheet(
      context,
      title: widget.summary.title,
      catalogEpisodes: widget.detail?.episodes ?? const [],
      initialWatched: _watchedEpisodes,
      fallbackTotalEpisodes: _maxProgress,
    );
    if (next == null || !mounted) {
      return;
    }
    setState(() {
      _watchedEpisodes = _cloneWatched(next);
      _watchedEdited = true;
      _progressController.text = _watchedCount.toString();
    });
  }

  Future<void> _pickDate({required bool isStart}) async {
    final DateTime initial =
        (isStart ? _startDate : _endDate)?.toLocal() ?? DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      helpText: isStart ? 'Select start date' : 'Select finish date',
      cancelText: 'Cancel',
      confirmText: 'Select',
    );
    if (picked == null || !mounted) {
      return;
    }
    final DateTime utc = DateTime.utc(picked.year, picked.month, picked.day);
    setState(() {
      if (isStart) {
        _startDate = utc;
      } else {
        _endDate = utc;
      }
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final String rawScore = _scoreController.text.trim();
    final double? score = rawScore.isEmpty ? null : double.tryParse(rawScore);
    final int progress = int.tryParse(_progressController.text.trim()) ?? 0;

    setState(() {
      _busy = true;
      _actionError = null;
    });
    final YamtrackTrackerClient client = ref.read(
      yamtrackTrackerClientProvider,
    );
    final String notes = _notesController.text.trim();
    try {
      if (widget.existing == null) {
        await client.trackEntry(
          widget.credentials,
          widget.target,
          status: _status,
          score: score,
          progress: widget.target.supportsLinearProgress ? progress : null,
          startDate: _startDate,
          endDate: _endDate,
          notes: notes,
        );
      } else {
        await client.updateEntry(
          widget.credentials,
          widget.target,
          status: _status,
          score: score,
          progress: widget.target.supportsLinearProgress ? progress : null,
          startDate: _startDate,
          endDate: _endDate,
          notes: notes,
        );
      }
      if (widget.target.isTv && _watchedEdited) {
        await _syncEpisodeDiff(client);
      }
      _invalidateCollections();
      if (widget.target.isTv) {
        ref.invalidate(yamtrackWatchedEpisodesProvider(widget.target.mediaId));
      }
      if (mounted) {
        final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              widget.existing == null
                  ? 'Saved to Yamtrack'
                  : 'Yamtrack entry updated',
            ),
          ),
        );
      }
    } on YamtrackAuthException {
      await ref.read(yamtrackAuthProvider.notifier).handleAuthRevoked();
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _actionError = 'Could not save entry: ${describeAppError(error)}';
        });
      }
    }
  }

  Future<void> _syncEpisodeDiff(YamtrackTrackerClient client) async {
    final Map<int, Set<int>> before = widget.initialWatchedEpisodes;
    final Map<int, Set<int>> after = _watchedEpisodes;
    final Set<int> seasons = {...before.keys, ...after.keys};
    final List<({int season, int episode})> toAdd = [];
    final List<({int season, int episode})> toRemove = [];
    for (final int season in seasons) {
      final Set<int> prevSet = before[season] ?? const {};
      final Set<int> nextSet = after[season] ?? const {};
      for (final int ep in nextSet) {
        if (!prevSet.contains(ep)) {
          toAdd.add((season: season, episode: ep));
        }
      }
      for (final int ep in prevSet) {
        if (!nextSet.contains(ep)) {
          toRemove.add((season: season, episode: ep));
        }
      }
    }
    final DateTime now = DateTime.now().toUtc();
    for (final item in toAdd) {
      await client.watchEpisode(
        widget.credentials,
        tmdbId: widget.target.mediaId,
        season: item.season,
        episode: item.episode,
        endDate: now,
      );
    }
    for (final item in toRemove) {
      await client.unwatchEpisode(
        widget.credentials,
        tmdbId: widget.target.mediaId,
        season: item.season,
        episode: item.episode,
      );
    }
  }

  void _invalidateCollections() {
    switch (widget.target.mediaType) {
      case 'anime':
        ref.invalidate(yamtrackCollectionProvider(MediaDomain.anime));
      case 'manga':
        ref.invalidate(yamtrackCollectionProvider(MediaDomain.manga));
        ref.invalidate(yamtrackCollectionProvider(MediaDomain.novels));
      default:
        ref.invalidate(yamtrackCollectionProvider(MediaDomain.tv));
    }
  }

  Future<void> _confirmDelete() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Remove from Yamtrack?'),
          content: const Text(
            'This deletes your tracked entry and history for this title on Yamtrack.',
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
    setState(() {
      _busy = true;
      _actionError = null;
    });
    final YamtrackTrackerClient client = ref.read(
      yamtrackTrackerClientProvider,
    );
    try {
      await client.deleteEntry(widget.credentials, widget.target);
      _invalidateCollections();
      if (widget.target.isTv) {
        ref.invalidate(yamtrackWatchedEpisodesProvider(widget.target.mediaId));
      }
      if (mounted) {
        final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(
          const SnackBar(content: Text('Removed from Yamtrack')),
        );
      }
    } on YamtrackAuthException {
      await ref.read(yamtrackAuthProvider.notifier).handleAuthRevoked();
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _actionError = 'Could not remove entry: ${describeAppError(error)}';
        });
      }
    }
  }
}

class _YamtrackDateField extends StatelessWidget {
  const _YamtrackDateField({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onPick,
    required this.onClear,
  });

  final String label;
  final DateTime? value;
  final bool enabled;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      borderRadius: SuhamaRadii.xs,
      onTap: enabled ? onPick : null,
      child: InputDecorator(
        isEmpty: value == null,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          suffixIcon: value != null
              ? IconButton(
                  tooltip: 'Clear date',
                  onPressed: enabled ? onClear : null,
                  icon: const Icon(Icons.close_rounded),
                )
              : const Icon(Icons.calendar_today_outlined),
        ),
        child: value == null
            ? const SizedBox.shrink()
            : Text(
                AppFormatters.date(value!),
                style: theme.textTheme.bodyLarge,
              ),
      ),
    );
  }
}

class _YamtrackSheetLoading extends StatelessWidget {
  const _YamtrackSheetLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(
        SuhamaSpacing.xl,
        0,
        SuhamaSpacing.xl,
        SuhamaSpacing.xxxl,
      ),
      child: SizedBox(
        height: 160,
        child: Center(child: ExpressiveLoader(contained: true)),
      ),
    );
  }
}

class _YamtrackSheetMessage extends StatelessWidget {
  const _YamtrackSheetMessage({
    required this.title,
    required this.subtitle,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String subtitle;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SuhamaSpacing.xl,
        0,
        SuhamaSpacing.xl,
        SuhamaSpacing.xxl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: theme.textTheme.headlineSmall),
          const SizedBox(height: SuhamaSpacing.xxs),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: SuhamaSpacing.lg),
          Text(
            message,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: SuhamaSpacing.xl),
            FilledButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

class _YamtrackLoggedOutSheet extends StatelessWidget {
  const _YamtrackLoggedOutSheet({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SuhamaSpacing.xl,
        0,
        SuhamaSpacing.xl,
        SuhamaSpacing.xxl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Track on Yamtrack', style: theme.textTheme.headlineSmall),
          const SizedBox(height: SuhamaSpacing.xxs),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: SuhamaSpacing.lg),
          Text(
            message,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: SuhamaSpacing.xl),
          FilledButton(
            onPressed: () {
              final NavigatorState navigator = Navigator.of(context);
              navigator.pop();
              navigator.push(
                MaterialPageRoute<void>(builder: (_) => const TrackersScreen()),
              );
            },
            child: const Text('Go to settings'),
          ),
        ],
      ),
    );
  }
}
