import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suhama/catalogs/hardcover_provider.dart';
import 'package:suhama/core/catalog_provider.dart';
import 'package:suhama/core/config.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/core/models.dart';
import 'package:suhama/library/library_models.dart';
import 'package:suhama/library/library_queries.dart';
import 'package:suhama/tracker/hardcover_entry_sheet.dart';
import 'package:suhama/tracker/hardcover_tracker_client.dart';
import 'package:suhama/tracker/hardcover_tracker_models.dart';
import 'package:suhama/tracker/hardcover_tracker_providers.dart';

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return _handler(options);
  }
}

ResponseBody _jsonResponse(Object body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: const {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

class _StaticHardcoverAuthNotifier extends HardcoverAuthNotifier {
  _StaticHardcoverAuthNotifier(this._state);

  final HardcoverAuthState _state;

  @override
  Future<HardcoverAuthState> build() async => _state;
}

class _FakeHardcoverClient extends HardcoverTrackerClient {
  _FakeHardcoverClient(this.info) : super(Dio());

  final HardcoverMediaTrackingInfo info;

  @override
  Future<HardcoverMediaTrackingInfo> fetchEntry(
    String token, {
    required int userId,
    required int bookId,
  }) async {
    return info;
  }
}

Dio _dio(Future<ResponseBody> Function(RequestOptions) handler) {
  final Dio dio = Dio(BaseOptions(baseUrl: AppConfig.hardcoverEndpoint));
  dio.httpClientAdapter = _MockAdapter(handler);
  return dio;
}

Map<String, dynamic> _bookJson({
  int id = 1,
  String title = 'The Book',
  double rating = 4.5,
}) {
  return {
    'id': id,
    'title': title,
    'subtitle': 'A subtitle',
    'description': '<p>A description</p>',
    'image': {'url': 'https://example.com/cover.jpg'},
    'release_year': 2020,
    'pages': 320,
    'rating': rating,
    'ratings_count': 120,
    'users_count': 500,
    'book_category_id': 1,
    'contributions': [
      {
        'author': {'name': 'Jane Doe'},
      },
    ],
    'taggings': [
      {
        'tag': {
          'tag': 'Fantasy',
          'tag_category': {'category': 'Genre'},
        },
      },
    ],
  };
}

void main() {
  group('Hardcover models', () {
    test('maps book summary and draft fields', () {
      final MediaSummary summary = hardcoverSummaryFromJson(_bookJson());
      expect(summary.id, '1');
      expect(summary.domain, MediaDomain.books);
      expect(summary.provider, 'Hardcover');
      expect(summary.title, 'The Book');
      expect(summary.subtitle, 'Jane Doe');
      expect(summary.coverUrl, 'https://example.com/cover.jpg');
      expect(summary.format, 'Book');
      expect(summary.score, 9);
      expect(summary.year, 2020);
      expect(summary.unitCount, 320);
      expect(summary.genres, ['Fantasy']);
      expect(summary.overview, 'A description');
      expect(summary.mediaTypeTag, 'book');

      final HardcoverEntryDraft draft = HardcoverEntryDraft(
        bookId: 1,
        status: HardcoverListStatus.currentlyReading,
        rating: 4.5,
        notes: 'Good',
        review: 'Loved it',
        reviewHasSpoilers: true,
        privacySetting: HardcoverPrivacySetting.followers,
        progressPages: 42,
        startedAt: DateTime(2026, 2, 3),
        readCount: 2,
      );
      expect(draft.toCreateInput()['status_id'], 2);
      expect(draft.toCreateInput()['review_markdown'], 'Loved it');
      expect(draft.toCreateInput()['review_has_spoilers'], isTrue);
      expect(draft.toCreateInput()['privacy_setting_id'], 2);
      expect(draft.toCreateInput()['read_count'], 2);
      expect(draft.toUpdateInput()['rating'], 4.5);
      expect(draft.toUpdateInput()['private_notes'], 'Good');
      expect(draft.toReadInput(), {
        'progress_pages': 42,
        'started_at': '2026-02-03',
      });
      expect(validateHardcoverDate('2026-02-30'), isNotNull);
      expect(validateHardcoverDate('2026-02-03'), isNull);
      expect(
        libraryStatusFromHardcover(HardcoverListStatus.read),
        LibraryTrackingStatus.completed,
      );
    });

    test('filters and sorts Hardcover collection items', () {
      final HardcoverCollectionItem completed = HardcoverCollectionItem(
        entry: HardcoverMediaListEntry(
          id: 1,
          bookId: 1,
          status: HardcoverListStatus.read,
          rating: 4,
          updatedAt: DateTime.utc(2026, 2, 1),
        ),
        summary: hardcoverSummaryFromJson(_bookJson(id: 1, title: 'Alpha')),
        pages: 320,
      );
      final HardcoverCollectionItem reading = HardcoverCollectionItem(
        entry: HardcoverMediaListEntry(
          id: 2,
          bookId: 2,
          status: HardcoverListStatus.currentlyReading,
          rating: 5,
          updatedAt: DateTime.utc(2026, 3, 1),
        ),
        summary: hardcoverSummaryFromJson(_bookJson(id: 2, title: 'Beta')),
        pages: 200,
      );
      expect(
        queryHardcoverCollectionItems(
          [completed, reading],
          status: LibraryTrackingStatus.completed,
        ).map((item) => item.summary.title),
        ['Alpha'],
      );
      expect(
        queryHardcoverCollectionItems([
          completed,
          reading,
        ], sort: LibrarySort.ratingHigh).map((item) => item.summary.title),
        ['Beta', 'Alpha'],
      );
      expect(groupHardcoverItemsByStatus([completed, reading]).keys, [
        LibraryTrackingStatus.inProgress,
        LibraryTrackingStatus.completed,
      ]);
    });
  });

  group('Hardcover tracker client', () {
    test('loads viewer, entry, collection, saves, and deletes', () async {
      final List<Map<String, dynamic>> bodies = [];
      final List<Map<String, dynamic>> headers = [];
      final Dio dio = _dio((RequestOptions options) async {
        headers.add(Map<String, dynamic>.from(options.headers));
        final Map<String, dynamic> body = options.data as Map<String, dynamic>;
        bodies.add(body);
        final String query = body['query'] as String;
        if (query.contains('me {')) {
          return _jsonResponse({
            'data': {
              'me': [
                {'id': 7, 'username': 'reader', 'name': 'Reader'},
              ],
            },
          });
        }
        if (query.contains('insert_user_book')) {
          return _jsonResponse({
            'data': {
              'insert_user_book': {
                'error': null,
                'id': 99,
                'user_book': {
                  'id': 99,
                  'book_id': 1,
                  'status_id': 2,
                  'rating': 4.5,
                  'private_notes': 'Good',
                  'date_added': '2026-02-01',
                  'updated_at': '2026-02-01T10:00:00Z',
                  'read_count': 0,
                  'user_book_reads': [],
                },
              },
            },
          });
        }
        if (query.contains('upsert_user_book_reads')) {
          return _jsonResponse({
            'data': {
              'upsert_user_book_reads': {'error': null, 'user_book_id': 99},
            },
          });
        }
        if (query.contains('delete_user_book')) {
          return _jsonResponse({
            'data': {
              'delete_user_book': {'id': 99, 'book_id': 1, 'user_id': 7},
            },
          });
        }
        if (query.contains('user_books(') && query.contains('book_id: {_eq:')) {
          return _jsonResponse({
            'data': {
              'user_books': [
                {
                  'id': 99,
                  'book_id': 1,
                  'status_id': 2,
                  'rating': 4.5,
                  'private_notes': 'Good',
                  'review_markdown': 'Loved it',
                  'review_has_spoilers': true,
                  'privacy_setting_id': 2,
                  'date_added': '2026-02-01',
                  'updated_at': '2026-02-01T10:00:00Z',
                  'read_count': 2,
                  'book': {'pages': 320},
                  'user_book_reads': [
                    {
                      'id': 5,
                      'progress_pages': 42,
                      'started_at': '2026-02-03',
                      'finished_at': null,
                    },
                  ],
                },
              ],
            },
          });
        }
        return _jsonResponse({
          'data': {
            'user_books': [
              {
                'id': 99,
                'book_id': 1,
                'status_id': 2,
                'rating': 4.5,
                'private_notes': 'Good',
                'date_added': '2026-02-01',
                'updated_at': '2026-02-01T10:00:00Z',
                'read_count': 0,
                'book': _bookJson(),
                'user_book_reads': [
                  {
                    'id': 5,
                    'progress_pages': 42,
                    'started_at': '2026-02-03',
                    'finished_at': null,
                  },
                ],
              },
            ],
          },
        });
      });
      final HardcoverTrackerClient client = HardcoverTrackerClient(dio);
      final HardcoverViewer viewer = await client.fetchViewer('secret');
      expect(viewer.id, 7);
      expect(viewer.displayName, 'Reader');
      expect(headers.first['Authorization'], 'Bearer secret');

      final HardcoverMediaTrackingInfo info = await client.fetchEntry(
        'secret',
        userId: 7,
        bookId: 1,
      );
      expect(info.pages, 320);
      expect(info.entry?.status, HardcoverListStatus.currentlyReading);
      expect(info.entry?.progressPages, 42);
      expect(info.entry?.review, 'Loved it');
      expect(info.entry?.reviewHasSpoilers, isTrue);
      expect(info.entry?.privacySetting, HardcoverPrivacySetting.followers);
      expect(info.entry?.readCount, 2);

      final List<HardcoverCollectionItem> collection = await client
          .fetchCollection('secret', userId: 7);
      expect(collection.single.summary.title, 'The Book');
      expect(collection.single.totalPages, 320);

      await client.saveEntry(
        'secret',
        HardcoverEntryDraft(
          bookId: 1,
          status: HardcoverListStatus.currentlyReading,
          rating: 4.5,
          notes: 'Good',
          progressPages: 42,
          startedAt: DateTime(2026, 2, 3),
        ),
      );
      expect(
        bodies.any(
          (body) => (body['query'] as String).contains('insert_user_book'),
        ),
        isTrue,
      );
      expect(await client.deleteEntry('secret', 99), isTrue);
    });

    test('throws HardcoverAuthException on unauthorized response', () async {
      final Dio dio = _dio((RequestOptions options) async {
        return _jsonResponse({
          'error': 'invalid_token',
          'error_description': 'bad token',
        }, statusCode: 401);
      });
      final HardcoverTrackerClient client = HardcoverTrackerClient(dio);
      expect(
        () => client.fetchViewer('bad'),
        throwsA(isA<HardcoverAuthException>()),
      );
    });
  });

  group('Hardcover catalog provider', () {
    test('loads feed, searches, and fetches detail', () async {
      final Dio dio = _dio((RequestOptions options) async {
        final Map<String, dynamic> body = options.data as Map<String, dynamic>;
        final String query = body['query'] as String;
        if (query.contains('books_trending')) {
          return _jsonResponse({
            'data': {
              'trending': {
                'ids': [1],
                'error': null,
              },
              'popular': [_bookJson(id: 1, title: 'Popular book')],
              'topRated': [_bookJson(id: 2, title: 'Rated book')],
            },
          });
        }
        if (query.contains('search(')) {
          return _jsonResponse({
            'data': {
              'search': {
                'ids': [2],
                'error': null,
              },
            },
          });
        }
        if (query.contains('books_by_pk')) {
          return _jsonResponse({
            'data': {
              'books_by_pk': {
                ..._bookJson(id: 1, title: 'Detail book'),
                'release_date': '2020-01-01',
                'slug': 'detail-book',
                'ratings_count': 120,
                'users_count': 500,
                'users_read_count': 200,
                'reviews_count': 10,
                'book_series': [],
                'taggings': [
                  {
                    'spoiler': false,
                    'tag': {
                      'tag': 'Fantasy',
                      'tag_category': {'category': 'Genre'},
                    },
                  },
                ],
              },
            },
          });
        }
        if (query.contains('books(where: {id: {_in:')) {
          final Map<String, dynamic>? variables =
              body['variables'] as Map<String, dynamic>?;
          final List<dynamic> ids =
              (variables?['ids'] as List<dynamic>?) ?? const [];
          final bool searchBook = ids.contains(2);
          return _jsonResponse({
            'data': {
              'books': [
                searchBook
                    ? _bookJson(id: 2, title: 'Search book')
                    : _bookJson(id: 1, title: 'Feed book'),
              ],
            },
          });
        }
        return _jsonResponse({
          'data': {
            'books': [_bookJson(id: 2, title: 'Search book')],
          },
        });
      });
      final HardcoverCatalogProvider provider = HardcoverCatalogProvider(
        dio,
        'secret',
      );
      final BrowseFeed feed = await provider.fetchHomeFeed();
      expect(feed.featured.single.title, 'Feed book');
      expect(feed.sections.length, 3);
      expect(feed.sections[1].items.single.title, 'Popular book');
      expect(feed.sections[2].items.single.title, 'Rated book');

      final SearchResponse search = await provider.search('query');
      expect(search.items.single.title, 'Search book');

      final MediaDetail detail = await provider.fetchDetail('1');
      expect(detail.summary.title, 'Detail book');
      expect(detail.genres, ['Fantasy']);
      expect(detail.ratings.single.source, 'Hardcover');
      expect(
        detail.externalLinks.single.url,
        'https://hardcover.app/books/detail-book',
      );
    });

    test('requires a token', () async {
      final HardcoverCatalogProvider provider = HardcoverCatalogProvider(
        _dio((RequestOptions options) async => _jsonResponse({})),
        '',
      );
      expect(
        () => provider.fetchHomeFeed(),
        throwsA(isA<HardcoverAuthException>()),
      );
    });
  });

  testWidgets('Hardcover entry sheet mirrors Hardcover tracking fields', (
    WidgetTester tester,
  ) async {
    const MediaSummary summary = MediaSummary(
      id: '1',
      domain: MediaDomain.books,
      provider: 'Hardcover',
      title: 'Test book',
      unitCount: 320,
    );
    final _FakeHardcoverClient client = _FakeHardcoverClient(
      const HardcoverMediaTrackingInfo(
        bookId: 1,
        pages: 320,
        entry: HardcoverMediaListEntry(
          id: 99,
          bookId: 1,
          status: HardcoverListStatus.currentlyReading,
          rating: 4.5,
          privateNotes: 'Note',
          review: 'Review',
          reviewHasSpoilers: true,
          privacySetting: HardcoverPrivacySetting.followers,
          progressPages: 42,
          readId: 5,
          readCount: 2,
        ),
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          hardcoverAuthProvider.overrideWith(
            () => _StaticHardcoverAuthNotifier(
              const HardcoverAuthState(
                token: 'secret',
                viewer: HardcoverViewer(id: 7, username: 'reader'),
              ),
            ),
          ),
          hardcoverTrackerClientProvider.overrideWithValue(client),
        ],
        child: const MaterialApp(
          home: Scaffold(body: HardcoverEntrySheet(summary: summary)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Edit Hardcover entry'), findsOneWidget);
    expect(find.text('Status'), findsOneWidget);
    expect(find.text('Rating'), findsOneWidget);
    expect(find.text('Pages read'), findsOneWidget);
    expect(find.text('Read count'), findsOneWidget);
    expect(find.text('Start date'), findsOneWidget);
    expect(find.text('Finish date'), findsOneWidget);
    expect(find.text('Privacy'), findsOneWidget);
    expect(find.text('Review'), findsWidgets);
    expect(find.text('Contains spoilers'), findsOneWidget);
    expect(find.text('Private notes'), findsOneWidget);
    expect(find.text('Remove from Hardcover'), findsOneWidget);
  });
}
