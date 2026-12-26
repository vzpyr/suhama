import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import '../core/config.dart';
import 'discord_models.dart';

class DiscordUserProfile {
  const DiscordUserProfile({
    required this.id,
    required this.username,
    this.globalName,
  });

  final String id;
  final String username;
  final String? globalName;

  String get displayName {
    final String? global = globalName?.trim();
    if (global != null && global.isNotEmpty) {
      return global;
    }
    return username;
  }
}

class DiscordGatewayException implements Exception {
  const DiscordGatewayException(this.message, {this.isAuthError = false});

  final String message;
  final bool isAuthError;

  @override
  String toString() => message;
}

class DiscordGatewayClient {
  DiscordGatewayClient({required Dio dio}) : _dio = dio;

  final Dio _dio;
  final Map<String, String?> _externalAssetCache = {};

  Future<DiscordUserProfile> fetchProfile(String token) async {
    final String cleaned = cleanDiscordToken(token);
    if (cleaned.isEmpty) {
      throw const DiscordGatewayException(
        'Discord token is empty',
        isAuthError: true,
      );
    }
    try {
      final Response<dynamic> response = await _dio.get<dynamic>(
        '${AppConfig.discordApiBase}/users/@me',
        options: Options(headers: {'Authorization': cleaned}),
      );
      final dynamic data = response.data;
      if (data is! Map) {
        throw const DiscordGatewayException('Unexpected response from Discord');
      }
      final String id = data['id']?.toString() ?? '';
      final String username = data['username']?.toString() ?? '';
      if (id.isEmpty || username.isEmpty) {
        throw const DiscordGatewayException('Unexpected response from Discord');
      }
      final String? globalName = data['global_name']?.toString();
      return DiscordUserProfile(
        id: id,
        username: username,
        globalName: globalName,
      );
    } on DioException catch (error) {
      final int? status = error.response?.statusCode;
      if (status == 401 || status == 403) {
        throw const DiscordGatewayException(
          'Discord token is invalid or expired',
          isAuthError: true,
        );
      }
      throw DiscordGatewayException(
        'Could not reach Discord: ${error.message ?? 'network error'}',
      );
    }
  }

  Future<String?> resolveExternalAsset(String token, String imageUrl) async {
    final String cleanedUrl = imageUrl.trim();
    if (cleanedUrl.isEmpty) {
      return null;
    }
    if (_externalAssetCache.containsKey(cleanedUrl)) {
      return _externalAssetCache[cleanedUrl];
    }
    final String cleanedToken = cleanDiscordToken(token);
    if (cleanedToken.isEmpty) {
      return null;
    }
    try {
      final Response<dynamic> response = await _dio.post<dynamic>(
        '${AppConfig.discordApiBase}/applications/${AppConfig.discordApplicationId}/external-assets',
        data: {
          'urls': [cleanedUrl],
        },
        options: Options(
          headers: {
            'Authorization': cleanedToken,
            'Content-Type': 'application/json',
          },
        ),
      );
      final dynamic data = response.data;
      if (data is List && data.isNotEmpty) {
        final dynamic first = data.first;
        if (first is Map) {
          final String? externalPath = first['external_asset_path']?.toString();
          if (externalPath != null && externalPath.isNotEmpty) {
            final String resolved = externalPath.startsWith('mp:')
                ? externalPath
                : 'mp:$externalPath';
            _externalAssetCache[cleanedUrl] = resolved;
            return resolved;
          }
        }
      }
    } catch (_) {}
    _externalAssetCache[cleanedUrl] = null;
    return null;
  }
}

String cleanDiscordToken(String raw) {
  String cleaned = raw.trim();
  if (cleaned.length >= 2 &&
      ((cleaned.startsWith('"') && cleaned.endsWith('"')) ||
          (cleaned.startsWith("'") && cleaned.endsWith("'")))) {
    cleaned = cleaned.substring(1, cleaned.length - 1).trim();
  }
  return cleaned;
}

