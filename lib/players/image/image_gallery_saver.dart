import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import '../../core/network.dart';
import 'image_page_model.dart';

const MethodChannel _galleryChannel = MethodChannel('com.vzpyr.suhama/gallery');

typedef GalleryWriteCallback = Future<void> Function({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
});

typedef GalleryImageDownloader = Future<Uint8List> Function(String url);

typedef MangaPageBytesLoader = Future<Uint8List?> Function(
  MangaPageSource page,
  int pageIndex,
);

Future<void> _defaultWriteToGallery({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
}) async {
  await _galleryChannel.invokeMethod<void>('saveImage', <String, Object>{
    'bytes': bytes,
    'fileName': fileName,
    'mimeType': mimeType,
  });
}

Future<Uint8List> _downloadImageBytes(String url) async {
  final Dio dio = createAppDio();
  final Response<List<int>> response = await dio.get<List<int>>(
    url,
    options: Options(
      responseType: ResponseType.bytes,
      headers: activeNetworkSettings.applyUserAgent(const {}),
    ),
  );
  final List<int>? data = response.data;
  if (data == null || data.isEmpty) {
    throw const AppNetworkException('Downloaded image is empty');
  }
  return Uint8List.fromList(data);
}

Future<void> saveRemoteImageToGallery({
  required String url,
  required String title,
  required String suffix,
  GalleryWriteCallback? writeToGallery,
  GalleryImageDownloader? download,
}) async {
  final String cleanUrl = url.trim();
  if (cleanUrl.isEmpty) {
    throw const AppNetworkException('Image URL unavailable');
  }
  final Uint8List bytes = await (download ?? _downloadImageBytes)(cleanUrl);
  final ({String extension, String mimeType}) format = _detectImageFormat(
    bytes,
    cleanUrl,
  );
  final GalleryWriteCallback writer = writeToGallery ?? _defaultWriteToGallery;
  final String slug = _sanitizeFileName(title);
  await writer(
    bytes: bytes,
    fileName: 'suhama_${slug}_$suffix.${format.extension}',
    mimeType: format.mimeType,
  );
}

Future<void> saveSpreadToGallery({
  required List<MangaPageSource> pages,
  required ReaderSpread spread,
  required bool isRtl,
  required String title,
  GalleryWriteCallback? writeToGallery,
  MangaPageBytesLoader? pageBytesLoader,
}) async {
  if (spread.pageIndices.isEmpty) {
    throw const AppNetworkException('No page open');
  }
  Future<Uint8List> loadPage(int pageIndex) async {
    final MangaPageSource page = pages[pageIndex];
    if (pageBytesLoader != null) {
      final Uint8List? overrideBytes = await pageBytesLoader(page, pageIndex);
      if (overrideBytes != null && overrideBytes.isNotEmpty) {
        return overrideBytes;
      }
    }
    return _loadPageBytes(page);
  }

  final GalleryWriteCallback writer = writeToGallery ?? _defaultWriteToGallery;
  final String slug = _sanitizeFileName(title);

  if (!spread.isDouble) {
    final int pageIndex = spread.pageIndices.first;
    final MangaPageSource page = pages[pageIndex];
    final Uint8List bytes = await loadPage(pageIndex);
    final ({String extension, String mimeType}) format = _detectImageFormat(
      bytes,
      page.uri,
    );
    await writer(
      bytes: bytes,
      fileName: 'suhama_${slug}_p${pageIndex + 1}.${format.extension}',
      mimeType: format.mimeType,
    );
    return;
  }

  final int leftIndex = isRtl ? spread.pageIndices[1] : spread.pageIndices[0];
  final int rightIndex = isRtl ? spread.pageIndices[0] : spread.pageIndices[1];
  final List<Uint8List> loaded = await Future.wait([
    loadPage(leftIndex),
    loadPage(rightIndex),
  ]);
  final Uint8List stitched = await stitchImagesSideBySide(loaded[0], loaded[1]);
  final int firstNumber = math.min(leftIndex, rightIndex) + 1;
  final int secondNumber = math.max(leftIndex, rightIndex) + 1;
  await writer(
    bytes: stitched,
    fileName: 'suhama_${slug}_p$firstNumber-$secondNumber.png',
    mimeType: 'image/png',
  );
}

