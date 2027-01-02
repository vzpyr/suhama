import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:bip340/bip340.dart' as bip340;

import '../storage/data_paths.dart';
import 'sync_crypto.dart';

const int nostrAppDataKind = 30078;
const int nostrChunkByteSize = 32000;
const String nostrTagPrefix = 'suhama/v2/';

const List<String> defaultNostrRelays = [
  'wss://relay.damus.io',
  'wss://nos.lol',
  'wss://relay.primal.net',
  'wss://relay.snort.social',
];

String nostrDTag(String logicalPath) => '$nostrTagPrefix$logicalPath';

String nostrChunkDTag(String logicalPath, int index) =>
    '$nostrTagPrefix$logicalPath#c/$index';

class NostrEvent {
  const NostrEvent({
    required this.id,
    required this.pubkey,
    required this.createdAt,
    required this.kind,
    required this.tags,
    required this.content,
    required this.sig,
  });

  final String id;
  final String pubkey;
  final int createdAt;
  final int kind;
  final List<List<String>> tags;
  final String content;
  final String sig;

  String? get dTag {
    for (final List<String> tag in tags) {
      if (tag.length >= 2 && tag[0] == 'd') {
        return tag[1];
      }
    }
    return null;
  }

  bool verify() {
    final String expectedId = computeEventId(
      pubkey: pubkey,
      createdAt: createdAt,
      kind: kind,
      tags: tags,
      content: content,
    );
    if (expectedId != id) {
      return false;
    }
    return bip340.verify(pubkey, id, sig);
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'pubkey': pubkey,
    'created_at': createdAt,
    'kind': kind,
    'tags': tags,
    'content': content,
    'sig': sig,
  };

  static NostrEvent createSigned({
    required DerivedSyncKeys keys,
    required int kind,
    required List<List<String>> tags,
    required String content,
    int? createdAt,
  }) {
    final int timestamp =
        createdAt ?? DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final String id = computeEventId(
      pubkey: keys.nostrPublicKeyHex,
      createdAt: timestamp,
      kind: kind,
      tags: tags,
      content: content,
    );
    final Random random = Random.secure();
    final List<int> aux = List<int>.generate(32, (_) => random.nextInt(256));
    final String sig = bip340.sign(
      keys.nostrPrivateKeyHex,
      id,
      bytesToHex(aux),
    );
    return NostrEvent(
      id: id,
      pubkey: keys.nostrPublicKeyHex,
      createdAt: timestamp,
      kind: kind,
      tags: tags,
      content: content,
      sig: sig,
    );
  }

  static String computeEventId({
    required String pubkey,
    required int createdAt,
    required int kind,
    required List<List<String>> tags,
    required String content,
  }) {
    final String serialized = jsonEncode([
      0,
      pubkey,
      createdAt,
      kind,
      tags,
      content,
    ]);
    return sha256StringHex(serialized);
  }

  static NostrEvent? tryFromJson(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final Object? id = raw['id'];
    final Object? pubkey = raw['pubkey'];
    final Object? createdAt = raw['created_at'];
    final Object? kind = raw['kind'];
    final Object? rawTags = raw['tags'];
    final Object? content = raw['content'];
    final Object? sig = raw['sig'];
    if (id is! String ||
        pubkey is! String ||
        createdAt is! int ||
        kind is! int ||
        rawTags is! List ||
        content is! String ||
        sig is! String) {
      return null;
    }
    final List<List<String>> tags = [];
    for (final Object? rawTag in rawTags) {
      if (rawTag is! List) {
        continue;
      }
      tags.add([for (final Object? item in rawTag) '$item']);
    }
    final NostrEvent event = NostrEvent(
      id: id,
      pubkey: pubkey,
      createdAt: createdAt,
      kind: kind,
      tags: List<List<String>>.unmodifiable(tags),
      content: content,
      sig: sig,
    );
    if (!event.verify()) {
      return null;
    }
    return event;
  }
}

abstract interface class NostrTransport {
  Future<Map<String, NostrEvent>> fetchLatest({
    required List<String> relays,
    required String pubkey,
    required Set<String> dTags,
  });

  Future<void> publish({
    required List<String> relays,
    required List<NostrEvent> events,
  });
}

class WebSocketNostrTransport implements NostrTransport {
  const WebSocketNostrTransport({this.timeout = const Duration(seconds: 12)});

  final Duration timeout;

