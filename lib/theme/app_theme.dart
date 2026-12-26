import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'custom_font.dart';
import 'suhama_tokens.dart';

extension SuhamaPaletteVariantLabel on DynamicSchemeVariant {
  String get label => switch (this) {
    DynamicSchemeVariant.tonalSpot => 'Tonal spot',
    DynamicSchemeVariant.fidelity => 'Fidelity',
    DynamicSchemeVariant.monochrome => 'Monochrome',
    DynamicSchemeVariant.neutral => 'Neutral',
    DynamicSchemeVariant.vibrant => 'Vibrant',
    DynamicSchemeVariant.expressive => 'Expressive',
    DynamicSchemeVariant.content => 'Content',
    DynamicSchemeVariant.rainbow => 'Rainbow',
    DynamicSchemeVariant.fruitSalad => 'Fruit salad',
  };
}

class ThemeSettings {
  const ThemeSettings({
    this.mode = ThemeMode.system,
    this.useDynamicColor = true,
    this.paletteColor = SuhamaPaletteSwatch.purple,
    this.useCustomColor = false,
    this.customColor = SuhamaPaletteSwatch.defaultColor,
    this.paletteVariant = DynamicSchemeVariant.tonalSpot,
    this.useAmoledDark = false,
    this.fontId = '',
    this.fontName = defaultFontName,
  });

  final ThemeMode mode;
  final bool useDynamicColor;
  final SuhamaPaletteSwatch paletteColor;
  final bool useCustomColor;
  final Color customColor;
  final DynamicSchemeVariant paletteVariant;
  final bool useAmoledDark;
  final String fontId;
  final String fontName;

  static const String defaultFontName = 'Google Sans Flex';

  String get fontFamily =>
      fontId.isEmpty ? AppTheme.fontFamily : bunnyFontFamilyKey(fontId);

  Color get seedColor => useCustomColor ? customColor : paletteColor.color;

  ThemeSettings copyWith({
    ThemeMode? mode,
    bool? useDynamicColor,
    SuhamaPaletteSwatch? paletteColor,
    bool? useCustomColor,
    Color? customColor,
    DynamicSchemeVariant? paletteVariant,
    bool? useAmoledDark,
    String? fontId,
    String? fontName,
  }) {
    return ThemeSettings(
      mode: mode ?? this.mode,
      useDynamicColor: useDynamicColor ?? this.useDynamicColor,
      paletteColor: paletteColor ?? this.paletteColor,
      useCustomColor: useCustomColor ?? this.useCustomColor,
      customColor: customColor ?? this.customColor,
      paletteVariant: paletteVariant ?? this.paletteVariant,
      useAmoledDark: useAmoledDark ?? this.useAmoledDark,
      fontId: fontId ?? this.fontId,
      fontName: fontName ?? this.fontName,
    );
  }
}

class ThemeSettingsNotifier extends Notifier<ThemeSettings> {
  static const String _keyMode = 'theme_mode';
  static const String _keyDynamicColor = 'theme_dynamic_color';
  static const String _keyPaletteColor = 'theme_palette_color';
  static const String _keyUseCustomColor = 'theme_use_custom_color';
  static const String _keyCustomColor = 'theme_custom_color';
  static const String _keyPaletteVariant = 'theme_palette_variant';
  static const String _keyAmoledDark = 'theme_amoled_dark';
  static const String _keyFontId = 'theme_font_id';
  static const String _keyFontName = 'theme_font_name';

  static ThemeSettings readFromPreferences(SharedPreferences prefs) {
    final String fontId = prefs.getString(_keyFontId) ?? '';
    final String fontName =
        prefs.getString(_keyFontName) ?? ThemeSettings.defaultFontName;
    return ThemeSettings(
      mode: _modeFromName(prefs.getString(_keyMode)),
      useDynamicColor: prefs.getBool(_keyDynamicColor) ?? true,
      paletteColor: SuhamaPaletteSwatch.fromName(
        prefs.getString(_keyPaletteColor),
      ),
      useCustomColor: prefs.getBool(_keyUseCustomColor) ?? false,
      customColor: Color(
        prefs.getInt(_keyCustomColor) ??
            SuhamaPaletteSwatch.defaultColor.toARGB32(),
      ),
      paletteVariant: _variantFromName(prefs.getString(_keyPaletteVariant)),
      useAmoledDark: prefs.getBool(_keyAmoledDark) ?? false,
      fontId: fontId,
      fontName: fontName,
    );
  }

