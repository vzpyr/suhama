import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/screens/lock/app_lock_gate.dart';
import 'package:suhama/screens/lock/expressive_pin_shapes.dart';
import 'package:suhama/screens/lock/pin_screen.dart';
import 'package:suhama/screens/settings/app_lock_screen.dart';
import 'package:suhama/screens/settings/settings_screen.dart';
import 'package:suhama/security/app_lock_models.dart';
import 'package:suhama/security/app_lock_providers.dart';
import 'package:suhama/security/app_lock_storage.dart';
import 'package:suhama/theme/app_theme.dart';
import 'package:suhama/theme/suhama_tokens.dart';

class _FakePinStore implements AppLockPinStore {
  String? value;

  @override
  Future<void> deletePinHash() async {
    value = null;
  }

  @override
  Future<String?> readPinHash() async => value;

  @override
  Future<void> writePinHash(String newValue) async {
    value = newValue;
  }
}

class _FakeBiometricService implements BiometricAuthService {
  _FakeBiometricService({this.nextResult = BiometricAuthResult.success});

  BiometricAuthResult nextResult;
  int authCalls = 0;
  Completer<BiometricAuthResult>? pendingAuth;

  @override
  Future<BiometricAuthResult> authenticate({required String reason}) async {
    authCalls += 1;
    if (pendingAuth != null) {
      return pendingAuth!.future;
    }
    return nextResult;
  }

  @override
  Future<bool> isAvailable() async => true;
}

Future<void> _enterDigits(WidgetTester tester, String digits) async {
  for (final String digit in digits.split('')) {
    final Finder finder = find.text(digit);
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pump();
  }
}

