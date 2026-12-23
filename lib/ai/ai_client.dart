import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../catalogs/catalog_registry.dart';
import '../core/network.dart';
import 'ai_settings.dart';

class AiCancelledException implements Exception {
  const AiCancelledException();

  @override
  String toString() => 'AI request stopped';
}

abstract interface class AiClient {
  Future<List<String>> listModels({
    required String baseUrl,
    required String apiKey,
  });

  Future<String> complete({
    required String baseUrl,
    required String apiKey,
    required String model,
    required String prompt,
    required bool stream,
    required CancelToken cancelToken,
    String? reasoningEffort,
    void Function(String delta)? onDelta,
    void Function(String delta)? onReasoning,
  });

  Future<String> testConnection({
    required String baseUrl,
    required String apiKey,
    required String model,
    String? reasoningEffort,
  });
}

final aiClientProvider = Provider<AiClient>((ref) {
  return OpenAiClient(ref.watch(dioProvider));
});

class OpenAiClient implements AiClient {
  OpenAiClient(this._dio);

  static const Duration _requestReceiveTimeout = Duration(minutes: 5);
  static const Duration _requestSendTimeout = Duration(seconds: 30);
  static const Duration _requestCancelTimeout = Duration(seconds: 30);
  static const Duration _testConnectionTimeout = Duration(seconds: 60);

  final Dio _dio;

  Map<String, String> _headers(
    String apiKey, {
    bool json = true,
    bool stream = false,
  }) {
    return {
      'Accept': stream ? 'text/event-stream' : 'application/json',
      'Authorization': 'Bearer ${apiKey.trim()}',
      if (json) 'Content-Type': Headers.jsonContentType,
    };
  }

  String _baseUrl(String raw) {
    final String? validationError = validateAiBaseUrl(raw);
    if (validationError != null) {
      throw const AppNetworkException('Set a valid base URL in AI settings');
    }
    return normalizeAiBaseUrl(raw);
  }

  String _apiKey(String raw) {
    final String apiKey = raw.trim();
    if (apiKey.isEmpty) {
      throw const AppNetworkException('Set an API key in AI settings');
    }
    return apiKey;
  }

  String _model(String raw) {
    final String model = raw.trim();
    if (model.isEmpty) {
      throw const AppNetworkException('Select a model in AI settings');
    }
    return model;
  }

  @override
  Future<List<String>> listModels({
    required String baseUrl,
    required String apiKey,
  }) async {
    final String base = _baseUrl(baseUrl);
    final String key = _apiKey(apiKey);
    final Response<dynamic> response;
    try {
      response = await _dio.get<dynamic>(
        '$base/models',
        options: Options(
          headers: _headers(key, json: false),
          receiveTimeout: _requestCancelTimeout,
          sendTimeout: _requestCancelTimeout,
        ),
      );
    } on DioException catch (error) {
      throw await _appErrorFromDio(error);
    }
    final Object? data = response.data;
    final Object? decoded = data is String ? _tryDecodeJson(data) : data;
    if (decoded is! Map) {
      throw const AppNetworkException(
        'Unexpected response from the model list',
      );
    }
    final String? apiError = _apiErrorMessage(decoded);
    if (apiError != null) {
      throw AppNetworkException(apiError);
    }
    final Object? models = decoded['data'];
    if (models is! List) {
      throw const AppNetworkException(
        'Unexpected response from the model list',
      );
    }
    final Set<String> ids = {};
    for (final Object? entry in models) {
      if (entry is Map) {
        final Object? id = entry['id'];
        if (id is String && id.trim().isNotEmpty) {
          ids.add(id.trim());
        }
      }
    }
    final List<String> sorted = ids.toList()
      ..sort((String a, String b) {
        final int result = a.toLowerCase().compareTo(b.toLowerCase());
        return result != 0 ? result : a.compareTo(b);
      });
    return sorted;
  }

