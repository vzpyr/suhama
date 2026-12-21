import 'package:dio/dio.dart';

import 'config.dart';

class AppNetworkException implements Exception {
  const AppNetworkException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

Dio createAppDio() {
  return Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 15),
      headers: const {'User-Agent': AppConfig.userAgent},
    ),
  );
}

String describeDioError(Object error) {
  if (error is AppNetworkException) {
    return error.message;
  }
  if (error is DioException) {
    final int? status = error.response?.statusCode;
    if (status == 401) {
      return 'Authentication required';
    }
    if (status == 404) {
      return 'Item not found';
    }
    if (status == 429) {
      return 'Rate limit reached';
    }
    if (status != null && status >= 500) {
      return 'Server error ($status)';
    }
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => 'Request timed out',
      DioExceptionType.connectionError => 'Network unavailable',
      DioExceptionType.cancel => 'Request cancelled',
      _ => status != null ? 'HTTP $status' : 'Network error',
    };
  }
  return error.toString();
}
