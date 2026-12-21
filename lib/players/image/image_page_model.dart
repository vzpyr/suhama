import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';

import '../../theme/tsuzuri_tokens.dart';

enum MangaPageKind { network, file, memory }

class MangaPageSource {
  const MangaPageSource({
    required this.id,
    required this.kind,
    required this.uri,
    this.headers = const {},
    this.bytes,
    this.aspectRatio,
  });

  const MangaPageSource.network({
    required this.id,
    required this.uri,
    this.headers = const {},
    this.aspectRatio,
  }) : kind = MangaPageKind.network,
       bytes = null;

  const MangaPageSource.file({
    required this.id,
    required this.uri,
    this.aspectRatio,
  }) : kind = MangaPageKind.file,
       headers = const {},
       bytes = null;

  const MangaPageSource.memory({
    required this.id,
    required Uint8List this.bytes,
    this.aspectRatio,
    String? label,
  }) : kind = MangaPageKind.memory,
       uri = label ?? id,
       headers = const {};

  final String id;
  final MangaPageKind kind;
  final String uri;
  final Map<String, String> headers;
  final Uint8List? bytes;
  final double? aspectRatio;
}

class ReaderChapterSource {
  const ReaderChapterSource({
    required this.label,
    required this.pages,
    this.description,
  });

  final String label;
  final List<MangaPageSource> pages;
  final String? description;
}

class ReaderSpread {
  const ReaderSpread(this.pageIndices);

  final List<int> pageIndices;

  bool get isDouble => pageIndices.length == 2;
}

List<ReaderSpread> buildSpreads({
  required int pageCount,
  required bool doublePage,
  required Map<int, double> aspectRatios,
}) {
  if (pageCount <= 0) {
    return const [];
  }
  if (!doublePage) {
    return [
      for (int i = 0; i < pageCount; i++) ReaderSpread([i]),
    ];
  }

  bool isLandscape(int index) {
    final double? ratio = aspectRatios[index];
    return ratio != null && ratio > 1.05;
  }

  final List<ReaderSpread> spreads = [];
  int index = 0;
  while (index < pageCount) {
    if (isLandscape(index)) {
      spreads.add(ReaderSpread([index]));
      index += 1;
      continue;
    }
    if (index + 1 < pageCount && !isLandscape(index + 1)) {
      spreads.add(ReaderSpread([index, index + 1]));
      index += 2;
      continue;
    }
    spreads.add(ReaderSpread([index]));
    index += 1;
  }
  return spreads;
}

const Set<String> _supportedImageExtensions = {
  '.jpg',
  '.jpeg',
  '.png',
  '.webp',
  '.gif',
  '.bmp',
};

final RegExp _naturalTokenPattern = RegExp(r'(\d+|\D+)');

int compareNaturalNames(String a, String b) {
  final List<RegExpMatch> aParts = _naturalTokenPattern
      .allMatches(a.toLowerCase())
      .toList();
  final List<RegExpMatch> bParts = _naturalTokenPattern
      .allMatches(b.toLowerCase())
      .toList();
  final int minLength = math.min(aParts.length, bParts.length);

  for (int i = 0; i < minLength; i++) {
    final String aPart = aParts[i].group(0)!;
    final String bPart = bParts[i].group(0)!;
    final int? aNum = int.tryParse(aPart);
    final int? bNum = int.tryParse(bPart);

    if (aNum != null && bNum != null) {
      final int numCompare = aNum.compareTo(bNum);
      if (numCompare != 0) {
        return numCompare;
      }
      final int lenCompare = aPart.length.compareTo(bPart.length);
      if (lenCompare != 0) {
        return lenCompare;
      }
    } else {
      final int textCompare = aPart.compareTo(bPart);
      if (textCompare != 0) {
        return textCompare;
      }
    }
  }
  return aParts.length.compareTo(bParts.length);
}

