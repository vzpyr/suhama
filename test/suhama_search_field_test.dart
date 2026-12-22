import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suhama/theme/app_theme.dart';
import 'package:suhama/theme/suhama_tokens.dart';
import 'package:suhama/widgets/suhama_search_field.dart';

void main() {
  testWidgets('search field stays borderless under the input theme', (
    WidgetTester tester,
  ) async {
    final TextEditingController controller = TextEditingController();
    final FocusNode focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(
          ColorScheme.fromSeed(seedColor: SuhamaPaletteSwatch.purple.color),
        ),
        home: Scaffold(
          body: SuhamaSearchField(
            controller: controller,
            focusNode: focusNode,
            hintText: 'Search anime',
            onChanged: (_) {},
            onSubmitted: (_) {},
            onClear: () {},
          ),
        ),
      ),
    );
    final TextField field = tester.widget<TextField>(find.byType(TextField));
    final InputDecoration decoration = field.decoration!;
    expect(decoration.border, InputBorder.none);
    expect(decoration.enabledBorder, InputBorder.none);
    expect(decoration.focusedBorder, InputBorder.none);
    expect(decoration.disabledBorder, InputBorder.none);
    expect(decoration.errorBorder, InputBorder.none);
    expect(decoration.focusedErrorBorder, InputBorder.none);
    expect(decoration.isCollapsed, isTrue);
  });
}
