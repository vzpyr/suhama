import 'dart:typed_data';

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

typedef ReaderChapterLoader = Future<ReaderChapterSource> Function();

class ReaderChapterSource {
  const ReaderChapterSource({
    required this.label,
    required this.pages,
    this.description,
    this.load,
  });

  final String label;
  final List<MangaPageSource> pages;
  final String? description;
  final ReaderChapterLoader? load;

  bool get isLoaded => load == null;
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