  String? _pendingFontId;

  @override
  ThemeSettings build() {
    _pendingFontId = null;
    final ThemeSettings? initial = ref.read(initialThemeSettingsProvider);
    if (initial != null) {
      if (initial.fontId.isNotEmpty) {
        final String fontId = initial.fontId;
        if (ref.read(customFontServiceProvider).isLoaded(fontId)) {
          return initial;
        }
        _pendingFontId = fontId;
        Future.microtask(() => _loadFont(fontId));
        return initial.copyWith(fontId: '');
      }
      return initial;
    }
    Future.microtask(_load);
    return const ThemeSettings();
  }

  Future<void> _load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!ref.mounted) {
      return;
    }
    final ThemeSettings loaded = readFromPreferences(prefs);
    if (loaded.fontId.isEmpty) {
      state = loaded;
      return;
    }
    final String fontId = loaded.fontId;
    _pendingFontId = fontId;
    state = loaded.copyWith(fontId: '');
    await _loadFont(fontId);
  }

  Future<void> reload() => _load();

  Future<void> _loadFont(String fontId) async {
    try {
      await ref.read(customFontServiceProvider).loadFont(fontId);
      if (!ref.mounted || _pendingFontId != fontId) {
        return;
      }
      _pendingFontId = null;
      state = state.copyWith(fontId: fontId);
    } catch (_) {
      if (!ref.mounted || _pendingFontId != fontId) {
        return;
      }
      _pendingFontId = null;
      state = state.copyWith(
        fontId: '',
        fontName: ThemeSettings.defaultFontName,
      );
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyFontId);
      await prefs.remove(_keyFontName);
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    state = state.copyWith(mode: mode);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyMode, mode.name);
  }

  Future<void> setDynamicColor(bool enabled) async {
    state = state.copyWith(useDynamicColor: enabled);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDynamicColor, enabled);
  }

  Future<void> setPaletteColor(SuhamaPaletteSwatch color) async {
    state = state.copyWith(paletteColor: color, useCustomColor: false);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPaletteColor, color.name);
    await prefs.setBool(_keyUseCustomColor, false);
  }

  Future<void> setCustomColor(Color color) async {
    state = state.copyWith(customColor: color, useCustomColor: true);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyCustomColor, color.toARGB32());
    await prefs.setBool(_keyUseCustomColor, true);
  }

  Future<void> setPaletteVariant(DynamicSchemeVariant variant) async {
    state = state.copyWith(paletteVariant: variant);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPaletteVariant, variant.name);
  }

  Future<void> setAmoledDark(bool enabled) async {
    state = state.copyWith(useAmoledDark: enabled);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAmoledDark, enabled);
  }

  Future<void> setCustomFont(String fontId, String fontName) async {
    _pendingFontId = null;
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

  static ThemeMode _modeFromName(String? value) {
    for (final ThemeMode mode in ThemeMode.values) {
      if (mode.name == value) {
        return mode;
      }
    }
    return ThemeMode.system;
  }

  static DynamicSchemeVariant _variantFromName(String? value) {
    for (final DynamicSchemeVariant variant in DynamicSchemeVariant.values) {
      if (variant.name == value) {
        return variant;
      }
    }
    return DynamicSchemeVariant.tonalSpot;
  }
}

final initialThemeSettingsProvider = Provider<ThemeSettings?>((ref) => null);

final themeSettingsProvider =
    NotifierProvider<ThemeSettingsNotifier, ThemeSettings>(
      ThemeSettingsNotifier.new,
    );

abstract final class AppTheme {
  static const String fontFamily = 'GoogleSansFlex';

  static ColorScheme amoledScheme(ColorScheme scheme) {
    if (scheme.brightness != Brightness.dark) {
      return scheme;
    }
    Color step(double alpha) => Color.alphaBlend(
      SuhamaColors.onMedia.withValues(alpha: alpha),
      SuhamaColors.canvas,
    );
    return scheme.copyWith(
      surface: SuhamaColors.canvas,
      surfaceDim: SuhamaColors.canvas,
      surfaceBright: step(0.18),
      surfaceContainerLowest: SuhamaColors.canvas,
      surfaceContainerLow: step(0.04),
      surfaceContainer: step(0.06),
      surfaceContainerHigh: step(0.09),
      surfaceContainerHighest: step(0.12),
      surfaceTint: SuhamaColors.canvas,
    );
  }