Future<Uint8List> stitchImagesSideBySide(
  Uint8List leftBytes,
  Uint8List rightBytes,
) async {
  final ui.Codec leftCodec = await ui.instantiateImageCodec(leftBytes);
  final ui.Codec rightCodec = await ui.instantiateImageCodec(rightBytes);
  ui.Image? leftImage;
  ui.Image? rightImage;
  ui.Picture? picture;
  ui.Image? combined;
  try {
    leftImage = (await leftCodec.getNextFrame()).image;
    rightImage = (await rightCodec.getNextFrame()).image;

    final int targetHeight = math.max(leftImage.height, rightImage.height);
    final double leftWidth =
        leftImage.width * (targetHeight / leftImage.height);
    final double rightWidth =
        rightImage.width * (targetHeight / rightImage.height);
    final int totalWidth = math.max(1, (leftWidth + rightWidth).round());
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final ui.Canvas canvas = ui.Canvas(
      recorder,
      ui.Rect.fromLTWH(0, 0, totalWidth.toDouble(), targetHeight.toDouble()),
    );
    final ui.Paint paint = ui.Paint()..filterQuality = ui.FilterQuality.high;
    canvas.drawImageRect(
      leftImage,
      ui.Rect.fromLTWH(
        0,
        0,
        leftImage.width.toDouble(),
        leftImage.height.toDouble(),
      ),
      ui.Rect.fromLTWH(0, 0, leftWidth, targetHeight.toDouble()),
      paint,
    );
    canvas.drawImageRect(
      rightImage,
      ui.Rect.fromLTWH(
        0,
        0,
        rightImage.width.toDouble(),
        rightImage.height.toDouble(),
      ),
      ui.Rect.fromLTWH(leftWidth, 0, rightWidth, targetHeight.toDouble()),
      paint,
    );
    picture = recorder.endRecording();
    combined = await picture.toImage(totalWidth, targetHeight);
    final ByteData? pngData = await combined.toByteData(
      format: ui.ImageByteFormat.png,
    );
    if (pngData == null) {
      throw const AppNetworkException('Could not encode image');
    }
    return pngData.buffer.asUint8List();
  } finally {
    combined?.dispose();
    picture?.dispose();
    leftImage?.dispose();
    rightImage?.dispose();
    leftCodec.dispose();
    rightCodec.dispose();
  }
}

Future<Uint8List> _loadPageBytes(MangaPageSource page) async {
  switch (page.kind) {
    case MangaPageKind.memory:
      final Uint8List? bytes = page.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw const AppNetworkException('Page image is empty');
      }
      return bytes;
    case MangaPageKind.file:
      final File file = File(page.uri);
      if (!await file.exists()) {
        throw const AppNetworkException('Page file not found');
      }
      return file.readAsBytes();
    case MangaPageKind.network:
      final Dio dio = createAppDio();
      final Response<List<int>> response = await dio.get<List<int>>(
        page.uri,
        options: Options(
          responseType: ResponseType.bytes,
          headers: activeNetworkSettings.applyUserAgent(page.headers),
        ),
      );
      final List<int>? data = response.data;
      if (data == null || data.isEmpty) {
        throw const AppNetworkException('Downloaded image is empty');
      }
      return Uint8List.fromList(data);
  }
}

({String extension, String mimeType}) _detectImageFormat(
  Uint8List bytes,
  String uri,
) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return (extension: 'png', mimeType: 'image/png');
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return (extension: 'jpg', mimeType: 'image/jpeg');
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return (extension: 'webp', mimeType: 'image/webp');
  }
  if (bytes.length >= 6 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46) {
    return (extension: 'gif', mimeType: 'image/gif');
  }
  if (bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
    return (extension: 'bmp', mimeType: 'image/bmp');
  }

  final String lower = uri.split('?').first.toLowerCase();
  if (lower.endsWith('.png')) {
    return (extension: 'png', mimeType: 'image/png');
  }
  if (lower.endsWith('.webp')) {
    return (extension: 'webp', mimeType: 'image/webp');
  }
  if (lower.endsWith('.gif')) {
    return (extension: 'gif', mimeType: 'image/gif');
  }
  if (lower.endsWith('.bmp')) {
    return (extension: 'bmp', mimeType: 'image/bmp');
  }
  return (extension: 'jpg', mimeType: 'image/jpeg');
}

String _sanitizeFileName(String raw) {
  final String cleaned = raw
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  if (cleaned.isEmpty) {
    return 'manga';
  }
  return cleaned.length > 48 ? cleaned.substring(0, 48) : cleaned;
}
