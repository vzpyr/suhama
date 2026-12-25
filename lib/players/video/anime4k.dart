import 'dart:io';

import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum Anime4kTier {
  maximum,
  high,
  balanced;

  Anime4kTier get fallback => switch (this) {
    Anime4kTier.maximum => Anime4kTier.high,
    Anime4kTier.high => Anime4kTier.balanced,
    Anime4kTier.balanced => Anime4kTier.balanced,
  };

  static Anime4kTier? tryFromName(String? value) {
    for (final Anime4kTier tier in Anime4kTier.values) {
      if (tier.name == value) {
        return tier;
      }
    }
    return null;
  }
}

enum Anime4kMode { a, b, c }

enum Anime4kPreset {
  off,
  fast,
  highQuality;

  String get label => switch (this) {
    Anime4kPreset.off => 'Off',
    Anime4kPreset.fast => 'Fast',
    Anime4kPreset.highQuality => 'High quality',
  };

  String get description => switch (this) {
    Anime4kPreset.off => 'Native scaling with zero-copy decoding',
    Anime4kPreset.fast => 'Sharper lines with light GPU load',
    Anime4kPreset.highQuality =>
      'Strongest quality your device can play smoothly',
  };

  List<String> shaderFilesFor(int? videoHeight, {Anime4kTier? tier}) {
    if (this == Anime4kPreset.off) {
      return const [];
    }
    final Anime4kTier effective = this == Anime4kPreset.fast
        ? Anime4kTier.balanced
        : (tier ?? Anime4kTier.high);
    final String suffix = switch (effective) {
      Anime4kTier.maximum => 'VL',
      Anime4kTier.high => 'L',
      Anime4kTier.balanced => 'M',
    };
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
  static const String _tierPrefPrefix = 'anime4k_tier_';
  final Map<String, String> _extractedPaths = {};
  Future<void> _queue = Future<void>.value();

  static String _tierPref(Anime4kMode mode) => '$_tierPrefPrefix${mode.name}';

  static Anime4kTier preferredTier({
    required bool mobile,
    required String? storedTier,
  }) {
    return Anime4kTier.tryFromName(storedTier) ??
        (mobile ? Anime4kTier.high : Anime4kTier.maximum);
  }

  Future<Anime4kTier> resolveTier(
    Anime4kPreset preset, {
    int? videoHeight,
  }) async {
    if (preset != Anime4kPreset.highQuality) {
      return Anime4kTier.balanced;
    }
    final Anime4kMode mode = Anime4kPreset.modeForHeight(videoHeight);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return preferredTier(
      mobile: Platform.isAndroid || Platform.isIOS,
      storedTier: prefs.getString(_tierPref(mode)),
    );
  }

  Future<void> rememberTier(int? videoHeight, Anime4kTier tier) async {
    final Anime4kMode mode = Anime4kPreset.modeForHeight(videoHeight);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tierPref(mode), tier.name);
  }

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

  Future<void> apply(
    Player player,
    Anime4kPreset preset, {
    int? videoHeight,
    Anime4kTier? tier,
  }) {
    final Future<void> task = _queue.then(
      (_) => _apply(player, preset, videoHeight, tier),
    );
    _queue = task.then<void>((_) {}, onError: (_) {});
    return task;
  }

  Future<void> _apply(
    Player player,
    Anime4kPreset preset,
    int? videoHeight,
    Anime4kTier? tier,
  ) async {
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
    for (final String fileName in preset.shaderFilesFor(
      videoHeight,
      tier: tier,
    )) {
      paths.add(await _ensureExtracted(fileName));
    }
    final String separator = Platform.isWindows ? ';' : ':';
    await platform.setProperty('hwdec', anime4kHwdec(true));
    await platform.setProperty('framedrop', 'vo');
    await platform.command([
      'change-list',
      'glsl-shaders',
      'set',
      paths.join(separator),
    ]);
  }
}
