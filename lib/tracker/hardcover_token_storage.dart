import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class HardcoverTokenStore {
  Future<String?> readToken();

  Future<void> writeToken(String token);

  Future<void> deleteToken();
}

class KeystoreHardcoverTokenStore implements HardcoverTokenStore {
  KeystoreHardcoverTokenStore({FlutterSecureStorage? storage})
    : _storage =
          storage ?? const FlutterSecureStorage(aOptions: AndroidOptions());

  static const String _tokenKey = 'hardcover_access_token';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readToken() async {
    final String? value = await _storage.read(key: _tokenKey);
    if (value == null || value.trim().isEmpty) {
      return null;
    }
    return value.trim();
  }

  @override
  Future<void> writeToken(String token) async {
    await _storage.write(key: _tokenKey, value: token.trim());
  }

  @override
  Future<void> deleteToken() async {
    await _storage.delete(key: _tokenKey);
  }
}
