import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/catalogs/catalog_registry.dart';
import 'package:suhama/core/catalog_provider.dart';
import 'package:suhama/screens/shell/app_shell.dart';

Widget _shell() {
  return ProviderScope(
    overrides: [
      browseFeedProvider.overrideWith(
        (ref, args) async => const BrowseFeed(featured: [], sections: []),
      ),
    ],
    child: const MaterialApp(home: AppShell()),
  );
}

void main() {
  testWidgets('app shell shows a side rail on wide screens', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('side_nav_rail')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('bottom_nav_bar')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('app shell keeps the bottom navigation bar on compact screens', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('bottom_nav_bar')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey<String>('side_nav_rail')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
