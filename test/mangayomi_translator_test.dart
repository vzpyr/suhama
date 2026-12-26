import 'package:flutter_test/flutter_test.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/extensions/extension_models.dart';
import 'package:suhama/extensions/mangayomi_translator.dart';

const String _mangaSource = r'''
const mangayomiSources = [
  {
    name: "Sample Manga",
    id: 1001,
    lang: "en",
    baseUrl: "https://manga.example",
    itemType: 0,
    isManga: true,
    isNsfw: false,
    version: "1.2.3",
    iconUrl: "https://manga.example/icon.png",
    notes: "Test manga source",
  },
];

class DefaultExtension extends MProvider {
  async search(query, page, filters) {
    return { list: [], hasNextPage: false };
  }
  async getDetail(url) {
    return { name: "Title", link: url, chapters: [] };
  }
  async getPageList(url) {
    return [];
  }
}
''';

const String _animeSource = r'''
const mangayomiSources = [
  {
    name: "Sample Anime",
    id: 3001,
    lang: "de",
    baseUrl: "https://anime.example",
    itemType: 1,
    isManga: false,
    version: "0.1.0",
  },
];

class DefaultExtension extends MProvider {
  async search(query, page, filters) {
    return { list: [], hasNextPage: false };
  }
  async getDetail(url) {
    return { name: "Show", link: url, episodes: [] };
  }
  async getVideoList(url) {
    if (typeof decryptAESGCM !== "function") {
      return [];
    }
    const plain = decryptAESGCM("a", "b", "c", "");
    return plain ? [] : [];
  }
  async extractHelpers(embed) {
    const a = await voeExtractor(embed, "Voe ");
    const b = await filemoonExtractor(embed, "Moon ", "");
    const c = await doodExtractor(embed, "Dood ");
    return a.concat(b, c);
  }
}
''';

const String _novelSource = r'''
const mangayomiSources = [
  {
    name: "Sample Novel",
    id: 4001,
    lang: "en",
    baseUrl: "https://novel.example",
    itemType: 2,
    isManga: false,
    version: "2.0.1",
  },
];

class DefaultExtension extends MProvider {
  async search(query, page, filters) {
    return { list: [], hasNextPage: false };
  }
  async getDetail(url) {
    return { name: "Book", link: url, chapters: [] };
  }
  async getHtmlContent(name, url) {
    return "<p>Hello</p>";
  }
  async cleanHtmlContent(html) {
    return html;
  }
}
''';

