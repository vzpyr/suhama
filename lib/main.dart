import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'app.dart';
import 'theme/system_color_scheme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final SystemColorSchemes? systemColorSchemes =
      await fetchSystemColorSchemes();
  runApp(
    ProviderScope(child: TsuzuriApp(systemColorSchemes: systemColorSchemes)),
  );
}
