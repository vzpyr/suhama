import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/players/image/image_gallery_saver.dart';
import 'package:suhama/players/image/image_page_model.dart';
import 'package:suhama/players/image/image_reader_screen.dart';
import 'package:suhama/players/image/image_reader_settings.dart';
import 'package:suhama/players/image/manga_upscaler.dart';
import 'package:suhama/widgets/expressive_loader.dart';

class _FakeUpscalerService extends MangaUpscalerService {
  _FakeUpscalerService(this.outputPath, {Future<String?>? pending})
    : _pending = pending;

  final String? outputPath;
  final Future<String?>? _pending;

  @override
  Future<void> prepareChapterCache({
    required String chapterKey,
    required MangaUpscaleModel model,
  }) async {}

  @override
  Future<String?> upscalePage({
    required MangaPageSource page,
    required MangaUpscaleModel model,
  }) {
    return _pending ?? Future<String?>.value(outputPath);
  }
}

Future<Uint8List> _solidPng(int width, int height, Color color) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final ui.Canvas canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = color,
  );
  final ui.Picture picture = recorder.endRecording();
  final ui.Image image = await picture.toImage(width, height);
  final ByteData? data = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  return data!.buffer.asUint8List();
}

Future<({int r, int g, int b})> _samplePixel(
  Uint8List bytes,
  int x,
  int y,
) async {
  final ui.Codec codec = await ui.instantiateImageCodec(bytes);
  final ui.Image image = (await codec.getNextFrame()).image;
  final ByteData? raw = await image.toByteData(
    format: ui.ImageByteFormat.rawRgba,
  );
  final int offset = (y * image.width + x) * 4;
  final int r = raw!.getUint8(offset);
  final int g = raw.getUint8(offset + 1);
  final int b = raw.getUint8(offset + 2);
  image.dispose();
  codec.dispose();
  return (r: r, g: g, b: b);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    const StandardMessageCodec codec = StandardMessageCodec();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
          (ByteData? message) async => codec.encodeMessage(<Object?>[null]),
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
          null,
        );
  });

  test('invert colors setting defaults false and persists', () async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(imageReaderSettingsProvider).invertColors, isFalse);

    await container
        .read(imageReaderSettingsProvider.notifier)
        .setInvertColors(true);
    expect(container.read(imageReaderSettingsProvider).invertColors, isTrue);

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('image_reader_invert_colors'), isTrue);
  });

  testWidgets(
    'reader settings includes bundled upscaler list and cache action',
    (WidgetTester tester) async {
      final Uint8List redPage = (await tester.runAsync(
        () => _solidPng(40, 60, const Color.fromARGB(255, 220, 20, 20)),
      ))!;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mangaUpscalerServiceProvider.overrideWithValue(
              _FakeUpscalerService('/tmp/upscaled.png'),
            ),
            mangaUpscalerCacheBytesProvider.overrideWith((ref) async => 4096),
          ],
          child: MaterialApp(
            home: ImageReaderScreen(
              title: 'Test Manga',
              chapterLabel: 'Chapter 1',
              sources: [
                ReaderChapterSource(
                  label: 'Chapter 1',
                  pages: [MangaPageSource.memory(id: 'p1', bytes: redPage)],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Settings'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Reader settings'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Clear upscaled cache'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Image upscaler'), findsOneWidget);
      expect(find.text('Waifu2x fast'), findsOneWidget);
      expect(find.text('Clear upscaled cache'), findsOneWidget);
      expect(find.text('Delete all models'), findsNothing);
      expect(
        find.ancestor(
          of: find.text('Waifu2x fast'),
          matching: find.byType(ListTile),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Delete model'), findsNothing);
      expect(find.byTooltip('Download model'), findsNothing);
    },
  );

  testWidgets('changing upscale model reactively upscales current page', (
    WidgetTester tester,
  ) async {
    final Uint8List redPage = (await tester.runAsync(
      () => _solidPng(40, 60, const Color.fromARGB(255, 220, 20, 20)),
    ))!;
    final Uint8List bluePage = (await tester.runAsync(
      () => _solidPng(80, 120, const Color.fromARGB(255, 20, 20, 220)),
    ))!;
    final Directory temp = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('suhama_image_upscale_test_'),
    ))!;
    addTearDown(() async {
      if (await temp.exists()) {
        await temp.delete(recursive: true);
      }
    });
    final File upscaled = File('${temp.path}/upscaled.png');
    await tester.runAsync(() => upscaled.writeAsBytes(bluePage, flush: true));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mangaUpscalerServiceProvider.overrideWithValue(
            _FakeUpscalerService(upscaled.path),
          ),
          mangaUpscalerCacheBytesProvider.overrideWith((ref) async => 0),
        ],
        child: MaterialApp(
          home: ImageReaderScreen(
            title: 'Test Manga',
            chapterLabel: 'Chapter 1',
            sources: [
              ReaderChapterSource(
                label: 'Chapter 1',
                pages: [MangaPageSource.memory(id: 'p1', bytes: redPage)],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    final Finder reader = find.byType(ImageReaderScreen);
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(reader),
    );
    await container
        .read(imageReaderSettingsProvider.notifier)
        .setUpscaleModel(MangaUpscaleModel.upconv7Fast);
    await tester.pump();
    final Finder upscaledImage = find.byKey(
      const ValueKey('p1_upconv7Fast_upscaled'),
    );
    for (int i = 0; i < 20 && upscaledImage.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(upscaledImage, findsOneWidget);
  });

  testWidgets('save button saves original single page bytes', (
    WidgetTester tester,
  ) async {
    final Uint8List redPage = (await tester.runAsync(
      () => _solidPng(40, 60, const Color.fromARGB(255, 220, 20, 20)),
    ))!;
    SharedPreferences.setMockInitialValues({
      'image_reader_invert_colors': true,
    });
    Uint8List? savedBytes;
    String? savedFileName;
    String? savedMimeType;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.vzpyr.suhama/gallery'),
          (MethodCall call) async {
            expect(call.method, 'saveImage');
            final Map<Object?, Object?> args =
                call.arguments as Map<Object?, Object?>;
            savedBytes = args['bytes'] as Uint8List;
            savedFileName = args['fileName'] as String;
            savedMimeType = args['mimeType'] as String;
            return true;
          },
        );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('com.vzpyr.suhama/gallery'),
            null,
          );
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: ImageReaderScreen(
            title: 'Test Manga',
            chapterLabel: 'Chapter 1',
            sources: [
              ReaderChapterSource(
                label: 'Chapter 1',
                pages: [MangaPageSource.memory(id: 'p1', bytes: redPage)],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(ColorFiltered), findsWidgets);

    await tester.tap(find.byTooltip('Save image'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(savedBytes, equals(redPage));
    expect(savedFileName, 'suhama_test_manga_p1.png');
    expect(savedMimeType, 'image/png');
    expect(find.text('Saved to gallery'), findsOneWidget);
  });

  testWidgets(
    'save button saves upscaled page bytes when page is already upscaled',
    (WidgetTester tester) async {
      final Uint8List redPage = (await tester.runAsync(
        () => _solidPng(40, 60, const Color.fromARGB(255, 220, 20, 20)),
      ))!;
      final Uint8List bluePage = (await tester.runAsync(
        () => _solidPng(40, 60, const Color.fromARGB(255, 20, 20, 220)),
      ))!;
      final Directory temp = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('suhama_image_save_test_'),
      ))!;
      addTearDown(() async {
        if (await temp.exists()) {
          await temp.delete(recursive: true);
        }
      });
      final File upscaled = File('${temp.path}/upscaled.png');
      await tester.runAsync(() => upscaled.writeAsBytes(bluePage, flush: true));
      SharedPreferences.setMockInitialValues({
        'image_reader_upscale_model': MangaUpscaleModel.upconv7Fast.name,
      });
      Uint8List? savedBytes;
      String? savedFileName;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('com.vzpyr.suhama/gallery'),
            (MethodCall call) async {
              final Map<Object?, Object?> args =
                  call.arguments as Map<Object?, Object?>;
              savedBytes = args['bytes'] as Uint8List;
              savedFileName = args['fileName'] as String;
              return true;
            },
          );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('com.vzpyr.suhama/gallery'),
              null,
            );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mangaUpscalerServiceProvider.overrideWithValue(
              _FakeUpscalerService(upscaled.path),
            ),
            mangaUpscalerCacheBytesProvider.overrideWith((ref) async => 0),
          ],
          child: MaterialApp(
            home: ImageReaderScreen(
              title: 'Test Manga',
              chapterLabel: 'Chapter 1',
              sources: [
                ReaderChapterSource(
                  label: 'Chapter 1',
                  pages: [MangaPageSource.memory(id: 'p1', bytes: redPage)],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      final Finder upscaledImage = find.byKey(
        const ValueKey('p1_upconv7Fast_upscaled'),
      );
      for (int i = 0; i < 20 && upscaledImage.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(upscaledImage, findsOneWidget);

      await tester.tap(find.byTooltip('Save image'));
      await tester.pump();
      for (int i = 0; i < 20 && savedBytes == null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }

      expect(savedBytes, equals(bluePage));
      expect(savedFileName, 'suhama_test_manga_p1.png');
      expect(find.text('Saved to gallery'), findsOneWidget);
    },
  );

  testWidgets('save button saves original page when upscale is still pending', (
    WidgetTester tester,
  ) async {
    final Uint8List redPage = (await tester.runAsync(
      () => _solidPng(40, 60, const Color.fromARGB(255, 220, 20, 20)),
    ))!;
    SharedPreferences.setMockInitialValues({
      'image_reader_upscale_model': MangaUpscaleModel.upconv7Fast.name,
    });
    final Completer<String?> pending = Completer<String?>();
    addTearDown(() {
      if (!pending.isCompleted) {
        pending.complete(null);
      }
    });
    Uint8List? savedBytes;
    String? savedFileName;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.vzpyr.suhama/gallery'),
          (MethodCall call) async {
            final Map<Object?, Object?> args =
                call.arguments as Map<Object?, Object?>;
            savedBytes = args['bytes'] as Uint8List;
            savedFileName = args['fileName'] as String;
            return true;
          },
        );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('com.vzpyr.suhama/gallery'),
            null,
          );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mangaUpscalerServiceProvider.overrideWithValue(
            _FakeUpscalerService(null, pending: pending.future),
          ),
          mangaUpscalerCacheBytesProvider.overrideWith((ref) async => 0),
        ],
        child: MaterialApp(
          home: ImageReaderScreen(
            title: 'Test Manga',
            chapterLabel: 'Chapter 1',
            sources: [
              ReaderChapterSource(
                label: 'Chapter 1',
                pages: [MangaPageSource.memory(id: 'p1', bytes: redPage)],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Upscaling'), findsOneWidget);

    await tester.tap(find.byTooltip('Save image'));
    await tester.pump();
    for (int i = 0; i < 20 && savedBytes == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }

    expect(savedBytes, equals(redPage));
    expect(savedFileName, 'suhama_test_manga_p1.png');
    expect(find.text('Saved to gallery'), findsOneWidget);
    pending.complete(null);
    await tester.pump();
  });

  test(
    'saveRemoteImageToGallery detects format and writes to gallery',
    () async {
      final Uint8List png = await _solidPng(
        20,
        20,
        const Color.fromARGB(255, 0, 255, 0),
      );
      Uint8List? savedBytes;
      String? savedName;
      String? savedMime;
      await saveRemoteImageToGallery(
        url: 'https://example.com/banner.webp?size=large',
        title: 'My Anime',
        suffix: 'banner',
        download: (String url) async => png,
        writeToGallery:
            ({
              required Uint8List bytes,
              required String fileName,
              required String mimeType,
            }) async {
              savedBytes = bytes;
              savedName = fileName;
              savedMime = mimeType;
            },
      );
      expect(savedBytes, equals(png));
      expect(savedName, 'suhama_my_anime_banner.png');
      expect(savedMime, 'image/png');
    },
  );

  test('saveSpreadToGallery stitches provided upscaled page bytes', () async {
    final Uint8List original = await _solidPng(
      40,
      60,
      const Color.fromARGB(255, 255, 0, 0),
    );
    final Uint8List upscaledLeft = await _solidPng(
      40,
      60,
      const Color.fromARGB(255, 0, 255, 0),
    );
    final Uint8List upscaledRight = await _solidPng(
      40,
      60,
      const Color.fromARGB(255, 0, 0, 255),
    );
    Uint8List? savedBytes;
    String? savedName;
    await saveSpreadToGallery(
      pages: [
        MangaPageSource.memory(id: 'p1', bytes: original),
        MangaPageSource.memory(id: 'p2', bytes: original),
      ],
      spread: const ReaderSpread([0, 1]),
      isRtl: false,
      title: 'My Manga',
      pageBytesLoader: (MangaPageSource page, int pageIndex) async {
        return page.id == 'p1' ? upscaledLeft : upscaledRight;
      },
      writeToGallery:
          ({
            required Uint8List bytes,
            required String fileName,
            required String mimeType,
          }) async {
            savedBytes = bytes;
            savedName = fileName;
          },
    );
    expect(savedName, 'suhama_my_manga_p1-2.png');
    expect(await _samplePixel(savedBytes!, 10, 10), (r: 0, g: 255, b: 0));
    expect(await _samplePixel(savedBytes!, 60, 10), (r: 0, g: 0, b: 255));
  });

  test('saveSpreadToGallery stitches double pages in reading order', () async {
    final Uint8List page1 = await _solidPng(
      40,
      60,
      const Color.fromARGB(255, 255, 0, 0),
    );
    final Uint8List page2 = await _solidPng(
      40,
      60,
      const Color.fromARGB(255, 0, 0, 255),
    );
    final List<MangaPageSource> pages = [
      MangaPageSource.memory(id: 'p1', bytes: page1),
      MangaPageSource.memory(id: 'p2', bytes: page2),
    ];

    Uint8List? rtlBytes;
    String? rtlName;
    await saveSpreadToGallery(
      pages: pages,
      spread: const ReaderSpread([0, 1]),
      isRtl: true,
      title: 'My Manga',
      writeToGallery:
          ({
            required Uint8List bytes,
            required String fileName,
            required String mimeType,
          }) async {
            rtlBytes = bytes;
            rtlName = fileName;
          },
    );
    expect(rtlName, 'suhama_my_manga_p1-2.png');
    expect(await _samplePixel(rtlBytes!, 10, 10), (r: 0, g: 0, b: 255));
    expect(await _samplePixel(rtlBytes!, 60, 10), (r: 255, g: 0, b: 0));

    Uint8List? ltrBytes;
    await saveSpreadToGallery(
      pages: pages,
      spread: const ReaderSpread([0, 1]),
      isRtl: false,
      title: 'My Manga',
      writeToGallery:
          ({
            required Uint8List bytes,
            required String fileName,
            required String mimeType,
          }) async {
            ltrBytes = bytes;
          },
    );
    expect(await _samplePixel(ltrBytes!, 10, 10), (r: 255, g: 0, b: 0));
    expect(await _samplePixel(ltrBytes!, 60, 10), (r: 0, g: 0, b: 255));
  });

  testWidgets(
    'chapter navigation shows conditional controls and loads lazily',
    (WidgetTester tester) async {
      final Uint8List p1 = (await tester.runAsync(
        () => _solidPng(40, 60, const Color.fromARGB(255, 255, 0, 0)),
      ))!;
      final Uint8List p2 = (await tester.runAsync(
        () => _solidPng(40, 60, const Color.fromARGB(255, 0, 255, 0)),
      ))!;
      final Completer<ReaderChapterSource> second =
          Completer<ReaderChapterSource>();
      final List<int> chapterIndices = [];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: ImageReaderScreen(
              title: 'Test Manga',
              chapterLabel: 'Chapter 1',
              onChapterProgressChanged:
                  (int chapterIndex, int pageIndex, int pageCount) {
                    chapterIndices.add(chapterIndex);
                  },
              sources: [
                ReaderChapterSource(
                  label: 'Chapter 1',
                  pages: [MangaPageSource.memory(id: 'p1', bytes: p1)],
                ),
                ReaderChapterSource(
                  label: 'Chapter 2',
                  pages: const [],
                  load: () => second.future,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byTooltip('Previous chapter'), findsNothing);
      expect(find.byTooltip('Next chapter'), findsOneWidget);
      expect(find.text('Chapter 1'), findsOneWidget);

      await tester.tap(find.byTooltip('Next chapter'));
      await tester.pump();
      expect(find.byType(ExpressiveLoader), findsOneWidget);
      expect(find.text('Chapter 2'), findsOneWidget);
      expect(find.byTooltip('Previous chapter'), findsOneWidget);
      expect(find.byTooltip('Next chapter'), findsNothing);

      second.complete(
        ReaderChapterSource(
          label: 'Chapter 2',
          pages: [MangaPageSource.memory(id: 'p2', bytes: p2)],
        ),
      );
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ExpressiveLoader), findsNothing);
      expect(find.text('1/1'), findsOneWidget);
      expect(chapterIndices, contains(1));
    },
  );

  testWidgets('chapter load failure shows error and retry recovers', (
    WidgetTester tester,
  ) async {
    final Uint8List p1 = (await tester.runAsync(
      () => _solidPng(40, 60, const Color.fromARGB(255, 255, 0, 0)),
    ))!;
    final Uint8List p2 = (await tester.runAsync(
      () => _solidPng(40, 60, const Color.fromARGB(255, 0, 255, 0)),
    ))!;
    int attempts = 0;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: ImageReaderScreen(
            title: 'Test Manga',
            chapterLabel: 'Chapter 1',
            sources: [
              ReaderChapterSource(
                label: 'Chapter 1',
                pages: [MangaPageSource.memory(id: 'p1', bytes: p1)],
              ),
              ReaderChapterSource(
                label: 'Chapter 2',
                pages: const [],
                load: () async {
                  attempts += 1;
                  if (attempts == 1) {
                    throw Exception('Offline');
                  }
                  return ReaderChapterSource(
                    label: 'Chapter 2',
                    pages: [MangaPageSource.memory(id: 'p2', bytes: p2)],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Next chapter'));
    await tester.pumpAndSettle();
    expect(find.text('Could not load pages'), findsOneWidget);
    expect(find.text('Offline'), findsOneWidget);
    expect(find.byTooltip('Previous chapter'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(attempts, 2);
    expect(find.text('Could not load pages'), findsNothing);
    expect(find.text('1/1'), findsOneWidget);
  });

  testWidgets(
    'continuous horizontal pages sit flush with their aspect ratio on wide screens',
    (WidgetTester tester) async {
      final Uint8List p1 = (await tester.runAsync(
        () => _solidPng(40, 60, const Color.fromARGB(255, 255, 0, 0)),
      ))!;
      final Uint8List p2 = (await tester.runAsync(
        () => _solidPng(40, 60, const Color.fromARGB(255, 0, 255, 0)),
      ))!;
      SharedPreferences.setMockInitialValues({
        'image_reader_direction': 'rtl',
        'image_reader_layout_mode': 'continuous',
      });
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: ImageReaderScreen(
              title: 'Wide Test',
              chapterLabel: 'Chapter 1',
              sources: [
                ReaderChapterSource(
                  label: 'Chapter 1',
                  pages: [
                    MangaPageSource.memory(
                      id: 'p1',
                      bytes: p1,
                      aspectRatio: 2 / 3,
                    ),
                    MangaPageSource.memory(
                      id: 'p2',
                      bytes: p2,
                      aspectRatio: 2 / 3,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();

      final Finder first = find.byKey(const ValueKey<String>('p1_0'));
      final Finder second = find.byKey(const ValueKey<String>('p2_0'));
      expect(first, findsOneWidget);
      expect(second, findsOneWidget);
      final Size firstSize = tester.getSize(first);
      expect(firstSize.width, closeTo(768 * 2 / 3, 0.5));
      expect(firstSize.height, closeTo(768, 0.5));
      final Offset firstPosition = tester.getTopLeft(first);
      final Offset secondPosition = tester.getTopLeft(second);
      expect(
        (secondPosition.dx - firstPosition.dx).abs(),
        closeTo(firstSize.width, 0.5),
      );
    },
  );

  testWidgets('paged rtl swipes advance cleanly even when diagonal', (
    WidgetTester tester,
  ) async {
    final Uint8List p1 = (await tester.runAsync(
      () => _solidPng(40, 60, const Color.fromARGB(255, 255, 0, 0)),
    ))!;
    final Uint8List p2 = (await tester.runAsync(
      () => _solidPng(40, 60, const Color.fromARGB(255, 0, 255, 0)),
    ))!;
    final Uint8List p3 = (await tester.runAsync(
      () => _solidPng(40, 60, const Color.fromARGB(255, 0, 0, 255)),
    ))!;
    SharedPreferences.setMockInitialValues({
      'image_reader_direction': 'rtl',
      'image_reader_layout_mode': 'paged',
    });
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: ImageReaderScreen(
            title: 'Swipe Test',
            chapterLabel: 'Chapter 1',
            sources: [
              ReaderChapterSource(
                label: 'Chapter 1',
                pages: [
                  MangaPageSource.memory(id: 'p1', bytes: p1),
                  MangaPageSource.memory(id: 'p2', bytes: p2),
                  MangaPageSource.memory(id: 'p3', bytes: p3),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('1/3'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(260, 120));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('2/3'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(260, -140));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('3/3'), findsOneWidget);
  });
}
