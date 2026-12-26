import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme/suhama_tokens.dart';
import 'manga_upscaler.dart';

enum ReaderDirection {
  ltr,
  rtl,
  topToBottom,
  bottomToTop;

  String get label => switch (this) {
    ReaderDirection.ltr => 'Left to right',
    ReaderDirection.rtl => 'Right to left',
    ReaderDirection.topToBottom => 'Top to bottom',
    ReaderDirection.bottomToTop => 'Bottom to top',
  };

  Axis get axis => switch (this) {
    ReaderDirection.ltr || ReaderDirection.rtl => Axis.horizontal,
    ReaderDirection.topToBottom || ReaderDirection.bottomToTop => Axis.vertical,
  };

  bool get isReversed =>
      this == ReaderDirection.rtl || this == ReaderDirection.bottomToTop;

  bool get isHorizontal => axis == Axis.horizontal;

  static ReaderDirection fromName(String? value) {
    for (final ReaderDirection direction in ReaderDirection.values) {
      if (direction.name == value) {
        return direction;
      }
    }
    return ReaderDirection.rtl;
  }
}

enum ReaderLayoutMode {
  paged,
  continuous;

  String get label => switch (this) {
    ReaderLayoutMode.paged => 'Paged',
    ReaderLayoutMode.continuous => 'Continuous',
  };

  static ReaderLayoutMode fromName(String? value) {
    for (final ReaderLayoutMode mode in ReaderLayoutMode.values) {
      if (mode.name == value) {
        return mode;
      }
    }
    return ReaderLayoutMode.paged;
  }
}

enum ReaderBackground {
  auto,
  black,
  white;

  String get label => switch (this) {
    ReaderBackground.auto => 'Auto',
    ReaderBackground.black => 'Black',
    ReaderBackground.white => 'White',
  };

  Color resolve(ColorScheme scheme) => switch (this) {
    ReaderBackground.auto => scheme.surface,
    ReaderBackground.black => SuhamaReaderColors.black,
    ReaderBackground.white => SuhamaReaderColors.white,
  };

  static ReaderBackground fromName(String? value) {
    for (final ReaderBackground background in ReaderBackground.values) {
      if (background.name == value) {
        return background;
      }
    }
    return ReaderBackground.auto;
  }
}

enum ReaderFitMode {
  fitScreen,
  fitWidth,
  fitHeight;

  String get label => switch (this) {
    ReaderFitMode.fitScreen => 'Fit screen',
    ReaderFitMode.fitWidth => 'Fit width',
    ReaderFitMode.fitHeight => 'Fit height',
  };

  BoxFit get boxFit => switch (this) {
    ReaderFitMode.fitScreen => BoxFit.contain,
    ReaderFitMode.fitWidth => BoxFit.fitWidth,
    ReaderFitMode.fitHeight => BoxFit.fitHeight,
  };

  static ReaderFitMode fromName(String? value) {
    for (final ReaderFitMode mode in ReaderFitMode.values) {
      if (mode.name == value) {
        return mode;
      }
    }
    return ReaderFitMode.fitScreen;
  }
}

class ImageReaderSettings {
  const ImageReaderSettings({
    this.direction = ReaderDirection.rtl,
    this.layoutMode = ReaderLayoutMode.paged,
    this.background = ReaderBackground.auto,
    this.fitMode = ReaderFitMode.fitScreen,
    this.invertColors = false,
    this.upscaleModel = MangaUpscaleModel.off,
    this.doublePage = true,
    this.preloadCount = 3,
    this.pageGap = 0.0,
    this.showPageCounter = true,
    this.keepScreenOn = true,
  });

  final ReaderDirection direction;
  final ReaderLayoutMode layoutMode;
  final ReaderBackground background;
  final ReaderFitMode fitMode;
  final bool invertColors;
  final MangaUpscaleModel upscaleModel;
  final bool doublePage;
  final int preloadCount;
  final double pageGap;
  final bool showPageCounter;
  final bool keepScreenOn;

  ImageReaderSettings copyWith({
    ReaderDirection? direction,
    ReaderLayoutMode? layoutMode,
    ReaderBackground? background,
    ReaderFitMode? fitMode,
    bool? invertColors,
    MangaUpscaleModel? upscaleModel,
    bool? doublePage,
    int? preloadCount,
    double? pageGap,
    bool? showPageCounter,
    bool? keepScreenOn,
  }) {
    return ImageReaderSettings(
      direction: direction ?? this.direction,
      layoutMode: layoutMode ?? this.layoutMode,
      background: background ?? this.background,
      fitMode: fitMode ?? this.fitMode,
      invertColors: invertColors ?? this.invertColors,
      upscaleModel: upscaleModel ?? this.upscaleModel,
      doublePage: doublePage ?? this.doublePage,
      preloadCount: preloadCount ?? this.preloadCount,
      pageGap: pageGap ?? this.pageGap,
      showPageCounter: showPageCounter ?? this.showPageCounter,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
    );
  }
}

