import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suhama/core/network_settings.dart';
import 'package:suhama/extensions/cookie_jar.dart';
import 'package:suhama/extensions/stream_extractors/extractor_support.dart';
import 'package:suhama/extensions/stream_extractors/providers/embed4me.dart';
import 'package:suhama/extensions/stream_extractors/providers/filemoon.dart';
import 'package:suhama/extensions/stream_extractors/providers/voe.dart';
import 'package:suhama/extensions/stream_extractors/stream_extractors.dart';

String _rot13(String input) {
  final StringBuffer buffer = StringBuffer();
  for (final int code in input.codeUnits) {
    if (code >= 65 && code <= 90) {
      buffer.writeCharCode(((code - 65 + 13) % 26) + 65);
    } else if (code >= 97 && code <= 122) {
      buffer.writeCharCode(((code - 97 + 13) % 26) + 97);
    } else {
      buffer.writeCharCode(code);
    }
  }
  return buffer.toString();
}

String _encodeVoePayload(String json) {
  final String reversed = base64.encode(utf8.encode(json));
  final String shifted = String.fromCharCodes(reversed.codeUnits.reversed);
  final String latin = String.fromCharCodes(
    shifted.codeUnits.map((int code) => (code + 3) & 0xffff),
  );
  return _rot13(base64.encode(latin.codeUnits));
}

