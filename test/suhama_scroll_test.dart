import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suhama/theme/suhama_scroll.dart';

void main() {
  testWidgets(
    'horizontal scroll ignores vertical wheel unless shift is pressed',
    (WidgetTester tester) async {
      final ScrollController verticalController = ScrollController();
      late ScrollController horizontalController;
      addTearDown(verticalController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              controller: verticalController,
              children: [
                SizedBox(
                  height: 120,
                  child: SuhamaHorizontalScroll(
                    builder: (BuildContext context, ScrollController scroll) {
                      horizontalController = scroll;
                      return ListView.builder(
                        controller: scroll,
                        scrollDirection: Axis.horizontal,
                        itemCount: 30,
                        itemBuilder: (_, int index) =>
                            const SizedBox(width: 100, height: 120),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 1200),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final TestPointer pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(const Offset(200, 60)));

      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
      await tester.pump();
      expect(horizontalController.offset, 0);
      expect(verticalController.offset, greaterThan(0));

      verticalController.jumpTo(0);
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
      await tester.pump();
      expect(horizontalController.offset, greaterThan(0));
      expect(verticalController.offset, 0);

      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    },
  );
}
