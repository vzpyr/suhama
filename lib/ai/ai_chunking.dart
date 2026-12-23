import 'ai_settings.dart';

class AiTextUnitSpec {
  const AiTextUnitSpec({
    required this.text,
    required this.separatorAfter,
    required this.label,
  });

  final String text;
  final String separatorAfter;
  final String label;
}

List<AiTextUnitSpec> buildWholeChapterAiUnits(String content) {
  final String trimmed = content.trim();
  if (trimmed.isEmpty) {
    return const [];
  }
  return [
    AiTextUnitSpec(text: trimmed, separatorAfter: '', label: 'Whole chapter'),
  ];
}

List<AiTextUnitSpec> buildChunkedAiUnits(String content, int maxChars) {
  final int limit = maxChars.clamp(aiChunkSizeMin, aiChunkSizeMax);
  final String trimmed = content.trim();
  if (trimmed.isEmpty) {
    return const [];
  }
  final List<_TextAtom> atoms = _atomizeText(trimmed);
  if (atoms.isEmpty) {
    return const [];
  }
  final List<_TextAtom> expanded = [];
  for (final _TextAtom atom in atoms) {
    expanded.addAll(_splitOversizedAtom(atom, limit));
  }
  final List<_TextAtom> chunks = _groupAtoms(expanded, limit);
  final List<AiTextUnitSpec> units = [];
  for (int i = 0; i < chunks.length; i++) {
    units.add(
      AiTextUnitSpec(
        text: chunks[i].text,
        separatorAfter: chunks[i].separatorAfter,
        label: 'Chunk ${i + 1} of ${chunks.length}',
      ),
    );
  }
  return units;
}

List<AiTextUnitSpec> buildPageAiUnits(List<String> rawPages) {
  final List<AiTextUnitSpec> units = [];
  String pendingSeparator = '';
  for (int pageIndex = 0; pageIndex < rawPages.length; pageIndex++) {
    final String raw = rawPages[pageIndex];
    if (raw.isEmpty) {
      continue;
    }
    int lead = 0;
    while (lead < raw.length && _isWhitespace(raw.codeUnitAt(lead))) {
      lead++;
    }
    int trail = raw.length;
    while (trail > lead && _isWhitespace(raw.codeUnitAt(trail - 1))) {
      trail--;
    }
    final String leading = raw.substring(0, lead);
    final String content = raw.substring(lead, trail);
    final String trailing = raw.substring(trail);
    pendingSeparator += leading;
    if (content.isEmpty) {
      pendingSeparator += trailing;
      continue;
    }
    if (units.isNotEmpty && pendingSeparator.isNotEmpty) {
      final AiTextUnitSpec previous = units.removeLast();
      units.add(
        AiTextUnitSpec(
          text: previous.text,
          separatorAfter: previous.separatorAfter + pendingSeparator,
          label: previous.label,
        ),
      );
    }
    pendingSeparator = '';
    units.add(
      AiTextUnitSpec(
        text: content,
        separatorAfter: trailing,
        label: 'Page ${pageIndex + 1}',
      ),
    );
  }
  if (units.isNotEmpty && pendingSeparator.isNotEmpty) {
    final AiTextUnitSpec previous = units.removeLast();
    units.add(
      AiTextUnitSpec(
        text: previous.text,
        separatorAfter: previous.separatorAfter + pendingSeparator,
        label: previous.label,
      ),
    );
  }
  return units;
}

class _TextAtom {
  const _TextAtom({required this.text, required this.separatorAfter});

  final String text;
  final String separatorAfter;
}

List<_TextAtom> _atomizeText(String text) {
  final List<_TextAtom> atoms = [];
  int atomStart = 0;
  int index = 0;
  while (index < text.length) {
    if (!_isWhitespace(text.codeUnitAt(index))) {
      index++;
      continue;
    }
    final int whitespaceStart = index;
    bool hasNewline = false;
    while (index < text.length && _isWhitespace(text.codeUnitAt(index))) {
      final int unit = text.codeUnitAt(index);
      if (_isNewline(unit)) {
        hasNewline = true;
      }
      index++;
    }
    final bool boundary = hasNewline || _isSentenceEndAt(text, whitespaceStart);
    if (!boundary) {
      continue;
    }
    final String raw = text.substring(atomStart, whitespaceStart).trim();
    if (raw.isNotEmpty) {
      atoms.add(
        _TextAtom(
          text: raw,
          separatorAfter: text.substring(whitespaceStart, index),
        ),
      );
    }
    atomStart = index;
  }
  if (atomStart < text.length) {
    final String raw = text.substring(atomStart).trim();
    if (raw.isNotEmpty) {
      atoms.add(_TextAtom(text: raw, separatorAfter: ''));
    }
  }
  return atoms;
}

