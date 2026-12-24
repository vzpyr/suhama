import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/ai/ai_client.dart';
import 'package:suhama/ai/ai_settings.dart';
import 'package:suhama/players/text/text_ai_settings_screen.dart';
import 'package:suhama/players/text/text_page_model.dart';
import 'package:suhama/players/text/text_reader_screen.dart';

class _MemoryStore implements AiSettingsStore {
  _MemoryStore(this.settings);

  AiSettings? settings;

  @override
  Future<AiSettings?> read() async => settings;

  @override
  Future<void> write(AiSettings next) async {
    settings = next;
  }
}

class _FakeCall {
  _FakeCall({
    required this.prompt,
    required this.cancelToken,
    required this.onDelta,
  });

  final String prompt;
  final CancelToken cancelToken;
  final void Function(String delta)? onDelta;
}

typedef _FakeHandler = Future<String> Function(_FakeCall call);

class _FakeClient implements AiClient {
  _FakeClient({
    this.answer = 'AI CHAPTER TEXT',
    this.models = const [],
    this.handler,
    this.testResult = 'OK',
  });

  final String answer;
  List<String> models;
  _FakeHandler? handler;
  final String testResult;
  final List<String> prompts = [];
  final List<String?> testEfforts = [];
  int testConnectionCalls = 0;

  @override
  Future<List<String>> listModels({
    required String baseUrl,
    required String apiKey,
  }) async {
    return models;
  }

