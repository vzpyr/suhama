import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/enums.dart';
import '../core/formatters.dart';
import '../core/models.dart';
import 'library_models.dart';
import '../theme/suhama_tokens.dart';

class LibrarySheetResult {
  const LibrarySheetResult.saved(this.entry) : removed = false;

  const LibrarySheetResult.removed() : entry = null, removed = true;

  final LibraryEntry? entry;
  final bool removed;
}

Future<LibrarySheetResult?> showLibraryEntrySheet(
  BuildContext context, {
  required MediaSummary summary,
  LibraryEntry? existing,
}) {
  return showModalBottomSheet<LibrarySheetResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext sheetContext) {
      final Size size = MediaQuery.sizeOf(sheetContext);
      final double keyboardInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
      final double maxHeight = (size.height - keyboardInset) * 0.92;
      return Padding(
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: LibraryEntrySheet(summary: summary, existing: existing),
        ),
      );
    },
  );
}

class LibraryEntrySheet extends StatefulWidget {
  const LibraryEntrySheet({super.key, required this.summary, this.existing});

  final MediaSummary summary;
  final LibraryEntry? existing;

  @override
  State<LibraryEntrySheet> createState() => _LibraryEntrySheetState();
}

class _LibraryEntrySheetState extends State<LibraryEntrySheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final MediaDomain _domain;
  late final bool _isMovie;
  late final List<LibraryTrackingStatus> _allowedStatuses;
  late LibraryTrackingStatus _status;
  late final TextEditingController _ratingController;
  late final TextEditingController _progressController;
  late final TextEditingController _progressVolumesController;
  late final TextEditingController _repeatCountController;
  late final TextEditingController _notesController;
  String? _startedAt;
  String? _completedAt;

  bool get _showProgress => LibraryFieldRules.showProgress(isMovie: _isMovie);

  bool get _showProgressVolumes =>
      LibraryFieldRules.showProgressVolumes(_domain, isMovie: _isMovie);

  bool get _showStartedAt => LibraryFieldRules.showStartedAt(isMovie: _isMovie);

  bool get _showRepeatCount =>
      LibraryFieldRules.showRepeatCount(isMovie: _isMovie);

  String get _progressLabel => _domain.medium == MediaMedium.video
      ? 'Episodes watched'
      : 'Chapters read';

  String get _repeatCountLabel =>
      _domain.medium == MediaMedium.video ? 'Rewatches' : 'Rereads';

  String get _completedAtLabel => _isMovie ? 'Watched date' : 'Finish date';

  @override
  void initState() {
    super.initState();
    final LibraryEntry? existing = widget.existing;
    _domain = existing?.domain ?? widget.summary.domain;
    _isMovie = existing?.isMovie ?? widget.summary.isMovie;
    _allowedStatuses = LibraryFieldRules.allowedStatuses(isMovie: _isMovie);
    final LibraryTracking tracking =
        existing?.tracking ?? const LibraryTracking();
    _status = _allowedStatuses.contains(tracking.status)
        ? tracking.status
        : _allowedStatuses.first;
    _ratingController = TextEditingController(
      text: tracking.rating?.toString() ?? '',
    );
    _progressController = TextEditingController(
      text: tracking.progress.toString(),
    );
    _progressVolumesController = TextEditingController(
      text: tracking.progressVolumes?.toString() ?? '',
    );
    _repeatCountController = TextEditingController(
      text: tracking.repeatCount.toString(),
    );
    _notesController = TextEditingController(text: tracking.notes ?? '');
    _startedAt = _showStartedAt ? tracking.startedAt : null;
    _completedAt = tracking.completedAt;
  }

  @override
  void dispose() {
    _ratingController.dispose();
    _progressController.dispose();
    _progressVolumesController.dispose();
    _repeatCountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String heading = widget.existing == null
        ? 'Add to library'
        : 'Edit library entry';
    final String mediaTitle = widget.existing?.title ?? widget.summary.title;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 10, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(heading, style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 2),
                    Text(
                      mediaTitle,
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
        ),
        const Divider(height: 1),
        Flexible(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<LibraryTrackingStatus>(
                    initialValue: _status,
                    decoration: const InputDecoration(
                      labelText: 'Status',
                      isDense: true,
                    ),
                    items: [
                      for (final LibraryTrackingStatus status
                          in _allowedStatuses)
                        DropdownMenuItem<LibraryTrackingStatus>(
                          value: status,
                          child: Text(status.labelFor(_domain)),
                        ),
                    ],
                    onChanged: (LibraryTrackingStatus? value) {
                      if (value != null) {
                        setState(() => _status = value);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _ratingController,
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
                      if (parsed == null ||
                          parsed < libraryMinRating ||
                          parsed > libraryMaxRating) {
                        return 'Enter a rating from 1 to 10';
                      }
                      return null;
                    },
                  ),
                  if (_showProgress) ...[
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _progressController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: _progressLabel,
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
                  ],
                  if (_showProgressVolumes) ...[
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _progressVolumesController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Volumes read',
                        isDense: true,
                      ),
                      validator: (String? value) {
                        final String trimmed = value?.trim() ?? '';
                        if (trimmed.isEmpty) {
                          return null;
                        }
                        final int? parsed = int.tryParse(trimmed);
                        if (parsed == null || parsed < 0) {
                          return 'Enter a whole number of 0 or more';
                        }
                        return null;
                      },
                    ),
                  ],
                  if (_showStartedAt) ...[
                    const SizedBox(height: 14),
                    _LibraryDateField(
                      label: 'Start date',
                      value: _startedAt,
                      onTap: () => _pickDate(isStart: true),
                      onClear: () => setState(() => _startedAt = null),
                    ),
                  ],
                  const SizedBox(height: 14),
                  _LibraryDateField(
                    label: _completedAtLabel,
                    value: _completedAt,
                    onTap: () => _pickDate(isStart: false),
                    onClear: () => setState(() => _completedAt = null),
                  ),
                  if (_showRepeatCount) ...[
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _repeatCountController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: _repeatCountLabel,
                        isDense: true,
                      ),
                      validator: (String? value) {
                        final int? parsed = int.tryParse(value?.trim() ?? '');
                        if (parsed == null ||
                            parsed < 0 ||
                            parsed > libraryMaxRepeatCount) {
                          return 'Enter a whole number from 0 to 9999';
                        }
                        return null;
                      },
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _notesController,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: libraryMaxNotesLength,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Notes',
                      alignLabelWithHint: true,
                    ),
                    validator: (String? value) {
                      if ((value ?? '').length > libraryMaxNotesLength) {
                        return 'Notes must be 2000 characters or fewer';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: _save, child: const Text('Save')),
                  if (widget.existing != null) ...[
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: _confirmRemove,
                      child: const Text('Remove from library'),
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

  Future<void> _pickDate({required bool isStart}) async {
    final String? current = isStart ? _startedAt : _completedAt;
    final DateTime now = DateTime.now();
    final DateTime initial = parseLibraryDate(current) ?? now;
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      helpText: isStart
          ? 'Select start date'
          : _isMovie
          ? 'Select watched date'
          : 'Select finish date',
      cancelText: 'Cancel',
      confirmText: 'Select',
    );
    if (picked == null || !mounted) {
      return;
    }
    final String value = formatLibraryDate(picked);
    setState(() {
      if (isStart) {
        _startedAt = value;
      } else {
        _completedAt = value;
      }
    });
  }

  LibraryTracking _buildTracking() {
    final String ratingText = _ratingController.text.trim();
    final int? rating = ratingText.isEmpty ? null : int.parse(ratingText);
    final int progress = _isMovie
        ? 0
        : int.parse(_progressController.text.trim());
    final String volumesText = _progressVolumesController.text.trim();
    final int? progressVolumes = _showProgressVolumes && volumesText.isNotEmpty
        ? int.parse(volumesText)
        : null;
    final int repeatCount = _isMovie
        ? 0
        : int.parse(_repeatCountController.text.trim());
    final String notesRaw = _notesController.text;
    final String? notes = notesRaw.trim().isEmpty ? null : notesRaw;
    return LibraryTracking(
      status: _status,
      rating: rating,
      progress: progress,
      progressVolumes: progressVolumes,
      startedAt: _showStartedAt ? _startedAt : null,
      completedAt: _completedAt,
      repeatCount: repeatCount,
      notes: notes,
    );
  }

  void _save() {
    final FormState? form = _formKey.currentState;
    if (form == null || !form.validate()) {
      return;
    }
    final LibraryTracking tracking = _buildTracking();
    final LibraryEntry? existing = widget.existing;
    final LibraryEntry entry;
    if (existing != null) {
      entry = existing.copyWith(tracking: tracking);
    } else {
      final DateTime now = DateTime.now().toUtc();
      final MediaSummary summary = widget.summary;
      entry = LibraryEntry(
        domain: summary.domain,
        provider: summary.provider,
        catalogId: summary.id,
        title: summary.title,
        coverUrl: summary.coverUrl,
        bannerUrl: summary.bannerUrl,
        overview: summary.overview,
        genres: summary.genres,
        format: summary.format,
        catalogStatus: summary.status,
        catalogScore: summary.score,
        year: summary.year,
        isMovie: summary.isMovie,
        mediaTypeTag: summary.mediaTypeTag,
        createdAt: now,
        updatedAt: now,
        tracking: tracking,
      );
    }
    final String? error = validateLibraryEntry(entry);
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    Navigator.of(context).pop(LibrarySheetResult.saved(entry));
  }

  Future<void> _confirmRemove() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Remove from library?'),
          content: const Text(
            'This will remove the entry from your local library.',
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
    Navigator.of(context).pop(const LibrarySheetResult.removed());
  }
}

class _LibraryDateField extends StatelessWidget {
  const _LibraryDateField({
    required this.label,
    required this.value,
    required this.onTap,
    required this.onClear,
  });

  final String label;
  final String? value;
  final VoidCallback onTap;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DateTime? parsed = parseLibraryDate(value);
    final String display = parsed == null ? '' : AppFormatters.date(parsed);
    return InkWell(
      onTap: onTap,
      borderRadius: SuhamaRadii.xs,
      child: InputDecorator(
        isEmpty: value == null,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          suffixIcon: value != null
              ? IconButton(
                  tooltip: 'Clear ${label.toLowerCase()}',
                  onPressed: onClear,
                  icon: const Icon(Icons.close_rounded),
                )
              : const Icon(Icons.calendar_today_outlined),
        ),
        child: display.isEmpty
            ? const SizedBox.shrink()
            : Text(display, style: theme.textTheme.bodyLarge),
      ),
    );
  }
}
