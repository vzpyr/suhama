import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AiCachedUnit {
  const AiCachedUnit({
    required this.label,
    required this.sourceText,
    required this.separatorAfter,
    required this.status,
    required this.result,
    required this.error,
  });

  final String label;
  final String sourceText;
  final String separatorAfter;
  final String status;
  final String result;
  final String? error;

  Map<String, dynamic> toJson() {
    return {
      'label': label,
      'sourceText': sourceText,
      'separatorAfter': separatorAfter,
      'status': status,
      'result': result,
      'error': error,
    };
  }

  factory AiCachedUnit.fromJson(Map<String, dynamic> json) {
    return AiCachedUnit(
      label: json['label'] is String ? json['label'] as String : '',
      sourceText: json['sourceText'] is String
          ? json['sourceText'] as String
          : '',
      separatorAfter: json['separatorAfter'] is String
          ? json['separatorAfter'] as String
          : '',
      status: json['status'] is String ? json['status'] as String : 'stopped',
      result: json['result'] is String ? json['result'] as String : '',
      error: json['error'] is String ? json['error'] as String : null,
    );
  }
}

class AiCacheEntry {
  const AiCacheEntry({
    required this.configFingerprint,
    required this.chapterFingerprint,
    required this.units,
  });

  final String configFingerprint;
  final String chapterFingerprint;
  final List<AiCachedUnit> units;

  Map<String, dynamic> toJson() {
    return {
      'configFingerprint': configFingerprint,
      'chapterFingerprint': chapterFingerprint,
      'units': [for (final AiCachedUnit unit in units) unit.toJson()],
    };
  }

  factory AiCacheEntry.fromJson(Map<String, dynamic> json) {
    final Object? rawUnits = json['units'];
    final List<AiCachedUnit> units = [];
    if (rawUnits is List) {
      for (final Object? entry in rawUnits) {
        if (entry is Map<String, dynamic>) {
          units.add(AiCachedUnit.fromJson(entry));
        } else if (entry is Map) {
          units.add(AiCachedUnit.fromJson(Map<String, dynamic>.from(entry)));
        }
      }
    }
    return AiCacheEntry(
      configFingerprint: json['configFingerprint'] is String
          ? json['configFingerprint'] as String
          : '',
      chapterFingerprint: json['chapterFingerprint'] is String
          ? json['chapterFingerprint'] as String
          : '',
      units: units,
    );
  }
}

String aiChapterFingerprint(String content) {
  return sha256.convert(utf8.encode(content)).toString();
}

abstract interface class AiCacheStore {
  Future<AiCacheEntry?> read();

  Future<void> write(AiCacheEntry entry);

  Future<void> clear();
}

class SharedPreferencesAiCacheStore implements AiCacheStore {
  static const String _key = 'text_ai_cache';

  @override
  Future<AiCacheEntry?> read() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_key);
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return AiCacheEntry.fromJson(decoded);
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> write(AiCacheEntry entry) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(entry.toJson()));
  }

  @override
  Future<void> clear() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}

final aiCacheStoreProvider = Provider<AiCacheStore>((ref) {
  return SharedPreferencesAiCacheStore();
});