  @override
  Future<String> complete({
    required String baseUrl,
    required String apiKey,
    required String model,
    required String prompt,
    required bool stream,
    required CancelToken cancelToken,
    String? reasoningEffort,
    void Function(String delta)? onDelta,
    void Function(String delta)? onReasoning,
  }) async {
    final String base = _baseUrl(baseUrl);
    final String key = _apiKey(apiKey);
    final String modelId = _model(model);
    if (prompt.trim().isEmpty) {
      throw const AppNetworkException('Prompt is empty');
    }
    final Map<String, dynamic> body = {
      'model': modelId,
      'messages': [
        {'role': 'user', 'content': prompt},
      ],
      'stream': stream,
      if (reasoningEffort != null && reasoningEffort.trim().isNotEmpty)
        'reasoning_effort': reasoningEffort.trim(),
    };
    if (!stream) {
      return _completeJson(
        base: base,
        key: key,
        body: body,
        cancelToken: cancelToken,
        onDelta: onDelta,
        onReasoning: onReasoning,
      );
    }
    return _completeStream(
      base: base,
      key: key,
      body: body,
      cancelToken: cancelToken,
      onDelta: onDelta,
      onReasoning: onReasoning,
    );
  }

  @override
  Future<String> testConnection({
    required String baseUrl,
    required String apiKey,
    required String model,
    String? reasoningEffort,
  }) async {
    final String base = _baseUrl(baseUrl);
    final String key = _apiKey(apiKey);
    final String modelId = _model(model);
    final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        '$base/chat/completions',
        data: {
          'model': modelId,
          'messages': [
            {'role': 'user', 'content': 'Reply with OK.'},
          ],
          'stream': false,
          if (reasoningEffort != null && reasoningEffort.trim().isNotEmpty)
            'reasoning_effort': reasoningEffort.trim(),
        },
        options: Options(
          headers: _headers(key),
          contentType: Headers.jsonContentType,
          receiveTimeout: _testConnectionTimeout,
          sendTimeout: _requestSendTimeout,
        ),
      );
    } on DioException catch (error) {
      throw await _appErrorFromDio(error);
    }
    return _parseJsonCompletion(response.data);
  }

  Future<String> _completeJson({
    required String base,
    required String key,
    required Map<String, dynamic> body,
    required CancelToken cancelToken,
    void Function(String delta)? onDelta,
    void Function(String delta)? onReasoning,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        '$base/chat/completions',
        data: body,
        cancelToken: cancelToken,
        options: Options(
          headers: _headers(key),
          contentType: Headers.jsonContentType,
          receiveTimeout: _requestReceiveTimeout,
          sendTimeout: _requestSendTimeout,
        ),
      );
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel || cancelToken.isCancelled) {
        throw const AiCancelledException();
      }
      throw await _appErrorFromDio(error);
    }
    _forwardReasoningFromJson(response.data, onReasoning);
    final String result = _parseJsonCompletion(response.data);
    onDelta?.call(result);
    return result;
  }

  Future<String> _completeStream({
    required String base,
    required String key,
    required Map<String, dynamic> body,
    required CancelToken cancelToken,
    void Function(String delta)? onDelta,
    void Function(String delta)? onReasoning,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        '$base/chat/completions',
        data: body,
        cancelToken: cancelToken,
        options: Options(
          headers: _headers(key, stream: true),
          contentType: Headers.jsonContentType,
          responseType: ResponseType.stream,
          receiveTimeout: _requestReceiveTimeout,
          sendTimeout: _requestSendTimeout,
        ),
      );
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel || cancelToken.isCancelled) {
        throw const AiCancelledException();
      }
      throw await _appErrorFromDio(error);
    }
    final Object? data = response.data;
    if (data is! ResponseBody) {
      _forwardReasoningFromJson(data, onReasoning);
      final String result = _parseJsonCompletion(data);
      onDelta?.call(result);
      return result;
    }
    try {
      final String? contentType = response.headers.value('content-type');
      if (contentType != null && contentType.toLowerCase().contains('json')) {
        final List<int> bytes = await _collectBytes(data, cancelToken);
        final String text = utf8.decode(bytes, allowMalformed: true);
        _forwardReasoningFromJson(text, onReasoning);
        final String result = _parseJsonCompletion(text);
        onDelta?.call(result);
        return result;
      }
      return await _parseSse(data, cancelToken, onDelta, onReasoning);
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel || cancelToken.isCancelled) {
        throw const AiCancelledException();
      }
      throw await _appErrorFromDio(error);
    } on FormatException {
      throw const AppNetworkException(
        'Malformed streaming response from the model',
      );
    }
  }

  Future<List<int>> _collectBytes(
    ResponseBody body,
    CancelToken cancelToken,
  ) async {
    final List<int> bytes = [];
    final StreamIterator<List<int>> iterator = StreamIterator<List<int>>(
      body.stream,
    );
    bool cancelled = false;
    unawaited(
      cancelToken.whenCancel.then<void>((_) {
        cancelled = true;
        iterator.cancel().ignore();
      }),
    );
    try {
      while (await iterator.moveNext()) {
        if (cancelled || cancelToken.isCancelled) {
          throw const AiCancelledException();
        }
        bytes.addAll(iterator.current);
      }
      if (cancelled || cancelToken.isCancelled) {
        throw const AiCancelledException();
      }
    } finally {
      try {
        await iterator.cancel();
      } catch (_) {}
    }
    return bytes;
  }

  Future<String> _parseSse(
    ResponseBody body,
    CancelToken cancelToken,
    void Function(String delta)? onDelta,
    void Function(String delta)? onReasoning,
  ) async {
    final Stream<String> lines = body.stream
        .cast<List<int>>()
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter());
    final StreamIterator<String> iterator = StreamIterator<String>(lines);
    bool cancelled = false;
    unawaited(
      cancelToken.whenCancel.then<void>((_) {
        cancelled = true;
        iterator.cancel().ignore();
      }),
    );
    final StringBuffer buffer = StringBuffer();
    bool sawDone = false;
    String? finishReason;
    try {
      while (await iterator.moveNext()) {
        if (cancelled || cancelToken.isCancelled) {
          throw const AiCancelledException();
        }
        final String line = iterator.current;
        if (line.isEmpty || line.startsWith(':')) {
          continue;
        }
        if (!line.startsWith('data:')) {
          continue;
        }
        final String payload = line.substring(5).trim();
        if (payload.isEmpty) {
          continue;
        }
        if (payload == '[DONE]') {
          sawDone = true;
          continue;
        }
        Object? decoded;
        try {
          decoded = jsonDecode(payload);
        } on FormatException {
          throw const AppNetworkException(
            'Malformed streaming response from the model',
          );
        }
        if (decoded is! Map) {
          continue;
        }
        final String? apiError = _apiErrorMessage(decoded);
        if (apiError != null) {
          throw AppNetworkException(apiError);
        }
        final Object? choicesValue = decoded['choices'];
        if (choicesValue is! List || choicesValue.isEmpty) {
          continue;
        }
        final Object? firstChoice = choicesValue.first;
        if (firstChoice is! Map) {
          continue;
        }
        final Object? reason = firstChoice['finish_reason'];
        if (reason is String && reason.isNotEmpty) {
          finishReason = reason;
        }
        String? chunkText;
        String? chunkReasoning;
        final Object? delta = firstChoice['delta'];
        if (delta is Map) {
          final Object? refusal = delta['refusal'];
          if (refusal is String && refusal.trim().isNotEmpty) {
            throw AppNetworkException(
              'The model refused to respond: ${refusal.trim()}',
            );
          }
          chunkReasoning = _contentText(
            delta['reasoning_content'] ?? delta['reasoning'],
          );
          chunkText = _contentText(delta['content']);
        } else if (firstChoice['text'] is String) {
          chunkText = firstChoice['text'] as String;
        } else if (firstChoice['message'] is Map) {
          chunkText = _contentText((firstChoice['message'] as Map)['content']);
        }
        if (chunkReasoning != null && chunkReasoning.isNotEmpty) {
          onReasoning?.call(chunkReasoning);
        }
        if (chunkText != null && chunkText.isNotEmpty) {
          buffer.write(chunkText);
          onDelta?.call(chunkText);
        }
      }
      if (cancelled || cancelToken.isCancelled) {
        throw const AiCancelledException();
      }
    } finally {
      try {
        await iterator.cancel();
      } catch (_) {}
    }
    _throwIfFinishReasonBad(finishReason);
    if (finishReason == null && !sawDone) {
      throw const AppNetworkException(
        'The connection closed before the response finished',
      );
    }
    final String result = buffer.toString().trim();
    if (result.isEmpty) {
      throw const AppNetworkException('The model returned an empty response');
    }
    return result;
  }

  String _parseJsonCompletion(Object? raw) {
    final Object? decoded = raw is String ? _tryDecodeJson(raw) : raw;
    if (decoded is! Map) {
      throw const AppNetworkException('Unexpected response from the model');
    }
    final String? apiError = _apiErrorMessage(decoded);
    if (apiError != null) {
      throw AppNetworkException(apiError);
    }
    final Object? choicesValue = decoded['choices'];
    if (choicesValue is! List ||
        choicesValue.isEmpty ||
        choicesValue.first is! Map) {
      throw const AppNetworkException('Unexpected response from the model');
    }
    final Map<Object?, Object?> choice = choicesValue.first as Map;
    final Object? message = choice['message'];
    String? content;
    if (message is Map) {
      final Object? refusal = message['refusal'];
      if (refusal is String && refusal.trim().isNotEmpty) {
        throw AppNetworkException(
          'The model refused to respond: ${refusal.trim()}',
        );
      }
      content = _contentText(message['content']);
    } else if (choice['text'] is String) {
      content = choice['text'] as String;
    }
    _throwIfFinishReasonBad(choice['finish_reason']);
    final String result = (content ?? '').trim();
    if (result.isEmpty) {
      throw const AppNetworkException('The model returned an empty response');
    }
    return result;
  }

  String _contentText(Object? content) {
    if (content is String) {
      return content;
    }
    if (content is List) {
      final StringBuffer buffer = StringBuffer();
      for (final Object? part in content) {
        if (part is String) {
          buffer.write(part);
        } else if (part is Map && part['text'] is String) {
          buffer.write(part['text'] as String);
        }
      }
      return buffer.toString();
    }
    return '';
  }

  void _forwardReasoningFromJson(
    Object? raw,
    void Function(String delta)? onReasoning,
  ) {
    if (onReasoning == null) {
      return;
    }
    final Object? decoded = raw is String ? _tryDecodeJson(raw) : raw;
    if (decoded is! Map) {
      return;
    }
    final Object? choices = decoded['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) {
      return;
    }
    final Object? message = (choices.first as Map)['message'];
    if (message is! Map) {
      return;
    }
    final String reasoning = _contentText(
      message['reasoning_content'] ?? message['reasoning'],
    );
    if (reasoning.trim().isNotEmpty) {
      onReasoning(reasoning);
    }
  }

  void _throwIfFinishReasonBad(Object? reason) {
    if (reason is! String) {
      return;
    }
    if (reason == 'length') {
      throw const AppNetworkException(
        'Response was cut off because it reached the model output limit',
      );
    }
    if (reason == 'content_filter') {
      throw const AppNetworkException(
        'Response was blocked by the model safety filter',
      );
    }
  }

  Object? _tryDecodeJson(String raw) {
    try {
      return jsonDecode(raw);
    } on FormatException {
      return null;
    }
  }

  String? _apiErrorMessage(Object? decoded) {
    if (decoded is! Map) {
      return null;
    }
    final Object? error = decoded['error'];
    if (error is Map) {
      final Object? message = error['message'];
      if (message is String && message.trim().isNotEmpty) {
        return message.trim();
      }
    }
    if (error is String && error.trim().isNotEmpty) {
      return error.trim();
    }
    final Object? message = decoded['message'];
    if (message is String && message.trim().isNotEmpty) {
      return message.trim();
    }
    return null;
  }

  Future<AppNetworkException> _appErrorFromDio(DioException error) async {
    final String? message = await _extractErrorMessage(error);
    final String raw = message ?? describeDioError(error);
    return AppNetworkException(
      cleanErrorText(raw),
      statusCode: error.response?.statusCode,
    );
  }

  Future<String?> _extractErrorMessage(DioException error) async {
    final Object? data = error.response?.data;
    if (data is Map) {
      return _apiErrorMessage(data);
    }
    if (data is ResponseBody) {
      try {
        final List<int> bytes = [];
        await for (final List<int> chunk in data.stream) {
          bytes.addAll(chunk);
          if (bytes.length >= 65536) {
            break;
          }
        }
        return _messageFromText(utf8.decode(bytes, allowMalformed: true));
      } catch (_) {
        return null;
      }
    }
    if (data is String) {
      return _messageFromText(data);
    }
    return null;
  }

  String? _messageFromText(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.startsWith('<')) {
      return null;
    }
    final Object? decoded = _tryDecodeJson(trimmed);
    if (decoded is Map) {
      final String? message = _apiErrorMessage(decoded);
      if (message != null) {
        return message;
      }
    }
    final String line = trimmed.split('\n').first.trim();
    if (line.isEmpty) {
      return null;
    }
    return line.length > 300 ? line.substring(0, 300) : line;
  }
}
