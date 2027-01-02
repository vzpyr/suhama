import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/core/models.dart';
import 'package:suhama/extensions/cookie_jar.dart';
import 'package:suhama/extensions/extension_mappers.dart';
import 'package:suhama/extensions/extension_models.dart';
import 'package:suhama/extensions/extension_storage.dart';
import 'package:suhama/extensions/extension_validation.dart';
import 'package:suhama/extensions/html_bridge.dart';
import 'package:suhama/players/image/image_page_model.dart';
import 'package:suhama/players/text/text_page_model.dart';

Map<String, Object?> _stringField(Object? value, {bool present = true}) => {
  'present': present,
  'type': present ? (value is String ? 'string' : 'other') : 'undefined',
  'value': present && value is String ? value : null,
};

Map<String, Object?> _numberField(Object? value, {bool present = true}) => {
  'present': present,
  'type': present
      ? (value is int || value is double ? 'number' : 'other')
      : 'undefined',
  'value': present && value is int ? value : null,
};

Map<String, Object?> _boolField(Object? value, {bool present = true}) => {
  'present': present,
  'type': present ? (value is bool ? 'boolean' : 'other') : 'undefined',
  'value': present && value is bool ? value : null,
};

Map<String, Object?> _descriptor({
  String domain = 'anime',
  int apiVersion = 1,
  String? id = 'test.ext',
  String? title = 'Test extension',
  String? version = '1.0.0',
  int? versionCode = 1,
  Object? iconUrl,
  Object? language,
  Object? description,
  Object? nsfw,
  Map<String, bool>? methods,
  Object? lists,
  bool validDefault = true,
}) {
  final Map<String, bool> defaultMethods = {
    'search': true,
    'details': true,
    'streams': true,
    'pages': false,
    'chapter': false,
  };
  return {
    'validDefault': validDefault,
    'fields': {
      'apiVersion': _numberField(apiVersion),
      'id': _stringField(id),
      'title': _stringField(title),
      'version': _stringField(version),
      'versionCode': _numberField(versionCode),
      'domain': _stringField(domain),
      'iconUrl': _stringField(iconUrl, present: iconUrl != null),
      'language': _stringField(language, present: language != null),
      'description': _stringField(description, present: description != null),
      'nsfw': _boolField(nsfw, present: nsfw != null),
      'unknownField': _stringField('ignored'),
    },
    'methods': methods ?? defaultMethods,
    'lists':
        lists ?? {'present': false, 'valid': true, 'error': null, 'items': []},
  };
}

Map<String, Object?> _listItem({
  Object? id = 'trending',
  Object? title = 'Trending',
  bool fetchFn = true,
  bool ok = true,
}) => {
  'ok': ok,
  'id': id is String ? id : null,
  'title': title is String ? title : null,
  'fetchFn': fetchFn,
};