String _extensionOf(String name) {
  final int dotIndex = name.lastIndexOf('.');
  if (dotIndex < 0) {
    return '';
  }
  return name.substring(dotIndex).toLowerCase();
}

String _basenameOf(String path) {
  final String normalized = path.replaceAll('\\', '/');
  final int slashIndex = normalized.lastIndexOf('/');
  if (slashIndex < 0) {
    return normalized;
  }
  return normalized.substring(slashIndex + 1);
}

String _hashPath(String value) {
  int hash = 2166136261;
  for (final int unit in value.codeUnits) {
    hash ^= unit;
    hash = (hash * 16777619) & 0x7fffffff;
  }
  return hash.toRadixString(16);
}

Future<List<MangaPageSource>> loadCbzPages(String filePath) async {
  final File archiveFile = File(filePath);
  if (!await archiveFile.exists()) {
    throw const FileSystemException('Archive file does not exist');
  }

  final Uint8List archiveBytes = await archiveFile.readAsBytes();
  final Archive archive = ZipDecoder().decodeBytes(archiveBytes);
  final List<ArchiveFile> imageEntries = archive.files.where((entry) {
    if (!entry.isFile) {
      return false;
    }
    final String normalized = entry.name.replaceAll('\\', '/');
    if (normalized.contains('__MACOSX/')) {
      return false;
    }
    final String fileName = _basenameOf(normalized);
    if (fileName.isEmpty || fileName.startsWith('.')) {
      return false;
    }
    return _supportedImageExtensions.contains(_extensionOf(fileName));
  }).toList();

  imageEntries.sort((a, b) => compareNaturalNames(a.name, b.name));
  if (imageEntries.isEmpty) {
    return const [];
  }

  final Directory tempRoot = await getTemporaryDirectory();
  final FileStat stat = await archiveFile.stat();
  final String folderName =
      '${_hashPath(filePath)}_${stat.size}_${stat.modified.millisecondsSinceEpoch}';
  final Directory extractDir = Directory(
    '${tempRoot.path}/tsuzuri_cbz/$folderName',
  );
  if (await extractDir.exists()) {
    await extractDir.delete(recursive: true);
  }
  await extractDir.create(recursive: true);

  final List<MangaPageSource> pages = [];
  for (int i = 0; i < imageEntries.length; i++) {
    final ArchiveFile entry = imageEntries[i];
    final String ext = _extensionOf(entry.name);
    final String paddedIndex = (i + 1).toString().padLeft(4, '0');
    final File outFile = File('${extractDir.path}/page_$paddedIndex$ext');
    final Uint8List? data = entry.readBytes();
    if (data == null || data.isEmpty) {
      entry.clear();
      continue;
    }
    await outFile.writeAsBytes(data, flush: true);
    entry.clear();
    pages.add(
      MangaPageSource.file(
        id: 'cbz_${folderName}_$paddedIndex',
        uri: outFile.path,
      ),
    );
  }

  return pages;
}

Future<List<MangaPageSource>> generateSampleMangaPages({int count = 12}) async {
  final List<MangaPageSource> pages = [];
  final int safeCount = math.max(1, count);
  final int spreadIndex = safeCount >= 6 ? 5 : -1;

  for (int i = 0; i < safeCount; i++) {
    final bool isSpread = i == spreadIndex;
    final int width = isSpread ? 1800 : 900;
    final int height = isSpread ? 1200 : 1350;
    final Uint8List bytes = await _renderSamplePage(
      pageNumber: i + 1,
      totalPages: safeCount,
      width: width,
      height: height,
      isSpread: isSpread,
    );
    pages.add(
      MangaPageSource.memory(
        id: 'sample_page_${i + 1}',
        bytes: bytes,
        aspectRatio: width / height,
        label: 'Sample page ${i + 1}',
      ),
    );
  }
  return pages;
}

