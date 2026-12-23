import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/players/image/image_page_model.dart';
import 'package:suhama/players/image/image_reader_settings.dart';
import 'package:suhama/players/image/manga_upscaler.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late Directory supportDir;
  late Directory cacheDir;
  int releaseCalls = 0;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    releaseCalls = 0;
    tempRoot = await Directory.systemTemp.createTemp('suhama_upscaler_test_');
    supportDir = Directory('${tempRoot.path}/support')..createSync();
    cacheDir = Directory('${tempRoot.path}/cache')..createSync();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('me.suhama/upscaler'), (
          MethodCall call,
        ) async {
          if (call.method == 'releaseModel') {
            releaseCalls += 1;
            return true;
          }
          return false;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('me.suhama/upscaler'),
          null,
        );
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('upscale model setting defaults off and persists', () async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);

    expect(
      container.read(imageReaderSettingsProvider).upscaleModel,
      MangaUpscaleModel.off,
    );

    await container
        .read(imageReaderSettingsProvider.notifier)
        .setUpscaleModel(MangaUpscaleModel.upconv7Fast);
    expect(
      container.read(imageReaderSettingsProvider).upscaleModel,
      MangaUpscaleModel.upconv7Fast,
    );

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('image_reader_upscale_model'),
      MangaUpscaleModel.upconv7Fast.name,
    );
  });

  test('storage inspection, delete models, and clear cache work', () async {
    final MangaUpscalerService service = MangaUpscalerService(
      supportDirProvider: () async => supportDir,
      tempDirProvider: () async => cacheDir,
    );

    final File param = await service.paramFile(MangaUpscaleModel.cunetClean);
    final File bin = await service.binFile(MangaUpscaleModel.cunetClean);
    await param.parent.create(recursive: true);
    await param.writeAsBytes(List<int>.filled(512, 1));
    await bin.writeAsBytes(List<int>.filled(1536, 2));

    final Directory upscaledDir = Directory('${cacheDir.path}/upscaler/outputs')
      ..createSync(recursive: true);
    final File cachedImage = File('${upscaledDir.path}/sample.webp');
    await cachedImage.writeAsBytes(List<int>.filled(4096, 3));

    final MangaUpscalerStorageInfo info = await service.inspectStorage();
    expect(info.downloadedModels, {MangaUpscaleModel.cunetClean});
    expect(info.modelsBytes, 2048);
    expect(info.cacheBytes, 4096);
    expect(MangaUpscalerStorageInfo.formatBytes(info.cacheBytes), '4.0 kB');

    await service.clearCache();
    final MangaUpscalerStorageInfo afterCache = await service.inspectStorage();
    expect(afterCache.cacheBytes, 0);
    expect(afterCache.modelsBytes, 2048);

    await service.deleteAllModels();
    expect(releaseCalls, 1);
    final MangaUpscalerStorageInfo afterDelete = await service.inspectStorage();
    expect(afterDelete.downloadedModels, isEmpty);
    expect(afterDelete.modelsBytes, 0);
  });

  test('prepareChapterCache keeps only the last chapter and clears on chapter or model change', () async {
    final MangaUpscalerService service = MangaUpscalerService(
      supportDirProvider: () async => supportDir,
      tempDirProvider: () async => cacheDir,
    );
    final Directory upscaledDir = Directory(
      '${cacheDir.path}/upscaler/outputs',
    );

    Future<void> writeCacheFile() async {
      await upscaledDir.create(recursive: true);
      await File('${upscaledDir.path}/sample.webp')
          .writeAsBytes(List<int>.filled(4096, 7));
    }

    await service.prepareChapterCache(
      chapterKey: 'chapter-a',
      model: MangaUpscaleModel.upconv7Fast,
    );
    await writeCacheFile();
    expect((await service.inspectStorage()).cacheBytes, 4096);

    await service.prepareChapterCache(
      chapterKey: 'chapter-a',
      model: MangaUpscaleModel.upconv7Fast,
    );
    expect((await service.inspectStorage()).cacheBytes, 4096);

    await service.prepareChapterCache(
      chapterKey: 'chapter-b',
      model: MangaUpscaleModel.upconv7Fast,
    );
    expect((await service.inspectStorage()).cacheBytes, 0);

    await writeCacheFile();
    await service.prepareChapterCache(
      chapterKey: 'chapter-b',
      model: MangaUpscaleModel.cunetClean,
    );
    expect((await service.inspectStorage()).cacheBytes, 0);

    await writeCacheFile();
    await service.prepareChapterCache(
      chapterKey: 'chapter-b',
      model: MangaUpscaleModel.cunetClean,
    );
    expect((await service.inspectStorage()).cacheBytes, 4096);
  });

  test('chapter cache key changes with chapter and pages', () {
    const List<MangaPageSource> pages = [
      MangaPageSource.network(id: 'p1', uri: 'https://example.com/1.jpg'),
    ];
    final String key = mangaChapterCacheKey(
      title: 'Manga',
      sourceLabel: 'Chapter 1',
      pages: pages,
    );
    expect(
      mangaChapterCacheKey(
        title: 'Manga',
        sourceLabel: 'Chapter 1',
        pages: pages,
      ),
      key,
    );
    expect(
      mangaChapterCacheKey(
        title: 'Manga',
        sourceLabel: 'Chapter 2',
        pages: pages,
      ),
      isNot(key),
    );
    expect(
      mangaChapterCacheKey(
        title: 'Manga',
        sourceLabel: 'Chapter 1',
        pages: const [
          MangaPageSource.network(id: 'p2', uri: 'https://example.com/2.jpg'),
        ],
      ),
      isNot(key),
    );
  });

  test(
    'upscalePage caches skipped result and does not re-invoke channel',
    () async {
      int invokeCalls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('me.suhama/upscaler'), (
            MethodCall call,
          ) async {
            if (call.method == 'upscaleImage') {
              invokeCalls += 1;
              return false;
            }
            return true;
          });
      final MangaUpscalerService service = MangaUpscalerService(
        supportDirProvider: () async => supportDir,
        tempDirProvider: () async => cacheDir,
      );
      final File param = await service.paramFile(MangaUpscaleModel.upconv7Fast);
      final File bin = await service.binFile(MangaUpscaleModel.upconv7Fast);
      await param.parent.create(recursive: true);
      await param.writeAsBytes(const [1]);
      await bin.writeAsBytes(const [2]);
      final File input = File('${tempRoot.path}/big_page.png');
      await input.writeAsBytes(const [1, 2, 3, 4]);
      final source = MangaPageSource.file(id: 'big1', uri: input.path);

      final String? first = await service.upscalePage(
        page: source,
        model: MangaUpscaleModel.upconv7Fast,
      );
      expect(first, isNull);
      final String? second = await service.upscalePage(
        page: source,
        model: MangaUpscaleModel.upconv7Fast,
      );
      expect(second, isNull);
      expect(invokeCalls, 1);
    },
  );
}
