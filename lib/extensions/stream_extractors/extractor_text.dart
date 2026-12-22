import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import 'extractor_models.dart';

String substringAfter(String value, String delimiter, [String fallback = '']) {
  final int index = value.indexOf(delimiter);
  if (index < 0) {
    return fallback;
  }
  return value.substring(index + delimiter.length);
}

String substringAfterLast(String value, String delimiter) {
  final int index = value.lastIndexOf(delimiter);
  if (index < 0) {
    return '';
  }
  return value.substring(index + delimiter.length);
}

String substringBeforeLast(
  String value,
  String delimiter, [
  String fallback = '',
]) {
  final int index = value.lastIndexOf(delimiter);
  if (index < 0) {
    return fallback;
  }
  return value.substring(0, index);
}

String substringBefore(String value, String delimiter, [String fallback = '']) {
  final int index = value.indexOf(delimiter);
  if (index < 0) {
    return fallback;
  }
  return value.substring(0, index);
}

Object? tryJsonDecode(String source) {
  try {
    return jsonDecode(source);
  } catch (_) {
    return null;
  }
}

String label(String prefix, String name, [String quality = '']) {
  final String base = quality.isEmpty ? name : '$name · $quality';
  final String trimmed = prefix.trim();
  return trimmed.isEmpty ? base : '$trimmed · $base';
}

Document parseHtml(String body) => html_parser.parse(body);

String findScript(Document document, List<String> needles) {
  for (final Element element in document.querySelectorAll('script')) {
    final String text = element.text;
    if (needles.every(text.contains)) {
      return text;
    }
  }
  return '';
}

List<ExtractorTrack> captionsFromJson(Object? parsed) {
  final List<ExtractorTrack> tracks = [];
  final Iterable<Object?> items = switch (parsed) {
    List<Object?>() => parsed,
    Map<Object?, Object?>() when parsed['tracks'] is List =>
      (parsed['tracks'] as List).cast<Object?>(),
    _ => const [],
  };
  for (final Object? item in items) {
    if (item is! Map) {
      continue;
    }
    final String kind = item['kind']?.toString().toLowerCase() ?? '';
    final Object? file = item['file'];
    if (kind != 'captions' || file is! String || file.isEmpty) {
      continue;
    }
    tracks.add(
      ExtractorTrack(
        url: file,
        label: item['label']?.toString() ?? 'Subtitles',
      ),
    );
  }
  return tracks;
}

Map<String, String> jsonHeaders({
  String? referer,
  Map<String, String> base = const {},
}) {
  final Map<String, String> headers = {...base};
  if (referer != null && referer.isNotEmpty) {
    headers['Referer'] = referer;
    final Uri? uri = Uri.tryParse(referer);
    if (uri != null) {
      headers['Origin'] = '${uri.scheme}://${uri.host}';
    }
  }
  return headers;
}

String headerValue(Map<String, String> headers, String name) {
  for (final MapEntry<String, String> entry in headers.entries) {
    if (entry.key.toLowerCase() == name.toLowerCase()) {
      return entry.value;
    }
  }
  return '';
}

Map<String, String> withHeader(
  Map<String, String> base,
  String name,
  String value,
) {
  final Map<String, String> headers = {...base};
  headers.removeWhere(
    (String key, String _) => key.toLowerCase() == name.toLowerCase(),
  );
  headers[name] = value;
  return headers;
}
