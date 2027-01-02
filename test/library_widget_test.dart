import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suhama/catalogs/catalog_registry.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/core/models.dart';
import 'package:suhama/library/library_models.dart';
import 'package:suhama/library/library_providers.dart';
import 'package:suhama/library/library_storage.dart';
import 'package:suhama/storage/tombstone.dart';
import 'package:suhama/screens/detail/detail_details_tab.dart';
import 'package:suhama/screens/detail/detail_media_tab.dart';
import 'package:suhama/screens/detail/detail_screen.dart';
import 'package:suhama/screens/library/library_screen.dart';

void _noop() {}

LibraryEntry _entry({
  String catalogId = '21',
  String title = 'Saved anime',
  MediaDomain domain = MediaDomain.anime,
  LibraryTracking tracking = const LibraryTracking(),
}) {
  final DateTime base = DateTime.utc(2026, 1, 1);
  return LibraryEntry(
    domain: domain,
    provider: domain == MediaDomain.tv ? 'simkl' : 'anilist',
    catalogId: catalogId,
    title: title,
    genres: const ['Action'],
    format: 'TV',
    catalogStatus: 'RELEASING',
    catalogScore: 8.7,
    year: 1999,
    mediaTypeTag: 'anime',
    createdAt: base,
    updatedAt: base,
    tracking: tracking,
  );
}

const MediaSummary _summary = MediaSummary(
  id: '21',
  domain: MediaDomain.anime,
  provider: 'anilist',
  title: 'One piece',
  overview: 'Pirate adventure',
  genres: ['Action', 'Adventure'],
  format: 'TV',
  status: 'RELEASING',
  score: 8.7,
  year: 1999,
  mediaTypeTag: 'anime',
);

class _MemoryLibraryStorage extends LibraryStorage {
  _MemoryLibraryStorage() : super(Directory('unused'));

  final List<LibraryEntry> entries = [];
  List<Tombstone> tombstones = [];

  @override
  Future<CollectionDocument<LibraryEntry>> loadDocument() async =>
      CollectionDocument<LibraryEntry>(
        entries: List<LibraryEntry>.of(entries),
        tombstones: List<Tombstone>.of(tombstones),
      );

  @override
  Future<void> writeDocument(
    CollectionDocument<LibraryEntry> document, {
    DateTime? now,
  }) async {
    entries
      ..clear()
      ..addAll(document.entries);
    tombstones = List<Tombstone>.of(document.tombstones);
  }

  @override
  Future<List<LibraryEntry>> load() async => List<LibraryEntry>.of(entries);

  @override
  Future<void> write(List<LibraryEntry> entries) async {
    this.entries
      ..clear()
      ..addAll(entries);
  }
}

void _setPhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _app(Widget home) {
  return MaterialApp(theme: ThemeData(useMaterial3: true), home: home);
}

