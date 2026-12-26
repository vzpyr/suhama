import 'dart:convert';
import 'dart:isolate';

import 'package:flutter_qjs_next/flutter_qjs_next.dart';

import '../core/enums.dart';
import 'extension_models.dart';
import 'extension_runtime.dart';

const Map<String, String> _extractorMap = {
  'sibnetExtractor': 'sibnet',
  'okruExtractor': 'okru',
  'voeExtractor': 'voe',
  'vidBomExtractor': 'vidbom',
  'streamlareExtractor': 'streamlare',
  'sendVidExtractor': 'sendvid',
  'yourUploadExtractor': 'yourupload',
  'doodExtractor': 'doodstream',
  'streamTapeExtractor': 'streamtape',
  'mp4UploadExtractor': 'mp4upload',
  'streamWishExtractor': 'streamwish',
  'filemoonExtractor': 'filemoon',
};

const Set<String> _standardJsGlobals = {
  'AggregateError',
  'Array',
  'ArrayBuffer',
  'Atomics',
  'BigInt',
  'BigInt64Array',
  'BigUint64Array',
  'Boolean',
  'DataView',
  'Date',
  'Error',
  'EvalError',
  'FinalizationRegistry',
  'Float32Array',
  'Float64Array',
  'Function',
  'Infinity',
  'Int16Array',
  'Int32Array',
  'Int8Array',
  'Intl',
  'JSON',
  'Map',
  'Math',
  'NaN',
  'Number',
  'Object',
  'Promise',
  'Proxy',
  'RangeError',
  'ReferenceError',
  'Reflect',
  'RegExp',
  'Set',
  'SharedArrayBuffer',
  'String',
  'Symbol',
  'SyntaxError',
  'TypeError',
  'URIError',
  'Uint16Array',
  'Uint32Array',
  'Uint8Array',
  'Uint8ClampedArray',
  'WeakMap',
  'WeakRef',
  'WeakSet',
  'arguments',
  'decodeURI',
  'decodeURIComponent',
  'encodeURI',
  'encodeURIComponent',
  'escape',
  'eval',
  'globalThis',
  'isFinite',
  'isNaN',
  'parseFloat',
  'parseInt',
  'undefined',
  'unescape',
};

const Set<String> _suhamaRuntimeGlobals = {
  'TextDecoder',
  'TextEncoder',
  'URL',
  'URLSearchParams',
  'atob',
  'btoa',
  'console',
};

const Set<String> _mappedMangayomiGlobals = {
  'Client',
  'Document',
  'Element',
  'MProvider',
};

const Set<String> _allowedClientMembers = {
  'delete',
  'get',
  'head',
  'patch',
  'post',
  'put',
  'reqcopyWith',
};

const Set<String> _allowedDocumentMembers = {
  'attr',
  'body',
  'html',
  'select',
  'selectFirst',
  'text',
};

const Set<String> _allowedElementMembers = {
  'attr',
  'getDataSrc',
  'getHref',
  'getImg',
  'getSrc',
  'innerHtml',
  'select',
  'selectFirst',
  'text',
};

const Set<String> _allowedResponseMembers = {
  'body',
  'headers',
  'isRedirect',
  'persistentConnection',
  'reasonPhrase',
  'request',
  'statusCode',
};

const Set<String> _allowedFunctionalPseudos = {
  'dir',
  'is',
  'lang',
  'not',
  'nth-child',
  'nth-last-child',
  'nth-last-of-type',
  'nth-of-type',
  'where',
};

const Set<String> _jsKeywords = {
  'as',
  'async',
  'await',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'debugger',
  'default',
  'delete',
  'do',
  'else',
  'enum',
  'export',
  'extends',
  'false',
  'finally',
  'for',
  'from',
  'function',
  'get',
  'if',
  'import',
  'in',
  'instanceof',
  'let',
  'new',
  'null',
  'of',
  'return',
  'set',
  'static',
  'super',
  'switch',
  'this',
  'throw',
  'true',
  'try',
  'typeof',
  'var',
  'void',
  'while',
  'with',
  'yield',
};

class MangayomiSourceCandidate {
  const MangayomiSourceCandidate({
    required this.index,
    required this.id,
    required this.title,
    required this.domain,
    required this.version,
    required this.versionCode,
    this.baseUrl,
    this.language,
    this.iconUrl,
    this.description,
    this.nsfw = false,
  });

  final int index;
  final String id;
  final String title;
  final MediaDomain domain;
  final String version;
  final int versionCode;
  final String? baseUrl;
  final String? language;
  final String? iconUrl;
  final String? description;
  final bool nsfw;
}

class MangayomiInspectionResult {
  const MangayomiInspectionResult({
    required this.sources,
    required this.unsupportedApis,
  });

  final List<MangayomiSourceCandidate> sources;
  final List<String> unsupportedApis;
}

class MangayomiTranslationResult {
  const MangayomiTranslationResult({
    required this.candidate,
    required this.source,
    required this.suggestedFileName,
  });

  final MangayomiSourceCandidate candidate;
  final String source;
  final String suggestedFileName;
}

class MangayomiTranslator {
  const MangayomiTranslator();

  Future<MangayomiInspectionResult> inspect(String source) async {
    if (source.trim().isEmpty) {
      throw const ExtensionException('file is empty');
    }
    final List<String> unsupported = detectUnsupportedMangayomiApis(source);
    if (unsupported.isNotEmpty) {
      return MangayomiInspectionResult(
        sources: const [],
        unsupportedApis: unsupported,
      );
    }
    final List<MangayomiSourceCandidate> candidates = await _inspectInIsolate(
      source,
    );
    return MangayomiInspectionResult(
      sources: candidates,
      unsupportedApis: const [],
    );
  }

  Future<MangayomiTranslationResult> translate(
    String source, {
    int sourceIndex = 0,
    MangayomiInspectionResult? inspection,
    MediaDomain? domain,
  }) async {
    final MangayomiInspectionResult inspected =
        inspection ?? await inspect(source);
    if (inspected.unsupportedApis.isNotEmpty) {
      throw ExtensionException(
        'unsupported Mangayomi API: ${inspected.unsupportedApis.join(', ')}',
      );
    }
    if (sourceIndex < 0 || sourceIndex >= inspected.sources.length) {
      throw const ExtensionException('selected source is not available');
    }
    final MangayomiSourceCandidate candidate = inspected.sources[sourceIndex];
    final String wrapped = buildSuhamaWrapper(
      mangayomiSource: source,
      candidate: candidate,
      domain: domain,
    );
    final String slug = _fileSlug(candidate.title, candidate.id);
    return MangayomiTranslationResult(
      candidate: candidate,
      source: wrapped,
      suggestedFileName: '$slug.js',
    );
  }

  Future<List<MangayomiSourceCandidate>> _inspectInIsolate(
    String source,
  ) async {
    final String raw;
    try {
      raw = await Isolate.run<String>(() => _inspectIsolateEntry(source));
    } catch (error) {
      throw ExtensionException(cleanExtensionError(error));
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw const ExtensionException('could not inspect Mangayomi extension');
    }
    if (decoded is! Map) {
      throw const ExtensionException('could not inspect Mangayomi extension');
    }
    if (decoded['ok'] != true) {
      final Object? message = decoded['error'];
      throw ExtensionException(
        message is String && message.trim().isNotEmpty
            ? message
            : 'not a valid Mangayomi extension',
      );
    }
    final Object? list = decoded['sources'];
    if (list is! List || list.isEmpty) {
      throw const ExtensionException('no sources found in mangayomiSources');
    }
    final List<MangayomiSourceCandidate> candidates = [];
    for (int i = 0; i < list.length; i++) {
      final Object? item = list[i];
      if (item is! Map) {
        throw const ExtensionException('invalid entry in mangayomiSources');
      }
      candidates.add(_candidateFromJson(i, item));
    }
    return candidates;
  }
}

MediaDomain resolveMangayomiDomain(
  MangayomiSourceCandidate candidate,
  MediaDomain? domain,
) {
  if (domain == null || domain == candidate.domain) {
    return candidate.domain;
  }
  if (candidate.domain == MediaDomain.anime && domain == MediaDomain.tv) {
    return domain;
  }
  throw const ExtensionException(
    'selected type is not compatible with this extension',
  );
}

