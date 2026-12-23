import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/players/video/anime4k.dart';
import 'package:suhama/players/video/aniskip_client.dart';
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

  test('aniskip settings default safely and persist', () async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);

    final PlayerSettings initial = container.read(playerSettingsProvider);
    expect(initial.aniSkipAutoSkip, isFalse);
    expect(initial.aniSkipOncePerSession, isTrue);

    await container
        .read(playerSettingsProvider.notifier)
        .setAniSkipAutoSkip(true);
    await container
        .read(playerSettingsProvider.notifier)
        .setAniSkipOncePerSession(false);

    final PlayerSettings updated = container.read(playerSettingsProvider);
    expect(updated.aniSkipAutoSkip, isTrue);
    expect(updated.aniSkipOncePerSession, isFalse);

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('player_aniskip_auto_skip'), isTrue);
    expect(prefs.getBool('player_aniskip_once_per_session'), isFalse);
  });

  test('parseAniSkipIntro prefers op and falls back to mixed-op', () {
    final SkipInterval? op = parseAniSkipIntro({
      'found': true,
      'results': [
        {
          'skipType': 'mixed-op',
          'interval': {'startTime': 10.0, 'endTime': 95.0},
        },
        {
          'skipType': 'op',
          'interval': {'startTime': 5.5, 'endTime': 90.5},
        },
      ],
    });
    expect(op, isNotNull);
    expect(op!.skipType, 'op');
    expect(op.startTime, 5.5);
    expect(op.endTime, 90.5);
    expect(op.contains(5.5), isTrue);
    expect(op.contains(88.9), isTrue);
    expect(op.contains(89.5), isFalse);

    final SkipInterval? mixed = parseAniSkipIntro({
      'found': true,
      'results': [
        {
          'skipType': 'ed',
          'interval': {'startTime': 1300.0, 'endTime': 1390.0},
        },
        {
          'skipType': 'mixed-op',
          'interval': {'startTime': 12.0, 'endTime': 97.0},
        },
      ],
    });
    expect(mixed?.skipType, 'mixed-op');

    expect(parseAniSkipIntro({'found': false, 'results': []}), isNull);
    expect(parseAniSkipIntro({'found': true, 'results': []}), isNull);
  });

  testWidgets('player settings panel toggles gestures and aniskip', (
    WidgetTester tester,
  ) async {
    bool? gestures;
    bool? autoSkip;
    bool? oncePerSession;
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
                  gestures = value;
                },
                onAniSkipAutoSkipChanged: (bool value) {
                  autoSkip = value;
                },
                onAniSkipOncePerSessionChanged: (bool value) {
                  oncePerSession = value;
                },
                onClose: () {},
              ),
            ),
          ),
        ),
      ),
    );

    final Finder gestureSwitch = find.widgetWithText(
      SwitchListTile,
      'Volume and brightness gestures',
    );
    final Finder aniSkipSwitch = find.widgetWithText(
      SwitchListTile,
      'AniSkip auto-skip',
    );
    final Finder onceSwitch = find.widgetWithText(
      SwitchListTile,
      'Skip once per session',
    );
    await tester.scrollUntilVisible(
      onceSwitch,
      120,
      scrollable: find.byType(Scrollable),
    );
    expect(gestureSwitch, findsOneWidget);
    expect(aniSkipSwitch, findsOneWidget);
    expect(onceSwitch, findsOneWidget);
    expect(tester.widget<SwitchListTile>(gestureSwitch).value, isFalse);
    expect(tester.widget<SwitchListTile>(aniSkipSwitch).value, isFalse);
    expect(tester.widget<SwitchListTile>(onceSwitch).onChanged, isNull);

    await tester.ensureVisible(gestureSwitch);
    await tester.tap(gestureSwitch);
    await tester.ensureVisible(aniSkipSwitch);
    await tester.tap(aniSkipSwitch);
    await tester.pump();
    expect(gestures, isTrue);
    expect(autoSkip, isTrue);
    expect(oncePerSession, isNull);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => Theme(
              data: playerPanelTheme(Theme.of(context).colorScheme),
              child: PlayerSettingsPanel(
                settings: const PlayerSettings(aniSkipAutoSkip: true),
                onFitModeChanged: (PlayerFitMode _) {},
                onSpeedChanged: (double _) {},
                onAnime4kChanged: (Anime4kPreset _) {},
                onDoubleTapSeekChanged: (int _) {},
                onVolumeBrightnessGesturesChanged: (bool _) {},
                onAniSkipAutoSkipChanged: (bool _) {},
                onAniSkipOncePerSessionChanged: (bool value) {
                  oncePerSession = value;
                },
                onClose: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.ensureVisible(onceSwitch);
    expect(tester.widget<SwitchListTile>(onceSwitch).onChanged, isNotNull);
    await tester.tap(onceSwitch);
    await tester.pump();
    expect(oncePerSession, isFalse);
  });
}
