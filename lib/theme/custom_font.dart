import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:woff2/woff2.dart';

import '../core/network.dart';

const String bunnyFontsBase = 'https://fonts.bunny.net';

String bunnyFontFamilyKey(String id) => 'Bunny_${id.replaceAll('-', '_')}';

class BunnyFontInfo {
  const BunnyFontInfo({
    required this.id,
    required this.name,
    required this.category,
  });

  final String id;
  final String name;
  final String category;
}

class CustomFontService {
  CustomFontService(this._dio);

  final Dio _dio;
  final Set<String> _loadedFamilies = {};

  Future<List<BunnyFontInfo>> fetchFontList() async {
    final Response<dynamic> response = await _dio.get<dynamic>(
      '$bunnyFontsBase/list',
    );
    final Object? raw = response.data;
    final Object? decoded = raw is String ? jsonDecode(raw) : raw;
    if (decoded is! Map) {
      throw const AppNetworkException('Unexpected font list response');
    }
    final List<BunnyFontInfo> fonts = [];
    for (final MapEntry<Object?, Object?> entry in decoded.entries) {
      final Object? id = entry.key;
      final Object? value = entry.value;
      if (id is! String || value is! Map) {
        continue;
      }
      final Object? variants = value['variants'];
      final Object? styles = value['styles'];
      if (variants is! Map || !variants.containsKey('latin')) {
        continue;
      }
      if (styles is List && !styles.contains('normal')) {
        continue;
      }
      final String name = value['familyName'] is String
          ? value['familyName'] as String
          : id;
      final String category = value['category'] is String
          ? value['category'] as String
          : '';
      fonts.add(BunnyFontInfo(id: id, name: name, category: category));
    }
    fonts.sort(
      (BunnyFontInfo a, BunnyFontInfo b) =>
          a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return fonts;
  }

  Future<void> loadFont(String id) async {
    final String familyKey = bunnyFontFamilyKey(id);
    if (_loadedFamilies.contains(familyKey)) {
      return;
    }
    final Directory directory = await _fontDirectory(id);
    final List<Uint8List> cached = await _readCachedFonts(directory);
    final List<Uint8List> fonts = cached.isNotEmpty
        ? cached
        : await _downloadFont(id, directory);
    final FontLoader loader = FontLoader(familyKey);
    for (final Uint8List bytes in fonts) {
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
    _loadedFamilies.add(familyKey);
  }

  Future<Directory> _fontDirectory(String id) async {
    final Directory support = await getApplicationSupportDirectory();
    return Directory(
      '${support.path}${Platform.pathSeparator}fonts${Platform.pathSeparator}$id',
    );
  }

  Future<List<Uint8List>> _readCachedFonts(Directory directory) async {
    if (!await directory.exists()) {
      return const [];
    }
    final List<File> files = await directory
        .list()
        .where((FileSystemEntity entity) => entity is File)
        .where((FileSystemEntity entity) => entity.path.endsWith('.ttf'))
        .cast<File>()
        .toList();
    if (files.isEmpty) {
      return const [];
    }
    files.sort((File a, File b) => a.path.compareTo(b.path));
    final List<Uint8List> fonts = [];
    for (final File file in files) {
      final Uint8List bytes = await file.readAsBytes();
      if (bytes.isNotEmpty) {
        fonts.add(bytes);
      }
    }
    return fonts;
  }

  Future<List<Uint8List>> _downloadFont(String id, Directory directory) async {
    final Response<String> cssResponse = await _dio.get<String>(
      '$bunnyFontsBase/css',
      queryParameters: {'family': '$id:400,500,600,700'},
      options: Options(responseType: ResponseType.plain),
    );
    final List<CssFontFaceRule> rules = extractFontFaceRules(
      cssResponse.data ?? '',
    );
    final List<CssFontFaceRule> woff2Rules = rules
        .where(
          (CssFontFaceRule rule) =>
              rule.format?.toLowerCase() == 'woff2' &&
              (rule.src ?? '').endsWith('.woff2'),
        )
        .toList();
    final List<CssFontFaceRule> latinRules = woff2Rules
        .where((CssFontFaceRule rule) => (rule.src ?? '').contains('-latin-'))
        .toList();
    final List<CssFontFaceRule> selected = latinRules.isNotEmpty
        ? latinRules
        : woff2Rules;
    final Map<String, CssFontFaceRule> byWeight = {};
    for (final CssFontFaceRule rule in selected) {
      byWeight.putIfAbsent(rule.fontWeight, () => rule);
    }
    if (byWeight.isEmpty) {
      throw const AppNetworkException('Font files not found');
    }
    await directory.create(recursive: true);
    final List<Uint8List> fonts = [];
    for (final MapEntry<String, CssFontFaceRule> entry in byWeight.entries) {
      final String? url = entry.value.src;
      if (url == null || url.isEmpty) {
        continue;
      }
      final Response<List<int>> response = await _dio.get<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      final Uint8List raw = Uint8List.fromList(response.data ?? const []);
      if (raw.isEmpty) {
        throw const AppNetworkException('Font file was empty');
      }
      final (WoffDecodeResult result, Uint8List? sfnt) = decodeFontIfWoff(raw);
      final Uint8List? bytes = switch (result) {
        WoffDecodeResult.ok => sfnt,
        WoffDecodeResult.notWoff => raw,
        WoffDecodeResult.woff2Unsupported || WoffDecodeResult.malformed => null,
      };
      if (bytes == null) {
        throw const AppNetworkException('Font file could not be decoded');
      }
      final File file = File(
        '${directory.path}${Platform.pathSeparator}font_${entry.key}.ttf',
      );
      await file.writeAsBytes(bytes, flush: true);
      fonts.add(bytes);
    }
    return fonts;
  }
}

final customFontServiceProvider = Provider<CustomFontService>((ref) {
  return CustomFontService(createAppDio());
});

final bunnyFontsProvider = FutureProvider<List<BunnyFontInfo>>((ref) async {
  return ref.watch(customFontServiceProvider).fetchFontList();
});