Map<String, dynamic> buildGatewayPresenceFrame({
  DiscordPresencePayload? payload,
  String? largeAssetKey,
}) {
  if (payload == null) {
    return {
      'op': 3,
      'd': {
        'since': 0,
        'activities': <Map<String, dynamic>>[],
        'status': 'online',
        'afk': false,
      },
    };
  }
  final Map<String, dynamic> activity = {
    'name': payload.name,
    'type': payload.type,
    'application_id': AppConfig.discordApplicationId,
    'details': payload.details,
    'status_display_type': 2,
  };
  if (payload.state != null) {
    activity['state'] = payload.state;
  }
  if (payload.startMs != null || payload.endMs != null) {
    activity['timestamps'] = {
      if (payload.startMs != null) 'start': payload.startMs,
      if (payload.endMs != null) 'end': payload.endMs,
    };
  }
  if (largeAssetKey != null && largeAssetKey.isNotEmpty) {
    activity['assets'] = {
      'large_image': largeAssetKey,
      if (payload.largeImageText != null) 'large_text': payload.largeImageText,
    };
  }
  return {
    'op': 3,
    'd': {
      'since': 0,
      'activities': [activity],
      'status': 'online',
      'afk': false,
    },
  };
}

class DiscordGatewayTransport {
  DiscordGatewayTransport({
    required DiscordGatewayClient client,
    Future<WebSocket> Function(String url)? connector,
    void Function(DiscordConnectionState state)? onState,
  }) : _client = client,
       _connector = connector ?? WebSocket.connect,
       _onState = onState;

  final DiscordGatewayClient _client;
  final Future<WebSocket> Function(String url) _connector;
  final void Function(DiscordConnectionState state)? _onState;

  WebSocket? _socket;
  StreamSubscription<dynamic>? _socketSub;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  String? _token;
  int? _sequence;
  bool _ready = false;
  bool _connecting = false;
  bool _disposed = false;
  bool _shouldStayConnected = false;
  int _reconnectAttempts = 0;
  DiscordPresencePayload? _pendingPayload;

  bool get isConnected => _socket != null && _ready;

  Future<void> setPresence(String token, DiscordPresencePayload payload) async {
    if (_disposed) {
      return;
    }
    final String cleaned = cleanDiscordToken(token);
    if (cleaned.isEmpty) {
      _emit(
        const DiscordConnectionState(
          status: DiscordConnectionStatus.disconnected,
          activeMode: DiscordMode.gateway,
          message: 'Log in to enable direct gateway presence',
        ),
      );
      return;
    }
    if (_token != null && _token != cleaned) {
      await _closeSocket();
    }
    _token = cleaned;
    _pendingPayload = payload;
    _shouldStayConnected = true;
    if (isConnected) {
      await _sendPresence(payload);
      return;
    }
    await _connect();
  }

  Future<void> clearPresence() async {
    _pendingPayload = null;
    _shouldStayConnected = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (isConnected) {
      _sendJson(buildGatewayPresenceFrame());
    }
    await _closeSocket();
  }

  Future<void> disconnect() async {
    await clearPresence();
    _token = null;
    _reconnectAttempts = 0;
  }

  Future<void> dispose() async {
    _disposed = true;
    await disconnect();
  }

  Future<void> _connect() async {
    if (_disposed || _connecting || !_shouldStayConnected || _token == null) {
      return;
    }
    _connecting = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _emit(
      const DiscordConnectionState(
        status: DiscordConnectionStatus.connecting,
        activeMode: DiscordMode.gateway,
      ),
    );
    try {
      final WebSocket socket = await _connector(AppConfig.discordGatewayUrl)
          .timeout(const Duration(seconds: 15));
      if (_disposed || !_shouldStayConnected) {
        await socket.close();
        _connecting = false;
        return;
      }
      _socket = socket;
      _ready = false;
      _sequence = null;
      _socketSub = socket.listen(
        _handleMessage,
        onError: (_) => _handleClose(socket.closeCode),
        onDone: () => _handleClose(socket.closeCode),
        cancelOnError: false,
      );
    } catch (error) {
      _connecting = false;
      _emit(
        DiscordConnectionState(
          status: DiscordConnectionStatus.error,
          activeMode: DiscordMode.gateway,
          message: 'Could not connect to Discord gateway: $error',
        ),
      );
      _scheduleReconnect();
    }
  }

  void _handleMessage(dynamic raw) {
    if (raw is! String) {
      return;
    }
    final dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return;
    }
    if (decoded is! Map) {
      return;
    }
    final dynamic seq = decoded['s'];
    if (seq is int) {
      _sequence = seq;
    }
    final int? op = decoded['op'] is int ? decoded['op'] as int : null;
    final String? event = decoded['t']?.toString();
    final dynamic data = decoded['d'];