void main() {
  testWidgets(
    'library screen handles empty, list, filter, carousel, and tabs',
    (WidgetTester tester) async {
      _setPhoneSize(tester);
      final _MemoryLibraryStorage storage = _MemoryLibraryStorage();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            libraryStorageProvider.overrideWith((ref) async => storage),
          ],
          child: _app(
            const Scaffold(
              body: LibraryScreen(
                onOpenHistory: _noop,
                onOpenExtensions: _noop,
                onOpenSettings: _noop,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Saved titles appear here'), findsOneWidget);
      expect(find.text('Add titles from their details screen'), findsOneWidget);

      await storage.upsert(
        _entry(
          catalogId: '1',
          title: 'Watching anime',
          tracking: const LibraryTracking(
            status: LibraryTrackingStatus.inProgress,
            rating: 8,
            progress: 12,
          ),
        ),
      );
      await storage.upsert(
        _entry(
          catalogId: '2',
          title: 'Planned anime',
          tracking: const LibraryTracking(
            status: LibraryTrackingStatus.planned,
          ),
        ),
      );
      await storage.upsert(
        _entry(
          catalogId: '3',
          domain: MediaDomain.tv,
          title: 'Saved show',
          tracking: const LibraryTracking(
            status: LibraryTrackingStatus.completed,
          ),
        ),
      );
      await storage.upsert(
        _entry(
          catalogId: '4',
          domain: MediaDomain.manga,
          title: 'Saved manga',
          tracking: const LibraryTracking(
            status: LibraryTrackingStatus.inProgress,
            progress: 4,
            progressVolumes: 1,
          ),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            libraryStorageProvider.overrideWith((ref) async => storage),
          ],
          child: _app(
            const Scaffold(
              body: LibraryScreen(
                onOpenHistory: _noop,
                onOpenExtensions: _noop,
                onOpenSettings: _noop,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Watching anime'), findsOneWidget);
      expect(find.text('Planned anime'), findsOneWidget);
      expect(find.text('Saved show'), findsNothing);
      expect(find.text('8/10'), findsOneWidget);
      expect(find.text('12 ep'), findsOneWidget);
      expect(find.text('8.7'), findsNothing);

      await tester.tap(find.byTooltip('List view'));
      await tester.pumpAndSettle();
      expect(find.text('Watching'), findsWidgets);
      expect(find.text('Plan to watch'), findsWidgets);
      expect(find.text('12 ep'), findsOneWidget);
      expect(find.text('8/10'), findsOneWidget);

      await tester.drag(find.byType(ListView).first, const Offset(-800, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Dropped'));
      await tester.pumpAndSettle();
      expect(find.text('No matching titles'), findsOneWidget);
      expect(find.text('Try another status filter'), findsOneWidget);

      await tester.drag(find.byType(ListView).first, const Offset(800, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Carousel view'));
      await tester.pumpAndSettle();
      expect(find.text('Watching'), findsWidgets);
      expect(find.text('Plan to watch'), findsWidgets);

      await tester.tap(find.widgetWithText(Tab, 'TV and movies'));
      await tester.pumpAndSettle();
      expect(find.text('Saved show'), findsOneWidget);
      expect(find.text('Watching anime'), findsNothing);

      await tester.tap(find.widgetWithText(Tab, 'Manga'));
      await tester.pumpAndSettle();
      expect(find.text('Saved manga'), findsOneWidget);
      expect(find.text('Reading'), findsWidgets);
      await tester.tap(find.byTooltip('List view'));
      await tester.pumpAndSettle();
      expect(find.text('4 ch'), findsOneWidget);
      expect(find.text('1 vol'), findsOneWidget);

      await tester.tap(find.widgetWithText(Tab, 'Books'));
      await tester.pumpAndSettle();
      expect(find.text('Saved titles appear here'), findsOneWidget);
    },
  );

  testWidgets('library item opens detail with saved bookmark state', (
    WidgetTester tester,
  ) async {
    _setPhoneSize(tester);
    final _MemoryLibraryStorage storage = _MemoryLibraryStorage();
    final LibraryEntry entry = _entry(
      catalogId: _summary.id,
      title: _summary.title,
      tracking: const LibraryTracking(
        status: LibraryTrackingStatus.inProgress,
        progress: 3,
      ),
    );
    await storage.upsert(entry);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryStorageProvider.overrideWith((ref) async => storage),
          mediaDetailProvider.overrideWith(
            (ref, args) async => const MediaDetail(summary: _summary),
          ),
        ],
        child: _app(
          const Scaffold(
            body: LibraryScreen(
              onOpenHistory: _noop,
              onOpenExtensions: _noop,
              onOpenSettings: _noop,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('List view'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('One piece'));
    await tester.pumpAndSettle();
    expect(find.text('One piece'), findsWidgets);
    expect(find.byTooltip('Edit library entry'), findsOneWidget);
    expect(find.byTooltip('Add to library'), findsNothing);
  });

  testWidgets(
    'detail bookmark adds, validates, edits, and removes library entry',
    (WidgetTester tester) async {
      _setPhoneSize(tester);
      final _MemoryLibraryStorage storage = _MemoryLibraryStorage();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            libraryStorageProvider.overrideWith((ref) async => storage),
            mediaDetailProvider.overrideWith(
              (ref, args) async => const MediaDetail(summary: _summary),
            ),
          ],
          child: _app(const DetailScreen(summary: _summary)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Add to library'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byTooltip('Add to library'),
          matching: find.byIcon(Icons.fact_check_outlined),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.bookmark_border_rounded), findsNothing);
      expect(find.byIcon(Icons.bookmark_rounded), findsNothing);

      await tester.tap(find.byTooltip('Add to library'));
      await tester.pumpAndSettle();
      expect(find.text('Add to library'), findsWidgets);
      expect(find.text('Status'), findsWidgets);
      expect(find.text('Rating'), findsOneWidget);
      expect(find.text('Episodes watched'), findsOneWidget);
      expect(find.text('Start date'), findsOneWidget);
      expect(find.text('Finish date'), findsOneWidget);
      expect(find.text('Rewatches'), findsOneWidget);
      expect(find.text('Notes'), findsOneWidget);
      expect(find.text('Volumes read'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Rating'),
        '11',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a rating from 1 to 10'), findsOneWidget);
      expect((await storage.load()), isEmpty);

      await tester.enterText(find.widgetWithText(TextFormField, 'Rating'), '9');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Episodes watched'),
        '12',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Saved to library'), findsOneWidget);
      expect(find.byTooltip('Edit library entry'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      List<LibraryEntry> loaded = await storage.load();
      expect(loaded.length, 1);
      expect(loaded.single.catalogId, '21');
      expect(loaded.single.tracking.rating, 9);
      expect(loaded.single.tracking.progress, 12);
      expect(loaded.single.tracking.status, LibraryTrackingStatus.planned);

      await tester.tap(find.byTooltip('Edit library entry'));
      await tester.pumpAndSettle();
      expect(find.text('Edit library entry'), findsWidgets);
      expect(find.text('9'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Rating'),
        '10',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Library entry updated'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      loaded = await storage.load();
      expect(loaded.length, 1);
      expect(loaded.single.tracking.rating, 10);

      await tester.tap(find.byTooltip('Edit library entry'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.widgetWithText(OutlinedButton, 'Remove from library'),
      );
      await tester.tap(
        find.widgetWithText(OutlinedButton, 'Remove from library'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Remove from library?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
      await tester.pumpAndSettle();
      expect(find.text('Removed from library'), findsOneWidget);
      expect(find.byTooltip('Add to library'), findsOneWidget);
      expect(await storage.load(), isEmpty);
    },
  );

  testWidgets(
    'detail screen shows details and media panes side by side on wide screens',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final _MemoryLibraryStorage storage = _MemoryLibraryStorage();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            libraryStorageProvider.overrideWith((ref) async => storage),
            mediaDetailProvider.overrideWith(
              (ref, args) async => MediaDetail(
                summary: _summary,
                description: List<String>.filled(
                  24,
                  'A long synopsis sentence about a quiet harbor and distant islands.',
                ).join(' '),
                genres: const ['Action', 'Adventure'],
                stats: const [MediaStat(label: 'Episodes', value: '12')],
              ),
            ),
          ],
          child: _app(const DetailScreen(summary: _summary)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DetailDetailsTab), findsOneWidget);
      expect(find.byType(DetailMediaTab), findsOneWidget);
      expect(find.byType(TabBar), findsNothing);
      expect(find.text('Details'), findsOneWidget);
      expect(find.text('Watch'), findsWidgets);
      expect(find.widgetWithText(FilledButton, 'Watch'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.drag(find.byType(DetailDetailsTab), const Offset(0, -240));
      await tester.pumpAndSettle();

      final ScrollableState mediaScrollable = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(DetailMediaTab),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(mediaScrollable.position.pixels, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('detail header keeps entry rightmost when browser exists', (
    WidgetTester tester,
  ) async {
    _setPhoneSize(tester);
    final _MemoryLibraryStorage storage = _MemoryLibraryStorage();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryStorageProvider.overrideWith((ref) async => storage),
          mediaDetailProvider.overrideWith(
            (ref, args) async => const MediaDetail(
              summary: _summary,
              externalLinks: [
                ExternalLinkInfo(
                  label: 'AniList',
                  url: 'https://anilist.co/anime/21',
                ),
              ],
            ),
          ),
        ],
        child: _app(const DetailScreen(summary: _summary)),
      ),
    );
    await tester.pumpAndSettle();
    final Finder entryButton = find.byTooltip('Add to library');
    final Finder browserButton = find.byTooltip('Open in browser');
    expect(
      find.descendant(
        of: entryButton,
        matching: find.byIcon(Icons.fact_check_outlined),
      ),
      findsOneWidget,
    );
    expect(entryButton, findsOneWidget);
    expect(browserButton, findsOneWidget);
    expect(
      tester.getCenter(browserButton).dx,
      lessThan(tester.getCenter(entryButton).dx),
    );
  });

  testWidgets('tapping detail cover opens a cover sheet', (
    WidgetTester tester,
  ) async {
    _setPhoneSize(tester);
    final _MemoryLibraryStorage storage = _MemoryLibraryStorage();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryStorageProvider.overrideWith((ref) async => storage),
          mediaDetailProvider.overrideWith(
            (ref, args) async => const MediaDetail(summary: _summary),
          ),
        ],
        child: _app(const DetailScreen(summary: _summary)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('detail_cover')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byTooltip('View cover'), findsWidgets);
    expect(find.text('Save to gallery'), findsOneWidget);
  });

  testWidgets('tapping detail banner opens a banner sheet with save button', (
    WidgetTester tester,
  ) async {
    _setPhoneSize(tester);
    final _MemoryLibraryStorage storage = _MemoryLibraryStorage();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryStorageProvider.overrideWith((ref) async => storage),
          mediaDetailProvider.overrideWith(
            (ref, args) async => const MediaDetail(summary: _summary),
          ),
        ],
        child: _app(const DetailScreen(summary: _summary)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(300, 100));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Save to gallery'), findsOneWidget);
  });

  testWidgets('movie sheet hides disallowed fields and statuses', (
    WidgetTester tester,
  ) async {
    _setPhoneSize(tester);
    final _MemoryLibraryStorage storage = _MemoryLibraryStorage();
    const MediaSummary movie = MediaSummary(
      id: 'film',
      domain: MediaDomain.tv,
      provider: 'simkl',
      title: 'Test movie',
      format: 'Movie',
      year: 2024,
      isMovie: true,
      mediaTypeTag: 'movie',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryStorageProvider.overrideWith((ref) async => storage),
          mediaDetailProvider.overrideWith(
            (ref, args) async => const MediaDetail(summary: movie),
          ),
        ],
        child: _app(const DetailScreen(summary: movie)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add to library'));
    await tester.pumpAndSettle();
    expect(find.text('Watched date'), findsOneWidget);
    expect(find.text('Finish date'), findsNothing);
    expect(find.text('Episodes watched'), findsNothing);
    expect(find.text('Start date'), findsNothing);
    expect(find.text('Rewatches'), findsNothing);
    expect(find.text('Volumes read'), findsNothing);
    await tester.tap(
      find.byType(DropdownButtonFormField<LibraryTrackingStatus>),
    );
    await tester.pumpAndSettle();
    expect(find.text('Plan to watch'), findsWidgets);
    expect(find.text('Completed'), findsWidgets);
    expect(find.text('Dropped'), findsWidgets);
    expect(find.text('Watching'), findsNothing);
    expect(find.text('Paused'), findsNothing);
    expect(find.text('Rewatching'), findsNothing);
  });

  testWidgets(
    'library persists source, category, filter, sort, and view mode',
    (WidgetTester tester) async {
      _setPhoneSize(tester);
      SharedPreferences.setMockInitialValues({
        'library_source': 'local',
        'library_domain': 'manga',
        'library_status_filter': 'inProgress',
        'library_sort': 'titleAsc',
        'library_view_mode': 'list',
      });
      final _MemoryLibraryStorage storage = _MemoryLibraryStorage();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            libraryStorageProvider.overrideWith((ref) async => storage),
          ],
          child: _app(
            Scaffold(
              body: LibraryScreen(
                onOpenHistory: () {},
                onOpenExtensions: () {},
                onOpenSettings: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final TabBar tabBar = tester.widget<TabBar>(find.byType(TabBar));
      expect(tabBar.controller!.index, MediaDomain.manga.index);
      expect(find.text('Title A-Z'), findsOneWidget);
      final ChoiceChip readingChip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Reading'),
      );
      expect(readingChip.selected, isTrue);

      await tester.tap(find.text('Books'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Title A-Z'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rating high to low').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.grid_view_rounded));
      await tester.pumpAndSettle();

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('library_domain'), 'books');
      expect(prefs.containsKey('library_status_filter'), isFalse);
      expect(prefs.getString('library_sort'), 'ratingHigh');
      expect(prefs.getString('library_view_mode'), 'grid');
    },
  );
}