  @override
  Future<Map<String, NostrEvent>> fetchLatest({
    required List<String> relays,
    required String pubkey,
    required Set<String> dTags,
  }) async {
    if (relays.isEmpty || dTags.isEmpty) {
      return const {};
    }
    final Map<String, NostrEvent> latest = {};
    int successes = 0;
    await Future.wait(
      relays.map((String relay) async {
        try {
          final Map<String, NostrEvent> fetched = await _fetchFromRelay(
            relay,
            pubkey,
            dTags,
          );
          successes++;
          for (final MapEntry<String, NostrEvent> entry in fetched.entries) {
            final NostrEvent? existing = latest[entry.key];
            if (existing == null ||
                entry.value.createdAt > existing.createdAt ||
                (entry.value.createdAt == existing.createdAt &&
                    entry.value.id.compareTo(existing.id) < 0)) {
              latest[entry.key] = entry.value;
            }
          }
        } catch (_) {}
      }),
    );
    if (successes == 0) {
      throw const SocketException('Could not connect to any relay');
    }
    return latest;
  }

  Future<Map<String, NostrEvent>> _fetchFromRelay(
    String relay,
    String pubkey,
    Set<String> dTags,
  ) async {
    final WebSocket socket = await WebSocket.connect(relay).timeout(timeout);
    final String subId = 'suhama_${Random.secure().nextInt(1 << 30)}';
    final Map<String, NostrEvent> results = {};
    final Completer<void> done = Completer<void>();
    final StreamSubscription<dynamic> subscription = socket.listen(
      (dynamic raw) {
        try {
          final Object? decoded = jsonDecode(raw as String);
          if (decoded is! List || decoded.isEmpty) {
            return;
          }
          final Object? type = decoded[0];
          if (type == 'EVENT' && decoded.length >= 3 && decoded[1] == subId) {
            final NostrEvent? event = NostrEvent.tryFromJson(decoded[2]);
            final String? dTag = event?.dTag;
            if (event != null && dTag != null && dTags.contains(dTag)) {
              final NostrEvent? existing = results[dTag];
              if (existing == null ||
                  event.createdAt > existing.createdAt ||
                  (event.createdAt == existing.createdAt &&
                      event.id.compareTo(existing.id) < 0)) {
                results[dTag] = event;
              }
            }
          } else if (type == 'EOSE' &&
              decoded.length >= 2 &&
              decoded[1] == subId) {
            if (!done.isCompleted) {
              done.complete();
            }
          }
        } catch (_) {}
      },
      onError: (Object error) {
        if (!done.isCompleted) {
          done.completeError(error);
        }
      },
      onDone: () {
        if (!done.isCompleted) {
          done.complete();
        }
      },
    );
    try {
      final Map<String, Object?> filter = {
        'authors': [pubkey],
        'kinds': [nostrAppDataKind],
        '#d': dTags.toList(growable: false),
      };
      socket.add(jsonEncode(['REQ', subId, filter]));
      await done.future.timeout(timeout);
    } finally {
      try {
        socket.add(jsonEncode(['CLOSE', subId]));
      } catch (_) {}
      await subscription.cancel();
      await socket.close();
    }
    return results;
  }

  @override
  Future<void> publish({
    required List<String> relays,
    required List<NostrEvent> events,
  }) async {
    if (relays.isEmpty || events.isEmpty) {
      return;
    }
    int successes = 0;
    await Future.wait(
      relays.map((String relay) async {
        try {
          await _publishToRelay(relay, events);
          successes++;
        } catch (_) {}
      }),
    );
    if (successes == 0) {
      throw const SocketException('Could not publish to any relay');
    }
  }

  Future<void> _publishToRelay(String relay, List<NostrEvent> events) async {
    final WebSocket socket = await WebSocket.connect(relay).timeout(timeout);
    final Set<String> pending = {
      for (final NostrEvent event in events) event.id,
    };
    final Completer<void> done = Completer<void>();
    final StreamSubscription<dynamic> subscription = socket.listen(
      (dynamic raw) {
        try {
          final Object? decoded = jsonDecode(raw as String);
          if (decoded is! List || decoded.length < 3 || decoded[0] != 'OK') {
            return;
          }
          final Object? eventId = decoded[1];
          final Object? accepted = decoded[2];
          if (eventId is String && pending.remove(eventId)) {
            if (accepted != true && !done.isCompleted) {
              final String reason = decoded.length >= 4
                  ? '${decoded[3]}'
                  : 'Event rejected';
              done.completeError(StateError(reason));
              return;
            }
            if (pending.isEmpty && !done.isCompleted) {
              done.complete();
            }
          }
        } catch (_) {}
      },
      onError: (Object error) {
        if (!done.isCompleted) {
          done.completeError(error);
        }
      },
      onDone: () {
        if (!done.isCompleted) {
          if (pending.isEmpty) {
            done.complete();
          } else {
            done.completeError(const SocketException('Relay closed early'));
          }
        }
      },
    );
    try {
      for (final NostrEvent event in events) {
        socket.add(jsonEncode(['EVENT', event.toJson()]));
      }
      await done.future.timeout(timeout);
    } finally {
      await subscription.cancel();
      await socket.close();
    }
  }
}

