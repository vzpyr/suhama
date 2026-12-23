import 'package:dio/dio.dart';

import '../../core/network.dart';

class SkipInterval {
  const SkipInterval({
    required this.startTime,
    required this.endTime,
    required this.skipType,
  });

  final double startTime;
  final double endTime;
  final String skipType;

  bool contains(double seconds) =>
      seconds >= startTime && seconds < endTime - 1.5;
}

Future<SkipInterval?> fetchAniSkipIntro({
  required int malId,
  required int episodeNumber,
  Duration? episodeLength,
  Dio? dio,
}) async {
  if (malId <= 0 || episodeNumber <= 0) {
    return null;
  }
  final double lengthSeconds =
      episodeLength != null && episodeLength > Duration.zero
      ? episodeLength.inMilliseconds / 1000.0
      : 0.0;
  final Dio client = dio ?? createAppDio();
  try {
    final Response<dynamic> response = await client.get<dynamic>(
      'https://api.aniskip.com/v2/skip-times/$malId/$episodeNumber'
      '?types[]=op&types[]=mixed-op'
      '&episodeLength=${lengthSeconds.toStringAsFixed(3)}',
    );
    return parseAniSkipIntro(response.data);
  } on DioException {
    return null;
  } catch (_) {
    return null;
  }
}

SkipInterval? parseAniSkipIntro(dynamic raw) {
  if (raw is! Map) {
    return null;
  }
  if (raw['found'] != true) {
    return null;
  }
  final dynamic results = raw['results'];
  if (results is! List || results.isEmpty) {
    return null;
  }
  SkipInterval? mixedOp;
  for (final dynamic item in results) {
    if (item is! Map) {
      continue;
    }
    final String skipType = '${item['skipType'] ?? ''}'.trim();
    if (skipType != 'op' && skipType != 'mixed-op') {
      continue;
    }
    final dynamic interval = item['interval'];
    if (interval is! Map) {
      continue;
    }
    final double? start = _asDouble(interval['startTime']);
    final double? end = _asDouble(interval['endTime']);
    if (start == null || end == null || start < 0 || end <= start) {
      continue;
    }
    final SkipInterval parsed = SkipInterval(
      startTime: start,
      endTime: end,
      skipType: skipType,
    );
    if (skipType == 'op') {
      return parsed;
    }
    mixedOp ??= parsed;
  }
  return mixedOp;
}

double? _asDouble(dynamic value) {
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    return double.tryParse(value);
  }
  return null;
}
