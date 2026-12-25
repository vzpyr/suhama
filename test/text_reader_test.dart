import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/players/text/text_page_model.dart';
import 'package:suhama/players/text/text_reader_screen.dart';
import 'package:suhama/widgets/expressive_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/wakelock'),
          (MethodCall call) async => null,
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/wakelock'),
          null,
        );
  });

  Future<void> pumpTextReader(
    WidgetTester tester, {
    required String layoutMode,
    Size size = const Size(400, 800),
    String? direction,
    bool? twoColumns,
  }) async {
    SharedPreferences.setMockInitialValues({
      'text_reader_layout_mode': layoutMode,
      if (direction != null) 'text_reader_direction': direction,
      if (twoColumns != null) 'text_reader_two_columns': twoColumns,
    });
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final String content = List<String>.filled(
      120,
      'The quick brown fox jumps over the lazy dog near the quiet harbor.',
    ).join('\n\n');
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: TextReaderScreen(
            title: 'Test',
            chapterLabel: 'Chapter 1',
            sources: [ReaderTextSource(label: 'Chapter 1', content: content)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  int pageCountFor(WidgetTester tester) {
    return tester.widget<Slider>(find.byType(Slider)).max.round() + 1;
  }

  testWidgets('continuous reader scrolls freely and tracks nearest spread', (
    WidgetTester tester,
  ) async {
    await pumpTextReader(tester, layoutMode: 'continuous');
    final PageView pageView = tester.widget(find.byType(PageView));
    expect(pageView.pageSnapping, isFalse);
    expect(pageView.physics, isA<ClampingScrollPhysics>());
    expect(pageView.physics, isNot(isA<PageScrollPhysics>()));
    final PageController controller = pageView.controller!;
    final int pageCount = pageCountFor(tester);
    expect(pageCount, greaterThan(1));
    expect(controller.page, 0);
    expect(find.text('1/$pageCount'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-250, 0));
    await tester.pumpAndSettle();

    final double page = controller.page!;
    expect(page, greaterThan(0.5));
    expect(page, lessThan(1.0));
    expect(page.round(), 1);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 1);
    expect(find.text('2/$pageCount'), findsOneWidget);
  });

  List<Rect> visibleTextColumnRects(WidgetTester tester) {
    final Finder clips = find.descendant(
      of: find.byType(PageView),
      matching: find.byWidgetPredicate(
        (Widget widget) => widget is ClipRect && widget.child is CustomPaint,
        description: 'text column clip',
      ),
    );
    return [
      for (int i = 0; i < clips.evaluate().length; i++)
        tester.getRect(clips.at(i)),
    ];
  }

  testWidgets('continuous horizontal text pages attach without extra padding', (
    WidgetTester tester,
  ) async {
    await pumpTextReader(
      tester,
      layoutMode: 'continuous',
      direction: 'ltr',
      twoColumns: false,
    );
    expect(tester.getSize(find.byType(PageView)), const Size(360, 800));
    await tester.drag(find.byType(PageView), const Offset(-100, 0));
    await tester.pumpAndSettle();
    final List<Rect> rects = visibleTextColumnRects(tester);
    expect(rects.length, greaterThanOrEqualTo(2));
    rects.sort((Rect a, Rect b) => a.left.compareTo(b.left));
    expect(rects[1].left - rects[0].right, closeTo(0, 0.5));
  });

  testWidgets('continuous vertical text pages attach without extra padding', (
    WidgetTester tester,
  ) async {
    await pumpTextReader(
      tester,
      layoutMode: 'continuous',
      direction: 'topToBottom',
      twoColumns: false,
    );
    expect(tester.getSize(find.byType(PageView)), const Size(400, 760));
    await tester.drag(find.byType(PageView), const Offset(0, -100));
    await tester.pumpAndSettle();
    final List<Rect> rects = visibleTextColumnRects(tester);
    expect(rects.length, greaterThanOrEqualTo(2));
    rects.sort((Rect a, Rect b) => a.top.compareTo(b.top));
    expect(rects[1].top - rects[0].bottom, lessThan(35));
  });

  testWidgets('paged reader still snaps to pages', (WidgetTester tester) async {
    await pumpTextReader(tester, layoutMode: 'paged');
    final PageView pageView = tester.widget(find.byType(PageView));
    expect(pageView.pageSnapping, isTrue);
    expect(pageView.physics, isA<PageScrollPhysics>());
    final PageController controller = pageView.controller!;
    final int pageCount = pageCountFor(tester);
    expect(pageCount, greaterThan(1));

    await tester.drag(find.byType(PageView), const Offset(-250, 0));
    await tester.pumpAndSettle();

    expect(controller.page, 1.0);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 1);
    expect(find.text('2/$pageCount'), findsOneWidget);
  });

  testWidgets('slider seeks in continuous reader', (WidgetTester tester) async {
    await pumpTextReader(tester, layoutMode: 'continuous');
    final int pageCount = pageCountFor(tester);
    final int targetPage = pageCount - 1;
    final Slider slider = tester.widget(find.byType(Slider));
    slider.onChanged!(targetPage.toDouble());
    await tester.pumpAndSettle();

    final PageView pageView = tester.widget(find.byType(PageView));
    expect(pageView.controller!.page, targetPage.toDouble());
    expect(tester.widget<Slider>(find.byType(Slider)).value, targetPage);
    expect(find.text('$pageCount/$pageCount'), findsOneWidget);
  });

  testWidgets('continuous double columns track first page of nearest spread', (
    WidgetTester tester,
  ) async {
    await pumpTextReader(
      tester,
      layoutMode: 'continuous',
      size: const Size(900, 500),
    );
    final PageView pageView = tester.widget(find.byType(PageView));
    final PageController controller = pageView.controller!;
    final int pageCount = pageCountFor(tester);
    expect(pageCount, greaterThan(2));
    expect(find.text('1/$pageCount'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-650, 0));
    await tester.pumpAndSettle();

    final double page = controller.page!;
    expect(page, greaterThan(0.5));
    expect(page, lessThan(1.5));
    expect(page.round(), 1);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 2);
    expect(find.text('3/$pageCount'), findsOneWidget);
  });

  testWidgets(
    'chapter navigation shows conditional controls and loads lazily',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Completer<ReaderTextSource> second = Completer<ReaderTextSource>();
      final List<int> chapterIndices = [];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: TextReaderScreen(
              title: 'Test',
              chapterLabel: 'Chapter 1',
              onChapterProgressChanged:
                  (int chapterIndex, int pageIndex, int pageCount) {
                    chapterIndices.add(chapterIndex);
                  },
              sources: [
                ReaderTextSource(label: 'Chapter 1', content: 'Short chapter.'),
                ReaderTextSource(
                  label: 'Chapter 2',
                  content: '',
                  load: () => second.future,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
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
        ReaderTextSource(label: 'Chapter 2', content: 'Second chapter.'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ExpressiveLoader), findsNothing);
      expect(find.text('1/1'), findsOneWidget);
      expect(chapterIndices, contains(1));
    },
  );

  testWidgets('chapter load failure shows error and retry recovers', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    int attempts = 0;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: TextReaderScreen(
            title: 'Test',
            chapterLabel: 'Chapter 1',
            sources: [
              ReaderTextSource(label: 'Chapter 1', content: 'Short chapter.'),
              ReaderTextSource(
                label: 'Chapter 2',
                content: '',
                load: () async {
                  attempts += 1;
                  if (attempts == 1) {
                    throw Exception('Offline');
                  }
                  return ReaderTextSource(
                    label: 'Chapter 2',
                    content: 'Second chapter.',
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next chapter'));
    await tester.pumpAndSettle();
    expect(find.text('Could not load chapter'), findsOneWidget);
    expect(find.text('Offline'), findsOneWidget);
    expect(find.byTooltip('Previous chapter'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Could not load chapter'), findsNothing);
    expect(find.text('1/1'), findsOneWidget);
  });

  testWidgets('settings sheet switches layout mode', (
    WidgetTester tester,
  ) async {
    await pumpTextReader(tester, layoutMode: 'paged');
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Layout mode'), findsOneWidget);
    await tester.tap(find.text('Continuous'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    final PageView pageView = tester.widget(find.byType(PageView));
    expect(pageView.pageSnapping, isFalse);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('text_reader_layout_mode'), 'continuous');
  });
}
