import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const MethodChannel _channel = MethodChannel('me.tsuzuri/theme');

class SystemColorSchemes {
  const SystemColorSchemes({required this.light, required this.dark});

  final ColorScheme light;
  final ColorScheme dark;
}

Future<SystemColorSchemes?> fetchSystemColorSchemes() async {
  try {
    final Map<Object?, Object?>? response = await _channel
        .invokeMethod<Map<Object?, Object?>>('getColorSchemes');
    if (response == null) {
      return null;
    }
    final Map<Object?, Object?>? light = _mapOrNull(response['light']);
    final Map<Object?, Object?>? dark = _mapOrNull(response['dark']);
    if (light == null || dark == null) {
      return null;
    }
    return SystemColorSchemes(
      light: _parseScheme(light, Brightness.light),
      dark: _parseScheme(dark, Brightness.dark),
    );
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  } on FormatException {
    return null;
  }
}

Map<Object?, Object?>? _mapOrNull(Object? value) {
  return value is Map<Object?, Object?> ? value : null;
}

ColorScheme _parseScheme(Map<Object?, Object?> map, Brightness brightness) {
  Color color(String key) {
    final Object? value = map[key];
    if (value is! int) {
      throw FormatException('Missing color role: $key');
    }
    return Color(value);
  }

  return ColorScheme(
    brightness: brightness,
    primary: color('primary'),
    onPrimary: color('onPrimary'),
    primaryContainer: color('primaryContainer'),
    onPrimaryContainer: color('onPrimaryContainer'),
    primaryFixed: color('primaryFixed'),
    primaryFixedDim: color('primaryFixedDim'),
    onPrimaryFixed: color('onPrimaryFixed'),
    onPrimaryFixedVariant: color('onPrimaryFixedVariant'),
    secondary: color('secondary'),
    onSecondary: color('onSecondary'),
    secondaryContainer: color('secondaryContainer'),
    onSecondaryContainer: color('onSecondaryContainer'),
    secondaryFixed: color('secondaryFixed'),
    secondaryFixedDim: color('secondaryFixedDim'),
    onSecondaryFixed: color('onSecondaryFixed'),
    onSecondaryFixedVariant: color('onSecondaryFixedVariant'),
    tertiary: color('tertiary'),
    onTertiary: color('onTertiary'),
    tertiaryContainer: color('tertiaryContainer'),
    onTertiaryContainer: color('onTertiaryContainer'),
    tertiaryFixed: color('tertiaryFixed'),
    tertiaryFixedDim: color('tertiaryFixedDim'),
    onTertiaryFixed: color('onTertiaryFixed'),
    onTertiaryFixedVariant: color('onTertiaryFixedVariant'),
    error: color('error'),
    onError: color('onError'),
    errorContainer: color('errorContainer'),
    onErrorContainer: color('onErrorContainer'),
    surface: color('surface'),
    onSurface: color('onSurface'),
    surfaceDim: color('surfaceDim'),
    surfaceBright: color('surfaceBright'),
    surfaceContainerLowest: color('surfaceContainerLowest'),
    surfaceContainerLow: color('surfaceContainerLow'),
    surfaceContainer: color('surfaceContainer'),
    surfaceContainerHigh: color('surfaceContainerHigh'),
    surfaceContainerHighest: color('surfaceContainerHighest'),
    onSurfaceVariant: color('onSurfaceVariant'),
    outline: color('outline'),
    outlineVariant: color('outlineVariant'),
    shadow: color('shadow'),
    scrim: color('scrim'),
    inverseSurface: color('inverseSurface'),
    onInverseSurface: color('onInverseSurface'),
    inversePrimary: color('inversePrimary'),
    surfaceTint: color('surfaceTint'),
  );
}