void main() {
  group('mangayomi version code parsing', () {
    test('converts semver strings to monotonic positive integers', () {
      expect(parseMangayomiVersionCode('0.1.0'), 1000);
      expect(parseMangayomiVersionCode('1.2.3'), 1002003);
      expect(parseMangayomiVersionCode('2.0'), 2000000);
      expect(parseMangayomiVersionCode('0.0.0'), 1);
      expect(parseMangayomiVersionCode('invalid'), 1);
      expect(
        parseMangayomiVersionCode('1.10.0'),
        greaterThan(parseMangayomiVersionCode('1.9.9')),
      );
    });
  });

  group('unsupported API detection', () {
    test('blocks unrecognized globals, extractors, DOM members, response fields, and selectors', () {
      const String source = r'''
class DefaultExtension extends MProvider {
  constructor() {
    super();
    this.client = new Client();
  }
  async run(html) {
    const doc = new Document(html);
    const res = await this.client.get("https://example.com");
    const a = unpackJs("x");
    const b = cryptoHandler("1", "2", "3", false);
    const c = new SharedPreferences();
    const d = await gogoCdnExtractor("https://example.com");
    const e = await myTvExtractor("https://example.com");
    const f = doc.xpath("//div");
    const g = doc.selectFirst("a").nextElementSibling;
    const h = doc.select("div:contains(hi)");
    const i = doc.selectFirst("a").hasAttr("href");
    const j = doc.selectFirst("a").outerHtml;
    const k = totallyUnknownGlobal("x");
    const l = doc.unknownDomMethod();
    const m = res.bodyBytes;
    const n = doc.select("a:weird(1)");
    return [a, b, c, d, e, f, g, h, i, j, k, l, m, n];
  }
}
''';
      final List<String> detected = detectUnsupportedMangayomiApis(source);
      expect(detected, contains('unpackJs'));
      expect(detected, contains('cryptoHandler'));
      expect(detected, contains('SharedPreferences'));
      expect(detected, contains('gogoCdnExtractor'));
      expect(detected, contains('myTvExtractor'));
      expect(detected, contains('totallyUnknownGlobal'));
      expect(detected, contains('.xpath'));
      expect(detected, contains('.nextElementSibling'));
      expect(detected, contains(':contains()'));
      expect(detected, contains(':weird()'));
      expect(detected, contains('.hasAttr'));
      expect(detected, contains('.outerHtml'));
      expect(detected, contains('.unknownDomMethod'));
      expect(detected, contains('.bodyBytes'));
    });

    test(
      'ignores mapped globals, locals, comments, strings, regexes, and guards',
      () {
        const String source = r'''
class DefaultExtension extends MProvider {
  constructor() {
    super();
    this.client = new Client();
  }
  async run(html, body) {
    const doc = new Document(html);
    const res = await this.client.get("https://example.com");
    // unpackJs("comment") gogoCdnExtractor("x")
    const note = "cryptoHandler SharedPreferences .xpath";
    const m = body.match(/<video[^>]+src=["']([^"']+)["']/i);
    if (typeof decryptAESGCM !== "function") return [];
    const plain = decryptAESGCM("a", "b", "c", "");
    const v = await voeExtractor("https://voe.sx/e/1", "Voe ");
    const d = await doodExtractor("https://dood.example/e/1", "Dood ");
    const f = await filemoonExtractor("https://filemoon.example/e/1", "FM ", "");
    const custom = this.myCustomExtractor("x");
    const href = doc.selectFirst("a").getHref;
    const status = res.statusCode;
    return [note, m, plain, v, d, f, custom, href, status];
  }
}
''';
        expect(detectUnsupportedMangayomiApis(source), isEmpty);
      },
    );

    test('allows guarded decryptAESGCM in anime source', () {
      expect(detectUnsupportedMangayomiApis(_animeSource), isEmpty);
    });
  });

  group('buildSuhamaWrapper', () {
    test('emits manga metadata, pages method, and ignores extra fields', () {
      const MangayomiSourceCandidate candidate = MangayomiSourceCandidate(
        index: 0,
        id: 'mangayomi.1001',
        title: 'Sample Manga',
        domain: MediaDomain.manga,
        version: '1.2.3',
        versionCode: 1002003,
        baseUrl: 'https://manga.example',
        language: 'en',
        iconUrl: 'https://manga.example/icon.png',
        description: 'Test manga source',
      );
      final String wrapped = buildSuhamaWrapper(
        mangayomiSource: _mangaSource,
        candidate: candidate,
      );
      expect(wrapped, contains('export default {'));
      expect(wrapped, contains('apiVersion: 1,'));
      expect(wrapped, contains('id: "mangayomi.1001",'));
      expect(wrapped, contains('title: "Sample Manga",'));
      expect(wrapped, contains('domain: "manga",'));
      expect(wrapped, contains('versionCode: 1002003,'));
      expect(wrapped, contains('async pages(entryId, ctx)'));
      expect(wrapped, contains('Number.isInteger(entry.number)'));
      expect(wrapped, contains('__instance.getDetail(id)'));
      expect(wrapped, contains('.slice()\n      .reverse()'));
      expect(wrapped, isNot(contains('author:')));
      expect(wrapped, isNot(contains('artist:')));
      expect(wrapped, isNot(contains('scanlator:')));
    });

    test('emits anime streams method and mapped extractors', () {
      const MangayomiSourceCandidate candidate = MangayomiSourceCandidate(
        index: 0,
        id: 'mangayomi.3001',
        title: 'Sample Anime',
        domain: MediaDomain.anime,
        version: '0.1.0',
        versionCode: 1000,
        baseUrl: 'https://anime.example',
        language: 'de',
      );
      final String wrapped = buildSuhamaWrapper(
        mangayomiSource: _animeSource,
        candidate: candidate,
      );
      expect(wrapped, contains('async streams(entryId, ctx)'));
      expect(wrapped, contains('__activeCtx.extractors.voe('));
      expect(wrapped, contains('__activeCtx.extractors.filemoon('));
      expect(wrapped, contains('__activeCtx.extractors.doodstream('));
      expect(wrapped, contains('sub.url || sub.file'));
    });

    test('allows overriding an anime source to TV and movies', () {
      const MangayomiSourceCandidate candidate = MangayomiSourceCandidate(
        index: 0,
        id: 'mangayomi.3001',
        title: 'Sample Anime',
        domain: MediaDomain.anime,
        version: '0.1.0',
        versionCode: 1000,
        baseUrl: 'https://anime.example',
        language: 'de',
      );
      final String wrapped = buildSuhamaWrapper(
        mangayomiSource: _animeSource,
        candidate: candidate,
        domain: MediaDomain.tv,
      );
      expect(wrapped, contains('domain: "tv",'));
      expect(wrapped, contains('async streams(entryId, ctx)'));
      expect(
        () => buildSuhamaWrapper(
          mangayomiSource: _animeSource,
          candidate: candidate,
          domain: MediaDomain.manga,
        ),
        throwsA(isA<ExtensionException>()),
      );
    });

    test('emits novel chapter method converting html to plain text', () {
      const MangayomiSourceCandidate candidate = MangayomiSourceCandidate(
        index: 0,
        id: 'mangayomi.4001',
        title: 'Sample Novel',
        domain: MediaDomain.books,
        version: '2.0.1',
        versionCode: 2000001,
        baseUrl: 'https://novel.example',
        language: 'en',
      );
      final String wrapped = buildSuhamaWrapper(
        mangayomiSource: _novelSource,
        candidate: candidate,
      );
      expect(wrapped, contains('async chapter(entryId, ctx)'));
      expect(wrapped, contains('__instance.getHtmlContent(\'\', entryId)'));
      expect(wrapped, contains('__instance.cleanHtmlContent(cleaned)'));
      expect(wrapped, contains('ctx.html.toText(cleaned)'));
    });
  });

  group('MangayomiTranslator', () {
    const MangayomiTranslator translator = MangayomiTranslator();

    test('translates anime sources with a TV and movies override', () async {
      final MangayomiTranslationResult result = await translator.translate(
        _animeSource,
        domain: MediaDomain.tv,
      );
      expect(result.candidate.domain, MediaDomain.anime);
      expect(result.source, contains('domain: "tv",'));
      expect(result.source, contains('async streams(entryId, ctx)'));
    });

    test(
      'blocks inspect and translate when unsupported APIs are detected',
      () async {
        const String badSource = r'''
const mangayomiSources = [
  { name: "Bad", id: 9, lang: "en", baseUrl: "https://bad.example", itemType: 1, version: "1.0.0" },
];
class DefaultExtension extends MProvider {
  async getVideoList(url) {
    return await gogoCdnExtractor(url);
  }
}
''';
        final MangayomiInspectionResult inspection = await translator.inspect(
          badSource,
        );
        expect(inspection.unsupportedApis, contains('gogoCdnExtractor'));
        expect(inspection.sources, isEmpty);
        expect(
          () => translator.translate(badSource),
          throwsA(
            isA<ExtensionException>().having(
              (ExtensionException e) => e.message,
              'message',
              contains('gogoCdnExtractor'),
            ),
          ),
        );
      },
    );
  });
}
