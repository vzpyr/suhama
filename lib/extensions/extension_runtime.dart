import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:dio/dio.dart';
import 'package:flutter_qjs_next/flutter_qjs_next.dart';

import '../core/network.dart';
import '../core/network_settings.dart';
import 'cookie_jar.dart';
import 'extension_models.dart';
import 'html_bridge.dart';
import 'stream_extractors/extractor_support.dart';
import 'stream_extractors/stream_extractors.dart';

const Duration extensionRuntimeCallTimeout = Duration(seconds: 8);
const Duration extensionRuntimeInspectTimeout = Duration(seconds: 8);
const Duration extensionRuntimeOperationTimeout = Duration(seconds: 45);
const int extensionRuntimeMemoryLimit = 64 * 1024 * 1024;

typedef ExtensionRuntimeRequest = ({
  String source,
  String operation,
  String? cookiePath,
  List<Object?> args,
});

class ExtensionRuntime {
  const ExtensionRuntime({this.networkSettings = const NetworkSettings()});

  final NetworkSettings networkSettings;

  Future<Object?> inspectSource(String source) {
    return _execute((
      source: source,
      operation: 'inspect',
      cookiePath: null,
      args: const [],
    ));
  }

  Future<Object?> invoke({
    required String source,
    required String operation,
    required List<Object?> args,
    String? cookiePath,
  }) {
    return _execute((
      source: source,
      operation: operation,
      cookiePath: cookiePath,
      args: args,
    ));
  }

  Future<Object?> _execute(ExtensionRuntimeRequest request) async {
    final Map<String, Object?> message = {
      'source': request.source,
      'operation': request.operation,
      'cookiePath': request.cookiePath,
      'args': request.args,
      'networkSettings': networkSettings.toIsolateMap(),
    };
    String raw;
    try {
      raw = await Isolate.run<String>(() => _extensionIsolateEntry(message));
    } catch (error) {
      throw ExtensionException(_isolateErrorMessage(error));
    }
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw const ExtensionException('Extension returned an invalid result');
    }
    if (decoded is! Map) {
      throw const ExtensionException('Extension returned an invalid result');
    }
    if (decoded['ok'] != true) {
      final Object? message = decoded['error'];
      throw ExtensionException(
        message is String && message.trim().isNotEmpty
            ? message
            : 'Extension failed',
      );
    }
    return decoded['result'];
  }
}

Future<String> _extensionIsolateEntry(Map<String, Object?> request) async {
  QuickJsRuntime? js;
  try {
    final String source = request['source'] as String;
    final String operation = request['operation'] as String;
    final String? cookiePath = request['cookiePath'] as String?;
    final List<Object?> args =
        (request['args'] as List?)?.cast<Object?>() ?? const [];
    final CookieJar jar = CookieJar(storagePath: cookiePath);
    await jar.load();
    final HtmlBridge htmlBridge = HtmlBridge();
    final NetworkSettings networkSettings = NetworkSettings.fromIsolateMap(
      request['networkSettings'],
    );
    installNetworkOverrides(networkSettings);
    final Dio dio = createAppDio(settings: networkSettings);
    final Duration awaitTimeout = operation == 'inspect'
        ? extensionRuntimeInspectTimeout
        : extensionRuntimeOperationTimeout;

    js = QuickJsRuntime(
      callTimeout: extensionRuntimeCallTimeout,
      memoryLimit: extensionRuntimeMemoryLimit,
      webApis: const JsWebApis(
        modules: {JsWebModule.core, JsWebModule.url, JsWebModule.encoding},
      ),
      moduleHandler: (String name) {
        if (name == 'ext.js' || name == './ext.js') {
          return source;
        }
        throw JsError(
          'imports are not supported',
          null,
          JsErrorCode.moduleNotFound,
          'ModuleError',
        );
      },
      hostPromiseRejectionHandler: (_) {},
    );

    js.onMessage('ext_html', (dynamic payload) {
      try {
        return htmlBridge.handle(payload);
      } catch (error) {
        throw JsError(_isolateErrorMessage(error));
      }
    });

    js.onMessage('ext_http', (dynamic payload) async {
      try {
        return await _handleHttpRequest(payload, dio, jar, networkSettings);
      } catch (error) {
        throw JsError(_isolateErrorMessage(error));
      }
    });

    js.onMessage('ext_extract', (dynamic payload) async {
      try {
        return await _handleStreamExtractor(payload, dio, jar, networkSettings);
      } catch (error) {
        throw JsError(_isolateErrorMessage(error));
      }
    });

    js.eval(_extensionBootstrapJs);
    js.eval('__installExtractors(${jsonEncode(streamExtractorNames)})');
    final Object? loaded = await js.awaitPromise(
      js.eval('__loadExtension()'),
      timeout: awaitTimeout,
    );

    if (operation == 'inspect') {
      if (loaded != true) {
        return jsonEncode({
          'ok': true,
          'result': {'validDefault': false},
        });
      }
      final Object? descriptor = js.evalJson('__inspectExtension()');
      return jsonEncode({'ok': true, 'result': descriptor});
    }

    if (loaded != true) {
      throw const ExtensionException('default export must be an object');
    }

    final String argsJson = jsonEncode(args);
    final String expression =
        '__invokeExtension(${jsonEncode(operation)}, ${jsonEncode(argsJson)})';
    final Object? resultJson = await js.awaitPromise(
      js.eval(expression),
      timeout: awaitTimeout,
    );
    if (resultJson is! String) {
      throw const ExtensionException('Extension returned an invalid result');
    }
    final Object? result = jsonDecode(resultJson);
    return jsonEncode({'ok': true, 'result': result});
  } catch (error) {
    return jsonEncode({'ok': false, 'error': _isolateErrorMessage(error)});
  } finally {
    try {
      js?.dispose();
    } catch (_) {}
  }
}

