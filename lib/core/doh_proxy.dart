import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'doh_resolver.dart';

class DohLoopbackProxy {
  DohLoopbackProxy({
    required this._resolver,
    required this._dohUrlProvider,
    this.connectTimeout = const Duration(seconds: 8),
  });

  final DohResolver _resolver;
  final String? Function() _dohUrlProvider;
  final Duration connectTimeout;

  static const int _maxHeaderBytes = 64 * 1024;

  ServerSocket? _server;
  Future<String>? _starting;

  bool get isRunning => _server != null;

  String? get proxyUrl {
    final ServerSocket? server = _server;
    if (server == null) {
      return null;
    }
    return 'http://127.0.0.1:${server.port}';
  }

  Future<String> ensureStarted() async {
    final String? existing = proxyUrl;
    if (existing != null) {
      return existing;
    }
    final Future<String>? pending = _starting;
    if (pending != null) {
      return pending;
    }
    final Future<String> startFuture = () async {
      final ServerSocket server = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      _server = server;
      server.listen(
        _handleClient,
        onError: (_) {},
        onDone: () {
          if (_server == server) {
            _server = null;
          }
        },
      );
      return 'http://127.0.0.1:${server.port}';
    }();
    _starting = startFuture;
    try {
      return await startFuture;
    } finally {
      if (_starting == startFuture) {
        _starting = null;
      }
    }
  }

  Future<void> stop() async {
    final ServerSocket? server = _server;
    _server = null;
    await server?.close();
  }

  Future<void> _handleClient(Socket client) async {
    unawaited(client.done.catchError((_) {}));
    Socket? upstream;
    StreamSubscription<Uint8List>? clientSub;
    try {
      final BytesBuilder buffer = BytesBuilder(copy: false);
      final Completer<int> headerEnd = Completer<int>();
      bool pausedForSetup = false;

      clientSub = client.listen(
        (Uint8List chunk) {
          if (pausedForSetup) {
            return;
          }
          buffer.add(chunk);
          final Uint8List current = buffer.toBytes();
          final int index = _findHeaderEnd(current);
          if (index >= 0) {
            pausedForSetup = true;
            clientSub?.pause();
            if (!headerEnd.isCompleted) {
              headerEnd.complete(index);
            }
            return;
          }
          if (current.length > _maxHeaderBytes && !headerEnd.isCompleted) {
            headerEnd.completeError(
              const FormatException('HTTP header too large'),
            );
          }
        },
        onError: (Object error) {
          if (!headerEnd.isCompleted) {
            headerEnd.completeError(error);
          }
        },
        onDone: () {
          if (!headerEnd.isCompleted) {
            headerEnd.complete(-1);
          }
        },
        cancelOnError: true,
      );

      final int endIndex = await headerEnd.future;
      if (endIndex < 0) {
        client.destroy();
        return;
      }

      final Uint8List allBytes = buffer.takeBytes();
      final String headerText = latin1.decode(
        Uint8List.sublistView(allBytes, 0, endIndex),
      );
      final Uint8List trailingBytes = endIndex + 4 < allBytes.length
          ? Uint8List.sublistView(allBytes, endIndex + 4)
          : Uint8List(0);

      final List<String> lines = headerText.split('\r\n');
      if (lines.isEmpty) {
        await _sendErrorAndClose(client, 400, 'Bad Request');
        return;
      }
      final List<String> requestParts = lines.first.split(' ');
      if (requestParts.length < 3) {
        await _sendErrorAndClose(client, 400, 'Bad Request');
        return;
      }

      final String method = requestParts[0].toUpperCase();
      final String target = requestParts[1];
      final String version = requestParts[2];

      if (method == 'CONNECT') {
        await _handleConnect(client, clientSub, target, trailingBytes);
        return;
      }

      final Uri? uri = Uri.tryParse(target);
      if (uri == null ||
          !uri.isAbsolute ||
          uri.scheme != 'http' ||
          uri.host.isEmpty) {
        await _sendErrorAndClose(client, 400, 'Bad Request');
        return;
      }
      final int port = uri.hasPort ? uri.port : 80;
      upstream = await _connectWithDoh(uri.host, port);
      unawaited(upstream.done.catchError((_) {}));

      final String path = uri.path.isEmpty ? '/' : uri.path;
      final String originTarget = uri.hasQuery ? '$path?${uri.query}' : path;
      final StringBuffer out = StringBuffer()
        ..write('$method $originTarget $version\r\n');
      for (int i = 1; i < lines.length; i++) {
        final String line = lines[i];
        if (line.isEmpty) {
          continue;
        }
        final int colon = line.indexOf(':');
        if (colon <= 0) {
          continue;
        }
        final String name = line.substring(0, colon).trim().toLowerCase();
        if (name == 'proxy-connection' || name == 'connection') {
          continue;
        }
        out.write('$line\r\n');
      }
      out.write('Connection: close\r\n\r\n');
      upstream.add(latin1.encode(out.toString()));
      if (trailingBytes.isNotEmpty) {
        upstream.add(trailingBytes);
      }

      _bridge(client, clientSub, upstream);
    } catch (_) {
      await clientSub?.cancel();
      upstream?.destroy();
      try {
        await _sendErrorAndClose(client, 502, 'Bad Gateway');
      } catch (_) {
        client.destroy();
      }
    }
  }

