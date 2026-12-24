import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as image;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network.dart';
import 'image_page_model.dart';

const String _modelsBaseUrl =
    'https://raw.githubusercontent.com/nihui/waifu2x-ncnn-vulkan/master/models';

const MethodChannel _upscalerChannel = MethodChannel('me.suhama/upscaler');

enum MangaUpscaleModel {
  off(
    label: 'Off',
    description: 'Use standard image scaling',
    modelDir: null,
    filePrefix: null,
    prepadding: 0,
  ),
  upconv7Fast(
    label: 'Waifu2x fast',
    description: 'Fast 2× upscale for manga',
    modelDir: 'models-upconv_7_anime_style_art_rgb',
    filePrefix: 'scale2.0x_model',
    prepadding: 7,
    approxBytes: 1107295,
  ),
  cunetClean(
    label: 'Waifu2x clean',
    description: '2× CUNet upscale for clean digital manga',
    modelDir: 'models-cunet',
    filePrefix: 'scale2.0x_model',
    prepadding: 18,
    approxBytes: 2783649,
  ),
  cunetDenoise(
    label: 'Waifu2x denoise',
    description: 'Light denoise and 2× CUNet upscale',
    modelDir: 'models-cunet',
    filePrefix: 'noise1_scale2.0x_model',
    prepadding: 18,
    approxBytes: 2783649,
  );

  const MangaUpscaleModel({
    required this.label,
    required this.description,
    required this.modelDir,
    required this.filePrefix,
    required this.prepadding,
    this.approxBytes = 0,
  });

  final String label;
  final String description;
  final String? modelDir;
  final String? filePrefix;
  final int prepadding;
  final int approxBytes;

  bool get isEnabled => modelDir != null && filePrefix != null;

  bool get isSupportedOnCurrentPlatform =>
      this == MangaUpscaleModel.off || isEnabled;

  String? get paramFileName => isEnabled ? '${name}_$filePrefix.param' : null;
  String? get binFileName => isEnabled ? '${name}_$filePrefix.bin' : null;

  String? get paramUrl =>
      isEnabled ? '$_modelsBaseUrl/$modelDir/$filePrefix.param' : null;
  String? get binUrl =>
      isEnabled ? '$_modelsBaseUrl/$modelDir/$filePrefix.bin' : null;

  static List<MangaUpscaleModel> get downloadable => const [
    MangaUpscaleModel.upconv7Fast,
    MangaUpscaleModel.cunetClean,
    MangaUpscaleModel.cunetDenoise,
  ];

  static MangaUpscaleModel fromName(String? value) {
    for (final MangaUpscaleModel model in MangaUpscaleModel.values) {
      if (model.name == value) {
        return model;
      }
    }
    return MangaUpscaleModel.off;
  }
}

class MangaUpscalerStorageInfo {
  const MangaUpscalerStorageInfo({
    this.downloadedModels = const {},
    this.modelsBytes = 0,
    this.cacheBytes = 0,
  });

  final Set<MangaUpscaleModel> downloadedModels;
  final int modelsBytes;
  final int cacheBytes;

  bool isDownloaded(MangaUpscaleModel model) =>
      model == MangaUpscaleModel.off || downloadedModels.contains(model);

  static String formatBytes(int bytes) {
    if (bytes <= 0) {
      return '0 B';
    }
    if (bytes < 1024) {
      return '$bytes B';
    }
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(bytes < 10 * 1024 ? 1 : 0)} kB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

String mangaChapterCacheKey({
  required String title,
  required String sourceLabel,
  required List<MangaPageSource> pages,
}) {
  final String payload = jsonEncode({
    'title': title,
    'source': sourceLabel,
    'pages': [
      for (final MangaPageSource page in pages)
        {'id': page.id, 'kind': page.kind.name, 'uri': page.uri},
    ],
  });
  return sha256.convert(utf8.encode(payload)).toString();
}

class MangaUpscalerService {
  MangaUpscalerService({
    Future<Directory> Function()? supportDirProvider,
    Future<Directory> Function()? tempDirProvider,
  }) : _supportDirProvider =
           supportDirProvider ?? getApplicationSupportDirectory,
       _tempDirProvider = tempDirProvider ?? getTemporaryDirectory;