List<_TextAtom> _splitOversizedAtom(_TextAtom atom, int limit) {
  if (atom.text.length <= limit) {
    return [atom];
  }
  final List<_TextAtom> pieces = [];
  final String text = atom.text;
  int cursor = 0;
  while (text.length - cursor > limit) {
    final int hardEnd = cursor + limit;
    int whitespaceIndex = -1;
    for (int i = hardEnd - 1; i >= cursor; i--) {
      if (_isWhitespace(text.codeUnitAt(i))) {
        whitespaceIndex = i;
        break;
      }
    }
    if (whitespaceIndex > cursor) {
      final String content = text.substring(cursor, whitespaceIndex);
      int whitespaceEnd = whitespaceIndex;
      while (whitespaceEnd < text.length &&
          _isWhitespace(text.codeUnitAt(whitespaceEnd))) {
        whitespaceEnd++;
      }
      pieces.add(
        _TextAtom(
          text: content,
          separatorAfter: text.substring(whitespaceIndex, whitespaceEnd),
        ),
      );
      cursor = whitespaceEnd;
    } else {
      pieces.add(
        _TextAtom(text: text.substring(cursor, hardEnd), separatorAfter: ''),
      );
      cursor = hardEnd;
    }
  }
  if (cursor < text.length) {
    pieces.add(
      _TextAtom(
        text: text.substring(cursor),
        separatorAfter: atom.separatorAfter,
      ),
    );
  } else if (pieces.isNotEmpty) {
    final _TextAtom last = pieces.removeLast();
    pieces.add(
      _TextAtom(
        text: last.text,
        separatorAfter: last.separatorAfter + atom.separatorAfter,
      ),
    );
  }
  return pieces;
}

List<_TextAtom> _groupAtoms(List<_TextAtom> atoms, int limit) {
  final List<_TextAtom> chunks = [];
  final List<_TextAtom> current = [];
  int currentLength = 0;

  void flush() {
    if (current.isEmpty) {
      return;
    }
    final StringBuffer buffer = StringBuffer();
    for (int i = 0; i < current.length; i++) {
      buffer.write(current[i].text);
      if (i < current.length - 1) {
        buffer.write(current[i].separatorAfter);
      }
    }
    chunks.add(
      _TextAtom(
        text: buffer.toString(),
        separatorAfter: current.last.separatorAfter,
      ),
    );
    current.clear();
    currentLength = 0;
  }

  for (final _TextAtom atom in atoms) {
    if (current.isEmpty) {
      current.add(atom);
      currentLength = atom.text.length;
      continue;
    }
    final int separatorLength = current.last.separatorAfter.length;
    final int nextLength = currentLength + separatorLength + atom.text.length;
    if (nextLength > limit) {
      flush();
      current.add(atom);
      currentLength = atom.text.length;
    } else {
      current.add(atom);
      currentLength = nextLength;
    }
  }
  flush();
  return chunks;
}

bool _isWhitespace(int codeUnit) {
  return codeUnit == 0x20 ||
      codeUnit == 0x09 ||
      codeUnit == 0x0A ||
      codeUnit == 0x0D ||
      codeUnit == 0x0B ||
      codeUnit == 0x0C ||
      codeUnit == 0xA0 ||
      codeUnit == 0x1680 ||
      codeUnit == 0x2000 ||
      codeUnit == 0x2001 ||
      codeUnit == 0x2002 ||
      codeUnit == 0x2003 ||
      codeUnit == 0x2004 ||
      codeUnit == 0x2005 ||
      codeUnit == 0x2006 ||
      codeUnit == 0x2007 ||
      codeUnit == 0x2008 ||
      codeUnit == 0x2009 ||
      codeUnit == 0x200A ||
      codeUnit == 0x2028 ||
      codeUnit == 0x2029 ||
      codeUnit == 0x202F ||
      codeUnit == 0x205F ||
      codeUnit == 0x3000;
}

bool _isNewline(int codeUnit) {
  return codeUnit == 0x0A ||
      codeUnit == 0x0D ||
      codeUnit == 0x2028 ||
      codeUnit == 0x2029;
}

bool _isSentenceEndAt(String text, int whitespaceStart) {
  int index = whitespaceStart - 1;
  while (index >= 0 && _isClosingPunctuation(text.codeUnitAt(index))) {
    index--;
  }
  if (index < 0) {
    return false;
  }
  final int codeUnit = text.codeUnitAt(index);
  return codeUnit == 0x2E ||
      codeUnit == 0x21 ||
      codeUnit == 0x3F ||
      codeUnit == 0x3002 ||
      codeUnit == 0xFF01 ||
      codeUnit == 0xFF1F ||
      codeUnit == 0x2026;
}

bool _isClosingPunctuation(int codeUnit) {
  return codeUnit == 0x22 ||
      codeUnit == 0x27 ||
      codeUnit == 0x2019 ||
      codeUnit == 0x201D ||
      codeUnit == 0x29 ||
      codeUnit == 0x5D ||
      codeUnit == 0x7D;
}
