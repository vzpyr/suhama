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
import 'simkl_tracker_client.dart';
import 'simkl_tracker_models.dart';
import 'simkl_tracker_providers.dart';

Widget _simklEntryFadeScaleTransition(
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

Future<void> showSimklEntrySheet(
  BuildContext context, {
  required MediaSummary summary,
  List<EpisodeInfo> episodes = const [],
  int? totalEpisodes,
  DateTime? releaseDate,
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
          child: SimklEntrySheet(
            summary: summary,
            episodes: episodes,
            totalEpisodes: totalEpisodes,
            releaseDate: releaseDate,
          ),
        ),
      );
    },
  );
}

class SimklEntrySheet extends ConsumerWidget {
  const SimklEntrySheet({
    super.key,
    required this.summary,
    this.episodes = const [],
    this.totalEpisodes,
    this.releaseDate,
  });

  final MediaSummary summary;
  final List<EpisodeInfo> episodes;
  final int? totalEpisodes;
  final DateTime? releaseDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int? simklId = int.tryParse(summary.id);
    if (simklId == null) {
      return _SimklSheetMessage(
        title: 'Track on Simkl',
        subtitle: summary.title,
        message: 'Could not load Simkl entry: invalid ID',
      );
    }

    final AsyncValue<SimklAuthState> authAsync = ref.watch(simklAuthProvider);
    if (authAsync.isLoading && !authAsync.hasValue) {
      return const _SimklSheetLoading();
    }
    final SimklAuthState auth = authAsync.value ?? SimklAuthState.loggedOut;
    if (!auth.isLoggedIn) {
      return _SimklLoggedOutSheet(
        title: summary.title,
        message: auth.errorMessage != null
            ? 'Your Simkl session expired or was revoked. Log in again in settings.'
            : 'Log in to Simkl in settings to track this title.',
      );
    }

    final AsyncValue<List<SimklCollectionItem>> collectionAsync = ref.watch(
      simklCollectionProvider,
    );
    return collectionAsync.when(
      loading: () => const _SimklSheetLoading(),
      error: (Object error, _) {
        if (error is SimklAuthException) {
          return _SimklLoggedOutSheet(
            title: summary.title,
            message: 'Your Simkl session expired or was revoked. Log in again in settings.',
          );
        }
        return _SimklSheetMessage(
          title: 'Track on Simkl',
          subtitle: summary.title,
          message: 'Could not load Simkl entry: ${describeAppError(error)}',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(simklCollectionProvider),
        );
      },
      data: (List<SimklCollectionItem> items) {
        SimklMediaListEntry? existing;
        int? remoteTotalEpisodes;
        for (final SimklCollectionItem item in items) {
          if (item.entry.simklId == simklId &&
              item.entry.isMovie == summary.isMovie) {
            existing = item.entry;
            remoteTotalEpisodes = item.totalEpisodes;
            break;
          }
        }
        return _SimklEntryForm(
          summary: summary,
          simklId: simklId,
          existing: existing,
          catalogEpisodes: episodes,
          totalEpisodes:
              totalEpisodes ?? remoteTotalEpisodes ?? summary.unitCount,
          releaseDate: releaseDate,
          watchedDatePreference:
              auth.viewer?.watchedDateDefaults.preferenceFor(
                isMovie: summary.isMovie,
                isAnime: summary.domain == MediaDomain.anime,
              ) ??
              SimklWatchedDatePreference.ask,
        );
      },
    );
  }
}

void _openSimklTrackersSettings(BuildContext context) {
  final NavigatorState navigator = Navigator.of(context);
  navigator.pop();
  navigator.push(
    MaterialPageRoute<void>(builder: (_) => const TrackersScreen()),
  );
}

class _SimklSheetLoading extends StatelessWidget {
  const _SimklSheetLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 64),
      child: Center(child: ExpressiveLoader(contained: true)),
    );
  }
}

