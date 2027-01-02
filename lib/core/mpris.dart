import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum SuhamaMprisEventType {
  play,
  pause,
  playPause,
  stop,
  next,
  previous,
  seek,
  setPosition,
  setVolume,
  setRate,
}

class SuhamaMprisEvent {
  const SuhamaMprisEvent.play()
    : type = SuhamaMprisEventType.play,
      offsetUs = 0,
      positionUs = 0,
      volume = 0,
      rate = 1;

  const SuhamaMprisEvent.pause()
    : type = SuhamaMprisEventType.pause,
      offsetUs = 0,
      positionUs = 0,
      volume = 0,
      rate = 1;

  const SuhamaMprisEvent.playPause()
    : type = SuhamaMprisEventType.playPause,
      offsetUs = 0,
      positionUs = 0,
      volume = 0,
      rate = 1;

  const SuhamaMprisEvent.stop()
    : type = SuhamaMprisEventType.stop,
      offsetUs = 0,
      positionUs = 0,
      volume = 0,
      rate = 1;

  const SuhamaMprisEvent.next()
    : type = SuhamaMprisEventType.next,
      offsetUs = 0,
      positionUs = 0,
      volume = 0,
      rate = 1;

  const SuhamaMprisEvent.previous()
    : type = SuhamaMprisEventType.previous,
      offsetUs = 0,
      positionUs = 0,
      volume = 0,
      rate = 1;

  const SuhamaMprisEvent.seek(this.offsetUs)
    : type = SuhamaMprisEventType.seek,
      positionUs = 0,
      volume = 0,
      rate = 1;

  const SuhamaMprisEvent.setPosition(this.positionUs)
    : type = SuhamaMprisEventType.setPosition,
      offsetUs = 0,
      volume = 0,
      rate = 1;

  const SuhamaMprisEvent.setVolume(this.volume)
    : type = SuhamaMprisEventType.setVolume,
      offsetUs = 0,
      positionUs = 0,
      rate = 1;

  const SuhamaMprisEvent.setRate(this.rate)
    : type = SuhamaMprisEventType.setRate,
      offsetUs = 0,
      positionUs = 0,
      volume = 0;

  final SuhamaMprisEventType type;
  final int offsetUs;
  final int positionUs;
  final double volume;
  final double rate;
}

abstract final class SuhamaMpris {
  static const MethodChannel _channel = MethodChannel('com.vzpyr.suhama/mpris');
  static const EventChannel _eventsChannel = EventChannel(
    'com.vzpyr.suhama/mpris/events',
  );

  static const Duration playbackUpdateInterval = Duration(seconds: 2);

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  static Future<void> activate() async {
    if (!isSupported) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('activate');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  static Future<void> deactivate() async {
    if (!isSupported) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('deactivate');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  static Future<void> update({
    required String playbackStatus,
    required String trackId,
    required String title,
    required String artist,
    String? artUrl,
    required Duration position,
    required Duration duration,
    required double rate,
    required double volume,
    required bool canGoNext,
    required bool canGoPrevious,
    bool canPlay = true,
    bool canPause = true,
    bool canSeek = true,
  }) async {
    if (!isSupported) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('update', {
        'playbackStatus': playbackStatus,
        'trackId': trackId,
        'title': title,
        'artist': artist,
        if (artUrl != null && artUrl.isNotEmpty) 'artUrl': artUrl,
        'positionUs': position.inMicroseconds,
        'durationUs': duration.inMicroseconds,
        'rate': rate,
        'volume': volume.clamp(0.0, 1.0),
        'canGoNext': canGoNext,
        'canGoPrevious': canGoPrevious,
        'canPlay': canPlay,
        'canPause': canPause,
        'canSeek': canSeek,
      });
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  static Future<void> seeked(Duration position) async {
    if (!isSupported) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('seeked', {
        'positionUs': position.inMicroseconds,
      });
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  static Stream<SuhamaMprisEvent> get events {
    if (!isSupported) {
      return const Stream<SuhamaMprisEvent>.empty();
    }
    return _eventsChannel
        .receiveBroadcastStream()
        .map(decodeEvent)
        .where((SuhamaMprisEvent? event) => event != null)
        .cast<SuhamaMprisEvent>();
  }

  @visibleForTesting
  static SuhamaMprisEvent? decodeEvent(dynamic raw) {
    if (raw is! Map) {
      return null;
    }
    final String event = raw['event'] as String? ?? '';
    switch (event) {
      case 'play':
        return const SuhamaMprisEvent.play();
      case 'pause':
        return const SuhamaMprisEvent.pause();
      case 'playPause':
        return const SuhamaMprisEvent.playPause();
      case 'stop':
        return const SuhamaMprisEvent.stop();
      case 'next':
        return const SuhamaMprisEvent.next();
      case 'previous':
        return const SuhamaMprisEvent.previous();
      case 'seek':
        final num? offsetUs = raw['offsetUs'] as num?;
        if (offsetUs == null) {
          return null;
        }
        return SuhamaMprisEvent.seek(offsetUs.round());
      case 'setPosition':
        final num? positionUs = raw['positionUs'] as num?;
        if (positionUs == null) {
          return null;
        }
        return SuhamaMprisEvent.setPosition(positionUs.round());
      case 'setVolume':
        final num? volume = raw['volume'] as num?;
        if (volume == null || !volume.isFinite) {
          return null;
        }
        return SuhamaMprisEvent.setVolume(volume.toDouble().clamp(0.0, 1.0));
      case 'setRate':
        final num? rate = raw['rate'] as num?;
        if (rate == null || !rate.isFinite || rate <= 0) {
          return null;
        }
        return SuhamaMprisEvent.setRate(rate.toDouble().clamp(0.25, 3.0));
      default:
        return null;
    }
  }
}
