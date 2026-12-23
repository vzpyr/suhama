import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'yamtrack_tracker_models.dart';

abstract interface class YamtrackTokenStore {
  Future<YamtrackCredentials?> readCredentials();

  Future<void> writeCredentials(YamtrackCredentials credentials);

  Future<void> deleteCredentials();
}

class KeystoreYamtrackTokenStore implements YamtrackTokenStore {
  KeystoreYamtrackTokenStore({FlutterSecureStorage? storage})
    : _storage =
          storage ?? const FlutterSecureStorage(aOptions: AndroidOptions());

  static const String _credentialsKey = 'yamtrack_credentials';

  final FlutterSecureStorage _storage;

  @override
  Future<YamtrackCredentials?> readCredentials() async {
    final String? raw = await _storage.read(key: _credentialsKey);
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return null;
      }
      return YamtrackCredentials.fromJson(
        decoded.map((Object? k, Object? v) => MapEntry('$k', v)),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeCredentials(YamtrackCredentials credentials) async {
    await _storage.write(
      key: _credentialsKey,
      value: jsonEncode(credentials.toJson()),
    );
  }

  @override
  Future<void> deleteCredentials() async {
    await _storage.delete(key: _credentialsKey);
  }
}
