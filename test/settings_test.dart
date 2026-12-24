import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/app.dart';
import 'package:suhama/catalogs/catalog_registry.dart';
import 'package:suhama/core/catalog_provider.dart';
import 'package:suhama/core/config.dart';
import 'package:suhama/screens/settings/about_screen.dart';
import 'package:suhama/screens/settings/color_and_theme_screen.dart';
import 'package:suhama/screens/settings/network_screen.dart';
import 'package:suhama/screens/settings/settings_screen.dart';
import 'package:suhama/theme/app_theme.dart';
import 'package:suhama/theme/custom_font.dart';
import 'package:suhama/theme/suhama_tokens.dart';
import 'package:suhama/widgets/suhama_logo.dart';

void _setCompactSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('settings opens about screen and logo spins on tap', (
    WidgetTester tester,
  ) async {
    _setCompactSize(tester);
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

    await tester.scrollUntilVisible(find.text(AppConfig.appName), 120);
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

  testWidgets(
    'settings keeps destinations in a master-detail layout on wide screens',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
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

      expect(find.byType(ColorAndThemeScreen), findsOneWidget);
      expect(find.byType(NetworkScreen), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('DNS and user agent'));
      await tester.pumpAndSettle();

      expect(find.byType(NetworkScreen), findsOneWidget);
      expect(find.byType(ColorAndThemeScreen), findsNothing);
      expect(find.text('DNS and user agent'), findsNWidgets(2));

      await tester.tap(find.text('Color and theme'));
      await tester.pumpAndSettle();

      expect(find.byType(ColorAndThemeScreen), findsOneWidget);
      expect(find.byType(NetworkScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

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

  testWidgets(
    'initial theme settings apply custom color before dynamic palette',
    (WidgetTester tester) async {
      const MethodChannel channel = MethodChannel(
        'io.material.plugins/dynamic_color',
      );
      bool calledGetCorePalette = false;
      final List<int> mono = List<int>.filled(5 * 13, 0xFF808080);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            if (call.method == 'getCorePalette') {
              calledGetCorePalette = true;
              return Int64List.fromList(mono);
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final Color customColor = SuhamaPaletteSwatch.orange.color;
      SharedPreferences.setMockInitialValues({
        'theme_dynamic_color': false,
        'theme_use_custom_color': true,
        'theme_custom_color': customColor.toARGB32(),
        'theme_mode': ThemeMode.dark.name,
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final ThemeSettings initial = ThemeSettingsNotifier.readFromPreferences(
        prefs,
      );
      final Color expectedPrimary = ColorScheme.fromSeed(
        seedColor: customColor,
        brightness: Brightness.dark,
        dynamicSchemeVariant: initial.paletteVariant,
      ).primary;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            initialThemeSettingsProvider.overrideWithValue(initial),
            browseFeedProvider.overrideWith(
              (ref, args) async => const BrowseFeed(featured: [], sections: []),
            ),
          ],
          child: const SuhamaApp(),
        ),
      );
      final MaterialApp firstApp = tester.widget<MaterialApp>(
        find.byType(MaterialApp),
      );
      expect(firstApp.themeMode, ThemeMode.dark);
      expect(firstApp.darkTheme?.colorScheme.primary, expectedPrimary);

      await tester.pump();
      await tester.pump();
      expect(calledGetCorePalette, isTrue);
      final MaterialApp afterDynamic = tester.widget<MaterialApp>(
        find.byType(MaterialApp),
      );
      expect(afterDynamic.darkTheme?.colorScheme.primary, expectedPrimary);
    },
  );

  test(
    'startup font load failure clears saved font without losing colors',
    () async {
      final Color customColor = SuhamaPaletteSwatch.teal.color;
      SharedPreferences.setMockInitialValues({
        'theme_dynamic_color': false,
        'theme_use_custom_color': true,
        'theme_custom_color': customColor.toARGB32(),
        'theme_font_id': 'missing-font',
        'theme_font_name': 'Missing Font',
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final ThemeSettings initial = ThemeSettingsNotifier.readFromPreferences(
        prefs,
      );
      final ProviderContainer container = ProviderContainer(
        overrides: [
          initialThemeSettingsProvider.overrideWithValue(initial),
          customFontServiceProvider.overrideWithValue(_FailingFontService()),
        ],
      );
      addTearDown(container.dispose);

      final ThemeSettings immediate = container.read(themeSettingsProvider);
      expect(immediate.useDynamicColor, isFalse);
      expect(immediate.useCustomColor, isTrue);
      expect(immediate.customColor, customColor);
      expect(immediate.fontId, isEmpty);

      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      final ThemeSettings settled = container.read(themeSettingsProvider);
      expect(settled.useDynamicColor, isFalse);
      expect(settled.customColor, customColor);
      expect(settled.fontId, isEmpty);
      expect(settled.fontName, ThemeSettings.defaultFontName);
      expect(prefs.getString('theme_font_id'), isNull);
      expect(prefs.getString('theme_font_name'), isNull);
    },
  );

  test('preloaded custom font is applied immediately on first frame', () async {
    SharedPreferences.setMockInitialValues({
      'theme_font_id': 'inter',
      'theme_font_name': 'Inter',
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final ThemeSettings initial = ThemeSettingsNotifier.readFromPreferences(
      prefs,
    );
    final _LoadedFontService fontService = _LoadedFontService({'inter'});
    final ProviderContainer container = ProviderContainer(
      overrides: [
        initialThemeSettingsProvider.overrideWithValue(initial),
        customFontServiceProvider.overrideWithValue(fontService),
      ],
    );
    addTearDown(container.dispose);

    final ThemeSettings immediate = container.read(themeSettingsProvider);
    expect(immediate.fontId, 'inter');
    expect(immediate.fontName, 'Inter');
    expect(immediate.fontFamily, bunnyFontFamilyKey('inter'));
    expect(fontService.loadCalls, 0);
  });
}

class _LoadedFontService implements CustomFontService {
  _LoadedFontService(this._loadedIds);

  final Set<String> _loadedIds;
  int loadCalls = 0;

  @override
  bool isLoaded(String id) => id.isEmpty || _loadedIds.contains(id);

  @override
  Future<void> loadFont(String id) async {
    loadCalls += 1;
    _loadedIds.add(id);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FailingFontService implements CustomFontService {
  @override
  bool isLoaded(String id) => false;

  @override
  Future<void> loadFont(String id) async {
    throw StateError('failed');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