void main() {
  group('stream extractor helpers', () {
    test('registry exposes every provider once', () {
      expect(streamExtractorNames.length, 42);
      expect(streamExtractorNames.toSet().length, 42);
      expect(streamExtractorNames, contains('doodstream'));
      expect(streamExtractorNames, contains('fourshared'));
      expect(streamExtractorNames, contains('voe'));
      expect(streamExtractorNames, isNot(contains('dood')));
      expect(streamExtractorNames, isNot(contains('shared')));
    });

    test('unpacks dean edwards packed javascript', () {
      const String packed =
          "eval(function(p,a,c,k,e,d){return p}('0=\"1\";2=\"3\";',62,4,"
          "'file|url|source|test'.split('|'),0,{}))";
      final String unpacked = unpackJs(packed);
      expect(unpacked, contains('file="url"'));
      expect(unpacked, contains('source="test"'));
    });

    test('decrypts CryptoJS salted aes ciphertext', () {
      const String cipher =
          'U2FsdGVkX198YcbO7K+kXvcRjeU50K42HEr0lG/ixV0DfxrwGfSXkxCZ2a+kR8er';
      expect(decryptCryptoJs(cipher, 'secretpass'), 'hello extractor world');
    });

    test('decrypts aes cbc with explicit key and iv', () {
      const String plain = 'explicit key and iv';
      final List<int> key = List<int>.generate(32, (int i) => i + 1);
      final List<int> iv = List<int>.generate(16, (int i) => 15 - i);
      final String cipher = aesCbcEncryptBase64(plain, key, iv);
      expect(decryptCryptoJsWithKey(cipher, key, iv), plain);
    });

    test('decodes and encodes base64 hex envelopes', () {
      final Map<String, String> parts = encryptCryptoJsParts(
        'secret',
        'payload',
      );
      expect(parts['cipherText']!.length, greaterThan(32));
      expect(parts['password'], bytesToHex('secret'.codeUnits));
      expect(parts['salt']!.length, 16);
      expect(parts['iv']!.length, 32);
    });

    test('parses hls master playlists with subtitles and headers', () async {
      final HttpServer server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(server.close);
      server.listen((HttpRequest request) {
        if (request.uri.path == '/master.m3u8') {
          request.response.write('''
#EXTM3U
#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="subs",NAME="English",LANGUAGE="en",URI="subs/en.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=1000,RESOLUTION=1280x720
720/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=2000,RESOLUTION=1920x1080
https://cdn.example/1080.m3u8
''');
        }
        request.response.close();
      });
      final ExtractorNetwork network = ExtractorNetwork(Dio(), CookieJar());
      final ExtractorResult result = await extractHls(
        network,
        'http://127.0.0.1:${server.port}/master.m3u8',
        referer: 'https://page.example/watch',
        hoster: 'Test',
        labelFor: (String quality) => 'Test - $quality',
      );
      expect(result.sources.map((ExtractorSource s) => s.url), [
        'http://127.0.0.1:${server.port}/720/index.m3u8',
        'https://cdn.example/1080.m3u8',
      ]);
      expect(result.sources.first.label, 'Test - 720p');
      expect(
        result.sources.first.headers['Referer'],
        'https://page.example/watch',
      );
      expect(result.subtitles.single.label, 'English');
      expect(result.subtitles.single.language, 'en');
      expect(
        result.subtitles.single.url,
        'http://127.0.0.1:${server.port}/subs/en.m3u8',
      );
    });

    test(
      'keeps master playlist when hls defines separate audio track',
      () async {
        final HttpServer server = await HttpServer.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        addTearDown(server.close);
        server.listen((HttpRequest request) {
          if (request.uri.path == '/master.m3u8') {
            request.response.write('''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio0",NAME="default",DEFAULT=YES,URI="index-a1.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=3000,RESOLUTION=1280x720,AUDIO="audio0"
index-v1.m3u8
''');
          }
          request.response.close();
        });
        final String masterUrl = 'http://127.0.0.1:${server.port}/master.m3u8';
        final ExtractorNetwork network = ExtractorNetwork(Dio(), CookieJar());
        final ExtractorResult result = await extractHls(
          network,
          masterUrl,
          hoster: 'VOE',
          labelFor: (String quality) => 'VOE:$quality',
        );
        expect(result.sources.single.url, masterUrl);
        expect(result.sources.single.label, 'VOE:720p');
        expect(result.sources.single.quality, '720p');
      },
    );

    test('voe extractor uses the configured user agent', () async {
      final List<String?> observedAgents = [];
      final HttpServer server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(server.close);
      server.listen((HttpRequest request) async {
        observedAgents.add(request.headers.value(HttpHeaders.userAgentHeader));
        if (request.uri.path == '/embed') {
          final String payload = _encodeVoePayload(
            jsonEncode({
              'source': 'http://127.0.0.1:${server.port}/master.m3u8',
              'fallback': [
                {
                  'file': 'http://127.0.0.1:${server.port}/video.mp4',
                  'type': 'mp4',
                  'label': '720',
                },
              ],
              'captions': <Object?>[],
            }),
          );
          request.response.write(
            '<script type="application/json">["$payload"]</script>',
          );
        } else if (request.uri.path == '/master.m3u8') {
          request.response.write('''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio0",NAME="default",DEFAULT=YES,URI="audio.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=3000,RESOLUTION=1280x720,AUDIO="audio0"
video.m3u8
''');
        }
        await request.response.close();
      });
      final ExtractorNetwork network = ExtractorNetwork(
        Dio(),
        CookieJar(),
        networkSettings: const NetworkSettings(
          userAgentPreset: UserAgentPreset.chrome,
        ),
      );
      final ExtractorResult result = await VoeExtractor(network).extract(
        'http://127.0.0.1:${server.port}/embed',
        const ExtractorOptions(),
      );
      expect(result.sources.length, 2);
      expect(result.sources.first.label, 'VOE:MP4 - 720p');
      expect(result.sources.last.label, 'VOE:720p');
      for (final ExtractorSource source in result.sources) {
        expect(headerValue(source.headers, 'user-agent'), isEmpty);
      }
      expect(observedAgents, isNotEmpty);
      expect(
        observedAgents.every(
          (String? agent) => agent == UserAgentPreset.chrome.value,
        ),
        isTrue,
      );
    });

    test('parses dash mpd video representations', () async {
      final HttpServer server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(server.close);
      server.listen((HttpRequest request) {
        request.response.write('''
<?xml version="1.0"?>
<MPD>
  <Period>
    <AdaptationSet mimeType="video/mp4">
      <Representation id="1" height="720" bandwidth="1000">
        <BaseURL>720.mp4</BaseURL>
      </Representation>
      <Representation bandwidth="2000" height="1080" mimeType="video/mp4">
        <BaseURL>https://cdn.example/1080.mp4</BaseURL>
      </Representation>
    </AdaptationSet>
    <AdaptationSet mimeType="audio/mp4">
      <Representation id="3" height="720"><BaseURL>audio.mp4</BaseURL></Representation>
    </AdaptationSet>
  </Period>
</MPD>
''');
        request.response.close();
      });
      final ExtractorNetwork network = ExtractorNetwork(Dio(), CookieJar());
      final ExtractorResult result = await extractDash(
        network,
        'http://127.0.0.1:${server.port}/video.mpd',
        hoster: 'Dash',
        labelFor: (String quality) => 'Dash - $quality',
      );
      expect(result.sources.length, 2);
      expect(result.sources.first.label, 'Dash - 720p');
      expect(
        result.sources.first.url,
        'http://127.0.0.1:${server.port}/720.mp4',
      );
      expect(result.sources.last.label, 'Dash - 1080p');
    });

    test(
      'embed4me extractor forwards caller referer and falls back to origin',
      () async {
        final List<Uri> apiUris = [];
        final List<String?> apiReferers = [];
        final List<String?> hlsReferers = [];
        final HttpServer server = await HttpServer.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        addTearDown(server.close);
        server.listen((HttpRequest request) async {
          if (request.uri.path == '/api/v1/video') {
            apiUris.add(request.uri);
            apiReferers.add(request.headers.value(HttpHeaders.refererHeader));
            request.response.write(
              jsonEncode({
                'source': 'http://127.0.0.1:${server.port}/master.m3u8',
              }),
            );
          } else if (request.uri.path == '/master.m3u8') {
            hlsReferers.add(request.headers.value(HttpHeaders.refererHeader));
            request.response.write('''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio0",NAME="default",DEFAULT=YES,URI="audio.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=3000,RESOLUTION=1280x720,AUDIO="audio0"
video.m3u8
''');
          }
          await request.response.close();
        });
        final ExtractorNetwork network = ExtractorNetwork(Dio(), CookieJar());
        final String embedUrl = 'http://127.0.0.1:${server.port}/#abc123';
        final ExtractorResult custom = await Embed4MeExtractor(network).extract(
          embedUrl,
          const ExtractorOptions({'referer': 'https://caller.example/watch'}),
        );
        expect(
          custom.sources.single.headers['Referer'],
          'https://caller.example/watch',
        );
        expect(apiUris.first.queryParameters['r'], 'caller.example');
        expect(apiReferers.first, 'https://caller.example/watch');
        expect(hlsReferers.first, 'https://caller.example/watch');

        final ExtractorResult fallback = await Embed4MeExtractor(network)
            .extract(embedUrl, const ExtractorOptions());
        final String expectedOrigin = 'http://127.0.0.1:${server.port}';
        expect(fallback.sources.single.headers['Referer'], '$expectedOrigin/');
        expect(apiUris.last.queryParameters['r'], '127.0.0.1');
        expect(apiReferers.last, '$expectedOrigin/');
        expect(hlsReferers.last, '$expectedOrigin/');
      },
    );

    test('filemoon extractor overrides settings UA and honors extension UA', () async {
      const String extractorAgent =
          'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
      final List<String?> observedAgents = [];
      final List<String?> clientAgents = [];
      final HttpServer server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(server.close);
      final String base = 'http://127.0.0.1:${server.port}';
      server.listen((HttpRequest request) async {
        observedAgents.add(request.headers.value(HttpHeaders.userAgentHeader));
        final String path = request.uri.path;
        if (path.endsWith('/embed/details')) {
          request.response.write(
            jsonEncode({'embed_frame_url': '$base/e/abc123'}),
          );
        } else if (path == '/api/videos/access/challenge') {
          request.response.write(
            jsonEncode({'challenge_id': 'challenge', 'nonce': 'nonce-value'}),
          );
        } else if (path == '/api/videos/access/attest') {
          final Object? body = jsonDecode(
            await utf8.decoder.bind(request).join(),
          );
          if (body is Map) {
            final Object? client = body['client'];
            if (client is Map) {
              clientAgents.add(client['user_agent']?.toString());
            }
          }
          request.response.write(
            jsonEncode({
              'token': 'token-value',
              'viewer_id': 'viewer',
              'device_id': 'device',
              'confidence': 0.7,
            }),
          );
        } else if (path.endsWith('/embed/playback')) {
          request.response.write(
            jsonEncode({
              'sources': [
                {'url': '$base/master.m3u8', 'label': '1080p'},
              ],
            }),
          );
        } else if (path == '/master.m3u8') {
          request.response.write('''
#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=1000,RESOLUTION=1920x1080
video.m3u8
''');
        }
        await request.response.close();
      });
      final ExtractorNetwork network = ExtractorNetwork(
        Dio(),
        CookieJar(),
        networkSettings: const NetworkSettings(
          userAgentPreset: UserAgentPreset.chrome,
        ),
      );
      final ExtractorResult fallback = await FilemoonExtractor(network)
          .extract('$base/e/abc123', const ExtractorOptions());
      expect(fallback.sources.single.url, '$base/video.m3u8');
      expect(
        headerValue(fallback.sources.single.headers, 'user-agent'),
        extractorAgent,
      );
      expect(
        observedAgents.every((String? agent) => agent == extractorAgent),
        isTrue,
      );
      expect(clientAgents, [extractorAgent]);

      observedAgents.clear();
      clientAgents.clear();
      final ExtractorResult overridden = await FilemoonExtractor(network)
          .extract(
            '$base/e/abc123',
            const ExtractorOptions({
              'headers': {'User-Agent': 'ExtensionAgent/1.0'},
            }),
          );
      expect(overridden.sources.single.url, '$base/video.m3u8');
      expect(
        headerValue(overridden.sources.single.headers, 'user-agent'),
        'ExtensionAgent/1.0',
      );
      expect(
        observedAgents.every((String? agent) => agent == 'ExtensionAgent/1.0'),
        isTrue,
      );
      expect(clientAgents, ['ExtensionAgent/1.0']);
    });

    test('parses user agent profiles for fingerprinting', () {
      final UserAgentProfile chrome = UserAgentProfile.parse(
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
      );
      expect(chrome.supportsUserAgentData, isTrue);
      expect(chrome.platform, 'Win32');
      expect(chrome.vendor, 'Google Inc.');
      expect(chrome.version, '131.0.0.0');
      expect(chrome.brands.first['brand'], 'Google Chrome');

      final UserAgentProfile firefox = UserAgentProfile.parse(
        'Mozilla/5.0 (X11; Linux x86_64; rv:133.0) Gecko/20100101 '
        'Firefox/133.0',
      );
      expect(firefox.supportsUserAgentData, isFalse);
      expect(firefox.platform, 'Linux x86_64');
      expect(firefox.version, '133.0');

      final UserAgentProfile safari = UserAgentProfile.parse(
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_7) AppleWebKit/605.1.15 '
        '(KHTML, like Gecko) Version/18.1 Safari/605.1.15',
      );
      expect(safari.supportsUserAgentData, isFalse);
      expect(safari.platform, 'MacIntel');
      expect(safari.vendor, 'Apple Computer, Inc.');
    });

    test('unknown provider returns empty result', () async {
      final ExtractorNetwork network = ExtractorNetwork(Dio(), CookieJar());
      final ExtractorResult result = await runStreamExtractor(
        name: 'unknown_provider',
        url: 'https://example.com/embed',
        options: const ExtractorOptions(),
        network: network,
      );
      expect(result.sources, isEmpty);
      expect(result.subtitles, isEmpty);
    });
  });
}
