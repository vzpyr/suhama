import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import 'doh_proxy.dart';
import 'doh_resolver.dart';
import 'network_settings.dart';

final DohResolver appDohResolver = DohResolver();

NetworkSettings _activeNetworkSettings = const NetworkSettings();

NetworkSettings get activeNetworkSettings => _activeNetworkSettings;

final DohLoopbackProxy appDohProxy = DohLoopbackProxy(
  resolver: appDohResolver,
  dohUrlProvider: () => _activeNetworkSettings.resolvedDohUrl,
);

void applyNetworkSettings(NetworkSettings settings) {
  final String? previousDohUrl = _activeNetworkSettings.resolvedDohUrl;
  final String? nextDohUrl = settings.resolvedDohUrl;
  _activeNetworkSettings = settings;
  if (previousDohUrl != nextDohUrl) {
    appDohResolver.clearCache();
    if (nextDohUrl == null && appDohProxy.isRunning) {
      appDohProxy.stop();
    }
  }
}

void installNetworkOverrides(NetworkSettings settings) {
  NetworkSettingsNotifier.onSettingsChanged = applyNetworkSettings;
  applyNetworkSettings(settings);
  HttpOverrides.global = SuhamaHttpOverrides(
    settingsProvider: () => _activeNetworkSettings,
    resolver: appDohResolver,
  );
}

class SuhamaHttpOverrides extends HttpOverrides {
  SuhamaHttpOverrides({
    required this._settingsProvider,
    required this._resolver,
  });

  final NetworkSettings Function() _settingsProvider;
  final DohResolver _resolver;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final HttpClient client = super.createHttpClient(context);
    client.userAgent = _settingsProvider().resolvedUserAgent;
    client.connectionFactory = (Uri uri, String? proxyHost, int? proxyPort) {
      final NetworkSettings settings = _settingsProvider();
      final String? dohUrl = settings.resolvedDohUrl;
      if (dohUrl == null ||
          proxyHost != null ||
          DohResolver.shouldBypassDoh(uri.host)) {
        final int port = uri.hasPort && uri.port > 0
            ? uri.port
            : (uri.scheme == 'https' || uri.scheme == 'wss' ? 443 : 80);
        return uri.scheme == 'https' || uri.scheme == 'wss'
            ? SecureSocket.startConnect(uri.host, port)
            : Socket.startConnect(uri.host, port);
      }
      return DohResolver.startConnectWithDoh(
        uri,
        dohUrl: dohUrl,
        resolver: _resolver,
      );
    };
    return client;
  }
}

class AppNetworkException implements Exception {
  const AppNetworkException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

Dio createAppDio({NetworkSettings? settings}) {
  NetworkSettings effectiveSettings() => settings ?? _activeNetworkSettings;

  final Dio dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 15),
    ),
  );

  final HttpClientAdapter adapter = dio.httpClientAdapter;
  if (adapter is IOHttpClientAdapter) {
    adapter.createHttpClient = () {
      final HttpClient client = HttpClient();
      final NetworkSettings current = effectiveSettings();
      client.userAgent = current.resolvedUserAgent;
      client.connectionFactory = (Uri uri, String? proxyHost, int? proxyPort) {
        final NetworkSettings live = effectiveSettings();
        final String? dohUrl = live.resolvedDohUrl;
        if (dohUrl == null ||
            proxyHost != null ||
            DohResolver.shouldBypassDoh(uri.host)) {
          final int port = uri.hasPort && uri.port > 0
              ? uri.port
              : (uri.scheme == 'https' || uri.scheme == 'wss' ? 443 : 80);
          return uri.scheme == 'https' || uri.scheme == 'wss'
              ? SecureSocket.startConnect(uri.host, port)
              : Socket.startConnect(uri.host, port);
        }
        return DohResolver.startConnectWithDoh(
          uri,
          dohUrl: dohUrl,
          resolver: appDohResolver,
        );
      };
      return client;
    };
  }

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (RequestOptions options, RequestInterceptorHandler handler) {
        final Map<String, String> stringHeaders = {
          for (final MapEntry<String, dynamic> entry in options.headers.entries)
            if (entry.value != null) entry.key: entry.value.toString(),
        };
        final Map<String, String> applied = effectiveSettings().applyUserAgent(
          stringHeaders,
        );
        String resolvedUserAgent = effectiveSettings().resolvedUserAgent;
        for (final MapEntry<String, String> entry in applied.entries) {
          if (entry.key.toLowerCase() == 'user-agent' &&
              entry.value.trim().isNotEmpty) {
            resolvedUserAgent = entry.value;
            break;
          }
        }
        final List<String> uaKeys = [
          for (final String key in options.headers.keys)
            if (key.toLowerCase() == 'user-agent') key,
        ];
        for (final String key in uaKeys) {
          options.headers.remove(key);
        }
        options.headers['User-Agent'] = resolvedUserAgent;
        handler.next(options);
      },
    ),
  );

  return dio;
}

String describeAppError(Object error) {
  return cleanErrorText(describeDioError(error));
}

String cleanErrorText(String raw) {
  String message = raw.trim();
  final int newline = message.indexOf('\n');
  if (newline >= 0) {
    message = message.substring(0, newline).trim();
  }
  for (int i = 0; i < 3; i++) {
    final String cleaned = message
        .replaceFirst(RegExp(r'^(?:[A-Za-z]+)?Exception:\s*'), '')
        .replaceFirst(RegExp(r'^Could not [^:]+:\s*'), '')
        .trim();
    if (cleaned == message) {
      break;
    }
    message = cleaned;
  }
  return message;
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
