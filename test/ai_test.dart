import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suhama/ai/ai_cache.dart';
import 'package:suhama/ai/ai_chunking.dart';
import 'package:suhama/ai/ai_client.dart';
import 'package:suhama/ai/ai_job.dart';
import 'package:suhama/ai/ai_settings.dart';
import 'package:suhama/core/network.dart';

class _Call {
  _Call({
    required this.prompt,
    required this.cancelToken,
    required this.onDelta,
  });

  final String prompt;
  final CancelToken cancelToken;
  final void Function(String delta)? onDelta;
}

typedef _CompleteHandler = Future<String> Function(
  _Call call,
  void Function(String delta) onDelta,
);

class _FakeAiClient implements AiClient {
  _FakeAiClient({_CompleteHandler? handler})
    : handler = handler ?? ((_, __) async => '');

  _CompleteHandler handler;
  final List<_Call> calls = [];

  @override
  Future<List<String>> listModels({
    required String baseUrl,
    required String apiKey,
  }) async {
    return const [];
  }

  @override
  Future<String> testConnection({
    required String baseUrl,
    required String apiKey,
    required String model,
    String? reasoningEffort,
  }) async {
    return handler(
      _Call(prompt: 'test', cancelToken: CancelToken(), onDelta: null),
      (_) {},
    );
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
  }) {
    final _Call call = _Call(
      prompt: prompt,
      cancelToken: cancelToken,
      onDelta: onDelta,
    );
    calls.add(call);
    return handler(call, (String delta) => onDelta?.call(delta));
  }
}