class _SimklLoggedOutSheet extends StatelessWidget {
  const _SimklLoggedOutSheet({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return _SimklSheetMessage(
      title: 'Track on Simkl',
      subtitle: title,
      message: message,
      actionLabel: 'Go to settings',
      onAction: () => _openSimklTrackersSettings(context),
    );
  }
}

class _SimklSheetMessage extends StatelessWidget {
  const _SimklSheetMessage({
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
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

class _SimklEntryForm extends ConsumerStatefulWidget {
  const _SimklEntryForm({
    required this.summary,
    required this.simklId,
    required this.existing,
    required this.catalogEpisodes,
    required this.totalEpisodes,
    required this.releaseDate,
    required this.watchedDatePreference,
  });

  final MediaSummary summary;
  final int simklId;
  final SimklMediaListEntry? existing;
  final List<EpisodeInfo> catalogEpisodes;
  final int? totalEpisodes;
  final DateTime? releaseDate;
  final SimklWatchedDatePreference watchedDatePreference;

  @override
  ConsumerState<_SimklEntryForm> createState() => _SimklEntryFormState();
}

class _SimklEntryFormState extends ConsumerState<_SimklEntryForm> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final List<SimklListStatus> _allowedStatuses;
  late SimklListStatus _status;
  late final TextEditingController _ratingController;
  late final TextEditingController _progressController;
  late final TextEditingController _memoController;
  late Map<int, Set<int>> _watchedEpisodes;
  DateTime? _watchedAt;
  bool _unknownDate = false;
  bool _dateEdited = false;
  bool _memoPrivate = false;
  bool _busy = false;
  String? _actionError;

  bool get _isMovie => widget.summary.isMovie;

  bool get _hasExisting => widget.existing != null;

  int get _watchedCount {
    int total = 0;
    for (final Set<int> set in _watchedEpisodes.values) {
      total += set.length;
    }
    return total;
  }

  @override
  void initState() {
    super.initState();
    final SimklMediaListEntry? existing = widget.existing;
    _allowedStatuses = SimklListStatus.allowedFor(isMovie: _isMovie);
    final SimklListStatus initialStatus =
        existing?.status ?? SimklListStatus.plantowatch;
    _status = _allowedStatuses.contains(initialStatus)
        ? initialStatus
        : _allowedStatuses.first;
    _ratingController = TextEditingController(
      text: existing?.rating?.toString() ?? '',
    );
    _watchedEpisodes = existing?.watchedEpisodeSets ?? {};
    final int initialCount = existing?.watchedEpisodeCount ?? 0;
    _progressController = TextEditingController(text: initialCount.toString());
    _memoController = TextEditingController(text: existing?.memo?.text ?? '');
    _memoPrivate = existing?.memo?.isPrivate ?? false;
    final DateTime? rawDate = existing?.watchedAt;
    _unknownDate = isSimklUnknownDate(rawDate);
    _watchedAt = _unknownDate ? null : rawDate;
    if (existing == null) {
      _applyDefaultWatchDate();
    }
  }

  void _applyDefaultWatchDate() {
    switch (widget.watchedDatePreference) {
      case SimklWatchedDatePreference.ask:
        break;
      case SimklWatchedDatePreference.now:
        _watchedAt = DateTime.now();
        _unknownDate = false;
        break;
      case SimklWatchedDatePreference.unknown:
        _watchedAt = null;
        _unknownDate = true;
        break;
      case SimklWatchedDatePreference.released:
        if (_isMovie && widget.releaseDate != null) {
          _watchedAt = widget.releaseDate;
          _unknownDate = false;
        }
        break;
    }
  }

  Map<int, Map<int, DateTime?>> _releasedEpisodeDates(
    Map<int, Set<int>> episodes,
  ) {
    final Map<String, DateTime> dates = {
      for (final EpisodeInfo episode in widget.catalogEpisodes)
        if (episode.airDate != null)
          '${episode.season ?? 1}|${episode.number}': episode.airDate!,
    };
    final Map<int, Map<int, DateTime?>> result = {};
    for (final MapEntry<int, Set<int>> seasonEntry in episodes.entries) {
      for (final int episode in seasonEntry.value) {
        final DateTime? date = dates['${seasonEntry.key}|$episode'];
        if (date != null) {
          result.putIfAbsent(seasonEntry.key, () => {})[episode] = date;
        }
      }
    }
    return result;
  }

  @override
  void dispose() {
    _ratingController.dispose();
    _progressController.dispose();
    _memoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String heading = _hasExisting ? 'Edit Simkl entry' : 'Track on Simkl';
    final int? totalEpisodes = widget.totalEpisodes;
    final String dateLabel = _isMovie ? 'Watched date' : 'Last watched date';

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
                    Text(heading, style: theme.textTheme.headlineSmall),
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
                  DropdownButtonFormField<SimklListStatus>(
                    initialValue: _status,
                    decoration: const InputDecoration(
                      labelText: 'Status',
                      isDense: true,
                    ),
                    items: [
                      for (final SimklListStatus status in _allowedStatuses)
                        DropdownMenuItem<SimklListStatus>(
                          value: status,
                          child: Text(status.label),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (SimklListStatus? value) {
                            if (value != null) {
                              setState(() => _status = value);
                            }
                          },
                  ),
                  const SizedBox(height: SuhamaSpacing.lg),
                  TextFormField(
                    controller: _ratingController,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Rating',
                      hintText: '1 to 10',
                      isDense: true,
                    ),
                    validator: (String? value) {
                      final String trimmed = value?.trim() ?? '';
                      if (trimmed.isEmpty) {
                        return null;
                      }
                      final int? parsed = int.tryParse(trimmed);
                      if (parsed == null || parsed < 1 || parsed > 10) {
                        return 'Enter a rating from 1 to 10';
                      }
                      return null;
                    },
                  ),
                  if (!_isMovie) ...[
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
                              labelText: 'Episodes watched',
                              suffixText:
                                  totalEpisodes != null && totalEpisodes > 0
                                  ? '/ $totalEpisodes'
                                  : null,
                              isDense: true,
                            ),
                            onChanged: _applyCounterToEpisodes,
                            validator: (String? value) {
                              final int? parsed = int.tryParse(
                                value?.trim() ?? '',
                              );
                              if (parsed == null || parsed < 0) {
                                return 'Enter a whole number of 0 or more';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: SuhamaSpacing.sm),
                        IconButton.filledTonal(
                          tooltip: 'Add 1 episode',
                          onPressed: _busy ? null : _incrementEpisode,
                          icon: const Icon(Icons.add_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: SuhamaSpacing.sm),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _openEpisodeGrid,
                      icon: const Icon(Icons.grid_view_rounded),
                      label: Text(
                        totalEpisodes != null && totalEpisodes > 0
                            ? 'Manage episodes ($_watchedCount/$totalEpisodes)'
                            : 'Manage episodes ($_watchedCount)',
                      ),
                    ),
                  ],
                  const SizedBox(height: SuhamaSpacing.lg),
                  InkWell(
                    borderRadius: SuhamaRadii.xs,
                    onTap: _busy || _unknownDate ? null : _pickDate,
                    child: InputDecorator(
                      isEmpty: !_unknownDate && _watchedAt == null,
                      decoration: InputDecoration(
                        labelText: dateLabel,
                        isDense: true,
                        suffixIcon: !_unknownDate && _watchedAt != null
                            ? IconButton(
                                tooltip: 'Clear date',
                                onPressed: _busy
                                    ? null
                                    : () => setState(() {
                                        _watchedAt = null;
                                        _dateEdited = true;
                                      }),
                                icon: const Icon(Icons.close_rounded),
                              )
                            : const Icon(Icons.calendar_today_outlined),
                      ),
                      child: _unknownDate
                          ? Text(
                              'Unknown date',
                              style: theme.textTheme.bodyLarge,
                            )
                          : _watchedAt == null
                          ? const SizedBox.shrink()
                          : Text(
                              AppFormatters.date(_watchedAt!),
                              style: theme.textTheme.bodyLarge,
                            ),
                    ),
                  ),
                  const SizedBox(height: SuhamaSpacing.sm),
                  Material(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: SuhamaRadii.xl,
                    clipBehavior: Clip.antiAlias,
                    child: SwitchListTile(
                      value: _unknownDate,
                      title: const Text('Unknown date'),
                      subtitle: const Text('Mark watch date as unknown'),
                      onChanged: _busy
                          ? null
                          : (bool value) {
                              setState(() {
                                _unknownDate = value;
                                _dateEdited = true;
                                if (value) {
                                  _watchedAt = null;
                                }
                              });
                            },
                    ),
                  ),
                  const SizedBox(height: SuhamaSpacing.lg),
                  TextFormField(
                    controller: _memoController,
                    enabled: !_busy,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: simklMaxMemoLength,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Memo',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: SuhamaSpacing.sm),
                  Material(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: SuhamaRadii.xl,
                    clipBehavior: Clip.antiAlias,
                    child: SwitchListTile(
                      value: _memoPrivate,
                      title: const Text('Private memo'),
                      subtitle: const Text('Hide this memo from other users'),
                      onChanged: _busy
                          ? null
                          : (bool value) {
                              setState(() => _memoPrivate = value);
                            },
                    ),
                  ),
                  AnimatedSize(
                    duration: SuhamaMotion.medium,
                    curve: SuhamaMotion.enter,
                    alignment: Alignment.topCenter,
                    child: AnimatedSwitcher(
                      duration: SuhamaMotion.fast,
                      switchInCurve: SuhamaMotion.enter,
                      switchOutCurve: SuhamaMotion.exit,
                      transitionBuilder: _simklEntryFadeScaleTransition,
                      child: _actionError == null
                          ? const SizedBox.shrink(
                              key: ValueKey<String>('simkl-error-hidden'),
                            )
                          : Padding(
                              key: ValueKey<String>(
                                'simkl-error-$_actionError',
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
                      transitionBuilder: _simklEntryFadeScaleTransition,
                      child: _busy
                          ? const SizedBox(
                              key: ValueKey<String>('simkl-saving'),
                              height: 22,
                              width: 22,
                              child: ExpressiveLoader(),
                            )
                          : const Text(
                              'Save',
                              key: ValueKey<String>('simkl-save-idle'),
                            ),
                    ),
                  ),
                  if (_hasExisting) ...[
                    const SizedBox(height: SuhamaSpacing.sm),
                    OutlinedButton(
                      onPressed: _busy ? null : _confirmRemove,
                      child: const Text('Remove from Simkl'),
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

  List<({int season, int episode})> _orderedEpisodes() {
    if (widget.catalogEpisodes.isNotEmpty) {
      final List<({int season, int episode})> ordered = [
        for (final EpisodeInfo ep in widget.catalogEpisodes)
          if ((ep.season ?? 1) > 0)
            (season: ep.season ?? 1, episode: ep.number),
      ];
      ordered.sort((a, b) {
        final int seasonCompare = a.season.compareTo(b.season);
        if (seasonCompare != 0) {
          return seasonCompare;
        }
        return a.episode.compareTo(b.episode);
      });
      return ordered;
    }
    return const [];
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
    setState(() => _watchedEpisodes = next);
  }

  void _incrementEpisode() {
    final int current = int.tryParse(_progressController.text.trim()) ?? 0;
    final String next = (current + 1).toString();
    _progressController.text = next;
    _applyCounterToEpisodes(next);
  }

  Future<void> _openEpisodeGrid() async {
    final Map<int, Set<int>>? updated = await showSimklEpisodeGridSheet(
      context,
      title: widget.summary.title,
      catalogEpisodes: widget.catalogEpisodes,
      initialWatched: _watchedEpisodes,
      fallbackTotalEpisodes: widget.totalEpisodes,
    );
    if (updated == null || !mounted) {
      return;
    }
    setState(() {
      _watchedEpisodes = updated;
      _progressController.text = _watchedCount.toString();
    });
  }

  Future<void> _pickDate() async {
    final DateTime initial = _watchedAt?.toLocal() ?? DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      helpText: _isMovie ? 'Select watched date' : 'Select last watched date',
      cancelText: 'Cancel',
      confirmText: 'Select',
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      _watchedAt = picked;
      _unknownDate = false;
      _dateEdited = true;
    });
  }

  ({
    DateTime? watchedAt,
    bool unknownDate,
    Map<int, Map<int, DateTime?>>? episodeDates,
  })
  _effectiveWatchDates(Map<int, Set<int>> addedEpisodes) {
    if (_dateEdited) {
      return (
        watchedAt: _watchedAt,
        unknownDate: _unknownDate,
        episodeDates: null,
      );
    }
    switch (widget.watchedDatePreference) {
      case SimklWatchedDatePreference.ask:
        return (
          watchedAt: _watchedAt,
          unknownDate: _unknownDate,
          episodeDates: null,
        );
      case SimklWatchedDatePreference.now:
        return (
          watchedAt: DateTime.now(),
          unknownDate: false,
          episodeDates: null,
        );
      case SimklWatchedDatePreference.unknown:
        return (watchedAt: null, unknownDate: true, episodeDates: null);
      case SimklWatchedDatePreference.released:
        if (_isMovie) {
          return (
            watchedAt: widget.releaseDate,
            unknownDate: false,
            episodeDates: null,
          );
        }
        final Map<int, Map<int, DateTime?>> dates = _releasedEpisodeDates(
          addedEpisodes,
        );
        return (
          watchedAt: null,
          unknownDate: false,
          episodeDates: dates.isEmpty ? null : dates,
        );
    }
  }

  Map<int, Set<int>> _diffEpisodes(
    Map<int, Set<int>> source,
    Map<int, Set<int>> exclude,
  ) {
    final Map<int, Set<int>> diff = {};
    for (final MapEntry<int, Set<int>> entry in source.entries) {
      final Set<int> excluded = exclude[entry.key] ?? const {};
      final Set<int> remaining = {
        for (final int ep in entry.value)
          if (!excluded.contains(ep)) ep,
      };
      if (remaining.isNotEmpty) {
        diff[entry.key] = remaining;
      }
    }
    return diff;
  }

  Future<void> _save() async {
    final FormState? form = _formKey.currentState;
    if (form == null || !form.validate()) {
      return;
    }
    final String ratingText = _ratingController.text.trim();
    final int? nextRating = ratingText.isEmpty ? null : int.parse(ratingText);
    final String memoText = _memoController.text.trim();
    final SimklMemo? nextMemo = memoText.isEmpty
        ? null
        : SimklMemo(text: memoText, isPrivate: _memoPrivate);

    final SimklMediaListEntry? existing = widget.existing;
    final Map<int, Set<int>> previousEpisodes =
        existing?.watchedEpisodeSets ?? {};
    final Map<int, Set<int>> addedEpisodes = _isMovie
        ? const {}
        : _diffEpisodes(_watchedEpisodes, previousEpisodes);
    final Map<int, Set<int>> removedEpisodes = _isMovie
        ? const {}
        : _diffEpisodes(previousEpisodes, _watchedEpisodes);

    final bool statusChanged = existing == null || existing.status != _status;
    final bool ratingChanged = existing?.rating != nextRating;
    final bool prevUnknown = isSimklUnknownDate(existing?.watchedAt);
    final DateTime? prevDate = prevUnknown ? null : existing?.watchedAt;
    final bool dateChanged =
        existing != null &&
        (_unknownDate != prevUnknown ||
            (!_unknownDate &&
                _watchedAt != null &&
                (prevDate == null ||
                    prevDate.year != _watchedAt!.year ||
                    prevDate.month != _watchedAt!.month ||
                    prevDate.day != _watchedAt!.day)));
    final bool memoChanged = existing?.memo != nextMemo;
    final bool movieCompletedNow =
        _isMovie &&
        _status == SimklListStatus.completed &&
        existing?.status != SimklListStatus.completed;
    final ({
      DateTime? watchedAt,
      bool unknownDate,
      Map<int, Map<int, DateTime?>>? episodeDates,
    })
    effectiveWatch = _effectiveWatchDates(addedEpisodes);

    setState(() {
      _busy = true;
      _actionError = null;
    });
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final SimklTrackerClient client = ref.read(simklTrackerClientProvider);
    final SimklAuthNotifier auth = ref.read(simklAuthProvider.notifier);

    try {
      await auth.runAuthorized((String token) async {
        if (movieCompletedNow) {
          await client.markWatched(
            token,
            simklId: widget.simklId,
            isMovie: true,
            watchedAt: effectiveWatch.watchedAt,
            unknownDate: effectiveWatch.unknownDate,
          );
        } else if (statusChanged) {
          await client.setStatus(
            token,
            simklId: widget.simklId,
            isMovie: _isMovie,
            status: _status,
          );
        }
        if (addedEpisodes.isNotEmpty) {
          await client.markWatched(
            token,
            simklId: widget.simklId,
            isMovie: false,
            episodes: addedEpisodes,
            watchedAt: effectiveWatch.watchedAt,
            unknownDate: effectiveWatch.unknownDate,
            episodeDates: effectiveWatch.episodeDates,
          );
        }
        if (removedEpisodes.isNotEmpty) {
          await client.unmarkWatched(
            token,
            simklId: widget.simklId,
            isMovie: false,
            episodes: removedEpisodes,
          );
        }
        if (ratingChanged) {
          await client.setRating(
            token,
            simklId: widget.simklId,
            isMovie: _isMovie,
            rating: nextRating,
          );
        }
        if (dateChanged && !movieCompletedNow) {
          await client.editDates(
            token,
            simklId: widget.simklId,
            isMovie: _isMovie,
            watchedAt: _watchedAt,
            unknownDate: _unknownDate,
          );
        }
        if (memoChanged) {
          await client.editMemo(
            token,
            simklId: widget.simklId,
            isMovie: _isMovie,
            memo: nextMemo,
          );
        }
      });
      ref.invalidate(simklCollectionProvider);
      if (!mounted) {
        return;
      }
      final String message = _hasExisting
          ? 'Simkl entry updated'
          : 'Saved to Simkl';
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } on SimklAuthException {
      return;
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _actionError = 'Could not save Simkl entry: ${describeAppError(error)}';
      });
    }
  }

  Future<void> _confirmRemove() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Remove from Simkl?'),
          content: const Text(
            'This will remove the entry from your Simkl account.',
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
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final SimklTrackerClient client = ref.read(simklTrackerClientProvider);
    final SimklAuthNotifier auth = ref.read(simklAuthProvider.notifier);

    try {
      await auth.runAuthorized((String token) {
        return client.removeEntry(
          token,
          simklId: widget.simklId,
          isMovie: _isMovie,
        );
      });
      ref.invalidate(simklCollectionProvider);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
      messenger.showSnackBar(
        const SnackBar(content: Text('Removed from Simkl')),
      );
    } on SimklAuthException {
      return;
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _actionError =
            'Could not remove Simkl entry: ${describeAppError(error)}';
      });
    }
  }
}
