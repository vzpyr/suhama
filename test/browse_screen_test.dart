import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suhama/catalogs/catalog_registry.dart';
import 'package:suhama/core/catalog_provider.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/core/models.dart';
import 'package:suhama/core/network.dart';
import 'package:suhama/screens/browse/browse_screen.dart';
import 'package:suhama/widgets/suhama_logo.dart';

void _noop() {}

MediaSummary _summary(String id) {
  return MediaSummary(
    id: id,
    domain: MediaDomain.anime,
    provider: 'anilist',
    title: 'Result $id',
  );
}

class _FakeCatalogProvider implements CatalogProvider {
  bool failNextSecondPage = true;
  int secondPageAttempts = 0;

  @override
  MediaDomain get domain => MediaDomain.anime;

  @override
  String get providerName => 'Fake catalog';

  @override
  List<CatalogFilter> get supportedFilters => const [CatalogFilter.all];

  @override
  Future<BrowseFeed> fetchHomeFeed({CatalogFilter filter = CatalogFilter.all}) {
    return Future.value(const BrowseFeed(featured: [], sections: []));
  }

  @override
  Future<SearchResponse> search(
    String query, {
    CatalogFilter filter = CatalogFilter.all,
    int page = 1,
  }) async {
    if (page == 1) {
      return SearchResponse(items: [_summary('1')], hasMore: true);
    }
    secondPageAttempts += 1;
    if (failNextSecondPage) {
      failNextSecondPage = false;
      throw const AppNetworkException('Network unavailable');
    }
    return SearchResponse(items: [_summary('2')]);
  }

  @override
  Future<MediaDetail> fetchDetail(String id, {String? mediaTypeTag}) {
    throw UnimplementedError();
  }
}

void _setPhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('browse search loads another page and retries failed pages', (
    WidgetTester tester,
  ) async {
    _setPhoneSize(tester);
    final _FakeCatalogProvider fake = _FakeCatalogProvider();
    await tester.pumpWidget(
      ProviderScope(
        retry: (int retryCount, Object error) => null,
        overrides: [catalogProviderFor.overrideWith((ref, domain) => fake)],
        child: MaterialApp(
          theme: ThemeData(useMaterial3: true),
          home: Scaffold(
            body: BrowseScreen(
              domain: MediaDomain.anime,
              active: true,
              onOpenHistory: _noop,
              onOpenExtensions: _noop,
              onOpenSettings: _noop,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SuhamaLogoPill), findsOneWidget);
    expect(find.text('Suhama'), findsNothing);
    expect(find.byTooltip('Extensions'), findsOneWidget);
    expect(find.byTooltip('Sources'), findsNothing);

    await tester.enterText(find.byType(TextField), 'one');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('Result 1'), findsOneWidget);
    expect(find.text('Load more'), findsOneWidget);

    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(find.text('Result 2'), findsNothing);
    expect(
      find.text('Could not load more: Network unavailable'),
      findsOneWidget,
    );

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Result 2'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
    expect(fake.secondPageAttempts, 2);
  });
}