Future<Uint8List> _renderSamplePage({
  required int pageNumber,
  required int totalPages,
  required int width,
  required int height,
  required bool isSpread,
}) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final ui.Canvas canvas = ui.Canvas(recorder);
  final double w = width.toDouble();
  final double h = height.toDouble();

  final ui.Color paper = pageNumber.isEven
      ? TsuzuriReaderColors.paperWarm
      : TsuzuriReaderColors.paper;
  const ui.Color ink = TsuzuriReaderColors.pageInk;
  const ui.Color inkMuted = TsuzuriReaderColors.pageInkMuted;
  const ui.Color toneLight = TsuzuriReaderColors.toneLight;
  const ui.Color toneDark = TsuzuriReaderColors.toneDark;

  canvas.drawRect(ui.Rect.fromLTWH(0, 0, w, h), ui.Paint()..color = paper);

  const double outerMargin = 44;
  final ui.Rect contentRect = ui.Rect.fromLTWH(
    outerMargin,
    outerMargin,
    w - outerMargin * 2,
    h - outerMargin * 2 - 42,
  );

  final List<ui.Rect> panels = _buildPanelLayout(
    contentRect,
    pageNumber,
    isSpread,
  );

  final ui.Paint borderPaint = ui.Paint()
    ..color = ink
    ..style = ui.PaintingStyle.stroke
    ..strokeWidth = 6;

  for (int p = 0; p < panels.length; p++) {
    final ui.Rect panel = panels[p];
    final bool darkPanel = (pageNumber + p) % 4 == 0;
    final bool tonePanel = !darkPanel && (pageNumber + p) % 2 == 1;

    canvas.save();
    canvas.clipRect(panel);

    canvas.drawRect(
      panel,
      ui.Paint()
        ..color = darkPanel
            ? toneDark
            : tonePanel
            ? toneLight
            : paper,
    );

    if (p == 0 || isSpread && p == 1) {
      _drawSpeedLines(
        canvas,
        panel,
        darkPanel
            ? TsuzuriReaderColors.speedLight
            : TsuzuriReaderColors.speedDark,
        seed: pageNumber * 17 + p * 7,
      );
    } else {
      _drawHalftoneGrid(
        canvas,
        panel,
        darkPanel
            ? TsuzuriReaderColors.halftoneLight
            : TsuzuriReaderColors.halftoneDark,
        spacing: 22,
      );
    }

    if (p == 0) {
      _drawAccentDiagonal(
        canvas,
        panel,
        darkPanel
            ? TsuzuriReaderColors.accentLight
            : TsuzuriReaderColors.accentDark,
      );
    }

    canvas.restore();
    canvas.drawRect(panel, borderPaint);
  }

  final String formattedNumber = pageNumber.toString().padLeft(2, '0');
  final ui.ParagraphBuilder watermarkBuilder =
      ui.ParagraphBuilder(
          ui.ParagraphStyle(
            textAlign: ui.TextAlign.center,
            fontWeight: ui.FontWeight.w900,
          ),
        )
        ..pushStyle(
          ui.TextStyle(
            color: TsuzuriReaderColors.watermark,
            fontSize: isSpread ? 280 : 220,
            letterSpacing: -8,
          ),
        )
        ..addText(formattedNumber);

  final ui.Paragraph watermark = watermarkBuilder.build()
    ..layout(ui.ParagraphConstraints(width: contentRect.width));

  final double badgeWidth = isSpread ? 460 : 340;
  final double badgeHeight = isSpread ? 350 : 290;
  final ui.Rect badgeRect = ui.Rect.fromCenter(
    center: contentRect.center,
    width: badgeWidth,
    height: badgeHeight,
  );
  canvas.drawRRect(
    ui.RRect.fromRectAndRadius(badgeRect, TsuzuriRadii.rXxl),
    ui.Paint()..color = TsuzuriReaderColors.badgeFill,
  );
  canvas.drawRRect(
    ui.RRect.fromRectAndRadius(badgeRect, TsuzuriRadii.rXxl),
    ui.Paint()
      ..color = ink
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 6,
  );

  canvas.drawParagraph(
    watermark,
    ui.Offset(
      contentRect.left,
      contentRect.center.dy - watermark.height / 2 - (isSpread ? 18 : 10),
    ),
  );

  if (isSpread) {
    final ui.ParagraphBuilder tagBuilder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: ui.TextAlign.center,
              fontWeight: ui.FontWeight.w700,
            ),
          )
          ..pushStyle(
            ui.TextStyle(color: inkMuted, fontSize: 34, letterSpacing: 3),
          )
          ..addText('Wide spread');
    final ui.Paragraph tag = tagBuilder.build()
      ..layout(ui.ParagraphConstraints(width: badgeWidth));
    canvas.drawParagraph(
      tag,
      ui.Offset(badgeRect.left, badgeRect.bottom - tag.height - 26),
    );
  }

  final ui.ParagraphBuilder footerBuilder =
      ui.ParagraphBuilder(
          ui.ParagraphStyle(
            textAlign: ui.TextAlign.left,
            fontWeight: ui.FontWeight.w600,
          ),
        )
        ..pushStyle(ui.TextStyle(color: inkMuted, fontSize: 24))
        ..addText('Sample manga');
  final ui.Paragraph footerLeft = footerBuilder.build()
    ..layout(ui.ParagraphConstraints(width: contentRect.width * 0.6));
  canvas.drawParagraph(
    footerLeft,
    ui.Offset(outerMargin, contentRect.bottom + 14),
  );

  final ui.ParagraphBuilder counterBuilder =
      ui.ParagraphBuilder(
          ui.ParagraphStyle(
            textAlign: ui.TextAlign.right,
            fontWeight: ui.FontWeight.w700,
          ),
        )
        ..pushStyle(ui.TextStyle(color: ink, fontSize: 24))
        ..addText('$pageNumber/$totalPages');
  final ui.Paragraph footerRight = counterBuilder.build()
    ..layout(ui.ParagraphConstraints(width: contentRect.width * 0.4));
  canvas.drawParagraph(
    footerRight,
    ui.Offset(contentRect.right - footerRight.width, contentRect.bottom + 14),
  );

  final ui.Picture picture = recorder.endRecording();
  final ui.Image image = await picture.toImage(width, height);
  final ByteData? byteData = await image.toByteData(
    format: ui.ImageByteFormat.png,
  );
  image.dispose();
  picture.dispose();

  if (byteData == null) {
    throw StateError('Failed to encode sample page');
  }
  return byteData.buffer.asUint8List();
}

