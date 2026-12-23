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
import 'anilist_tracker_client.dart';
import 'anilist_tracker_models.dart';
import 'anilist_tracker_providers.dart';

Widget _anilistEntryFadeScaleTransition(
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

Future<void> showAniListEntrySheet(
  BuildContext context, {
  required MediaSummary summary,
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
          child: AniListEntrySheet(summary: summary),
        ),
      );
    },
  );
}

class AniListEntrySheet extends ConsumerWidget {
  const AniListEntrySheet({super.key, required this.summary});

  final MediaSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int? mediaId = int.tryParse(summary.id);
    if (mediaId == null) {
      return _SheetMessage(
        title: 'Track on AniList',
        subtitle: summary.title,
        message: 'Could not load AniList entry: invalid ID',
      );
    }

    final AsyncValue<AniListAuthState> authAsync = ref.watch(
      anilistAuthProvider,
    );
    if (authAsync.isLoading && !authAsync.hasValue) {
      return const _SheetLoading();
    }

    final AniListAuthState auth = authAsync.value ?? AniListAuthState.loggedOut;
    if (!auth.isLoggedIn) {
      return _LoggedOutSheet(
        title: summary.title,
        message: auth.errorMessage != null
            ? 'Your AniList session expired or was revoked. Log in again in settings.'
            : 'Log in to AniList in settings to track this title.',
      );
    }

    final AsyncValue<AniListMediaTrackingInfo?> entryAsync = ref.watch(
      anilistEntryProvider(mediaId),
    );
    return entryAsync.when(
      loading: () => const _SheetLoading(),
      error: (Object error, _) {
        if (error is AniListAuthException) {
          return _LoggedOutSheet(
            title: summary.title,
            message: 'Your AniList session expired or was revoked. Log in again in settings.',
          );
        }
        return _SheetMessage(
          title: 'Track on AniList',
          subtitle: summary.title,
          message: 'Could not load AniList entry: ${describeAppError(error)}',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(anilistEntryProvider(mediaId)),
        );
      },
      data: (AniListMediaTrackingInfo? info) {
        if (info == null) {
          return _LoggedOutSheet(
            title: summary.title,
            message: auth.errorMessage != null
                ? 'Your AniList session expired or was revoked. Log in again in settings.'
                : 'Log in to AniList in settings to track this title.',
          );
        }
        if (auth.viewer == null) {
          return _SheetMessage(
            title: 'Track on AniList',
            subtitle: summary.title,
            message:
                'Could not load AniList account settings: ${auth.errorMessage ?? 'network error'}',
            actionLabel: 'Retry',
            onAction: () =>
                ref.read(anilistAuthProvider.notifier).refreshViewer(),
          );
        }
        return _AniListEntryForm(
          summary: summary,
          info: info,
          viewer: auth.viewer!,
          token: auth.token!,
        );
      },
    );
  }
}

void _openTrackersSettings(BuildContext context) {
  final NavigatorState navigator = Navigator.of(context);
  navigator.pop();
  navigator.push(
    MaterialPageRoute<void>(builder: (_) => const TrackersScreen()),
  );
}

class _SheetLoading extends StatelessWidget {
  const _SheetLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 64),
      child: Center(child: ExpressiveLoader(contained: true)),
    );
  }
}

