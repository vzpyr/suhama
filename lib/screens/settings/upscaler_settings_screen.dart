import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network.dart';
import '../../players/image/image_reader_settings.dart';
import '../../players/image/manga_upscaler.dart';
import '../../theme/suhama_tokens.dart';
import 'settings_widgets.dart';

Widget _upscalerFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
      child: child,
    ),
  );
}

class UpscalerSettingsScreen extends ConsumerStatefulWidget {
  const UpscalerSettingsScreen({super.key});

  @override
  ConsumerState<UpscalerSettingsScreen> createState() =>
      _UpscalerSettingsScreenState();
}

class _UpscalerSettingsScreenState
    extends ConsumerState<UpscalerSettingsScreen> {
  MangaUpscaleModel? _downloadingModel;
  double _downloadProgress = 0;
  bool _busy = false;

  Future<void> _downloadModel(MangaUpscaleModel model) async {
    if (_busy || _downloadingModel != null) {
      return;
    }
    setState(() {
      _downloadingModel = model;
      _downloadProgress = 0;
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
      if (mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('Downloaded ${model.label}')));
      }
    } catch (error) {
      if (mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                'Could not download model: ${describeAppError(error)}',
              ),
            ),
          );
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

  @override
  Widget build(BuildContext context) {
    final AsyncValue<MangaUpscalerStorageInfo> storageAsync = ref.watch(
      mangaUpscalerStorageProvider,
    );
    final MangaUpscalerStorageInfo info =
        storageAsync.value ?? const MangaUpscalerStorageInfo();
    final MangaUpscaleModel activeModel = ref.watch(
      imageReaderSettingsProvider.select((settings) => settings.upscaleModel),
    );
    final List<MangaUpscaleModel> models = MangaUpscaleModel.downloadable;

    return Scaffold(
      appBar: AppBar(title: const Text('Manga upscaler')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          SuhamaSpacing.lg,
          SuhamaSpacing.sm,
          SuhamaSpacing.lg,
          SuhamaSpacing.xxxl,
        ),
        children: [
          const SettingsSectionHeader(title: 'Models'),
          SettingsGroup(
            children: [
              for (int i = 0; i < models.length; i++) ...[
                if (i > 0) const Divider(indent: 70, endIndent: 16),
                _buildModelRow(
                  models[i],
                  downloaded: info.isDownloaded(models[i]),
                  active: activeModel == models[i],
                ),
              ],
            ],
          ),
          const SizedBox(height: SuhamaSpacing.xxl),
          const SettingsSectionHeader(title: 'Storage'),
          SettingsGroup(
            children: [
              AnimatedOpacity(
                opacity:
                    !_busy && _downloadingModel == null && info.cacheBytes > 0
                    ? 1
                    : 0.45,
                duration: SuhamaMotion.fast,
                curve: SuhamaMotion.enter,
                child: SettingsRow(
                  icon: Icons.cleaning_services_outlined,
                  title: 'Clear upscaled cache',
                  subtitle: MangaUpscalerStorageInfo.formatBytes(
                    info.cacheBytes,
                  ),
                  onTap:
                      !_busy && _downloadingModel == null && info.cacheBytes > 0
                      ? _clearCache
                      : null,
                ),
              ),
              const Divider(indent: 70, endIndent: 16),
              AnimatedOpacity(
                opacity:
                    !_busy &&
                        _downloadingModel == null &&
                        info.downloadedModels.isNotEmpty
                    ? 1
                    : 0.45,
                duration: SuhamaMotion.fast,
                curve: SuhamaMotion.enter,
                child: SettingsRow(
                  icon: Icons.delete_outline_rounded,
                  title: 'Delete all models',
                  subtitle: MangaUpscalerStorageInfo.formatBytes(
                    info.modelsBytes,
                  ),
                  onTap:
                      !_busy &&
                          _downloadingModel == null &&
                          info.downloadedModels.isNotEmpty
                      ? _confirmDeleteAllModels
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildModelRow(
    MangaUpscaleModel model, {
    required bool downloaded,
    required bool active,
  }) {
    final bool isDownloading = _downloadingModel == model;
    final String sizeText = MangaUpscalerStorageInfo.formatBytes(
      model.approxBytes,
    );
    final String subtitle = isDownloading
        ? 'Downloading ${(_downloadProgress * 100).round()}%'
        : downloaded
        ? (active ? '$sizeText · Active' : '$sizeText · Downloaded')
        : '$sizeText · Not downloaded';

    return SettingsRow(
      icon: Icons.auto_awesome_outlined,
      title: model.label,
      subtitle: subtitle,
      trailing: AnimatedSwitcher(
        duration: SuhamaMotion.label,
        switchInCurve: SuhamaMotion.enter,
        switchOutCurve: SuhamaMotion.exit,
        transitionBuilder: _upscalerFadeScaleTransition,
        child: isDownloading
            ? const SizedBox(
                key: ValueKey<String>('downloading-model'),
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : downloaded
            ? IconButton(
                key: const ValueKey<String>('delete-model'),
                tooltip: 'Delete model',
                onPressed: _busy || _downloadingModel != null
                    ? null
                    : () => _deleteModel(model),
                icon: const Icon(Icons.delete_outline_rounded),
              )
            : IconButton(
                key: const ValueKey<String>('download-model'),
                tooltip: 'Download model',
                onPressed: _busy || _downloadingModel != null
                    ? null
                    : () => _downloadModel(model),
                icon: const Icon(Icons.download_rounded),
              ),
      ),
      onTap: isDownloading || _busy || _downloadingModel != null
          ? null
          : downloaded
          ? () => ref
                .read(imageReaderSettingsProvider.notifier)
                .setUpscaleModel(model)
          : () => _downloadModel(model),
    );
  }
}
