import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:woff2/woff2.dart';

import '../core/network.dart';
import '../storage/data_paths.dart';

const String bunnyFontsBase = 'https://fonts.bunny.net';

String bunnyFontFamilyKey(String id) => 'Bunny_${id.replaceAll('-', '_')}';

String bunnyPreviewFamilyKey(String id) =>
    'BunnyPreview_${id.replaceAll('-', '_')}';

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
  final Set<String> _loadedPreviewFamilies = {};
  final Map<String, Future<void>> _previewFutures = {};
  Future<void> _previewQueue = Future<void>.value();

  bool isLoaded(String id) =>
      id.isEmpty || _loadedFamilies.contains(bunnyFontFamilyKey(id));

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

  Future<void> loadPreview(String id) {
    final String familyKey = bunnyPreviewFamilyKey(id);
    if (_loadedPreviewFamilies.contains(familyKey)) {
      return Future<void>.value();
    }
    return _previewFutures.putIfAbsent(id, () {
      final Future<void> task = _previewQueue.then((_) => _loadPreviewNow(id));
      _previewQueue = task.catchError((_) {});
      return task;
    });
  }

  Future<void> _loadPreviewNow(String id) async {
    final String familyKey = bunnyPreviewFamilyKey(id);
    if (_loadedPreviewFamilies.contains(familyKey)) {
      return;
    }
    final Directory directory = await _fontDirectory(id);
    final Map<int, Uint8List> cached = await _readCachedFontMap(directory);
    Uint8List? regular = cached[400];
    if (regular == null) {
      final Map<int, CssFontFaceRule> rules = await _fetchRules(id, '400');
      final CssFontFaceRule? rule = rules[400];
      if (rule == null) {
        throw const AppNetworkException('Font files not found');
      }
      regular = await _downloadRule(rule);
      await _writeCachedFont(directory, 400, regular);
    }
    await _register(familyKey, [regular]);
    _loadedPreviewFamilies.add(familyKey);
  }

  Future<void> loadFont(String id) async {
    final String familyKey = bunnyFontFamilyKey(id);
    if (_loadedFamilies.contains(familyKey)) {
      return;
    }
    final Directory directory = await _fontDirectory(id);
    final Map<int, Uint8List> cached = await _readCachedFontMap(directory);
    final bool ready = await _isReady(directory);
    final List<Uint8List> fonts;
    if (ready && cached.isNotEmpty) {
      fonts = cached.values.toList(growable: false);
    } else {
      Map<int, Uint8List> result;
      try {
        final Map<int, CssFontFaceRule> rules = await _fetchRules(
          id,
          '400,500,600,700',
        );
        result = {};
        for (final MapEntry<int, CssFontFaceRule> entry in rules.entries) {
          final Uint8List bytes =
              cached[entry.key] ?? await _downloadRule(entry.value);
          if (cached[entry.key] == null) {
            await _writeCachedFont(directory, entry.key, bytes);
          }
          result[entry.key] = bytes;
        }
        await _writeReady(directory);
      } catch (_) {
        if (cached.isEmpty) {
          rethrow;
        }
        result = cached;
      }
      fonts = result.values.toList(growable: false);
    }
    if (fonts.isEmpty) {
      throw const AppNetworkException('Font files not found');
    }
    await _register(familyKey, fonts);
    _loadedFamilies.add(familyKey);
  }

  Future<Map<int, CssFontFaceRule>> _fetchRules(
    String id,
    String weights,
  ) async {
    final Response<String> cssResponse = await _dio.get<String>(
      '$bunnyFontsBase/css',
      queryParameters: {'family': '$id:$weights'},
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
    final Map<int, CssFontFaceRule> byWeight = {};
    for (final CssFontFaceRule rule in selected) {
      final int? weight = int.tryParse(rule.fontWeight);
      if (weight == null) {
        continue;
      }
      byWeight.putIfAbsent(weight, () => rule);
    }
    if (byWeight.isEmpty) {
      throw const AppNetworkException('Font files not found');
    }
    return byWeight;
  }

  Future<Uint8List> _downloadRule(CssFontFaceRule rule) async {
    final String? url = rule.src;
    if (url == null || url.isEmpty) {
      throw const AppNetworkException('Font file was empty');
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
    return bytes;
  }

  Future<void> _register(String familyKey, List<Uint8List> fonts) async {
    final FontLoader loader = FontLoader(familyKey);
    for (final Uint8List bytes in fonts) {
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  Future<Directory> _fontDirectory(String id) async {
    final Directory support = await getApplicationSupportDirectory();
    return Directory(
      '${SuhamaPaths.fontsCacheDir(support).path}${Platform.pathSeparator}$id',
    );
  }

  File _readyFile(Directory directory) =>
      File('${directory.path}${Platform.pathSeparator}ready');

  Future<bool> _isReady(Directory directory) async {
    return _readyFile(directory).exists();
  }

  Future<void> _writeReady(Directory directory) async {
    await _readyFile(directory).writeAsString('', flush: true);
  }

  Future<Map<int, Uint8List>> _readCachedFontMap(Directory directory) async {
    if (!await directory.exists()) {
      return const {};
    }
    final RegExp namePattern = RegExp(r'font_(\d+)\.ttf$');
    final Map<int, Uint8List> fonts = {};
    await for (final FileSystemEntity entity in directory.list()) {
      if (entity is! File) {
        continue;
      }
      final RegExpMatch? match = namePattern.firstMatch(entity.path);
      if (match == null) {
        continue;
      }
      final int? weight = int.tryParse(match.group(1) ?? '');
      if (weight == null) {
        continue;
      }
      final Uint8List bytes = await entity.readAsBytes();
      if (bytes.isNotEmpty) {
        fonts[weight] = bytes;
      }
    }
    return fonts;
  }

  Future<void> _writeCachedFont(
    Directory directory,
    int weight,
    Uint8List bytes,
  ) async {
    await directory.create(recursive: true);
    final File file = File(
      '${directory.path}${Platform.pathSeparator}font_$weight.ttf',
    );
    await file.writeAsBytes(bytes, flush: true);
  }
}

final customFontServiceProvider = Provider<CustomFontService>((ref) {
  return CustomFontService(createAppDio());
});

final bunnyFontsProvider = FutureProvider<List<BunnyFontInfo>>((ref) async {
  return ref.watch(customFontServiceProvider).fetchFontList();
});
