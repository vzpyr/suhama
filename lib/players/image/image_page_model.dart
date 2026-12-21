import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';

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
