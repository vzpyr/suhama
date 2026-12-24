import 'dart:io';

import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';

enum Anime4kPreset {
  off,
  modeAFast,
  modeAHq,
  modeBFast,
  modeBHq,
  modeCFast,
  modeCHq;

  String get label => switch (this) {
    Anime4kPreset.off => 'Off',
    Anime4kPreset.modeAFast => 'Mode A (fast)',
    Anime4kPreset.modeAHq => 'Mode A (high quality)',
    Anime4kPreset.modeBFast => 'Mode B (fast)',
    Anime4kPreset.modeBHq => 'Mode B (high quality)',
    Anime4kPreset.modeCFast => 'Mode C (fast)',
    Anime4kPreset.modeCHq => 'Mode C (high quality)',
  };

  String get description => switch (this) {
    Anime4kPreset.off => 'Native scaling with zero-copy decoding',
    Anime4kPreset.modeAFast => 'Sharper lines for clean 1080p video',
    Anime4kPreset.modeAHq => 'Stronger line restore for 1080p video',
    Anime4kPreset.modeBFast => 'Softer restore for 720p video',
    Anime4kPreset.modeBHq => 'Stronger soft restore for 720p video',
    Anime4kPreset.modeCFast => 'Denoise and upscale for 480p video',
    Anime4kPreset.modeCHq => 'Heavier denoise and upscale for 480p video',
  };

  List<String> get shaderFiles => switch (this) {
    Anime4kPreset.off => const [],
    Anime4kPreset.modeAFast => const [
      'Anime4K_Clamp_Highlights.glsl',
      'Anime4K_Restore_CNN_M.glsl',
      'Anime4K_Upscale_CNN_x2_M.glsl',
      'Anime4K_AutoDownscalePre_x2.glsl',
      'Anime4K_AutoDownscalePre_x4.glsl',
      'Anime4K_Upscale_CNN_x2_M.glsl',
    ],
    Anime4kPreset.modeAHq => const [
      'Anime4K_Clamp_Highlights.glsl',
      'Anime4K_Restore_CNN_VL.glsl',
      'Anime4K_Upscale_CNN_x2_VL.glsl',
      'Anime4K_AutoDownscalePre_x2.glsl',
      'Anime4K_AutoDownscalePre_x4.glsl',
      'Anime4K_Upscale_CNN_x2_M.glsl',
    ],
    Anime4kPreset.modeBFast => const [
      'Anime4K_Clamp_Highlights.glsl',
      'Anime4K_Restore_CNN_Soft_M.glsl',
      'Anime4K_Upscale_CNN_x2_M.glsl',
      'Anime4K_AutoDownscalePre_x2.glsl',
      'Anime4K_AutoDownscalePre_x4.glsl',
      'Anime4K_Upscale_CNN_x2_M.glsl',
    ],
    Anime4kPreset.modeBHq => const [
      'Anime4K_Clamp_Highlights.glsl',
      'Anime4K_Restore_CNN_Soft_VL.glsl',
      'Anime4K_Upscale_CNN_x2_VL.glsl',
      'Anime4K_AutoDownscalePre_x2.glsl',
      'Anime4K_AutoDownscalePre_x4.glsl',
      'Anime4K_Upscale_CNN_x2_M.glsl',
    ],
    Anime4kPreset.modeCFast => const [
      'Anime4K_Clamp_Highlights.glsl',
      'Anime4K_Upscale_Denoise_CNN_x2_M.glsl',
      'Anime4K_AutoDownscalePre_x2.glsl',
      'Anime4K_AutoDownscalePre_x4.glsl',
      'Anime4K_Upscale_CNN_x2_M.glsl',
    ],
    Anime4kPreset.modeCHq => const [
      'Anime4K_Clamp_Highlights.glsl',
      'Anime4K_Upscale_Denoise_CNN_x2_VL.glsl',
      'Anime4K_AutoDownscalePre_x2.glsl',
      'Anime4K_AutoDownscalePre_x4.glsl',
      'Anime4K_Upscale_CNN_x2_M.glsl',
    ],
  };

  static Anime4kPreset fromName(String? value) {
    for (final Anime4kPreset preset in Anime4kPreset.values) {
      if (preset.name == value) {
        return preset;
      }
    }
    return Anime4kPreset.off;
  }
}

String anime4kHwdec(bool enabled) {
  if (!enabled) {
    return 'auto-safe';
  }
  if (Platform.isAndroid) {
    return 'mediacodec-copy';
  }
  if (Platform.isIOS || Platform.isMacOS) {
    return 'videotoolbox-copy';
  }
  return 'auto-copy';
}

class Anime4kShaderManager {
  Anime4kShaderManager._();

  static final Anime4kShaderManager instance = Anime4kShaderManager._();
  final Map<String, String> _extractedPaths = {};

  Future<String> _ensureExtracted(String fileName) async {
    final String? cached = _extractedPaths[fileName];
    if (cached != null && await File(cached).exists()) {
      return cached;
    }
    final Directory cacheDir = await getTemporaryDirectory();
    final Directory shaderDir = Directory('${cacheDir.path}/shaders');
    if (!await shaderDir.exists()) {
      await shaderDir.create(recursive: true);
    }
    final File target = File('${shaderDir.path}/$fileName');
    if (!await target.exists()) {
      final ByteData data = await rootBundle.load('assets/shaders/$fileName');
      await target.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
    }
    _extractedPaths[fileName] = target.path;
    return target.path;
  }

  Future<void> apply(Player player, Anime4kPreset preset) async {
    final dynamic platform = player.platform;
    if (platform is! NativePlayer) {
      return;
    }
    if (preset == Anime4kPreset.off) {
      await platform.command(const ['change-list', 'glsl-shaders', 'clr', '']);
      await platform.setProperty('hwdec', anime4kHwdec(false));
      return;
    }

    final List<String> paths = [];
    for (final String fileName in preset.shaderFiles) {
      paths.add(await _ensureExtracted(fileName));
    }
    final String separator = Platform.isWindows ? ';' : ':';
    await platform.setProperty('hwdec', anime4kHwdec(true));
    await platform.command([
      'change-list',
      'glsl-shaders',
      'set',
      paths.join(separator),
    ]);
  }
}
