import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http2/http2.dart' as http2;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suhama/core/config.dart';
import 'package:suhama/core/doh_proxy.dart';
import 'package:suhama/core/doh_resolver.dart';
import 'package:suhama/core/network.dart';
import 'package:suhama/core/network_settings.dart';
import 'package:suhama/screens/settings/network_screen.dart';
import 'package:suhama/screens/settings/settings_screen.dart';
import 'package:suhama/screens/settings/settings_widgets.dart';
import 'package:suhama/theme/app_theme.dart';
import 'package:suhama/theme/suhama_tokens.dart';

Uint8List _buildDnsResponse(
  Uint8List query, {
  int rcode = 0,
  List<int>? ipv4,
  List<int>? ipv6,
  int ttl = 120,
}) {
  final BytesBuilder out = BytesBuilder(copy: false);
  final int qType = (query[query.length - 4] << 8) | query[query.length - 3];
  final bool includeA = qType == 1 && ipv4 != null;
  final bool includeAAAA = qType == 28 && ipv6 != null;
  final int anCount = (includeA ? 1 : 0) + (includeAAAA ? 1 : 0);

  out.add([
    query[0],
    query[1],
    0x81,
    0x80 | (rcode & 0x0F),
    0x00,
    0x01,
    0x00,
    anCount,
    0x00,
    0x00,
    0x00,
    0x00,
  ]);
  out.add(query.sublist(12));

  void writeAnswer(int type, List<int> rdata) {
    out.add([
      0xC0,
      0x0C,
      (type >> 8) & 0xFF,
      type & 0xFF,
      0x00,
      0x01,
      (ttl >> 24) & 0xFF,
      (ttl >> 16) & 0xFF,
      (ttl >> 8) & 0xFF,
      ttl & 0xFF,
      (rdata.length >> 8) & 0xFF,
      rdata.length & 0xFF,
      ...rdata,
    ]);
  }

  if (includeA) {
    writeAnswer(1, ipv4);
  }
  if (includeAAAA) {
    writeAnswer(28, ipv6);
  }
  return out.takeBytes();
}

