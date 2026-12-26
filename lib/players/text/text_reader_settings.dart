import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme/custom_font.dart';
import '../../theme/suhama_tokens.dart';

enum TextReaderDirection {
  ltr,
  rtl,
  topToBottom;

  String get label => switch (this) {
    TextReaderDirection.ltr => 'Left to right',
    TextReaderDirection.rtl => 'Right to left',
    TextReaderDirection.topToBottom => 'Top to bottom',
  };

  Axis get axis => switch (this) {
    TextReaderDirection.ltr || TextReaderDirection.rtl => Axis.horizontal,
    TextReaderDirection.topToBottom => Axis.vertical,
  };

  bool get isReversed => this == TextReaderDirection.rtl;

  bool get isHorizontal => axis == Axis.horizontal;

  TextDirection get textDirection =>
      this == TextReaderDirection.rtl ? TextDirection.rtl : TextDirection.ltr;

  static TextReaderDirection fromName(String? value) {
    for (final TextReaderDirection direction in TextReaderDirection.values) {
      if (direction.name == value) {
        return direction;
      }
    }
    return TextReaderDirection.ltr;
  }
}

enum TextReaderLayoutMode {
  paged,
  continuous;

  String get label => switch (this) {
    TextReaderLayoutMode.paged => 'Paged',
    TextReaderLayoutMode.continuous => 'Continuous',
  };

  static TextReaderLayoutMode fromName(String? value) {
    for (final TextReaderLayoutMode mode in TextReaderLayoutMode.values) {
      if (mode.name == value) {
        return mode;
      }
    }
    return TextReaderLayoutMode.paged;
  }
}

enum TextReaderAlignment {
  left,
  center,
  right,
  justify;

  String get label => switch (this) {
    TextReaderAlignment.left => 'Left',
    TextReaderAlignment.center => 'Center',
    TextReaderAlignment.right => 'Right',
    TextReaderAlignment.justify => 'Justify',
  };

  TextAlign get value => switch (this) {
    TextReaderAlignment.left => TextAlign.left,
    TextReaderAlignment.center => TextAlign.center,
    TextReaderAlignment.right => TextAlign.right,
    TextReaderAlignment.justify => TextAlign.justify,
  };

  static TextReaderAlignment fromName(String? value) {
    for (final TextReaderAlignment alignment in TextReaderAlignment.values) {
      if (alignment.name == value) {
        return alignment;
      }
    }
    return TextReaderAlignment.justify;
  }
}

class TextReaderPalette {
  const TextReaderPalette({required this.background, required this.foreground});

  final Color background;
  final Color foreground;
}

enum TextReaderTheme {
  auto,
  light,
  sepia,
  dark,
  amoled;

  String get label => switch (this) {
    TextReaderTheme.auto => 'Auto',
    TextReaderTheme.light => 'Light',
    TextReaderTheme.sepia => 'Sepia',
    TextReaderTheme.dark => 'Dark',
    TextReaderTheme.amoled => 'AMOLED',
  };

  TextReaderPalette resolve(ColorScheme scheme) => switch (this) {
    TextReaderTheme.auto => TextReaderPalette(
      background: scheme.surface,
      foreground: scheme.onSurface,
    ),
    TextReaderTheme.light => const TextReaderPalette(
      background: SuhamaReaderColors.paperLight,
      foreground: SuhamaReaderColors.ink,
    ),
    TextReaderTheme.sepia => const TextReaderPalette(
      background: SuhamaReaderColors.sepia,
      foreground: SuhamaReaderColors.sepiaInk,
    ),
    TextReaderTheme.dark => const TextReaderPalette(
      background: SuhamaReaderColors.night,
      foreground: SuhamaReaderColors.nightInk,
    ),
    TextReaderTheme.amoled => const TextReaderPalette(
      background: SuhamaReaderColors.amoled,
      foreground: SuhamaReaderColors.amoledInk,
    ),
  };

  static TextReaderTheme fromName(String? value) {
    for (final TextReaderTheme theme in TextReaderTheme.values) {
      if (theme.name == value) {
        return theme;
      }
    }
    return TextReaderTheme.auto;
  }
}

