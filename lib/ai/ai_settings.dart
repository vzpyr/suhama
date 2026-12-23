import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const String defaultAiBaseUrl = 'https://api.openai.com/v1';
const String aiTextPlaceholder = '{text}';
const int defaultAiChunkSize = 4000;
const int aiChunkSizeMin = 200;
const int aiChunkSizeMax = 50000;
const int defaultAiMaxConcurrency = 1;
const int aiMaxConcurrencyMin = 1;
const int aiMaxConcurrencyMax = 8;

enum AiReasoningEffort {
  defaultEffort,
  none,
  off,
  low,
  medium,
  high,
  xhigh,
  max;

  String get label => switch (this) {
    AiReasoningEffort.defaultEffort => 'Default',
    AiReasoningEffort.none => 'None',
    AiReasoningEffort.off => 'Off',
    AiReasoningEffort.low => 'Low',
    AiReasoningEffort.medium => 'Medium',
    AiReasoningEffort.high => 'High',
    AiReasoningEffort.xhigh => 'Extra high',
    AiReasoningEffort.max => 'Max',
  };

  String? get apiValue => switch (this) {
    AiReasoningEffort.defaultEffort => null,
    AiReasoningEffort.none => 'none',
    AiReasoningEffort.off => 'off',
    AiReasoningEffort.low => 'low',
    AiReasoningEffort.medium => 'medium',
    AiReasoningEffort.high => 'high',
    AiReasoningEffort.xhigh => 'xhigh',
    AiReasoningEffort.max => 'max',
  };

  static AiReasoningEffort fromName(String? value) {
    for (final AiReasoningEffort effort in AiReasoningEffort.values) {
      if (effort.name == value) {
        return effort;
      }
    }
    return AiReasoningEffort.defaultEffort;
  }
}

enum AiPromptMode {
  translation,
  custom;

  String get label => switch (this) {
    AiPromptMode.translation => 'Translation',
    AiPromptMode.custom => 'Custom',
  };

  static AiPromptMode fromName(String? value) {
    for (final AiPromptMode mode in AiPromptMode.values) {
      if (mode.name == value) {
        return mode;
      }
    }
    return AiPromptMode.translation;
  }
}

enum AiRequestStrategy {
  whole,
  chunked,
  page;

  String get label => switch (this) {
    AiRequestStrategy.whole => 'Whole chapter',
    AiRequestStrategy.chunked => 'Whole chapter, chunked',
    AiRequestStrategy.page => 'One request per page',
  };

  String get description => switch (this) {
    AiRequestStrategy.whole => 'Send the entire chapter in one request',
    AiRequestStrategy.chunked =>
      'Send the chapter in chunks that end at sentence boundaries',
    AiRequestStrategy.page => 'Send each rendered page as a separate request',
  };

  static AiRequestStrategy fromName(String? value) {
    for (final AiRequestStrategy strategy in AiRequestStrategy.values) {
      if (strategy.name == value) {
        return strategy;
      }
    }
    return AiRequestStrategy.chunked;
  }
}

String normalizeAiBaseUrl(String raw) {
  String value = raw.trim();
  while (value.endsWith('/')) {
    value = value.substring(0, value.length - 1);
  }
  const List<String> suffixes = ['/chat/completions', '/models'];
  bool changed = true;
  while (changed) {
    changed = false;
    for (final String suffix in suffixes) {
      if (value.endsWith(suffix)) {
        value = value.substring(0, value.length - suffix.length);
        while (value.endsWith('/')) {
          value = value.substring(0, value.length - 1);
        }
        changed = true;
      }
    }
  }
  return value;
}

String? validateAiBaseUrl(String raw) {
  final String trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return 'Enter a base URL';
  }
  final Uri? uri = Uri.tryParse(trimmed);
  if (uri == null ||
      !uri.isAbsolute ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    return 'Enter a valid URL';
  }
  return null;
}

String buildAiPrompt(AiSettings settings, String text) {
  switch (settings.promptMode) {
    case AiPromptMode.translation:
      final String language = settings.targetLanguage.trim();
      return 'Translate this piece of text 1:1 into $language with the exact same paragraphs/structure/layout/line breaks without any other text:\n\n$text';
    case AiPromptMode.custom:
      return settings.customPrompt.trim().replaceAll(aiTextPlaceholder, text);
  }
}

