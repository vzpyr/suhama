import 'package:dio/dio.dart';

import '../../core/config.dart';
import '../cookie_jar.dart';
import 'extractor_models.dart';

class ExtractorNetwork {
  ExtractorNetwork(this._dio, this._jar);

  final Dio _dio;
  final CookieJar _jar;

  Future<ExtractorResponse> get(
    String url, {
    Map<String, String> headers = const {},
    bool followRedirects = true,
  }) {
    return request(
      'GET',
      url,
      headers: headers,
      followRedirects: followRedirects,
    );
  }

  Future<ExtractorResponse> post(
    String url, {
    Map<String, String> headers = const {},
    String? body,
    Map<String, String>? form,
    bool followRedirects = true,
  }) {
    return request(
      'POST',
      url,
      headers: headers,
      body: form == null ? body : _encodeForm(form),
      followRedirects: followRedirects,
      form: form,
    );
  }

  Future<ExtractorResponse> request(
    String method,
    String url, {
    Map<String, String> headers = const {},
    String? body,
    bool followRedirects = true,
    Map<String, String>? form,
  }) async {
    final Uri uri = Uri.parse(url);
    final Map<String, String> requestHeaders = {...headers};
    if (!requestHeaders.keys.any(
      (String key) => key.toLowerCase() == 'user-agent',
    )) {
      requestHeaders['User-Agent'] = AppConfig.userAgent;
    }
    if (form != null &&
        !requestHeaders.keys.any(
          (String key) => key.toLowerCase() == 'content-type',
        )) {
      requestHeaders['Content-Type'] = 'application/x-www-form-urlencoded';
    }
    final String cookieHeader = _jar.headerFor(uri);
    if (cookieHeader.isNotEmpty &&
        !requestHeaders.keys.any(
          (String key) => key.toLowerCase() == 'cookie',
        )) {
      requestHeaders['Cookie'] = cookieHeader;
    }
    final Response<String> response = await _dio.request<String>(
      url,
      data: body,
      options: Options(
        method: method,
        headers: requestHeaders,
        responseType: ResponseType.plain,
        followRedirects: followRedirects,
        validateStatus: (_) => true,
      ),
    );
    final Map<String, String> responseHeaders = {};
    final List<String> setCookies = [];
    for (final MapEntry<String, List<String>> entry
        in response.headers.map.entries) {
      final String key = entry.key.toLowerCase();
      responseHeaders[key] = entry.value.join(', ');
      if (key == 'set-cookie') {
        setCookies.addAll(entry.value);
      }
    }
    _jar.storeFromResponse(response.realUri, setCookies);
    try {
      await _jar.save();
    } catch (_) {}
    return ExtractorResponse(
      status: response.statusCode ?? 0,
      body: response.data ?? '',
      url: response.realUri.toString(),
      headers: responseHeaders,
    );
  }

  String cookieHeader(String url) => _jar.headerFor(Uri.parse(url));

  static String _encodeForm(Map<String, String> form) {
    return form.entries
        .map(
          (MapEntry<String, String> entry) =>
              '${Uri.encodeQueryComponent(entry.key)}='
              '${Uri.encodeQueryComponent(entry.value)}',
        )
        .join('&');
  }
}
