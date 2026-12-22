import 'package:html/dom.dart';

import '../extractor_support.dart';

class VimeosExtractor implements StreamExtractor {
  const VimeosExtractor(this.network);

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final Uri embedUri = Uri.parse(url);
      final String origin = '${embedUri.scheme}://${embedUri.host}';
      final String playerReferer = '$origin/';
      final String embedReferer = options.referer.isNotEmpty
          ? options.referer
          : playerReferer;
      final Map<String, String> embedHeaders = {
        ...options.headers,
        'Origin': origin,
        'Referer': embedReferer,
      };
      ExtractorResponse response = await network.get(
        url,
        headers: embedHeaders,
      );
      String body = response.body;
      final Document document = parseHtml(body);
      final Element? form = document.querySelector('form#playback');
      if (form != null) {
        final Map<String, String> formValues = {
          for (final Element input in form.querySelectorAll('input[name]'))
            input.attributes['name'] ?? '': input.attributes['value'] ?? '',
        };
        final String actionRaw = form.attributes['action']?.trim() ?? '';
        final String base = response.url.isNotEmpty ? response.url : url;
        final String action = actionRaw.isEmpty
            ? url
            : (absoluteUrl(actionRaw, base) ?? url);
        final Map<String, String> postHeaders = {
          ...options.headers,
          'Origin': origin,
          'Referer': url,
        };
        response = await network.post(
          action,
          headers: postHeaders,
          form: formValues,
        );
        body = response.body;
      }
      final String prefix = options.prefix;
      final RegExp grantRegex = RegExp(
        r'''XVSPlaybackGuard\.create\((\{[^}]*\})\)''',
      );
      final RegExpMatch? grantMatch = grantRegex.firstMatch(body);
      if (grantMatch != null) {
        final Object? parsed = tryJsonDecode(grantMatch.group(1)!);
        if (parsed is Map) {
          final String grantUrl = parsed['url']?.toString() ?? '';
          final String credential = parsed['credential']?.toString() ?? '';
          if (grantUrl.isNotEmpty) {
            final Map<String, String> mediaHeaders = streamHeaders(
              options.headers,
              playerReferer,
            );
            if (credential.isNotEmpty) {
              mediaHeaders['X-XVS-Playback'] = credential;
            }
            return await extractHls(
              network,
              grantUrl,
              referer: '',
              baseHeaders: mediaHeaders,
              hoster: 'Vimeos',
              labelFor: (String quality) => label(prefix, 'Vimeos', quality),
            );
          }
        }
      }
      final String unpacked = unpackJs(body);
      final RegExpMatch? playlistMatch = RegExp(
        r'''https?://[^\s'"]+\.m3u8[^\s'"]*''',
      ).firstMatch(unpacked);
      final String playlistUrl = playlistMatch?.group(0) ?? '';
      if (playlistUrl.isEmpty) {
        return ExtractorResult.empty;
      }
      return await extractHls(
        network,
        playlistUrl,
        referer: playerReferer,
        baseHeaders: options.headers,
        hoster: 'Vimeos',
        labelFor: (String quality) => label(prefix, 'Vimeos', quality),
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}
