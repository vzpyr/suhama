import 'package:material_ui/material_ui.dart';

typedef ReaderTextSourceLoader = Future<ReaderTextSource> Function();

class ReaderTextSource {
  const ReaderTextSource({
    required this.label,
    required this.content,
    this.description,
    this.load,
  });

  final String label;
  final String content;
  final String? description;
  final ReaderTextSourceLoader? load;

  bool get isLoaded => load == null;
}

class TextPageSlice {
  const TextPageSlice({
    required this.lineStart,
    required this.lineEnd,
    required this.top,
    required this.height,
  });

  final int lineStart;
  final int lineEnd;
  final double top;
  final double height;
}

class TextSpread {
  const TextSpread(this.pageIndices);

  final List<int> pageIndices;

  bool get isDouble => pageIndices.length == 2;
}

List<TextSpread> buildTextSpreads({
  required int pageCount,
  required bool twoColumns,
}) {
  if (pageCount <= 0) {
    return const [];
  }
  if (!twoColumns) {
    return [
      for (int i = 0; i < pageCount; i++) TextSpread([i]),
    ];
  }
  final List<TextSpread> spreads = [];
  for (int i = 0; i < pageCount; i += 2) {
    if (i + 1 < pageCount) {
      spreads.add(TextSpread([i, i + 1]));
    } else {
      spreads.add(TextSpread([i]));
    }
  }
  return spreads;
}

List<TextPageSlice> groupTextLines({
  required List<double> lineHeights,
  required double pageHeight,
}) {
  if (lineHeights.isEmpty) {
    return const [];
  }
  final double limit = pageHeight > 0 ? pageHeight : 0;
  final List<TextPageSlice> pages = [];
  int start = 0;
  double pageTop = 0;
  double cursor = 0;
  double used = 0;

  for (int i = 0; i < lineHeights.length; i++) {
    final double raw = lineHeights[i];
    final double height = raw.isFinite && raw > 0 ? raw : 0;
    if (used > 0 && used + height > limit) {
      pages.add(
        TextPageSlice(lineStart: start, lineEnd: i, top: pageTop, height: used),
      );
      start = i;
      pageTop = cursor;
      used = 0;
    }
    used += height;
    cursor += height;
  }

  pages.add(
    TextPageSlice(
      lineStart: start,
      lineEnd: lineHeights.length,
      top: pageTop,
      height: used,
    ),
  );
  return pages;
}

List<TextPageSlice> paginateText(
  TextPainter painter, {
  required double pageHeight,
}) {
  final List<LineMetrics> metrics = painter.computeLineMetrics();
  return groupTextLines(
    lineHeights: [for (final LineMetrics metric in metrics) metric.height],
    pageHeight: pageHeight,
  );
}

List<int> textLineStartOffsets(TextPainter painter, String text) {
  final int lineCount = painter.computeLineMetrics().length;
  final List<int> starts = [];
  int cursor = 0;
  while (starts.length < lineCount && cursor < text.length) {
    final TextRange range = painter.getLineBoundary(
      TextPosition(offset: cursor),
    );
    starts.add(range.start);
    int next = range.end;
    if (next < text.length) {
      final int unit = text.codeUnitAt(next);
      if (unit == 0x0D) {
        next++;
        if (next < text.length && text.codeUnitAt(next) == 0x0A) {
          next++;
        }
      } else if (unit == 0x0A) {
        next++;
      }
    }
    if (next <= cursor) {
      next = cursor + 1;
    }
    cursor = next;
  }
  while (starts.length < lineCount) {
    starts.add(text.length);
  }
  return starts;
}