class _LoggedOutSheet extends StatelessWidget {
  const _LoggedOutSheet({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return _SheetMessage(
      title: 'Track on AniList',
      subtitle: title,
      message: message,
      actionLabel: 'Go to settings',
      onAction: () => _openTrackersSettings(context),
    );
  }
}

class _SheetMessage extends StatelessWidget {
  const _SheetMessage({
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

class _AniListEntryForm extends ConsumerStatefulWidget {
  const _AniListEntryForm({
    required this.summary,
    required this.info,
    required this.viewer,
    required this.token,
  });

  final MediaSummary summary;
  final AniListMediaTrackingInfo info;
  final AniListViewer viewer;
  final String token;

  @override
  ConsumerState<_AniListEntryForm> createState() => _AniListEntryFormState();
}

class _AniListEntryFormState extends ConsumerState<_AniListEntryForm> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late AniListListStatus _status;
  late double _discreteScore;
  late final TextEditingController _scoreController;
  late final List<TextEditingController> _advancedScoreControllers;
  late final TextEditingController _progressController;
  late final TextEditingController _volumesController;
  late final TextEditingController _repeatController;
  late final TextEditingController _priorityController;
  late final TextEditingController _notesController;
  late final _FuzzyDateControllers _startedControllers;
  late final _FuzzyDateControllers _completedControllers;
  late bool _isPrivate;
  late bool _hiddenFromStatusLists;
  late final Map<String, bool> _customLists;

  bool _busy = false;
  String? _actionError;

  AniListScoreFormat get _scoreFormat =>
      widget.viewer.mediaListOptions.scoreFormat;

  AniListListTypeOptions get _listOptions =>
      widget.viewer.mediaListOptions.optionsFor(isManga: widget.info.isManga);

  bool get _isManga => widget.info.isManga;

  bool get _hasExisting => widget.info.entry != null;

  bool get _usesTextScore =>
      _scoreFormat == AniListScoreFormat.point100 ||
      _scoreFormat == AniListScoreFormat.point10Decimal ||
      _scoreFormat == AniListScoreFormat.point10;

  @override
  void initState() {
    super.initState();
    final AniListMediaListEntry? entry = widget.info.entry;
    _status = entry?.status ?? AniListListStatus.planning;
    final double existingScore = entry?.score ?? 0;
    _discreteScore = existingScore;
    _scoreController = TextEditingController(
      text: existingScore > 0 ? _scoreFormat.formatScore(existingScore) : '',
    );
    _advancedScoreControllers = [
      for (final String name in _listOptions.advancedScoring)
        TextEditingController(
          text: _formatAdvancedScore(entry?.advancedScores[name]),
        ),
    ];
    _progressController = TextEditingController(
      text: (entry?.progress ?? 0).toString(),
    );
    _volumesController = TextEditingController(
      text: (entry?.progressVolumes ?? 0).toString(),
    );
    _repeatController = TextEditingController(
      text: (entry?.repeat ?? 0).toString(),
    );
    _priorityController = TextEditingController(
      text: (entry?.priority ?? 0).toString(),
    );
    _notesController = TextEditingController(text: entry?.notes ?? '');
    _startedControllers = _FuzzyDateControllers(
      entry?.startedAt ?? AniListFuzzyDate.empty,
    );
    _completedControllers = _FuzzyDateControllers(
      entry?.completedAt ?? AniListFuzzyDate.empty,
    );
    _isPrivate = entry?.isPrivate ?? false;
    _hiddenFromStatusLists = entry?.hiddenFromStatusLists ?? false;
    _customLists = {
      for (final String listName in _listOptions.customLists)
        listName: entry?.customLists[listName] == true,
    };
  }

  String _formatAdvancedScore(double? value) {
    if (value == null || value <= 0) {
      return '';
    }
    return value == value.roundToDouble()
        ? value.round().toString()
        : value.toString();
  }

  @override
  void dispose() {
    _scoreController.dispose();
    for (final TextEditingController controller in _advancedScoreControllers) {
      controller.dispose();
    }
    _progressController.dispose();
    _volumesController.dispose();
    _repeatController.dispose();
    _priorityController.dispose();
    _notesController.dispose();
    _startedControllers.dispose();
    _completedControllers.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final MediaDomain domain = widget.summary.domain;
    final String heading = _hasExisting
        ? 'Edit AniList entry'
        : 'Track on AniList';
    final String progressLabel = _isManga
        ? 'Chapters read'
        : 'Episodes watched';
    final String repeatLabel = _isManga ? 'Rereads' : 'Rewatches';
    final int? totalProgress = widget.info.totalProgress;
    final int? totalVolumes = widget.info.volumes;
    final DateTime? updatedAt = widget.info.entry?.updatedAt;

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
                  DropdownButtonFormField<AniListListStatus>(
                    initialValue: _status,
                    decoration: const InputDecoration(
                      labelText: 'Status',
                      isDense: true,
                    ),
                    items: [
                      for (final AniListListStatus status
                          in AniListListStatus.values)
                        DropdownMenuItem<AniListListStatus>(
                          value: status,
                          child: Text(status.labelFor(domain)),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (AniListListStatus? value) {
                            if (value != null) {
                              setState(() => _status = value);
                            }
                          },
                  ),
                  const SizedBox(height: SuhamaSpacing.lg),
                  _buildScoreSection(theme, scheme),
                  if (_listOptions.hasAdvancedScoring) ...[
                    const SizedBox(height: SuhamaSpacing.lg),
                    Text(
                      'Advanced scores',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(height: SuhamaSpacing.sm),
                    for (
                      int index = 0;
                      index < _listOptions.advancedScoring.length;
                      index++
                    ) ...[
                      TextFormField(
                        controller: _advancedScoreControllers[index],
                        enabled: !_busy,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.next,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        decoration: InputDecoration(
                          labelText: _listOptions.advancedScoring[index],
                          hintText: '0 to 100',
                          isDense: true,
                        ),
                        validator: _validateAdvancedScore,
                      ),
                      if (index < _listOptions.advancedScoring.length - 1)
                        const SizedBox(height: SuhamaSpacing.md),
                    ],
                  ],
                  const SizedBox(height: SuhamaSpacing.lg),
                  _CounterField(
                    controller: _progressController,
                    label: progressLabel,
                    total: totalProgress,
                    enabled: !_busy,
                    incrementTooltip: _isManga
                        ? 'Add 1 chapter'
                        : 'Add 1 episode',
                    onIncrement: () => _increment(_progressController),
                  ),
                  if (_isManga) ...[
                    const SizedBox(height: SuhamaSpacing.md),
                    _CounterField(
                      controller: _volumesController,
                      label: 'Volumes read',
                      total: totalVolumes,
                      enabled: !_busy,
                      incrementTooltip: 'Add 1 volume',
                      onIncrement: () => _increment(_volumesController),
                    ),
                  ],
                  const SizedBox(height: SuhamaSpacing.lg),
                  _FuzzyDateFieldGroup(
                    title: 'Start date',
                    controllers: _startedControllers,
                    enabled: !_busy,
                    pickTooltip: 'Pick start date',
                    clearTooltip: 'Clear start date',
                    onPick: () => _pickDate(_startedControllers, 'Start date'),
                    onClear: () => setState(_startedControllers.clear),
                  ),
                  const SizedBox(height: SuhamaSpacing.lg),
                  _FuzzyDateFieldGroup(
                    title: 'Finish date',
                    controllers: _completedControllers,
                    enabled: !_busy,
                    pickTooltip: 'Pick finish date',
                    clearTooltip: 'Clear finish date',
                    onPick: () =>
                        _pickDate(_completedControllers, 'Finish date'),
                    onClear: () => setState(_completedControllers.clear),
                  ),
                  const SizedBox(height: SuhamaSpacing.lg),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _repeatController,
                          enabled: !_busy,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: InputDecoration(
                            labelText: repeatLabel,
                            isDense: true,
                          ),
                          validator: _validateWholeNumber,
                        ),
                      ),
                      const SizedBox(width: SuhamaSpacing.md),
                      Expanded(
                        child: TextFormField(
                          controller: _priorityController,
                          enabled: !_busy,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Priority',
                            isDense: true,
                          ),
                          validator: _validateWholeNumber,
                        ),
                      ),
                    ],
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
                  const SizedBox(height: SuhamaSpacing.lg),
                  Material(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: SuhamaRadii.xl,
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        SwitchListTile(
                          value: _isPrivate,
                          title: const Text('Private'),
                          subtitle: const Text(
                            'Hide this entry from your public list',
                          ),
                          onChanged: _busy
                              ? null
                              : (bool value) {
                                  setState(() => _isPrivate = value);
                                },
                        ),
                        const Divider(height: 1),
                        SwitchListTile(
                          value: _hiddenFromStatusLists,
                          title: const Text('Hide from status lists'),
                          subtitle: const Text('Show only in custom lists'),
                          onChanged: _busy
                              ? null
                              : (bool value) {
                                  setState(
                                    () => _hiddenFromStatusLists = value,
                                  );
                                },
                        ),
                      ],
                    ),
                  ),
                  if (_customLists.isNotEmpty) ...[
                    const SizedBox(height: SuhamaSpacing.lg),
                    Text(
                      'Custom lists',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(height: SuhamaSpacing.sm),
                    Wrap(
                      spacing: SuhamaSpacing.sm,
                      runSpacing: SuhamaSpacing.sm,
                      children: [
                        for (final String listName in _listOptions.customLists)
                          FilterChip(
                            label: Text(listName),
                            selected: _customLists[listName] == true,
                            chipAnimationStyle: SuhamaMotion.instant,
                            onSelected: _busy
                                ? null
                                : (bool selected) {
                                    setState(() {
                                      _customLists[listName] = selected;
                                    });
                                  },
                          ),
                      ],
                    ),
                  ],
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
                      transitionBuilder: _anilistEntryFadeScaleTransition,
                      child: _actionError == null
                          ? const SizedBox.shrink(
                              key: ValueKey<String>('anilist-error-hidden'),
                            )
                          : Padding(
                              key: ValueKey<String>(
                                'anilist-error-$_actionError',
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
                      transitionBuilder: _anilistEntryFadeScaleTransition,
                      child: _busy
                          ? const SizedBox(
                              key: ValueKey<String>('anilist-saving'),
                              height: 22,
                              width: 22,
                              child: ExpressiveLoader(),
                            )
                          : const Text(
                              'Save',
                              key: ValueKey<String>('anilist-save-idle'),
                            ),
                    ),
                  ),
                  if (_hasExisting) ...[
                    const SizedBox(height: SuhamaSpacing.sm),
                    OutlinedButton(
                      onPressed: _busy ? null : _confirmDelete,
                      child: const Text('Remove from AniList'),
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

  Widget _buildScoreSection(ThemeData theme, ColorScheme scheme) {
    if (_usesTextScore) {
      final bool allowDecimal =
          _scoreFormat == AniListScoreFormat.point10Decimal;
      final String hint = switch (_scoreFormat) {
        AniListScoreFormat.point100 => '0 to 100',
        AniListScoreFormat.point10Decimal => '0.0 to 10.0',
        _ => '0 to 10',
      };
      return TextFormField(
        controller: _scoreController,
        enabled: !_busy,
        keyboardType: TextInputType.numberWithOptions(decimal: allowDecimal),
        textInputAction: TextInputAction.next,
        inputFormatters: [
          allowDecimal
              ? FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))
              : FilteringTextInputFormatter.digitsOnly,
        ],
        decoration: InputDecoration(
          labelText: 'Score (${_scoreFormat.label})',
          hintText: hint,
          isDense: true,
        ),
        validator: _validateScore,
      );
    }

    if (_scoreFormat == AniListScoreFormat.point5) {
      final int current = _discreteScore.round().clamp(0, 5);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Score (${_scoreFormat.label})',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: SuhamaSpacing.xs),
          Row(
            children: [
              for (int star = 1; star <= 5; star++)
                IconButton(
                  tooltip: '$star ${star == 1 ? 'star' : 'stars'}',
                  onPressed: _busy
                      ? null
                      : () {
                          setState(() {
                            _discreteScore = current == star
                                ? 0
                                : star.toDouble();
                          });
                        },
                  icon: Icon(
                    star <= current
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    color: star <= current
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
                  ),
                ),
              if (current > 0)
                IconButton(
                  tooltip: 'Clear score',
                  onPressed: _busy
                      ? null
                      : () => setState(() => _discreteScore = 0),
                  icon: const Icon(Icons.close_rounded),
                ),
            ],
          ),
        ],
      );
    }

