import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsuzuri/players/text/text_page_model.dart';
import 'package:tsuzuri/players/text/text_reader_screen.dart';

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
  }) async {
    SharedPreferences.setMockInitialValues({
      'text_reader_layout_mode': layoutMode,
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
