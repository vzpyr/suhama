import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'image_page_model.dart';
import 'image_reader_settings.dart';
import '../../theme/suhama_tokens.dart';

Future<void> showImageReaderSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext sheetContext) => const ImageReaderSettingsSheet(),
  );
}

Future<void> showImageReaderSourceSheet(
  BuildContext context, {
  required List<ReaderChapterSource> sources,
  required int activeIndex,
  required ValueChanged<int> onSelectSource,
  required ValueChanged<ReaderChapterSource> onAddSource,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext sheetContext) => ImageReaderSourceSheet(
      sources: sources,
      activeIndex: activeIndex,
      onSelectSource: onSelectSource,
      onAddSource: onAddSource,
    ),
  );
}

class ImageReaderSettingsSheet extends ConsumerWidget {
  const ImageReaderSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ImageReaderSettings settings = ref.watch(imageReaderSettingsProvider);
    final ImageReaderSettingsNotifier notifier = ref.read(
      imageReaderSettingsProvider.notifier,
    );
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final bool isContinuous =
        settings.layoutMode == ReaderLayoutMode.continuous;

    return _ReaderModalShell(
      title: 'Reader settings',
      child: Flexible(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            _SettingsGroup(
              children: [
                Text(
                  'Reading direction',
                  style: text.labelLarge?.copyWith(color: scheme.primary),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final ReaderDirection direction
                        in ReaderDirection.values)
                      ChoiceChip(
                        label: Text(direction.label),
                        selected: settings.direction == direction,
                        showCheckmark: false,
                        chipAnimationStyle: SuhamaMotion.instant,
                        onSelected: (_) => notifier.setDirection(direction),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'Layout mode',
                  style: text.labelLarge?.copyWith(color: scheme.primary),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ReaderLayoutMode>(
                    showSelectedIcon: false,
                    segments: [
                      for (final ReaderLayoutMode mode
                          in ReaderLayoutMode.values)
                        ButtonSegment<ReaderLayoutMode>(
                          value: mode,
                          label: Text(mode.label),
                        ),
                    ],
                    selected: {settings.layoutMode},
                    onSelectionChanged: (Set<ReaderLayoutMode> selection) {
                      if (selection.isNotEmpty) {
                        notifier.setLayoutMode(selection.first);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Fit mode',
                  style: text.labelLarge?.copyWith(color: scheme.primary),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final ReaderFitMode mode in ReaderFitMode.values)
                      ChoiceChip(
                        label: Text(mode.label),
                        selected: settings.fitMode == mode,
                        showCheckmark: false,
                        chipAnimationStyle: SuhamaMotion.instant,
                        onSelected: (_) => notifier.setFitMode(mode),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'Background fill',
                  style: text.labelLarge?.copyWith(color: scheme.primary),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ReaderBackground>(
                    showSelectedIcon: false,
                    segments: [
                      for (final ReaderBackground bg in ReaderBackground.values)
                        ButtonSegment<ReaderBackground>(
                          value: bg,
                          label: Text(bg.label),
                        ),
                    ],
                    selected: {settings.background},
                    onSelectionChanged: (Set<ReaderBackground> selection) {
                      if (selection.isNotEmpty) {
                        notifier.setBackground(selection.first);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 12),
                const Divider(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Invert colors'),
                  subtitle: const Text('Reverse colors on page images'),
                  value: settings.invertColors,
                  onChanged: notifier.setInvertColors,
                ),
              ],
            ),
            const SizedBox(height: 12),
            _SettingsGroup(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Double page'),
                  subtitle: const Text(
                    'Activates when paged, horizontal, and wide enough',
                  ),
                  value: settings.doublePage,
                  onChanged: notifier.setDoublePage,
                ),
                const Divider(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Preload pages',
                        style: text.bodyLarge?.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    Text(
                      '${settings.preloadCount}',
                      style: text.labelLarge?.copyWith(
                        color: scheme.primary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: settings.preloadCount.toDouble().clamp(1.0, 8.0),
                  min: 1,
                  max: 8,
                  divisions: 7,
                  label: '${settings.preloadCount}',
                  onChanged: (double value) =>
                      notifier.setPreloadCount(value.round()),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Page spacing',
                        style: text.bodyLarge?.copyWith(
                          color: isContinuous
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Text(
                      '${settings.pageGap.round()} dp',
                      style: text.labelLarge?.copyWith(
                        color: isContinuous
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: settings.pageGap.clamp(0.0, 32.0),
                  min: 0,
                  max: 32,
                  divisions: 16,
                  label: '${settings.pageGap.round()} dp',
                  onChanged: isContinuous
                      ? (double value) =>
                            notifier.setPageGap((value / 2).round() * 2.0)
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 12),
            _SettingsGroup(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Page counter pill'),
                  subtitle: const Text(
                    'Show current page when bars are hidden',
                  ),
                  value: settings.showPageCounter,
                  onChanged: notifier.setShowPageCounter,
                ),
                const Divider(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Keep screen on'),
                  subtitle: const Text(
                    'Prevent display from sleeping while reading',
                  ),
                  value: settings.keepScreenOn,
                  onChanged: notifier.setKeepScreenOn,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ImageReaderSourceSheet extends StatefulWidget {
  const ImageReaderSourceSheet({
    super.key,
    required this.sources,
    required this.activeIndex,
    required this.onSelectSource,
    required this.onAddSource,
  });

  final List<ReaderChapterSource> sources;
  final int activeIndex;
  final ValueChanged<int> onSelectSource;
  final ValueChanged<ReaderChapterSource> onAddSource;

  @override
  State<ImageReaderSourceSheet> createState() => _ImageReaderSourceSheetState();
}

class _ImageReaderSourceSheetState extends State<ImageReaderSourceSheet> {
  bool _busy = false;
  String? _statusError;

  Future<void> _openCbzArchive() async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
      _statusError = null;
    });

    try {
      final PlatformFile? file = await FilePicker.pickFile(
        dialogTitle: 'Select CBZ archive',
        type: FileType.custom,
        allowedExtensions: const ['cbz', 'zip'],
      );
      final String? path = file?.path;
      if (path == null || path.isEmpty) {
        if (mounted) {
          setState(() => _busy = false);
        }
        return;
      }

      final List<MangaPageSource> pages = await loadCbzPages(path);
      if (!mounted) {
        return;
      }
      if (pages.isEmpty) {
        setState(() {
          _busy = false;
          _statusError = 'No images found in archive';
        });
        return;
      }

      final String label = file?.name.isNotEmpty == true
          ? file!.name
          : 'CBZ archive';
      widget.onAddSource(
        ReaderChapterSource(
          label: label,
          description: 'Local archive',
          pages: pages,
        ),
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _statusError = 'Could not open archive: $error';
      });
    }
  }

  Future<void> _openImages() async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
      _statusError = null;
    });

    try {
      final List<PlatformFile> files = await FilePicker.pickFiles(
        dialogTitle: 'Select images',
        type: FileType.image,
      );
      final List<PlatformFile> validFiles = files
          .where((file) => file.path != null && file.path!.isNotEmpty)
          .toList();
      if (validFiles.isEmpty) {
        if (mounted) {
          setState(() => _busy = false);
        }
        return;
      }

      validFiles.sort((a, b) => compareNaturalNames(a.name, b.name));
      final List<MangaPageSource> pages = [
        for (int i = 0; i < validFiles.length; i++)
          MangaPageSource.file(
            id: 'local_${DateTime.now().microsecondsSinceEpoch}_$i',
            uri: validFiles[i].path!,
          ),
      ];
      final String label = validFiles.length == 1
          ? validFiles.first.name
          : 'Local images';

      if (!mounted) {
        return;
      }
      widget.onAddSource(
        ReaderChapterSource(
          label: label,
          description: 'Selected from device',
          pages: pages,
        ),
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _statusError = 'Could not open images: $error';
      });
    }
  }

  String _formatPageCount(int count) {
    return count == 1 ? '1 page' : '$count pages';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;

    return _ReaderModalShell(
      title: 'Source',
      child: Flexible(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            if (widget.sources.isNotEmpty) ...[
              _SettingsGroup(
                children: [
                  Text(
                    'Available sources',
                    style: text.labelLarge?.copyWith(color: scheme.primary),
                  ),
                  const SizedBox(height: 10),
                  for (int i = 0; i < widget.sources.length; i++) ...[
                    _SourceOptionTile(
                      title: widget.sources[i].label,
                      subtitle: [
                        _formatPageCount(widget.sources[i].pages.length),
                        if (widget.sources[i].description != null &&
                            widget.sources[i].description!.trim().isNotEmpty)
                          widget.sources[i].description!.trim(),
                      ].join(' · '),
                      selected: i == widget.activeIndex,
                      onTap: _busy
                          ? null
                          : () {
                              widget.onSelectSource(i);
                              Navigator.of(context).pop();
                            },
                    ),
                    if (i < widget.sources.length - 1)
                      const SizedBox(height: 8),
                  ],
                ],
              ),
              const SizedBox(height: 12),
            ],
            _SettingsGroup(
              children: [
                Text(
                  'Open local files',
                  style: text.labelLarge?.copyWith(color: scheme.primary),
                ),
                const SizedBox(height: 10),
                _SourceActionTile(
                  icon: Icons.folder_zip_rounded,
                  title: 'Open CBZ archive',
                  subtitle: 'Extract and read a CBZ or ZIP file',
                  onTap: _busy ? null : _openCbzArchive,
                ),
                const SizedBox(height: 8),
                _SourceActionTile(
                  icon: Icons.photo_library_rounded,
                  title: 'Open images',
                  subtitle: 'Select one or more image files',
                  onTap: _busy ? null : _openImages,
                ),
              ],
            ),
            if (_busy) ...[
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Loading pages',
                    style: text.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
            if (_statusError != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: SuhamaRadii.md,
                ),
                child: Text(
                  _statusError!,
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onErrorContainer,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReaderModalShell extends StatelessWidget {
  const _ReaderModalShell({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;
    final double maxHeight = MediaQuery.sizeOf(context).height * 0.86;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: SuhamaRadii.sheet,
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 4),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: SuhamaRadii.pill,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: text.titleLarge?.copyWith(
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
            child,
          ],
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: SuhamaRadii.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

class _SourceOptionTile extends StatelessWidget {
  const _SourceOptionTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;

    return Material(
      color: selected
          ? scheme.secondaryContainer
          : scheme.surfaceContainerHighest.withValues(alpha: 0.6),
      borderRadius: SuhamaRadii.md,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(
                        color: selected
                            ? scheme.onSecondaryContainer
                            : scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(
                        color: selected
                            ? scheme.onSecondaryContainer.withValues(alpha: 0.8)
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.check_circle_rounded,
                  size: 20,
                  color: scheme.primary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceActionTile extends StatelessWidget {
  const _SourceActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextTheme text = theme.textTheme;

    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
      borderRadius: SuhamaRadii.md,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: SuhamaRadii.sm,
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 20, color: scheme.onPrimaryContainer),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: text.titleSmall?.copyWith(color: scheme.onSurface),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