  static const String _chapterCacheKeyPref = 'upscaler_cache_chapter';
  static const String _modelCacheKeyPref = 'upscaler_cache_model';

  final Future<Directory> Function() _supportDirProvider;
  final Future<Directory> Function() _tempDirProvider;
  final Map<String, Future<String?>> _inFlight = {};
  final Set<String> _skippedKeys = {};
  int _cacheGeneration = 0;

  Future<Directory> _modelsDir() async {
    final Directory root = await _supportDirProvider();
    return Directory('${root.path}/models');
  }

  Future<Directory> _cacheDir() async {
    final Directory root = await _tempDirProvider();
    return Directory('${root.path}/upscaler/outputs');
  }

  Future<Directory> _inputsDir() async {
    final Directory root = await _tempDirProvider();
    return Directory('${root.path}/upscaler/inputs');
  }

  Future<File> paramFile(MangaUpscaleModel model) async {
    final Directory dir = await _modelsDir();
    return File('${dir.path}/${model.paramFileName}');
  }

  Future<File> binFile(MangaUpscaleModel model) async {
    final Directory dir = await _modelsDir();
    return File('${dir.path}/${model.binFileName}');
  }

  Future<bool> isModelDownloaded(MangaUpscaleModel model) async {
    if (!model.isSupportedOnCurrentPlatform) {
      return false;
    }
    if (model == MangaUpscaleModel.off) {
      return true;
    }
    final File param = await paramFile(model);
    final File bin = await binFile(model);
    if (!await param.exists() || !await bin.exists()) {
      return false;
    }
    return (await param.length()) > 0 && (await bin.length()) > 0;
  }

  Future<MangaUpscalerStorageInfo> inspectStorage() async {
    final Set<MangaUpscaleModel> downloaded = {};
    int modelsBytes = 0;
    for (final MangaUpscaleModel model in MangaUpscaleModel.downloadable) {
      final File param = await paramFile(model);
      final File bin = await binFile(model);
      if (await param.exists() && await bin.exists()) {
        final int paramLen = await param.length();
        final int binLen = await bin.length();
        if (paramLen > 0 && binLen > 0) {
          downloaded.add(model);
          modelsBytes += paramLen + binLen;
        }
      }
    }
    final int cacheBytes = await _directorySize(await _cacheDir());
    return MangaUpscalerStorageInfo(
      downloadedModels: downloaded,
      modelsBytes: modelsBytes,
      cacheBytes: cacheBytes,
    );
  }

  Future<void> downloadModel(
    MangaUpscaleModel model, {
    void Function(double progress)? onProgress,
    Dio? dio,
  }) async {
    if (!model.isSupportedOnCurrentPlatform) {
      return;
    }
    final Dio client = dio ?? createAppDio();
    final String? pUrl = model.paramUrl;
    final String? bUrl = model.binUrl;
    if (pUrl == null || bUrl == null) {
      return;
    }
    final File targetParam = await paramFile(model);
    final File targetBin = await binFile(model);
    await targetParam.parent.create(recursive: true);
    await _downloadFile(
      client: client,
      url: pUrl,
      target: targetParam,
      onProgress: onProgress == null
          ? null
          : (double p) => onProgress(p * 0.05),
      fallbackTotal: 8000,
    );
    await _downloadFile(
      client: client,
      url: bUrl,
      target: targetBin,
      onProgress: onProgress == null
          ? null
          : (double p) => onProgress(0.05 + p * 0.95),
      fallbackTotal: model.approxBytes,
    );
  }