    final int current = _discreteScore.round().clamp(0, 3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Score (${_scoreFormat.label})',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: SuhamaSpacing.xs),
        Row(
          children: [
            IconButton(
              tooltip: 'Dislike',
              isSelected: current == 1,
              onPressed: _busy
                  ? null
                  : () => setState(() => _discreteScore = current == 1 ? 0 : 1),
              icon: Icon(
                current == 1
                    ? Icons.sentiment_dissatisfied_rounded
                    : Icons.sentiment_dissatisfied_outlined,
              ),
            ),
            IconButton(
              tooltip: 'Neutral',
              isSelected: current == 2,
              onPressed: _busy
                  ? null
                  : () => setState(() => _discreteScore = current == 2 ? 0 : 2),
              icon: Icon(
                current == 2
                    ? Icons.sentiment_neutral_rounded
                    : Icons.sentiment_neutral_outlined,
              ),
            ),
            IconButton(
              tooltip: 'Like',
              isSelected: current == 3,
              onPressed: _busy
                  ? null
                  : () => setState(() => _discreteScore = current == 3 ? 0 : 3),
              icon: Icon(
                current == 3
                    ? Icons.sentiment_satisfied_rounded
                    : Icons.sentiment_satisfied_outlined,
              ),
            ),
            if (current > 0)
              IconButton(
                tooltip: 'Clear score',
                onPressed: _busy
                    ? null
                    : () => setState(() => _discreteScore = 0),
                icon: const Icon(Icons.close_rounded),
              ),
          ],
        ),
      ],
    );
  }

  String? _validateScore(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    final double? parsed = double.tryParse(trimmed);
    if (parsed == null) {
      return 'Enter a valid score';
    }
    final double max = _scoreFormat.maxScore;
    if (parsed < 0 || parsed > max) {
      return 'Enter a score from 0 to ${max == max.roundToDouble() ? max.round() : max}';
    }
    return null;
  }

  String? _validateAdvancedScore(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    final double? parsed = double.tryParse(trimmed);
    if (parsed == null || parsed < 0 || parsed > 100) {
      return 'Enter a score from 0 to 100';
    }
    return null;
  }

  String? _validateWholeNumber(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Enter a whole number of 0 or more';
    }
    final int? parsed = int.tryParse(trimmed);
    if (parsed == null || parsed < 0) {
      return 'Enter a whole number of 0 or more';
    }
    return null;
  }

  void _increment(TextEditingController controller) {
    final int current = int.tryParse(controller.text.trim()) ?? 0;
    setState(() => controller.text = (current + 1).toString());
  }

  Future<void> _pickDate(
    _FuzzyDateControllers controllers,
    String label,
  ) async {
    final AniListFuzzyDate current = controllers.toFuzzyDate();
    final DateTime initial = current.toDateTime() ?? DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      helpText: 'Select ${label.toLowerCase()}',
      cancelText: 'Cancel',
      confirmText: 'Select',
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() => controllers.setDate(AniListFuzzyDate.fromDateTime(picked)));
  }

  Future<void> _save() async {
    final FormState? form = _formKey.currentState;
    if (form == null || !form.validate()) {
      return;
    }
    final AniListFuzzyDate startedAt = _startedControllers.toFuzzyDate();
    final String? startError = startedAt.validate();
    if (startError != null) {
      setState(() => _actionError = startError);
      return;
    }
    final AniListFuzzyDate completedAt = _completedControllers.toFuzzyDate();
    final String? endError = completedAt.validate();
    if (endError != null) {
      setState(() => _actionError = endError);
      return;
    }

    final double score = _usesTextScore
        ? (double.tryParse(_scoreController.text.trim()) ?? 0)
        : _discreteScore;
    final int progress = int.parse(_progressController.text.trim());
    final int? progressVolumes = _isManga
        ? int.parse(_volumesController.text.trim())
        : null;
    final int repeat = int.parse(_repeatController.text.trim());
    final int priority = int.parse(_priorityController.text.trim());
    final List<String>? customLists = _listOptions.customLists.isEmpty
        ? null
        : [
            for (final String name in _listOptions.customLists)
              if (_customLists[name] == true) name,
          ];
    final List<double>? advancedScores = _listOptions.hasAdvancedScoring
        ? [
            for (final TextEditingController controller
                in _advancedScoreControllers)
              double.tryParse(controller.text.trim()) ?? 0,
          ]
        : null;

    final AniListMediaListDraft draft = AniListMediaListDraft(
      id: widget.info.entry?.id,
      mediaId: widget.info.mediaId,
      status: _status,
      score: score,
      progress: progress,
      progressVolumes: progressVolumes,
      repeat: repeat,
      priority: priority,
      isPrivate: _isPrivate,
      hiddenFromStatusLists: _hiddenFromStatusLists,
      customLists: customLists,
      advancedScores: advancedScores,
      startedAt: startedAt,
      completedAt: completedAt,
      notes: _notesController.text.trim(),
    );

    setState(() {
      _busy = true;
      _actionError = null;
    });
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final AniListTrackerClient client = ref.read(
        anilistTrackerClientProvider,
      );
      await client.saveEntry(widget.token, draft, isManga: _isManga);
      ref.invalidate(anilistEntryProvider(widget.info.mediaId));
      ref.invalidate(anilistCollectionProvider(_isManga));
      if (!mounted) {
        return;
      }
      final String message = _hasExisting
          ? 'AniList entry updated'
          : 'Saved to AniList';
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } on AniListAuthException {
      await ref.read(anilistAuthProvider.notifier).handleAuthRevoked();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _actionError =
            'Could not save AniList entry: ${describeAppError(error)}';
      });
    }
  }

  Future<void> _confirmDelete() async {
    final AniListMediaListEntry? entry = widget.info.entry;
    if (entry == null) {
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Remove from AniList?'),
          content: const Text(
            'This will remove the entry from your AniList account.',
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
    try {
      final AniListTrackerClient client = ref.read(
        anilistTrackerClientProvider,
      );
      await client.deleteEntry(widget.token, entry.id);
      ref.invalidate(anilistEntryProvider(widget.info.mediaId));
      ref.invalidate(anilistCollectionProvider(_isManga));
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
      messenger.showSnackBar(
        const SnackBar(content: Text('Removed from AniList')),
      );
    } on AniListAuthException {
      await ref.read(anilistAuthProvider.notifier).handleAuthRevoked();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _actionError =
            'Could not remove AniList entry: ${describeAppError(error)}';
      });
    }
  }
}

