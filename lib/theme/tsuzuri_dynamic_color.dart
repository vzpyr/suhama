import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/services.dart';
import 'package:material_color_utilities/material_color_utilities.dart';
import 'package:material_ui/material_ui.dart';

class TsuzuriDynamicColorBuilder extends StatefulWidget {
  const TsuzuriDynamicColorBuilder({super.key, required this.builder});

  final Widget Function(ColorScheme? light, ColorScheme? dark) builder;

  @override
  State<TsuzuriDynamicColorBuilder> createState() =>
      _TsuzuriDynamicColorBuilderState();
}

class _TsuzuriDynamicColorBuilderState
    extends State<TsuzuriDynamicColorBuilder> {
  ColorScheme? _light;
  ColorScheme? _dark;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final palette = await DynamicColorPlugin.getCorePalette();
      if (!mounted || palette == null) {
        return;
      }
      setState(() {
        _light = _schemeFromPalette(
          primary: palette.primary,
          secondary: palette.secondary,
          tertiary: palette.tertiary,
          neutral: palette.neutral,
          neutralVariant: palette.neutralVariant,
          error: palette.error,
          brightness: Brightness.light,
        );
        _dark = _schemeFromPalette(
          primary: palette.primary,
          secondary: palette.secondary,
          tertiary: palette.tertiary,
          neutral: palette.neutral,
          neutralVariant: palette.neutralVariant,
          error: palette.error,
          brightness: Brightness.dark,
        );
      });
    } on PlatformException {
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(_light, _dark);
  }
}

ColorScheme _schemeFromPalette({
  required TonalPalette primary,
  required TonalPalette secondary,
  required TonalPalette tertiary,
  required TonalPalette neutral,
  required TonalPalette neutralVariant,
  required TonalPalette error,
  required Brightness brightness,
}) {
  final bool monochrome =
      primary.chroma < 4 && secondary.chroma < 4 && tertiary.chroma < 4;
  final DynamicScheme scheme = DynamicScheme(
    sourceColorHct: primary.getHct(40),
    variant: monochrome ? Variant.monochrome : Variant.tonalSpot,
    isDark: brightness == Brightness.dark,
    primaryPalette: primary,
    secondaryPalette: secondary,
    tertiaryPalette: tertiary,
    neutralPalette: neutral,
    neutralVariantPalette: neutralVariant,
    errorPalette: error,
  );
  Color role(DynamicColor color) => Color(color.getArgb(scheme));
  return ColorScheme(
    brightness: brightness,
    primary: role(MaterialDynamicColors.primary),
    onPrimary: role(MaterialDynamicColors.onPrimary),
    primaryContainer: role(MaterialDynamicColors.primaryContainer),
    onPrimaryContainer: role(MaterialDynamicColors.onPrimaryContainer),
    primaryFixed: role(MaterialDynamicColors.primaryFixed),
    primaryFixedDim: role(MaterialDynamicColors.primaryFixedDim),
    onPrimaryFixed: role(MaterialDynamicColors.onPrimaryFixed),
    onPrimaryFixedVariant: role(MaterialDynamicColors.onPrimaryFixedVariant),
    secondary: role(MaterialDynamicColors.secondary),
    onSecondary: role(MaterialDynamicColors.onSecondary),
    secondaryContainer: role(MaterialDynamicColors.secondaryContainer),
    onSecondaryContainer: role(MaterialDynamicColors.onSecondaryContainer),
    secondaryFixed: role(MaterialDynamicColors.secondaryFixed),
    secondaryFixedDim: role(MaterialDynamicColors.secondaryFixedDim),
    onSecondaryFixed: role(MaterialDynamicColors.onSecondaryFixed),
    onSecondaryFixedVariant: role(
      MaterialDynamicColors.onSecondaryFixedVariant,
    ),
    tertiary: role(MaterialDynamicColors.tertiary),
    onTertiary: role(MaterialDynamicColors.onTertiary),
    tertiaryContainer: role(MaterialDynamicColors.tertiaryContainer),
    onTertiaryContainer: role(MaterialDynamicColors.onTertiaryContainer),
    tertiaryFixed: role(MaterialDynamicColors.tertiaryFixed),
    tertiaryFixedDim: role(MaterialDynamicColors.tertiaryFixedDim),
    onTertiaryFixed: role(MaterialDynamicColors.onTertiaryFixed),
    onTertiaryFixedVariant: role(MaterialDynamicColors.onTertiaryFixedVariant),
    error: role(MaterialDynamicColors.error),
    onError: role(MaterialDynamicColors.onError),
    errorContainer: role(MaterialDynamicColors.errorContainer),
    onErrorContainer: role(MaterialDynamicColors.onErrorContainer),
    outline: role(MaterialDynamicColors.outline),
    outlineVariant: role(MaterialDynamicColors.outlineVariant),
    surface: role(MaterialDynamicColors.surface),
    onSurface: role(MaterialDynamicColors.onSurface),
    surfaceDim: role(MaterialDynamicColors.surfaceDim),
    surfaceBright: role(MaterialDynamicColors.surfaceBright),
    surfaceContainerLowest: role(MaterialDynamicColors.surfaceContainerLowest),
    surfaceContainerLow: role(MaterialDynamicColors.surfaceContainerLow),
    surfaceContainer: role(MaterialDynamicColors.surfaceContainer),
    surfaceContainerHigh: role(MaterialDynamicColors.surfaceContainerHigh),
    surfaceContainerHighest: role(
      MaterialDynamicColors.surfaceContainerHighest,
    ),
    onSurfaceVariant: role(MaterialDynamicColors.onSurfaceVariant),
    inverseSurface: role(MaterialDynamicColors.inverseSurface),
    onInverseSurface: role(MaterialDynamicColors.inverseOnSurface),
    inversePrimary: role(MaterialDynamicColors.inversePrimary),
    shadow: role(MaterialDynamicColors.shadow),
    scrim: role(MaterialDynamicColors.scrim),
    surfaceTint: role(MaterialDynamicColors.surfaceTint),
  );
}