const double textReaderMinFontSize = 14.0;
const double textReaderMaxFontSize = 32.0;
const double textReaderDefaultFontSize = 18.0;
const double textReaderMinLineHeight = 1.2;
const double textReaderMaxLineHeight = 2.0;
const double textReaderDefaultLineHeight = 1.6;
const double textReaderMinTextPadding = 8.0;
const double textReaderMaxTextPadding = 40.0;
const double textReaderDefaultTextPadding = 20.0;

double clampTextReaderFontSize(double value) {
  return value
      .clamp(textReaderMinFontSize, textReaderMaxFontSize)
      .roundToDouble();
}

double clampTextReaderLineHeight(double value) {
  return (value.clamp(textReaderMinLineHeight, textReaderMaxLineHeight) * 10)
          .round() /
      10;
}

double clampTextReaderTextPadding(double value) {
  return (value.clamp(textReaderMinTextPadding, textReaderMaxTextPadding) / 2)
          .round() *
      2.0;
}

class TextReaderSettings {
  const TextReaderSettings({
    this.theme = TextReaderTheme.auto,
    this.direction = TextReaderDirection.ltr,
    this.layoutMode = TextReaderLayoutMode.paged,
    this.textAlign = TextReaderAlignment.justify,
    this.fontSize = textReaderDefaultFontSize,
    this.lineHeight = textReaderDefaultLineHeight,
    this.textPadding = textReaderDefaultTextPadding,
    this.twoColumns = true,
    this.showPageCounter = true,
    this.keepScreenOn = true,
    this.fontId = '',
    this.fontName = '',
  });

  final TextReaderTheme theme;
  final TextReaderDirection direction;
  final TextReaderLayoutMode layoutMode;
  final TextReaderAlignment textAlign;
  final double fontSize;
  final double lineHeight;
  final double textPadding;
  final bool twoColumns;
  final bool showPageCounter;
  final bool keepScreenOn;
  final String fontId;
  final String fontName;

  TextReaderSettings copyWith({
    TextReaderTheme? theme,
    TextReaderDirection? direction,
    TextReaderLayoutMode? layoutMode,
    TextReaderAlignment? textAlign,
    double? fontSize,
    double? lineHeight,
    double? textPadding,
    bool? twoColumns,
    bool? showPageCounter,
    bool? keepScreenOn,
    String? fontId,
    String? fontName,
  }) {
    return TextReaderSettings(
      theme: theme ?? this.theme,
      direction: direction ?? this.direction,
      layoutMode: layoutMode ?? this.layoutMode,
      textAlign: textAlign ?? this.textAlign,
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      textPadding: textPadding ?? this.textPadding,
      twoColumns: twoColumns ?? this.twoColumns,
      showPageCounter: showPageCounter ?? this.showPageCounter,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      fontId: fontId ?? this.fontId,
      fontName: fontName ?? this.fontName,
    );
  }
}

class TextReaderSettingsNotifier extends Notifier<TextReaderSettings> {
  static const String _keyTheme = 'text_reader_theme';
  static const String _keyDirection = 'text_reader_direction';
  static const String _keyLayoutMode = 'text_reader_layout_mode';
  static const String _keyTextAlign = 'text_reader_text_align';
  static const String _keyFontSize = 'text_reader_font_size';
  static const String _keyLineHeight = 'text_reader_line_height';
  static const String _keyTextPadding = 'text_reader_text_padding';
  static const String _keyTwoColumns = 'text_reader_two_columns';
  static const String _keyShowPageCounter = 'text_reader_show_page_counter';
  static const String _keyKeepScreenOn = 'text_reader_keep_screen_on';
  static const String _keyFontId = 'text_reader_font_id';
  static const String _keyFontName = 'text_reader_font_name';