Future<String> _handleHttpRequest(
  Object? payload,
  Dio dio,
  CookieJar jar,
  NetworkSettings networkSettings,
) async {
  final Map<Object?, Object?> request = _decodeRequestMap(
    payload,
    'HTTP request',
  );
  final Object? urlRaw = request['url'];
  if (urlRaw is! String || urlRaw.trim().isEmpty) {
    throw const ExtensionException('HTTP request URL is required');
  }
  final String url = urlRaw.trim();
  final Uri? uri = Uri.tryParse(url);
  if (uri == null ||
      !uri.isAbsolute ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    throw const ExtensionException(
      'HTTP request URL must be an absolute http or https URL',
    );
  }

  final Object? methodRaw = request['method'];
  String method = 'GET';
  if (methodRaw != null) {
    if (methodRaw is! String || methodRaw.trim().isEmpty) {
      throw const ExtensionException('HTTP method must be a string');
    }
    method = methodRaw.trim().toUpperCase();
  }

  final Map<String, String> headers = {};
  final Object? headersRaw = request['headers'];
  if (headersRaw != null) {
    if (headersRaw is! Map) {
      throw const ExtensionException('HTTP headers must be an object');
    }
    for (final MapEntry<Object?, Object?> entry in headersRaw.entries) {
      final Object? key = entry.key;
      final Object? value = entry.value;
      if (key is! String || key.trim().isEmpty || value is! String) {
        throw const ExtensionException(
          'HTTP headers must map strings to strings',
        );
      }
      headers[key.trim()] = value;
    }
  }

  final Object? bodyRaw = request['body'];
  String? body;
  if (bodyRaw != null) {
    if (bodyRaw is! String) {
      throw const ExtensionException('HTTP body must be a string');
    }
    body = bodyRaw;
  }

  final Map<String, String> requestHeaders = networkSettings.applyUserAgent(
    headers,
  );
  final String cookieHeader = jar.headerFor(uri);
  if (cookieHeader.isNotEmpty &&
      !requestHeaders.keys.any((String key) => key.toLowerCase() == 'cookie')) {
    requestHeaders['Cookie'] = cookieHeader;
  }

  final Response<dynamic> response;
  try {
    response = await dio.request<dynamic>(
      uri.toString(),
      data: body,
      options: Options(
        method: method,
        headers: requestHeaders,
        responseType: ResponseType.plain,
        followRedirects: true,
        validateStatus: (_) => true,
      ),
    );
  } on DioException catch (error) {
    throw ExtensionException(describeDioError(error));
  } catch (error) {
    throw ExtensionException(cleanExtensionError(error));
  }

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
  jar.storeFromResponse(response.realUri, setCookies);
  try {
    await jar.save();
  } catch (_) {}

  final Object? data = response.data;
  final String responseBody = switch (data) {
    null => '',
    String() => data,
    _ => data.toString(),
  };

  return jsonEncode({
    'status': response.statusCode ?? 0,
    'headers': responseHeaders,
    'body': responseBody,
    'url': response.realUri.toString(),
  });
}

