import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:bip340/bip340.dart' as bip340;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const String _hkdfSalt = 'suhama-sync-v1';
const String _nostrPrivInfo = 'nostr-privkey';
const String _payloadAeadInfo = 'payload-aead';
const int syncKeyByteLength = 32;
const int nonceByteLength = 12;
const int macByteLength = 16;

final BigInt _secp256k1Order = BigInt.parse(
  'FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141',
  radix: 16,
);

String bytesToHex(List<int> bytes) {
  final StringBuffer buffer = StringBuffer();
  for (final int byte in bytes) {
    buffer.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

Uint8List hexToBytes(String raw) {
  final String hex = raw.trim().toLowerCase();
  if (hex.length.isOdd || !RegExp(r'^[0-9a-f]+$').hasMatch(hex)) {
    throw const FormatException('Invalid hex key');
  }
  final Uint8List out = Uint8List(hex.length ~/ 2);
  for (int i = 0; i < out.length; i++) {
    out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

Uint8List generateSyncKey() {
  final Random random = Random.secure();
  return Uint8List.fromList(
    List<int>.generate(syncKeyByteLength, (_) => random.nextInt(256)),
  );
}

String normalizeSyncKeyHex(String raw) {
  final String trimmed = raw.trim().toLowerCase();
  final Uint8List bytes = hexToBytes(trimmed);
  if (bytes.length != syncKeyByteLength) {
    throw const FormatException('Sync key must be 64 hexadecimal characters');
  }
  return bytesToHex(bytes);
}

class DerivedSyncKeys {
  const DerivedSyncKeys({
    required this.nostrPrivateKeyHex,
    required this.nostrPublicKeyHex,
    required this.encryptionKey,
  });

  final String nostrPrivateKeyHex;
  final String nostrPublicKeyHex;
  final SecretKey encryptionKey;

  static Future<DerivedSyncKeys> fromSyncKey(Uint8List syncKey) async {
    if (syncKey.length != syncKeyByteLength) {
      throw const FormatException('Sync key must be 32 bytes');
    }
    final Hkdf hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    final SecretKey ikm = SecretKey(syncKey);
    final List<int> salt = utf8.encode(_hkdfSalt);

    final SecretKey rawPriv = await hkdf.deriveKey(
      secretKey: ikm,
      nonce: salt,
      info: utf8.encode(_nostrPrivInfo),
    );
    final List<int> privBytes = await rawPriv.extractBytes();
    final BigInt rawScalar = BigInt.parse(bytesToHex(privBytes), radix: 16);
    final BigInt scalar =
        (rawScalar % (_secp256k1Order - BigInt.one)) + BigInt.one;
    final String nostrPrivateKeyHex = scalar.toRadixString(16).padLeft(64, '0');
    final String nostrPublicKeyHex = bip340.getPublicKey(nostrPrivateKeyHex);

    final SecretKey encryptionKey = await hkdf.deriveKey(
      secretKey: ikm,
      nonce: salt,
      info: utf8.encode(_payloadAeadInfo),
    );
    return DerivedSyncKeys(
      nostrPrivateKeyHex: nostrPrivateKeyHex,
      nostrPublicKeyHex: nostrPublicKeyHex,
      encryptionKey: encryptionKey,
    );
  }
}

Future<Uint8List> encryptSyncPayload({
  required Uint8List plaintext,
  required String logicalPath,
  required SecretKey encryptionKey,
}) async {
  final List<int> compressed = gzip.encode(plaintext);
  final AesGcm algorithm = AesGcm.with256bits();
  final SecretBox box = await algorithm.encrypt(
    compressed,
    secretKey: encryptionKey,
    aad: utf8.encode(logicalPath),
  );
  final Uint8List out = Uint8List(
    nonceByteLength + macByteLength + box.cipherText.length,
  );
  out.setRange(0, nonceByteLength, box.nonce);
  out.setRange(nonceByteLength, nonceByteLength + macByteLength, box.mac.bytes);
  out.setRange(nonceByteLength + macByteLength, out.length, box.cipherText);
  return out;
}

Future<Uint8List> decryptSyncPayload({
  required Uint8List envelope,
  required String logicalPath,
  required SecretKey encryptionKey,
}) async {
  if (envelope.length < nonceByteLength + macByteLength) {
    throw const FormatException('Encrypted sync payload is truncated');
  }
  final List<int> nonce = envelope.sublist(0, nonceByteLength);
  final List<int> mac = envelope.sublist(
    nonceByteLength,
    nonceByteLength + macByteLength,
  );
  final List<int> cipherText = envelope.sublist(
    nonceByteLength + macByteLength,
  );
  final AesGcm algorithm = AesGcm.with256bits();
  final List<int> compressed;
  try {
    compressed = await algorithm.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
      secretKey: encryptionKey,
      aad: utf8.encode(logicalPath),
    );
  } catch (_) {
    throw FormatException('Could not decrypt $logicalPath');
  }
  try {
    return Uint8List.fromList(gzip.decode(compressed));
  } catch (_) {
    throw FormatException('Could not decompress $logicalPath');
  }
}

abstract interface class SyncKeyStore {
  Future<String?> read();
  Future<void> write(String keyHex);
  Future<void> clear();
}

class KeystoreSyncKeyStore implements SyncKeyStore {
  KeystoreSyncKeyStore({FlutterSecureStorage? storage})
    : _storage =
          storage ?? const FlutterSecureStorage(aOptions: AndroidOptions());

  static const String _key = 'nostr_sync_key';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() async {
    final String? value = await _storage.read(key: _key);
    if (value == null || value.trim().isEmpty) {
      return null;
    }
    return normalizeSyncKeyHex(value);
  }

  @override
  Future<void> write(String keyHex) async {
    final String normalized = normalizeSyncKeyHex(keyHex);
    await _storage.write(key: _key, value: normalized);
  }

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
