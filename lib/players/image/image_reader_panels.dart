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
  bool _busy = false;
  String? _downloadError;

  Future<void> _selectUpscaleModel(MangaUpscaleModel model) async {
    if (_busy || _downloadingModel != null) {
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
    if (!mounted) {
      return;
    }
    if (downloaded) {
      setState(() => _downloadError = null);
      await notifier.setUpscaleModel(model);
      return;
    }
    await _downloadModel(model, activate: true);
  }

  Future<void> _downloadModel(
    MangaUpscaleModel model, {
    required bool activate,
  }) async {
    if (_busy || _downloadingModel != null || !model.isEnabled) {
      return;
    }
    setState(() {
      _downloadingModel = model;
      _downloadProgress = 0;
      _downloadError = null;
    });
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(mangaUpscalerServiceProvider)
          .downloadModel(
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
      if (activate) {
        await ref
            .read(imageReaderSettingsProvider.notifier)
            .setUpscaleModel(model);
      }
      if (mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('Downloaded ${model.label}')));
      }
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

  Future<void> _deleteModel(MangaUpscaleModel model) async {
    if (_busy || _downloadingModel != null) {
      return;
    }
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(mangaUpscalerServiceProvider).deleteModel(model);
      if (ref.read(imageReaderSettingsProvider).upscaleModel == model) {
        await ref
            .read(imageReaderSettingsProvider.notifier)
            .setUpscaleModel(MangaUpscaleModel.off);
      }
      ref.invalidate(mangaUpscalerStorageProvider);
      if (mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('Deleted ${model.label}')));
      }
    } catch (error) {
      if (mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                'Could not delete model: ${describeAppError(error)}',
              ),
            ),
          );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _confirmDeleteAllModels() async {
    if (_busy || _downloadingModel != null) {
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Delete all models?'),
        content: const Text(
          'This removes every downloaded Waifu2x model and turns off the manga upscaler.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(mangaUpscalerServiceProvider).deleteAllModels();
      await ref
          .read(imageReaderSettingsProvider.notifier)
          .setUpscaleModel(MangaUpscaleModel.off);
      ref.invalidate(mangaUpscalerStorageProvider);
      if (mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Deleted downloaded models')),
          );
      }
    } catch (error) {
      if (mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                'Could not delete models: ${describeAppError(error)}',
              ),
            ),
          );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _clearCache() async {
    if (_busy || _downloadingModel != null) {
      return;
    }
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(mangaUpscalerServiceProvider).clearCache();
      ref.invalidate(mangaUpscalerStorageProvider);
      if (mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Upscaled cache cleared')),
          );
      }
    } catch (error) {
      if (mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                'Could not clear cache: ${describeAppError(error)}',
              ),
            ),
          );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  String _upscaleSubtitle(
    MangaUpscaleModel model, {
    required bool downloaded,
    required bool active,
  }) {
    final bool isDownloading = _downloadingModel == model;
    final String sizeText = MangaUpscalerStorageInfo.formatBytes(
      model.approxBytes,
    );
    if (isDownloading) {
      return 'Downloading ${(_downloadProgress * 100).round()}%';
    }
    if (downloaded) {
      return active ? '$sizeText · Active' : '$sizeText · Downloaded';
    }
    return '$sizeText · Not downloaded';
  }

  Widget? _buildUpscaleTrailing(
    MangaUpscaleModel model, {
    required bool downloaded,
  }) {
    if (_downloadingModel == model) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    final bool disabled = _busy || _downloadingModel != null;
    if (downloaded) {
      return IconButton(
        tooltip: 'Delete model',
        onPressed: disabled ? null : () => _deleteModel(model),
        icon: const Icon(Icons.delete_outline_rounded),
      );
    }
    return IconButton(
      tooltip: 'Download model',
      onPressed: disabled ? null : () => _downloadModel(model, activate: false),
      icon: const Icon(Icons.download_rounded),
    );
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
    final MangaUpscalerStorageInfo storageInfo =
        ref.watch(mangaUpscalerStorageProvider).value ??
        const MangaUpscalerStorageInfo();
    final List<MangaUpscaleModel> downloadableUpscaleModels =
        MangaUpscaleModel.downloadable;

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
                const SizedBox(height: 8),
                _UpscaleOptionTile(
                  title: MangaUpscaleModel.off.label,
                  subtitle: MangaUpscaleModel.off.description,
                  active: settings.upscaleModel == MangaUpscaleModel.off,
                  onTap: _busy || _downloadingModel != null
                      ? null
                      : () => _selectUpscaleModel(MangaUpscaleModel.off),
                ),
                for (final MangaUpscaleModel model
                    in downloadableUpscaleModels) ...[
                  const Divider(height: 1),
                  _UpscaleOptionTile(
                    title: model.label,
                    subtitle: _upscaleSubtitle(
                      model,
                      downloaded: storageInfo.isDownloaded(model),
                      active: settings.upscaleModel == model,
                    ),
                    active: settings.upscaleModel == model,
                    onTap: _busy || _downloadingModel != null
                        ? null
                        : () => _selectUpscaleModel(model),
                    trailing: _buildUpscaleTrailing(
                      model,
                      downloaded: storageInfo.isDownloaded(model),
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
                const Divider(height: 20),
                _ReaderActionTile(
                  icon: Icons.cleaning_services_outlined,
                  title: 'Clear upscaled cache',
                  subtitle: MangaUpscalerStorageInfo.formatBytes(
                    storageInfo.cacheBytes,
                  ),
                  enabled:
                      !_busy &&
                      _downloadingModel == null &&
                      storageInfo.cacheBytes > 0,
                  onTap: _clearCache,
                ),
                const Divider(height: 1),
                _ReaderActionTile(
                  icon: Icons.delete_outline_rounded,
                  title: 'Delete all models',
                  subtitle: MangaUpscalerStorageInfo.formatBytes(
                    storageInfo.modelsBytes,
                  ),
                  enabled:
                      !_busy &&
                      _downloadingModel == null &&
                      storageInfo.downloadedModels.isNotEmpty,
                  onTap: _confirmDeleteAllModels,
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
                        if (sources[i].isLoaded)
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

class _UpscaleOptionTile extends StatelessWidget {
  const _UpscaleOptionTile({
    required this.title,
    required this.subtitle,
    required this.active,
    required this.onTap,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final bool active;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        active
            ? Icons.radio_button_checked_rounded
            : Icons.radio_button_unchecked_rounded,
        color: active ? scheme.primary : scheme.onSurfaceVariant,
      ),
      title: Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(
          color: active ? scheme.primary : scheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      trailing: trailing,
      onTap: onTap,
    );
  }
}

class _ReaderActionTile extends StatelessWidget {
  const _ReaderActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return AnimatedOpacity(
      opacity: enabled ? 1 : 0.45,
      duration: SuhamaMotion.fast,
      curve: SuhamaMotion.enter,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: scheme.onSurfaceVariant),
        title: Text(title, style: theme.textTheme.titleMedium),
        subtitle: Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        onTap: enabled ? onTap : null,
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
    return Material(
      color: scheme.surfaceContainer,
      borderRadius: SuhamaRadii.lg,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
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
