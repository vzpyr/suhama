import 'package:flutter_test/flutter_test.dart';
import 'package:suhama/core/mpris.dart';

void main() {
  group('SuhamaMpris.decodeEvent', () {
    test('decodes simple transport commands', () {
      expect(
        SuhamaMpris.decodeEvent({'event': 'play'})?.type,
        SuhamaMprisEventType.play,
      );
      expect(
        SuhamaMpris.decodeEvent({'event': 'pause'})?.type,
        SuhamaMprisEventType.pause,
      );
      expect(
        SuhamaMpris.decodeEvent({'event': 'playPause'})?.type,
        SuhamaMprisEventType.playPause,
      );
      expect(
        SuhamaMpris.decodeEvent({'event': 'stop'})?.type,
        SuhamaMprisEventType.stop,
      );
      expect(
        SuhamaMpris.decodeEvent({'event': 'next'})?.type,
        SuhamaMprisEventType.next,
      );
      expect(
        SuhamaMpris.decodeEvent({'event': 'previous'})?.type,
        SuhamaMprisEventType.previous,
      );
    });

    test('decodes seek and setPosition events', () {
      final SuhamaMprisEvent? seek = SuhamaMpris.decodeEvent({
        'event': 'seek',
        'offsetUs': -5000000,
      });
      expect(seek?.type, SuhamaMprisEventType.seek);
      expect(seek?.offsetUs, -5000000);

      final SuhamaMprisEvent? setPosition = SuhamaMpris.decodeEvent({
        'event': 'setPosition',
        'positionUs': 12345678,
      });
      expect(setPosition?.type, SuhamaMprisEventType.setPosition);
      expect(setPosition?.positionUs, 12345678);
    });

    test('clamps volume and rate events', () {
      final SuhamaMprisEvent? lowVol = SuhamaMpris.decodeEvent({
        'event': 'setVolume',
        'volume': -0.5,
      });
      expect(lowVol?.volume, 0.0);

      final SuhamaMprisEvent? highVol = SuhamaMpris.decodeEvent({
        'event': 'setVolume',
        'volume': 1.8,
      });
      expect(highVol?.volume, 1.0);

      final SuhamaMprisEvent? lowRate = SuhamaMpris.decodeEvent({
        'event': 'setRate',
        'rate': 0.1,
      });
      expect(lowRate?.rate, 0.25);

      final SuhamaMprisEvent? highRate = SuhamaMpris.decodeEvent({
        'event': 'setRate',
        'rate': 5.0,
      });
      expect(highRate?.rate, 3.0);
    });

    test('rejects invalid payloads', () {
      expect(SuhamaMpris.decodeEvent(null), isNull);
      expect(SuhamaMpris.decodeEvent('play'), isNull);
      expect(SuhamaMpris.decodeEvent({'event': 'unknown'}), isNull);
      expect(SuhamaMpris.decodeEvent({'event': 'seek'}), isNull);
      expect(SuhamaMpris.decodeEvent({'event': 'setPosition'}), isNull);
      expect(
        SuhamaMpris.decodeEvent({'event': 'setVolume', 'volume': double.nan}),
        isNull,
      );
      expect(SuhamaMpris.decodeEvent({'event': 'setRate', 'rate': 0}), isNull);
      expect(
        SuhamaMpris.decodeEvent({'event': 'setRate', 'rate': double.infinity}),
        isNull,
      );
    });
  });
}