String aiOutputConfigFingerprint(AiSettings settings) {
  final String payload = jsonEncode({
    'baseUrl': normalizeAiBaseUrl(settings.baseUrl),
    'apiKey': settings.apiKey,
    'model': settings.model,
    'promptMode': settings.promptMode.name,
    'targetLanguage': settings.targetLanguage,
    'customPrompt': settings.customPrompt,
    'requestStrategy': settings.requestStrategy.name,
    'chunkSize': settings.chunkSize,
    'reasoningEffort': settings.reasoningEffort.name,
  });
  return sha256.convert(utf8.encode(payload)).toString();
}

class AiSettings {
  const AiSettings({
    this.enabled = false,
    this.baseUrl = defaultAiBaseUrl,
    this.apiKey = '',
    this.model = '',
    this.promptMode = AiPromptMode.translation,
    this.targetLanguage = 'English',
    this.customPrompt = '',
    this.requestStrategy = AiRequestStrategy.chunked,
    this.chunkSize = defaultAiChunkSize,
    this.reasoningEffort = AiReasoningEffort.defaultEffort,
    this.streamResponses = true,
    this.maxConcurrency = defaultAiMaxConcurrency,
  });

  final bool enabled;
  final String baseUrl;
  final String apiKey;
  final String model;
  final AiPromptMode promptMode;
  final String targetLanguage;
  final String customPrompt;
  final AiRequestStrategy requestStrategy;
  final int chunkSize;
  final AiReasoningEffort reasoningEffort;
  final bool streamResponses;
  final int maxConcurrency;

  bool hasSameOutputConfig(AiSettings other) {
    return baseUrl == other.baseUrl &&
        apiKey == other.apiKey &&
        model == other.model &&
        promptMode == other.promptMode &&
        targetLanguage == other.targetLanguage &&
        customPrompt == other.customPrompt &&
        requestStrategy == other.requestStrategy &&
        chunkSize == other.chunkSize &&
        reasoningEffort == other.reasoningEffort;
  }

  String? get configurationError {
    if (validateAiBaseUrl(baseUrl) != null) {
      return 'Set a valid base URL in AI settings';
    }
    if (apiKey.trim().isEmpty) {
      return 'Set an API key in AI settings';
    }
    if (model.trim().isEmpty) {
      return 'Select a model in AI settings';
    }
    switch (promptMode) {
      case AiPromptMode.translation:
        if (targetLanguage.trim().isEmpty) {
          return 'Set a translation language in AI settings';
        }
      case AiPromptMode.custom:
        final String prompt = customPrompt.trim();
        if (prompt.isEmpty) {
          return 'Set a custom prompt in AI settings';
        }
        if (!prompt.contains(aiTextPlaceholder)) {
          return 'Include {text} in the custom prompt in AI settings';
        }
    }
    return null;
  }

  AiSettings copyWith({
    bool? enabled,
    String? baseUrl,
    String? apiKey,
    String? model,
    AiPromptMode? promptMode,
    String? targetLanguage,
    String? customPrompt,
    AiRequestStrategy? requestStrategy,
    int? chunkSize,
    AiReasoningEffort? reasoningEffort,
    bool? streamResponses,
    int? maxConcurrency,
  }) {
    return AiSettings(
      enabled: enabled ?? this.enabled,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      promptMode: promptMode ?? this.promptMode,
      targetLanguage: targetLanguage ?? this.targetLanguage,
      customPrompt: customPrompt ?? this.customPrompt,
      requestStrategy: requestStrategy ?? this.requestStrategy,
      chunkSize: chunkSize ?? this.chunkSize,
      reasoningEffort: reasoningEffort ?? this.reasoningEffort,
      streamResponses: streamResponses ?? this.streamResponses,
      maxConcurrency: maxConcurrency ?? this.maxConcurrency,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'enabled': enabled,
      'baseUrl': baseUrl,
      'apiKey': apiKey,
      'model': model,
      'promptMode': promptMode.name,
      'targetLanguage': targetLanguage,
      'customPrompt': customPrompt,
      'requestStrategy': requestStrategy.name,
      'chunkSize': chunkSize,
      'reasoningEffort': reasoningEffort.name,
      'streamResponses': streamResponses,
      'maxConcurrency': maxConcurrency,
    };
  }