MangayomiSourceCandidate _candidateFromJson(
  int index,
  Map<Object?, Object?> item,
) {
  final String title = _readTrimmedString(item['name']) ?? '';
  if (title.isEmpty) {
    throw const ExtensionException('source name is required');
  }
  final MediaDomain? domain = _domainFromMangayomiSource(item);
  if (domain == null) {
    throw ExtensionException('unsupported source itemType for $title');
  }
  final String? rawId = _readIdString(item['id']);
  final String id = rawId != null && rawId.isNotEmpty
      ? 'mangayomi.$rawId'
      : 'mangayomi.${_fileSlug(title, 'source_$index')}';
  final String version = _readTrimmedString(item['version']) ?? '0.1.0';
  final int versionCode = parseMangayomiVersionCode(version);
  final String? baseUrl = _normalizeOptionalUrl(item['baseUrl']);
  final String? iconUrl = _normalizeOptionalUrl(item['iconUrl']);
  final String? language = _readTrimmedString(item['lang']);
  final String? description = _readTrimmedString(item['notes']);
  final bool nsfw = item['isNsfw'] == true;
  return MangayomiSourceCandidate(
    index: index,
    id: id,
    title: title,
    domain: domain,
    version: version,
    versionCode: versionCode,
    baseUrl: baseUrl,
    language: language,
    iconUrl: iconUrl,
    description: description,
    nsfw: nsfw,
  );
}

MediaDomain? _domainFromMangayomiSource(Map<Object?, Object?> item) {
  final Object? itemType = item['itemType'];
  if (itemType is num) {
    return switch (itemType.toInt()) {
      0 => MediaDomain.manga,
      1 => MediaDomain.anime,
      2 => MediaDomain.books,
      _ => null,
    };
  }
  if (item['isManga'] == true) {
    return MediaDomain.manga;
  }
  return null;
}

int parseMangayomiVersionCode(String version) {
  final Iterable<RegExpMatch> matches = RegExp(r'\d+').allMatches(version);
  final List<int> parts = matches
      .map((RegExpMatch m) => int.tryParse(m.group(0)!) ?? 0)
      .toList();
  if (parts.isEmpty) {
    return 1;
  }
  final int major = parts[0];
  final int minor = parts.length > 1 ? parts[1] : 0;
  final int patch = parts.length > 2 ? parts[2] : 0;
  final int code = major * 1000000 + minor * 1000 + patch;
  return code > 0 ? code : 1;
}

