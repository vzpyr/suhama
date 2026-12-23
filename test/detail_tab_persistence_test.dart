import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/core/models.dart';
import 'package:suhama/extensions/extension_models.dart';
import 'package:suhama/extensions/extension_providers.dart';
import 'package:suhama/extensions/extension_service.dart';
import 'package:suhama/screens/detail/detail_details_tab.dart';
import 'package:suhama/screens/detail/detail_media_tab.dart';

class _StaticExtensionsNotifier extends InstalledExtensionsNotifier {
  _StaticExtensionsNotifier(this._records);

  final List<ExtensionRecord> _records;

  @override
  Future<List<ExtensionRecord>> build() async => _records;
}

class _FakeExtensionService implements ExtensionService {
  int searchCalls = 0;
  int detailCalls = 0;

  @override
  Future<ExtensionPagedResult> search(
    ExtensionRecord record,
    String query,
    int page,
  ) async {
    searchCalls += 1;
    return const ExtensionPagedResult(
      items: [ExtensionMediaItem(id: 'manga_1', title: 'Test Manga')],
      hasMore: false,
    );
  }

  @override
  Future<ExtensionDetail> details(ExtensionRecord record, String itemId) async {
    detailCalls += 1;
    return ExtensionDetail(
      id: itemId,
      title: 'Test Manga',
      entries: [
        for (int i = 1; i <= 160; i++)
          ExtensionEntry(id: 'ch_$i', number: i, title: 'Chapter $i'),
      ],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'detail tabs preserve fetched data, ui state, and scroll offset',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      const ExtensionRecord record = ExtensionRecord(
        metadata: ExtensionMetadata(
          apiVersion: 1,
          id: 'ext_test',
          title: 'Test Extension',
          version: '1.0.0',
          versionCode: 1,
          domain: MediaDomain.manga,
          language: 'en',
        ),
      );
      final _FakeExtensionService fakeService = _FakeExtensionService();
      const MediaSummary summary = MediaSummary(
        id: '42',
        domain: MediaDomain.manga,
        provider: 'anilist',
        title: 'Test Manga',
      );
      final MediaDetail detail = MediaDetail(
        summary: summary,
        description: List<String>.filled(
          18,
          'A long synopsis sentence about a quiet harbor and distant islands.',
        ).join(' '),
        genres: const ['Drama', 'Slice of life'],
        stats: const [MediaStat(label: 'Chapters', value: '160')],
      );
      final DetailDetailsTabState detailsState = DetailDetailsTabState();
      final DetailMediaTabState mediaState = DetailMediaTabState();
      addTearDown(mediaState.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            installedExtensionsProvider.overrideWith(
              () => _StaticExtensionsNotifier([record]),
            ),
            extensionServiceProvider.overrideWith((ref) async => fakeService),
          ],
          child: MaterialApp(
            home: DefaultTabController(
              length: 2,
              child: Scaffold(
                body: NestedScrollView(
                  headerSliverBuilder: (context, _) => const [
                    SliverAppBar(
                      pinned: true,
                      bottom: TabBar(
                        tabs: [
                          Tab(text: 'Details'),
                          Tab(text: 'Read'),
                        ],
                      ),
                    ),
                  ],
                  body: TabBarView(
                    children: [
                      DetailDetailsTab(detail: detail, state: detailsState),
                      DetailMediaTab(detail: detail, state: mediaState),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Read'));
      await tester.pumpAndSettle();
      expect(fakeService.searchCalls, 1);
      expect(fakeService.detailCalls, 1);

      final Finder chapter140 = find.text('Chapter 140');
      await tester.scrollUntilVisible(
        chapter140,
        300,
        scrollable: find.byType(Scrollable).last,
        maxScrolls: 120,
      );
      await tester.pumpAndSettle();
      final double readOffsetBefore = tester
          .state<ScrollableState>(find.byType(Scrollable).last)
          .position
          .pixels;
      expect(readOffsetBefore, greaterThan(1000));

      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      expect(find.text('Show more'), findsOneWidget);
      await tester.tap(find.text('Show more'));
      await tester.pumpAndSettle();
      expect(find.text('Show less'), findsOneWidget);

      await tester.tap(find.text('Read'));
      await tester.pumpAndSettle();
      expect(fakeService.searchCalls, 1);
      expect(fakeService.detailCalls, 1);
      final double readOffsetAfter = tester
          .state<ScrollableState>(find.byType(Scrollable).last)
          .position
          .pixels;
      expect(readOffsetAfter, closeTo(readOffsetBefore, 50));

      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      expect(find.text('Show less'), findsOneWidget);
    },
  );
}