  static TextReaderSettings readFromPreferences(SharedPreferences prefs) {
    final String fontId = prefs.getString(_keyFontId) ?? '';
    final String fontName = prefs.getString(_keyFontName) ?? '';
    return TextReaderSettings(
      theme: TextReaderTheme.fromName(prefs.getString(_keyTheme)),
      direction: TextReaderDirection.fromName(prefs.getString(_keyDirection)),
      layoutMode: TextReaderLayoutMode.fromName(
        prefs.getString(_keyLayoutMode),
      ),
      textAlign: TextReaderAlignment.fromName(prefs.getString(_keyTextAlign)),
      fontSize: clampTextReaderFontSize(
        prefs.getDouble(_keyFontSize) ?? textReaderDefaultFontSize,
      ),
      lineHeight: clampTextReaderLineHeight(
        prefs.getDouble(_keyLineHeight) ?? textReaderDefaultLineHeight,
      ),
      textPadding: clampTextReaderTextPadding(
        prefs.getDouble(_keyTextPadding) ?? textReaderDefaultTextPadding,
      ),
      twoColumns: prefs.getBool(_keyTwoColumns) ?? true,
      showPageCounter: prefs.getBool(_keyShowPageCounter) ?? true,
      keepScreenOn: prefs.getBool(_keyKeepScreenOn) ?? true,
      fontId: fontId,
      fontName: fontName,
    );
  }

  @override
  TextReaderSettings build() {
    final TextReaderSettings? initial = ref.read(
      initialTextReaderSettingsProvider,
    );
    if (initial != null) {
      if (initial.fontId.isNotEmpty &&
          !ref.read(customFontServiceProvider).isLoaded(initial.fontId)) {
        Future.microtask(_load);
        return initial.copyWith(fontId: '', fontName: '');
      }
      return initial;
    }
    Future.microtask(_load);
    return const TextReaderSettings();
  }

  Future<void> _load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    TextReaderSettings settings = readFromPreferences(prefs);
    if (!ref.mounted) {
      return;
    }
    final String fontId = settings.fontId;
    if (fontId.isNotEmpty) {
      try {
        await ref.read(customFontServiceProvider).loadFont(fontId);
      } catch (_) {
        settings = settings.copyWith(fontId: '', fontName: '');
        await prefs.remove(_keyFontId);
        await prefs.remove(_keyFontName);
      }
    }
    if (!ref.mounted) {
      return;
    }
    state = settings;
  }

  Future<void> reload() => _load();

  Future<void> setTheme(TextReaderTheme theme) async {
    state = state.copyWith(theme: theme);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyTheme, theme.name);
  }

  Future<void> setDirection(TextReaderDirection direction) async {
    state = state.copyWith(direction: direction);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDirection, direction.name);
  }

  Future<void> setLayoutMode(TextReaderLayoutMode layoutMode) async {
    state = state.copyWith(layoutMode: layoutMode);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLayoutMode, layoutMode.name);
  }

  Future<void> setTextAlign(TextReaderAlignment textAlign) async {
    state = state.copyWith(textAlign: textAlign);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyTextAlign, textAlign.name);
  }

  Future<void> setFontSize(double fontSize) async {
    final double clamped = clampTextReaderFontSize(fontSize);
    state = state.copyWith(fontSize: clamped);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyFontSize, clamped);
  }

  Future<void> setLineHeight(double lineHeight) async {
    final double clamped = clampTextReaderLineHeight(lineHeight);
    state = state.copyWith(lineHeight: clamped);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyLineHeight, clamped);
  }

  Future<void> setTextPadding(double textPadding) async {
    final double clamped = clampTextReaderTextPadding(textPadding);
    state = state.copyWith(textPadding: clamped);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyTextPadding, clamped);
  }

  Future<void> setTwoColumns(bool twoColumns) async {
    state = state.copyWith(twoColumns: twoColumns);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyTwoColumns, twoColumns);
  }

  Future<void> setShowPageCounter(bool showPageCounter) async {
    state = state.copyWith(showPageCounter: showPageCounter);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyShowPageCounter, showPageCounter);
  }

  Future<void> setKeepScreenOn(bool keepScreenOn) async {
    state = state.copyWith(keepScreenOn: keepScreenOn);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyKeepScreenOn, keepScreenOn);
  }

  Future<void> setFont(String fontId, String fontName) async {
    state = state.copyWith(fontId: fontId, fontName: fontName);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (fontId.isEmpty) {
      await prefs.remove(_keyFontId);
      await prefs.remove(_keyFontName);
    } else {
      await prefs.setString(_keyFontId, fontId);
      await prefs.setString(_keyFontName, fontName);
    }
  }
}

final initialTextReaderSettingsProvider = Provider<TextReaderSettings?>(
  (ref) => null,
);

final textReaderSettingsProvider =
    NotifierProvider<TextReaderSettingsNotifier, TextReaderSettings>(
      TextReaderSettingsNotifier.new,
    );