class _CounterField extends StatelessWidget {
  const _CounterField({
    required this.controller,
    required this.label,
    required this.total,
    required this.enabled,
    required this.incrementTooltip,
    required this.onIncrement,
  });

  final TextEditingController controller;
  final String label;
  final int? total;
  final bool enabled;
  final String incrementTooltip;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextFormField(
            controller: controller,
            enabled: enabled,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: label,
              suffixText: total != null && total! > 0 ? '/ $total' : null,
              isDense: true,
            ),
            validator: (String? value) {
              final int? parsed = int.tryParse(value?.trim() ?? '');
              if (parsed == null || parsed < 0) {
                return 'Enter a whole number of 0 or more';
              }
              return null;
            },
          ),
        ),
        const SizedBox(width: SuhamaSpacing.sm),
        IconButton.filledTonal(
          tooltip: incrementTooltip,
          onPressed: enabled ? onIncrement : null,
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    );
  }
}

class _FuzzyDateControllers {
  _FuzzyDateControllers(AniListFuzzyDate initial)
    : year = TextEditingController(text: initial.year?.toString() ?? ''),
      month = TextEditingController(text: initial.month?.toString() ?? ''),
      day = TextEditingController(text: initial.day?.toString() ?? '');

  final TextEditingController year;
  final TextEditingController month;
  final TextEditingController day;

