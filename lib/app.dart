import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/config.dart';
import 'core/navigation.dart';
import 'screens/lock/app_lock_gate.dart';
import 'screens/shell/app_shell.dart';
import 'security/app_lock_models.dart';
import 'security/app_lock_providers.dart';
import 'sync/sync_providers.dart';
import 'theme/app_theme.dart';
import 'theme/suhama_dynamic_color.dart';
import 'theme/suhama_scroll.dart';
import 'widgets/suhama_messenger.dart';

class SuhamaApp extends ConsumerStatefulWidget {
  const SuhamaApp({super.key});

  @override
  ConsumerState<SuhamaApp> createState() => _SuhamaAppState();
}

class _SuhamaAppState extends ConsumerState<SuhamaApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(syncControllerProvider.notifier).onAppStarted());
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(syncControllerProvider.notifier).onAppResumed());
    } else if (state == AppLifecycleState.paused) {
      unawaited(ref.read(syncControllerProvider.notifier).onAppPaused());
    }
  }

  void _handleEscape() {
    final AppLockState lockState = ref.read(appLockProvider);
    if (lockState.settings.enabled && lockState.isLocked) {
      return;
    }
    final FocusNode? focus = FocusManager.instance.primaryFocus;
    final BuildContext? focusContext = focus?.context;
    if (focusContext != null &&
        focusContext.findAncestorStateOfType<EditableTextState>() != null) {
      focus?.unfocus();
      return;
    }
    final NavigatorState? navigator = _navigatorKey.currentState;
    if (navigator != null && navigator.canPop()) {
      navigator.maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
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
          navigatorKey: _navigatorKey,
          navigatorObservers: [appRouteObserver],
          scrollBehavior: const SuhamaScrollBehavior(),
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
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(
                      LogicalKeyboardKey.escape,
                      includeRepeats: false,
                    ): _handleEscape,
                  },
                  child: AppLockGate(child: child ?? const SizedBox.shrink()),
                ),
              ),
            );
          },
          home: const AppShell(),
        );
      },
    );
  }
}
