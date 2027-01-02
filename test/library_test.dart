import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/core/models.dart';
import 'package:suhama/library/library_models.dart';
import 'package:suhama/library/library_queries.dart';
import 'package:suhama/library/library_storage.dart';

LibraryEntry buildEntry({
  MediaDomain domain = MediaDomain.anime,
  String provider = 'anilist',
  String catalogId = '21',
  String title = 'One piece',
  bool isMovie = false,
  String format = 'TV',
  String? catalogStatus = 'RELEASING',
  double? catalogScore = 8.7,
  int? year = 1999,
  String? mediaTypeTag = 'anime',
  String? overview = 'Pirate adventure',
  List<String> genres = const ['Action', 'Adventure'],
  LibraryTracking tracking = const LibraryTracking(),
  DateTime? createdAt,
  DateTime? updatedAt,
}) {
  final DateTime base = DateTime.utc(2026, 1, 1, 12);
  return LibraryEntry(
    domain: domain,
    provider: provider,
    catalogId: catalogId,
    title: title,
    coverUrl: 'https://example.com/cover.jpg',
    bannerUrl: 'https://example.com/banner.jpg',
    overview: overview,
    genres: genres,
    format: format,
    catalogStatus: catalogStatus,
    catalogScore: catalogScore,
    year: year,
    isMovie: isMovie,
    mediaTypeTag: mediaTypeTag,
    createdAt: createdAt ?? base,
    updatedAt: updatedAt ?? base,
    tracking: tracking,
  );
}