  Future<void> _handleConnect(
    Socket client,
    StreamSubscription<Uint8List> clientSub,
    String target,
    Uint8List trailingBytes,
  ) async {
    final _HostPort? parsed = _parseHostPort(target, defaultPort: 443);
    if (parsed == null) {
      await clientSub.cancel();
      await _sendErrorAndClose(client, 400, 'Bad Request');
      return;
    }

    final Socket upstream;
    try {
      upstream = await _connectWithDoh(parsed.host, parsed.port);
    } catch (_) {
      await clientSub.cancel();
      await _sendErrorAndClose(client, 502, 'Bad Gateway');
      return;
    }

    unawaited(upstream.done.catchError((_) {}));
    client.add(latin1.encode('HTTP/1.1 200 Connection Established\r\n\r\n'));
    if (trailingBytes.isNotEmpty) {
      upstream.add(trailingBytes);
    }
    _bridge(client, clientSub, upstream);
  }

  Future<Socket> _connectWithDoh(String host, int port) async {
    final String? dohUrl = _dohUrlProvider();
    if (dohUrl == null || DohResolver.shouldBypassDoh(host)) {
      return Socket.connect(host, port, timeout: connectTimeout);
    }
    final List<InternetAddress> addresses = await _resolver.resolve(
      host,
      dohUrl: dohUrl,
    );
    Object? lastError;
    for (final InternetAddress address in addresses) {
      try {
        return await Socket.connect(address, port, timeout: connectTimeout);
      } catch (error) {
        lastError = error;
      }
    }
    throw SocketException(
      'Could not connect to $host: ${lastError ?? 'no reachable address'}',
    );
  }

  void _bridge(
    Socket client,
    StreamSubscription<Uint8List> clientSub,
    Socket upstream,
  ) {
    bool closed = false;
    StreamSubscription<Uint8List>? upstreamSub;

    void closeBoth() {
      if (closed) {
        return;
      }
      closed = true;
      clientSub.cancel();
      upstreamSub?.cancel();
      client.destroy();
      upstream.destroy();
    }

    clientSub.onData((Uint8List data) {
      if (closed) {
        return;
      }
      try {
        upstream.add(data);
      } catch (_) {
        closeBoth();
      }
    });
    clientSub.onError((_) => closeBoth());
    clientSub.onDone(() => upstream.close().catchError((_) {}));
    clientSub.resume();

    upstreamSub = upstream.listen(
      (Uint8List data) {
        if (closed) {
          return;
        }
        try {
          client.add(data);
        } catch (_) {
          closeBoth();
        }
      },
      onError: (_) => closeBoth(),
      onDone: () {
        if (closed) {
          return;
        }
        client.close().then((_) => closeBoth(), onError: (_) => closeBoth());
      },
      cancelOnError: true,
    );
  }

  static Future<void> _sendErrorAndClose(
    Socket client,
    int statusCode,
    String reason,
  ) async {
    client.add(
      latin1.encode(
        'HTTP/1.1 $statusCode $reason\r\nContent-Length: 0\r\nConnection: close\r\n\r\n',
      ),
    );
    await client.flush();
    await client.close();
  }

  static int _findHeaderEnd(Uint8List bytes) {
    for (int i = 0; i <= bytes.length - 4; i++) {
      if (bytes[i] == 13 &&
          bytes[i + 1] == 10 &&
          bytes[i + 2] == 13 &&
          bytes[i + 3] == 10) {
        return i;
      }
    }
    return -1;
  }

  static _HostPort? _parseHostPort(String target, {required int defaultPort}) {
    final String trimmed = target.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    if (trimmed.startsWith('[')) {
      final int closeBracket = trimmed.indexOf(']');
      if (closeBracket <= 1) {
        return null;
      }
      final String host = trimmed.substring(1, closeBracket);
      final String rest = trimmed.substring(closeBracket + 1);
      if (rest.isEmpty) {
        return _HostPort(host: host, port: defaultPort);
      }
      if (!rest.startsWith(':')) {
        return null;
      }
      final int? port = int.tryParse(rest.substring(1));
      if (port == null || port <= 0 || port > 65535) {
        return null;
      }
      return _HostPort(host: host, port: port);
    }
    final int colon = trimmed.lastIndexOf(':');
    if (colon < 0) {
      return _HostPort(host: trimmed, port: defaultPort);
    }
    final String host = trimmed.substring(0, colon);
    final int? port = int.tryParse(trimmed.substring(colon + 1));
    if (host.isEmpty || port == null || port <= 0 || port > 65535) {
      return null;
    }
    return _HostPort(host: host, port: port);
  }
}

class _HostPort {
  const _HostPort({required this.host, required this.port});

  final String host;
  final int port;
}