Future<String> _handleStreamExtractor(
  Object? payload,
  Dio dio,
  CookieJar jar,
  NetworkSettings networkSettings,
) async {
  final Map<Object?, Object?> request = _decodeRequestMap(
    payload,
    'extractor request',
  );
  final Object? nameRaw = request['name'];
  final Object? urlRaw = request['url'];
  if (nameRaw is! String || nameRaw.trim().isEmpty) {
    throw const ExtensionException('Extractor name is required');
  }
  if (urlRaw is! String || urlRaw.trim().isEmpty) {
    throw const ExtensionException('Extractor URL is required');
  }
  final String url = urlRaw.trim();
  final Uri? uri = Uri.tryParse(url);
  if (uri == null ||
      !uri.isAbsolute ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    throw const ExtensionException(
      'Extractor URL must be an absolute http or https URL',
    );
  }
  final ExtractorOptions options = ExtractorOptions.fromJson(
    request['options'],
  );
  final ExtractorNetwork network = ExtractorNetwork(
    dio,
    jar,
    networkSettings: networkSettings,
  );
  final ExtractorResult result = await runStreamExtractor(
    name: nameRaw.trim().toLowerCase(),
    url: url,
    options: options,
    network: network,
  );
  return jsonEncode(result.toJson());
}

Map<Object?, Object?> _decodeRequestMap(Object? payload, String context) {
  Object? decoded = payload;
  if (payload is String) {
    try {
      decoded = jsonDecode(payload);
    } catch (_) {
      throw ExtensionException('invalid $context');
    }
  }
  if (decoded is! Map) {
    throw ExtensionException('invalid $context');
  }
  return decoded;
}

String _isolateErrorMessage(Object error) {
  if (error is JsError) {
    final JsInterruptReason? reason = error.interruptReason;
    if (reason == JsInterruptReason.timeout ||
        reason == JsInterruptReason.wallDeadline) {
      return 'Extension timed out';
    }
    if (reason == JsInterruptReason.memoryLimit) {
      return 'Extension ran out of memory';
    }
    if (reason == JsInterruptReason.stack) {
      return 'Extension exceeded the stack limit';
    }
    if (reason == JsInterruptReason.cancelled) {
      return 'Extension was cancelled';
    }
    final String message = cleanExtensionError(error);
    if (message.toLowerCase().contains('interrupted')) {
      return 'Extension timed out';
    }
    return message;
  }
  if (error is TimeoutException) {
    return 'Extension timed out';
  }
  return cleanExtensionError(error);
}

