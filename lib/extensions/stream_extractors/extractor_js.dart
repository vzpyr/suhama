import 'package:flutter_qjs_next/flutter_qjs_next.dart';

String unpackJs(String script) {
  final RegExp pattern = RegExp(
    r"""\}\s*\(\s*'((?:\\.|[^'\\])*)'\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*'((?:\\.|[^'\\])*)'\.split\(\s*'\|'\s*\)""",
    dotAll: true,
  );
  final RegExpMatch? match = pattern.firstMatch(script);
  if (match == null) {
    return _unpackMarkerStyle(script);
  }
  final String payload = match.group(1)!.replaceAll(r"\'", '"');
  final int radix = int.tryParse(match.group(2)!) ?? 62;
  final List<String> dictionary = match.group(4)!.split('|');
  return _replacePackedWords(payload, radix, dictionary);
}

String _unpackMarkerStyle(String script) {
  const String startMarker = "}('";
  const String endMarker = ".split('|')";
  final int start = script.indexOf(startMarker);
  if (start < 0) {
    return script;
  }
  final int end = script.indexOf(endMarker, start);
  if (end < 0) {
    return script;
  }
  final String packed = script
      .substring(start + startMarker.length, end)
      .replaceAll(r"\'", '"');
  final int quoteComma = packed.indexOf("',");
  if (quoteComma < 0) {
    return '';
  }
  final String payload = packed.substring(0, quoteComma);
  final String rest = packed.substring(quoteComma + 2);
  final List<String> pieces = rest.split(',');
  if (pieces.length < 3) {
    return '';
  }
  final int radix = int.tryParse(pieces[0].trim()) ?? 62;
  final int firstQuote = rest.indexOf("'");
  if (firstQuote < 0) {
    return '';
  }
  final int lastQuote = rest.indexOf("'", firstQuote + 1);
  if (lastQuote < 0) {
    return '';
  }
  final List<String> dictionary = rest
      .substring(firstQuote + 1, lastQuote)
      .split('|');
  return _replacePackedWords(payload, radix, dictionary);
}

String _replacePackedWords(String payload, int radix, List<String> dictionary) {
  const String digits =
      '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
  final Map<String, int> values = {
    for (int i = 0; i < digits.length; i++) digits[i]: i,
  };
  return payload.replaceAllMapped(RegExp(r'\b[0-9A-Za-z]+\b'), (Match match) {
    final String key = match.group(0)!;
    int index = 0;
    for (final int code in key.codeUnits) {
      final int digit = values[String.fromCharCode(code)] ?? -1;
      if (digit < 0 || digit >= radix) {
        return key;
      }
      index = index * radix + digit;
    }
    if (index >= dictionary.length) {
      return key;
    }
    final String value = dictionary[index];
    return value.isEmpty ? key : value;
  });
}

String? decodeHunterJs(String script) {
  final RegExpMatch? match = RegExp(
    r"""\}\("([^"]+)",[^,]+,\s*"([^"]+)",\s*(\d+),\s*(\d+)""",
    dotAll: true,
  ).firstMatch(script);
  if (match == null) {
    return null;
  }
  final String payload = match.group(1)!;
  final String alphabet = match.group(2)!;
  final int offset = int.tryParse(match.group(3)!) ?? 0;
  final int radix = int.tryParse(match.group(4)!) ?? 10;
  final StringBuffer output = StringBuffer();
  int i = 0;
  final String delimiter = radix < alphabet.length
      ? alphabet[radix]
      : alphabet[alphabet.length - 1];
  while (i < payload.length) {
    final StringBuffer token = StringBuffer();
    while (i < payload.length && payload[i] != delimiter) {
      token.write(payload[i]);
      i++;
    }
    if (i >= payload.length) {
      break;
    }
    String value = token.toString();
    for (int j = 0; j < alphabet.length; j++) {
      final String replacement = j < _baseAlphabet.length
          ? _baseAlphabet[j]
          : '';
      value = value.replaceAll(alphabet[j], replacement);
    }
    final int decoded = _hunterBaseValue(value, radix) - offset;
    if (decoded >= 0 && decoded <= 0x10ffff) {
      output.writeCharCode(decoded);
    }
    i++;
  }
  return output.toString();
}

const String _baseAlphabet =
    '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ+/';

int _hunterBaseValue(String value, int radix) {
  int result = 0;
  int multiplier = 1;
  for (int i = value.length - 1; i >= 0; i--) {
    final int index = _baseAlphabet.indexOf(value[i]);
    if (index >= 0 && index < radix) {
      result += index * multiplier;
    }
    multiplier *= radix;
  }
  return result;
}

dynamic runJs(
  String code, {
  bool json = false,
  Duration timeout = const Duration(seconds: 5),
}) {
  final QuickJsRuntime runtime = QuickJsRuntime(
    callTimeout: timeout,
    memoryLimit: 32 * 1024 * 1024,
    webApis: const JsWebApis(
      modules: {JsWebModule.core, JsWebModule.url, JsWebModule.encoding},
    ),
  );
  try {
    runtime.eval(
      'globalThis.window = globalThis; globalThis.self = globalThis;',
    );
    if (json) {
      return runtime.evalJson(code);
    }
    return runtime.eval(code);
  } finally {
    runtime.dispose();
  }
}