  static ThemeData build(ColorScheme scheme, {String? fontFamily}) {
    final String family = fontFamily ?? AppTheme.fontFamily;
    final TextTheme baseText = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: scheme.brightness,
    ).textTheme.apply(fontFamily: family);
    final TextTheme flexText = baseText;
    final TextTheme tunedText = flexText
        .copyWith(
          displaySmall: flexText.displaySmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            height: 1.12,
          ),
          headlineMedium: flexText.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.45,
            height: 1.15,
          ),
          headlineSmall: flexText.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.35,
            height: 1.18,
          ),
          titleLarge: flexText.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.25,
          ),
          titleMedium: flexText.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
          titleSmall: flexText.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          labelLarge: flexText.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.05,
          ),
          labelMedium: flexText.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          bodyLarge: flexText.bodyLarge?.copyWith(height: 1.48),
          bodyMedium: flexText.bodyMedium?.copyWith(height: 1.45),
        )
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      textTheme: tunedText,
      scaffoldBackgroundColor: scheme.surface,
      hoverColor: scheme.onSurface.withValues(alpha: 0.06),
      focusColor: scheme.primary.withValues(alpha: 0.12),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: tunedText.headlineSmall?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w700,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.secondaryContainer,
        indicatorShape: const StadiumBorder(),
        height: 74,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final bool selected = states.contains(WidgetState.selected);
          return tunedText.labelMedium?.copyWith(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final bool selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected
                ? scheme.onSecondaryContainer
                : scheme.onSurfaceVariant,
            size: 24,
          );
        }),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: scheme.surfaceContainerLow,
        shape: const RoundedRectangleBorder(borderRadius: SuhamaRadii.xl),
        clipBehavior: Clip.antiAlias,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        selectedColor: scheme.secondaryContainer,
        side: BorderSide.none,
        shape: const RoundedRectangleBorder(borderRadius: SuhamaRadii.md),
        labelStyle: tunedText.labelLarge?.copyWith(color: scheme.onSurface),
        secondaryLabelStyle: tunedText.labelLarge?.copyWith(
          color: scheme.onSecondaryContainer,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          shape: const StadiumBorder(),
          textStyle: tunedText.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: const StadiumBorder(),
          side: BorderSide(color: scheme.outlineVariant),
          textStyle: tunedText.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: const StadiumBorder(),
          textStyle: tunedText.labelLarge,
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        constraints: const BoxConstraints(minHeight: 52, maxHeight: 56),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16),
        ),
        textStyle: WidgetStatePropertyAll(
          tunedText.bodyLarge?.copyWith(color: scheme.onSurface),
        ),
        hintStyle: WidgetStatePropertyAll(
          tunedText.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        constraints: const BoxConstraints(maxWidth: SuhamaSizes.sheetMaxWidth),
        shape: const RoundedRectangleBorder(borderRadius: SuhamaRadii.sheet),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: SuhamaRadii.xxl),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        border: OutlineInputBorder(
          borderRadius: SuhamaRadii.md,
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: SuhamaRadii.md,
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: SuhamaRadii.md,
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: SuhamaRadii.md,
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: SuhamaRadii.md,
          borderSide: BorderSide(color: scheme.error, width: 2),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: SuhamaRadii.md,
          borderSide: BorderSide(
            color: scheme.onSurface.withValues(alpha: 0.12),
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: SuhamaSpacing.lg,
          vertical: SuhamaSpacing.md,
        ),
        labelStyle: tunedText.bodyLarge?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        floatingLabelStyle: tunedText.bodySmall?.copyWith(
          color: scheme.primary,
        ),
        hintStyle: tunedText.bodyLarge?.copyWith(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
        ),
        errorStyle: tunedText.bodySmall?.copyWith(color: scheme.error),
        helperStyle: tunedText.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: tunedText.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
        shape: const RoundedRectangleBorder(borderRadius: SuhamaRadii.lg),
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: Colors.transparent,
        labelColor: scheme.onSecondaryContainer,
        unselectedLabelColor: scheme.onSurfaceVariant,
        labelStyle: tunedText.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        unselectedLabelStyle: tunedText.labelLarge,
        indicatorSize: TabBarIndicatorSize.tab,
        splashBorderRadius: SuhamaRadii.pill,
      ),
      listTileTheme: ListTileThemeData(
        shape: const RoundedRectangleBorder(borderRadius: SuhamaRadii.lg),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.45),
        thickness: 1,
        space: 1,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHighest,
      ),
    );
  }
}
