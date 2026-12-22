import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/core/config.dart';
import 'package:suhama/screens/settings/about_screen.dart';
import 'package:suhama/screens/settings/settings_screen.dart';
import 'package:suhama/theme/app_theme.dart';
import 'package:suhama/theme/suhama_tokens.dart';
import 'package:suhama/widgets/suhama_logo.dart';

void main() {
  testWidgets('settings opens about screen and logo spins on tap', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.build(
            ColorScheme.fromSeed(seedColor: SuhamaPaletteSwatch.purple.color),
          ),
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppConfig.appName), findsOneWidget);
    await tester.tap(find.text(AppConfig.appName));
    await tester.pumpAndSettle();

    expect(find.byType(AboutScreen), findsOneWidget);
    expect(find.byType(SuhamaLogo), findsOneWidget);
    expect(find.text(AppConfig.appName), findsOneWidget);
    expect(find.text('Version ${AppConfig.appVersion}'), findsOneWidget);
    expect(find.byTooltip('Spin logo'), findsOneWidget);

    final double width =
        tester.view.physicalSize.width / tester.view.devicePixelRatio;
    expect(tester.getCenter(find.byType(SuhamaLogo)).dx, closeTo(width / 2, 1));
    expect(
      tester.getCenter(find.text(AppConfig.appName)).dx,
      closeTo(width / 2, 1),
    );
    expect(
      tester.getCenter(find.text('Version ${AppConfig.appVersion}')).dx,
      closeTo(width / 2, 1),
    );

    final RotationTransition rotation = tester.widget<RotationTransition>(
      find.ancestor(
        of: find.byType(SuhamaLogo),
        matching: find.byType(RotationTransition),
      ),
    );
    expect(rotation.turns.value, 0);

    await tester.tap(find.byType(SuhamaLogo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final double firstSpin = rotation.turns.value;
    expect(firstSpin, greaterThan(0));
    expect(firstSpin, lessThan(1));

    await tester.tap(find.byType(SuhamaLogo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final double secondSpin = rotation.turns.value;
    expect(secondSpin - firstSpin, greaterThan(firstSpin));

    await tester.pumpAndSettle();
    expect(rotation.turns.value, 2);
  });

  testWidgets('about screen stays scrollable in a compact viewport', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(960, 960);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(
          ColorScheme.fromSeed(seedColor: SuhamaPaletteSwatch.purple.color),
        ),
        home: const AboutScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.byType(SuhamaLogo), findsOneWidget);
    expect(find.text('Version ${AppConfig.appVersion}'), findsOneWidget);
  });
}
