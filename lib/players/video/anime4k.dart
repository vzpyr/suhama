import 'dart:io';

import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';

enum Anime4kMode { a, b, c }

enum Anime4kPreset {
  off,
  medium,
  large,
  veryLarge;

  String get label => switch (this) {
    Anime4kPreset.off => 'Off',
    Anime4kPreset.medium => 'Medium',
    Anime4kPreset.large => 'Large',
    Anime4kPreset.veryLarge => 'Very large',
  };

  String get description => switch (this) {
    Anime4kPreset.off => 'Native scaling with zero-copy decoding',
    Anime4kPreset.medium => 'Lightest model with fast GPU performance',
    Anime4kPreset.large => 'Stronger detail with moderate GPU load',
    Anime4kPreset.veryLarge => 'Highest quality with heaviest GPU load',
  };

  String signatureFor(int? videoHeight) {
    if (this == Anime4kPreset.off) {
      return name;
    }
    return '$name:${modeForHeight(videoHeight).name}';
  }

  List<String> shaderFilesFor(int? videoHeight) {
    final String? suffix = switch (this) {
      Anime4kPreset.off => null,
      Anime4kPreset.medium => 'M',
      Anime4kPreset.large => 'L',
      Anime4kPreset.veryLarge => 'VL',
    };
    if (suffix == null) {
      return const [];
    }
    final Anime4kMode mode = modeForHeight(videoHeight);
    final String restore = switch (mode) {
      Anime4kMode.a => 'Anime4K_Restore_CNN_$suffix.glsl',
      Anime4kMode.b => 'Anime4K_Restore_CNN_Soft_$suffix.glsl',
      Anime4kMode.c => 'Anime4K_Upscale_Denoise_CNN_x2_$suffix.glsl',
    };
    final String upscale = switch (mode) {
      Anime4kMode.a || Anime4kMode.b => 'Anime4K_Upscale_CNN_x2_$suffix.glsl',
      Anime4kMode.c => 'Anime4K_Upscale_CNN_x2_M.glsl',
    };
    return [
      'Anime4K_Clamp_Highlights.glsl',
      restore,
      upscale,
      'Anime4K_AutoDownscalePre_x2.glsl',
      'Anime4K_AutoDownscalePre_x4.glsl',
      'Anime4K_Upscale_CNN_x2_M.glsl',
    ];
  }

  static Anime4kMode modeForHeight(int? videoHeight) {
    if (videoHeight == null || videoHeight <= 0) {
      return Anime4kMode.a;
    }
    if (videoHeight >= 800) {
      return Anime4kMode.a;
    }
    if (videoHeight >= 540) {
      return Anime4kMode.b;
    }
    return Anime4kMode.c;
  }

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
  final Map<String, int> _expectedLengths = {};
  final Expando<Future<void>> _queues = Expando<Future<void>>();

  Future<String> _ensureExtracted(String fileName) async {
    final String? cached = _extractedPaths[fileName];
    final int? expected = _expectedLengths[fileName];
    if (cached != null && expected != null) {
      final File cachedFile = File(cached);
      if (await cachedFile.exists() && await cachedFile.length() == expected) {
        return cached;
      }
    }
    final Directory cacheDir = await getTemporaryDirectory();
    final Directory shaderDir = Directory('${cacheDir.path}/shaders');
    if (!await shaderDir.exists()) {
      await shaderDir.create(recursive: true);
    }
    final ByteData data = await rootBundle.load('assets/shaders/$fileName');
    final int length = data.lengthInBytes;
    final File target = File('${shaderDir.path}/$fileName');
    if (!await target.exists() || await target.length() != length) {
      final File temp = File('${target.path}.tmp');
      await temp.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, length),
        flush: true,
      );
      await temp.rename(target.path);
    }
    _extractedPaths[fileName] = target.path;
    _expectedLengths[fileName] = length;
    return target.path;
  }

  Future<bool> apply(Player player, Anime4kPreset preset, {int? videoHeight}) {
    final Future<void> previous = _queues[player] ?? Future<void>.value();
    final Future<bool> task = previous.then(
      (_) => _apply(player, preset, videoHeight),
    );
    _queues[player] = task.then<void>((_) {}, onError: (_) {});
    return task;
  }

  Future<bool> _apply(
    Player player,
    Anime4kPreset preset,
    int? videoHeight,
  ) async {
    final dynamic platform = player.platform;
    if (platform is! NativePlayer || platform.disposed) {
      return false;
    }
    try {
      await platform.waitForPlayerInitialization;
      await platform.waitForVideoControllerInitializationIfAttached;
      if (platform.disposed) {
        return false;
      }

      if (preset == Anime4kPreset.off) {
        await platform.setProperty(
          'glsl-shaders',
          '',
          waitForInitialization: false,
        );
        final String targetHwdec = anime4kHwdec(false);
        final String currentHwdec = (await platform.getProperty(
          'hwdec',
          waitForInitialization: false,
        )).trim();
        if (currentHwdec != targetHwdec) {
          await platform.setProperty(
            'hwdec',
            targetHwdec,
            waitForInitialization: false,
          );
        }
        return true;
      }

      final List<String> paths = [];
      for (final String fileName in preset.shaderFilesFor(videoHeight)) {
        paths.add(await _ensureExtracted(fileName));
      }
      if (platform.disposed) {
        return false;
      }
      final String targetHwdec = anime4kHwdec(true);
      final String currentHwdec = (await platform.getProperty(
        'hwdec',
        waitForInitialization: false,
      )).trim();
      if (currentHwdec != targetHwdec) {
        await platform.setProperty(
          'hwdec',
          targetHwdec,
          waitForInitialization: false,
        );
      }
      await platform.setProperty(
        'framedrop',
        'vo',
        waitForInitialization: false,
      );
      final String separator = Platform.isWindows ? ';' : ':';
      final String joined = paths.join(separator);
      await platform.setProperty(
        'glsl-shaders',
        joined,
        waitForInitialization: false,
      );
      final String applied = await platform.getProperty(
        'glsl-shaders',
        waitForInitialization: false,
      );
      return applied.isNotEmpty;
    } on AssertionError {
      return false;
    } catch (_) {
      return false;
    }
  }
}
