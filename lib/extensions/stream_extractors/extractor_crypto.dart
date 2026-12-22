import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;

String decryptCryptoJs(String cipherText, String password) {
  try {
    final Uint8List bytes = base64.decode(base64.normalize(cipherText.trim()));
    if (bytes.length <= 16) {
      return '';
    }
    final Uint8List salt = bytes.sublist(8, 16);
    final Uint8List cipher = bytes.sublist(16);
    final List<int> material = _evpBytesToKey(password, salt);
    return _aesDecrypt(
      cipher,
      material.sublist(0, 32),
      material.sublist(32, 48),
    );
  } catch (_) {
    return '';
  }
}

String decryptCryptoJsWithSalt(
  String cipherText,
  String saltHex,
  String password,
) {
  try {
    final Uint8List bytes = base64.decode(base64.normalize(cipherText.trim()));
    final Uint8List salt = hexToBytes(saltHex);
    final List<int> material = _evpBytesToKey(password, salt);
    return _aesDecrypt(
      bytes,
      material.sublist(0, 32),
      material.sublist(32, 48),
    );
  } catch (_) {
    return '';
  }
}

String decryptCryptoJsWithKey(String cipherText, List<int> key, List<int> iv) {
  try {
    final Uint8List bytes = base64.decode(base64.normalize(cipherText.trim()));
    return _aesDecrypt(bytes, key, iv);
  } catch (_) {
    return '';
  }
}

String aesCbcDecryptBase64(String data, List<int> key, List<int> iv) {
  try {
    final Uint8List bytes = base64.decode(base64.normalize(data.trim()));
    return _aesDecrypt(bytes, key, iv);
  } catch (_) {
    return '';
  }
}

String aesCbcEncryptBase64(String plainText, List<int> key, List<int> iv) {
  try {
    final enc.Encrypter encrypter = _aesEncrypter(key);
    final enc.Encrypted encrypted = encrypter.encryptBytes(
      utf8.encode(plainText),
      iv: enc.IV(Uint8List.fromList(iv)),
    );
    return encrypted.base64;
  } catch (_) {
    return '';
  }
}

enc.Encrypter _aesEncrypter(List<int> key) {
  return enc.Encrypter(
    enc.AES(
      enc.Key(Uint8List.fromList(key)),
      mode: enc.AESMode.cbc,
      padding: 'PKCS7',
    ),
  );
}

String _aesDecrypt(List<int> cipher, List<int> key, List<int> iv) {
  final enc.Encrypter encrypter = _aesEncrypter(key);
  final List<int> plain = encrypter.decryptBytes(
    enc.Encrypted(Uint8List.fromList(cipher)),
    iv: enc.IV(Uint8List.fromList(iv)),
  );
  return utf8.decode(plain, allowMalformed: true);
}

List<int> _evpBytesToKey(String password, List<int> salt) {
  final List<int> passwordBytes = utf8.encode(password);
  final List<int> derived = [];
  List<int> previous = const [];
  while (derived.length < 48) {
    final List<int> digest = md5.convert([
      ...previous,
      ...passwordBytes,
      ...salt,
    ]).bytes;
    derived.addAll(digest);
    previous = digest;
  }
  return derived;
}

String bytesToHex(List<int> bytes) {
  final StringBuffer buffer = StringBuffer();
  for (final int byte in bytes) {
    buffer.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

Map<String, String> encryptCryptoJsParts(String password, String plainText) {
  final Random random = Random.secure();
  final List<int> salt = List<int>.generate(8, (_) => random.nextInt(256));
  final List<int> material = _evpBytesToKey(password, salt);
  final List<int> key = material.sublist(0, 32);
  final List<int> iv = material.sublist(32, 48);
  final enc.Encrypter encrypter = _aesEncrypter(key);
  final enc.Encrypted encrypted = encrypter.encryptBytes(
    utf8.encode(plainText),
    iv: enc.IV(Uint8List.fromList(iv)),
  );
  final String base64Cipher = base64.encode(encrypted.bytes);
  return {
    'cipherText': bytesToHex(utf8.encode(base64Cipher)),
    'password': bytesToHex(utf8.encode(password)),
    'salt': bytesToHex(salt),
    'iv': bytesToHex(iv),
  };
}

Uint8List hexToBytes(String value) {
  String hex = value.trim();
  if (hex.startsWith('0x') || hex.startsWith('0X')) {
    hex = hex.substring(2);
  }
  if (hex.length.isOdd) {
    hex = '0$hex';
  }
  final Uint8List bytes = Uint8List(hex.length ~/ 2);
  for (int i = 0; i < bytes.length; i++) {
    bytes[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return bytes;
}

List<int> rc4(List<int> key, List<int> data) {
  final List<int> state = List<int>.generate(256, (int i) => i);
  int j = 0;
  for (int i = 0; i < 256; i++) {
    j = (j + state[i] + key[i % key.length]) & 255;
    final int temp = state[i];
    state[i] = state[j];
    state[j] = temp;
  }
  final List<int> output = List<int>.filled(data.length, 0);
  int i = 0;
  j = 0;
  for (int k = 0; k < data.length; k++) {
    i = (i + 1) & 255;
    j = (j + state[i]) & 255;
    final int temp = state[i];
    state[i] = state[j];
    state[j] = temp;
    output[k] = data[k] ^ state[(state[i] + state[j]) & 255];
  }
  return output;
}

String randomAlphaNum(int length) {
  const String chars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  final Random random = Random.secure();
  return List<String>.generate(
    length,
    (_) => chars[random.nextInt(chars.length)],
  ).join();
}