void main() {
  group('library models', () {
    test('round-trips entry and tracking through json', () {
      final LibraryEntry entry = buildEntry(
        tracking: const LibraryTracking(
          status: LibraryTrackingStatus.inProgress,
          rating: 9,
          progress: 120,
          startedAt: '2024-03-05',
          completedAt: '2024-08-20',
          repeatCount: 2,
          notes: 'Line one\nLine two',
        ),
      );
      final Map<String, Object?> encoded =
          jsonDecode(jsonEncode(entry.toJson())) as Map<String, Object?>;
      final LibraryEntry restored = LibraryEntry.fromJson(encoded);
      expect(restored.toJson(), entry.toJson());
      expect(restored.key, 'anime|anilist|21');
      expect(restored.createdAt.isUtc, isTrue);
      expect(restored.tracking.status, LibraryTrackingStatus.inProgress);
      expect(restored.tracking.rating, 9);
      expect(restored.tracking.progress, 120);
      expect(restored.tracking.progressVolumes, isNull);
      expect(restored.tracking.startedAt, '2024-03-05');
      expect(restored.tracking.completedAt, '2024-08-20');
      expect(restored.tracking.repeatCount, 2);
      expect(restored.tracking.notes, 'Line one\nLine two');

      final MediaSummary summary = restored.toMediaSummary();
      expect(summary.id, '21');
      expect(summary.domain, MediaDomain.anime);
      expect(summary.provider, 'anilist');
      expect(summary.title, 'One piece');
      expect(summary.coverUrl, 'https://example.com/cover.jpg');
      expect(summary.bannerUrl, 'https://example.com/banner.jpg');
      expect(summary.overview, 'Pirate adventure');
      expect(summary.genres, ['Action', 'Adventure']);
      expect(summary.format, 'TV');
      expect(summary.status, 'RELEASING');
      expect(summary.score, 8.7);
      expect(summary.year, 1999);
      expect(summary.isMovie, isFalse);
      expect(summary.mediaTypeTag, 'anime');
      expect(summary.heroTag, restored.toMediaSummary().heroTag);
    });

    test('round-trips manga tracking with progress volumes', () {
      final LibraryEntry entry = buildEntry(
        domain: MediaDomain.manga,
        provider: 'anilist',
        catalogId: '300',
        title: 'Berserk',
        format: 'Manga',
        mediaTypeTag: 'manga',
        tracking: const LibraryTracking(
          status: LibraryTrackingStatus.repeating,
          rating: 10,
          progress: 364,
          progressVolumes: 41,
          startedAt: '2025-01-02',
          completedAt: '2025-06-03',
          repeatCount: 1,
          notes: 'Re-reading',
        ),
      );
      final Map<String, Object?> encoded =
          jsonDecode(jsonEncode(entry.toJson())) as Map<String, Object?>;
      final LibraryEntry restored = LibraryEntry.fromJson(encoded);
      expect(restored.tracking.progressVolumes, 41);
      expect(restored.tracking.status, LibraryTrackingStatus.repeating);
      expect(restored.toJson(), entry.toJson());
    });

    test(
      'defaults missing tracking counters and rejects invalid json types',
      () {
        final Map<String, Object?> raw = buildEntry().toJson();
        raw['tracking'] = {'status': 'planned'};
        final LibraryEntry restored = LibraryEntry.fromJson(raw);
        expect(restored.tracking.status, LibraryTrackingStatus.planned);
        expect(restored.tracking.progress, 0);
        expect(restored.tracking.repeatCount, 0);

        final Map<String, Object?> badRating = buildEntry().toJson();
        (badRating['tracking'] as Map<String, Object?>)['rating'] = 8.5;
        expect(
          () => LibraryEntry.fromJson(badRating),
          throwsA(isA<FormatException>()),
        );

        final Map<String, Object?> badTracking = buildEntry().toJson();
        badTracking['tracking'] = 'invalid';
        expect(
          () => LibraryEntry.fromJson(badTracking),
          throwsA(isA<FormatException>()),
        );
      },
    );

    test('validates dates, formats them, and rejects impossible dates', () {
      expect(isValidLibraryDate('2024-02-29'), isTrue);
      expect(isValidLibraryDate('2023-02-29'), isFalse);
      expect(isValidLibraryDate('2024-13-01'), isFalse);
      expect(isValidLibraryDate('2024-00-10'), isFalse);
      expect(isValidLibraryDate('2024-04-31'), isFalse);
      expect(validateLibraryDate('2024-01-05'), isNull);
      expect(validateLibraryDate('2024-1-05'), 'Date must use YYYY-MM-DD');
      expect(validateLibraryDate('2023-02-29'), 'Date is not valid');
      expect(validateLibraryDate('2024-01-05T10:00:00'), isNotNull);
      expect(formatLibraryDate(DateTime(2026, 3, 5)), '2026-03-05');
      expect(parseLibraryDate('2026-03-05'), DateTime(2026, 3, 5));
      expect(parseLibraryDate('bad'), isNull);
      expect(parseLibraryDate(null), isNull);
    });

    test('validates rating, counters, notes, and dates', () {
      expect(validateLibraryEntry(buildEntry()), isNull);

      LibraryEntry withTracking(LibraryTracking tracking) =>
          buildEntry(tracking: tracking);

      expect(
        validateLibraryEntry(withTracking(const LibraryTracking(rating: 0))),
        'Rating must be from 1 to 10',
      );
      expect(
        validateLibraryEntry(withTracking(const LibraryTracking(rating: 11))),
        'Rating must be from 1 to 10',
      );
      expect(
        validateLibraryEntry(withTracking(const LibraryTracking(rating: 10))),
        isNull,
      );
      expect(
        validateLibraryEntry(withTracking(const LibraryTracking(progress: -1))),
        'Progress must be 0 or more',
      );
      expect(
        validateLibraryEntry(
          withTracking(const LibraryTracking(repeatCount: 10000)),
        ),
        'Repeat count must be from 0 to 9999',
      );
      expect(
        validateLibraryEntry(
          withTracking(const LibraryTracking(repeatCount: 9999)),
        ),
        isNull,
      );
      expect(
        validateLibraryEntry(withTracking(LibraryTracking(notes: 'a' * 2001))),
        'Notes must be 2000 characters or fewer',
      );
      expect(
        validateLibraryEntry(withTracking(LibraryTracking(notes: 'a' * 2000))),
        isNull,
      );
      expect(
        validateLibraryEntry(
          withTracking(const LibraryTracking(startedAt: '2023-02-29')),
        ),
        'Date is not valid',
      );
      expect(
        validateLibraryEntry(
          withTracking(const LibraryTracking(completedAt: 'bad')),
        ),
        'Date must use YYYY-MM-DD',
      );
    });

    test('applies domain field visibility and labels', () {
      final LibraryEntry anime = buildEntry();
      expect(anime.showProgress, isTrue);
      expect(anime.showProgressVolumes, isFalse);
      expect(anime.showStartedAt, isTrue);
      expect(anime.showCompletedAt, isTrue);
      expect(anime.showRepeatCount, isTrue);
      expect(anime.progressLabel, 'Episodes watched');
      expect(anime.repeatCountLabel, 'Rewatches');
      expect(anime.startedAtLabel, 'Start date');
      expect(anime.completedAtLabel, 'Finish date');

      final LibraryEntry tvShow = buildEntry(domain: MediaDomain.tv);
      expect(tvShow.progressLabel, 'Episodes watched');
      expect(tvShow.repeatCountLabel, 'Rewatches');
      expect(tvShow.completedAtLabel, 'Finish date');

      final LibraryEntry movie = buildEntry(
        domain: MediaDomain.tv,
        isMovie: true,
        format: 'Movie',
        mediaTypeTag: 'movie',
      );
      expect(movie.showProgress, isFalse);
      expect(movie.showProgressVolumes, isFalse);
      expect(movie.showStartedAt, isFalse);
      expect(movie.showCompletedAt, isTrue);
      expect(movie.showRepeatCount, isFalse);
      expect(movie.completedAtLabel, 'Watched date');

      final LibraryEntry manga = buildEntry(domain: MediaDomain.manga);
      expect(manga.showProgress, isTrue);
      expect(manga.showProgressVolumes, isTrue);
      expect(manga.showStartedAt, isTrue);
      expect(manga.showRepeatCount, isTrue);
      expect(manga.progressLabel, 'Chapters read');
      expect(manga.repeatCountLabel, 'Rereads');
      expect(manga.completedAtLabel, 'Finish date');

      final LibraryEntry novel = buildEntry(domain: MediaDomain.books);
      expect(novel.showProgress, isTrue);
      expect(novel.showProgressVolumes, isTrue);
      expect(novel.progressLabel, 'Pages read');
      expect(novel.repeatCountLabel, 'Rereads');
      expect(novel.completedAtLabel, 'Finish date');

      expect(
        LibraryFieldRules.showProgressVolumes(
          MediaDomain.anime,
          isMovie: false,
        ),
        isFalse,
      );
      expect(
        LibraryFieldRules.showProgressVolumes(MediaDomain.tv, isMovie: false),
        isFalse,
      );
      expect(
        LibraryFieldRules.showProgressVolumes(
          MediaDomain.manga,
          isMovie: false,
        ),
        isTrue,
      );
      expect(
        LibraryFieldRules.showProgressVolumes(
          MediaDomain.books,
          isMovie: false,
        ),
        isTrue,
      );
      expect(
        LibraryFieldRules.showProgressVolumes(MediaDomain.manga, isMovie: true),
        isFalse,
      );
    });

    test('uses domain-aware status labels', () {
      expect(
        LibraryTrackingStatus.planned.labelFor(MediaDomain.anime),
        'Plan to watch',
      );
      expect(
        LibraryTrackingStatus.planned.labelFor(MediaDomain.tv),
        'Plan to watch',
      );
      expect(
        LibraryTrackingStatus.planned.labelFor(MediaDomain.manga),
        'Plan to read',
      );
      expect(
        LibraryTrackingStatus.planned.labelFor(MediaDomain.books),
        'Plan to read',
      );
      expect(
        LibraryTrackingStatus.inProgress.labelFor(MediaDomain.anime),
        'Watching',
      );
      expect(
        LibraryTrackingStatus.inProgress.labelFor(MediaDomain.tv),
        'Watching',
      );
      expect(
        LibraryTrackingStatus.inProgress.labelFor(MediaDomain.manga),
        'Reading',
      );
      expect(
        LibraryTrackingStatus.inProgress.labelFor(MediaDomain.books),
        'Reading',
      );
      expect(
        LibraryTrackingStatus.paused.labelFor(MediaDomain.anime),
        'Paused',
      );
      expect(
        LibraryTrackingStatus.completed.labelFor(MediaDomain.tv),
        'Completed',
      );
      expect(
        LibraryTrackingStatus.dropped.labelFor(MediaDomain.manga),
        'Dropped',
      );
      expect(
        LibraryTrackingStatus.repeating.labelFor(MediaDomain.anime),
        'Rewatching',
      );
      expect(
        LibraryTrackingStatus.repeating.labelFor(MediaDomain.books),
        'Rereading',
      );
    });

    test('restricts movie statuses and hidden fields', () {
      expect(LibraryFieldRules.allowedStatuses(isMovie: true), [
        LibraryTrackingStatus.planned,
        LibraryTrackingStatus.completed,
        LibraryTrackingStatus.dropped,
      ]);
      expect(
        LibraryFieldRules.allowedStatuses(isMovie: false).length,
        LibraryTrackingStatus.values.length,
      );

      LibraryEntry movie(LibraryTracking tracking) =>
          buildEntry(domain: MediaDomain.tv, isMovie: true, tracking: tracking);

      for (final LibraryTrackingStatus status in LibraryTrackingStatus.values) {
        final String? error = validateLibraryEntry(
          movie(LibraryTracking(status: status)),
        );
        if (status.isAllowedForMovie) {
          expect(error, isNull, reason: '${status.name} should be allowed');
        } else {
          expect(
            error,
            'Movies only allow planned, completed, or dropped',
            reason: '${status.name} should be rejected',
          );
        }
      }

      expect(
        validateLibraryEntry(movie(const LibraryTracking(progress: 1))),
        'Progress is not available for movies',
      );
      expect(
        validateLibraryEntry(movie(const LibraryTracking(progressVolumes: 1))),
        'Volumes read are only available for manga and books',
      );
      expect(
        validateLibraryEntry(
          movie(const LibraryTracking(startedAt: '2024-01-01')),
        ),
        'Start date is not available for movies',
      );
      expect(
        validateLibraryEntry(movie(const LibraryTracking(repeatCount: 1))),
        'Repeat count is not available for movies',
      );
      expect(
        validateLibraryEntry(
          movie(
            const LibraryTracking(
              status: LibraryTrackingStatus.completed,
              completedAt: '2024-01-01',
            ),
          ),
        ),
        isNull,
      );

      expect(
        validateLibraryEntry(
          buildEntry(tracking: const LibraryTracking(progressVolumes: 2)),
        ),
        'Volumes read are only available for manga and books',
      );
      expect(
        validateLibraryEntry(
          buildEntry(
            domain: MediaDomain.manga,
            tracking: const LibraryTracking(progressVolumes: 2),
          ),
        ),
        isNull,
      );
      expect(
        validateLibraryEntry(
          buildEntry(
            domain: MediaDomain.books,
            tracking: const LibraryTracking(progressVolumes: 0),
          ),
        ),
        isNull,
      );
      expect(
        validateLibraryEntry(
          buildEntry(
            domain: MediaDomain.manga,
            tracking: const LibraryTracking(progressVolumes: -1),
          ),
        ),
        'Volumes read must be 0 or more',
      );
    });
  });

  group('library storage', () {
    test('creates, upserts, keys, and deletes entries', () async {
      final Directory temp = await Directory.systemTemp.createTemp(
        'suhama_library_test_',
      );
      addTearDown(() async {
        if (await temp.exists()) {
          await temp.delete(recursive: true);
        }
      });
      final LibraryStorage storage = LibraryStorage(
        Directory('${temp.path}${Platform.pathSeparator}library'),
      );
      expect(
        storage.file.path,
        endsWith('${Platform.pathSeparator}library.json'),
      );
      expect(await storage.load(), isEmpty);

      final DateTime firstTimestamp = DateTime.utc(2026, 2, 1, 10);
      final LibraryEntry first = await storage.upsert(
        buildEntry(title: 'Original title'),
        now: firstTimestamp,
      );
      expect(first.createdAt, firstTimestamp);
      expect(first.updatedAt, firstTimestamp);
      expect((await storage.load()).length, 1);
      expect((await storage.findByKey(first.key))?.title, 'Original title');

      final DateTime secondTimestamp = DateTime.utc(2026, 2, 2, 10);
      final LibraryEntry updated = await storage.upsert(
        buildEntry(title: 'Updated title'),
        now: secondTimestamp,
      );
      expect(updated.key, first.key);
      expect(updated.createdAt, firstTimestamp);
      expect(updated.updatedAt, secondTimestamp);
      final List<LibraryEntry> loaded = await storage.load();
      expect(loaded.length, 1);
      expect(loaded.single.title, 'Updated title');

      await storage.upsert(buildEntry(catalogId: '21', provider: 'simkl'));
      await storage.upsert(
        buildEntry(domain: MediaDomain.manga, catalogId: '21'),
      );
      await storage.upsert(buildEntry(catalogId: '22'));
      expect((await storage.load()).length, 4);

      final bool deleted = await storage.delete(
        libraryEntryKey(
          domain: MediaDomain.anime,
          provider: 'anilist',
          catalogId: '21',
        ),
      );
      expect(deleted, isTrue);
      final List<LibraryEntry> remaining = await storage.load();
      expect(remaining.length, 3);
      expect(
        remaining.any(
          (LibraryEntry entry) =>
              entry.domain == MediaDomain.anime &&
              entry.provider == 'anilist' &&
              entry.catalogId == '21',
        ),
        isFalse,
      );
      expect(
        remaining.any(
          (LibraryEntry entry) =>
              entry.domain == MediaDomain.anime &&
              entry.provider == 'simkl' &&
              entry.catalogId == '21',
        ),
        isTrue,
      );
      expect(await storage.delete('missing'), isFalse);
    });

    test('skips corrupt and invalid records when loading', () async {
      final Directory temp = await Directory.systemTemp.createTemp(
        'suhama_library_test_',
      );
      addTearDown(() async {
        if (await temp.exists()) {
          await temp.delete(recursive: true);
        }
      });
      final LibraryStorage storage = LibraryStorage(
        Directory('${temp.path}${Platform.pathSeparator}library'),
      );
      await storage.file.parent.create(recursive: true);
      final LibraryEntry valid = buildEntry(title: 'Valid');
      final Map<String, Object?> invalidMovie = buildEntry(
        domain: MediaDomain.tv,
        isMovie: true,
        catalogId: 'film',
        tracking: const LibraryTracking(
          status: LibraryTrackingStatus.inProgress,
        ),
      ).toJson();
      await storage.file.writeAsString(
        jsonEncode({
          'entries': [
            valid.toJson(),
            invalidMovie,
            {'domain': 'anime'},
            'not a map',
            42,
          ],
        }),
      );
      final List<LibraryEntry> loaded = await storage.load();
      expect(loaded.map((LibraryEntry entry) => entry.title), ['Valid']);

      await storage.file.writeAsString('{not json');
      expect(await storage.load(), isEmpty);
      await storage.file.writeAsString('[]');
      expect(await storage.load(), isEmpty);
      await storage.file.writeAsString('{"entries": "bad"}');
      expect(await storage.load(), isEmpty);
    });
  });

  group('library queries', () {
    final DateTime base = DateTime.utc(2026, 1, 1);
    final List<LibraryEntry> entries = [
      buildEntry(
        catalogId: '1',
        title: 'Bravo',
        createdAt: base,
        updatedAt: DateTime.utc(2026, 1, 3),
        tracking: const LibraryTracking(
          status: LibraryTrackingStatus.inProgress,
          rating: 7,
          startedAt: '2024-02-01',
          completedAt: '2024-03-01',
        ),
      ),
      buildEntry(
        catalogId: '2',
        title: 'alpha',
        createdAt: DateTime.utc(2026, 1, 3),
        updatedAt: base,
        tracking: const LibraryTracking(status: LibraryTrackingStatus.planned),
      ),
      buildEntry(
        catalogId: '3',
        title: 'Charlie',
        createdAt: DateTime.utc(2026, 1, 2),
        updatedAt: DateTime.utc(2026, 1, 2),
        tracking: const LibraryTracking(
          status: LibraryTrackingStatus.inProgress,
          rating: 9,
          startedAt: '2024-01-01',
          completedAt: '2024-02-01',
        ),
      ),
      buildEntry(
        domain: MediaDomain.tv,
        provider: 'simkl',
        catalogId: '4',
        title: 'Delta',
        createdAt: DateTime.utc(2026, 1, 4),
        updatedAt: DateTime.utc(2026, 1, 4),
        tracking: const LibraryTracking(status: LibraryTrackingStatus.planned),
      ),
    ];

    List<String> titles(List<LibraryEntry> result) =>
        result.map((LibraryEntry entry) => entry.title).toList();

    test('filters by domain and status', () {
      final List<LibraryEntry> anime = queryLibraryEntries(
        entries,
        domain: MediaDomain.anime,
      );
      expect(anime.length, 3);
      expect(
        anime.every((LibraryEntry entry) => entry.domain == MediaDomain.anime),
        isTrue,
      );

      expect(
        titles(
          queryLibraryEntries(
            entries,
            domain: MediaDomain.anime,
            status: LibraryTrackingStatus.inProgress,
          ),
        ),
        ['Bravo', 'Charlie'],
      );
      expect(
        queryLibraryEntries(
          entries,
          domain: MediaDomain.anime,
          status: LibraryTrackingStatus.completed,
        ),
        isEmpty,
      );
      expect(
        titles(queryLibraryEntries(entries, domain: MediaDomain.books)),
        isEmpty,
      );
      expect(titles(queryLibraryEntries(entries, domain: MediaDomain.tv)), [
        'Delta',
      ]);
    });

    test('sorts by updated, added, title, rating, and dates', () {
      expect(
        titles(
          queryLibraryEntries(
            entries,
            domain: MediaDomain.anime,
            sort: LibrarySort.updated,
          ),
        ),
        ['Bravo', 'Charlie', 'alpha'],
      );
      expect(
        titles(
          queryLibraryEntries(
            entries,
            domain: MediaDomain.anime,
            sort: LibrarySort.added,
          ),
        ),
        ['alpha', 'Charlie', 'Bravo'],
      );
      expect(
        titles(
          queryLibraryEntries(
            entries,
            domain: MediaDomain.anime,
            sort: LibrarySort.titleAsc,
          ),
        ),
        ['alpha', 'Bravo', 'Charlie'],
      );
      expect(
        titles(
          queryLibraryEntries(
            entries,
            domain: MediaDomain.anime,
            sort: LibrarySort.titleDesc,
          ),
        ),
        ['Charlie', 'Bravo', 'alpha'],
      );
      expect(
        titles(
          queryLibraryEntries(
            entries,
            domain: MediaDomain.anime,
            sort: LibrarySort.ratingHigh,
          ),
        ),
        ['Charlie', 'Bravo', 'alpha'],
      );
      expect(
        titles(
          queryLibraryEntries(
            entries,
            domain: MediaDomain.anime,
            sort: LibrarySort.ratingLow,
          ),
        ),
        ['Bravo', 'Charlie', 'alpha'],
      );
      expect(
        titles(
          queryLibraryEntries(
            entries,
            domain: MediaDomain.anime,
            sort: LibrarySort.started,
          ),
        ),
        ['Bravo', 'Charlie', 'alpha'],
      );
      expect(
        titles(
          queryLibraryEntries(
            entries,
            domain: MediaDomain.anime,
            sort: LibrarySort.completed,
          ),
        ),
        ['Bravo', 'Charlie', 'alpha'],
      );
      expect(
        titles(
          queryLibraryEntries(
            entries,
            domain: MediaDomain.anime,
            status: LibraryTrackingStatus.inProgress,
            sort: LibrarySort.titleAsc,
          ),
        ),
        ['Bravo', 'Charlie'],
      );
    });

    test('groups entries by status in enum order', () {
      final Map<LibraryTrackingStatus, List<LibraryEntry>> grouped =
          groupLibraryEntriesByStatus(
            entries.where(
              (LibraryEntry entry) => entry.domain == MediaDomain.anime,
            ),
          );
      expect(grouped.keys.toList(), [
        LibraryTrackingStatus.planned,
        LibraryTrackingStatus.inProgress,
      ]);
      expect(titles(grouped[LibraryTrackingStatus.planned]!), ['alpha']);
      expect(titles(grouped[LibraryTrackingStatus.inProgress]!), [
        'Bravo',
        'Charlie',
      ]);
      expect(LibrarySort.values.map((LibrarySort sort) => sort.label), [
        'Last updated',
        'Date added',
        'Start date',
        'Completion date',
        'Title A-Z',
        'Title Z-A',
        'Rating high to low',
        'Rating low to high',
      ]);
      expect(
        LibraryViewMode.values.map((LibraryViewMode mode) => mode.tooltip),
        ['Grid view', 'List view', 'Carousel view'],
      );
    });
  });

  test(
    'status options expose only each source statuses for every category',
    () {
      List<String> labels(LibrarySource source, MediaDomain domain) {
        return libraryStatusOptionsFor(
          source,
          domain,
        ).map((LibraryStatusOption option) => option.label).toList();
      }

      expect(labels(LibrarySource.local, MediaDomain.anime), [
        'Plan to watch',
        'Watching',
        'Paused',
        'Completed',
        'Dropped',
        'Rewatching',
      ]);
      expect(labels(LibrarySource.local, MediaDomain.tv), [
        'Plan to watch',
        'Watching',
        'Paused',
        'Completed',
        'Dropped',
        'Rewatching',
      ]);
      expect(labels(LibrarySource.local, MediaDomain.manga), [
        'Plan to read',
        'Reading',
        'Paused',
        'Completed',
        'Dropped',
        'Rereading',
      ]);
      expect(labels(LibrarySource.local, MediaDomain.books), [
        'Plan to read',
        'Reading',
        'Paused',
        'Completed',
        'Dropped',
        'Rereading',
      ]);

      expect(labels(LibrarySource.native, MediaDomain.anime), [
        'Watching',
        'Plan to watch',
        'Completed',
        'Dropped',
        'Paused',
        'Rewatching',
      ]);
      expect(labels(LibrarySource.native, MediaDomain.tv), [
        'Watching',
        'Plan to watch',
        'Completed',
        'Paused',
        'Dropped',
      ]);
      expect(labels(LibrarySource.native, MediaDomain.manga), [
        'Reading',
        'Plan to read',
        'Completed',
        'Dropped',
        'Paused',
        'Rereading',
      ]);
      expect(labels(LibrarySource.native, MediaDomain.books), [
        'Reading',
        'Plan to read',
        'Completed',
        'Dropped',
        'Paused',
        'Rereading',
      ]);

      for (final MediaDomain domain in MediaDomain.values) {
        expect(labels(LibrarySource.hardcover, domain), [
          'Want to read',
          'Currently reading',
          'Read',
          'Paused',
          'Did not finish',
          'Ignored',
        ]);
        expect(labels(LibrarySource.yamtrack, domain), [
          'Planning',
          'In progress',
          'Paused',
          'Completed',
          'Dropped',
        ]);
      }
    },
  );

  test(
    'maps selected status filter to the closest status in the new source',
    () {
      String? map({
        required String? key,
        required LibrarySource fromSource,
        required MediaDomain fromDomain,
        required LibrarySource toSource,
        required MediaDomain toDomain,
      }) {
        return mapLibraryStatusFilterKey(
          key: key,
          fromSource: fromSource,
          fromDomain: fromDomain,
          toSource: toSource,
          toDomain: toDomain,
        );
      }

      expect(
        map(
          key: null,
          fromSource: LibrarySource.local,
          fromDomain: MediaDomain.books,
          toSource: LibrarySource.hardcover,
          toDomain: MediaDomain.books,
        ),
        isNull,
      );
      expect(
        map(
          key: 'repeating',
          fromSource: LibrarySource.local,
          fromDomain: MediaDomain.books,
          toSource: LibrarySource.native,
          toDomain: MediaDomain.books,
        ),
        'repeating',
      );
      expect(
        map(
          key: 'repeating',
          fromSource: LibrarySource.local,
          fromDomain: MediaDomain.books,
          toSource: LibrarySource.hardcover,
          toDomain: MediaDomain.books,
        ),
        'currentlyReading',
      );
      expect(
        map(
          key: 'repeating',
          fromSource: LibrarySource.local,
          fromDomain: MediaDomain.books,
          toSource: LibrarySource.yamtrack,
          toDomain: MediaDomain.books,
        ),
        'inProgress',
      );
      expect(
        map(
          key: 'current',
          fromSource: LibrarySource.native,
          fromDomain: MediaDomain.books,
          toSource: LibrarySource.hardcover,
          toDomain: MediaDomain.books,
        ),
        'currentlyReading',
      );
      expect(
        map(
          key: 'watching',
          fromSource: LibrarySource.native,
          fromDomain: MediaDomain.tv,
          toSource: LibrarySource.local,
          toDomain: MediaDomain.tv,
        ),
        'inProgress',
      );
      expect(
        map(
          key: 'hold',
          fromSource: LibrarySource.native,
          fromDomain: MediaDomain.tv,
          toSource: LibrarySource.native,
          toDomain: MediaDomain.anime,
        ),
        'paused',
      );
      expect(
        map(
          key: 'didNotFinish',
          fromSource: LibrarySource.hardcover,
          fromDomain: MediaDomain.books,
          toSource: LibrarySource.yamtrack,
          toDomain: MediaDomain.books,
        ),
        'dropped',
      );
      expect(
        map(
          key: 'ignored',
          fromSource: LibrarySource.hardcover,
          fromDomain: MediaDomain.books,
          toSource: LibrarySource.local,
          toDomain: MediaDomain.books,
        ),
        'dropped',
      );
      expect(
        map(
          key: 'read',
          fromSource: LibrarySource.hardcover,
          fromDomain: MediaDomain.books,
          toSource: LibrarySource.native,
          toDomain: MediaDomain.books,
        ),
        'completed',
      );
      expect(
        map(
          key: 'dropped',
          fromSource: LibrarySource.yamtrack,
          fromDomain: MediaDomain.books,
          toSource: LibrarySource.hardcover,
          toDomain: MediaDomain.books,
        ),
        'didNotFinish',
      );
      expect(
        map(
          key: 'planning',
          fromSource: LibrarySource.yamtrack,
          fromDomain: MediaDomain.books,
          toSource: LibrarySource.native,
          toDomain: MediaDomain.books,
        ),
        'planning',
      );
      expect(
        map(
          key: 'planned',
          fromSource: LibrarySource.local,
          fromDomain: MediaDomain.tv,
          toSource: LibrarySource.native,
          toDomain: MediaDomain.tv,
        ),
        'plantowatch',
      );
      expect(
        map(
          key: 'notAStatus',
          fromSource: LibrarySource.local,
          fromDomain: MediaDomain.books,
          toSource: LibrarySource.hardcover,
          toDomain: MediaDomain.books,
        ),
        isNull,
      );
    },
  );
}