class ImageReaderSettingsNotifier extends Notifier<ImageReaderSettings> {
  static const String _keyDirection = 'image_reader_direction';
  static const String _keyLayoutMode = 'image_reader_layout_mode';
  static const String _keyBackground = 'image_reader_background';
  static const String _keyFitMode = 'image_reader_fit_mode';
  static const String _keyInvertColors = 'image_reader_invert_colors';
  static const String _keyUpscaleModel = 'image_reader_upscale_model';
  static const String _keyDoublePage = 'image_reader_double_page';
  static const String _keyPreloadCount = 'image_reader_preload_count';
  static const String _keyPageGap = 'image_reader_page_gap';
  static const String _keyShowPageCounter = 'image_reader_show_page_counter';
  static const String _keyKeepScreenOn = 'image_reader_keep_screen_on';

  int _mutationVersion = 0;

  @override
  ImageReaderSettings build() {
    final int versionAtBuild = _mutationVersion;
    Future.microtask(() => _load(versionAtBuild));
    return const ImageReaderSettings();
  }

  Future<void> _load(int versionAtBuild) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (_mutationVersion != versionAtBuild) {
      return;
    }
    state = _settingsFromPreferences(prefs);
  }

  Future<void> reload() async {
    _mutationVersion += 1;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!ref.mounted) {
      return;
    }
    state = _settingsFromPreferences(prefs);
  }

  ImageReaderSettings _settingsFromPreferences(SharedPreferences prefs) {
    final int loadedPreload = (prefs.getInt(_keyPreloadCount) ?? 3).clamp(1, 8);
    final double loadedGap = (prefs.getDouble(_keyPageGap) ?? 0.0).clamp(
      0.0,
      32.0,
    );
    final MangaUpscaleModel loadedUpscale = MangaUpscaleModel.fromName(
      prefs.getString(_keyUpscaleModel),
    );
    return ImageReaderSettings(
      direction: ReaderDirection.fromName(prefs.getString(_keyDirection)),
      layoutMode: ReaderLayoutMode.fromName(prefs.getString(_keyLayoutMode)),
      background: ReaderBackground.fromName(prefs.getString(_keyBackground)),
      fitMode: ReaderFitMode.fromName(prefs.getString(_keyFitMode)),
      invertColors: prefs.getBool(_keyInvertColors) ?? false,
      upscaleModel: loadedUpscale.isSupportedOnCurrentPlatform
          ? loadedUpscale
          : MangaUpscaleModel.off,
      doublePage: prefs.getBool(_keyDoublePage) ?? true,
      preloadCount: loadedPreload,
      pageGap: loadedGap,
      showPageCounter: prefs.getBool(_keyShowPageCounter) ?? true,
      keepScreenOn: prefs.getBool(_keyKeepScreenOn) ?? true,
    );
  }

  Future<void> setDirection(ReaderDirection direction) async {
    _mutationVersion += 1;
    state = state.copyWith(direction: direction);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDirection, direction.name);
  }

  Future<void> setLayoutMode(ReaderLayoutMode layoutMode) async {
    _mutationVersion += 1;
    state = state.copyWith(layoutMode: layoutMode);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLayoutMode, layoutMode.name);
  }

  Future<void> setBackground(ReaderBackground background) async {
    _mutationVersion += 1;
    state = state.copyWith(background: background);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyBackground, background.name);
  }

  Future<void> setFitMode(ReaderFitMode fitMode) async {
    _mutationVersion += 1;
    state = state.copyWith(fitMode: fitMode);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyFitMode, fitMode.name);
  }

  Future<void> setInvertColors(bool invertColors) async {
    _mutationVersion += 1;
    state = state.copyWith(invertColors: invertColors);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyInvertColors, invertColors);
  }

  Future<void> setUpscaleModel(MangaUpscaleModel upscaleModel) async {
    _mutationVersion += 1;
    state = state.copyWith(upscaleModel: upscaleModel);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyUpscaleModel, upscaleModel.name);
  }

  Future<void> setDoublePage(bool doublePage) async {
    _mutationVersion += 1;
    state = state.copyWith(doublePage: doublePage);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDoublePage, doublePage);
  }

  Future<void> setPreloadCount(int preloadCount) async {
    _mutationVersion += 1;
    final int clamped = preloadCount.clamp(1, 8);
    state = state.copyWith(preloadCount: clamped);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyPreloadCount, clamped);
  }

  Future<void> setPageGap(double pageGap) async {
    _mutationVersion += 1;
    final double clamped = pageGap.clamp(0.0, 32.0);
    state = state.copyWith(pageGap: clamped);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyPageGap, clamped);
  }

  Future<void> setShowPageCounter(bool showPageCounter) async {
    _mutationVersion += 1;
    state = state.copyWith(showPageCounter: showPageCounter);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyShowPageCounter, showPageCounter);
  }

  Future<void> setKeepScreenOn(bool keepScreenOn) async {
    _mutationVersion += 1;
    state = state.copyWith(keepScreenOn: keepScreenOn);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyKeepScreenOn, keepScreenOn);
  }
}

final imageReaderSettingsProvider =
    NotifierProvider<ImageReaderSettingsNotifier, ImageReaderSettings>(
      ImageReaderSettingsNotifier.new,
    );
