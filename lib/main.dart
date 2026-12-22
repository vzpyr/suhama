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
import 'security/app_lock_models.dart';
import 'security/app_lock_providers.dart';
import 'theme/app_theme.dart';

Duration? _noRetry(int retryCount, Object error) => null;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final PackageInfo packageInfo = await PackageInfo.fromPlatform();
  AppConfig.setAppVersion(packageInfo.version);
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final ThemeSettings initialThemeSettings =
      ThemeSettingsNotifier.readFromPreferences(prefs);
  final AppLockSettings initialAppLockSettings =
      AppLockNotifier.readFromPreferences(prefs);
  final NetworkSettings initialNetworkSettings =
      NetworkSettingsNotifier.readFromPreferences(prefs);
  installNetworkOverrides(initialNetworkSettings);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(
    ProviderScope(
      retry: _noRetry,
      overrides: [
        initialThemeSettingsProvider.overrideWithValue(initialThemeSettings),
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