class NostrBlobClient {
  const NostrBlobClient({required this.transport});

  final NostrTransport transport;

  Future<List<NostrEvent>> encodeLogicalFileEvents({
    required DerivedSyncKeys keys,
    required String logicalPath,
    required Uint8List plaintext,
    int? createdAt,
  }) async {
    final Uint8List envelope = await encryptSyncPayload(
      plaintext: plaintext,
      logicalPath: logicalPath,
      encryptionKey: keys.encryptionKey,
    );
    final String digest = sha256Hex(envelope);
    final int timestamp =
        createdAt ?? DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final List<NostrEvent> events = [];

    if (envelope.length <= nostrChunkByteSize) {
      events.add(
        NostrEvent.createSigned(
          keys: keys,
          kind: nostrAppDataKind,
          tags: [
            ['d', nostrDTag(logicalPath)],
          ],
          content: jsonEncode({
            'v': 1,
            'data': base64Encode(envelope),
            'sha256': digest,
          }),
          createdAt: timestamp,
        ),
      );
    } else {
      final int chunkCount = (envelope.length / nostrChunkByteSize).ceil();
      for (int i = 0; i < chunkCount; i++) {
        final int start = i * nostrChunkByteSize;
        final int end = min(start + nostrChunkByteSize, envelope.length);
        events.add(
          NostrEvent.createSigned(
            keys: keys,
            kind: nostrAppDataKind,
            tags: [
              ['d', nostrChunkDTag(logicalPath, i)],
            ],
            content: base64Encode(envelope.sublist(start, end)),
            createdAt: timestamp,
          ),
        );
      }
      events.add(
        NostrEvent.createSigned(
          keys: keys,
          kind: nostrAppDataKind,
          tags: [
            ['d', nostrDTag(logicalPath)],
          ],
          content: jsonEncode({'v': 1, 'chunks': chunkCount, 'sha256': digest}),
          createdAt: timestamp,
        ),
      );
    }
    return events;
  }

  Future<void> putLogicalFile({
    required List<String> relays,
    required DerivedSyncKeys keys,
    required String logicalPath,
    required Uint8List plaintext,
    int? createdAt,
  }) async {
    final List<NostrEvent> events = await encodeLogicalFileEvents(
      keys: keys,
      logicalPath: logicalPath,
      plaintext: plaintext,
      createdAt: createdAt,
    );
    await transport.publish(relays: relays, events: events);
  }

  Future<Map<String, Uint8List>> getLogicalFiles({
    required List<String> relays,
    required DerivedSyncKeys keys,
    required Set<String> logicalPaths,
  }) async {
    if (logicalPaths.isEmpty) {
      return const {};
    }
    final Map<String, String> pathToTag = {
      for (final String path in logicalPaths) path: nostrDTag(path),
    };
    final Map<String, NostrEvent> headers = await transport.fetchLatest(
      relays: relays,
      pubkey: keys.nostrPublicKeyHex,
      dTags: pathToTag.values.toSet(),
    );
    final Set<String> neededChunkTags = {};
    final Map<String, _ParsedHeader> parsedHeaders = {};
    for (final String path in logicalPaths) {
      final NostrEvent? header = headers[pathToTag[path]!];
      if (header == null) {
        continue;
      }
      final _ParsedHeader parsed = _parseHeader(path, header);
      parsedHeaders[path] = parsed;
      if (parsed.chunks != null) {
        for (int i = 0; i < parsed.chunks!; i++) {
          neededChunkTags.add(nostrChunkDTag(path, i));
        }
      }
    }
    final Map<String, NostrEvent> chunkEvents = neededChunkTags.isEmpty
        ? const {}
        : await transport.fetchLatest(
            relays: relays,
            pubkey: keys.nostrPublicKeyHex,
            dTags: neededChunkTags,
          );
    final Map<String, Uint8List> result = {};
    for (final MapEntry<String, _ParsedHeader> entry in parsedHeaders.entries) {
      final String path = entry.key;
      final _ParsedHeader parsed = entry.value;
      final Uint8List envelope;
      if (parsed.data != null) {
        envelope = parsed.data!;
      } else {
        final BytesBuilder builder = BytesBuilder(copy: false);
        for (int i = 0; i < parsed.chunks!; i++) {
          final NostrEvent? chunk = chunkEvents[nostrChunkDTag(path, i)];
          if (chunk == null) {
            throw FormatException('Missing sync chunk $i for $path');
          }
          builder.add(base64Decode(chunk.content));
        }
        envelope = builder.takeBytes();
      }
      if (sha256Hex(envelope) != parsed.sha256) {
        throw FormatException('Sync checksum mismatch for $path');
      }
      result[path] = await decryptSyncPayload(
        envelope: envelope,
        logicalPath: path,
        encryptionKey: keys.encryptionKey,
      );
    }
    return result;
  }

