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
        .setMockMethodCallHandler(const MethodChannel('me.suhama/gallery'), (
          MethodCall call,
        ) async {
          expect(call.method, 'saveImage');
          final Map<Object?, Object?> args =
              call.arguments as Map<Object?, Object?>;
          savedBytes = args['bytes'] as Uint8List;
          savedFileName = args['fileName'] as String;
          savedMimeType = args['mimeType'] as String;
          return true;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('me.suhama/gallery'),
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