void main() {
  group('extension validation metadata', () {
    test('accepts valid metadata and ignores unknown fields', () {
      final ExtensionMetadata metadata = validateExtensionInspection(
        _descriptor(
          iconUrl: 'https://example.com/icon.png',
          language: 'en',
          description: 'A source',
          nsfw: true,
          lists: {
            'present': true,
            'valid': true,
            'error': null,
            'items': [_listItem(id: ' trending ', title: ' Trending ')],
          },
        ),
      );
      expect(metadata.apiVersion, 1);
      expect(metadata.id, 'test.ext');
      expect(metadata.title, 'Test extension');
      expect(metadata.version, '1.0.0');
      expect(metadata.versionCode, 1);
      expect(metadata.domain, MediaDomain.anime);
      expect(metadata.iconUrl, 'https://example.com/icon.png');
      expect(metadata.language, 'en');
      expect(metadata.description, 'A source');
      expect(metadata.nsfw, isTrue);
      expect(metadata.lists.single.id, 'trending');
      expect(metadata.lists.single.title, 'Trending');
      expect(ExtensionMetadata.fromJson(metadata.toJson()).id, metadata.id);
    });

    test('requires a default object export', () {
      expect(
        () => validateExtensionInspection({'validDefault': false}),
        throwsA(
          isA<ExtensionException>().having(
            (ExtensionException e) => e.message,
            'message',
            'default export must be an object',
          ),
        ),
      );
    });

    test('validates required metadata fields', () {
      final Map<String, Object?> wrongApi = _descriptor();
      (wrongApi['fields'] as Map<String, Object?>)['apiVersion'] = _numberField(
        2,
      );
      expect(
        () => validateExtensionInspection(wrongApi),
        throwsA(
          isA<ExtensionException>().having(
            (ExtensionException e) => e.message,
            'message',
            'apiVersion must be 1',
          ),
        ),
      );
      expect(
        () => validateExtensionInspection(_descriptor(id: null)),
        throwsA(isA<ExtensionException>()),
      );
      expect(
        () => validateExtensionInspection(_descriptor(title: '  ')),
        throwsA(
          isA<ExtensionException>().having(
            (ExtensionException e) => e.message,
            'message',
            'title must be a non-empty string',
          ),
        ),
      );
      expect(
        () => validateExtensionInspection(_descriptor(versionCode: 0)),
        throwsA(
          isA<ExtensionException>().having(
            (ExtensionException e) => e.message,
            'message',
            'versionCode must be a positive integer',
          ),
        ),
      );
      expect(
        () => validateExtensionInspection(_descriptor(domain: 'books')),
        throwsA(isA<ExtensionException>()),
      );
    });

    test('validates optional metadata field types', () {
      expect(
        () => validateExtensionInspection(_descriptor(iconUrl: 42)),
        throwsA(
          isA<ExtensionException>().having(
            (ExtensionException e) => e.message,
            'message',
            'iconUrl must be a string',
          ),
        ),
      );
      expect(
        () => validateExtensionInspection(_descriptor(nsfw: 'yes')),
        throwsA(
          isA<ExtensionException>().having(
            (ExtensionException e) => e.message,
            'message',
            'nsfw must be a boolean',
          ),
        ),
      );
    });

    test('enforces required methods per domain', () {
      expect(
        () => validateExtensionInspection(
          _descriptor(
            methods: {'search': true, 'details': true, 'streams': false},
          ),
        ),
        throwsA(
          isA<ExtensionException>().having(
            (ExtensionException e) => e.message,
            'message',
            'missing required method streams',
          ),
        ),
      );
      final Map<String, bool> mangaMethods = {
        'search': true,
        'details': true,
        'pages': true,
      };
      expect(
        validateExtensionInspection(
          _descriptor(domain: 'manga', methods: mangaMethods),
        ).domain,
        MediaDomain.manga,
      );
      final Map<String, bool> novelMethods = {
        'search': true,
        'details': true,
        'chapter': true,
      };
      expect(
        validateExtensionInspection(
          _descriptor(domain: 'books', methods: novelMethods),
        ).domain,
        MediaDomain.books,
      );
      expect(
        () => validateExtensionInspection(
          _descriptor(domain: 'tv', methods: mangaMethods),
        ),
        throwsA(isA<ExtensionException>()),
      );
    });

    test('validates dynamic lists', () {
      expect(
        () => validateExtensionInspection(
          _descriptor(
            lists: {
              'present': true,
              'valid': false,
              'error': 'lists must be an array',
              'items': [],
            },
          ),
        ),
        throwsA(
          isA<ExtensionException>().having(
            (ExtensionException e) => e.message,
            'message',
            'lists must be an array',
          ),
        ),
      );
      expect(
        () => validateExtensionInspection(
          _descriptor(
            lists: {
              'present': true,
              'valid': true,
              'error': null,
              'items': [_listItem(id: 'same'), _listItem(id: ' same ')],
            },
          ),
        ),
        throwsA(
          isA<ExtensionException>().having(
            (ExtensionException e) => e.message,
            'message',
            contains('duplicate list id'),
          ),
        ),
      );
      expect(
        () => validateExtensionInspection(
          _descriptor(
            lists: {
              'present': true,
              'valid': true,
              'error': null,
              'items': [_listItem(fetchFn: false)],
            },
          ),
        ),
        throwsA(
          isA<ExtensionException>().having(
            (ExtensionException e) => e.message,
            'message',
            contains('list fetch must be a function'),
          ),
        ),
      );
      expect(
        () => validateExtensionInspection(
          _descriptor(
            lists: {
              'present': true,
              'valid': true,
              'error': null,
              'items': [_listItem(title: null)],
            },
          ),
        ),
        throwsA(isA<ExtensionException>()),
      );
    });
  });

  group('extension result shapes', () {
    test('parses paged results with defaults and errors', () {
      final ExtensionPagedResult result = parsePagedResult({
        'items': [
          {
            'id': 'one',
            'title': 'One',
            'coverUrl': 'https://example.com/one.jpg',
          },
        ],
      });
      expect(result.items.single.id, 'one');
      expect(result.items.single.title, 'One');
      expect(result.hasMore, isFalse);
      expect(parsePagedResult({'items': [], 'hasMore': true}).hasMore, isTrue);
      expect(
        () => parsePagedResult({'hasMore': true}),
        throwsA(isA<ExtensionException>()),
      );
      expect(
        () => parsePagedResult({
          'items': [
            {'id': 'one', 'title': 'One'},
          ],
          'hasMore': 'yes',
        }),
        throwsA(isA<ExtensionException>()),
      );
      expect(
        () => parsePagedResult({
          'items': [
            {'id': '', 'title': 'One'},
          ],
        }),
        throwsA(isA<ExtensionException>()),
      );
      expect(
        () => parsePagedResult({
          'items': [
            {'id': 'one', 'title': 5},
          ],
        }),
        throwsA(isA<ExtensionException>()),
      );
    });

    test('parses detail entries and optional metadata', () {
      final ExtensionDetail detail = parseDetailResult({
        'id': 'item',
        'title': 'Item',
        'genres': ['Action'],
        'year': 2024,
        'score': 8.5,
        'entries': [
          {
            'id': 'entry-1',
            'title': 'Episode 1',
            'number': 1,
            'season': 2,
            'airDate': '2024-01-02',
            'isAired': false,
          },
          {'id': 'entry-2', 'title': 'Episode 2'},
        ],
      });
      expect(detail.entries.length, 2);
      expect(detail.entries.first.airDate, DateTime(2024, 1, 2));
      expect(detail.entries.first.isAired, isFalse);
      expect(detail.entries.last.isAired, isTrue);
      expect(detail.genres, ['Action']);
      expect(detail.year, 2024);
      expect(detail.score, 8.5);
      expect(
        () => parseDetailResult({'id': 'item', 'title': 'Item'}),
        throwsA(isA<ExtensionException>()),
      );
      expect(
        () => parseDetailResult({
          'id': 'item',
          'title': 'Item',
          'entries': [
            {'id': 'entry', 'title': 'Entry', 'number': 1.5},
          ],
        }),
        throwsA(isA<ExtensionException>()),
      );
    });

    test('parses video content with headers and subtitles', () {
      final ExtensionVideoContent content = parseVideoContent({
        'sources': [
          {
            'url': 'https://example.com/video.m3u8',
            'label': 'Main',
            'hoster': 'Host',
            'quality': '720p',
            'headers': {'Referer': 'https://example.com/'},
          },
        ],
        'subtitles': [
          {'url': 'https://example.com/subs.vtt', 'language': 'en'},
        ],
      });
      expect(content.sources.single.url, 'https://example.com/video.m3u8');
      expect(content.sources.single.headers['Referer'], 'https://example.com/');
      expect(content.subtitles.single.label, 'en');
      expect(content.subtitles.single.url, 'https://example.com/subs.vtt');
      expect(
        () => parseVideoContent({
          'sources': [
            {'url': '/relative.m3u8'},
          ],
        }),
        throwsA(isA<ExtensionException>()),
      );
      expect(
        () => parseVideoContent({
          'sources': [
            {
              'url': 'https://example.com/video.m3u8',
              'headers': {'Referer': 3},
            },
          ],
        }),
        throwsA(isA<ExtensionException>()),
      );
      expect(
        () => parseVideoContent({
          'sources': [
            {'url': 'ftp://example.com/video'},
          ],
        }),
        throwsA(isA<ExtensionException>()),
      );
    });

    test('parses manga pages and novel chapters', () {
      final ExtensionMangaContent manga = parseMangaContent({
        'pages': [
          {
            'url': 'https://example.com/page.jpg',
            'headers': {'Referer': 'https://example.com/'},
          },
        ],
      });
      expect(manga.pages.single.headers['Referer'], 'https://example.com/');
      expect(
        () => parseMangaContent({
          'pages': [
            {'url': 'https://example.com/page.jpg', 'headers': 'bad'},
          ],
        }),
        throwsA(isA<ExtensionException>()),
      );
      final ExtensionChapterContent chapter = parseChapterContent({
        'title': 'Chapter 1',
        'content': 'Hello\n\nWorld',
      });
      expect(chapter.title, 'Chapter 1');
      expect(chapter.content, 'Hello\n\nWorld');
      expect(
        () => parseChapterContent({'title': 'Chapter 1'}),
        throwsA(isA<ExtensionException>()),
      );
      expect(
        () => parseChapterContent({'content': 3}),
        throwsA(isA<ExtensionException>()),
      );
    });
  });

  group('extension mappers', () {
    test('maps entries with fallback numbers and aired state', () {
      const ExtensionEntry entry = ExtensionEntry(id: 'e', title: 'Episode');
      final EpisodeInfo episode = extensionEntryToEpisode(entry, 4);
      expect(episode.number, 5);
      expect(episode.title, 'Episode');
      expect(episode.isAired, isTrue);
    });

    test('maps stream options with source headers and subtitles', () {
      final ExtensionVideoContent content = parseVideoContent({
        'sources': [
          {
            'url': 'https://example.com/a.m3u8',
            'hoster': 'Host',
            'quality': '720p',
            'headers': {'Referer': 'https://example.com/'},
          },
          {'url': 'https://example.com/b.m3u8', 'label': 'Backup'},
        ],
        'subtitles': [
          {
            'url': 'https://example.com/subs.vtt',
            'label': 'English',
            'language': 'en',
          },
        ],
      });
      final options = streamOptionsFromVideoContent(content);
      expect(options.first.label, 'Host · 720p');
      expect(options.first.headers['Referer'], 'https://example.com/');
      expect(options.first.subtitles.single.label, 'English');
      expect(options.last.label, 'Backup');
      expect(options.last.subtitles.length, 1);
    });

    test('maps manga and novel content', () {
      final ExtensionMangaContent manga = parseMangaContent({
        'pages': [
          {
            'url': 'https://example.com/page.jpg',
            'headers': {'Referer': 'https://example.com/'},
          },
        ],
      });
      final ReaderChapterSource chapter = mangaChapterFromContent(
        idPrefix: 'chapter',
        label: 'Chapter 1',
        content: manga,
        description: 'Source',
      );
      expect(chapter.label, 'Chapter 1');
      expect(chapter.pages.single, isA<MangaPageSource>());
      expect(chapter.pages.single.uri, 'https://example.com/page.jpg');
      expect(chapter.pages.single.headers['Referer'], 'https://example.com/');
      expect(chapter.pages.single.id, 'chapter_0');

      final ExtensionChapterContent novel = parseChapterContent({
        'title': 'Chapter 1',
        'content': 'Text',
      });
      final ReaderTextSource source = textSourceFromChapter(
        label: novel.title!,
        content: novel,
        description: 'Source',
      );
      expect(source.label, 'Chapter 1');
      expect(source.content, 'Text');
      expect(source.description, 'Source');
    });
  });

  group('extension storage', () {
    test('saves loads updates and deletes extension files', () async {
      final Directory temp = await Directory.systemTemp.createTemp(
        'suhama_storage_test_',
      );
      addTearDown(() async {
        if (await temp.exists()) {
          await temp.delete(recursive: true);
        }
      });
      final ExtensionStorage storage = ExtensionStorage(temp);
      const ExtensionMetadata metadata = ExtensionMetadata(
        apiVersion: 1,
        id: 'test/source.ext',
        title: 'Test',
        version: '1.0.0',
        versionCode: 2,
        domain: MediaDomain.manga,
        description: 'Description',
        lists: [ExtensionListInfo(id: 'new', title: 'New')],
      );
      final ExtensionRecord record = const ExtensionRecord(metadata: metadata);
      await storage.save(record, 'export default {};');
      expect(await storage.readSource(metadata.id), 'export default {};');
      final List<ExtensionRecord> loaded = await storage.loadInstalled();
      expect(loaded.length, 1);
      expect(loaded.single.metadata.title, 'Test');
      expect(loaded.single.metadata.lists.single.id, 'new');
      expect((await storage.findById(metadata.id))?.metadata.versionCode, 2);

      final File cookie = storage.cookiesFile(metadata.id);
      await cookie.parent.create(recursive: true);
      await cookie.writeAsString('[]');
      await storage.delete(metadata.id);
      expect(await storage.loadInstalled(), isEmpty);
      expect(await storage.readSource(metadata.id), isNull);
      expect(await storage.cookiesFile(metadata.id).exists(), isFalse);
    });

    test('skips corrupt metadata and metadata without source', () async {
      final Directory temp = await Directory.systemTemp.createTemp(
        'suhama_storage_test_',
      );
      addTearDown(() async {
        if (await temp.exists()) {
          await temp.delete(recursive: true);
        }
      });
      final ExtensionStorage storage = ExtensionStorage(temp);
      await storage.save(
        const ExtensionRecord(
          metadata: ExtensionMetadata(
            apiVersion: 1,
            id: 'valid',
            title: 'Valid',
            version: '1',
            versionCode: 1,
            domain: MediaDomain.anime,
          ),
        ),
        'source',
      );
      final File index = storage.indexFile;
      final Map<String, Object?> decoded =
          jsonDecode(await index.readAsString()) as Map<String, Object?>;
      final List<Object?> entries = decoded['entries']! as List<Object?>;
      entries.add({'not': 'valid'});
      entries.add({
        'metadata': const ExtensionMetadata(
          apiVersion: 1,
          id: 'missing',
          title: 'Missing',
          version: '1',
          versionCode: 1,
          domain: MediaDomain.anime,
        ).toJson(),
        'blobSha256':
            '0000000000000000000000000000000000000000000000000000000000000000',
        'updatedAt': DateTime.utc(2027, 1, 1).toIso8601String(),
      });
      await index.writeAsString(jsonEncode(decoded));
      final List<ExtensionRecord> loaded = await storage.loadInstalled();
      expect(loaded.map((ExtensionRecord r) => r.metadata.id), ['valid']);
    });
  });

  group('cookie jar', () {
    test('stores matches and expires cookies', () {
      final CookieJar jar = CookieJar();
      jar.storeFromResponse(Uri.parse('https://example.com/path/page'), [
        'session=abc; Path=/path; Secure; HttpOnly',
        'theme=dark; Domain=.example.com; Path=/; Max-Age=3600',
        'expired=gone; Max-Age=0',
      ]);
      expect(
        jar.headerFor(Uri.parse('https://sub.example.com/path/page')),
        'theme=dark',
      );
      expect(
        jar.headerFor(Uri.parse('http://example.com/path/page')),
        isNot(contains('session=abc')),
      );
      expect(
        jar.headerFor(Uri.parse('https://example.com/path/page')),
        'session=abc; theme=dark',
      );
      expect(
        jar.headerFor(Uri.parse('https://example.com/other')),
        'theme=dark',
      );
      jar.storeFromResponse(Uri.parse('https://example.com/path/page'), [
        'session=deleted; Path=/path; Max-Age=0',
      ]);
      expect(
        jar.headerFor(Uri.parse('https://example.com/path/page')),
        'theme=dark',
      );
    });

    test('persists cookies to disk', () async {
      final Directory temp = await Directory.systemTemp.createTemp(
        'suhama_cookie_test_',
      );
      addTearDown(() async {
        if (await temp.exists()) {
          await temp.delete(recursive: true);
        }
      });
      final String path =
          '${temp.path}${Platform.pathSeparator}source.cookies.json';
      final CookieJar first = CookieJar(storagePath: path);
      first.storeFromResponse(Uri.parse('https://example.com/'), [
        'token=one; Expires=Wed, 21 Oct 2099 07:28:00 GMT; Path=/',
      ]);
      await first.save();
      final CookieJar second = CookieJar(storagePath: path);
      await second.load();
      expect(second.headerFor(Uri.parse('https://example.com/')), 'token=one');
    });
  });

  group('html bridge', () {
    test('parses selects and exposes element accessors', () {
      final HtmlBridge bridge = HtmlBridge();
      final int docId = jsonDecode(
        bridge.handle(
          jsonEncode({
            'op': 'parse',
            'html':
                '<html><body><div class="result" data-id="item-1">'
                '<span class="title"> First <b>Result</b> </span>'
                '<img src="https://example.com/cover.jpg">'
                '<a href="/detail">link</a></div>'
                '<div class="result" data-id="item-2">Second</div>'
                '</body></html>',
          }),
        ),
      ) as int;
      final List<dynamic> results = jsonDecode(
        bridge.handle(
          jsonEncode({'op': 'select', 'id': docId, 'selector': '.result'}),
        ),
      ) as List<dynamic>;
      expect(results.length, 2);
      final int firstId = results.first as int;
      expect(
        (jsonDecode(
          bridge.handle(jsonEncode({'op': 'text', 'id': firstId})),
        ) as String).trim(),
        'First Result link',
      );
      expect(
        jsonDecode(
          bridge.handle(
            jsonEncode({'op': 'attr', 'id': firstId, 'name': 'data-id'}),
          ),
        ),
        'item-1',
      );
      expect(
        jsonDecode(
          bridge.handle(
            jsonEncode({'op': 'attr', 'id': firstId, 'name': 'missing'}),
          ),
        ),
        isNull,
      );
      expect(
        jsonDecode(bridge.handle(jsonEncode({'op': 'html', 'id': firstId}))),
        contains('<span class="title">'),
      );
      final int? titleId = jsonDecode(
        bridge.handle(
          jsonEncode({
            'op': 'selectFirst',
            'id': firstId,
            'selector': '.title',
          }),
        ),
      ) as int?;
      expect(
        jsonDecode(bridge.handle(jsonEncode({'op': 'text', 'id': titleId}))),
        'First Result',
      );
      expect(
        jsonDecode(
          bridge.handle(
            jsonEncode({
              'op': 'selectFirst',
              'id': firstId,
              'selector': '.missing',
            }),
          ),
        ),
        isNull,
      );
    });

    test('converts html to readable text with paragraph breaks', () {
      expect(
        htmlToPlainText(
          '<html><body><h1>Title</h1><p>First <b>paragraph</b>.</p>'
          '<p>Second paragraph.</p><script>ignored()</script>'
          '<ul><li>One</li><li>Two</li></ul></body></html>',
        ),
        'Title\n\nFirst paragraph.\n\nSecond paragraph.\n\nOne\nTwo',
      );
      final HtmlBridge bridge = HtmlBridge();
      expect(
        jsonDecode(
          bridge.handle(
            jsonEncode({
              'op': 'toText',
              'html': '<p>Hello &amp; welcome</p><p>Next</p>',
            }),
          ),
        ),
        'Hello & welcome\n\nNext',
      );
    });

    test('reports invalid handles and selectors', () {
      final HtmlBridge bridge = HtmlBridge();
      expect(
        () => bridge.handle(
          jsonEncode({'op': 'select', 'id': 99, 'selector': '.x'}),
        ),
        throwsA(isA<HtmlBridgeException>()),
      );
      final int docId = jsonDecode(
        bridge.handle(jsonEncode({'op': 'parse', 'html': '<div></div>'})),
      ) as int;
      expect(
        () => bridge.handle(
          jsonEncode({'op': 'select', 'id': docId, 'selector': '['}),
        ),
        throwsA(isA<HtmlBridgeException>()),
      );
    });
  });
}
