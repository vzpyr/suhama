import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/core/enums.dart';
import 'package:suhama/core/formatters.dart';
import 'package:suhama/core/html_text.dart';
import 'package:suhama/players/image/image_page_model.dart';
import 'package:suhama/players/text/text_page_model.dart';
import 'package:suhama/players/text/text_reader_settings.dart';
import 'package:suhama/players/video/anime4k.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('AppFormatters', () {
    test('formats scores out of ten and percent', () {
      expect(AppFormatters.scoreOutOfTen(84), '8.4');
      expect(AppFormatters.scoreOutOfTen(8.63), '8.6');
      expect(AppFormatters.ratingOutOfTen(8), '8/10');
      expect(AppFormatters.ratingOutOfTen(8.5), '8.5/10');
      expect(AppFormatters.ratingOutOfTen(null), '');
      expect(AppFormatters.scorePercent(8.6), '86%');
      expect(AppFormatters.scorePercent(78), '78%');
      expect(AppFormatters.scoreOutOfTen(null), '');
    });

    test('formats counts, runtime, and money', () {
      expect(AppFormatters.compactCount(1250000), '1.3M');
      expect(AppFormatters.compactCount(14500), '14.5k');
      expect(AppFormatters.compactCount(980), '980');
      expect(AppFormatters.runtime(48), '48 min');
      expect(AppFormatters.runtime(120), '2 h');
      expect(AppFormatters.runtime(152), '2 h 32 min');
      expect(AppFormatters.money(400000000), '\$400.0M');
    });

    test('humanizes enum values following sentence case', () {
      expect(AppFormatters.humanizeEnum('TV'), 'TV shows');
      expect(AppFormatters.humanizeEnum('TV_SHORT'), 'TV short');
      expect(AppFormatters.humanizeEnum('ONE_SHOT'), 'One-shot');
      expect(AppFormatters.humanizeEnum('RELEASING'), 'Ongoing');
      expect(AppFormatters.humanizeEnum('LIGHT_NOVEL'), 'Light novel');
    });
  });

  group('HtmlText', () {
    test('strips tags and decodes html entities', () {
      expect(
        HtmlText.clean(
          '<p>Hello <i>world</i> &amp; friends.<br/>Line &#39;two&#39;.</p>',
        ),
        "Hello world & friends.\nLine 'two'.",
      );
      expect(HtmlText.clean(''), '');
      expect(HtmlText.clean(null), '');
    });
  });

  group('MediaDomain', () {
    test('maps mediums, actions, and catalog attributions', () {
      expect(MediaDomain.anime.actionLabel, 'Watch');
      expect(MediaDomain.tv.actionLabel, 'Watch');
      expect(MediaDomain.manga.actionLabel, 'Read');
      expect(MediaDomain.books.actionLabel, 'Read');
      expect(MediaDomain.books.label, 'Books');
      expect(MediaDomain.tv.catalogAttribution, 'Simkl');
      expect(MediaDomain.books.catalogAttribution, 'AniList and Hardcover');
      expect(MediaDomain.anime.unitShortFor('AniList'), 'ep');
      expect(MediaDomain.manga.unitShortFor('AniList'), 'ch');
      expect(MediaDomain.books.unitShortFor('AniList'), 'ch');
      expect(MediaDomain.books.unitShortFor('Hardcover'), 'pages');
    });
  });

  group('Anime4kPreset', () {
    test('references bundled shader assets that exist on disk', () {
      for (final Anime4kPreset preset in Anime4kPreset.values) {
        for (final Anime4kTier tier in Anime4kTier.values) {
          for (final int? height in const [null, 480, 720, 1080]) {
            for (final String fileName in preset.shaderFilesFor(
              height,
              tier: tier,
            )) {
              expect(
                File('assets/shaders/$fileName').existsSync(),
                isTrue,
                reason: 'Missing shader asset $fileName for ${preset.name}',
              );
            }
          }
        }
      }
    });

    test('exposes quality tiers that adapt to source resolution', () {
      expect(Anime4kPreset.values, [
        Anime4kPreset.off,
        Anime4kPreset.fast,
        Anime4kPreset.highQuality,
      ]);
      expect(Anime4kPreset.fast.label, 'Fast');
      expect(Anime4kPreset.highQuality.label, 'High quality');
      expect(
        Anime4kPreset.fast.shaderFilesFor(1080),
        contains('Anime4K_Restore_CNN_M.glsl'),
      );
      expect(
        Anime4kPreset.highQuality.shaderFilesFor(1080),
        contains('Anime4K_Restore_CNN_L.glsl'),
      );
      expect(
        Anime4kPreset.fast.shaderFilesFor(720),
        contains('Anime4K_Restore_CNN_Soft_M.glsl'),
      );
      expect(
        Anime4kPreset.highQuality.shaderFilesFor(720),
        contains('Anime4K_Restore_CNN_Soft_L.glsl'),
      );
      expect(
        Anime4kPreset.fast.shaderFilesFor(480),
        contains('Anime4K_Upscale_Denoise_CNN_x2_M.glsl'),
      );
      expect(
        Anime4kPreset.highQuality.shaderFilesFor(480),
        contains('Anime4K_Upscale_Denoise_CNN_x2_L.glsl'),
      );
      expect(
        Anime4kPreset.highQuality.shaderFilesFor(
          1080,
          tier: Anime4kTier.maximum,
        ),
        containsAll([
          'Anime4K_Restore_CNN_VL.glsl',
          'Anime4K_Upscale_CNN_x2_VL.glsl',
        ]),
      );
      expect(
        Anime4kPreset.fast.shaderFilesFor(1080, tier: Anime4kTier.maximum),
        contains('Anime4K_Restore_CNN_M.glsl'),
      );
      expect(Anime4kPreset.off.shaderFilesFor(1080), isEmpty);
    });

    test('picks adaptive high quality tiers per device and fallback level', () {
      expect(
        Anime4kShaderManager.preferredTier(mobile: true, storedTier: null),
        Anime4kTier.high,
      );
      expect(
        Anime4kShaderManager.preferredTier(mobile: false, storedTier: null),
        Anime4kTier.maximum,
      );
      expect(
        Anime4kShaderManager.preferredTier(
          mobile: false,
          storedTier: Anime4kTier.balanced.name,
        ),
        Anime4kTier.balanced,
      );
      expect(Anime4kTier.maximum.fallback, Anime4kTier.high);
      expect(Anime4kTier.high.fallback, Anime4kTier.balanced);
      expect(Anime4kTier.balanced.fallback, Anime4kTier.balanced);
    });
  });

  group('ImagePageModel', () {
    test('keeps wide spreads single when pairing double pages', () {
      final List<ReaderSpread> spreads = buildSpreads(
        pageCount: 5,
        doublePage: true,
        aspectRatios: const {0: 0.67, 1: 0.67, 2: 1.5, 3: 0.67, 4: 0.67},
      );
      expect(spreads.map((spread) => spread.pageIndices).toList(), [
        [0, 1],
        [2],
        [3, 4],
      ]);
    });
  });

  group('TextReaderSettings', () {
    test('exposes reading direction labels and layout properties', () {
      expect(TextReaderDirection.values.length, 3);
      expect(TextReaderDirection.ltr.label, 'Left to right');
      expect(TextReaderDirection.rtl.label, 'Right to left');
      expect(TextReaderDirection.topToBottom.label, 'Top to bottom');
      expect(TextReaderDirection.ltr.axis, Axis.horizontal);
      expect(TextReaderDirection.rtl.axis, Axis.horizontal);
      expect(TextReaderDirection.topToBottom.axis, Axis.vertical);
      expect(TextReaderDirection.ltr.isReversed, isFalse);
      expect(TextReaderDirection.rtl.isReversed, isTrue);
      expect(TextReaderDirection.topToBottom.isReversed, isFalse);
      expect(TextReaderDirection.ltr.isHorizontal, isTrue);
      expect(TextReaderDirection.topToBottom.isHorizontal, isFalse);
      expect(TextReaderDirection.ltr.textDirection, TextDirection.ltr);
      expect(TextReaderDirection.rtl.textDirection, TextDirection.rtl);
      expect(TextReaderDirection.topToBottom.textDirection, TextDirection.ltr);
    });

    test('exposes layout mode labels and fallback', () {
      expect(TextReaderLayoutMode.values, [
        TextReaderLayoutMode.paged,
        TextReaderLayoutMode.continuous,
      ]);
      expect(TextReaderLayoutMode.paged.label, 'Paged');
      expect(TextReaderLayoutMode.continuous.label, 'Continuous');
      expect(
        TextReaderLayoutMode.fromName('continuous'),
        TextReaderLayoutMode.continuous,
      );
      expect(
        TextReaderLayoutMode.fromName('paged'),
        TextReaderLayoutMode.paged,
      );
      expect(
        TextReaderLayoutMode.fromName('unknown'),
        TextReaderLayoutMode.paged,
      );
      expect(TextReaderLayoutMode.fromName(null), TextReaderLayoutMode.paged);
    });

    test('has expected defaults', () {
      const TextReaderSettings settings = TextReaderSettings();
      expect(settings.theme, TextReaderTheme.auto);
      expect(settings.direction, TextReaderDirection.ltr);
      expect(settings.layoutMode, TextReaderLayoutMode.paged);
      expect(settings.textAlign, TextReaderAlignment.justify);
      expect(settings.fontSize, 18);
      expect(settings.lineHeight, 1.6);
      expect(settings.textPadding, 20);
      expect(settings.twoColumns, isTrue);
      expect(settings.showPageCounter, isTrue);
      expect(settings.keepScreenOn, isTrue);
      expect(
        settings
            .copyWith(layoutMode: TextReaderLayoutMode.continuous)
            .layoutMode,
        TextReaderLayoutMode.continuous,
      );
    });

    test('loads persisted settings and clamps numeric values', () async {
      SharedPreferences.setMockInitialValues({
        'text_reader_layout_mode': 'continuous',
        'text_reader_font_size': 80.0,
        'text_reader_line_height': 0.2,
        'text_reader_text_padding': 200.0,
      });
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(textReaderSettingsProvider);
      await pumpEventQueue();
      final TextReaderSettings loaded = container.read(
        textReaderSettingsProvider,
      );
      expect(loaded.layoutMode, TextReaderLayoutMode.continuous);
      expect(loaded.fontSize, textReaderMaxFontSize);
      expect(loaded.lineHeight, textReaderMinLineHeight);
      expect(loaded.textPadding, textReaderMaxTextPadding);
    });

    test('persists layout mode changes', () async {
      SharedPreferences.setMockInitialValues({});
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(textReaderSettingsProvider);
      await pumpEventQueue();
      await container
          .read(textReaderSettingsProvider.notifier)
          .setLayoutMode(TextReaderLayoutMode.continuous);
      expect(
        container.read(textReaderSettingsProvider).layoutMode,
        TextReaderLayoutMode.continuous,
      );
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('text_reader_layout_mode'), 'continuous');
    });

    test('parses enum names with fallbacks', () {
      expect(TextReaderDirection.fromName('rtl'), TextReaderDirection.rtl);
      expect(
        TextReaderDirection.fromName('topToBottom'),
        TextReaderDirection.topToBottom,
      );
      expect(
        TextReaderDirection.fromName('bottomToTop'),
        TextReaderDirection.ltr,
      );
      expect(TextReaderDirection.fromName(null), TextReaderDirection.ltr);
      expect(
        TextReaderAlignment.fromName('justify'),
        TextReaderAlignment.justify,
      );
      expect(
        TextReaderAlignment.fromName('unknown'),
        TextReaderAlignment.justify,
      );
      expect(TextReaderTheme.fromName('amoled'), TextReaderTheme.amoled);
      expect(TextReaderTheme.fromName(null), TextReaderTheme.auto);
    });

    test('clamps and snaps numeric settings', () {
      expect(clampTextReaderFontSize(10), 14);
      expect(clampTextReaderFontSize(40), 32);
      expect(clampTextReaderFontSize(18.6), 19);
      expect(clampTextReaderLineHeight(1.0), 1.2);
      expect(clampTextReaderLineHeight(2.5), 2.0);
      expect(clampTextReaderLineHeight(1.66), 1.7);
      expect(clampTextReaderTextPadding(4), 8);
      expect(clampTextReaderTextPadding(50), 40);
      expect(clampTextReaderTextPadding(21), 22);
    });
  });

  group('TextPageModel', () {
    test('groups lines into pages without splitting lines', () {
      final List<TextPageSlice> pages = groupTextLines(
        lineHeights: [20, 20, 20, 20, 20],
        pageHeight: 65,
      );
      expect(pages.map((p) => [p.lineStart, p.lineEnd]).toList(), [
        [0, 3],
        [3, 5],
      ]);
      expect(pages[0].top, 0);
      expect(pages[0].height, 60);
      expect(pages[1].top, 60);
      expect(pages[1].height, 40);
      expect(groupTextLines(lineHeights: const [], pageHeight: 100), isEmpty);
      final List<TextPageSlice> tall = groupTextLines(
        lineHeights: [90, 90],
        pageHeight: 50,
      );
      expect(tall.map((p) => [p.lineStart, p.lineEnd]).toList(), [
        [0, 1],
        [1, 2],
      ]);
    });

    test('paginates TextPainter lines at exact boundaries', () {
      final TextPainter painter = TextPainter(
        text: TextSpan(
          text: List<String>.filled(80, 'word').join(' '),
          style: const TextStyle(fontSize: 16, height: 1.5),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.justify,
      )..layout(maxWidth: 180);
      final int lineCount = painter.computeLineMetrics().length;
      final List<TextPageSlice> pages = paginateText(painter, pageHeight: 120);
      expect(pages.length, greaterThan(1));
      expect(pages.first.lineStart, 0);
      expect(pages.last.lineEnd, lineCount);
      int nextStart = 0;
      for (final TextPageSlice page in pages) {
        expect(page.lineStart, nextStart);
        expect(page.lineEnd, greaterThan(page.lineStart));
        nextStart = page.lineEnd;
      }
      painter.dispose();
    });

    test('builds single and double column spreads', () {
      expect(
        buildTextSpreads(
          pageCount: 5,
          twoColumns: false,
        ).map((spread) => spread.pageIndices).toList(),
        [
          [0],
          [1],
          [2],
          [3],
          [4],
        ],
      );
      expect(
        buildTextSpreads(
          pageCount: 5,
          twoColumns: true,
        ).map((spread) => spread.pageIndices).toList(),
        [
          [0, 1],
          [2, 3],
          [4],
        ],
      );
      expect(buildTextSpreads(pageCount: 0, twoColumns: true), isEmpty);
    });
  });
}