  Future<void> _downloadFile({
    required Dio client,
    required String url,
    required File target,
    required void Function(double progress)? onProgress,
    required int fallbackTotal,
  }) async {
    final File partFile = File('${target.path}.part');
    if (await partFile.exists()) {
      await partFile.delete();
    }
    try {
      await client.download(
        url,
        partFile.path,
        onReceiveProgress: (int received, int total) {
          final int effectiveTotal = total > 0 ? total : fallbackTotal;
          if (effectiveTotal > 0 && onProgress != null) {
            onProgress((received / effectiveTotal).clamp(0.0, 1.0));
          }
        },
      );
      if (!await partFile.exists() || (await partFile.length()) == 0) {
        throw const AppNetworkException('Downloaded model file is empty');
      }
      if (await target.exists()) {
        await target.delete();
      }
      await partFile.rename(target.path);
    } catch (_) {
      if (await partFile.exists()) {
        await partFile.delete();
      }
      rethrow;
    }
  }

  Future<void> deleteModel(MangaUpscaleModel model) async {
    if (!model.isEnabled) {
      return;
    }
    try {
      await _upscalerChannel.invokeMethod<void>('releaseModel');
    } catch (_) {}
    final File param = await paramFile(model);
    if (await param.exists()) {
      await param.delete();
    }
    final File bin = await binFile(model);
    if (await bin.exists()) {
      await bin.delete();
    }
    _skippedKeys.removeWhere((String key) => key.endsWith('_${model.name}'));
  }

  Future<void> deleteAllModels() async {
    try {
      await _upscalerChannel.invokeMethod<void>('releaseModel');
    } catch (_) {}
    final Directory dir = await _modelsDir();
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
    _skippedKeys.clear();
  }

  Future<void> clearCache() async {
    _cacheGeneration++;
    _skippedKeys.clear();
    final Directory root = await _tempDirProvider();
    final Directory upscalerDir = Directory('${root.path}/upscaler');
    if (await upscalerDir.exists()) {
      await upscalerDir.delete(recursive: true);
    }
  }

  Future<void> prepareChapterCache({
    required String chapterKey,
    required MangaUpscaleModel model,
  }) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? storedChapter = prefs.getString(_chapterCacheKeyPref);
    final String? storedModel = prefs.getString(_modelCacheKeyPref);
    final bool chapterChanged = storedChapter != chapterKey;
    final bool modelChanged =
        model.isEnabled && storedModel != null && storedModel != model.name;
    if (chapterChanged || modelChanged) {
      await clearCache();
    }
    await prefs.setString(_chapterCacheKeyPref, chapterKey);
    if (model.isEnabled) {
      await prefs.setString(_modelCacheKeyPref, model.name);
    }
  }

  Future<String?> upscalePage({
    required MangaPageSource page,
    required MangaUpscaleModel model,
  }) {
    if (!model.isEnabled) {
      return Future<String?>.value(null);
    }
    final String key = '${_hashKey('${page.id}_${page.uri}')}_${model.name}';
    if (_skippedKeys.contains(key)) {
      return Future<String?>.value(null);
    }
    final Future<String?>? active = _inFlight[key];
    if (active != null) {
      return active;
    }
    final Future<String?> task = _runUpscale(page: page, model: model, key: key)
        .whenComplete(() {
          _inFlight.remove(key);
        });
    _inFlight[key] = task;
    return task;
  }

