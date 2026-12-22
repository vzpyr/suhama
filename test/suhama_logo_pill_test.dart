import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suhama/widgets/suhama_logo.dart';

void main() {
  for (final Brightness brightness in Brightness.values) {
    testWidgets('logo pill follows the ${brightness.name} theme colors', (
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
      final Material material = tester.widget<Material>(
        find.descendant(
          of: find.byType(SuhamaLogoPill),
          matching: find.byType(Material),
        ),
      );
      expect(material.color, scheme.surfaceContainerHigh);
    });
  }
}
