import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'security/app_lock_models.dart';
import 'security/app_lock_providers.dart';
import 'theme/app_theme.dart';

Duration? _noRetry(int retryCount, Object error) => null;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final ThemeSettings initialThemeSettings =
      ThemeSettingsNotifier.readFromPreferences(prefs);
  final AppLockSettings initialAppLockSettings =
      AppLockNotifier.readFromPreferences(prefs);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(
    ProviderScope(
      retry: _noRetry,
      overrides: [
        initialThemeSettingsProvider.overrideWithValue(initialThemeSettings),
        initialAppLockSettingsProvider.overrideWithValue(
          initialAppLockSettings,
        ),
      ],
      child: const SuhamaApp(),
    ),
  );
}
