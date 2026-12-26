import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http2/http2.dart' as http2;

class DohResolver {
  DohResolver({
    this.timeout = const Duration(seconds: 6),
    Future<Socket> Function(Uri endpoint)? http2SocketFactory,
  }) : _http2SocketFactory = http2SocketFactory;

  final Duration timeout;
  final Future<Socket> Function(Uri endpoint)? _http2SocketFactory;

  static const int _recordTypeA = 1;
  static const int _recordTypeAAAA = 28;
  static const int _minTtlSeconds = 30;
  static const int _maxTtlSeconds = 3600;
  static const int _maxCacheEntries = 256;

  static const Map<String, List<String>> _bootstrapHosts = {
    'cloudflare-dns.com': [
      '1.1.1.1',
      '1.0.0.1',
      '2606:4700:4700::1111',
      '2606:4700:4700::1001',
    ],
    'dns.google': [
      '8.8.8.8',
      '8.8.4.4',
      '2001:4860:4860::8888',
      '2001:4860:4860::8844',
    ],
    'dns.quad9.net': [
      '9.9.9.9',
      '149.112.112.112',
      '2620:fe::fe',
      '2620:fe::9',
    ],
    'dns.adguard-dns.com': [
      '94.140.14.14',
      '94.140.15.15',
      '2a10:50c0::ad1:ff',
      '2a10:50c0::ad2:ff',
    ],
  };

  final Map<String, _DnsCacheEntry> _cache = {};
  HttpClient? _client;

  void clearCache() {
    _cache.clear();
  }

  void close() {
    _client?.close(force: true);
    _client = null;
    _cache.clear();
  }

  HttpClient _ensureClient() {
    if (_client != null) {
      return _client!;
    }
    final HttpClient client = HttpOverrides.runWithHttpOverrides(
      () => HttpClient()
        ..connectionTimeout = timeout
        ..idleTimeout = const Duration(seconds: 30)
        ..userAgent = null,
      _PlainHttpOverrides(),
    );
    client.connectionFactory = _bootstrapConnectionFactory;
    _client = client;
    return client;
  }

  Future<ConnectionTask<Socket>> _bootstrapConnectionFactory(
    Uri uri,
    String? proxyHost,
    int? proxyPort,
  ) {
    final String normalizedHost = _normalizeHost(uri.host);
    final List<String>? bootstrapIps = _bootstrapHosts[normalizedHost];
    if (bootstrapIps == null || proxyHost != null) {
      final int port = uri.hasPort && uri.port > 0
          ? uri.port
          : (uri.scheme == 'https' ? 443 : 80);
      return uri.scheme == 'https'
          ? SecureSocket.startConnect(uri.host, port)
          : Socket.startConnect(uri.host, port);
    }
    final List<InternetAddress> addresses = [
      for (final String ip in bootstrapIps) ?InternetAddress.tryParse(ip),
    ];
    final int port = uri.hasPort && uri.port > 0
        ? uri.port
        : (uri.scheme == 'https' ? 443 : 80);
    return _startConnectToAddresses(
      addresses,
      port: port,
      secure: uri.scheme == 'https',
      tlsHost: uri.host,
      connectTimeout: timeout,
    );
  }

  static bool shouldBypassDoh(String host) {
    final String normalized = _normalizeHost(host);
    if (normalized.isEmpty ||
        normalized == 'localhost' ||
        normalized.endsWith('.local')) {
      return true;
    }
    return InternetAddress.tryParse(normalized) != null;
  }

