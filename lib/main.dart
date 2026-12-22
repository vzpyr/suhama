import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/config.dart';
import 'core/network.dart';
import 'core/network_settings.dart';
import 'players/text/text_reader_settings.dart';
import 'security/app_lock_models.dart';
import 'security/app_lock_providers.dart';
import 'theme/app_theme.dart';
import 'theme/custom_font.dart';

Duration? _noRetry(int retryCount, Object error) => null;

Future<void> _preloadFont(CustomFontService service, String fontId) async {
  if (fontId.isEmpty || service.isLoaded(fontId)) {
    return;
  }
  try {
    await service.loadFont(fontId);
  } catch (_) {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final PackageInfo packageInfo = await PackageInfo.fromPlatform();
  AppConfig.setAppVersion(packageInfo.version);
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final ThemeSettings initialThemeSettings =
      ThemeSettingsNotifier.readFromPreferences(prefs);
  final TextReaderSettings initialTextReaderSettings =
      TextReaderSettingsNotifier.readFromPreferences(prefs);
  final AppLockSettings initialAppLockSettings =
      AppLockNotifier.readFromPreferences(prefs);
  final NetworkSettings initialNetworkSettings =
      NetworkSettingsNotifier.readFromPreferences(prefs);
  installNetworkOverrides(initialNetworkSettings);
  final CustomFontService customFontService = CustomFontService(createAppDio());
  await Future.wait([
    _preloadFont(customFontService, initialThemeSettings.fontId),
    if (initialTextReaderSettings.fontId != initialThemeSettings.fontId)
      _preloadFont(customFontService, initialTextReaderSettings.fontId),
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(
    ProviderScope(
      retry: _noRetry,
      overrides: [
        customFontServiceProvider.overrideWithValue(customFontService),
        initialThemeSettingsProvider.overrideWithValue(initialThemeSettings),
        initialTextReaderSettingsProvider.overrideWithValue(
          initialTextReaderSettings,
        ),
        initialAppLockSettingsProvider.overrideWithValue(
          initialAppLockSettings,
        ),
        initialNetworkSettingsProvider.overrideWithValue(
          initialNetworkSettings,
        ),
      ],
      child: const SuhamaApp(),
    ),
  );
}
