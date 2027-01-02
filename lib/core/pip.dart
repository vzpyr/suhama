import 'dart:async';

import 'package:flutter/services.dart';

enum SuhamaPipEventType { started, stopped, play, seekBy, failed }

class SuhamaPipEvent {
  const SuhamaPipEvent.started()
    : type = SuhamaPipEventType.started,
      playing = false,
      seconds = 0,
      message = null;

  const SuhamaPipEvent.stopped()
    : type = SuhamaPipEventType.stopped,
      playing = false,
      seconds = 0,
      message = null;

  const SuhamaPipEvent.play(this.playing)
    : type = SuhamaPipEventType.play,
      seconds = 0,
      message = null;

  const SuhamaPipEvent.seekBy(this.seconds)
    : type = SuhamaPipEventType.seekBy,
      playing = false,
      message = null;

  const SuhamaPipEvent.failed(this.message)
    : type = SuhamaPipEventType.failed,
      playing = false,
      seconds = 0;

  final SuhamaPipEventType type;
  final bool playing;
  final double seconds;
  final String? message;
}

abstract final class SuhamaPip {
  static const MethodChannel _channel = MethodChannel('com.vzpyr.suhama/pip');
  static const EventChannel _eventsChannel = EventChannel(
    'com.vzpyr.suhama/pip/events',
  );

  static const Duration playbackUpdateInterval = Duration(milliseconds: 500);

  static Future<bool> isSupported() async {
    try {
      return await _channel.invokeMethod<bool>('isSupported') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> isInPip() async {
    try {
      return await _channel.invokeMethod<bool>('isInPip') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> setEnabled({
    required bool enabled,
    int? width,
    int? height,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('setEnabled', {
            'enabled': enabled,
            if (width != null) 'width': width,
            if (height != null) 'height': height,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> enter() async {
    try {
      return await _channel.invokeMethod<bool>('enter') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> updatePlayback({
    required Duration position,
    required Duration duration,
    required bool playing,
  }) async {
    try {
      await _channel.invokeMethod<void>('updatePlayback', {
        'positionMs': position.inMilliseconds,
        'durationMs': duration.inMilliseconds,
        'playing': playing,
      });
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  static Stream<SuhamaPipEvent> get events {
    return _eventsChannel
        .receiveBroadcastStream()
        .map(_decodeEvent)
        .where((SuhamaPipEvent? event) => event != null)
        .cast<SuhamaPipEvent>();
  }

  static SuhamaPipEvent? _decodeEvent(dynamic raw) {
    if (raw is! Map) {
      return null;
    }
    final String event = raw['event'] as String? ?? '';
    switch (event) {
      case 'started':
        return const SuhamaPipEvent.started();
      case 'stopped':
        return const SuhamaPipEvent.stopped();
      case 'play':
        return SuhamaPipEvent.play(raw['playing'] as bool? ?? false);
      case 'seekBy':
        final num? seconds = raw['seconds'] as num?;
        if (seconds == null) {
          return null;
        }
        return SuhamaPipEvent.seekBy(seconds.toDouble());
      case 'failed':
        return SuhamaPipEvent.failed(
          raw['message'] as String? ?? 'Picture in picture failed',
        );
      default:
        return null;
    }
  }
}
