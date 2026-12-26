import 'dart:async';

import 'package:dart_discord_presence/dart_discord_presence.dart';

import '../core/config.dart';
import 'discord_models.dart';

DiscordActivityType _toIpcActivityType(int value) {
  return switch (value) {
    1 => DiscordActivityType.streaming,
    2 => DiscordActivityType.listening,
    3 => DiscordActivityType.watching,
    5 => DiscordActivityType.competing,
    _ => DiscordActivityType.playing,
  };
}

DiscordPresence toIpcPresence(DiscordPresencePayload payload) {
  final DiscordTimestamps? timestamps =
      payload.startMs != null || payload.endMs != null
      ? DiscordTimestamps(
          start: payload.startMs != null ? payload.startMs! ~/ 1000 : null,
          end: payload.endMs != null ? payload.endMs! ~/ 1000 : null,
        )
      : null;
  final DiscordAsset? largeAsset = payload.largeImageUrl != null
      ? DiscordAsset.fromUrl(
          payload.largeImageUrl!,
          text: payload.largeImageText,
        )
      : null;
  return DiscordPresence(
    type: _toIpcActivityType(payload.type),
    details: payload.details,
    state: payload.state,
    timestamps: timestamps,
    largeAsset: largeAsset,
    statusDisplayType: DiscordStatusDisplayType.details,
  );
}

class DiscordIpcTransport {
  DiscordIpcTransport({void Function(DiscordConnectionState state)? onState})
    : _onState = onState;

  final void Function(DiscordConnectionState state)? _onState;
  DiscordRPC? _rpc;
  StreamSubscription<DiscordReadyEvent>? _readySub;
  StreamSubscription<DiscordDisconnectedEvent>? _disconnectSub;
  StreamSubscription<DiscordErrorEvent>? _errorSub;
  bool _disposed = false;

  bool get isConnected => _rpc?.isConnected ?? false;

  Future<bool> connect() async {
    if (_disposed || !DiscordRPC.isAvailable) {
      return false;
    }
    if (_rpc?.isConnected ?? false) {
      return true;
    }
    await disconnect();
    _emit(
      const DiscordConnectionState(
        status: DiscordConnectionStatus.connecting,
        activeMode: DiscordMode.ipc,
      ),
    );
    final DiscordRPC rpc = DiscordRPC();
    _rpc = rpc;
    _readySub = rpc.onReady.listen((DiscordReadyEvent event) {
      _emit(
        DiscordConnectionState(
          status: DiscordConnectionStatus.connected,
          activeMode: DiscordMode.ipc,
          username: event.user.globalName ?? event.user.username,
        ),
      );
    });
    _disconnectSub = rpc.onDisconnected.listen((_) {
      _emit(
        const DiscordConnectionState(
          status: DiscordConnectionStatus.disconnected,
          activeMode: DiscordMode.ipc,
          message: 'Waiting for Discord desktop app',
        ),
      );
    });
    _errorSub = rpc.onError.listen((DiscordErrorEvent event) {
      _emit(
        DiscordConnectionState(
          status: DiscordConnectionStatus.error,
          activeMode: DiscordMode.ipc,
          message: event.message,
        ),
      );
    });
    try {
      await rpc.initialize(AppConfig.discordApplicationId);
      final user = rpc.connectedUser;
      _emit(
        DiscordConnectionState(
          status: DiscordConnectionStatus.connected,
          activeMode: DiscordMode.ipc,
          username: user?.globalName ?? user?.username,
        ),
      );
      return true;
    } on DiscordNotRunningException {
      await _teardownRpc();
      _emit(
        const DiscordConnectionState(
          status: DiscordConnectionStatus.disconnected,
          activeMode: DiscordMode.ipc,
          message: 'Discord desktop app is not running',
        ),
      );
      return false;
    } catch (error) {
      await _teardownRpc();
      _emit(
        DiscordConnectionState(
          status: DiscordConnectionStatus.error,
          activeMode: DiscordMode.ipc,
          message: 'Could not connect to Discord: $error',
        ),
      );
      return false;
    }
  }

  Future<void> setPresence(DiscordPresencePayload payload) async {
    if (_disposed || !DiscordRPC.isAvailable) {
      return;
    }
    if (!isConnected) {
      final bool connected = await connect();
      if (!connected) {
        return;
      }
    }
    final DiscordRPC? rpc = _rpc;
    if (rpc == null || !rpc.isConnected) {
      return;
    }
    try {
      await rpc.setPresence(toIpcPresence(payload));
    } catch (_) {
      await _teardownRpc();
      _emit(
        const DiscordConnectionState(
          status: DiscordConnectionStatus.disconnected,
          activeMode: DiscordMode.ipc,
          message: 'Discord desktop app disconnected',
        ),
      );
    }
  }

  Future<void> clearPresence() async {
    final DiscordRPC? rpc = _rpc;
    if (rpc == null || !rpc.isInitialized) {
      return;
    }
    try {
      await rpc.clearPresence();
    } catch (_) {}
  }

  Future<void> disconnect() async {
    await clearPresence();
    await _teardownRpc();
  }

  Future<void> dispose() async {
    _disposed = true;
    await disconnect();
  }

  Future<void> _teardownRpc() async {
    await _readySub?.cancel();
    await _disconnectSub?.cancel();
    await _errorSub?.cancel();
    _readySub = null;
    _disconnectSub = null;
    _errorSub = null;
    final DiscordRPC? rpc = _rpc;
    _rpc = null;
    if (rpc != null) {
      try {
        await rpc.dispose();
      } catch (_) {}
    }
  }

  void _emit(DiscordConnectionState state) {
    if (!_disposed) {
      _onState?.call(state);
    }
  }
}