void main() {
  group('chunking', () {
    test('chunks at sentence boundaries and preserves text', () {
      final String content = List<String>.filled(
        3,
        'Hello world. This is sentence two. And three.\n\nNew paragraph here. Final bit.',
      ).join('\n\n');
      final List<AiTextUnitSpec> units = buildChunkedAiUnits(content, 200);
      expect(units.length, greaterThan(1));
      for (final AiTextUnitSpec unit in units) {
        expect(unit.text.length, lessThanOrEqualTo(200));
        expect(unit.text, isNotEmpty);
      }
      final String joined = units
          .map((AiTextUnitSpec unit) => unit.text + unit.separatorAfter)
          .join();
      expect(joined.trim(), content.trim());
      final List<String> sentences = units
          .map((AiTextUnitSpec unit) => unit.text)
          .toList();
      expect(sentences.first, contains('Hello world.'));
      expect(sentences.any((String text) => text.endsWith('.')), isTrue);
    });

    test('splits oversized sentences at whitespace without dropping text', () {
      final String content = List<String>.filled(120, 'word').join(' ');
      final List<AiTextUnitSpec> units = buildChunkedAiUnits(content, 200);
      expect(units.length, greaterThan(1));
      for (final AiTextUnitSpec unit in units) {
        expect(unit.text.length, lessThanOrEqualTo(200));
        expect(unit.text.startsWith(' '), isFalse);
        expect(unit.text.endsWith(' '), isFalse);
      }
      final String joined = units
          .map((AiTextUnitSpec unit) => unit.text + unit.separatorAfter)
          .join();
      expect(joined.trim(), content);
    });

    test('hard splits words longer than the chunk limit', () {
      final String content = 'x' * 450;
      final List<AiTextUnitSpec> units = buildChunkedAiUnits(content, 200);
      expect(units.length, 3);
      expect(units[0].text.length, 200);
      expect(units[1].text.length, 200);
      expect(units[2].text.length, 50);
      expect(units.map((AiTextUnitSpec unit) => unit.text).join(), content);
    });

    test('page units preserve separators between raw pages', () {
      final List<AiTextUnitSpec> units = buildPageAiUnits([
        'First page. ',
        ' Second page.\n',
        'Third page.',
      ]);
      expect(units.length, 3);
      expect(units[0].text, 'First page.');
      expect(units[1].text, 'Second page.');
      expect(units[2].text, 'Third page.');
      expect(units[0].separatorAfter, '  ');
      expect(units[1].separatorAfter, '\n');
      expect(units[2].separatorAfter, '');
    });
  });

  group('settings and prompts', () {
    test('round trips JSON, concurrency, and reasoning effort', () {
      const AiSettings settings = AiSettings(
        enabled: true,
        baseUrl: 'http://localhost:8080/v1',
        apiKey: 'secret',
        model: 'local-model',
        promptMode: AiPromptMode.custom,
        targetLanguage: 'French',
        customPrompt: 'Rewrite {text}',
        requestStrategy: AiRequestStrategy.page,
        chunkSize: 1234,
        reasoningEffort: AiReasoningEffort.high,
        streamResponses: false,
        maxConcurrency: 4,
      );
      final AiSettings decoded = AiSettings.fromJson(settings.toJson());
      expect(decoded, settings);
      expect(decoded.reasoningEffort, AiReasoningEffort.high);
      expect(decoded.maxConcurrency, 4);
      expect(decoded.hashCode, settings.hashCode);
      expect(AiSettings.fromJson(const {}), const AiSettings());
      const AiSettings concurrencyChanged = AiSettings(
        enabled: true,
        baseUrl: 'http://localhost:8080/v1',
        apiKey: 'secret',
        model: 'local-model',
        promptMode: AiPromptMode.custom,
        targetLanguage: 'French',
        customPrompt: 'Rewrite {text}',
        requestStrategy: AiRequestStrategy.page,
        chunkSize: 1234,
        reasoningEffort: AiReasoningEffort.high,
        streamResponses: true,
        maxConcurrency: 2,
      );
      expect(settings.hasSameOutputConfig(concurrencyChanged), isTrue);
      expect(
        aiOutputConfigFingerprint(settings),
        aiOutputConfigFingerprint(concurrencyChanged),
      );
      expect(
        settings.hasSameOutputConfig(
          concurrencyChanged.copyWith(reasoningEffort: AiReasoningEffort.low),
        ),
        isFalse,
      );
    });

    test('validates base URLs and normalizes endpoints', () {
      expect(validateAiBaseUrl(''), 'Enter a base URL');
      expect(validateAiBaseUrl('ftp://example.com'), 'Enter a valid URL');
      expect(validateAiBaseUrl('https://example.com/v1'), isNull);
      expect(
        normalizeAiBaseUrl('https://api.openai.com/v1/chat/completions/'),
        'https://api.openai.com/v1',
      );
      expect(
        normalizeAiBaseUrl('https://api.openai.com/v1/models'),
        'https://api.openai.com/v1',
      );
    });

    test('configuration error reports missing and invalid fields', () {
      const AiSettings empty = AiSettings();
      expect(empty.configurationError, contains('API key'));
      const AiSettings partial = AiSettings(apiKey: 'key');
      expect(partial.configurationError, contains('Select a model'));
      const AiSettings custom = AiSettings(
        apiKey: 'key',
        model: 'model',
        promptMode: AiPromptMode.custom,
        customPrompt: 'No placeholder',
      );
      expect(custom.configurationError, contains('{text}'));
      const AiSettings valid = AiSettings(
        apiKey: 'key',
        model: 'model',
        promptMode: AiPromptMode.custom,
        customPrompt: 'Do: {text}',
      );
      expect(valid.configurationError, isNull);
    });

    test('builds translation and custom prompts', () {
      const AiSettings translation = AiSettings(targetLanguage: 'German');
      expect(
        buildAiPrompt(translation, 'Chapter text'),
        'Translate this piece of text 1:1 into German with the exact same paragraphs/structure/layout/line breaks without any other text:\n\nChapter text',
      );
      const AiSettings custom = AiSettings(
        promptMode: AiPromptMode.custom,
        customPrompt: 'Make it spicy:\n{text}\nKeep {text} layout',
      );
      expect(
        buildAiPrompt(custom, 'Hello'),
        'Make it spicy:\nHello\nKeep Hello layout',
      );
    });

    test('round trips JSON and equality', () {
      const AiSettings settings = AiSettings(
        enabled: true,
        baseUrl: 'http://localhost:8080/v1',
        apiKey: 'secret',
        model: 'local-model',
        promptMode: AiPromptMode.custom,
        targetLanguage: 'French',
        customPrompt: 'Rewrite {text}',
        requestStrategy: AiRequestStrategy.page,
        chunkSize: 1234,
        streamResponses: false,
      );
      final AiSettings decoded = AiSettings.fromJson(settings.toJson());
      expect(decoded, settings);
      expect(decoded.hashCode, settings.hashCode);
      expect(AiSettings.fromJson(const {}), const AiSettings());
    });
  });

  group('job', () {
    test(
      'runs units concurrently and supports per-unit stop and regenerate',
      () async {
        final Completer<void> secondGate = Completer<void>();
        int firstCalls = 0;
        final _FakeAiClient client = _FakeAiClient(
          handler: (_Call call, void Function(String delta) onDelta) async {
            if (call.prompt.contains('one')) {
              firstCalls++;
              if (firstCalls == 1) {
                onDelta('one partial');
                await call.cancelToken.whenCancel;
                throw const AiCancelledException();
              }
              onDelta('one final');
              return 'one final';
            }
            if (call.prompt.contains('two')) {
              onDelta('two partial');
              await secondGate.future;
              return 'two final';
            }
            onDelta('three final');
            return 'three final';
          },
        );
        const AiSettings settings = AiSettings(
          apiKey: 'key',
          model: 'model',
          promptMode: AiPromptMode.custom,
          customPrompt: '{text}',
          maxConcurrency: 2,
        );
        final AiTextJob job = AiTextJob(
          settings: settings,
          client: client,
          units: const [
            AiTextUnitSpec(text: 'one', separatorAfter: ' ', label: 'Unit 1'),
            AiTextUnitSpec(text: 'two', separatorAfter: ' ', label: 'Unit 2'),
            AiTextUnitSpec(text: 'three', separatorAfter: '', label: 'Unit 3'),
          ],
          signature: 'sig',
        );
        addTearDown(job.dispose);
        job.start();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(job.activeCount, 2);
        expect(job.units[0].status, AiUnitStatus.running);
        expect(job.units[1].status, AiUnitStatus.running);
        expect(job.units[2].status, AiUnitStatus.pending);
        job.stopUnit(0);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(job.units[0].status, AiUnitStatus.stopped);
        expect(job.units[1].status, AiUnitStatus.running);
        expect(job.units[2].status, AiUnitStatus.done);
        secondGate.complete();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(job.units[1].status, AiUnitStatus.done);
        expect(job.phase, AiJobPhase.stopped);
        expect(job.displayText, 'two final three final');
        job.regenerateUnit(0);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(job.phase, AiJobPhase.done);
        expect(job.displayText, 'one final two final three final');
      },
    );

    test('stopping a queued unit keeps it from running', () async {
      final Completer<void> gate = Completer<void>();
      final _FakeAiClient client = _FakeAiClient(
        handler: (_Call call, void Function(String delta) onDelta) async {
          onDelta('first');
          await gate.future;
          return 'first done';
        },
      );
      const AiSettings settings = AiSettings(
        apiKey: 'key',
        model: 'model',
        promptMode: AiPromptMode.custom,
        customPrompt: '{text}',
        maxConcurrency: 1,
      );
      final AiTextJob job = AiTextJob(
        settings: settings,
        client: client,
        units: const [
          AiTextUnitSpec(text: 'first', separatorAfter: ' ', label: 'Unit 1'),
          AiTextUnitSpec(text: 'second', separatorAfter: '', label: 'Unit 2'),
        ],
        signature: 'sig',
      );
      addTearDown(job.dispose);
      job.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(job.units[0].status, AiUnitStatus.running);
      expect(job.units[1].status, AiUnitStatus.pending);
      job.stopUnit(1);
      expect(job.units[1].status, AiUnitStatus.stopped);
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(job.units[0].status, AiUnitStatus.done);
      expect(job.units[1].status, AiUnitStatus.stopped);
      expect(client.calls.length, 1);
      expect(job.phase, AiJobPhase.stopped);
    });

    test('changing concurrency starts queued units', () async {
      final List<Completer<void>> gates = [
        Completer<void>(),
        Completer<void>(),
      ];
      int calls = 0;
      final _FakeAiClient client = _FakeAiClient(
        handler: (_Call call, void Function(String delta) onDelta) async {
          final int index = calls++;
          onDelta('unit $index');
          await gates[index].future;
          return 'unit $index done';
        },
      );
      const AiSettings settings = AiSettings(
        apiKey: 'key',
        model: 'model',
        promptMode: AiPromptMode.custom,
        customPrompt: '{text}',
        maxConcurrency: 1,
      );
      final AiTextJob job = AiTextJob(
        settings: settings,
        client: client,
        units: const [
          AiTextUnitSpec(text: 'first', separatorAfter: ' ', label: 'Unit 1'),
          AiTextUnitSpec(text: 'second', separatorAfter: '', label: 'Unit 2'),
        ],
        signature: 'sig',
      );
      addTearDown(job.dispose);
      job.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(client.calls.length, 1);
      expect(job.activeCount, 1);
      job.setConcurrency(2);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(client.calls.length, 2);
      expect(job.activeCount, 2);
      gates[0].complete();
      gates[1].complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(job.phase, AiJobPhase.done);
      expect(job.displayText, 'unit 0 done unit 1 done');
    });

    test('restores cached units as stopped and resumes on demand', () async {
      final _FakeAiClient client = _FakeAiClient(
        handler: (_Call call, void Function(String delta) onDelta) async {
          onDelta('two done');
          return 'two done';
        },
      );
      const AiSettings settings = AiSettings(
        apiKey: 'key',
        model: 'model',
        promptMode: AiPromptMode.custom,
        customPrompt: '{text}',
      );
      final AiTextJob job = AiTextJob(
        settings: settings,
        client: client,
        units: const [
          AiTextUnitSpec(text: 'one', separatorAfter: ' ', label: 'Unit 1'),
          AiTextUnitSpec(text: 'two', separatorAfter: '', label: 'Unit 2'),
        ],
        signature: 'sig',
        cachedUnits: const [
          AiCachedUnit(
            label: 'Unit 1',
            sourceText: 'one',
            separatorAfter: ' ',
            status: 'done',
            result: 'one done',
            error: null,
          ),
          AiCachedUnit(
            label: 'Unit 2',
            sourceText: 'two',
            separatorAfter: '',
            status: 'stopped',
            result: '',
            error: null,
          ),
        ],
      );
      addTearDown(job.dispose);
      expect(job.phase, AiJobPhase.stopped);
      expect(job.displayText, 'one done ');
      expect(client.calls, isEmpty);
      job.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(job.phase, AiJobPhase.done);
      expect(job.displayText, 'one done two done');
      expect(client.calls.length, 1);
      expect(client.calls.single.prompt, 'two');
    });

    test('streams partial text and completes', () async {
      final Completer<void> gate = Completer<void>();
      final _FakeAiClient client = _FakeAiClient(
        handler: (_Call call, void Function(String delta) onDelta) async {
          onDelta('live ');
          await gate.future;
          onDelta('text');
          return 'live text';
        },
      );
      const AiSettings settings = AiSettings(
        apiKey: 'key',
        model: 'model',
        requestStrategy: AiRequestStrategy.whole,
        promptMode: AiPromptMode.custom,
        customPrompt: 'Prompt: {text}',
      );
      final AiTextJob job = AiTextJob(
        settings: settings,
        client: client,
        units: buildWholeChapterAiUnits('Source text'),
        signature: 'sig',
      );
      addTearDown(job.dispose);
      int notifications = 0;
      job.addListener(() => notifications++);
      job.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(job.phase, AiJobPhase.running);
      expect(job.units.single.partial, 'live ');
      expect(job.displayText, 'live');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(notifications, greaterThanOrEqualTo(2));
      expect(job.displayText, 'live');
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(job.phase, AiJobPhase.done);
      expect(job.units.single.status, AiUnitStatus.done);
      expect(job.displayText, 'live text');
      expect(client.calls.single.prompt, 'Prompt: Source text');
    });

    test('stops a running request and resumes cleanly', () async {
      final _FakeAiClient client = _FakeAiClient(
        handler: (_Call call, void Function(String delta) onDelta) async {
          onDelta('partial');
          await call.cancelToken.whenCancel;
          throw const AiCancelledException();
        },
      );
      const AiSettings settings = AiSettings(apiKey: 'key', model: 'model');
      final AiTextJob job = AiTextJob(
        settings: settings,
        client: client,
        units: buildWholeChapterAiUnits('Source'),
        signature: 'sig',
      );
      addTearDown(job.dispose);
      job.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(job.phase, AiJobPhase.running);
      job.stop();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(job.phase, AiJobPhase.stopped);
      expect(job.units.single.status, AiUnitStatus.stopped);
      expect(job.units.single.partial, '');
      expect(job.displayText, '');
      client.handler = (_Call call, void Function(String delta) onDelta) async {
        onDelta('fresh');
        return 'fresh';
      };
      job.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(job.phase, AiJobPhase.done);
      expect(job.displayText, 'fresh');
    });

    test('keeps the previous unit result when regeneration fails', () async {
      final _FakeAiClient client = _FakeAiClient(
        handler: (_Call call, void Function(String delta) onDelta) async {
          return 'first';
        },
      );
      const AiSettings settings = AiSettings(apiKey: 'key', model: 'model');
      final AiTextJob job = AiTextJob(
        settings: settings,
        client: client,
        units: buildWholeChapterAiUnits('Source'),
        signature: 'sig',
      );
      addTearDown(job.dispose);
      job.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(job.phase, AiJobPhase.done);
      expect(job.displayText, 'first');
      client.handler = (_Call call, void Function(String delta) onDelta) async {
        throw const AppNetworkException('boom');
      };
      job.regenerateUnit(0);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(job.phase, AiJobPhase.error);
      expect(job.errorMessage, 'boom');
      expect(job.units.single.status, AiUnitStatus.error);
      expect(job.units.single.result, 'first');
      client.handler = (_Call call, void Function(String delta) onDelta) async {
        return 'second';
      };
      job.regenerateUnit(0);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(job.phase, AiJobPhase.done);
      expect(job.errorMessage, isNull);
      expect(job.displayText, 'second');
    });

    test('regenerate all rebuilds units and joins separators', () async {
      final _FakeAiClient client = _FakeAiClient(
        handler: (_Call call, void Function(String delta) onDelta) async {
          onDelta(call.prompt.replaceFirst('X:', ''));
          return call.prompt.replaceFirst('X:', '');
        },
      );
      const AiSettings settings = AiSettings(
        apiKey: 'key',
        model: 'model',
        promptMode: AiPromptMode.custom,
        customPrompt: 'X:{text}',
        requestStrategy: AiRequestStrategy.page,
      );
      final AiTextJob job = AiTextJob(
        settings: settings,
        client: client,
        units: buildPageAiUnits(['One. ', 'Two.']),
        signature: 'sig',
        rebuildUnits: () => buildPageAiUnits(['One. ', 'Two.', '\nThree.']),
      );
      addTearDown(job.dispose);
      job.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(job.phase, AiJobPhase.done);
      expect(job.units.length, 2);
      expect(job.displayText, 'One. Two.');
      job.regenerateAll();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(job.units.length, 3);
      expect(job.phase, AiJobPhase.done);
      expect(job.displayText, 'One. Two.\nThree.');
    });
  });
}