  Future<List<InternetAddress>> resolve(
    String host, {
    required String dohUrl,
    bool bypassCache = false,
  }) async {
    final String normalizedHost = _normalizeHost(host);
    if (normalizedHost.isEmpty) {
      throw const SocketException('Empty host');
    }
    final InternetAddress? literal = InternetAddress.tryParse(normalizedHost);
    if (literal != null) {
      return [literal];
    }

    final Uri? endpoint = Uri.tryParse(dohUrl.trim());
    if (endpoint == null ||
        !endpoint.isAbsolute ||
        (endpoint.scheme != 'https' && endpoint.scheme != 'http') ||
        endpoint.host.isEmpty) {
      throw SocketException('Invalid DoH server URL: $dohUrl');
    }

    final String cacheKey = '${endpoint.toString()}|$normalizedHost';
    if (!bypassCache) {
      final _DnsCacheEntry? cached = _cache[cacheKey];
      if (cached != null) {
        if (DateTime.now().isBefore(cached.expiresAt)) {
          return cached.addresses;
        }
        _cache.remove(cacheKey);
      }
    }

    final List<_QueryOutcome> outcomes = await Future.wait([
      _queryType(endpoint, normalizedHost, _recordTypeA),
      _queryType(endpoint, normalizedHost, _recordTypeAAAA),
    ]);

    final List<InternetAddress> ipv4 = [];
    final List<InternetAddress> ipv6 = [];
    int? minTtl;
    Object? lastError;

    for (final _QueryOutcome outcome in outcomes) {
      if (outcome.error != null) {
        lastError = outcome.error;
        continue;
      }
      final DohDnsResponse parsed = outcome.response!;
      for (final InternetAddress address in parsed.addresses) {
        if (address.type == InternetAddressType.IPv4) {
          ipv4.add(address);
        } else if (address.type == InternetAddressType.IPv6) {
          ipv6.add(address);
        }
      }
      if (parsed.minTtlSeconds != null) {
        final int ttl = parsed.minTtlSeconds!;
        if (minTtl == null || ttl < minTtl) {
          minTtl = ttl;
        }
      }
    }

    final List<InternetAddress> combined = [...ipv4, ...ipv6];
    if (combined.isEmpty) {
      if (lastError != null) {
        throw SocketException(
          'DoH lookup failed for $normalizedHost: $lastError',
        );
      }
      throw SocketException('No DNS records found for $normalizedHost');
    }

    final int clampedTtl = (minTtl ?? _minTtlSeconds).clamp(
      _minTtlSeconds,
      _maxTtlSeconds,
    );
    _storeCache(
      cacheKey,
      _DnsCacheEntry(
        addresses: List<InternetAddress>.unmodifiable(combined),
        expiresAt: DateTime.now().add(Duration(seconds: clampedTtl)),
      ),
    );
    return combined;
  }

  Future<int> testServer(
    String dohUrl, {
    String testHost = 'example.com',
  }) async {
    final Stopwatch stopwatch = Stopwatch()..start();
    await resolve(testHost, dohUrl: dohUrl, bypassCache: true);
    stopwatch.stop();
    return stopwatch.elapsedMilliseconds;
  }

