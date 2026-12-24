import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suhama/theme/suhama_tokens.dart';
import 'package:suhama/widgets/suhama_logo.dart';
import 'package:suhama/widgets/suhama_messenger.dart';

void main() {
  for (final Brightness brightness in Brightness.values) {
    testWidgets('header logo renders the kanji glyph without a pill', (
      WidgetTester tester,
    ) async {
      final ColorScheme scheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFF9C27B0),
        brightness: brightness,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(useMaterial3: true, colorScheme: scheme),
          home: const Scaffold(body: Center(child: SuhamaLogoPill())),
        ),
      );
      final Finder materialFinder = find.descendant(
        of: find.byType(SuhamaLogoPill),
        matching: find.byType(Material),
      );
      expect(materialFinder, findsOneWidget);
      expect(
        tester.widget<Material>(materialFinder).type,
        MaterialType.transparency,
      );
      final InkWell logoInk = tester.widget<InkWell>(
        find.descendant(
          of: find.byType(SuhamaLogoPill),
          matching: find.byType(InkWell),
        ),
      );
      expect(logoInk.splashFactory, NoSplash.splashFactory);
      expect(logoInk.splashColor, Colors.transparent);
      expect(logoInk.highlightColor, Colors.transparent);
      expect(
        find.descendant(
          of: find.byType(SuhamaLogoPill),
          matching: find.byWidgetPredicate(
            (Widget widget) => widget is CustomPaint && widget.painter != null,
          ),
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('tapping the header logo shows and fades the blush overlay', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: SuhamaPaletteSwatch.purple.color,
          ),
        ),
        home: SuhamaScaffoldMessenger(
          child: Scaffold(body: Center(child: SuhamaLogoPill())),
        ),
      ),
    );
    final Finder logoPaintFinder = find.descendant(
      of: find.byType(SuhamaLogoPill),
      matching: find.byWidgetPredicate(
        (Widget widget) => widget is CustomPaint && widget.painter != null,
      ),
    );
    final CustomPainter initialPainter = tester
        .widget<CustomPaint>(logoPaintFinder)
        .painter!;

    await tester.tap(find.byType(SuhamaLogoPill));
    await tester.pump();
    expect(
      find.text("Hmph, I didn't blush because you tapped me (¬_¬)"),
      findsOneWidget,
    );
    FadeTransition toastFade() => tester.widget<FadeTransition>(
      find.descendant(
        of: find.byType(SuhamaSnackBarContent),
        matching: find.byType(FadeTransition),
      ),
    );
    expect(toastFade().opacity.value, 0);
    await tester.pump(SuhamaMotion.fast);
    expect(toastFade().opacity.value, greaterThan(0));
    expect(toastFade().opacity.value, lessThan(1));
    await tester.pump(SuhamaMotion.fast);
    expect(toastFade().opacity.value, 1);
    final CustomPainter blushingPainter = tester
        .widget<CustomPaint>(logoPaintFinder)
        .painter!;
    expect(blushingPainter.shouldRepaint(initialPainter), isTrue);

    await tester.pump(SuhamaMotion.loader);
    final CustomPainter heldPainter = tester
        .widget<CustomPaint>(logoPaintFinder)
        .painter!;
    expect(heldPainter.shouldRepaint(blushingPainter), isFalse);

    await tester.pump(SuhamaMotion.blush);
    final CustomPainter settledPainter = tester
        .widget<CustomPaint>(logoPaintFinder)
        .painter!;
    expect(settledPainter.shouldRepaint(initialPainter), isFalse);

    await tester.pumpAndSettle();
    expect(find.byType(SuhamaSnackBarContent), findsNothing);

    await tester.tap(find.byType(SuhamaLogoPill));
    await tester.pump();
    await tester.pump(SuhamaMotion.medium);
    expect(
      find.text("Don't get the wrong idea, I wasn't happy to see you (￣^￣)"),
      findsOneWidget,
    );

    await tester.pumpAndSettle();
    expect(find.byType(SuhamaSnackBarContent), findsNothing);
  });

  testWidgets('rapid logo taps replace the snackbar with the next message', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: SuhamaPaletteSwatch.purple.color,
          ),
        ),
        home: SuhamaScaffoldMessenger(
          child: Scaffold(body: Center(child: SuhamaLogoPill())),
        ),
      ),
    );

    await tester.tap(find.byType(SuhamaLogoPill));
    await tester.pump();
    expect(
      find.text("Hmph, I didn't blush because you tapped me (¬_¬)"),
      findsOneWidget,
    );

    await tester.tap(find.byType(SuhamaLogoPill));
    await tester.pump();
    expect(
      find.text("Don't get the wrong idea, I wasn't happy to see you (￣^￣)"),
      findsOneWidget,
    );
    expect(
      find.text("Hmph, I didn't blush because you tapped me (¬_¬)"),
      findsNothing,
    );

    await tester.pumpAndSettle();
    expect(find.byType(SuhamaSnackBarContent), findsNothing);
  });
}
