import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suhama/theme/suhama_tokens.dart';
import 'package:suhama/widgets/suhama_messenger.dart';

void main() {
  testWidgets('snackbars animate their content surface in and out', (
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
          child: Scaffold(
            body: Builder(
              builder: (BuildContext context) {
                return TextButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Saved to library')),
                    );
                  },
                  child: const Text('Show'),
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Show'));
    await tester.pump();
    expect(find.text('Saved to library'), findsOneWidget);
    expect(find.byType(SuhamaSnackBarContent), findsOneWidget);
    final SnackBar snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackBar.behavior, SnackBarBehavior.floating);
    expect(snackBar.backgroundColor, Colors.transparent);
    expect(snackBar.elevation, 0);
    FadeTransition contentFade() => tester.widget<FadeTransition>(
      find.descendant(
        of: find.byType(SuhamaSnackBarContent),
        matching: find.byType(FadeTransition),
      ),
    );
    expect(contentFade().opacity.value, 0);
    await tester.pump(SuhamaMotion.fast);
    expect(contentFade().opacity.value, greaterThan(0));
    expect(contentFade().opacity.value, lessThan(1));
    await tester.pump(SuhamaMotion.medium);
    expect(contentFade().opacity.value, 1);

    await tester.pumpAndSettle();
    expect(find.byType(SuhamaSnackBarContent), findsNothing);
  });
}
