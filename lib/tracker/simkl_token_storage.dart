import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'simkl_tracker_models.dart';

abstract interface class SimklTokenStore {
  Future<SimklSessionTokens?> readSession();

  Future<void> writeSession(SimklSessionTokens session);

  Future<void> deleteSession();
}

class KeystoreSimklTokenStore implements SimklTokenStore {
  KeystoreSimklTokenStore({FlutterSecureStorage? storage})
    : _storage =
          storage ?? const FlutterSecureStorage(aOptions: AndroidOptions());

  static const String _sessionKey = 'simkl_oauth_session';

  final FlutterSecureStorage _storage;

  @override
  Future<SimklSessionTokens?> readSession() async {
    final String? raw = await _storage.read(key: _sessionKey);
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return null;
      }
      return SimklSessionTokens.fromJson(
        decoded.map((Object? k, Object? v) => MapEntry('$k', v)),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeSession(SimklSessionTokens session) async {
    await _storage.write(key: _sessionKey, value: jsonEncode(session.toJson()));
  }

  @override
  Future<void> deleteSession() async {
    await _storage.delete(key: _sessionKey);
  }
}