void main() {
  test('validateDohUrl accepts valid https URLs and rejects invalid ones', () {
    expect(validateDohUrl(''), isNotNull);
    expect(validateDohUrl('http://1.1.1.1/dns-query'), isNotNull);
    expect(validateDohUrl('dns.example.com'), isNotNull);
    expect(validateDohUrl('https://'), isNotNull);
    expect(validateDohUrl('https://cloudflare-dns.com/dns-query'), isNull);
    expect(validateDohUrl('https://1.1.1.1/dns-query'), isNull);
  });

  test(
    'applyUserAgent respects explicit headers unless override is enabled',
    () {
      const NetworkSettings defaultMode = NetworkSettings(
        userAgentPreset: UserAgentPreset.chrome,
        overrideAllUserAgents: false,
      );
      expect(
        defaultMode.applyUserAgent({})['User-Agent'],
        UserAgentPreset.chrome.value,
      );
      expect(
        defaultMode.applyUserAgent({
          'user-agent': 'CustomExt/1.0',
        })['user-agent'],
        'CustomExt/1.0',
      );
      expect(
        defaultMode.applyUserAgent({'user-agent': '  '})['User-Agent'],
        UserAgentPreset.chrome.value,
      );

      const NetworkSettings overrideMode = NetworkSettings(
        userAgentPreset: UserAgentPreset.firefox,
        overrideAllUserAgents: true,
      );
      final Map<String, String> overridden = overrideMode.applyUserAgent({
        'user-agent': 'CustomExt/1.0',
      });
      expect(overridden.containsKey('user-agent'), isFalse);
      expect(overridden['User-Agent'], UserAgentPreset.firefox.value);
    },
  );

  test('toIsolateMap and fromIsolateMap round-trip settings', () {
    const NetworkSettings original = NetworkSettings(
      dohPreset: DohPreset.custom,
      customDohUrl: 'https://dns.example.com/dns-query',
      userAgentPreset: UserAgentPreset.custom,
      customUserAgent: 'MyBrowser/2.0',
      overrideAllUserAgents: true,
    );
    expect(NetworkSettings.fromIsolateMap(original.toIsolateMap()), original);
  });

  test('DohResolver encodes and decodes wireformat responses', () {
    final Uint8List query = DohResolver.encodeDnsQuery('example.com', 1);
    final Uint8List response = _buildDnsResponse(
      query,
      ipv4: [93, 184, 216, 34],
      ttl: 300,
    );
    final DohDnsResponse parsed = DohResolver.decodeDnsResponse(response);
    expect(parsed.addresses.length, 1);
    expect(parsed.addresses.first.address, '93.184.216.34');
    expect(parsed.minTtlSeconds, 300);

    final Uint8List nxResponse = _buildDnsResponse(query, rcode: 3);
    final DohDnsResponse parsedNx = DohResolver.decodeDnsResponse(nxResponse);
    expect(parsedNx.addresses, isEmpty);

    final Uint8List servFail = _buildDnsResponse(query, rcode: 2);
    expect(
      () => DohResolver.decodeDnsResponse(servFail),
      throwsA(isA<SocketException>()),
    );
  });

  test('DohResolver resolves via mock DoH, caches, and fails closed', () async {
    int requestCount = 0;
    bool failNext = false;
    final HttpServer dohServer = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(dohServer.close);
    dohServer.listen((HttpRequest req) async {
      requestCount++;
      final BytesBuilder body = BytesBuilder(copy: false);
      await for (final List<int> chunk in req) {
        body.add(chunk);
      }
      if (failNext) {
        req.response.statusCode = HttpStatus.internalServerError;
        await req.response.close();
        return;
      }
      final Uint8List packet = _buildDnsResponse(
        body.takeBytes(),
        ipv4: [127, 0, 0, 1],
        ttl: 60,
      );
      req.response.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/dns-message',
      );
      req.response.add(packet);
      await req.response.close();
    });

    final DohResolver resolver = DohResolver();
    addTearDown(resolver.close);
    final String dohUrl = 'http://127.0.0.1:${dohServer.port}/dns-query';

    final List<InternetAddress> first = await resolver.resolve(
      'stream.test',
      dohUrl: dohUrl,
    );
    expect(first.map((InternetAddress a) => a.address), ['127.0.0.1']);
    final int afterFirst = requestCount;
    expect(afterFirst, 2);

    final List<InternetAddress> cached = await resolver.resolve(
      'stream.test',
      dohUrl: dohUrl,
    );
    expect(cached.map((InternetAddress a) => a.address), ['127.0.0.1']);
    expect(requestCount, afterFirst);

    failNext = true;
    expect(
      resolver.resolve('blocked.test', dohUrl: dohUrl),
      throwsA(isA<SocketException>()),
    );
  });

  test('DohResolver retries an HTTP 505 response over HTTP/2', () async {
    final HttpServer dohServer = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(dohServer.close);
    dohServer.listen((HttpRequest req) async {
      await req.drain<void>();
      req.response.statusCode = HttpStatus.httpVersionNotSupported;
      await req.response.close();
    });

    final ServerSocket h2Server = await ServerSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(h2Server.close);
    h2Server.listen((Socket socket) {
      final http2.ServerTransportConnection connection =
          http2.ServerTransportConnection.viaSocket(socket);
      connection.incomingStreams.listen((http2.ServerTransportStream stream) {
        final BytesBuilder body = BytesBuilder(copy: false);
        stream.incomingMessages.listen(
          (http2.StreamMessage message) {
            if (message is http2.DataStreamMessage) {
              body.add(message.bytes);
            }
          },
          onDone: () async {
            final Uint8List packet = _buildDnsResponse(
              body.takeBytes(),
              ipv4: [127, 0, 0, 1],
              ttl: 60,
            );
            stream.outgoingMessages.add(
              http2.HeadersStreamMessage([
                http2.Header.ascii(':status', '200'),
                http2.Header.ascii('content-type', 'application/dns-message'),
              ]),
            );
            stream.outgoingMessages.add(http2.DataStreamMessage(packet));
            await stream.outgoingMessages.close();
          },
        );
      });
    });

    final DohResolver resolver = DohResolver(
      http2SocketFactory: (Uri endpoint) =>
          Socket.connect(InternetAddress.loopbackIPv4, h2Server.port),
    );
    addTearDown(resolver.close);
    final List<InternetAddress> addresses = await resolver.resolve(
      'quad9.test',
      dohUrl: 'http://127.0.0.1:${dohServer.port}/dns-query',
    );
    expect(addresses.map((InternetAddress a) => a.address), ['127.0.0.1']);
  });

  test('DohResolver retries a reset HTTP/1.1 request over HTTP/2', () async {
    final HttpServer dohServer = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(dohServer.close);
    dohServer.listen((HttpRequest req) async {
      final Socket socket = await req.response.detachSocket(
        writeHeaders: false,
      );
      socket.destroy();
    });

    final ServerSocket h2Server = await ServerSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(h2Server.close);
    h2Server.listen((Socket socket) {
      final http2.ServerTransportConnection connection =
          http2.ServerTransportConnection.viaSocket(socket);
      connection.incomingStreams.listen((http2.ServerTransportStream stream) {
        final BytesBuilder body = BytesBuilder(copy: false);
        stream.incomingMessages.listen(
          (http2.StreamMessage message) {
            if (message is http2.DataStreamMessage) {
              body.add(message.bytes);
            }
          },
          onDone: () async {
            final Uint8List packet = _buildDnsResponse(
              body.takeBytes(),
              ipv4: [127, 0, 0, 1],
              ttl: 60,
            );
            stream.outgoingMessages.add(
              http2.HeadersStreamMessage([
                http2.Header.ascii(':status', '200'),
                http2.Header.ascii('content-type', 'application/dns-message'),
              ]),
            );
            stream.outgoingMessages.add(http2.DataStreamMessage(packet));
            await stream.outgoingMessages.close();
          },
        );
      });
    });

    final DohResolver resolver = DohResolver(
      http2SocketFactory: (Uri endpoint) =>
          Socket.connect(InternetAddress.loopbackIPv4, h2Server.port),
    );
    addTearDown(resolver.close);
    final List<InternetAddress> addresses = await resolver.resolve(
      'reset.test',
      dohUrl: 'http://127.0.0.1:${dohServer.port}/dns-query',
    );
    expect(addresses.map((InternetAddress a) => a.address), ['127.0.0.1']);
  });

  test('DohLoopbackProxy handles HTTP, CONNECT, and fails closed', () async {
    bool failDoh = false;
    final HttpServer upstream = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(upstream.close);
    upstream.listen((HttpRequest req) async {
      req.response.write('ok:${req.uri.path}');
      await req.response.close();
    });

    final HttpServer dohServer = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(dohServer.close);
    dohServer.listen((HttpRequest req) async {
      final BytesBuilder body = BytesBuilder(copy: false);
      await for (final List<int> chunk in req) {
        body.add(chunk);
      }
      if (failDoh) {
        req.response.statusCode = HttpStatus.badGateway;
        await req.response.close();
        return;
      }
      final Uint8List packet = _buildDnsResponse(
        body.takeBytes(),
        ipv4: [127, 0, 0, 1],
      );
      req.response.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/dns-message',
      );
      req.response.add(packet);
      await req.response.close();
    });

    final DohResolver resolver = DohResolver();
    addTearDown(resolver.close);
    final String dohUrl = 'http://127.0.0.1:${dohServer.port}/dns-query';
    final DohLoopbackProxy proxy = DohLoopbackProxy(
      resolver: resolver,
      dohUrlProvider: () => dohUrl,
    );
    addTearDown(proxy.stop);
    final String proxyUrl = await proxy.ensureStarted();
    final int proxyPort = Uri.parse(proxyUrl).port;

    final Socket httpSock = await Socket.connect(
      InternetAddress.loopbackIPv4,
      proxyPort,
    );
    httpSock.write(
      'GET http://video.test:${upstream.port}/hello HTTP/1.1\r\n'
      'Host: video.test:${upstream.port}\r\n\r\n',
    );
    final String httpResponse = await utf8.decoder.bind(httpSock).join();
    expect(httpResponse, contains('200 OK'));
    expect(httpResponse, contains('ok:/hello'));

    final ServerSocket echoServer = await ServerSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(echoServer.close);
    echoServer.listen((Socket s) {
      s.listen((Uint8List d) => s.add(d), onDone: s.close);
    });

    final Socket connectSock = await Socket.connect(
      InternetAddress.loopbackIPv4,
      proxyPort,
    );
    final StreamIterator<Uint8List> iter = StreamIterator<Uint8List>(
      connectSock,
    );
    connectSock.write(
      'CONNECT tunnel.test:${echoServer.port} HTTP/1.1\r\n'
      'Host: tunnel.test:${echoServer.port}\r\n\r\n',
    );
    expect(await iter.moveNext(), isTrue);
    expect(latin1.decode(iter.current), contains('200 Connection Established'));
    connectSock.write('ping-doh');
    expect(await iter.moveNext(), isTrue);
    expect(utf8.decode(iter.current), 'ping-doh');
    await iter.cancel();
    connectSock.destroy();

    failDoh = true;
    final Socket failSock = await Socket.connect(
      InternetAddress.loopbackIPv4,
      proxyPort,
    );
    failSock.write(
      'CONNECT missing.test:${echoServer.port} HTTP/1.1\r\n'
      'Host: missing.test:${echoServer.port}\r\n\r\n',
    );
    final String failResponse = await utf8.decoder.bind(failSock).join();
    expect(failResponse, contains('502 Bad Gateway'));
  });

  test('createAppDio applies default and override User-Agent', () async {
    final _RecordingAdapter adapter = _RecordingAdapter();

    final Dio defaultDio = createAppDio(
      settings: const NetworkSettings(userAgentPreset: UserAgentPreset.safari),
    )..httpClientAdapter = adapter;
    await defaultDio.get<String>('https://example.com/check');
    expect(adapter.lastUserAgent, UserAgentPreset.safari.value);

    await defaultDio.get<String>(
      'https://example.com/check',
      options: Options(headers: {'User-Agent': 'Explicit/1.0'}),
    );
    expect(adapter.lastUserAgent, 'Explicit/1.0');

    final Dio overrideDio = createAppDio(
      settings: const NetworkSettings(
        userAgentPreset: UserAgentPreset.firefox,
        overrideAllUserAgents: true,
      ),
    )..httpClientAdapter = adapter;
    await overrideDio.get<String>(
      'https://example.com/check',
      options: Options(headers: {'user-agent': 'Explicit/1.0'}),
    );
    expect(adapter.lastUserAgent, UserAgentPreset.firefox.value);
  });

  testWidgets('settings opens DNS and user agent screen and persists changes', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.build(
            ColorScheme.fromSeed(seedColor: SuhamaPaletteSwatch.purple.color),
          ),
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('DNS and user agent'), findsOneWidget);
    expect(find.text('System default · Suhama default'), findsOneWidget);

    await tester.tap(find.text('DNS and user agent'));
    await tester.pumpAndSettle();

    expect(find.byType(NetworkScreen), findsOneWidget);
    expect(find.text('Active: ${AppConfig.userAgent}'), findsOneWidget);

    await tester.tap(find.text('DNS server'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cloudflare'));
    await tester.pumpAndSettle();
    expect(find.text('Cloudflare'), findsOneWidget);

    await tester.tap(find.text('DNS server'));
    await tester.pumpAndSettle();
    final Finder sheetScrollable = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.text('Custom'),
      120,
      scrollable: sheetScrollable,
    );
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'http://invalid');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid https:// URL'), findsOneWidget);

    await tester.enterText(
      find.byType(TextFormField),
      'https://dns.example.com/dns-query',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('dns.example.com'), findsOneWidget);

    await tester.tap(find.widgetWithText(SettingsRow, 'User agent'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chrome'));
    await tester.pumpAndSettle();
    expect(find.text('Chrome'), findsOneWidget);
    expect(
      find.text('Active: ${UserAgentPreset.chrome.value}'),
      findsOneWidget,
    );

    await tester.tap(find.text('Override all requests'));
    await tester.pumpAndSettle();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('network_doh_preset'), DohPreset.custom.name);
    expect(
      prefs.getString('network_custom_doh_url'),
      'https://dns.example.com/dns-query',
    );
    expect(prefs.getString('network_ua_preset'), UserAgentPreset.chrome.name);
    expect(prefs.getBool('network_ua_override_all'), isTrue);
  });
}

class _RecordingAdapter implements HttpClientAdapter {
  String? lastUserAgent;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastUserAgent = options.headers.entries
        .firstWhere(
          (MapEntry<String, dynamic> entry) =>
              entry.key.toLowerCase() == 'user-agent',
          orElse: () => const MapEntry('', null),
        )
        .value
        ?.toString();
    return ResponseBody.fromString('ok', 200);
  }

  @override
  void close({bool force = false}) {}
}
