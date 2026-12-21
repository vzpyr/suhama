import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ThemeSettings {
  const ThemeSettings({
    this.mode = ThemeMode.system,
    this.useDynamicColor = true,
  });

  final ThemeMode mode;
  final bool useDynamicColor;

  ThemeSettings copyWith({ThemeMode? mode, bool? useDynamicColor}) {
    return ThemeSettings(
      mode: mode ?? this.mode,
      useDynamicColor: useDynamicColor ?? this.useDynamicColor,
    );
  }
}

class ThemeSettingsNotifier extends Notifier<ThemeSettings> {
  @override
  ThemeSettings build() => const ThemeSettings();

  void setMode(ThemeMode mode) {
    state = state.copyWith(mode: mode);
  }

  void setDynamicColor(bool enabled) {
    state = state.copyWith(useDynamicColor: enabled);
  }
}

final themeSettingsProvider =
    NotifierProvider<ThemeSettingsNotifier, ThemeSettings>(
      ThemeSettingsNotifier.new,
    );

abstract final class AppTheme {
  static const Color fallbackSeed = Color(0xFF5B61F6);
  static const String fontFamily = 'GoogleSansFlex';

  static ThemeData build(ColorScheme scheme) {
    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      fontFamily: fontFamily,
    );
  }
}
