import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config.dart';
import 'screens/shell/app_shell.dart';
import 'theme/app_theme.dart';
import 'theme/system_color_scheme.dart';

class TsuzuriApp extends ConsumerWidget {
  const TsuzuriApp({super.key, this.systemColorSchemes});

  final SystemColorSchemes? systemColorSchemes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeSettings themeSettings = ref.watch(themeSettingsProvider);
    final bool useSystemColors =
        themeSettings.useDynamicColor && systemColorSchemes != null;
    final ColorScheme lightScheme = useSystemColors
        ? systemColorSchemes!.light
        : ColorScheme.fromSeed(
            seedColor: AppTheme.fallbackSeed,
            brightness: Brightness.light,
          );
    final ColorScheme darkScheme = useSystemColors
        ? systemColorSchemes!.dark
        : ColorScheme.fromSeed(
            seedColor: AppTheme.fallbackSeed,
            brightness: Brightness.dark,
          );

    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      themeMode: themeSettings.mode,
      theme: AppTheme.build(lightScheme),
      darkTheme: AppTheme.build(darkScheme),
      builder: (BuildContext context, Widget? child) {
        final Brightness brightness = Theme.of(context).brightness;
        final Brightness iconBrightness = brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: iconBrightness,
            statusBarBrightness: brightness,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: iconBrightness,
            systemNavigationBarContrastEnforced: false,
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const AppShell(),
    );
  }
}
