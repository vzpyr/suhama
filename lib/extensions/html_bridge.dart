import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

class HtmlBridgeException implements Exception {
  const HtmlBridgeException(this.message);

  final String message;

  @override
  String toString() => message;
}

class HtmlBridge {
  final Map<int, dom.Node> _nodes = {};
  int _nextId = 1;

  String handle(Object? payload) {
    final Map<Object?, Object?> request = _decodeRequest(payload);
    final Object? op = request['op'];
    if (op is! String) {
      throw const HtmlBridgeException('invalid HTML request');
    }
    switch (op) {
      case 'parse':
        final Object? html = request['html'];
        if (html is! String) {
          throw const HtmlBridgeException('HTML input must be a string');
        }
        return jsonEncode(_store(html_parser.parse(html)));
      case 'toText':
        final Object? html = request['html'];
        if (html is! String) {
          throw const HtmlBridgeException('HTML input must be a string');
        }
        final dom.Document document = html_parser.parse(html);
        return jsonEncode(
          nodePlainText(document.body ?? document.documentElement ?? document),
        );
      case 'select':
        final dom.Node node = _requireNode(request['id']);
        final String selector = _requireSelector(request['selector']);
        return jsonEncode(_selectAll(node, selector));
      case 'selectFirst':
        final dom.Node node = _requireNode(request['id']);
        final String selector = _requireSelector(request['selector']);
        final dom.Element? element = _selectFirst(node, selector);
        return jsonEncode(element == null ? null : _store(element));
      case 'text':
        final dom.Node node = _requireNode(request['id']);
        final dom.Node target = node is dom.Document
            ? (node.body ?? node.documentElement ?? node)
            : node;
        return jsonEncode(nodePlainText(target));
      case 'attr':
        final dom.Node node = _requireNode(request['id']);
        if (node is! dom.Element) {
          return jsonEncode(null);
        }
        final Object? name = request['name'];
        if (name is! String) {
          throw const HtmlBridgeException('attribute name must be a string');
        }
        final String key = name.trim();
        final String? value =
            node.attributes[key] ?? node.attributes[key.toLowerCase()];
        return jsonEncode(value);
      case 'html':
        final dom.Node node = _requireNode(request['id']);
        if (node is dom.Element) {
          return jsonEncode(node.innerHtml);
        }
        if (node is dom.Document) {
          return jsonEncode(node.outerHtml);
        }
        return jsonEncode(node.toString());
      default:
        throw HtmlBridgeException('unknown HTML operation $op');
    }
  }

  Map<Object?, Object?> _decodeRequest(Object? payload) {
    Object? decoded = payload;
    if (payload is String) {
      try {
        decoded = jsonDecode(payload);
      } catch (_) {
        throw const HtmlBridgeException('invalid HTML request');
      }
    }
    if (decoded is! Map) {
      throw const HtmlBridgeException('invalid HTML request');
    }
    return decoded;
  }

  int _store(dom.Node node) {
    final int id = _nextId++;
    _nodes[id] = node;
    return id;
  }

  dom.Node _requireNode(Object? rawId) {
    if (rawId is! int) {
      throw const HtmlBridgeException('invalid HTML handle');
    }
    final dom.Node? node = _nodes[rawId];
    if (node == null) {
      throw const HtmlBridgeException('invalid HTML handle');
    }
    return node;
  }

  String _requireSelector(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) {
      throw const HtmlBridgeException('selector must be a non-empty string');
    }
    return raw.trim();
  }

  List<int> _selectAll(dom.Node node, String selector) {
    try {
      final List<dom.Element> elements = switch (node) {
        dom.Document() => node.querySelectorAll(selector),
        dom.Element() => node.querySelectorAll(selector),
        _ => throw const HtmlBridgeException(
          'cannot select from this HTML node',
        ),
      };
      return [for (final dom.Element element in elements) _store(element)];
    } on HtmlBridgeException {
      rethrow;
    } catch (_) {
      throw HtmlBridgeException('invalid selector $selector');
    }
  }

  dom.Element? _selectFirst(dom.Node node, String selector) {
    try {
      return switch (node) {
        dom.Document() => node.querySelector(selector),
        dom.Element() => node.querySelector(selector),
        _ => throw const HtmlBridgeException(
          'cannot select from this HTML node',
        ),
      };
    } on HtmlBridgeException {
      rethrow;
    } catch (_) {
      throw HtmlBridgeException('invalid selector $selector');
    }
  }
}

String htmlToPlainText(String html) {
  final dom.Document document = html_parser.parse(html);
  return nodePlainText(document.body ?? document.documentElement ?? document);
}

String nodePlainText(dom.Node node) {
  final _PlainTextWriter writer = _PlainTextWriter();
  _writeNode(node, writer);
  return writer.finish();
}

const Set<String> _skipTags = {
  'script',
  'style',
  'noscript',
  'template',
  'head',
  'svg',
  'canvas',
  'iframe',
};

const Set<String> _paragraphTags = {
  'p',
  'div',
  'section',
  'article',
  'blockquote',
  'pre',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'ul',
  'ol',
  'dl',
  'table',
  'figure',
  'figcaption',
  'header',
  'footer',
  'main',
  'aside',
  'nav',
  'form',
  'fieldset',
  'address',
};

const Set<String> _lineTags = {
  'li',
  'tr',
  'dt',
  'dd',
  'hr',
  'option',
  'caption',
};

void _writeNode(dom.Node node, _PlainTextWriter writer) {
  if (node is dom.Text) {
    writer.text(node.data);
    return;
  }
  if (node is dom.Element) {
    final String tag = node.localName?.toLowerCase() ?? '';
    if (_skipTags.contains(tag)) {
      return;
    }
    if (tag == 'br') {
      writer.breakLine(1);
      return;
    }
    final bool paragraph = _paragraphTags.contains(tag);
    final bool line = _lineTags.contains(tag);
    if (paragraph) {
      writer.breakLine(2);
    } else if (line) {
      writer.breakLine(1);
    }
    for (final dom.Node child in node.nodes) {
      _writeNode(child, writer);
    }
    if (paragraph) {
      writer.breakLine(2);
    } else if (line) {
      writer.breakLine(1);
    }
    return;
  }
  if (node is dom.Document || node is dom.DocumentFragment) {
    for (final dom.Node child in node.nodes) {
      _writeNode(child, writer);
    }
  }
}

class _PlainTextWriter {
  final StringBuffer _buffer = StringBuffer();
  int _trailingNewlines = 0;

  void text(String raw) {
    if (raw.isEmpty) {
      return;
    }
    final String collapsed = raw.replaceAll(RegExp(r'[ \t\r\n\f]+'), ' ');
    if (collapsed.trim().isEmpty && _trailingNewlines > 0) {
      return;
    }
    _buffer.write(collapsed);
    _trailingNewlines = 0;
  }

  void breakLine(int count) {
    while (_trailingNewlines < count) {
      _buffer.write('\n');
      _trailingNewlines += 1;
    }
  }

  String finish() {
    final String raw = _buffer.toString().replaceAll('\r\n', '\n');
    final List<String> lines = raw.split('\n').map((String line) {
      return line.replaceAll(RegExp(r'[ \t\f\v]+'), ' ').trim();
    }).toList();
    final List<String> output = [];
    for (final String line in lines) {
      if (line.isEmpty) {
        if (output.isNotEmpty && output.last.isNotEmpty) {
          output.add('');
        }
      } else {
        output.add(line);
      }
    }
    while (output.isNotEmpty && output.last.isEmpty) {
      output.removeLast();
    }
    return output.join('\n');
  }
}