  bool get hasAny =>
      year.text.trim().isNotEmpty ||
      month.text.trim().isNotEmpty ||
      day.text.trim().isNotEmpty;

  AniListFuzzyDate toFuzzyDate() {
    return AniListFuzzyDate(
      year: int.tryParse(year.text.trim()),
      month: int.tryParse(month.text.trim()),
      day: int.tryParse(day.text.trim()),
    );
  }

  void setDate(AniListFuzzyDate date) {
    year.text = date.year?.toString() ?? '';
    month.text = date.month?.toString() ?? '';
    day.text = date.day?.toString() ?? '';
  }

  void clear() {
    year.clear();
    month.clear();
    day.clear();
  }

  void dispose() {
    year.dispose();
    month.dispose();
    day.dispose();
  }
}

class _FuzzyDateFieldGroup extends StatelessWidget {
  const _FuzzyDateFieldGroup({
    required this.title,
    required this.controllers,
    required this.enabled,
    required this.pickTooltip,
    required this.clearTooltip,
    required this.onPick,
    required this.onClear,
  });

  final String title;
  final _FuzzyDateControllers controllers;
  final bool enabled;
  final String pickTooltip;
  final String clearTooltip;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            IconButton(
              tooltip: pickTooltip,
              onPressed: enabled ? onPick : null,
              icon: const Icon(Icons.calendar_today_outlined),
            ),
            ListenableBuilder(
              listenable: Listenable.merge([
                controllers.year,
                controllers.month,
                controllers.day,
              ]),
              builder: (BuildContext context, _) {
                if (!controllers.hasAny) {
                  return const SizedBox.shrink();
                }
                return IconButton(
                  tooltip: clearTooltip,
                  onPressed: enabled ? onClear : null,
                  icon: const Icon(Icons.close_rounded),
                );
              },
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: TextFormField(
                controller: controllers.year,
                enabled: enabled,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: const InputDecoration(
                  labelText: 'Year',
                  isDense: true,
                ),
                validator: (String? value) {
                  final String trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty) {
                    return null;
                  }
                  final int? parsed = int.tryParse(trimmed);
                  if (parsed == null || parsed < 1 || parsed > 9999) {
                    return 'Invalid';
                  }
                  return null;
                },
              ),
            ),
            const SizedBox(width: SuhamaSpacing.sm),
            Expanded(
              child: TextFormField(
                controller: controllers.month,
                enabled: enabled,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(2),
                ],
                decoration: const InputDecoration(
                  labelText: 'Month',
                  isDense: true,
                ),
                validator: (String? value) {
                  final String trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty) {
                    return null;
                  }
                  final int? parsed = int.tryParse(trimmed);
                  if (parsed == null || parsed < 1 || parsed > 12) {
                    return '1-12';
                  }
                  return null;
                },
              ),
            ),
            const SizedBox(width: SuhamaSpacing.sm),
            Expanded(
              child: TextFormField(
                controller: controllers.day,
                enabled: enabled,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(2),
                ],
                decoration: const InputDecoration(
                  labelText: 'Day',
                  isDense: true,
                ),
                validator: (String? value) {
                  final String trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty) {
                    return null;
                  }
                  final int? parsed = int.tryParse(trimmed);
                  if (parsed == null || parsed < 1 || parsed > 31) {
                    return '1-31';
                  }
                  return null;
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}