  Future<String?> _runUpscale({
    required MangaPageSource page,
    required MangaUpscaleModel model,
    required String key,
  }) async {
    final int generation = _cacheGeneration;
    if (!model.isSupportedOnCurrentPlatform ||
        !await isModelDownloaded(model)) {
      return null;
    }
    final bool useRawPixels = !Platform.isAndroid;
    final File modelParam = await paramFile(model);
    final File modelBin = await binFile(model);
    final Directory cacheDir = await _cacheDir();
    await cacheDir.create(recursive: true);
    if (generation != _cacheGeneration) {
      return null;
    }
    final File outputFile = File(
      '${cacheDir.path}/$key.${Platform.isAndroid ? 'webp' : 'png'}',
    );
    if (await outputFile.exists() && (await outputFile.length()) > 0) {
      return outputFile.path;
    }

    String? tempInputPath;
    try {
      final String inputPath;
      if (page.kind == MangaPageKind.file) {
        final File source = File(page.uri);
        if (!await source.exists()) {
          return null;
        }
        inputPath = source.path;
      } else {
        final Directory inputsDir = await _inputsDir();
        await inputsDir.create(recursive: true);
        final File tempInput = File('${inputsDir.path}/$key.img');
        final Uint8List bytes = await _loadBytes(page);
        await tempInput.writeAsBytes(bytes, flush: true);
        tempInputPath = tempInput.path;
        inputPath = tempInput.path;
      }

      Uint8List? pixels;
      int pixelWidth = 0;
      int pixelHeight = 0;
      if (useRawPixels) {
        try {
          final image.Image? decoded = image.decodeImage(
            await File(inputPath).readAsBytes(),
          );
          if (decoded != null) {
            pixelWidth = decoded.width;
            pixelHeight = decoded.height;
            pixels = decoded.getBytes(order: image.ChannelOrder.rgba);
          }
        } catch (_) {}
      }

      final Map<String, Object?> arguments = <String, Object?>{
        'inputPath': inputPath,
        'outputPath': outputFile.path,
        'paramPath': modelParam.path,
        'binPath': modelBin.path,
        'prepadding': model.prepadding,
        'tileSize': model == MangaUpscaleModel.upconv7Fast ? 448 : 256,
      };
      if (useRawPixels && pixels != null) {
        arguments.addAll(<String, Object?>{
          'pixels': pixels,
          'width': pixelWidth,
          'height': pixelHeight,
        });
      }
      final dynamic result = await _upscalerChannel.invokeMethod<dynamic>(
        'upscaleImage',
        arguments,
      );
      if (generation != _cacheGeneration) {
        if (await outputFile.exists()) {
          await outputFile.delete();
        }
        return null;
      }
      if (useRawPixels &&
          pixels != null &&
          result is Uint8List &&
          result.isNotEmpty) {
        final int outWidth = pixelWidth * 2;
        final int outHeight = pixelHeight * 2;
        if (result.length >= outWidth * outHeight * 4) {
          final image.Image output = image.Image.fromBytes(
            width: outWidth,
            height: outHeight,
            bytes: result.buffer,
            bytesOffset: result.offsetInBytes,
            order: image.ChannelOrder.rgba,
            numChannels: 4,
          );
          final Uint8List encoded = image.encodePng(output);
          await outputFile.writeAsBytes(encoded, flush: true);
          return outputFile.path;
        }
      }
      if (result == true &&
          await outputFile.exists() &&
          (await outputFile.length()) > 0) {
        return outputFile.path;
      }
      _skippedKeys.add(key);
      return null;
    } catch (_) {
      return null;
    } finally {
      if (tempInputPath != null) {
        final File tempFile = File(tempInputPath);
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      }
    }
  }

  Future<Uint8List> _loadBytes(MangaPageSource page) async {
    if (page.kind == MangaPageKind.memory) {
      final Uint8List? bytes = page.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw const AppNetworkException('Page image is empty');
      }
      return bytes;
    }
    final Dio dio = createAppDio();
    final Response<List<int>> response = await dio.get<List<int>>(
      page.uri,
      options: Options(
        responseType: ResponseType.bytes,
        headers: activeNetworkSettings.applyUserAgent(page.headers),
      ),
    );
    final List<int>? data = response.data;
    if (data == null || data.isEmpty) {
      throw const AppNetworkException('Downloaded image is empty');
    }
    return Uint8List.fromList(data);
  }

  Future<int> _directorySize(Directory dir) async {
    if (!await dir.exists()) {
      return 0;
    }
    int total = 0;
    await for (final FileSystemEntity entity in dir.list(recursive: true)) {
      if (entity is File) {
        total += await entity.length();
      }
    }
    return total;
  }

  String _hashKey(String value) {
    int hash = 2166136261;
    for (final int unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0x7fffffff;
    }
    return hash.toRadixString(16);
  }
}

final mangaUpscalerServiceProvider = Provider<MangaUpscalerService>(
  (ref) => MangaUpscalerService(),
);

final mangaUpscalerStorageProvider = FutureProvider<MangaUpscalerStorageInfo>(
  (ref) => ref.read(mangaUpscalerServiceProvider).inspectStorage(),
);
