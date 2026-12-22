import 'package:html/dom.dart';

import '../extractor_support.dart';

class GoogleDriveExtractor implements StreamExtractor {
  const GoogleDriveExtractor(this.network);

  final ExtractorNetwork network;

  static const String _accept =
      'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8';

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final String itemId = _itemId(url);
      if (itemId.isEmpty) {
        return ExtractorResult.empty;
      }
      final String downloadUrl =
          'https://drive.usercontent.google.com/download?id=$itemId';
      Map<String, String> docHeaders = withHeader(
        options.headers,
        'Accept',
        _accept,
      );
      final String cookie = network.cookieHeader('https://drive.google.com');
      if (cookie.isNotEmpty) {
        docHeaders = withHeader(docHeaders, 'Cookie', cookie);
      }
      final ExtractorResponse response = await network.get(
        downloadUrl,
        headers: docHeaders,
      );
      final String body = response.body;
      final String head = body.length > 15 ? body.substring(0, 15) : body;
      final String name = options.string('name', 'Video');
      if (head.toLowerCase() != '<!doctype html>') {
        return ExtractorResult(
          sources: [
            ExtractorSource(
              url: downloadUrl,
              label: label(options.prefix, name),
              hoster: 'Google Drive',
              headers: docHeaders,
            ),
          ],
        );
      }
      final Document document = parseHtml(body);
      final Element? sizeElement = document.querySelector('span.uc-name-size');
      final String itemSize = sizeElement == null
          ? ''
          : ' ${sizeElement.text.trim()} ';
      final String title = '$name$itemSize';
      final Uri baseUri = Uri.parse(downloadUrl);
      final Map<String, String> query = {...baseUri.queryParameters};
      for (final Element input in document.querySelectorAll(
        'input[type=hidden]',
      )) {
        final String? key = input.attributes['name'];
        if (key == null || key.isEmpty) {
          continue;
        }
        query[key] = input.attributes['value'] ?? '';
      }
      final String videoUrl = baseUri
          .replace(queryParameters: query)
          .toString();
      return ExtractorResult(
        sources: [
          ExtractorSource(
            url: videoUrl,
            label: label(options.prefix, title),
            hoster: 'Google Drive',
            headers: docHeaders,
          ),
        ],
      );
    } catch (_) {
      return ExtractorResult.empty;
    }
  }
}

String _itemId(String url) {
  final RegExpMatch? query = RegExp(r'[?&]id=([^&#]+)').firstMatch(url);
  if (query != null) {
    return Uri.decodeComponent(query.group(1)!);
  }
  final RegExpMatch? path = RegExp(r'/d/([^/?#]+)').firstMatch(url);
  if (path != null) {
    return path.group(1)!;
  }
  final Uri? uri = Uri.tryParse(url);
  if (uri == null || !uri.hasScheme) {
    return url.trim();
  }
  if (uri.host.contains('drive.google.com')) {
    final List<String> segments = uri.pathSegments
        .where((String segment) => segment.isNotEmpty)
        .toList();
    return segments.isEmpty ? '' : segments.last;
  }
  return url;
}
