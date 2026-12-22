import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_lock_models.dart';
import 'app_lock_storage.dart';

final initialAppLockSettingsProvider = Provider<AppLockSettings?>(
  (ref) => null,
);

final appLockPinStoreProvider = Provider<AppLockPinStore>(
  (ref) => KeystoreAppLockPinStore(),
);

final biometricAuthServiceProvider = Provider<BiometricAuthService>(
  (ref) => LocalBiometricAuthService(),
);

class AppLockNotifier extends Notifier<AppLockState> {
  static const String _keyEnabled = 'app_lock_enabled';
  static const String _keyBiometricsEnabled = 'app_lock_biometrics_enabled';

  static AppLockSettings readFromPreferences(SharedPreferences prefs) {
    final bool enabled = prefs.getBool(_keyEnabled) ?? false;
    final bool biometrics = enabled
        ? (prefs.getBool(_keyBiometricsEnabled) ?? false)
        : false;
    return AppLockSettings(enabled: enabled, biometricsEnabled: biometrics);
  }

  @override
  AppLockState build() {
    final AppLockSettings? initial = ref.read(initialAppLockSettingsProvider);
    Future.microtask(_refreshBiometrics);
    if (initial != null) {
      if (initial.enabled) {
        Future.microtask(_verifyStoredPinExists);
      }
      return AppLockState(settings: initial, isLocked: initial.enabled);
    }
    Future.microtask(_load);
    return const AppLockState();
  }

  Future<void> _load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!ref.mounted) {
      return;
    }
    final AppLockSettings loaded = readFromPreferences(prefs);
    if (loaded.enabled) {
      final String? stored = await ref
          .read(appLockPinStoreProvider)
          .readPinHash();
      if (!ref.mounted) {
        return;
      }
      if (stored == null) {
        await prefs.setBool(_keyEnabled, false);
        await prefs.setBool(_keyBiometricsEnabled, false);
        state = state.copyWith(
          settings: const AppLockSettings(),
          isLocked: false,
        );
        return;
      }
    }
    state = state.copyWith(settings: loaded, isLocked: loaded.enabled);
  }

  Future<void> _verifyStoredPinExists() async {
    final String? stored = await ref
        .read(appLockPinStoreProvider)
        .readPinHash();
    if (!ref.mounted || !state.settings.enabled || stored != null) {
      return;
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyEnabled, false);
    await prefs.setBool(_keyBiometricsEnabled, false);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(settings: const AppLockSettings(), isLocked: false);
  }

  Future<void> _refreshBiometrics() async {
    final bool available = await ref
        .read(biometricAuthServiceProvider)
        .isAvailable();
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(biometricsAvailable: available);
  }

  Future<void> refreshBiometrics() => _refreshBiometrics();

  Future<void> enableWithPin(String pin) async {
    final String hashed = AppLockPinHasher.hash(pin);
    await ref.read(appLockPinStoreProvider).writePinHash(hashed);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyEnabled, true);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      settings: state.settings.copyWith(enabled: true),
      isLocked: false,
    );
  }

  Future<void> changePin(String pin) async {
    final String hashed = AppLockPinHasher.hash(pin);
    await ref.read(appLockPinStoreProvider).writePinHash(hashed);
  }

  Future<void> disable() async {
    await ref.read(appLockPinStoreProvider).deletePinHash();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyEnabled, false);
    await prefs.setBool(_keyBiometricsEnabled, false);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(settings: const AppLockSettings(), isLocked: false);
  }

  Future<bool> verifyPin(String pin) async {
    final String? stored = await ref
        .read(appLockPinStoreProvider)
        .readPinHash();
    if (stored == null) {
      return false;
    }
    return AppLockPinHasher.verify(pin, stored);
  }

  Future<void> setBiometricsEnabled(bool enabled) async {
    if (!state.settings.enabled) {
      return;
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBiometricsEnabled, enabled);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      settings: state.settings.copyWith(biometricsEnabled: enabled),
    );
  }

  Future<BiometricAuthResult> authenticateWithBiometrics({
    String reason = 'Unlock Suhama',
  }) async {
    if (state.isAuthenticatingBiometric) {
      return BiometricAuthResult.canceled;
    }
    state = state.copyWith(isAuthenticatingBiometric: true);
    try {
      final BiometricAuthResult result = await ref
          .read(biometricAuthServiceProvider)
          .authenticate(reason: reason);
      return result;
    } finally {
      if (ref.mounted) {
        state = state.copyWith(isAuthenticatingBiometric: false);
      }
    }
  }

  void lock() {
    if (!state.settings.enabled || state.isAuthenticatingBiometric) {
      return;
    }
    if (!state.isLocked) {
      state = state.copyWith(isLocked: true);
    }
  }

  void unlock() {
    if (state.isLocked) {
      state = state.copyWith(isLocked: false);
    }
  }
}

final appLockProvider = NotifierProvider<AppLockNotifier, AppLockState>(
  AppLockNotifier.new,
);