  Future<_QueryOutcome> _queryType(
    Uri endpoint,
    String host,
    int recordType,
  ) async {
    Object? http1Error;
    try {
      final Uint8List query = encodeDnsQuery(host, recordType);
      final HttpClientRequest request = await _ensureClient()
          .postUrl(endpoint)
          .timeout(timeout);
      request.persistentConnection = false;
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/dns-message',
      );
      request.headers.set(HttpHeaders.acceptHeader, 'application/dns-message');
      request.contentLength = query.length;
      request.add(query);
      final HttpClientResponse response = await request.close().timeout(
        timeout,
      );
      if (response.statusCode == HttpStatus.httpVersionNotSupported) {
        try {
          await response.drain<void>().timeout(timeout);
        } catch (_) {}
        try {
          final DohDnsResponse parsed = await _queryTypeHttp2(
            endpoint,
            host,
            recordType,
          );
          return _QueryOutcome.success(parsed);
        } catch (_) {
          return _QueryOutcome.failure(
            SocketException('DoH server returned HTTP ${response.statusCode}'),
          );
        }
      }
      if (response.statusCode != HttpStatus.ok) {
        try {
          await response.drain<void>().timeout(timeout);
        } catch (_) {}
        return _QueryOutcome.failure(
          SocketException('DoH server returned HTTP ${response.statusCode}'),
        );
      }
      final BytesBuilder builder = BytesBuilder(copy: false);
      await for (final List<int> chunk in response.timeout(timeout)) {
        builder.add(chunk);
      }
      final DohDnsResponse parsed = decodeDnsResponse(builder.takeBytes());
      return _QueryOutcome.success(parsed);
    } catch (error) {
      http1Error = error;
    }
    try {
      final DohDnsResponse parsed = await _queryTypeHttp2(
        endpoint,
        host,
        recordType,
      );
      return _QueryOutcome.success(parsed);
    } catch (_) {
      return _QueryOutcome.failure(http1Error);
    }
  }

  Future<DohDnsResponse> _queryTypeHttp2(
    Uri endpoint,
    String host,
    int recordType,
  ) async {
    final Uint8List query = encodeDnsQuery(host, recordType);
    final Future<Socket> socketFuture = _http2SocketFactory != null
        ? _http2SocketFactory(endpoint)
        : _connectHttp2(endpoint);
    final Socket socket = await socketFuture.timeout(timeout);
    final http2.ClientTransportConnection connection =
        http2.ClientTransportConnection.viaSocket(socket);
    try {
      final String path = endpoint.path.isEmpty ? '/' : endpoint.path;
      final String requestPath = endpoint.hasQuery
          ? '$path?${endpoint.query}'
          : path;
      final String authority = endpoint.hasPort
          ? '${endpoint.host}:${endpoint.port}'
          : endpoint.host;
      final http2.ClientTransportStream stream = connection.makeRequest([
        http2.Header.ascii(':method', 'POST'),
        http2.Header.ascii(':scheme', endpoint.scheme),
        http2.Header.ascii(':authority', authority),
        http2.Header.ascii(':path', requestPath),
        http2.Header.ascii('content-type', 'application/dns-message'),
        http2.Header.ascii('accept', 'application/dns-message'),
        http2.Header.ascii('content-length', '${query.length}'),
      ]);
      stream.sendData(query, endStream: true);
      int? status;
      final BytesBuilder builder = BytesBuilder(copy: false);
      await for (final http2.StreamMessage message
          in stream.incomingMessages.timeout(timeout)) {
        if (message is http2.HeadersStreamMessage) {
          for (final http2.Header header in message.headers) {
            if (utf8.decode(header.name) == ':status') {
              status = int.tryParse(utf8.decode(header.value));
            }
          }
        } else if (message is http2.DataStreamMessage) {
          builder.add(message.bytes);
        }
      }
      if (status != HttpStatus.ok) {
        throw SocketException('DoH server returned HTTP $status');
      }
      return decodeDnsResponse(builder.takeBytes());
    } finally {
      try {
        await connection.finish().timeout(timeout);
      } catch (_) {
        await connection.terminate();
      }
      socket.destroy();
    }
  }

  Future<Socket> _connectHttp2(Uri endpoint) async {
    final String host = endpoint.host;
    final int port = endpoint.hasPort
        ? endpoint.port
        : (endpoint.scheme == 'https' ? 443 : 80);
    if (endpoint.scheme != 'https') {
      return Socket.connect(host, port, timeout: timeout);
    }
    final String normalized = _normalizeHost(host);
    final List<String>? bootstrapIps = _bootstrapHosts[normalized];
    if (bootstrapIps == null || bootstrapIps.isEmpty) {
      final SecureSocket secured = await SecureSocket.connect(
        host,
        port,
        supportedProtocols: const ['h2'],
        timeout: timeout,
      );
      if (secured.selectedProtocol != 'h2') {
        secured.destroy();
        throw SocketException('$host did not negotiate HTTP/2');
      }
      return secured;
    }
    final List<InternetAddress> addresses = [
      for (final String ip in bootstrapIps) ?InternetAddress.tryParse(ip),
    ];
    Object? lastError;
    for (final InternetAddress address in addresses) {
      Socket? raw;
      try {
        raw = await Socket.connect(address, port, timeout: timeout);
        final SecureSocket secured = await SecureSocket.secure(
          raw,
          host: host,
          supportedProtocols: const ['h2'],
        ).timeout(timeout);
        if (secured.selectedProtocol != 'h2') {
          secured.destroy();
          throw SocketException('$host did not negotiate HTTP/2');
        }
        return secured;
      } catch (error) {
        raw?.destroy();
        lastError = error;
      }
    }
    throw SocketException(
      'Could not connect to $host: ${lastError ?? 'no reachable address'}',
    );
  }

  void _storeCache(String key, _DnsCacheEntry entry) {
    if (_cache.length >= _maxCacheEntries) {
      final DateTime now = DateTime.now();
      _cache.removeWhere(
        (_, _DnsCacheEntry value) => now.isAfter(value.expiresAt),
      );
      if (_cache.length >= _maxCacheEntries) {
        _cache.remove(_cache.keys.first);
      }
    }
    _cache[key] = entry;
  }

  static Future<ConnectionTask<Socket>> startConnectWithDoh(
    Uri uri, {
    required String dohUrl,
    required DohResolver resolver,
    Duration connectTimeout = const Duration(seconds: 6),
  }) async {
    final int port = uri.hasPort && uri.port > 0
        ? uri.port
        : (uri.scheme == 'https' || uri.scheme == 'wss' ? 443 : 80);
    final bool secure = uri.scheme == 'https' || uri.scheme == 'wss';
    bool cancelled = false;
    Socket? activeSocket;

    final Future<Socket> future = () async {
      final List<InternetAddress> addresses = await resolver.resolve(
        uri.host,
        dohUrl: dohUrl,
      );
      Object? lastError;
      for (final InternetAddress address in addresses) {
        if (cancelled) {
          throw const SocketException('Connection cancelled');
        }
        Socket? raw;
        try {
          raw = await Socket.connect(address, port, timeout: connectTimeout);
          if (cancelled) {
            raw.destroy();
            throw const SocketException('Connection cancelled');
          }
          if (secure) {
            activeSocket = raw;
            final SecureSocket secured = await SecureSocket.secure(
              raw,
              host: uri.host,
            ).timeout(connectTimeout);
            if (cancelled) {
              secured.destroy();
              throw const SocketException('Connection cancelled');
            }
            activeSocket = secured;
            return secured;
          }
          activeSocket = raw;
          return raw;
        } catch (error) {
          raw?.destroy();
          lastError = error;
        }
      }
      throw SocketException(
        'Could not connect to ${uri.host}: ${lastError ?? 'no reachable address'}',
      );
    }();

    return ConnectionTask.fromSocket(future, () {
      cancelled = true;
      activeSocket?.destroy();
    });
  }

  static Future<ConnectionTask<Socket>> _startConnectToAddresses(
    List<InternetAddress> addresses, {
    required int port,
    required bool secure,
    required String tlsHost,
    required Duration connectTimeout,
  }) async {
    bool cancelled = false;
    Socket? activeSocket;
    final Future<Socket> future = () async {
      Object? lastError;
      for (final InternetAddress address in addresses) {
        if (cancelled) {
          throw const SocketException('Connection cancelled');
        }
        Socket? raw;
        try {
          raw = await Socket.connect(address, port, timeout: connectTimeout);
          if (cancelled) {
            raw.destroy();
            throw const SocketException('Connection cancelled');
          }
          if (secure) {
            activeSocket = raw;
            final SecureSocket secured = await SecureSocket.secure(
              raw,
              host: tlsHost,
            ).timeout(connectTimeout);
            if (cancelled) {
              secured.destroy();
              throw const SocketException('Connection cancelled');
            }
            activeSocket = secured;
            return secured;
          }
          activeSocket = raw;
          return raw;
        } catch (error) {
          raw?.destroy();
          lastError = error;
        }
      }
      throw SocketException(
        'Could not connect to $tlsHost: ${lastError ?? 'no reachable address'}',
      );
    }();
    return ConnectionTask.fromSocket(future, () {
      cancelled = true;
      activeSocket?.destroy();
    });
  }

  static Uint8List encodeDnsQuery(String host, int recordType) {
    final String normalized = _normalizeHost(host);
    final List<String> labels = normalized
        .split('.')
        .where((String part) => part.isNotEmpty)
        .toList();
    final BytesBuilder builder = BytesBuilder(copy: false);
    builder.add(const [
      0x00,
      0x00,
      0x01,
      0x00,
      0x00,
      0x01,
      0x00,
      0x00,
      0x00,
      0x00,
      0x00,
      0x00,
    ]);
    for (final String label in labels) {
      final List<int> bytes = utf8.encode(label);
      if (bytes.isEmpty || bytes.length > 63) {
        throw FormatException('Invalid DNS label: $label');
      }
      builder.addByte(bytes.length);
      builder.add(bytes);
    }
    builder.addByte(0x00);
    builder.addByte((recordType >> 8) & 0xFF);
    builder.addByte(recordType & 0xFF);
    builder.add(const [0x00, 0x01]);
    return builder.takeBytes();
  }

  static DohDnsResponse decodeDnsResponse(Uint8List bytes) {
    if (bytes.length < 12) {
      throw const FormatException('DNS response is too short');
    }
    final int flags = (bytes[2] << 8) | bytes[3];
    final bool isResponse = (flags & 0x8000) != 0;
    if (!isResponse) {
      throw const FormatException('DNS packet is not a response');
    }
    final int rcode = flags & 0x000F;
    if (rcode == 3) {
      return const DohDnsResponse(addresses: [], minTtlSeconds: null);
    }
    if (rcode != 0) {
      throw SocketException('DNS server returned error code $rcode');
    }

    final int qdCount = (bytes[4] << 8) | bytes[5];
    final int anCount = (bytes[6] << 8) | bytes[7];
    int offset = 12;

    for (int i = 0; i < qdCount; i++) {
      offset = _skipDnsName(bytes, offset);
      if (offset + 4 > bytes.length) {
        throw const FormatException('Truncated DNS question');
      }
      offset += 4;
    }

    final List<InternetAddress> addresses = [];
    int? minTtl;

    for (int i = 0; i < anCount; i++) {
      offset = _skipDnsName(bytes, offset);
      if (offset + 10 > bytes.length) {
        throw const FormatException('Truncated DNS answer');
      }
      final int type = (bytes[offset] << 8) | bytes[offset + 1];
      final int ttl =
          (bytes[offset + 4] << 24) |
          (bytes[offset + 5] << 16) |
          (bytes[offset + 6] << 8) |
          bytes[offset + 7];
      final int rdLength = (bytes[offset + 8] << 8) | bytes[offset + 9];
      offset += 10;
      if (offset + rdLength > bytes.length) {
        throw const FormatException('Truncated DNS record data');
      }
      if (type == _recordTypeA && rdLength == 4) {
        addresses.add(
          InternetAddress.fromRawAddress(
            Uint8List.sublistView(bytes, offset, offset + 4),
            type: InternetAddressType.IPv4,
          ),
        );
        if (minTtl == null || ttl < minTtl) {
          minTtl = ttl;
        }
      } else if (type == _recordTypeAAAA && rdLength == 16) {
        addresses.add(
          InternetAddress.fromRawAddress(
            Uint8List.sublistView(bytes, offset, offset + 16),
            type: InternetAddressType.IPv6,
          ),
        );
        if (minTtl == null || ttl < minTtl) {
          minTtl = ttl;
        }
      }
      offset += rdLength;
    }

    return DohDnsResponse(addresses: addresses, minTtlSeconds: minTtl);
  }

  static int _skipDnsName(Uint8List bytes, int offset) {
    int current = offset;
    int steps = 0;
    while (current < bytes.length) {
      if (steps++ > bytes.length) {
        throw const FormatException('DNS name pointer loop');
      }
      final int length = bytes[current];
      if (length == 0) {
        return current + 1;
      }
      if ((length & 0xC0) == 0xC0) {
        if (current + 1 >= bytes.length) {
          throw const FormatException('Truncated DNS name pointer');
        }
        return current + 2;
      }
      current += 1 + length;
    }
    throw const FormatException('Unterminated DNS name');
  }

  static String _normalizeHost(String raw) {
    String host = raw.trim().toLowerCase();
    if (host.startsWith('[') && host.endsWith(']')) {
      host = host.substring(1, host.length - 1);
    }
    while (host.endsWith('.')) {
      host = host.substring(0, host.length - 1);
    }
    return host;
  }
}

class _PlainHttpOverrides extends HttpOverrides {}

class _DnsCacheEntry {
  const _DnsCacheEntry({required this.addresses, required this.expiresAt});

  final List<InternetAddress> addresses;
  final DateTime expiresAt;
}

class DohDnsResponse {
  const DohDnsResponse({required this.addresses, required this.minTtlSeconds});

  final List<InternetAddress> addresses;
  final int? minTtlSeconds;
}

class _QueryOutcome {
  const _QueryOutcome._({this.response, this.error});

  factory _QueryOutcome.success(DohDnsResponse response) =>
      _QueryOutcome._(response: response);

  factory _QueryOutcome.failure(Object error) => _QueryOutcome._(error: error);

  final DohDnsResponse? response;
  final Object? error;
}
