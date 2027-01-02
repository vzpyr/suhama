import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as image;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network.dart';
import '../../storage/data_paths.dart';
import 'image_page_model.dart';

const MethodChannel _upscalerChannel = MethodChannel(
  'com.vzpyr.suhama/upscaler',
);

enum MangaUpscaleModel {
  off(
    label: 'Off',
    description: 'Use standard image scaling',
    filePrefix: null,
    prepadding: 0,
  ),
  upconv7Fast(
    label: 'Waifu2x fast',
    description: 'Fast 2× upscale for manga',
    filePrefix: 'scale2.0x_model',
    prepadding: 7,
  ),
  cunetClean(
    label: 'Waifu2x clean',
    description: '2× CUNet upscale for clean digital manga',
    filePrefix: 'scale2.0x_model',
    prepadding: 18,
  ),
  cunetDenoise(
    label: 'Waifu2x denoise',
    description: 'Light denoise and 2× CUNet upscale',
    filePrefix: 'noise1_scale2.0x_model',
    prepadding: 18,
  );

  const MangaUpscaleModel({
    required this.label,
    required this.description,
    required this.filePrefix,
    required this.prepadding,
  });

  final String label;
  final String description;
  final String? filePrefix;
  final int prepadding;

  bool get isEnabled => filePrefix != null;

  bool get isSupportedOnCurrentPlatform =>
      this == MangaUpscaleModel.off || isEnabled;

  String? get paramFileName => isEnabled ? '${name}_$filePrefix.param' : null;
  String? get binFileName => isEnabled ? '${name}_$filePrefix.bin' : null;

  String? get paramAsset => isEnabled ? 'assets/models/$paramFileName' : null;
  String? get binAsset => isEnabled ? 'assets/models/$binFileName' : null;

  static List<MangaUpscaleModel> get bundled => const [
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

String formatByteSize(int bytes) {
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
  final Map<String, Future<void>> _extracting = {};
  final Set<String> _skippedKeys = {};
  int _cacheGeneration = 0;

  Future<Directory> _modelsDir() async {
    final Directory root = await _supportDirProvider();
    return SuhamaPaths.modelsCacheDir(root);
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

  Future<bool> _hasContent(File file) async =>
      await file.exists() && (await file.length()) > 0;

  Future<void> _ensureModel(MangaUpscaleModel model) async {
    if (!model.isEnabled) {
      return;
    }
    final File param = await paramFile(model);
    final File bin = await binFile(model);
    if (await _hasContent(param) && await _hasContent(bin)) {
      return;
    }
    final Future<void>? active = _extracting[model.name];
    if (active != null) {
      return active;
    }
    final Future<void> task = _extractModel(model, param, bin);
    _extracting[model.name] = task;
    try {
      await task;
    } finally {
      _extracting.remove(model.name);
    }
  }

  Future<void> _extractModel(
    MangaUpscaleModel model,
    File param,
    File bin,
  ) async {
    await param.parent.create(recursive: true);
    await _extractAsset(model.paramAsset!, param);
    await _extractAsset(model.binAsset!, bin);
  }

  Future<void> _extractAsset(String asset, File target) async {
    if (await _hasContent(target)) {
      return;
    }
    final ByteData data = await rootBundle.load(asset);
    final File part = File('${target.path}.part');
    await part.writeAsBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      flush: true,
    );
    if (await target.exists()) {
      await target.delete();
    }
    await part.rename(target.path);
  }

  Future<int> cacheBytes() async => _directorySize(await _cacheDir());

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
    if (!model.isSupportedOnCurrentPlatform) {
      return null;
    }
    await _ensureModel(model);
    final File modelParam = await paramFile(model);
    final File modelBin = await binFile(model);
    if (!await _hasContent(modelParam) || !await _hasContent(modelBin)) {
      throw StateError('Missing upscaler model files');
    }
    final bool useRawPixels = !Platform.isAndroid;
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
        final Uint8List rawBytes = await File(inputPath).readAsBytes();
        final ui.Codec codec = await ui.instantiateImageCodec(rawBytes);
        try {
          final ui.FrameInfo frame = await codec.getNextFrame();
          final ui.Image decoded = frame.image;
          try {
            pixelWidth = decoded.width;
            pixelHeight = decoded.height;
            final ByteData? data = await decoded.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            if (data != null) {
              pixels = data.buffer.asUint8List(
                data.offsetInBytes,
                data.lengthInBytes,
              );
            }
          } finally {
            decoded.dispose();
          }
        } finally {
          codec.dispose();
        }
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
        throw StateError('Upscale cache was cleared');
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

final mangaUpscalerCacheBytesProvider = FutureProvider<int>(
  (ref) => ref.read(mangaUpscalerServiceProvider).cacheBytes(),
);