void main() {
  test('random pin polygon avoids repeating the previous shape', () {
    final math.Random random = math.Random(42);
    RoundedPolygon? previous;
    for (int i = 0; i < 50; i++) {
      final RoundedPolygon next = pickRandomPinPolygon(random, previous);
      expect(next, isNot(previous));
      previous = next;
    }
  });

  test('pin hasher produces salted hashes and verifies accurately', () {
    final String first = AppLockPinHasher.hash('123456');
    final String second = AppLockPinHasher.hash('123456');
    expect(first, isNot(second));
    expect(AppLockPinHasher.verify('123456', first), isTrue);
    expect(AppLockPinHasher.verify('123456', second), isTrue);
    expect(AppLockPinHasher.verify('654321', first), isFalse);
    expect(AppLockPinHasher.verify('123456', 'invalid'), isFalse);
  });

  test('notifier enforces lock state and biometric dependency', () async {
    SharedPreferences.setMockInitialValues({});
    final _FakePinStore pinStore = _FakePinStore();
    final _FakeBiometricService biometrics = _FakeBiometricService();
    final ProviderContainer container = ProviderContainer(
      overrides: [
        initialAppLockSettingsProvider.overrideWithValue(
          const AppLockSettings(),
        ),
        appLockPinStoreProvider.overrideWithValue(pinStore),
        biometricAuthServiceProvider.overrideWithValue(biometrics),
      ],
    );
    addTearDown(container.dispose);

    final AppLockNotifier notifier = container.read(appLockProvider.notifier);
    await notifier.setBiometricsEnabled(true);
    expect(container.read(appLockProvider).settings.biometricsEnabled, isFalse);

    notifier.lock();
    expect(container.read(appLockProvider).isLocked, isFalse);

    await notifier.enableWithPin('246810');
    expect(container.read(appLockProvider).settings.enabled, isTrue);
    expect(container.read(appLockProvider).isLocked, isFalse);
    expect(await notifier.verifyPin('246810'), isTrue);
    expect(await notifier.verifyPin('000000'), isFalse);

    await notifier.setBiometricsEnabled(true);
    expect(container.read(appLockProvider).settings.biometricsEnabled, isTrue);

    notifier.lock();
    expect(container.read(appLockProvider).isLocked, isTrue);

    notifier.unlock();
    expect(container.read(appLockProvider).isLocked, isFalse);

    biometrics.pendingAuth = Completer<BiometricAuthResult>();
    final Future<BiometricAuthResult> authFuture = notifier
        .authenticateWithBiometrics();
    notifier.lock();
    expect(container.read(appLockProvider).isLocked, isFalse);
    biometrics.pendingAuth!.complete(BiometricAuthResult.success);
    expect(await authFuture, BiometricAuthResult.success);

    await notifier.changePin('112233');
    expect(await notifier.verifyPin('246810'), isFalse);
    expect(await notifier.verifyPin('112233'), isTrue);

    await notifier.disable();
    expect(container.read(appLockProvider).settings.enabled, isFalse);
    expect(container.read(appLockProvider).settings.biometricsEnabled, isFalse);
    expect(pinStore.value, isNull);
  });

  test('startup resets enabled flag when stored pin hash is missing', () async {
    SharedPreferences.setMockInitialValues({
      'app_lock_enabled': true,
      'app_lock_biometrics_enabled': true,
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final AppLockSettings initial = AppLockNotifier.readFromPreferences(prefs);
    final ProviderContainer container = ProviderContainer(
      overrides: [
        initialAppLockSettingsProvider.overrideWithValue(initial),
        appLockPinStoreProvider.overrideWithValue(_FakePinStore()),
        biometricAuthServiceProvider.overrideWithValue(_FakeBiometricService()),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(appLockProvider).isLocked, isTrue);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(appLockProvider).settings.enabled, isFalse);
    expect(container.read(appLockProvider).settings.biometricsEnabled, isFalse);
    expect(container.read(appLockProvider).isLocked, isFalse);
    expect(prefs.getBool('app_lock_enabled'), isFalse);
  });

  testWidgets('settings enables app lock with setup pin and biometrics', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final _FakePinStore pinStore = _FakePinStore();
    final _FakeBiometricService biometrics = _FakeBiometricService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialAppLockSettingsProvider.overrideWithValue(
            const AppLockSettings(),
          ),
          appLockPinStoreProvider.overrideWithValue(pinStore),
          biometricAuthServiceProvider.overrideWithValue(biometrics),
        ],
        child: MaterialApp(
          theme: AppTheme.build(
            ColorScheme.fromSeed(seedColor: SuhamaPaletteSwatch.purple.color),
          ),
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Security'), findsOneWidget);
    final Finder settingsList = find
        .ancestor(of: find.text('Security'), matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(
      find.text('App lock'),
      120,
      scrollable: settingsList,
    );
    await tester.pumpAndSettle();
    expect(find.text('Off'), findsOneWidget);
    await tester.tap(find.text('App lock'));
    await tester.pumpAndSettle();

    expect(find.byType(AppLockScreen), findsOneWidget);
    expect(find.text('Locked while app lock is off'), findsNothing);
    expect(find.text('Update your 6-digit PIN'), findsOneWidget);
    expect(find.text('Use fingerprint or face unlock'), findsOneWidget);
    final List<Switch> initialSwitches = tester
        .widgetList<Switch>(find.byType(Switch))
        .toList();
    expect(initialSwitches[0].value, isFalse);
    expect(initialSwitches[1].value, isFalse);
    expect(initialSwitches[1].onChanged, isNull);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    expect(find.byType(PinScreen), findsOneWidget);
    expect(find.text('Set a 6-digit PIN'), findsOneWidget);
    expect(find.byType(ExpressivePinIndicator), findsOneWidget);

    await _enterDigits(tester, '135790');
    await tester.pumpAndSettle();
    expect(find.text('Confirm PIN'), findsOneWidget);

    await _enterDigits(tester, '135799');
    await tester.pump();
    expect(find.text('PINs do not match'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(find.text('Set a 6-digit PIN'), findsOneWidget);

    await _enterDigits(tester, '135790');
    await tester.pumpAndSettle();
    await _enterDigits(tester, '135790');
    await tester.pumpAndSettle();

    expect(find.byType(AppLockScreen), findsOneWidget);
    expect(find.text('App lock enabled'), findsOneWidget);
    expect(pinStore.value, isNotNull);

    final List<Switch> enabledSwitches = tester
        .widgetList<Switch>(find.byType(Switch))
        .toList();
    expect(enabledSwitches[0].value, isTrue);
    expect(enabledSwitches[1].onChanged, isNotNull);

    await tester.tap(find.byType(Switch).at(1));
    await tester.pumpAndSettle();
    expect(biometrics.authCalls, 1);
    expect(tester.widgetList<Switch>(find.byType(Switch)).last.value, isTrue);
    expect(find.text('Biometric unlock enabled'), findsOneWidget);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(find.text('Enter current PIN'), findsOneWidget);
    await _enterDigits(tester, '135790');
    await tester.pumpAndSettle();
    expect(find.text('App lock disabled'), findsOneWidget);
    expect(pinStore.value, isNull);
    expect(
      tester.widgetList<Switch>(find.byType(Switch)).last.onChanged,
      isNull,
    );
  });

  testWidgets('app lock gate blocks app until pin or biometric unlock', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'app_lock_enabled': true,
      'app_lock_biometrics_enabled': true,
    });
    final _FakePinStore pinStore = _FakePinStore()
      ..value = AppLockPinHasher.hash('224466');
    final _FakeBiometricService biometrics = _FakeBiometricService(
      nextResult: BiometricAuthResult.canceled,
    );
    int innerTaps = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialAppLockSettingsProvider.overrideWithValue(
            const AppLockSettings(enabled: true, biometricsEnabled: true),
          ),
          appLockPinStoreProvider.overrideWithValue(pinStore),
          biometricAuthServiceProvider.overrideWithValue(biometrics),
        ],
        child: MaterialApp(
          theme: AppTheme.build(
            ColorScheme.fromSeed(seedColor: SuhamaPaletteSwatch.purple.color),
          ),
          builder: (BuildContext context, Widget? child) {
            return AppLockGate(child: child ?? const SizedBox.shrink());
          },
          home: Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => innerTaps += 1,
                child: const Text('Secret action'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Enter PIN'), findsOneWidget);
    expect(find.byTooltip('Use biometrics'), findsOneWidget);
    expect(biometrics.authCalls, 1);

    await tester.tap(find.text('Secret action'), warnIfMissed: false);
    await tester.pump();
    expect(innerTaps, 0);

    await _enterDigits(tester, '000000');
    await tester.pump();
    expect(find.text('Incorrect PIN'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(milliseconds: 600));

    await _enterDigits(tester, '224466');
    await tester.pumpAndSettle();
    expect(find.text('Enter PIN'), findsNothing);

    await tester.tap(find.text('Secret action'));
    await tester.pump();
    expect(innerTaps, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Enter PIN'), findsOneWidget);
    expect(biometrics.authCalls, 2);

    biometrics.nextResult = BiometricAuthResult.success;
    final Finder bioButton = find.byTooltip('Use biometrics');
    await tester.ensureVisible(bioButton);
    await tester.tap(bioButton);
    await tester.pumpAndSettle();
    expect(biometrics.authCalls, 3);
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(AppLockGate)),
    );
    expect(container.read(appLockProvider).isLocked, isFalse);
    await tester.pumpAndSettle();
    expect(find.text('Enter PIN'), findsNothing);
  });

  testWidgets('pin screen stays scrollable in compact viewport', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(960, 1200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialAppLockSettingsProvider.overrideWithValue(
            const AppLockSettings(),
          ),
          appLockPinStoreProvider.overrideWithValue(_FakePinStore()),
          biometricAuthServiceProvider.overrideWithValue(
            _FakeBiometricService(),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.build(
            ColorScheme.fromSeed(seedColor: SuhamaPaletteSwatch.purple.color),
          ),
          home: const PinScreen(mode: PinScreenMode.setup),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.byType(ExpressivePinKeypad), findsOneWidget);
  });
}
