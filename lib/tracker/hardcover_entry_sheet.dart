import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/models.dart';
import '../core/network.dart';
import '../screens/settings/trackers_screen.dart';
import '../theme/suhama_tokens.dart';
import '../widgets/expressive_loader.dart';
import 'hardcover_tracker_client.dart';
import 'hardcover_tracker_models.dart';
import 'hardcover_tracker_providers.dart';

Widget _hardcoverEntryFadeScaleTransition(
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

Future<void> showHardcoverEntrySheet(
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
          child: HardcoverEntrySheet(summary: summary),
        ),
      );
    },
  );
}

class HardcoverEntrySheet extends ConsumerWidget {
  const HardcoverEntrySheet({super.key, required this.summary});

  final MediaSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int? bookId = int.tryParse(summary.id);
    if (bookId == null) {
      return _HardcoverSheetMessage(
        title: 'Track on Hardcover',
        subtitle: summary.title,
        message: 'Could not load Hardcover entry: invalid ID',
      );
    }

    final AsyncValue<HardcoverAuthState> authAsync = ref.watch(
      hardcoverAuthProvider,
    );
    if (authAsync.isLoading && !authAsync.hasValue) {
      return const _HardcoverSheetLoading();
    }
    final HardcoverAuthState auth =
        authAsync.value ?? HardcoverAuthState.loggedOut;
    if (!auth.isLoggedIn) {
      return _HardcoverLoggedOutSheet(
        title: summary.title,
        message: auth.errorMessage != null
            ? 'Your Hardcover session expired or was revoked. Log in again in settings.'
            : 'Log in to Hardcover in settings to track this title.',
      );
    }

    final AsyncValue<HardcoverMediaTrackingInfo?> entryAsync = ref.watch(
      hardcoverEntryProvider(bookId),
    );
    return entryAsync.when(
      loading: () => const _HardcoverSheetLoading(),
      error: (Object error, _) {
        if (error is HardcoverAuthException) {
          return _HardcoverLoggedOutSheet(
            title: summary.title,
            message: 'Your Hardcover session expired or was revoked. Log in again in settings.',
          );
        }
        return _HardcoverSheetMessage(
          title: 'Track on Hardcover',
          subtitle: summary.title,
          message: 'Could not load Hardcover entry: ${describeAppError(error)}',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(hardcoverEntryProvider(bookId)),
        );
      },
      data: (HardcoverMediaTrackingInfo? info) {
        if (info == null) {
          return _HardcoverLoggedOutSheet(
            title: summary.title,
            message: auth.errorMessage != null
                ? 'Your Hardcover session expired or was revoked. Log in again in settings.'
                : 'Log in to Hardcover in settings to track this title.',
          );
        }
        return _HardcoverEntryForm(
          summary: summary,
          info: info,
          token: auth.token!,
        );
      },
    );
  }
}

void _openHardcoverTrackersSettings(BuildContext context) {
  final NavigatorState navigator = Navigator.of(context);
  navigator.pop();
  navigator.push(
    MaterialPageRoute<void>(builder: (_) => const TrackersScreen()),
  );
}

class _HardcoverSheetLoading extends StatelessWidget {
  const _HardcoverSheetLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 64),
      child: Center(child: ExpressiveLoader(contained: true)),
    );
  }
}

