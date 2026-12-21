import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tsuzuri/core/enums.dart';
import 'package:tsuzuri/core/formatters.dart';
import 'package:tsuzuri/core/html_text.dart';
import 'package:tsuzuri/players/image/image_page_model.dart';
import 'package:tsuzuri/players/video/anime4k.dart';

void main() {
  group('AppFormatters', () {
    test('formats scores out of ten and percent', () {
      expect(AppFormatters.scoreOutOfTen(84), '8.4');
      expect(AppFormatters.scoreOutOfTen(8.63), '8.6');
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
      expect(AppFormatters.humanizeEnum('TV'), 'TV');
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
      expect(MediaDomain.novels.actionLabel, 'Read');
      expect(MediaDomain.tv.catalogAttribution, 'Simkl');
      expect(MediaDomain.novels.catalogAttribution, 'AniList');
    });
  });

  group('Anime4kPreset', () {
    test('references bundled shader assets that exist on disk', () {
      for (final Anime4kPreset preset in Anime4kPreset.values) {
        for (final String fileName in preset.shaderFiles) {
          expect(
            File('assets/shaders/$fileName').existsSync(),
            isTrue,
            reason: 'Missing shader asset $fileName for ${preset.name}',
          );
        }
      }
    });
  });

  group('ImagePageModel', () {
    test('sorts filenames with natural numeric ordering', () {
      final List<String> names = [
        '10.png',
        '2.png',
        '1.png',
        'ch2_11.jpg',
        'ch2_3.jpg',
      ];
      names.sort(compareNaturalNames);
      expect(names, ['1.png', '2.png', '10.png', 'ch2_3.jpg', 'ch2_11.jpg']);
    });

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
}
