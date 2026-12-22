import 'package:html/dom.dart';

import '../extractor_support.dart';

class GDrivePlayerExtractor implements StreamExtractor {
  const GDrivePlayerExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final String name = options.string('name');
      final String newUrl = url
          .replaceAll('.us', '.to')
          .replaceAll('.me', '.to');
      final ExtractorResponse response = await network.get(
        newUrl,
        headers: options.headers,
      );
      final String body = response.body;
      final List<ExtractorTrack> subtitles = [];
      final String subtitlePath = _subtitlePath(body);
      if (subtitlePath.isNotEmpty) {
        subtitles.add(
          ExtractorTrack(
            url: 'https://gdriveplayer.to/?subtitle=$subtitlePath',
            label: 'Subtitles',
          ),
        );
      }
      final String eval = unpackJs(body).replaceAll('\\', '');
      final RegExpMatch? dataMatch = RegExp(r'data="(\S+?)";').firstMatch(eval);
      if (dataMatch == null) {
        return ExtractorResult.empty;
      }
      final Object? decoded = tryJsonDecode(dataMatch.group(1)!);
      if (decoded is! Map) {
        return ExtractorResult.empty;
      }
      final Map<Object?, Object?> json = decoded;
      final RegExpMatch? soMatch = RegExp(r"""null,['"](\w+)['"]""")
          .firstMatch(eval);
      if (soMatch == null) {
        return ExtractorResult.empty;
      }
      final String sojson = RegExp(r'\d+')
          .allMatches(soMatch.group(1)!)
          .map(
            (RegExpMatch match) =>
                String.fromCharCode(int.parse(match.group(0)!)),
          )
          .join();
      final RegExpMatch? passMatch = RegExp(r'var pass = "(\S+?)"')
          .firstMatch(sojson);
      if (passMatch == null) {
        return ExtractorResult.empty;
      }
      final Object? salt = json['s'];
      final Object? cipher = json['ct'];
      if (salt is! String || cipher is! String) {
        return ExtractorResult.empty;
      }
      final String password = passMatch.group(1)!;
      final String decrypted = decryptCryptoJsWithSalt(cipher, salt, password);
      if (decrypted.isEmpty) {
        return ExtractorResult.empty;
      }
      final String secondEval = unpackJs(decrypted).replaceAll('\\', '');
      final List<ExtractorSource> sources = [];
      final Set<String> seenQualities = {};
      for (final RegExpMatch match in RegExp(
        r'file":"(\S+?)".*?res=(\d+)',
      ).allMatches(secondEval)) {
        final String qualityStr = match.group(2)!;
        if (!seenQualities.add(qualityStr)) {
          continue;
        }
        final String videoUrl = 'https:${match.group(1)!}&res=$qualityStr';
        final String title = name.isEmpty
            ? '${qualityStr}p'
            : '${qualityStr}p - $name';
        sources.add(
          ExtractorSource(
            url: videoUrl,
            label: label(options.prefix, 'GDrivePlayer', title),
            hoster: 'GDrivePlayer',
            quality: '${qualityStr}p',
          ),
        );
      }
      return ExtractorResult(sources: sources, subtitles: subtitles);
    } catch (_) {
      return ExtractorResult.empty;
    }
  }

  String _subtitlePath(String body) {
    final Document document = parseHtml(body);
    for (final Element element in document.querySelectorAll('div')) {
      final String text = element.text;
      if (text.contains('.srt')) {
        return text;
      }
    }
    return '';
  }
}