List<ui.Rect> _buildPanelLayout(ui.Rect bounds, int pageNumber, bool isSpread) {
  const double gutter = 18;
  if (isSpread) {
    final double leftW = (bounds.width - gutter) * 0.56;
    final double rightX = bounds.left + leftW + gutter;
    final double rightW = bounds.right - rightX;
    final double topH = (bounds.height - gutter) * 0.54;
    final double bottomY = bounds.top + topH + gutter;
    final double bottomH = bounds.bottom - bottomY;
    return [
      ui.Rect.fromLTWH(bounds.left, bounds.top, leftW, bounds.height),
      ui.Rect.fromLTWH(rightX, bounds.top, rightW, topH),
      ui.Rect.fromLTWH(rightX, bottomY, rightW, bottomH),
    ];
  }

  final int variant = pageNumber % 3;
  final double topH =
      (bounds.height - gutter * 2) * (variant == 0 ? 0.38 : 0.3);
  final double midH =
      (bounds.height - gutter * 2) * (variant == 1 ? 0.42 : 0.32);
  final double botY = bounds.top + topH + gutter + midH + gutter;
  final double botH = bounds.bottom - botY;

  if (variant == 0) {
    final double halfW = (bounds.width - gutter) * 0.5;
    return [
      ui.Rect.fromLTWH(bounds.left, bounds.top, bounds.width, topH),
      ui.Rect.fromLTWH(bounds.left, bounds.top + topH + gutter, halfW, midH),
      ui.Rect.fromLTWH(
        bounds.left + halfW + gutter,
        bounds.top + topH + gutter,
        halfW,
        midH,
      ),
      ui.Rect.fromLTWH(bounds.left, botY, bounds.width, botH),
    ];
  }

  if (variant == 1) {
    final double leftW = (bounds.width - gutter) * 0.62;
    final double rightW = bounds.width - gutter - leftW;
    return [
      ui.Rect.fromLTWH(bounds.left, bounds.top, leftW, topH),
      ui.Rect.fromLTWH(bounds.left + leftW + gutter, bounds.top, rightW, topH),
      ui.Rect.fromLTWH(
        bounds.left,
        bounds.top + topH + gutter,
        bounds.width,
        midH,
      ),
      ui.Rect.fromLTWH(bounds.left, botY, bounds.width, botH),
    ];
  }

  final double halfW = (bounds.width - gutter) * 0.5;
  return [
    ui.Rect.fromLTWH(bounds.left, bounds.top, bounds.width, topH),
    ui.Rect.fromLTWH(
      bounds.left,
      bounds.top + topH + gutter,
      bounds.width,
      midH,
    ),
    ui.Rect.fromLTWH(bounds.left, botY, halfW, botH),
    ui.Rect.fromLTWH(bounds.left + halfW + gutter, botY, halfW, botH),
  ];
}