String? _readTrimmedString(Object? value) {
  if (value is! String) {
    return null;
  }
  final String trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String? _readIdString(Object? value) {
  if (value is int || value is num) {
    return value.toString();
  }
  return _readTrimmedString(value);
}

String? _normalizeOptionalUrl(Object? value) {
  final String? trimmed = _readTrimmedString(value);
  if (trimmed == null) {
    return null;
  }
  final Uri? uri = Uri.tryParse(trimmed);
  if (uri == null ||
      !uri.isAbsolute ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    return null;
  }
  return trimmed;
}

String _fileSlug(String title, String fallback) {
  final String cleaned = title
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  if (cleaned.isNotEmpty) {
    return cleaned;
  }
  final String cleanFallback = fallback
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return cleanFallback.isNotEmpty ? cleanFallback : 'mangayomi_extension';
}

String _inspectIsolateEntry(String source) {
  QuickJsRuntime? js;
  try {
    js = QuickJsRuntime(
      callTimeout: extensionRuntimeInspectTimeout,
      memoryLimit: extensionRuntimeMemoryLimit,
      webApis: const JsWebApis(
        modules: {JsWebModule.core, JsWebModule.url, JsWebModule.encoding},
      ),
      hostPromiseRejectionHandler: (_) {},
    );
    js.eval(_inspectPreludeJs);
    js.eval(source);
    final Object? result = js.evalJson(_inspectCheckJs);
    return jsonEncode({'ok': true, 'sources': result});
  } catch (error) {
    return jsonEncode({'ok': false, 'error': cleanExtensionError(error)});
  } finally {
    try {
      js?.dispose();
    } catch (_) {}
  }
}

const String _inspectPreludeJs = r'''
class MProvider {}
class Client {
  constructor() {}
}
class Document {
  constructor() {}
}
class Element {
  constructor() {}
}
''';

const String _inspectCheckJs = r'''
(function () {
  if (typeof mangayomiSources === 'undefined' || !Array.isArray(mangayomiSources)) {
    throw new Error('mangayomiSources array is missing');
  }
  if (mangayomiSources.length === 0) {
    throw new Error('mangayomiSources array is empty');
  }
  if (typeof DefaultExtension !== 'function') {
    throw new Error('DefaultExtension class is missing');
  }
  const instance = new DefaultExtension();
  if (!(instance instanceof MProvider)) {
    throw new Error('DefaultExtension must extend MProvider');
  }
  return mangayomiSources.map(function (item) {
    if (item === null || typeof item !== 'object') {
      return null;
    }
    return {
      name: item.name,
      id: item.id,
      lang: item.lang,
      baseUrl: item.baseUrl,
      itemType: item.itemType,
      isManga: item.isManga,
      isNsfw: item.isNsfw,
      version: item.version,
      iconUrl: item.iconUrl,
      notes: item.notes,
    };
  });
})()
''';

List<String> detectUnsupportedMangayomiApis(String source) {
  final Set<String> found = {};
  final List<_JsToken> tokens = _tokenizeJs(source);
  final Set<String> guarded = _findTypeofGuardedIdentifiers(tokens);
  final Set<String> declared = _collectDeclaredIdentifiers(tokens);
  final Set<String> allowedGlobals = {
    ..._standardJsGlobals,
    ..._suhamaRuntimeGlobals,
    ..._mappedMangayomiGlobals,
    ..._extractorMap.keys,
    ...declared,
    ...guarded,
  };

  for (int i = 0; i < tokens.length; i++) {
    final _JsToken tok = tokens[i];
    if (tok.kind != _JsTokenKind.ident) {
      continue;
    }
    if (_jsKeywords.contains(tok.value)) {
      continue;
    }
    if (_isPropertyNamePosition(tokens, i)) {
      continue;
    }
    if (_isDeclarationNamePosition(tokens, i)) {
      continue;
    }
    if (_isLabelReferencePosition(tokens, i)) {
      continue;
    }
    if (!allowedGlobals.contains(tok.value)) {
      found.add(tok.value);
    }
  }

  final Map<String, _TrackedType> fieldTypes = {};
  _collectFieldTypes(tokens, fieldTypes);
  _checkScopedMemberAccesses(tokens, fieldTypes, found);
  _checkSelectorPseudos(tokens, found);

  final List<String> sorted = found.toList()..sort();
  return sorted;
}

enum _JsTokenKind { ident, string, regex, number, punct }

enum _TrackedType { client, document, element, elementList, response }

class _JsToken {
  const _JsToken(this.kind, this.value);

  final _JsTokenKind kind;
  final String value;
}

List<_JsToken> _tokenizeJs(String source) {
  final List<_JsToken> tokens = [];
  int i = 0;
  final int len = source.length;

  bool canStartRegex() {
    if (tokens.isEmpty) {
      return true;
    }
    final _JsToken prev = tokens.last;
    if (prev.kind == _JsTokenKind.ident) {
      return const {
        'return',
        'throw',
        'case',
        'in',
        'instanceof',
        'typeof',
        'void',
        'delete',
        'new',
        'yield',
        'await',
        'else',
        'do',
      }.contains(prev.value);
    }
    if (prev.kind == _JsTokenKind.punct) {
      return !const {')', ']', '++', '--'}.contains(prev.value);
    }
    return false;
  }

  while (i < len) {
    final int ch = source.codeUnitAt(i);
    if (ch == 0x20 || ch == 0x09 || ch == 0x0A || ch == 0x0D) {
      i++;
      continue;
    }
    if (ch == 0x2F && i + 1 < len) {
      final int next = source.codeUnitAt(i + 1);
      if (next == 0x2F) {
        i += 2;
        while (i < len && source.codeUnitAt(i) != 0x0A) {
          i++;
        }
        continue;
      }
      if (next == 0x2A) {
        i += 2;
        while (i + 1 < len &&
            !(source.codeUnitAt(i) == 0x2A &&
                source.codeUnitAt(i + 1) == 0x2F)) {
          i++;
        }
        i += 2;
        continue;
      }
      if (canStartRegex()) {
        final int start = i;
        i++;
        bool inClass = false;
        while (i < len) {
          final int inner = source.codeUnitAt(i);
          if (inner == 0x5C) {
            i += 2;
            continue;
          }
          if (inner == 0x5B) {
            inClass = true;
          } else if (inner == 0x5D) {
            inClass = false;
          } else if (inner == 0x2F && !inClass) {
            i++;
            break;
          } else if (inner == 0x0A) {
            break;
          }
          i++;
        }
        while (i < len && _isIdentPart(source.codeUnitAt(i))) {
          i++;
        }
        tokens.add(_JsToken(_JsTokenKind.regex, source.substring(start, i)));
        continue;
      }
    }
    if (ch == 0x27 || ch == 0x22) {
      final int quote = ch;
      final StringBuffer buf = StringBuffer();
      i++;
      while (i < len) {
        final int inner = source.codeUnitAt(i);
        if (inner == 0x5C && i + 1 < len) {
          buf.writeCharCode(source.codeUnitAt(i + 1));
          i += 2;
          continue;
        }
        if (inner == quote) {
          i++;
          break;
        }
        buf.writeCharCode(inner);
        i++;
      }
      tokens.add(_JsToken(_JsTokenKind.string, buf.toString()));
      continue;
    }
    if (ch == 0x60) {
      final StringBuffer buf = StringBuffer();
      i++;
      while (i < len) {
        final int inner = source.codeUnitAt(i);
        if (inner == 0x5C && i + 1 < len) {
          buf.writeCharCode(source.codeUnitAt(i + 1));
          i += 2;
          continue;
        }
        if (inner == 0x60) {
          i++;
          break;
        }
        if (inner == 0x24 && i + 1 < len && source.codeUnitAt(i + 1) == 0x7B) {
          tokens.add(_JsToken(_JsTokenKind.string, buf.toString()));
          buf.clear();
          tokens.add(const _JsToken(_JsTokenKind.punct, '('));
          i += 2;
          int depth = 1;
          final int exprStart = i;
          while (i < len && depth > 0) {
            final int c = source.codeUnitAt(i);
            if (c == 0x7B) {
              depth++;
            } else if (c == 0x7D) {
              depth--;
            } else if (c == 0x27 || c == 0x22 || c == 0x60) {
              final int q = c;
              i++;
              while (i < len) {
                if (source.codeUnitAt(i) == 0x5C) {
                  i += 2;
                  continue;
                }
                if (source.codeUnitAt(i) == q) {
                  break;
                }
                i++;
              }
            }
            if (depth > 0) {
              i++;
            }
          }
          tokens.addAll(_tokenizeJs(source.substring(exprStart, i)));
          tokens.add(const _JsToken(_JsTokenKind.punct, ')'));
          if (i < len) {
            i++;
          }
          continue;
        }
        buf.writeCharCode(inner);
        i++;
      }
      tokens.add(_JsToken(_JsTokenKind.string, buf.toString()));
      continue;
    }
    if (_isDigit(ch)) {
      final int start = i;
      i++;
      while (i < len &&
          (_isIdentPart(source.codeUnitAt(i)) ||
              source.codeUnitAt(i) == 0x2E)) {
        i++;
      }
      tokens.add(_JsToken(_JsTokenKind.number, source.substring(start, i)));
      continue;
    }
    if (_isIdentStart(ch)) {
      final int start = i;
      i++;
      while (i < len && _isIdentPart(source.codeUnitAt(i))) {
        i++;
      }
      tokens.add(_JsToken(_JsTokenKind.ident, source.substring(start, i)));
      continue;
    }
    final String rest = source.substring(i);
    String? punct;
    for (final String op in const [
      '===',
      '!==',
      '...',
      '?.',
      '=>',
      '==',
      '!=',
      '<=',
      '>=',
      '&&',
      '||',
      '??',
      '++',
      '--',
      '+=',
      '-=',
      '*=',
      '/=',
      '%=',
    ]) {
      if (rest.startsWith(op)) {
        punct = op;
        break;
      }
    }
    if (punct != null) {
      tokens.add(_JsToken(_JsTokenKind.punct, punct));
      i += punct.length;
    } else {
      tokens.add(_JsToken(_JsTokenKind.punct, source[i]));
      i++;
    }
  }
  return tokens;
}

bool _isDigit(int ch) => ch >= 0x30 && ch <= 0x39;

bool _isIdentStart(int ch) =>
    (ch >= 0x61 && ch <= 0x7A) ||
    (ch >= 0x41 && ch <= 0x5A) ||
    ch == 0x5F ||
    ch == 0x24;

bool _isIdentPart(int ch) => _isIdentStart(ch) || _isDigit(ch);

Set<String> _findTypeofGuardedIdentifiers(List<_JsToken> tokens) {
  final Set<String> guarded = {};
  for (int i = 0; i + 3 < tokens.length; i++) {
    if (tokens[i].kind == _JsTokenKind.ident &&
        tokens[i].value == 'typeof' &&
        tokens[i + 1].kind == _JsTokenKind.ident &&
        tokens[i + 2].kind == _JsTokenKind.punct &&
        const {'==', '===', '!=', '!=='}.contains(tokens[i + 2].value) &&
        tokens[i + 3].kind == _JsTokenKind.string &&
        const {'function', 'undefined'}.contains(tokens[i + 3].value)) {
      guarded.add(tokens[i + 1].value);
    }
  }
  return guarded;
}

Set<String> _collectDeclaredIdentifiers(List<_JsToken> tokens) {
  final Set<String> declared = {};
  for (int i = 0; i < tokens.length; i++) {
    final _JsToken tok = tokens[i];
    if (tok.kind == _JsTokenKind.punct && tok.value == '=>') {
      if (i > 0 && tokens[i - 1].kind == _JsTokenKind.ident) {
        if (!_jsKeywords.contains(tokens[i - 1].value)) {
          declared.add(tokens[i - 1].value);
        }
      } else if (i > 0 && tokens[i - 1].value == ')') {
        final int open = _findMatchingOpen(tokens, i - 1, '(', ')');
        if (open >= 0) {
          _collectPatternBindings(tokens, open + 1, i - 1, declared);
        }
      }
      continue;
    }
    if (tok.kind != _JsTokenKind.ident) {
      continue;
    }
    switch (tok.value) {
      case 'const':
      case 'let':
      case 'var':
        i = _collectVarDeclarationBindings(tokens, i + 1, declared);
      case 'function':
        int cursor = i + 1;
        if (cursor < tokens.length && tokens[cursor].value == '*') {
          cursor++;
        }
        if (cursor < tokens.length &&
            tokens[cursor].kind == _JsTokenKind.ident &&
            !_jsKeywords.contains(tokens[cursor].value)) {
          declared.add(tokens[cursor].value);
          cursor++;
        }
        if (cursor < tokens.length && tokens[cursor].value == '(') {
          final int close = _findMatchingClose(tokens, cursor, '(', ')');
          if (close > cursor) {
            _collectPatternBindings(tokens, cursor + 1, close, declared);
          }
        }
      case 'class':
        if (i + 1 < tokens.length &&
            tokens[i + 1].kind == _JsTokenKind.ident &&
            !_jsKeywords.contains(tokens[i + 1].value)) {
          declared.add(tokens[i + 1].value);
        }
        final int brace = _findNextClassBody(tokens, i + 1);
        if (brace >= 0) {
          final int close = _findMatchingClose(tokens, brace, '{', '}');
          if (close > brace) {
            _collectClassMethodParams(tokens, brace + 1, close, declared);
          }
        }
      case 'catch':
        if (i + 1 < tokens.length && tokens[i + 1].value == '(') {
          final int close = _findMatchingClose(tokens, i + 1, '(', ')');
          if (close > i + 1) {
            _collectPatternBindings(tokens, i + 2, close, declared);
          }
        }
    }
  }
  return declared;
}

int _collectVarDeclarationBindings(
  List<_JsToken> tokens,
  int start,
  Set<String> declared,
) {
  int i = start;
  while (i < tokens.length) {
    final _JsToken tok = tokens[i];
    if (tok.kind == _JsTokenKind.ident && !_jsKeywords.contains(tok.value)) {
      declared.add(tok.value);
      i++;
    } else if (tok.value == '{' || tok.value == '[') {
      final String closeChar = tok.value == '{' ? '}' : ']';
      final int close = _findMatchingClose(tokens, i, tok.value, closeChar);
      if (close > i) {
        _collectPatternBindings(tokens, i + 1, close, declared);
        i = close + 1;
      } else {
        return start - 1;
      }
    } else {
      break;
    }
    if (i < tokens.length && tokens[i].value == '=') {
      i++;
      int paren = 0;
      int bracket = 0;
      int brace = 0;
      while (i < tokens.length) {
        final String v = tokens[i].value;
        if (v == '(') {
          paren++;
        } else if (v == ')') {
          if (paren == 0) {
            break;
          }
          paren--;
        } else if (v == '[') {
          bracket++;
        } else if (v == ']') {
          if (bracket == 0) {
            break;
          }
          bracket--;
        } else if (v == '{') {
          brace++;
        } else if (v == '}') {
          if (brace == 0) {
            break;
          }
          brace--;
        } else if (paren == 0 &&
            bracket == 0 &&
            brace == 0 &&
            (v == ',' || v == ';')) {
          break;
        }
        i++;
      }
    }
    if (i < tokens.length && tokens[i].value == ',') {
      i++;
      continue;
    }
    break;
  }
  return start - 1;
}

void _collectPatternBindings(
  List<_JsToken> tokens,
  int start,
  int end,
  Set<String> declared,
) {
  int i = start;
  bool expectBinding = true;
  int paren = 0;
  int bracket = 0;
  int brace = 0;
  while (i < end) {
    final _JsToken tok = tokens[i];
    if (tok.value == '...') {
      i++;
      continue;
    }
    if (tok.value == '{' && paren == 0 && bracket == 0 && brace == 0) {
      final int close = _findMatchingClose(tokens, i, '{', '}');
      if (close > i && close <= end) {
        _collectObjectPatternBindings(tokens, i + 1, close, declared);
        i = close + 1;
        expectBinding = false;
        continue;
      }
    }
    if (tok.value == '[' && paren == 0 && bracket == 0 && brace == 0) {
      final int close = _findMatchingClose(tokens, i, '[', ']');
      if (close > i && close <= end) {
        _collectPatternBindings(tokens, i + 1, close, declared);
        i = close + 1;
        expectBinding = false;
        continue;
      }
    }
    if (tok.value == '(') {
      paren++;
    } else if (tok.value == ')') {
      paren--;
    } else if (tok.value == '[') {
      bracket++;
    } else if (tok.value == ']') {
      bracket--;
    } else if (tok.value == '{') {
      brace++;
    } else if (tok.value == '}') {
      brace--;
    } else if (paren == 0 && bracket == 0 && brace == 0) {
      if (tok.value == ',') {
        expectBinding = true;
      } else if (tok.value == '=') {
        expectBinding = false;
      } else if (expectBinding &&
          tok.kind == _JsTokenKind.ident &&
          !_jsKeywords.contains(tok.value)) {
        declared.add(tok.value);
        expectBinding = false;
      }
    }
    i++;
  }
}

void _collectObjectPatternBindings(
  List<_JsToken> tokens,
  int start,
  int end,
  Set<String> declared,
) {
  int i = start;
  while (i < end) {
    final _JsToken tok = tokens[i];
    if (tok.value == '...') {
      i++;
      if (i < end &&
          tokens[i].kind == _JsTokenKind.ident &&
          !_jsKeywords.contains(tokens[i].value)) {
        declared.add(tokens[i].value);
        i++;
      }
      continue;
    }
    if (tok.value == ',') {
      i++;
      continue;
    }
    if (i + 1 < end && tokens[i + 1].value == ':') {
      i += 2;
      if (i < end) {
        if (tokens[i].value == '{' || tokens[i].value == '[') {
          final String closeChar = tokens[i].value == '{' ? '}' : ']';
          final int close = _findMatchingClose(
            tokens,
            i,
            tokens[i].value,
            closeChar,
          );
          if (close > i && close <= end) {
            if (tokens[i].value == '{') {
              _collectObjectPatternBindings(tokens, i + 1, close, declared);
            } else {
              _collectPatternBindings(tokens, i + 1, close, declared);
            }
            i = close + 1;
            continue;
          }
        } else if (tokens[i].kind == _JsTokenKind.ident &&
            !_jsKeywords.contains(tokens[i].value)) {
          declared.add(tokens[i].value);
        }
      }
    } else if (tok.kind == _JsTokenKind.ident &&
        !_jsKeywords.contains(tok.value)) {
      declared.add(tok.value);
    }
    int depth = 0;
    while (i < end) {
      final String v = tokens[i].value;
      if (v == '(' || v == '[' || v == '{') {
        depth++;
      } else if (v == ')' || v == ']' || v == '}') {
        depth--;
      } else if (depth == 0 && v == ',') {
        i++;
        break;
      }
      i++;
    }
  }
}

void _collectClassMethodParams(
  List<_JsToken> tokens,
  int start,
  int end,
  Set<String> declared,
) {
  int i = start;
  while (i < end) {
    if (tokens[i].value == '{') {
      final int close = _findMatchingClose(tokens, i, '{', '}');
      if (close > i) {
        i = close + 1;
        continue;
      }
    }
    if (tokens[i].kind == _JsTokenKind.ident &&
        i + 1 < end &&
        tokens[i + 1].value == '(') {
      final int close = _findMatchingClose(tokens, i + 1, '(', ')');
      if (close > i + 1 && close + 1 < end && tokens[close + 1].value == '{') {
        _collectPatternBindings(tokens, i + 2, close, declared);
        final int bodyClose = _findMatchingClose(tokens, close + 1, '{', '}');
        if (bodyClose > close + 1) {
          i = bodyClose + 1;
          continue;
        }
      }
    }
    i++;
  }
}

int _findNextClassBody(List<_JsToken> tokens, int start) {
  for (int i = start; i < tokens.length; i++) {
    if (tokens[i].value == '{') {
      return i;
    }
    if (tokens[i].value == ';') {
      return -1;
    }
  }
  return -1;
}

int _findMatchingClose(
  List<_JsToken> tokens,
  int openIndex,
  String open,
  String close,
) {
  int depth = 0;
  for (int i = openIndex; i < tokens.length; i++) {
    if (tokens[i].value == open) {
      depth++;
    } else if (tokens[i].value == close) {
      depth--;
      if (depth == 0) {
        return i;
      }
    }
  }
  return -1;
}

int _findMatchingOpen(
  List<_JsToken> tokens,
  int closeIndex,
  String open,
  String close,
) {
  int depth = 0;
  for (int i = closeIndex; i >= 0; i--) {
    if (tokens[i].value == close) {
      depth++;
    } else if (tokens[i].value == open) {
      depth--;
      if (depth == 0) {
        return i;
      }
    }
  }
  return -1;
}

bool _isPropertyNamePosition(List<_JsToken> tokens, int index) {
  if (index > 0 &&
      tokens[index - 1].kind == _JsTokenKind.punct &&
      (tokens[index - 1].value == '.' || tokens[index - 1].value == '?.')) {
    return true;
  }
  if (index + 1 < tokens.length &&
      tokens[index + 1].kind == _JsTokenKind.punct &&
      tokens[index + 1].value == ':') {
    if (index > 0 && const {'{', ',', ';'}.contains(tokens[index - 1].value)) {
      return true;
    }
  }
  if (index > 0 &&
      tokens[index - 1].kind == _JsTokenKind.ident &&
      const {
        'get',
        'set',
        'async',
        'static',
      }.contains(tokens[index - 1].value)) {
    if (index + 1 < tokens.length && tokens[index + 1].value == '(') {
      return true;
    }
  }
  if (index + 1 < tokens.length && tokens[index + 1].value == '(') {
    final int close = _findMatchingClose(tokens, index + 1, '(', ')');
    if (close > index + 1 &&
        close + 1 < tokens.length &&
        tokens[close + 1].value == '{') {
      final String prev = index > 0 ? tokens[index - 1].value : '';
      if (prev != 'function' &&
          prev != 'if' &&
          prev != 'for' &&
          prev != 'while' &&
          prev != 'switch' &&
          prev != 'catch' &&
          prev != 'with') {
        return true;
      }
    }
  }
  return false;
}

bool _isDeclarationNamePosition(List<_JsToken> tokens, int index) {
  if (index == 0) {
    return false;
  }
  final _JsToken prev = tokens[index - 1];
  return prev.kind == _JsTokenKind.ident &&
      const {
        'function',
        'class',
        'const',
        'let',
        'var',
        'catch',
      }.contains(prev.value);
}

bool _isLabelReferencePosition(List<_JsToken> tokens, int index) {
  if (index == 0) {
    return false;
  }
  final _JsToken prev = tokens[index - 1];
  return prev.kind == _JsTokenKind.ident &&
      const {'break', 'continue'}.contains(prev.value);
}

void _collectFieldTypes(
  List<_JsToken> tokens,
  Map<String, _TrackedType> fieldTypes,
) {
  for (int i = 0; i + 4 < tokens.length; i++) {
    if (tokens[i].value == 'this' &&
        tokens[i + 1].value == '.' &&
        tokens[i + 2].kind == _JsTokenKind.ident &&
        tokens[i + 3].value == '=' &&
        tokens[i + 4].value == 'new' &&
        i + 5 < tokens.length) {
      final _TrackedType? inferred = switch (tokens[i + 5].value) {
        'Client' => _TrackedType.client,
        'Document' => _TrackedType.document,
        'Element' => _TrackedType.element,
        _ => null,
      };
      if (inferred != null) {
        fieldTypes[tokens[i + 2].value] = inferred;
      }
    }
  }
}

void _checkScopedMemberAccesses(
  List<_JsToken> tokens,
  Map<String, _TrackedType> fieldTypes,
  Set<String> found,
) {
  final List<Map<String, _TrackedType?>> scopes = [{}];
  final List<Map<String, _TrackedType?>> pendingBindings = [];
  final List<int> exprScopePopAtParen = [];
  int parenDepth = 0;

  _TrackedType? lookupVar(String name) {
    for (int s = scopes.length - 1; s >= 0; s--) {
      if (scopes[s].containsKey(name)) {
        return scopes[s][name];
      }
    }
    return null;
  }

  Map<String, _TrackedType> knownVars() {
    final Map<String, _TrackedType?> flat = {};
    for (final Map<String, _TrackedType?> scope in scopes) {
      flat.addAll(scope);
    }
    final Map<String, _TrackedType> known = {};
    for (final MapEntry<String, _TrackedType?> entry in flat.entries) {
      if (entry.value != null) {
        known[entry.key] = entry.value!;
      }
    }
    return known;
  }

  void queueShadowParams(int openParen) {
    final int close = _findMatchingClose(tokens, openParen, '(', ')');
    if (close <= openParen) {
      return;
    }
    final Set<String> names = {};
    _collectPatternBindings(tokens, openParen + 1, close, names);
    if (names.isEmpty) {
      return;
    }
    final Map<String, _TrackedType?> map = {};
    for (final String name in names) {
      map[name] = null;
    }
    pendingBindings.add(map);
  }

  for (int i = 0; i < tokens.length; i++) {
    final _JsToken tok = tokens[i];
    if (tok.value == '(') {
      parenDepth++;
    } else if (tok.value == ')') {
      parenDepth--;
      while (exprScopePopAtParen.isNotEmpty &&
          exprScopePopAtParen.last > parenDepth) {
        exprScopePopAtParen.removeLast();
        if (scopes.length > 1) {
          scopes.removeLast();
        }
      }
    }
    if (tok.value == '{') {
      final Map<String, _TrackedType?> nextScope = {};
      if (pendingBindings.isNotEmpty) {
        nextScope.addAll(pendingBindings.removeLast());
      }
      scopes.add(nextScope);
      continue;
    }
    if (tok.value == '}') {
      if (scopes.length > 1) {
        scopes.removeLast();
      }
      continue;
    }
    if (tok.value == '=>' &&
        pendingBindings.isNotEmpty &&
        i + 1 < tokens.length &&
        tokens[i + 1].value != '{') {
      scopes.add(pendingBindings.removeLast());
      exprScopePopAtParen.add(parenDepth);
      continue;
    }
    if (tok.kind == _JsTokenKind.ident &&
        const {'forEach', 'map', 'filter', 'find'}.contains(tok.value) &&
        i >= 2 &&
        tokens[i - 1].value == '.' &&
        i + 1 < tokens.length &&
        tokens[i + 1].value == '(') {
      final _TrackedType? receiver = _resolveReceiverTypeBeforeDot(
        tokens,
        i - 1,
        knownVars(),
        fieldTypes,
      );
      final String? param = _firstCallbackParam(tokens, i + 1);
      if (param != null) {
        pendingBindings.add({
          param: receiver == _TrackedType.elementList
              ? _TrackedType.element
              : null,
        });
      }
    }
    if (tok.kind == _JsTokenKind.ident &&
        tok.value == 'of' &&
        i >= 1 &&
        tokens[i - 1].kind == _JsTokenKind.ident) {
      final _TrackedType? rhs = _inferExpressionType(
        tokens,
        i + 1,
        knownVars(),
        fieldTypes,
      );
      pendingBindings.add({
        tokens[i - 1].value: rhs == _TrackedType.elementList
            ? _TrackedType.element
            : null,
      });
    }
    if (tok.kind == _JsTokenKind.ident &&
        i + 1 < tokens.length &&
        tokens[i + 1].value == '(') {
      final int close = _findMatchingClose(tokens, i + 1, '(', ')');
      if (close > i + 1 &&
          close + 1 < tokens.length &&
          tokens[close + 1].value == '{') {
        final String prev = i > 0 ? tokens[i - 1].value : '';
        if (!const {'if', 'for', 'while', 'switch', 'with'}.contains(prev)) {
          queueShadowParams(i + 1);
        }
      }
    }
    if (tok.kind == _JsTokenKind.ident &&
        i + 1 < tokens.length &&
        tokens[i + 1].value == '=' &&
        !(i >= 2 &&
            tokens[i - 2].value == 'this' &&
            tokens[i - 1].value == '.')) {
      final _TrackedType? inferred = _inferExpressionType(
        tokens,
        i + 2,
        knownVars(),
        fieldTypes,
      );
      final bool isDecl =
          i > 0 &&
          tokens[i - 1].kind == _JsTokenKind.ident &&
          const {'const', 'let', 'var'}.contains(tokens[i - 1].value);
      if (isDecl || inferred != null || lookupVar(tok.value) != null) {
        scopes.last[tok.value] = inferred;
      }
    }
    if (tok.kind == _JsTokenKind.punct &&
        (tok.value == '.' || tok.value == '?.') &&
        i + 1 < tokens.length &&
        tokens[i + 1].kind == _JsTokenKind.ident) {
      final _TrackedType? receiver = _resolveReceiverTypeBeforeDot(
        tokens,
        i,
        knownVars(),
        fieldTypes,
      );
      if (receiver == null) {
        continue;
      }
      final String member = tokens[i + 1].value;
      final Set<String>? allowlist = switch (receiver) {
        _TrackedType.client => _allowedClientMembers,
        _TrackedType.document => _allowedDocumentMembers,
        _TrackedType.element => _allowedElementMembers,
        _TrackedType.response => _allowedResponseMembers,
        _TrackedType.elementList => null,
      };
      if (allowlist != null && !allowlist.contains(member)) {
        found.add('.$member');
      }
    }
  }
}

_TrackedType? _inferExpressionType(
  List<_JsToken> tokens,
  int start,
  Map<String, _TrackedType> varTypes,
  Map<String, _TrackedType> fieldTypes,
) {
  if (start >= tokens.length) {
    return null;
  }
  if (tokens[start].value == 'await') {
    return _inferExpressionType(tokens, start + 1, varTypes, fieldTypes);
  }
  if (tokens[start].value == 'new' && start + 1 < tokens.length) {
    return switch (tokens[start + 1].value) {
      'Client' => _TrackedType.client,
      'Document' => _TrackedType.document,
      'Element' => _TrackedType.element,
      _ => null,
    };
  }
  int cursor = start;
  _TrackedType? current;
  if (tokens[cursor].value == 'this' &&
      cursor + 2 < tokens.length &&
      tokens[cursor + 1].value == '.' &&
      tokens[cursor + 2].kind == _JsTokenKind.ident) {
    current = fieldTypes[tokens[cursor + 2].value];
    cursor += 3;
  } else if (tokens[cursor].kind == _JsTokenKind.ident) {
    current = varTypes[tokens[cursor].value];
    cursor += 1;
  } else {
    return null;
  }
  while (current != null &&
      cursor + 1 < tokens.length &&
      (tokens[cursor].value == '.' || tokens[cursor].value == '?.') &&
      tokens[cursor + 1].kind == _JsTokenKind.ident) {
    final String member = tokens[cursor + 1].value;
    current = _resultTypeForMember(current, member);
    cursor += 2;
    if (cursor < tokens.length && tokens[cursor].value == '(') {
      final int close = _findMatchingClose(tokens, cursor, '(', ')');
      if (close < 0) {
        break;
      }
      cursor = close + 1;
    }
  }
  return current;
}

_TrackedType? _resultTypeForMember(_TrackedType receiver, String member) {
  return switch (receiver) {
    _TrackedType.client =>
      _allowedClientMembers.contains(member) && member != 'reqcopyWith'
          ? _TrackedType.response
          : null,
    _TrackedType.document => switch (member) {
      'body' || 'selectFirst' => _TrackedType.element,
      'select' => _TrackedType.elementList,
      _ => null,
    },
    _TrackedType.element => switch (member) {
      'selectFirst' => _TrackedType.element,
      'select' => _TrackedType.elementList,
      _ => null,
    },
    _ => null,
  };
}

_TrackedType? _resolveReceiverTypeBeforeDot(
  List<_JsToken> tokens,
  int dotIndex,
  Map<String, _TrackedType> varTypes,
  Map<String, _TrackedType> fieldTypes,
) {
  if (dotIndex <= 0) {
    return null;
  }
  if (tokens[dotIndex - 1].value == ')') {
    final int open = _findMatchingOpen(tokens, dotIndex - 1, '(', ')');
    if (open >= 2 &&
        (tokens[open - 2].value == '.' || tokens[open - 2].value == '?.') &&
        tokens[open - 1].kind == _JsTokenKind.ident) {
      final _TrackedType? base = _resolveReceiverTypeBeforeDot(
        tokens,
        open - 2,
        varTypes,
        fieldTypes,
      );
      if (base != null) {
        return _resultTypeForMember(base, tokens[open - 1].value);
      }
    }
    if (open >= 2 && tokens[open - 2].value == 'new') {
      return switch (tokens[open - 1].value) {
        'Client' => _TrackedType.client,
        'Document' => _TrackedType.document,
        'Element' => _TrackedType.element,
        _ => null,
      };
    }
    return null;
  }
  if (tokens[dotIndex - 1].kind == _JsTokenKind.ident) {
    final String name = tokens[dotIndex - 1].value;
    if (dotIndex >= 3 &&
        tokens[dotIndex - 3].value == 'this' &&
        tokens[dotIndex - 2].value == '.') {
      return fieldTypes[name];
    }
    return varTypes[name];
  }
  return null;
}

String? _firstCallbackParam(List<_JsToken> tokens, int openParenIndex) {
  final int next = openParenIndex + 1;
  if (next >= tokens.length) {
    return null;
  }
  if (tokens[next].kind == _JsTokenKind.ident &&
      tokens[next].value != 'function' &&
      next + 1 < tokens.length &&
      tokens[next + 1].value == '=>') {
    return tokens[next].value;
  }
  if (tokens[next].value == '(' &&
      next + 1 < tokens.length &&
      tokens[next + 1].kind == _JsTokenKind.ident) {
    return tokens[next + 1].value;
  }
  if (tokens[next].value == 'function' &&
      next + 1 < tokens.length &&
      tokens[next + 1].value == '(' &&
      next + 2 < tokens.length &&
      tokens[next + 2].kind == _JsTokenKind.ident) {
    return tokens[next + 2].value;
  }
  return null;
}

void _checkSelectorPseudos(List<_JsToken> tokens, Set<String> found) {
  final RegExp pseudoPattern = RegExp(r':([a-zA-Z-]+)\(');
  for (int i = 0; i + 2 < tokens.length; i++) {
    if (tokens[i].kind != _JsTokenKind.ident ||
        (tokens[i].value != 'select' && tokens[i].value != 'selectFirst')) {
      continue;
    }
    if (tokens[i + 1].value != '(' ||
        tokens[i + 2].kind != _JsTokenKind.string) {
      continue;
    }
    for (final RegExpMatch match in pseudoPattern.allMatches(
      tokens[i + 2].value,
    )) {
      final String name = match.group(1)!.toLowerCase();
      if (!_allowedFunctionalPseudos.contains(name)) {
        found.add(':$name()');
      }
    }
  }
}

String buildSuhamaWrapper({
  required String mangayomiSource,
  required MangayomiSourceCandidate candidate,
  MediaDomain? domain,
}) {
  final MediaDomain effectiveDomain = resolveMangayomiDomain(candidate, domain);
  final Map<String, Object?> sourceObject = {
    'id': candidate.id,
    'name': candidate.title,
    'lang': candidate.language ?? '',
    'baseUrl': candidate.baseUrl ?? '',
    'iconUrl': candidate.iconUrl ?? '',
    'version': candidate.version,
    'isNsfw': candidate.nsfw,
    'notes': candidate.description ?? '',
  };
  final StringBuffer metadata = StringBuffer()
    ..writeln('  apiVersion: 1,')
    ..writeln('  id: ${jsonEncode(candidate.id)},')
    ..writeln('  title: ${jsonEncode(candidate.title)},')
    ..writeln('  version: ${jsonEncode(candidate.version)},')
    ..writeln('  versionCode: ${candidate.versionCode},')
    ..writeln('  domain: ${jsonEncode(effectiveDomain.name)},');
  if (candidate.iconUrl != null) {
    metadata.writeln('  iconUrl: ${jsonEncode(candidate.iconUrl)},');
  }
  if (candidate.language != null) {
    metadata.writeln('  language: ${jsonEncode(candidate.language)},');
  }
  if (candidate.description != null) {
    metadata.writeln('  description: ${jsonEncode(candidate.description)},');
  }
  metadata.writeln('  nsfw: ${candidate.nsfw ? 'true' : 'false'},');

  final String contentMethod = switch (effectiveDomain) {
    MediaDomain.anime || MediaDomain.tv =>
      '''
  async streams(entryId, ctx) {
    __activeCtx = ctx;
    const raw = await __instance.getVideoList(entryId);
    const list = Array.isArray(raw) ? raw : [];
    const sources = [];
    const subtitles = [];
    const seenSubs = {};
    for (const item of list) {
      if (!item || typeof item !== 'object') {
        continue;
      }
      const rawUrl = item.url || item.originalUrl || '';
      const url = __absUrl(rawUrl, __baseUrl);
      if (!url) {
        continue;
      }
      const source = { url: url };
      const label = __nonEmpty(item.quality) || __nonEmpty(item.label);
      if (label) {
        source.label = label;
        source.quality = label;
      }
      const headers = __normalizeHeaders(item.headers);
      if (Object.keys(headers).length > 0) {
        source.headers = headers;
      }
      sources.push(source);
      if (Array.isArray(item.subtitles)) {
        for (const sub of item.subtitles) {
          if (!sub || typeof sub !== 'object') {
            continue;
          }
          const subUrl = __absUrl(sub.url || sub.file || '', __baseUrl);
          if (!subUrl || seenSubs[subUrl]) {
            continue;
          }
          seenSubs[subUrl] = true;
          const mappedSub = { url: subUrl };
          const subLabel = __nonEmpty(sub.label);
          const subLang = __nonEmpty(sub.language) || __nonEmpty(sub.lang);
          if (subLabel) {
            mappedSub.label = subLabel;
          }
          if (subLang) {
            mappedSub.language = subLang;
          }
          subtitles.push(mappedSub);
        }
      }
    }
    return { sources: sources, subtitles: subtitles };
  },''',
    MediaDomain.manga =>
      '''
  async pages(entryId, ctx) {
    __activeCtx = ctx;
    const raw = await __instance.getPageList(entryId);
    const list = Array.isArray(raw) ? raw : [];
    const pages = [];
    for (const item of list) {
      if (typeof item === 'string') {
        const url = __absUrl(item, __baseUrl);
        if (url) {
          pages.push({ url: url });
        }
        continue;
      }
      if (!item || typeof item !== 'object') {
        continue;
      }
      const url = __absUrl(item.url || '', __baseUrl);
      if (!url) {
        continue;
      }
      const page = { url: url };
      const headers = __normalizeHeaders(item.headers);
      if (Object.keys(headers).length > 0) {
        page.headers = headers;
      }
      pages.push(page);
    }
    return { pages: pages };
  },''',
    MediaDomain.books =>
      '''
  async chapter(entryId, ctx) {
    __activeCtx = ctx;
    const html = await __instance.getHtmlContent('', entryId);
    let cleaned = typeof html === 'string' ? html : String(html || '');
    try {
      const next = await __instance.cleanHtmlContent(cleaned);
      if (typeof next === 'string') {
        cleaned = next;
      }
    } catch (_) {}
    return { content: ctx.html.toText(cleaned) };
  },''',
  };

  return '''
const __selectedSource = ${jsonEncode(sourceObject)};
const __baseUrl = ${jsonEncode(candidate.baseUrl ?? '')};
let __activeCtx = null;

$_runtimeShimJs

$mangayomiSource

const __instance = new DefaultExtension();

const __lists = [
  {
    id: 'popular',
    title: 'Popular',
    async fetch(page, ctx) {
      __activeCtx = ctx;
      return __mapPagedResult(await __instance.getPopular(page));
    },
  },
];
if (__instance.supportsLatest) {
  __lists.push({
    id: 'latest',
    title: 'Latest',
    async fetch(page, ctx) {
      __activeCtx = ctx;
      return __mapPagedResult(await __instance.getLatestUpdates(page));
    },
  });
}

export default {
$metadata  lists: __lists,
  async search(query, page, ctx) {
    __activeCtx = ctx;
    return __mapPagedResult(await __instance.search(query, page, []));
  },
  async details(id, ctx) {
    __activeCtx = ctx;
    const raw = await __instance.getDetail(id);
    const data = raw && typeof raw === 'object' ? raw : {};
    const detailId = __nonEmpty(String(data.link || '')) || String(id);
    const title = __nonEmpty(String(data.name || '')) || detailId;
    const rawEntries = (Array.isArray(data.chapters)
      ? data.chapters
      : Array.isArray(data.episodes)
      ? data.episodes
      : []
    )
      .slice()
      .reverse();
    const entries = [];
    for (const entry of rawEntries) {
      if (!entry || typeof entry !== 'object') {
        continue;
      }
      const entryId = __nonEmpty(String(entry.url || entry.link || ''));
      const entryTitle = __nonEmpty(String(entry.name || entry.title || ''));
      if (!entryId || !entryTitle) {
        continue;
      }
      const mapped = { id: entryId, title: entryTitle };
      if (typeof entry.number === 'number' && Number.isInteger(entry.number)) {
        mapped.number = entry.number;
      }
      if (typeof entry.season === 'number' && Number.isInteger(entry.season)) {
        mapped.season = entry.season;
      }
      const airDate = __parseAirDate(entry.dateUpload);
      if (airDate) {
        mapped.airDate = airDate;
      }
      entries.push(mapped);
    }
    const detail = { id: detailId, title: title, entries: entries };
    const cover = __absUrl(data.imageUrl || data.coverUrl || '', __baseUrl);
    if (cover) {
      detail.coverUrl = cover;
    }
    const description = __nonEmpty(data.description);
    if (description) {
      detail.description = description;
    }
    if (Array.isArray(data.genre)) {
      detail.genres = data.genre.filter(function (g) {
        return typeof g === 'string' && g.trim().length > 0;
      });
    }
    const status = __parseStatus(data.status);
    if (status) {
      detail.status = status;
    }
    return detail;
  },
$contentMethod
};
''';
}

const String _runtimeShimJs = r'''
if (typeof String.prototype.substringAfter !== 'function') {
  String.prototype.substringAfter = function (pattern) {
    const startIndex = this.indexOf(pattern);
    if (startIndex === -1) return this.substring(0);
    return this.substring(startIndex + pattern.length);
  };
}
if (typeof String.prototype.substringAfterLast !== 'function') {
  String.prototype.substringAfterLast = function (pattern) {
    return this.split(pattern).pop();
  };
}
if (typeof String.prototype.substringBefore !== 'function') {
  String.prototype.substringBefore = function (pattern) {
    const endIndex = this.indexOf(pattern);
    if (endIndex === -1) return this.substring(0);
    return this.substring(0, endIndex);
  };
}
if (typeof String.prototype.substringBeforeLast !== 'function') {
  String.prototype.substringBeforeLast = function (pattern) {
    const endIndex = this.lastIndexOf(pattern);
    if (endIndex === -1) return this.substring(0);
    return this.substring(0, endIndex);
  };
}
if (typeof String.prototype.substringBetween !== 'function') {
  String.prototype.substringBetween = function (left, right) {
    const index = this.indexOf(left);
    if (index === -1) return '';
    const leftIndex = index + left.length;
    const rightIndex = this.indexOf(right, leftIndex);
    if (rightIndex === -1) return '';
    return this.substring(leftIndex, rightIndex);
  };
}

function __nonEmpty(value) {
  if (typeof value !== 'string') {
    return null;
  }
  const trimmed = value.trim();
  return trimmed.length > 0 ? trimmed : null;
}

function __normalizeHeaders(raw) {
  const out = {};
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
    return out;
  }
  for (const key of Object.keys(raw)) {
    const trimmedKey = String(key).trim();
    const value = raw[key];
    if (!trimmedKey || value === undefined || value === null) {
      continue;
    }
    out[trimmedKey] = String(value);
  }
  return out;
}

function __hasHeader(headers, name) {
  const target = name.toLowerCase();
  for (const key of Object.keys(headers)) {
    if (key.toLowerCase() === target) {
      return headers[key];
    }
  }
  return null;
}

function __serializeBody(body, headers) {
  if (body === undefined || body === null) {
    return undefined;
  }
  if (typeof body === 'string') {
    return body;
  }
  const contentType = String(__hasHeader(headers, 'content-type') || '').toLowerCase();
  if (contentType.indexOf('application/json') !== -1 || Array.isArray(body)) {
    return JSON.stringify(body);
  }
  if (typeof body === 'object') {
    const params = new URLSearchParams();
    for (const key of Object.keys(body)) {
      const value = body[key];
      if (value !== undefined && value !== null) {
        params.append(key, String(value));
      }
    }
    return params.toString();
  }
  return String(body);
}

function __absUrl(raw, base) {
  if (typeof raw !== 'string') {
    return null;
  }
  const trimmed = raw.trim();
  if (!trimmed) {
    return null;
  }
  if (/^https?:\/\//i.test(trimmed)) {
    return trimmed;
  }
  if (trimmed.indexOf('//') === 0) {
    return 'https:' + trimmed;
  }
  if (!base) {
    return null;
  }
  try {
    const resolved = new URL(trimmed, base).toString();
    return /^https?:\/\//i.test(resolved) ? resolved : null;
  } catch (_) {
    return null;
  }
}

function __matchFirst(html, pattern) {
  const match = String(html || '').match(pattern);
  return match && match[1] ? match[1] : '';
}

function __parseStatus(value) {
  if (typeof value === 'string') {
    return __nonEmpty(value);
  }
  if (typeof value !== 'number') {
    return null;
  }
  switch (value) {
    case 0:
      return 'Ongoing';
    case 1:
      return 'Completed';
    case 2:
      return 'On hiatus';
    case 3:
      return 'Canceled';
    case 4:
      return 'Finished';
    default:
      return null;
  }
}

function __parseAirDate(raw) {
  if (raw === undefined || raw === null || raw === '') {
    return null;
  }
  const numeric = typeof raw === 'number' ? raw : Number(raw);
  if (Number.isFinite(numeric) && numeric > 0) {
    const date = new Date(numeric);
    if (!Number.isNaN(date.getTime())) {
      return date.toISOString();
    }
  }
  if (typeof raw === 'string') {
    const date = new Date(raw.trim());
    if (!Number.isNaN(date.getTime())) {
      return date.toISOString();
    }
  }
  return null;
}

function __mapPagedResult(raw) {
  const list = raw && Array.isArray(raw.list) ? raw.list : [];
  const items = [];
  for (const item of list) {
    if (!item || typeof item !== 'object') {
      continue;
    }
    const id = __nonEmpty(String(item.link || item.url || ''));
    const title = __nonEmpty(String(item.name || item.title || ''));
    if (!id || !title) {
      continue;
    }
    const mapped = { id: id, title: title };
    const cover = __absUrl(item.imageUrl || item.coverUrl || '', __baseUrl);
    if (cover) {
      mapped.coverUrl = cover;
    }
    const description = __nonEmpty(item.description);
    if (description) {
      mapped.description = description;
    }
    items.push(mapped);
  }
  return {
    items: items,
    hasMore: Boolean(raw && raw.hasNextPage),
  };
}

function __mapVideos(result, fallbackQuality) {
  if (!result || !Array.isArray(result.sources)) {
    return [];
  }
  const subtitles = Array.isArray(result.subtitles)
    ? result.subtitles.map(function (sub) {
        return {
          file: sub.url,
          label: sub.label || sub.language || 'Subtitle',
        };
      })
    : [];
  return result.sources.map(function (source) {
    return {
      url: source.url,
      originalUrl: source.url,
      quality: source.label || source.quality || fallbackQuality || '',
      headers: source.headers || {},
      subtitles: subtitles,
    };
  });
}

class MProvider {
  get source() {
    return __selectedSource;
  }
  get supportsLatest() {
    return false;
  }
  getHeaders(url) {
    return {};
  }
  async getPopular(page) {
    return { list: [], hasNextPage: false };
  }
  async getLatestUpdates(page) {
    return { list: [], hasNextPage: false };
  }
  async search(query, page, filters) {
    return { list: [], hasNextPage: false };
  }
  async getDetail(url) {
    return {};
  }
  async getPageList(url) {
    return [];
  }
  async getVideoList(url) {
    return [];
  }
  async getHtmlContent(name, url) {
    return '';
  }
  async cleanHtmlContent(html) {
    return html;
  }
  getFilterList() {
    return [];
  }
  getSourcePreferences() {
    return [];
  }
}

class Client {
  constructor(reqcopyWith) {
    this.reqcopyWith = reqcopyWith;
  }
  async _send(method, url, headers, body) {
    if (!__activeCtx) {
      throw new Error('HTTP context is not available');
    }
    const normalizedHeaders = __normalizeHeaders(headers);
    const request = {
      url: String(url),
      method: method,
      headers: normalizedHeaders,
    };
    const serialized = __serializeBody(body, normalizedHeaders);
    if (serialized !== undefined) {
      request.body = serialized;
    }
    const res = await __activeCtx.http.request(request);
    return {
      body: res.body,
      headers: res.headers,
      statusCode: res.status,
      isRedirect: false,
      persistentConnection: false,
      reasonPhrase: '',
      request: {
        url: res.url,
        method: method,
        headers: normalizedHeaders,
      },
    };
  }
  head(url, headers) {
    return this._send('HEAD', url, headers, undefined);
  }
  get(url, headers) {
    return this._send('GET', url, headers, undefined);
  }
  post(url, headers, body) {
    return this._send('POST', url, headers, body);
  }
  put(url, headers, body) {
    return this._send('PUT', url, headers, body);
  }
  delete(url, headers, body) {
    return this._send('DELETE', url, headers, body);
  }
  patch(url, headers, body) {
    return this._send('PATCH', url, headers, body);
  }
}

class Element {
  constructor(node) {
    this.__node = node || null;
  }
  get text() {
    return this.__node ? this.__node.text() : '';
  }
  get innerHtml() {
    return this.__node ? this.__node.html() : '';
  }
  get getHref() {
    if (!this.__node) {
      return '';
    }
    return this.__node.attr('href') || __matchFirst(this.__node.html(), /href\s*=\s*["']([^"']+)["']/i);
  }
  get getSrc() {
    if (!this.__node) {
      return '';
    }
    return this.__node.attr('src') || __matchFirst(this.__node.html(), /src\s*=\s*["']([^"']+)["']/i);
  }
  get getDataSrc() {
    if (!this.__node) {
      return '';
    }
    return this.__node.attr('data-src') || __matchFirst(this.__node.html(), /data-src\s*=\s*["']([^"']+)["']/i);
  }
  get getImg() {
    if (!this.__node) {
      return '';
    }
    return this.__node.attr('data-src') || this.__node.attr('src') || __matchFirst(this.__node.html(), /<img[^>]+src\s*=\s*["']([^"']+)["']/i);
  }
  attr(name) {
    if (!this.__node) {
      return '';
    }
    const value = this.__node.attr(String(name));
    return value === null || value === undefined ? '' : value;
  }
  select(selector) {
    if (!this.__node) {
      return [];
    }
    return this.__node.select(String(selector)).map(function (node) {
      return new Element(node);
    });
  }
  selectFirst(selector) {
    if (!this.__node) {
      return new Element(null);
    }
    return new Element(this.__node.selectFirst(String(selector)));
  }
}

class Document {
  constructor(html) {
    this.html = String(html || '');
    this.__doc = __activeCtx ? __activeCtx.html.parse(this.html) : null;
  }
  get body() {
    if (!this.__doc) {
      return new Element(null);
    }
    const body = this.__doc.selectFirst('body');
    return new Element(body || this.__doc);
  }
  get text() {
    return __activeCtx ? __activeCtx.html.toText(this.html) : '';
  }
  select(selector) {
    if (!this.__doc) {
      return [];
    }
    return this.__doc.select(String(selector)).map(function (node) {
      return new Element(node);
    });
  }
  selectFirst(selector) {
    if (!this.__doc) {
      return new Element(null);
    }
    return new Element(this.__doc.selectFirst(String(selector)));
  }
  attr(name) {
    return '';
  }
}

async function sibnetExtractor(url, prefix) {
  return __mapVideos(await __activeCtx.extractors.sibnet(url, { prefix: prefix || '' }), prefix);
}
async function okruExtractor(url) {
  return __mapVideos(await __activeCtx.extractors.okru(url), '');
}
async function voeExtractor(url, quality) {
  return __mapVideos(await __activeCtx.extractors.voe(url, { prefix: quality || '' }), quality);
}
async function vidBomExtractor(url) {
  return __mapVideos(await __activeCtx.extractors.vidbom(url), '');
}
async function streamlareExtractor(url, prefix, suffix) {
  return __mapVideos(await __activeCtx.extractors.streamlare(url, { prefix: prefix || '', suffix: suffix || '' }), prefix);
}
async function sendVidExtractor(url, headers, prefix) {
  return __mapVideos(await __activeCtx.extractors.sendvid(url, { headers: __normalizeHeaders(headers), prefix: prefix || '' }), prefix);
}
async function yourUploadExtractor(url, headers, name, prefix) {
  return __mapVideos(await __activeCtx.extractors.yourupload(url, { headers: __normalizeHeaders(headers), name: name || '', prefix: prefix || '' }), prefix);
}
async function doodExtractor(url, quality) {
  return __mapVideos(await __activeCtx.extractors.doodstream(url, { quality: quality || '' }), quality);
}
async function streamTapeExtractor(url, quality) {
  return __mapVideos(await __activeCtx.extractors.streamtape(url, { quality: quality || '' }), quality);
}
async function mp4UploadExtractor(url, headers, prefix, suffix) {
  return __mapVideos(await __activeCtx.extractors.mp4upload(url, { headers: __normalizeHeaders(headers), prefix: prefix || '', suffix: suffix || '' }), prefix);
}
async function streamWishExtractor(url, prefix) {
  return __mapVideos(await __activeCtx.extractors.streamwish(url, { prefix: prefix || '' }), prefix);
}
async function filemoonExtractor(url, prefix, suffix) {
  return __mapVideos(await __activeCtx.extractors.filemoon(url, { prefix: prefix || '' }), prefix);
}
''';
