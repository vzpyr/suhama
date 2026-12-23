import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/players/video/anime4k.dart';
import 'package:suhama/players/video/player_panels.dart';
import 'package:suhama/players/video/player_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('volume and brightness gestures default off and persist', () async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);

    expect(
      container.read(playerSettingsProvider).volumeBrightnessGestures,
      isFalse,
    );

    await container
        .read(playerSettingsProvider.notifier)
        .setVolumeBrightnessGestures(true);
    expect(
      container.read(playerSettingsProvider).volumeBrightnessGestures,
      isTrue,
    );

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('player_volume_brightness_gestures'), isTrue);
  });

  testWidgets('player settings panel toggles volume and brightness gestures', (
    WidgetTester tester,
  ) async {
    bool? toggled;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => Theme(
              data: playerPanelTheme(Theme.of(context).colorScheme),
              child: PlayerSettingsPanel(
                settings: const PlayerSettings(),
                onFitModeChanged: (PlayerFitMode _) {},
                onSpeedChanged: (double _) {},
                onAnime4kChanged: (Anime4kPreset _) {},
                onDoubleTapSeekChanged: (int _) {},
                onVolumeBrightnessGesturesChanged: (bool value) {
                  toggled = value;
                },
                onClose: () {},
              ),
            ),
          ),
        ),
      ),
    );

    final Finder switchFinder = find.widgetWithText(
      SwitchListTile,
      'Volume and brightness gestures',
    );
    expect(switchFinder, findsOneWidget);
    expect(tester.widget<SwitchListTile>(switchFinder).value, isFalse);

    await tester.tap(switchFinder);
    await tester.pump();
    expect(toggled, isTrue);
  });
}