void _drawSpeedLines(
  ui.Canvas canvas,
  ui.Rect rect,
  ui.Color color, {
  required int seed,
}) {
  final math.Random random = math.Random(seed);
  final ui.Offset origin = rect.center;
  final double outerRadius = math.max(rect.width, rect.height) * 0.85;
  final ui.Paint paint = ui.Paint()
    ..color = color
    ..strokeCap = ui.StrokeCap.round;

  for (int i = 0; i < 64; i++) {
    final double angle = (i / 64) * math.pi * 2 + random.nextDouble() * 0.05;
    final double innerFactor = 0.24 + random.nextDouble() * 0.24;
    final double innerRadius = math.min(rect.width, rect.height) * innerFactor;
    paint.strokeWidth = 1.5 + random.nextDouble() * 3.5;
    final ui.Offset start = ui.Offset(
      origin.dx + math.cos(angle) * innerRadius,
      origin.dy + math.sin(angle) * innerRadius,
    );
    final ui.Offset end = ui.Offset(
      origin.dx + math.cos(angle) * outerRadius,
      origin.dy + math.sin(angle) * outerRadius,
    );
    canvas.drawLine(start, end, paint);
  }
}

void _drawHalftoneGrid(
  ui.Canvas canvas,
  ui.Rect rect,
  ui.Color color, {
  required double spacing,
}) {
  final ui.Paint paint = ui.Paint()..color = color;
  int row = 0;
  for (double y = rect.top + spacing * 0.5; y < rect.bottom; y += spacing) {
    final double progress = ((y - rect.top) / rect.height).clamp(0.0, 1.0);
    final double radius = 1.4 + progress * 3.4;
    final double xOffset = row.isOdd ? spacing * 0.5 : 0;
    for (
      double x = rect.left + xOffset + spacing * 0.5;
      x < rect.right;
      x += spacing
    ) {
      canvas.drawCircle(ui.Offset(x, y), radius, paint);
    }
    row += 1;
  }
}

void _drawAccentDiagonal(ui.Canvas canvas, ui.Rect rect, ui.Color color) {
  final ui.Path path = ui.Path()
    ..moveTo(rect.left, rect.bottom)
    ..lineTo(rect.left + rect.width * 0.42, rect.bottom)
    ..lineTo(rect.right, rect.top)
    ..lineTo(rect.right - rect.width * 0.34, rect.top)
    ..close();
  canvas.drawPath(path, ui.Paint()..color = color);
}