  @override
  Future<String> testConnection({
    required String baseUrl,
    required String apiKey,
    required String model,
    String? reasoningEffort,
  }) async {
    testConnectionCalls++;
    testEfforts.add(reasoningEffort);
    return testResult;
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
    prompts.add(prompt);
    final _FakeCall call = _FakeCall(
      prompt: prompt,
      cancelToken: cancelToken,
      onDelta: onDelta,
    );
    if (handler != null) {
      return handler!(call);
    }
    onDelta?.call(answer);
    return answer;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/wakelock'),
          (MethodCall call) async => null,
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/wakelock'),
          null,
        );
  });

  testWidgets('reader toggles AI text and opens the manager sheet', (
    WidgetTester tester,
  ) async {
    final _MemoryStore store = _MemoryStore(
      const AiSettings(
        enabled: true,
        apiKey: 'key',
        model: 'model',
        requestStrategy: AiRequestStrategy.whole,
        promptMode: AiPromptMode.custom,
        customPrompt: 'MOD: {text}',
      ),
    );
    final _FakeClient client = _FakeClient();
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiSettingsStoreProvider.overrideWithValue(store),
          aiClientProvider.overrideWithValue(client),
        ],
        child: MaterialApp(
          home: TextReaderScreen(
            title: 'Test',
            chapterLabel: 'Chapter 1',
            sources: const [
              ReaderTextSource(
                label: 'Chapter 1',
                content: 'Original chapter text.',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Show AI text'), findsOneWidget);
    expect(find.byTooltip('AI manager'), findsOneWidget);

    await tester.tap(find.byTooltip('Show AI text'));
    await tester.pumpAndSettle();

    expect(client.prompts, ['MOD: Original chapter text.']);
    expect(find.text('AI text · Chapter 1'), findsOneWidget);
    expect(find.byTooltip('Show original text'), findsOneWidget);
    expect(find.byTooltip('AI manager'), findsOneWidget);

    await tester.tap(find.byTooltip('AI manager'));
    await tester.pumpAndSettle();
    expect(find.text('AI manager'), findsOneWidget);
    expect(find.text('Whole chapter'), findsOneWidget);
    expect(find.text('Done: AI CHAPTER TEXT'), findsOneWidget);
    expect(find.text('Parallel requests'), findsNothing);

    await tester.tap(find.text('Whole chapter'));
    await tester.pumpAndSettle();
    expect(find.text('Status'), findsOneWidget);
    expect(find.text('Prompt'), findsOneWidget);
    expect(find.text('Source text'), findsOneWidget);
    expect(find.text('Response'), findsOneWidget);
    expect(find.text('MOD: Original chapter text.'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show original text'));
    await tester.pumpAndSettle();
    expect(find.text('AI text · Chapter 1'), findsNothing);
    expect(find.text('Chapter 1'), findsOneWidget);
  });

  testWidgets('stopped AI processing stays stopped across view toggles', (
    WidgetTester tester,
  ) async {
    final _MemoryStore store = _MemoryStore(
      const AiSettings(
        enabled: true,
        apiKey: 'key',
        model: 'model',
        requestStrategy: AiRequestStrategy.whole,
        promptMode: AiPromptMode.custom,
        customPrompt: '{text}',
      ),
    );
    final _FakeClient client = _FakeClient(
      handler: (_FakeCall call) async {
        call.onDelta?.call('partial');
        await call.cancelToken.whenCancel;
        throw const AiCancelledException();
      },
    );
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiSettingsStoreProvider.overrideWithValue(store),
          aiClientProvider.overrideWithValue(client),
        ],
        child: const MaterialApp(
          home: TextReaderScreen(
            title: 'Test',
            chapterLabel: 'Chapter 1',
            sources: [
              ReaderTextSource(
                label: 'Chapter 1',
                content: 'Original chapter text.',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show AI text'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(client.prompts.length, 1);
    await tester.tap(find.byTooltip('AI manager'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('AI manager'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show original text'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show AI text'));
    await tester.pumpAndSettle();
    expect(find.text('AI processing stopped'), findsOneWidget);
    expect(client.prompts.length, 1);
  });

  testWidgets('AI loading shows partial streaming text before completion', (
    WidgetTester tester,
  ) async {
    final _MemoryStore store = _MemoryStore(
      const AiSettings(
        enabled: true,
        apiKey: 'key',
        model: 'model',
        requestStrategy: AiRequestStrategy.whole,
        promptMode: AiPromptMode.custom,
        customPrompt: '{text}',
      ),
    );
    final _FakeClient client = _FakeClient(
      handler: (_FakeCall call) async {
        call.onDelta?.call('Live partial text');
        await call.cancelToken.whenCancel;
        throw const AiCancelledException();
      },
    );
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiSettingsStoreProvider.overrideWithValue(store),
          aiClientProvider.overrideWithValue(client),
        ],
        child: const MaterialApp(
          home: TextReaderScreen(
            title: 'Test',
            chapterLabel: 'Chapter 1',
            sources: [
              ReaderTextSource(
                label: 'Chapter 1',
                content: 'Original chapter text.',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show AI text'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Generating AI text'), findsNothing);
    expect(find.text('AI text · Chapter 1'), findsOneWidget);
    await tester.tap(find.byTooltip('AI manager'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Stop'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
  });

  testWidgets('reader keeps finished units when another unit fails', (
    WidgetTester tester,
  ) async {
    final String content = List<String>.filled(
      80,
      'The quick brown fox jumps over the lazy dog near the quiet harbor.',
    ).join('\n\n');
    final _MemoryStore store = _MemoryStore(
      const AiSettings(
        enabled: true,
        apiKey: 'key',
        model: 'model',
        requestStrategy: AiRequestStrategy.page,
        promptMode: AiPromptMode.custom,
        customPrompt: '{text}',
      ),
    );
    int calls = 0;
    final _FakeClient client = _FakeClient(
      handler: (_FakeCall call) async {
        calls++;
        if (calls == 1) {
          return 'First page result.';
        }
        throw StateError('boom');
      },
    );
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiSettingsStoreProvider.overrideWithValue(store),
          aiClientProvider.overrideWithValue(client),
        ],
        child: MaterialApp(
          home: TextReaderScreen(
            title: 'Test',
            chapterLabel: 'Chapter 1',
            sources: [ReaderTextSource(label: 'Chapter 1', content: content)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show AI text'));
    await tester.pumpAndSettle();
    expect(calls, greaterThan(1));
    expect(find.text('Could not generate AI text'), findsNothing);
    expect(find.byType(Slider), findsOneWidget);
  });

  testWidgets('AI settings test connection calls client and shows result', (
    WidgetTester tester,
  ) async {
    final _MemoryStore store = _MemoryStore(
      const AiSettings(
        enabled: true,
        apiKey: 'key',
        model: 'model',
        reasoningEffort: AiReasoningEffort.medium,
      ),
    );
    final _FakeClient client = _FakeClient(testResult: 'OK');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiSettingsStoreProvider.overrideWithValue(store),
          aiClientProvider.overrideWithValue(client),
        ],
        child: const MaterialApp(home: TextAiSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test connection'));
    await tester.pumpAndSettle();
    expect(client.testConnectionCalls, 1);
    expect(client.testEfforts, ['medium']);
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets(
    'AI result cache restores same chapter and clears on new chapter',
    (WidgetTester tester) async {
      final _MemoryStore store = _MemoryStore(
        const AiSettings(
          enabled: true,
          apiKey: 'key',
          model: 'model',
          requestStrategy: AiRequestStrategy.whole,
          promptMode: AiPromptMode.custom,
          customPrompt: 'MOD: {text}',
        ),
      );
      final _FakeClient firstClient = _FakeClient(answer: 'CACHED AI');
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            aiSettingsStoreProvider.overrideWithValue(store),
            aiClientProvider.overrideWithValue(firstClient),
          ],
          child: const MaterialApp(
            home: TextReaderScreen(
              title: 'Test',
              chapterLabel: 'Chapter 1',
              sources: [
                ReaderTextSource(
                  label: 'Chapter 1',
                  content: 'Original chapter text.',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show AI text'));
      await tester.pumpAndSettle();
      expect(firstClient.prompts.length, 1);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('text_ai_cache'), isNotNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final _FakeClient secondClient = _FakeClient(answer: 'SHOULD NOT RUN');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            aiSettingsStoreProvider.overrideWithValue(store),
            aiClientProvider.overrideWithValue(secondClient),
          ],
          child: const MaterialApp(
            home: TextReaderScreen(
              title: 'Test',
              chapterLabel: 'Chapter 1',
              sources: [
                ReaderTextSource(
                  label: 'Chapter 1',
                  content: 'Original chapter text.',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show AI text'));
      await tester.pumpAndSettle();
      expect(secondClient.prompts, isEmpty);
      expect(find.text('AI text · Chapter 1'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final _FakeClient thirdClient = _FakeClient(answer: 'NEW AI');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            aiSettingsStoreProvider.overrideWithValue(store),
            aiClientProvider.overrideWithValue(thirdClient),
          ],
          child: const MaterialApp(
            home: TextReaderScreen(
              title: 'Test',
              chapterLabel: 'Chapter 2',
              sources: [
                ReaderTextSource(
                  label: 'Chapter 2',
                  content: 'A completely different chapter.',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      final SharedPreferences prefsAfter =
          await SharedPreferences.getInstance();
      expect(prefsAfter.getString('text_ai_cache'), isNull);
    },
  );

  testWidgets('reader shows setup error when AI settings are incomplete', (
    WidgetTester tester,
  ) async {
    final _MemoryStore store = _MemoryStore(
      const AiSettings(enabled: true, apiKey: '', model: ''),
    );
    final _FakeClient client = _FakeClient();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiSettingsStoreProvider.overrideWithValue(store),
          aiClientProvider.overrideWithValue(client),
        ],
        child: const MaterialApp(
          home: TextReaderScreen(
            title: 'Test',
            chapterLabel: 'Chapter 1',
            sources: [
              ReaderTextSource(
                label: 'Chapter 1',
                content: 'Original chapter text.',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show AI text'));
    await tester.pumpAndSettle();
    expect(find.text('AI is not ready'), findsOneWidget);
    expect(find.text('Open AI settings'), findsOneWidget);
    expect(client.prompts, isEmpty);
  });

  testWidgets('page strategy sends one request per rendered page', (
    WidgetTester tester,
  ) async {
    final String content = List<String>.filled(
      80,
      'The quick brown fox jumps over the lazy dog near the quiet harbor.',
    ).join('\n\n');
    final _MemoryStore store = _MemoryStore(
      const AiSettings(
        enabled: true,
        apiKey: 'key',
        model: 'model',
        requestStrategy: AiRequestStrategy.page,
        promptMode: AiPromptMode.custom,
        customPrompt: '{text}',
      ),
    );
    final _FakeClient client = _FakeClient(answer: 'Page text.');
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiSettingsStoreProvider.overrideWithValue(store),
          aiClientProvider.overrideWithValue(client),
        ],
        child: MaterialApp(
          home: TextReaderScreen(
            title: 'Test',
            chapterLabel: 'Chapter 1',
            sources: [ReaderTextSource(label: 'Chapter 1', content: content)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final int pageCount =
        tester.widget<Slider>(find.byType(Slider)).max.round() + 1;
    expect(pageCount, greaterThan(1));
    await tester.tap(find.byTooltip('Show AI text'));
    await tester.pumpAndSettle();
    expect(client.prompts.length, pageCount);
    for (final String prompt in client.prompts) {
      expect(prompt.trim(), isNotEmpty);
    }
  });

  testWidgets('AI settings model picker searches and selects a model', (
    WidgetTester tester,
  ) async {
    final _MemoryStore store = _MemoryStore(
      const AiSettings(enabled: true, apiKey: 'key', model: 'old-model'),
    );
    final _FakeClient client = _FakeClient(
      models: const ['zeta-model', 'alpha-model'],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiSettingsStoreProvider.overrideWithValue(store),
          aiClientProvider.overrideWithValue(client),
        ],
        child: const MaterialApp(home: TextAiSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Model'));
    await tester.pumpAndSettle();
    expect(find.text('alpha-model'), findsOneWidget);
    expect(find.text('zeta-model'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'alp');
    await tester.pumpAndSettle();
    expect(find.text('alpha-model'), findsOneWidget);
    expect(find.text('zeta-model'), findsNothing);
    await tester.tap(find.text('alpha-model'));
    await tester.pumpAndSettle();
    expect(store.settings?.model, 'alpha-model');
    expect(find.text('alpha-model'), findsOneWidget);
  });
}
