import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/core/models.dart';
import 'package:suhama/extensions/extension_models.dart';
import 'package:suhama/extensions/extension_providers.dart';
import 'package:suhama/extensions/extension_service.dart';
import 'package:suhama/library/library_models.dart';
import 'package:suhama/library/library_providers.dart';
import 'package:suhama/progress/playback_progress_models.dart';
import 'package:suhama/progress/playback_progress_providers.dart';
import 'package:suhama/screens/detail/detail_media_tab.dart';

class _EmptyLibraryNotifier extends LibraryNotifier {
  @override
  Future<List<LibraryEntry>> build() async => const [];
}

class _StaticExtensionsNotifier extends InstalledExtensionsNotifier {
  _StaticExtensionsNotifier(this.records);

  final List<ExtensionRecord> records;

  @override
  Future<List<ExtensionRecord>> build() async => records;
}

class _EmptyProgressNotifier extends PlaybackProgressNotifier {
  @override
  Future<Map<String, PlaybackProgress>> build() async => const {};
}

class _FakeBookExtensionService implements ExtensionService {
  final List<String> chapterCalls = [];

  @override
  Future<ExtensionPagedResult> search(
    ExtensionRecord record,
    String query,
    int page,
  ) async {
    return const ExtensionPagedResult(
      items: [ExtensionMediaItem(id: 'book1', title: 'Test book')],
      hasMore: false,
    );
  }

  @override
  Future<ExtensionDetail> details(ExtensionRecord record, String itemId) async {
    return const ExtensionDetail(
      id: 'book1',
      title: 'Test book',
      entries: [
        ExtensionEntry(id: 'ch1', number: 1, title: 'Chapter one'),
        ExtensionEntry(id: 'ch2', number: 2, title: 'Chapter two'),
        ExtensionEntry(id: 'ch3', number: 3, title: 'Chapter three'),
      ],
    );
  }

  @override
  Future<ExtensionChapterContent> chapter(
    ExtensionRecord record,
    String entryId,
  ) async {
    chapterCalls.add(entryId);
    return ExtensionChapterContent(
      content: 'Content for $entryId.',
      title: 'Loaded $entryId',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

  testWidgets('detail opens full chapter list with lazy chapter navigation', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const ExtensionRecord extension = ExtensionRecord(
      metadata: ExtensionMetadata(
        apiVersion: 1,
        id: 'book_ext',
        title: 'Book extension',
        version: '1.0.0',
        versionCode: 1,
        domain: MediaDomain.books,
      ),
    );
    final _FakeBookExtensionService service = _FakeBookExtensionService();
    const MediaDetail detail = MediaDetail(
      summary: MediaSummary(
        id: 'book1',
        domain: MediaDomain.books,
        provider: 'AniList',
        title: 'Test book',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          installedExtensionsProvider.overrideWith(
            () => _StaticExtensionsNotifier([extension]),
          ),
          extensionServiceProvider.overrideWith((ref) async => service),
          libraryProvider.overrideWith(_EmptyLibraryNotifier.new),
          playbackProgressProvider.overrideWith(_EmptyProgressNotifier.new),
        ],
        child: MaterialApp(
          home: Scaffold(body: DetailMediaTab(detail: detail)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chapter one'), findsOneWidget);

    await tester.tap(find.text('Chapter one'));
    await tester.pumpAndSettle();
    expect(service.chapterCalls, ['ch1']);
    expect(find.byTooltip('Previous chapter'), findsNothing);
    expect(find.byTooltip('Next chapter'), findsOneWidget);
    expect(find.text('Loaded ch1'), findsOneWidget);

    await tester.tap(find.byTooltip('Next chapter'));
    await tester.pumpAndSettle();
    expect(service.chapterCalls, ['ch1', 'ch2']);
    expect(find.byTooltip('Previous chapter'), findsOneWidget);
    expect(find.byTooltip('Next chapter'), findsOneWidget);
    expect(find.text('Loaded ch2'), findsOneWidget);

    await tester.tap(find.byTooltip('Next chapter'));
    await tester.pumpAndSettle();
    expect(service.chapterCalls, ['ch1', 'ch2', 'ch3']);
    expect(find.byTooltip('Next chapter'), findsNothing);
    expect(find.text('Loaded ch3'), findsOneWidget);
  });
}
