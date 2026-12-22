import '../extractor_support.dart';

class BloggerExtractor implements StreamExtractor {
  const BloggerExtractor(this.network);

  static const String _bloggerBase = 'https://www.blogger.com/';

  final ExtractorNetwork network;

  @override
  Future<ExtractorResult> extract(String url, ExtractorOptions options) async {
    try {
      final Map<String, String> headers = options.headers;
      final String suffix = options.string('suffix');
      final ExtractorResponse response = await network.get(
        url,
        headers: headers,
      );
      final String body = response.body;
      if (body.contains('errorContainer')) {
        return ExtractorResult.empty;
      }
      final List<ExtractorSource> streamVideos = _streamVideos(
        body,
        headers,
        suffix,
        options.prefix,
      );
      if (streamVideos.isNotEmpty) {
        return ExtractorResult(sources: streamVideos);
      }
      final List<ExtractorSource> rpcVideos = await _rpcVideos(
        url,
        body,
        headers,
        suffix,
        options.prefix,
      );
      return ExtractorResult(sources: rpcVideos);
    } catch (_) {
      return ExtractorResult.empty;
    }
  }

  List<ExtractorSource> _streamVideos(
    String body,
    Map<String, String> headers,
    String suffix,
    String prefix,
  ) {
    final String raw = substringBefore(
      substringAfter(body, '"streams":[', ''),
      ']',
    );
    final List<ExtractorSource> videos = [];
    for (final String part in raw.split('},')) {
      final String videoUrl = substringBefore(
        substringAfter(part, '"play_url":"'),
        '"',
      );
      if (videoUrl.trim().isEmpty) {
        continue;
      }
      final String format = substringBefore(
        substringAfter(part, '"format_id":'),
        '}',
      );
      videos.add(
        ExtractorSource(
          url: videoUrl,
          label: _videoLabel(prefix, _qualityFromFormat(format), suffix),
          hoster: 'Blogger',
          headers: headers,
        ),
      );
    }
    return videos;
  }

  Future<List<ExtractorSource>> _rpcVideos(
    String url,
    String body,
    Map<String, String> headers,
    String suffix,
    String prefix,
  ) async {
    final String token = Uri.tryParse(url)?.queryParameters['token'] ?? '';
    if (token.trim().isEmpty) {
      return [];
    }
    final String formSessionId = substringBefore(
      substringAfter(body, 'FdrFJe":"'),
      '"',
    );
    final String blogId = substringBefore(
      substringAfter(body, 'cfb2h":"'),
      '"',
    );
    final String requestId =
        ((DateTime.now().millisecondsSinceEpoch ~/ 1000) % 86400).toString();
    final String rpcUrl = Uri.https(
      'www.blogger.com',
      '/_/BloggerVideoPlayerUi/data/batchexecute',
      {
        'rpcids': 'WcwnYd',
        'source-path': '/video.g',
        'f.sid': formSessionId,
        'bl': blogId,
        'hl': 'en-US',
        '_reqid': requestId,
        'rt': 'c',
      },
    ).toString();
    final String rpcBody =
        'f.req=%5B%5B%5B%22WcwnYd%22%2C%22%5B%5C%22$token'
        '%5C%22%2C%5C%22%5C%22%2C0%5D%22%2Cnull%2C%22generic%22%5D%5D%5D&';
    final String userAgent = headerValue(headers, 'User-Agent');
    final Map<String, String> rpcHeaders = {
      'accept': '*/*',
      'accept-language': 'en-US,en;q=0.9',
      'content-type': 'application/x-www-form-urlencoded;charset=UTF-8',
      'priority': 'u=1, i',
      'sec-fetch-dest': 'empty',
      'sec-fetch-mode': 'cors',
      'sec-fetch-site': 'same-origin',
      if (userAgent.isNotEmpty) 'User-Agent': userAgent,
      'x-same-domain': '1',
      'Referer': _bloggerBase,
    };
    final ExtractorResponse rpcResponse = await network.post(
      rpcUrl,
      headers: rpcHeaders,
      body: rpcBody,
    );
    final String rpcString = rpcResponse.body;
    if (!rpcString.contains('https://')) {
      return [];
    }
    final String segment = substringBefore(
      substringAfter(rpcString, '[[\\"', ''),
      ']]]',
    );
    final String wrapped = '\\"$segment]';
    final List<ExtractorSource> videos = [];
    for (final String part in wrapped.split('],[')) {
      final String rawUrl = substringBefore(
        substringAfter(part, '\\"', ''),
        '\\"',
      );
      if (rawUrl.trim().isEmpty) {
        continue;
      }
      final String? videoUrl = _decodeDoubleEscapedJson(rawUrl);
      if (videoUrl == null) {
        continue;
      }
      final String format = substringBefore(substringAfter(part, '[', ''), ']');
      videos.add(
        ExtractorSource(
          url: videoUrl,
          label: _videoLabel(prefix, _qualityFromFormat(format), suffix),
          hoster: 'Blogger',
          headers: headers,
        ),
      );
    }
    return videos;
  }

  String _videoLabel(String prefix, String quality, String suffix) {
    final String trimmedSuffix = suffix.trim();
    final String title = trimmedSuffix.isEmpty
        ? quality
        : '$quality $trimmedSuffix';
    return label(prefix, 'Blogger', title);
  }

  String? _decodeDoubleEscapedJson(String value) {
    final Object? first = tryJsonDecode('"$value"');
    if (first is! String) {
      return null;
    }
    final Object? second = tryJsonDecode('"$first"');
    return second is String ? second : null;
  }

  String _qualityFromFormat(String format) {
    return switch (format) {
      '7' => '240p',
      '18' => '360p',
      '22' => '720p',
      '37' => '1080p',
      _ => 'Unknown',
    };
  }
}
