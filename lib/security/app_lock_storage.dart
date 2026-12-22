import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import 'app_lock_models.dart';

abstract interface class AppLockPinStore {
  Future<String?> readPinHash();

  Future<void> writePinHash(String value);

  Future<void> deletePinHash();
}

class KeystoreAppLockPinStore implements AppLockPinStore {
  KeystoreAppLockPinStore({FlutterSecureStorage? storage})
    : _storage =
          storage ?? const FlutterSecureStorage(aOptions: AndroidOptions());

  static const String _pinKey = 'app_lock_pin_hash';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readPinHash() async {
    final String? value = await _storage.read(key: _pinKey);
    if (value == null || value.trim().isEmpty) {
      return null;
    }
    return value.trim();
  }

  @override
  Future<void> writePinHash(String value) async {
    await _storage.write(key: _pinKey, value: value.trim());
  }

  @override
  Future<void> deletePinHash() async {
    await _storage.delete(key: _pinKey);
  }
}

abstract final class AppLockPinHasher {
  static final Random _random = Random.secure();

  static String hash(String pin, {String? salt}) {
    final String effectiveSalt =
        salt ??
        base64Url.encode(List<int>.generate(16, (_) => _random.nextInt(256)));
    final Digest digest = sha256.convert(utf8.encode('$effectiveSalt:$pin'));
    return '$effectiveSalt:${digest.toString()}';
  }

  static bool verify(String pin, String stored) {
    final int separator = stored.indexOf(':');
    if (separator <= 0 || separator >= stored.length - 1) {
      return false;
    }
    final String salt = stored.substring(0, separator);
    final String expected = stored.substring(separator + 1);
    final String actual = sha256.convert(utf8.encode('$salt:$pin')).toString();
    if (actual.length != expected.length) {
      return false;
    }
    int diff = 0;
    for (int i = 0; i < actual.length; i++) {
      diff |= actual.codeUnitAt(i) ^ expected.codeUnitAt(i);
    }
    return diff == 0;
  }
}

abstract interface class BiometricAuthService {
  Future<bool> isAvailable();

  Future<BiometricAuthResult> authenticate({required String reason});
}

class LocalBiometricAuthService implements BiometricAuthService {
  LocalBiometricAuthService({LocalAuthentication? auth})
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> isAvailable() async {
    try {
      final bool canCheck = await _auth.canCheckBiometrics;
      if (!canCheck) {
        return false;
      }
      final List<BiometricType> enrolled = await _auth.getAvailableBiometrics();
      return enrolled.isNotEmpty;
    } on LocalAuthException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<BiometricAuthResult> authenticate({required String reason}) async {
    try {
      final bool didAuthenticate = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        sensitiveTransaction: false,
      );
      return didAuthenticate
          ? BiometricAuthResult.success
          : BiometricAuthResult.failed;
    } on LocalAuthException catch (error) {
      return switch (error.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout ||
        LocalAuthExceptionCode.userRequestedFallback =>
          BiometricAuthResult.canceled,
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout =>
          BiometricAuthResult.lockedOut,
        LocalAuthExceptionCode.noBiometricsEnrolled ||
        LocalAuthExceptionCode.noBiometricHardware ||
        LocalAuthExceptionCode.noCredentialsSet ||
        LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable =>
          BiometricAuthResult.unavailable,
        _ => BiometricAuthResult.failed,
      };
    } catch (_) {
      return BiometricAuthResult.failed;
    }
  }
}
