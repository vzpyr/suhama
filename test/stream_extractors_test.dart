import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suhama/extensions/cookie_jar.dart';
import 'package:suhama/extensions/stream_extractors/extractor_support.dart';
import 'package:suhama/extensions/stream_extractors/stream_extractors.dart';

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
