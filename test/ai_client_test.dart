import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suhama/ai/ai_client.dart';

void main() {
  test(
    'OpenAiClient streams SSE deltas and reasoning before completion',
    () async {
      final HttpServer server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final Completer<String> bodySeen = Completer<String>();
      final Completer<void> releaseContent = Completer<void>();
      final Completer<void> releaseFinal = Completer<void>();
      final StreamSubscription<HttpRequest> subscription = server.listen((
        HttpRequest request,
      ) async {
        final String body = await utf8.decoder.bind(request).join();
        if (!bodySeen.isCompleted) {
          bodySeen.complete(body);
        }
        request.response.bufferOutput = false;
        request.response.headers.set(
          HttpHeaders.contentTypeHeader,
          'text/event-stream',
        );
        request.response.write(
          'data: {"choices":[{"delta":{"reasoning":"think "}}]}\n\n',
        );
        await request.response.flush();
        await releaseContent.future;
        request.response.write(
          'data: {"choices":[{"delta":{"content":"Hello "}}]}\n\n',
        );
        await request.response.flush();
        await releaseFinal.future;
        request.response.write(
          'data: {"choices":[{"delta":{"content":"world"},"finish_reason":"stop"}]}\n\n',
        );
        request.response.write('data: [DONE]\n\n');
        await request.response.close();
      });
      addTearDown(() async {
        if (!releaseContent.isCompleted) {
          releaseContent.complete();
        }
        if (!releaseFinal.isCompleted) {
          releaseFinal.complete();
        }
        await subscription.cancel();
        await server.close(force: true);
      });

      final OpenAiClient client = OpenAiClient(Dio());
      final List<String> deltas = [];
      final List<String> reasoning = [];
      final Completer<void> firstReasoning = Completer<void>();
      final Completer<void> firstDelta = Completer<void>();
      bool completed = false;
      final Future<String> future = client.complete(
        baseUrl: 'http://127.0.0.1:${server.port}/v1',
        apiKey: 'secret',
        model: 'model',
        prompt: 'Prompt',
        stream: true,
        cancelToken: CancelToken(),
        reasoningEffort: 'high',
        onDelta: (String delta) {
          deltas.add(delta);
          if (!firstDelta.isCompleted) {
            firstDelta.complete();
          }
        },
        onReasoning: (String delta) {
          reasoning.add(delta);
          if (!firstReasoning.isCompleted) {
            firstReasoning.complete();
          }
        },
      );
      future.then((_) {
        completed = true;
      });

      await firstReasoning.future.timeout(const Duration(seconds: 5));
      expect(reasoning, ['think ']);
      final String body = await bodySeen.future.timeout(
        const Duration(seconds: 5),
      );
      final Map<String, dynamic> decoded =
          jsonDecode(body) as Map<String, dynamic>;
      expect(decoded['reasoning_effort'], 'high');
      expect(decoded['stream'], isTrue);

      releaseContent.complete();
      await firstDelta.future.timeout(const Duration(seconds: 5));
      expect(deltas, ['Hello ']);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(completed, isFalse);

      releaseFinal.complete();
      expect(await future.timeout(const Duration(seconds: 5)), 'Hello world');
      expect(deltas, ['Hello ', 'world']);
    },
  );

  test('testConnection sends reasoning effort and parses response', () async {
    final HttpServer server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final Completer<String> bodySeen = Completer<String>();
    final StreamSubscription<HttpRequest> subscription = server.listen((
      HttpRequest request,
    ) async {
      final String body = await utf8.decoder.bind(request).join();
      if (!bodySeen.isCompleted) {
        bodySeen.complete(body);
      }
      request.response.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/json',
      );
      request.response.write(
        '{"choices":[{"message":{"content":"OK"},"finish_reason":"stop"}]}',
      );
      await request.response.close();
    });
    addTearDown(() async {
      await subscription.cancel();
      await server.close(force: true);
    });

    final OpenAiClient client = OpenAiClient(Dio());
    final String result = await client.testConnection(
      baseUrl: 'http://127.0.0.1:${server.port}/v1',
      apiKey: 'secret',
      model: 'model',
      reasoningEffort: 'low',
    );
    expect(result, 'OK');
    final Map<String, dynamic> decoded =
        jsonDecode(await bodySeen.future) as Map<String, dynamic>;
    expect(decoded['reasoning_effort'], 'low');
    expect(decoded['stream'], isFalse);
  });
}
