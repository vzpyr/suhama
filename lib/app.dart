import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config.dart';
import 'core/navigation.dart';
import 'screens/lock/app_lock_gate.dart';
import 'screens/shell/app_shell.dart';
import 'theme/app_theme.dart';
import 'theme/suhama_dynamic_color.dart';
import 'widgets/suhama_messenger.dart';

class SuhamaApp extends ConsumerWidget {
  const SuhamaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeSettings themeSettings = ref.watch(themeSettingsProvider);

    return SuhamaDynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        final bool useDynamic =
            themeSettings.useDynamicColor && lightDynamic != null;
        final ColorScheme lightScheme = useDynamic
            ? lightDynamic.harmonized()
            : ColorScheme.fromSeed(
                seedColor: themeSettings.seedColor,
                brightness: Brightness.light,
                dynamicSchemeVariant: themeSettings.paletteVariant,
              );
        final ColorScheme darkBase = useDynamic && darkDynamic != null
            ? darkDynamic.harmonized()
            : ColorScheme.fromSeed(
                seedColor: themeSettings.seedColor,
                brightness: Brightness.dark,
                dynamicSchemeVariant: themeSettings.paletteVariant,
              );
        final ColorScheme darkScheme = themeSettings.useAmoledDark
            ? AppTheme.amoledScheme(darkBase)
            : darkBase;

        return MaterialApp(
          title: AppConfig.appName,
          debugShowCheckedModeBanner: false,
          navigatorObservers: [appRouteObserver],
          themeMode: themeSettings.mode,
          theme: AppTheme.build(
            lightScheme,
            fontFamily: themeSettings.fontFamily,
          ),
          darkTheme: AppTheme.build(
            darkScheme,
            fontFamily: themeSettings.fontFamily,
          ),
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
              child: SuhamaScaffoldMessenger(
                child: AppLockGate(child: child ?? const SizedBox.shrink()),
              ),
            );
          },
          home: const AppShell(),
        );
      },
    );
  }
}