const String _extensionBootstrapJs = r'''
globalThis.__ext = null;

globalThis.__wrapHtmlHandle = function (id) {
  return {
    select: function (selector) {
      const ids = JSON.parse(sendMessage('ext_html', JSON.stringify({ op: 'select', id: id, selector: selector })));
      return ids.map(globalThis.__wrapHtmlHandle);
    },
    selectFirst: function (selector) {
      const found = JSON.parse(sendMessage('ext_html', JSON.stringify({ op: 'selectFirst', id: id, selector: selector })));
      return found === null ? null : globalThis.__wrapHtmlHandle(found);
    },
    text: function () {
      return JSON.parse(sendMessage('ext_html', JSON.stringify({ op: 'text', id: id })));
    },
    attr: function (name) {
      return JSON.parse(sendMessage('ext_html', JSON.stringify({ op: 'attr', id: id, name: String(name) })));
    },
    html: function () {
      return JSON.parse(sendMessage('ext_html', JSON.stringify({ op: 'html', id: id })));
    },
  };
};

const __httpRequest = async function (options) {
  if (options === null || typeof options !== 'object' || Array.isArray(options)) {
    throw new Error('http.request options must be an object');
  }
  const payload = { url: options.url };
  if (options.method !== undefined && options.method !== null) {
    payload.method = options.method;
  }
  if (options.headers !== undefined && options.headers !== null) {
    payload.headers = options.headers;
  }
  if (options.body !== undefined && options.body !== null) {
    payload.body = options.body;
  }
  const raw = await sendMessage('ext_http', JSON.stringify(payload));
  const response = JSON.parse(raw);
  return {
    status: response.status,
    headers: response.headers,
    body: response.body,
    url: response.url,
  };
};

const __http = {
  request: __httpRequest,
  get: function (url, options) {
    return __httpRequest(Object.assign({}, options || {}, { url: url, method: 'GET' }));
  },
  post: function (url, options) {
    return __httpRequest(Object.assign({}, options || {}, { url: url, method: 'POST' }));
  },
};

const __html = {
  parse: function (html) {
    const id = JSON.parse(sendMessage('ext_html', JSON.stringify({ op: 'parse', html: String(html) })));
    return globalThis.__wrapHtmlHandle(id);
  },
  toText: function (html) {
    return JSON.parse(sendMessage('ext_html', JSON.stringify({ op: 'toText', html: String(html) })));
  },
};

const __callExtractor = async function (name, url, options) {
  const payload = { name: name, url: String(url) };
  if (options !== undefined && options !== null) {
    payload.options = options;
  }
  const raw = await sendMessage('ext_extract', JSON.stringify(payload));
  return JSON.parse(raw);
};

const __extractors = {};

globalThis.__installExtractors = function (names) {
  for (const name of names) {
    __extractors[name] = function (url, options) {
      return __callExtractor(name, url, options);
    };
  }
};

globalThis.__ctx = { http: __http, html: __html, extractors: __extractors };

globalThis.__loadExtension = async function () {
  const module = await import('ext.js');
  const value = module.default;
  globalThis.__ext = value;
  return typeof value === 'object' && value !== null && !Array.isArray(value);
};

const __fieldString = function (ext, name) {
  const raw = ext[name];
  if (raw === undefined || raw === null) {
    return { present: false, type: typeof raw, value: null };
  }
  return { present: true, type: typeof raw, value: typeof raw === 'string' ? raw : null };
};

const __fieldNumber = function (ext, name) {
  const raw = ext[name];
  if (raw === undefined || raw === null) {
    return { present: false, type: typeof raw, value: null };
  }
  const valid = typeof raw === 'number' && Number.isFinite(raw);
  return { present: true, type: typeof raw, value: valid ? raw : null };
};

const __fieldBool = function (ext, name) {
  const raw = ext[name];
  if (raw === undefined || raw === null) {
    return { present: false, type: typeof raw, value: null };
  }
  return { present: true, type: typeof raw, value: typeof raw === 'boolean' ? raw : null };
};

const __describeLists = function (ext) {
  const raw = ext.lists;
  if (raw === undefined) {
    return { present: false, valid: true, error: null, items: [] };
  }
  if (!Array.isArray(raw)) {
    return { present: true, valid: false, error: 'lists must be an array', items: [] };
  }
  const items = [];
  for (const item of raw) {
    if (item === null || typeof item !== 'object' || Array.isArray(item)) {
      items.push({ ok: false });
      continue;
    }
    items.push({
      ok: true,
      id: typeof item.id === 'string' ? item.id : null,
      title: typeof item.title === 'string' ? item.title : null,
      fetchFn: typeof item.fetch === 'function',
    });
  }
  return { present: true, valid: true, error: null, items: items };
};

globalThis.__inspectExtension = function () {
  const ext = globalThis.__ext;
  return {
    validDefault: true,
    fields: {
      apiVersion: __fieldNumber(ext, 'apiVersion'),
      id: __fieldString(ext, 'id'),
      title: __fieldString(ext, 'title'),
      version: __fieldString(ext, 'version'),
      versionCode: __fieldNumber(ext, 'versionCode'),
      domain: __fieldString(ext, 'domain'),
      iconUrl: __fieldString(ext, 'iconUrl'),
      language: __fieldString(ext, 'language'),
      description: __fieldString(ext, 'description'),
      nsfw: __fieldBool(ext, 'nsfw'),
    },
    methods: {
      search: typeof ext.search === 'function',
      details: typeof ext.details === 'function',
      streams: typeof ext.streams === 'function',
      pages: typeof ext.pages === 'function',
      chapter: typeof ext.chapter === 'function',
    },
    lists: __describeLists(ext),
  };
};

globalThis.__invokeExtension = async function (method, argsJson) {
  const ext = globalThis.__ext;
  if (ext === null || typeof ext !== 'object') {
    throw new Error('default export must be an object');
  }
  const fn = ext[method];
  if (typeof fn !== 'function') {
    throw new Error('Extension method ' + method + ' is not available');
  }
  const args = JSON.parse(argsJson);
  const result = await fn.apply(ext, args.concat([globalThis.__ctx]));
  if (result === undefined) {
    throw new Error('Extension method ' + method + ' returned no result');
  }
  const json = JSON.stringify(result);
  if (json === undefined) {
    throw new Error('Extension method ' + method + ' returned an invalid result');
  }
  return json;
};
''';