class _HardcoverLoggedOutSheet extends StatelessWidget {
  const _HardcoverLoggedOutSheet({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return _HardcoverSheetMessage(
      title: 'Track on Hardcover',
      subtitle: title,
      message: message,
      actionLabel: 'Go to settings',
      onAction: () => _openHardcoverTrackersSettings(context),
    );
  }
}

class _HardcoverSheetMessage extends StatelessWidget {
  const _HardcoverSheetMessage({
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

class _HardcoverEntryForm extends ConsumerStatefulWidget {
  const _HardcoverEntryForm({
    required this.summary,
    required this.info,
    required this.token,
  });

  final MediaSummary summary;
  final HardcoverMediaTrackingInfo info;
  final String token;

  @override
  ConsumerState<_HardcoverEntryForm> createState() =>
      _HardcoverEntryFormState();
}

class _HardcoverEntryFormState extends ConsumerState<_HardcoverEntryForm> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late HardcoverListStatus _status;
  late HardcoverPrivacySetting _privacySetting;
  late final TextEditingController _ratingController;
  late final TextEditingController _progressController;
  late final TextEditingController _readCountController;
  late final TextEditingController _reviewController;
  late final TextEditingController _notesController;
  DateTime? _startedDate;
  DateTime? _finishedDate;
  bool _reviewHasSpoilers = false;
  bool _busy = false;
  String? _actionError;

  bool get _hasExisting => widget.info.entry != null;

  @override
  void initState() {
    super.initState();
    final HardcoverMediaListEntry? entry = widget.info.entry;
    _status = entry?.status ?? HardcoverListStatus.wantToRead;
    _privacySetting = entry?.privacySetting ?? HardcoverPrivacySetting.public;
    _ratingController = TextEditingController(
      text: _formatRating(entry?.rating),
    );
    _progressController = TextEditingController(
      text: (entry?.progressPages ?? 0).toString(),
    );
    _readCountController = TextEditingController(
      text: (entry?.readCount ?? 0).toString(),
    );
    _reviewController = TextEditingController(text: entry?.review ?? '');
    _notesController = TextEditingController(text: entry?.privateNotes ?? '');
    _reviewHasSpoilers = entry?.reviewHasSpoilers ?? false;
    _startedDate = entry?.startedAt;
    _finishedDate = entry?.finishedAt;
  }

  String _formatRating(double? rating) {
    if (rating == null || rating <= 0) {
      return '';
    }
    return rating == rating.roundToDouble()
        ? rating.round().toString()
        : rating.toString();
  }

  @override
  void dispose() {
    _ratingController.dispose();
    _progressController.dispose();
    _readCountController.dispose();
    _reviewController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String heading = _hasExisting
        ? 'Edit Hardcover entry'
        : 'Track on Hardcover';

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
                  DropdownButtonFormField<HardcoverListStatus>(
                    initialValue: _status,
                    decoration: const InputDecoration(
                      labelText: 'Status',
                      isDense: true,
                    ),
                    items: [
                      for (final HardcoverListStatus status
                          in HardcoverListStatus.values)
                        DropdownMenuItem<HardcoverListStatus>(
                          value: status,
                          child: Text(status.label),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (HardcoverListStatus? value) {
                            if (value != null) {
                              setState(() => _status = value);
                            }
                          },
                  ),
                  const SizedBox(height: SuhamaSpacing.lg),
                  TextFormField(
                    controller: _ratingController,
                    enabled: !_busy,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.next,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Rating',
                      hintText: '0 to 5',
                      isDense: true,
                    ),
                    validator: _validateRating,
                  ),
                  const SizedBox(height: SuhamaSpacing.lg),
                  _CounterField(
                    controller: _progressController,
                    label: 'Pages read',
                    total: widget.info.totalProgress,
                    enabled: !_busy,
                    incrementTooltip: 'Add 1 page',
                    onIncrement: _incrementProgress,
                  ),
                  const SizedBox(height: SuhamaSpacing.lg),
                  TextFormField(
                    controller: _readCountController,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Read count',
                      isDense: true,
                    ),
                    validator: _validateWholeNumber,
                  ),
                  const SizedBox(height: SuhamaSpacing.lg),
                  _DateField(
                    label: 'Start date',
                    value: _startedDate,
                    enabled: !_busy,
                    pickTooltip: 'Pick start date',
                    clearTooltip: 'Clear start date',
                    onPick: () => _pickDate(start: true),
                    onClear: () => setState(() => _startedDate = null),
                  ),
                  const SizedBox(height: SuhamaSpacing.lg),
                  _DateField(
                    label: 'Finish date',
                    value: _finishedDate,
                    enabled: !_busy,
                    pickTooltip: 'Pick finish date',
                    clearTooltip: 'Clear finish date',
                    onPick: () => _pickDate(start: false),
                    onClear: () => setState(() => _finishedDate = null),
                  ),
                  const SizedBox(height: SuhamaSpacing.lg),
                  DropdownButtonFormField<HardcoverPrivacySetting>(
                    initialValue: _privacySetting,
                    decoration: const InputDecoration(
                      labelText: 'Privacy',
                      isDense: true,
                    ),
                    items: [
                      for (final HardcoverPrivacySetting setting
                          in HardcoverPrivacySetting.values)
                        DropdownMenuItem<HardcoverPrivacySetting>(
                          value: setting,
                          child: Text(setting.label),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (HardcoverPrivacySetting? value) {
                            if (value != null) {
                              setState(() => _privacySetting = value);
                            }
                          },
                  ),
                  const SizedBox(height: SuhamaSpacing.lg),
                  TextFormField(
                    controller: _reviewController,
                    enabled: !_busy,
                    minLines: 2,
                    maxLines: 5,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Review',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: SuhamaSpacing.sm),
                  Material(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: SuhamaRadii.xl,
                    clipBehavior: Clip.antiAlias,
                    child: SwitchListTile(
                      value: _reviewHasSpoilers,
                      title: const Text('Contains spoilers'),
                      subtitle: const Text(
                        'Mark review as containing spoilers',
                      ),
                      onChanged: _busy
                          ? null
                          : (bool value) {
                              setState(() => _reviewHasSpoilers = value);
                            },
                    ),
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
                      labelText: 'Private notes',
                      alignLabelWithHint: true,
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
                      transitionBuilder: _hardcoverEntryFadeScaleTransition,
                      child: _actionError == null
                          ? const SizedBox.shrink(
                              key: ValueKey<String>('hardcover-error-hidden'),
                            )
                          : Padding(
                              key: ValueKey<String>(
                                'hardcover-error-$_actionError',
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
                      transitionBuilder: _hardcoverEntryFadeScaleTransition,
                      child: _busy
                          ? const SizedBox(
                              key: ValueKey<String>('hardcover-saving'),
                              height: 22,
                              width: 22,
                              child: ExpressiveLoader(),
                            )
                          : const Text(
                              'Save',
                              key: ValueKey<String>('hardcover-save-idle'),
                            ),
                    ),
                  ),
                  if (_hasExisting) ...[
                    const SizedBox(height: SuhamaSpacing.sm),
                    OutlinedButton(
                      onPressed: _busy ? null : _confirmDelete,
                      child: const Text('Remove from Hardcover'),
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

  String? _validateRating(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    final double? parsed = double.tryParse(trimmed);
    if (parsed == null) {
      return 'Enter a valid rating';
    }
    if (parsed < 0 || parsed > 5) {
      return 'Enter a rating from 0 to 5';
    }
    if ((parsed * 2 - (parsed * 2).round()).abs() > 0.0001) {
      return 'Enter a rating in 0.5 increments';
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

  void _incrementProgress() {
    final int current = int.tryParse(_progressController.text.trim()) ?? 0;
    setState(() => _progressController.text = (current + 1).toString());
  }

  Future<void> _pickDate({required bool start}) async {
    final DateTime initial =
        (start ? _startedDate : _finishedDate) ?? DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      helpText: start ? 'Select start date' : 'Select finish date',
      cancelText: 'Cancel',
      confirmText: 'Select',
    );
    if (picked == null || !mounted) {
      return;
    }
    final DateTime date = DateTime(picked.year, picked.month, picked.day);
    setState(() {
      if (start) {
        _startedDate = date;
      } else {
        _finishedDate = date;
      }
    });
  }

  Future<void> _save() async {
    final FormState? form = _formKey.currentState;
    if (form == null || !form.validate()) {
      return;
    }
    final String ratingText = _ratingController.text.trim();
    final double? parsedRating = ratingText.isEmpty
        ? null
        : double.tryParse(ratingText);
    final double? rating = parsedRating != null && parsedRating > 0
        ? parsedRating
        : null;
    final int progress = int.parse(_progressController.text.trim());
    final int readCount = int.parse(_readCountController.text.trim());
    final String notes = _notesController.text.trim();
    final String review = _reviewController.text.trim();
    final HardcoverEntryDraft draft = HardcoverEntryDraft(
      id: widget.info.entry?.id,
      bookId: widget.info.bookId,
      status: _status,
      rating: rating,
      notes: notes.isEmpty ? null : notes,
      review: review.isEmpty ? null : review,
      reviewHasSpoilers: _reviewHasSpoilers,
      privacySetting: _privacySetting,
      progressPages: progress,
      readId: widget.info.entry?.readId,
      startedAt: _startedDate,
      finishedAt: _finishedDate,
      readCount: readCount,
    );
    setState(() {
      _busy = true;
      _actionError = null;
    });
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final HardcoverTrackerClient client = ref.read(
        hardcoverTrackerClientProvider,
      );
      await client.saveEntry(widget.token, draft);
      ref.invalidate(hardcoverEntryProvider(widget.info.bookId));
      ref.invalidate(hardcoverCollectionProvider);
      if (!mounted) {
        return;
      }
      final String message = _hasExisting
          ? 'Hardcover entry updated'
          : 'Saved to Hardcover';
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } on HardcoverAuthException {
      await ref.read(hardcoverAuthProvider.notifier).handleAuthRevoked();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _actionError =
            'Could not save Hardcover entry: ${describeAppError(error)}';
      });
    }
  }

  Future<void> _confirmDelete() async {
    final HardcoverMediaListEntry? entry = widget.info.entry;
    if (entry == null) {
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Remove from Hardcover?'),
          content: const Text(
            'This will remove the entry from your Hardcover account.',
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
      final HardcoverTrackerClient client = ref.read(
        hardcoverTrackerClientProvider,
      );
      await client.deleteEntry(widget.token, entry.id);
      ref.invalidate(hardcoverEntryProvider(widget.info.bookId));
      ref.invalidate(hardcoverCollectionProvider);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
      messenger.showSnackBar(
        const SnackBar(content: Text('Removed from Hardcover')),
      );
    } on HardcoverAuthException {
      await ref.read(hardcoverAuthProvider.notifier).handleAuthRevoked();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _actionError =
            'Could not remove Hardcover entry: ${describeAppError(error)}';
      });
    }
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.enabled,
    required this.pickTooltip,
    required this.clearTooltip,
    required this.onPick,
    required this.onClear,
  });

  final String label;
  final DateTime? value;
  final bool enabled;
  final String pickTooltip;
  final String clearTooltip;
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
                  tooltip: clearTooltip,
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