  factory AiSettings.fromJson(Map<String, dynamic> json) {
    final Object? rawChunkSize = json['chunkSize'];
    final int chunkSize = rawChunkSize is int
        ? rawChunkSize.clamp(aiChunkSizeMin, aiChunkSizeMax)
        : defaultAiChunkSize;
    final Object? rawConcurrency = json['maxConcurrency'];
    final int maxConcurrency = rawConcurrency is int
        ? rawConcurrency.clamp(aiMaxConcurrencyMin, aiMaxConcurrencyMax)
        : defaultAiMaxConcurrency;
    return AiSettings(
      enabled: json['enabled'] == true,
      baseUrl: _jsonString(json['baseUrl']) ?? defaultAiBaseUrl,
      apiKey: _jsonString(json['apiKey']) ?? '',
      model: _jsonString(json['model']) ?? '',
      promptMode: AiPromptMode.fromName(_jsonString(json['promptMode'])),
      targetLanguage: _jsonString(json['targetLanguage']) ?? 'English',
      customPrompt: _jsonString(json['customPrompt']) ?? '',
      requestStrategy: AiRequestStrategy.fromName(
        _jsonString(json['requestStrategy']),
      ),
      chunkSize: chunkSize,
      reasoningEffort: AiReasoningEffort.fromName(
        _jsonString(json['reasoningEffort']),
      ),
      streamResponses: json['streamResponses'] != false,
      maxConcurrency: maxConcurrency,
    );
  }

  static String? _jsonString(Object? value) {
    return value is String ? value : null;
  }

  @override
  bool operator ==(Object other) {
    return other is AiSettings &&
        other.enabled == enabled &&
        other.baseUrl == baseUrl &&
        other.apiKey == apiKey &&
        other.model == model &&
        other.promptMode == promptMode &&
        other.targetLanguage == targetLanguage &&
        other.customPrompt == customPrompt &&
        other.requestStrategy == requestStrategy &&
        other.chunkSize == chunkSize &&
        other.reasoningEffort == reasoningEffort &&
        other.streamResponses == streamResponses &&
        other.maxConcurrency == maxConcurrency;
  }

  @override
  int get hashCode => Object.hash(
    enabled,
    baseUrl,
    apiKey,
    model,
    promptMode,
    targetLanguage,
    customPrompt,
    requestStrategy,
    chunkSize,
    reasoningEffort,
    streamResponses,
    maxConcurrency,
  );
}

abstract interface class AiSettingsStore {
  Future<AiSettings?> read();

  Future<void> write(AiSettings settings);
}

class KeystoreAiSettingsStore implements AiSettingsStore {
  KeystoreAiSettingsStore({FlutterSecureStorage? storage})
    : _storage =
          storage ?? const FlutterSecureStorage(aOptions: AndroidOptions());

  static const String _key = 'ai_reader_settings';

  final FlutterSecureStorage _storage;

  @override
  Future<AiSettings?> read() async {
    final String? raw = await _storage.read(key: _key);
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return AiSettings.fromJson(decoded);
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> write(AiSettings settings) async {
    await _storage.write(key: _key, value: jsonEncode(settings.toJson()));
  }
}

final aiSettingsStoreProvider = Provider<AiSettingsStore>((ref) {
  return KeystoreAiSettingsStore();
});

final aiSettingsProvider = NotifierProvider<AiSettingsNotifier, AiSettings>(
  AiSettingsNotifier.new,
);

class AiSettingsNotifier extends Notifier<AiSettings> {
  bool _userModified = false;
  int _updateGeneration = 0;
  Future<void> _writeQueue = Future<void>.value();

  @override
  AiSettings build() {
    Future<void>.microtask(_load);
    return const AiSettings();
  }

  Future<void> _load() async {
    try {
      final AiSettings? loaded = await ref.read(aiSettingsStoreProvider).read();
      if (!ref.mounted || _userModified || loaded == null) {
        return;
      }
      state = loaded;
    } catch (_) {}
  }

  Future<void> update(AiSettings next) async {
    if (next == state) {
      return;
    }
    _userModified = true;
    final int generation = ++_updateGeneration;
    final AiSettings previous = state;
    state = next;
    final AiSettingsStore store = ref.read(aiSettingsStoreProvider);
    final Future<void> write = _writeQueue.then((_) => store.write(next));
    _writeQueue = write.then<void>((_) {}, onError: (Object _) {});
    try {
      await write;
    } catch (_) {
      if (ref.mounted && generation == _updateGeneration && state == next) {
        state = previous;
      }
      rethrow;
    }
  }
}
