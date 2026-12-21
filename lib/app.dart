import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config.dart';
import 'core/simkl_auth.dart';
import 'screens/shell/app_shell.dart';
import 'theme/app_theme.dart';

class TsuzuriApp extends ConsumerWidget {
  const TsuzuriApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(simklAuthProvider);
    final ThemeSettings themeSettings = ref.watch(themeSettingsProvider);

    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        final ColorScheme lightScheme =
            (themeSettings.useDynamicColor && lightDynamic != null)
            ? lightDynamic.harmonized()
            : ColorScheme.fromSeed(
                seedColor: AppTheme.fallbackSeed,
                brightness: Brightness.light,
              );
        final ColorScheme darkScheme =
            (themeSettings.useDynamicColor && darkDynamic != null)
            ? darkDynamic.harmonized()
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
      },
    );
  }
}