  _ParsedHeader _parseHeader(String logicalPath, NostrEvent headerEvent) {
    final Object? decoded = jsonDecode(headerEvent.content);
    if (decoded is! Map || decoded['v'] != 1) {
      throw FormatException('Invalid sync envelope for $logicalPath');
    }
    final Object? expectedSha = decoded['sha256'];
    if (expectedSha is! String) {
      throw FormatException('Missing checksum for $logicalPath');
    }
    if (decoded.containsKey('data')) {
      final Object? rawData = decoded['data'];
      if (rawData is! String) {
        throw FormatException('Invalid sync data for $logicalPath');
      }
      return _ParsedHeader(
        sha256: expectedSha.toLowerCase(),
        data: Uint8List.fromList(base64Decode(rawData)),
      );
    }
    if (decoded.containsKey('chunks')) {
      final Object? rawChunks = decoded['chunks'];
      if (rawChunks is! int || rawChunks <= 0) {
        throw FormatException('Invalid sync chunk count for $logicalPath');
      }
      return _ParsedHeader(
        sha256: expectedSha.toLowerCase(),
        chunks: rawChunks,
      );
    }
    throw FormatException('Invalid sync header for $logicalPath');
  }

  Future<NostrEvent?> fetchHeader({
    required List<String> relays,
    required DerivedSyncKeys keys,
    required String logicalPath,
  }) async {
    final String dTag = nostrDTag(logicalPath);
    final Map<String, NostrEvent> headers = await transport.fetchLatest(
      relays: relays,
      pubkey: keys.nostrPublicKeyHex,
      dTags: {dTag},
    );
    return headers[dTag];
  }

  Future<Uint8List?> getLogicalFile({
    required List<String> relays,
    required DerivedSyncKeys keys,
    required String logicalPath,
    NostrEvent? headerEvent,
  }) async {
    final NostrEvent? resolved =
        headerEvent ??
        await fetchHeader(relays: relays, keys: keys, logicalPath: logicalPath);
    if (resolved == null) {
      return null;
    }
    final Object? decoded = jsonDecode(resolved.content);
    if (decoded is! Map || decoded['v'] != 1) {
      throw FormatException('Invalid sync envelope for $logicalPath');
    }
    final Object? expectedSha = decoded['sha256'];
    if (expectedSha is! String) {
      throw FormatException('Missing checksum for $logicalPath');
    }
    final Uint8List envelope;
    if (decoded.containsKey('data')) {
      final Object? rawData = decoded['data'];
      if (rawData is! String) {
        throw FormatException('Invalid sync data for $logicalPath');
      }
      envelope = Uint8List.fromList(base64Decode(rawData));
    } else if (decoded.containsKey('chunks')) {
      final Object? rawChunks = decoded['chunks'];
      if (rawChunks is! int || rawChunks <= 0) {
        throw FormatException('Invalid sync chunk count for $logicalPath');
      }
      final Set<String> chunkTags = {
        for (int i = 0; i < rawChunks; i++) nostrChunkDTag(logicalPath, i),
      };
      final Map<String, NostrEvent> chunkEvents = await transport.fetchLatest(
        relays: relays,
        pubkey: keys.nostrPublicKeyHex,
        dTags: chunkTags,
      );
      final BytesBuilder builder = BytesBuilder(copy: false);
      for (int i = 0; i < rawChunks; i++) {
        final NostrEvent? chunk = chunkEvents[nostrChunkDTag(logicalPath, i)];
        if (chunk == null) {
          throw FormatException('Missing sync chunk $i for $logicalPath');
        }
        builder.add(base64Decode(chunk.content));
      }
      envelope = builder.takeBytes();
    } else {
      throw FormatException('Invalid sync header for $logicalPath');
    }
    if (sha256Hex(envelope) != expectedSha.toLowerCase()) {
      throw FormatException('Sync checksum mismatch for $logicalPath');
    }
    return decryptSyncPayload(
      envelope: envelope,
      logicalPath: logicalPath,
      encryptionKey: keys.encryptionKey,
    );
  }
}

class _ParsedHeader {
  const _ParsedHeader({required this.sha256, this.data, this.chunks});

  final String sha256;
  final Uint8List? data;
  final int? chunks;
}