    switch (op) {
      case 10:
        final int intervalMs =
            (data is Map && data['heartbeat_interval'] is int)
            ? data['heartbeat_interval'] as int
            : 41250;
        _startHeartbeat(intervalMs);
        _sendIdentify();
      case 1:
        _sendHeartbeat();
      case 7:
        _handleClose(null);
      case 9:
        _handleClose(null);
      case 0:
        if (event == 'READY') {
          _connecting = false;
          _ready = true;
          _reconnectAttempts = 0;
          String? username;
          if (data is Map && data['user'] is Map) {
            final Map<dynamic, dynamic> user = data['user'] as Map;
            username =
                user['global_name']?.toString() ?? user['username']?.toString();
          }
          _emit(
            DiscordConnectionState(
              status: DiscordConnectionStatus.connected,
              activeMode: DiscordMode.gateway,
              username: username,
            ),
          );
          final DiscordPresencePayload? pending = _pendingPayload;
          if (pending != null) {
            unawaited(_sendPresence(pending));
          }
        }
      default:
        break;
    }
  }

  void _startHeartbeat(int intervalMs) {
    _heartbeatTimer?.cancel();
    final int clampedMs = intervalMs.clamp(5000, 120000);
    _heartbeatTimer = Timer.periodic(
      Duration(milliseconds: clampedMs),
      (_) => _sendHeartbeat(),
    );
  }

  void _sendHeartbeat() {
    _sendJson({'op': 1, 'd': _sequence});
  }

  void _sendIdentify() {
    final String? token = _token;
    if (token == null || token.isEmpty) {
      return;
    }
    _sendJson({
      'op': 2,
      'd': {
        'token': token,
        'capabilities': 0,
        'properties': {
          'os': Platform.operatingSystem,
          'browser': AppConfig.appName,
          'device': AppConfig.appName,
        },
        'presence': {
          'activities': <Map<String, dynamic>>[],
          'status': 'online',
          'since': 0,
          'afk': false,
        },
      },
    });
  }

  Future<void> _sendPresence(DiscordPresencePayload payload) async {
    final String? token = _token;
    if (token == null || !isConnected) {
      return;
    }
    _sendJson(buildGatewayPresenceFrame(payload: payload));
    final String? imageUrl = payload.largeImageUrl;
    if (imageUrl == null) {
      return;
    }
    final String? largeAssetKey = await _client.resolveExternalAsset(
      token,
      imageUrl,
    );
    if (largeAssetKey == null || !isConnected || _pendingPayload != payload) {
      return;
    }
    _sendJson(
      buildGatewayPresenceFrame(payload: payload, largeAssetKey: largeAssetKey),
    );
  }

  void _sendJson(Map<String, dynamic> payload) {
    final WebSocket? socket = _socket;
    if (socket == null) {
      return;
    }
    try {
      socket.add(jsonEncode(payload));
    } catch (_) {}
  }

  void _handleClose(int? closeCode) {
    _connecting = false;
    _ready = false;
    unawaited(_closeSocket());
    if (!_shouldStayConnected || _disposed) {
      return;
    }
    if (closeCode == 4004) {
      _shouldStayConnected = false;
      _emit(
        const DiscordConnectionState(
          status: DiscordConnectionStatus.error,
          activeMode: DiscordMode.gateway,
          message: 'Discord token is invalid or expired',
        ),
      );
      return;
    }
    if (closeCode == 4010 ||
        closeCode == 4011 ||
        closeCode == 4012 ||
        closeCode == 4013 ||
        closeCode == 4014) {
      _shouldStayConnected = false;
      _emit(
        DiscordConnectionState(
          status: DiscordConnectionStatus.error,
          activeMode: DiscordMode.gateway,
          message: 'Discord gateway closed with code $closeCode',
        ),
      );
      return;
    }
    _emit(
      DiscordConnectionState(
        status: DiscordConnectionStatus.disconnected,
        activeMode: DiscordMode.gateway,
        message: closeCode != null
            ? 'Reconnecting to Discord ($closeCode)'
            : 'Reconnecting to Discord',
      ),
    );
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed || !_shouldStayConnected || _reconnectAttempts >= 4) {
      return;
    }
    _reconnectTimer?.cancel();
    final int seconds = 2 << _reconnectAttempts;
    _reconnectAttempts += 1;
    _reconnectTimer = Timer(Duration(seconds: seconds), () {
      unawaited(_connect());
    });
  }

  Future<void> _closeSocket() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    final StreamSubscription<dynamic>? sub = _socketSub;
    _socketSub = null;
    await sub?.cancel();
    final WebSocket? socket = _socket;
    _socket = null;
    _ready = false;
    if (socket != null) {
      try {
        await socket.close();
      } catch (_) {}
    }
  }

  void _emit(DiscordConnectionState state) {
    if (!_disposed) {
      _onState?.call(state);
    }
  }
}
