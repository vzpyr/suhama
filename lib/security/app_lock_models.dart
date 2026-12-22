import 'package:flutter/foundation.dart';

@immutable
class AppLockSettings {
  const AppLockSettings({this.enabled = false, this.biometricsEnabled = false});

  static const int pinLength = 6;

  final bool enabled;
  final bool biometricsEnabled;

  String get statusLabel {
    if (!enabled) {
      return 'Off';
    }
    if (biometricsEnabled) {
      return 'PIN and biometrics enabled';
    }
    return 'PIN enabled';
  }

  AppLockSettings copyWith({bool? enabled, bool? biometricsEnabled}) {
    return AppLockSettings(
      enabled: enabled ?? this.enabled,
      biometricsEnabled: biometricsEnabled ?? this.biometricsEnabled,
    );
  }
}

enum BiometricAuthResult { success, canceled, failed, lockedOut, unavailable }

@immutable
class AppLockState {
  const AppLockState({
    this.settings = const AppLockSettings(),
    this.isLocked = false,
    this.biometricsAvailable = false,
    this.isAuthenticatingBiometric = false,
  });

  final AppLockSettings settings;
  final bool isLocked;
  final bool biometricsAvailable;
  final bool isAuthenticatingBiometric;

  bool get canUseBiometrics =>
      settings.enabled && settings.biometricsEnabled && biometricsAvailable;

  AppLockState copyWith({
    AppLockSettings? settings,
    bool? isLocked,
    bool? biometricsAvailable,
    bool? isAuthenticatingBiometric,
  }) {
    return AppLockState(
      settings: settings ?? this.settings,
      isLocked: isLocked ?? this.isLocked,
      biometricsAvailable: biometricsAvailable ?? this.biometricsAvailable,
      isAuthenticatingBiometric:
          isAuthenticatingBiometric ?? this.isAuthenticatingBiometric,
    );
  }
}
