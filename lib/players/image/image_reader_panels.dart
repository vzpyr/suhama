import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network.dart';
import 'image_page_model.dart';
import 'image_reader_settings.dart';
import 'manga_upscaler.dart';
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
    ),
  );
}

class ImageReaderSettingsSheet extends ConsumerStatefulWidget {
  const ImageReaderSettingsSheet({super.key});

  @override
  ConsumerState<ImageReaderSettingsSheet> createState() =>
      _ImageReaderSettingsSheetState();
}

class _ImageReaderSettingsSheetState
    extends ConsumerState<ImageReaderSettingsSheet> {
  MangaUpscaleModel? _downloadingModel;
  double _downloadProgress = 0;
  String? _downloadError;

  Future<void> _selectUpscaleModel(MangaUpscaleModel model) async {
    if (_downloadingModel != null) {
      return;
    }
    final ImageReaderSettingsNotifier notifier = ref.read(
      imageReaderSettingsProvider.notifier,
    );
    if (!model.isEnabled) {
      setState(() => _downloadError = null);
      await notifier.setUpscaleModel(model);
      return;
    }
    final MangaUpscalerService service = ref.read(mangaUpscalerServiceProvider);
    final bool downloaded = await service.isModelDownloaded(model);
    if (downloaded) {
      if (!mounted) {
        return;
      }
      setState(() => _downloadError = null);
      await notifier.setUpscaleModel(model);
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _downloadingModel = model;
      _downloadProgress = 0;
      _downloadError = null;
    });
    try {
      await service.downloadModel(
        model,
        onProgress: (double progress) {
          if (mounted) {
            setState(() => _downloadProgress = progress);
          }
        },
      );
      ref.invalidate(mangaUpscalerStorageProvider);
      if (!mounted) {
        return;
      }
      await notifier.setUpscaleModel(model);
    } catch (error) {
      if (mounted) {
        setState(() {
          _downloadError =
              'Could not download model: ${describeAppError(error)}';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _downloadingModel = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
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
                Text(
                  'Image upscaler',
                  style: text.labelLarge?.copyWith(color: scheme.primary),
                ),
                const SizedBox(height: 4),
                Text(
                  'Downloads a Waifu2x model on demand and skips already high-resolution pages',
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final MangaUpscaleModel model
                        in MangaUpscaleModel.values)
                      ChoiceChip(
                        label: Text(model.label),
                        selected: settings.upscaleModel == model,
                        showCheckmark: false,
                        chipAnimationStyle: SuhamaMotion.instant,
                        onSelected: _downloadingModel != null
                            ? null
                            : (_) => _selectUpscaleModel(model),
                      ),
                  ],
                ),
                AnimatedSize(
                  duration: SuhamaMotion.medium,
                  curve: SuhamaMotion.enter,
                  alignment: Alignment.topCenter,
                  child: AnimatedSwitcher(
                    duration: SuhamaMotion.fast,
                    switchInCurve: SuhamaMotion.enter,
                    switchOutCurve: SuhamaMotion.exit,
                    child: _downloadingModel == null
                        ? const SizedBox.shrink(
                            key: ValueKey<String>('upscale-download-idle'),
                          )
                        : Column(
                            key: ValueKey<String>(
                              'upscale-download-${_downloadingModel!.name}',
                            ),
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Downloading ${_downloadingModel!.label}',
                                      style: text.bodySmall?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${(_downloadProgress * 100).round()}%',
                                    style: text.labelSmall?.copyWith(
                                      color: scheme.primary,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: SuhamaRadii.pill,
                                child: LinearProgressIndicator(
                                  value: _downloadProgress > 0
                                      ? _downloadProgress
                                      : null,
                                ),
                              ),
                            ],
                          ),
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
                    child: _downloadError == null
                        ? const SizedBox.shrink(
                            key: ValueKey<String>('upscale-error-hidden'),
                          )
                        : Padding(
                            key: ValueKey<String>(
                              'upscale-error-$_downloadError',
                            ),
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              _downloadError!,
                              style: text.bodySmall?.copyWith(
                                color: scheme.error,
                              ),
                            ),
                          ),
                  ),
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

class ImageReaderSourceSheet extends StatelessWidget {
  const ImageReaderSourceSheet({
    super.key,
    required this.sources,
    required this.activeIndex,
    required this.onSelectSource,
  });

  final List<ReaderChapterSource> sources;
  final int activeIndex;
  final ValueChanged<int> onSelectSource;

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
            if (sources.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'No sources available',
                    style: text.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              _SettingsGroup(
                children: [
                  Text(
                    'Available sources',
                    style: text.labelLarge?.copyWith(color: scheme.primary),
                  ),
                  const SizedBox(height: 10),
                  for (int i = 0; i < sources.length; i++) ...[
                    _SourceOptionTile(
                      title: sources[i].label,
                      subtitle: [
                        _formatPageCount(sources[i].pages.length),
                        if (sources[i].description != null &&
                            sources[i].description!.trim().isNotEmpty)
                          sources[i].description!.trim(),
                      ].join(' · '),
                      selected: i == activeIndex,
                      onTap: () {
                        onSelectSource(i);
                        Navigator.of(context).pop();
                      },
                    ),
                    if (i < sources.length - 1) const SizedBox(height: 8),
                  ],
                ],
              ),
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
