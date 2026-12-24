import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/network.dart';
import 'ai_cache.dart';
import 'ai_chunking.dart';
import 'ai_client.dart';
import 'ai_settings.dart';

enum AiJobPhase { idle, running, done, stopped, error }

enum AiUnitStatus { pending, running, done, stopped, error }

class AiTextUnit {
  AiTextUnit({
    required this.index,
    required this.label,
    required this.sourceText,
    required this.separatorAfter,
  });

  final int index;
  final String label;
  final String sourceText;
  final String separatorAfter;

  AiUnitStatus status = AiUnitStatus.pending;
  String result = '';
  String partial = '';
  String reasoning = '';
  String? error;

  String get displayText {
    if (status == AiUnitStatus.running && partial.trim().isNotEmpty) {
      return partial.trim();
    }
    return result;
  }
}

class AiTextJob extends ChangeNotifier {
  AiTextJob({
    required this.settings,
    required AiClient client,
    required List<AiTextUnitSpec> units,
    required this.signature,
    List<AiTextUnitSpec> Function()? rebuildUnits,
    List<AiCachedUnit>? cachedUnits,
  }) : _client = client,
       _rebuildUnits = rebuildUnits,
       _maxConcurrency = settings.maxConcurrency.clamp(
         aiMaxConcurrencyMin,
         aiMaxConcurrencyMax,
       ),
       _streamResponses = settings.streamResponses {
    if (cachedUnits != null && cachedUnits.isNotEmpty) {
      _units = _createRestoredUnits(cachedUnits);
      _started = true;
    } else {
      _units = _createUnits(units);
    }
  }

  final AiSettings settings;
  final Object signature;
  final AiClient _client;
  final List<AiTextUnitSpec> Function()? _rebuildUnits;

  late List<AiTextUnit> _units;
  final Map<int, CancelToken> _activeTokens = {};
  final Set<int> _allowedWhilePaused = {};
  Timer? _streamTimer;
  int _maxConcurrency;
  bool _streamResponses;
  bool _paused = false;
  bool _started = false;
  bool _disposed = false;

  static const Duration _streamNotifyInterval = Duration(milliseconds: 100);

  List<AiTextUnit> get units => _units;

  bool get isRunning => _activeTokens.isNotEmpty;

  int get activeCount => _activeTokens.length;

  int get completedCount => _units
      .where((AiTextUnit unit) => unit.status == AiUnitStatus.done)
      .length;

  int get totalCount => _units.length;

  AiJobPhase get phase {
    if (_activeTokens.isNotEmpty) {
      return AiJobPhase.running;
    }
    if (_units.isNotEmpty &&
        _units.every((AiTextUnit unit) => unit.status == AiUnitStatus.done)) {
      return AiJobPhase.done;
    }
    if (_units.any((AiTextUnit unit) => unit.status == AiUnitStatus.error)) {
      return AiJobPhase.error;
    }
    if (!_started) {
      return AiJobPhase.idle;
    }
    return AiJobPhase.stopped;
  }

  String? get errorMessage {
    for (final AiTextUnit unit in _units) {
      if (unit.status == AiUnitStatus.error) {
        return unit.error ?? 'AI request failed';
      }
    }
    return null;
  }

  String get statusLabel {
    switch (phase) {
      case AiJobPhase.idle:
        return 'Ready';
      case AiJobPhase.running:
        if (_activeTokens.length == 1) {
          final int index = _activeTokens.keys.first;
          if (index < _units.length) {
            return 'Generating ${_units[index].label}';
          }
        }
        return 'Generating ${_activeTokens.length} units';
      case AiJobPhase.done:
        return 'Done';
      case AiJobPhase.stopped:
        return 'Stopped';
      case AiJobPhase.error:
        return 'Failed';
    }
  }

  String get displayText {
    final StringBuffer buffer = StringBuffer();
    for (final AiTextUnit unit in _units) {
      final String text = unit.displayText;
      if (text.isEmpty) {
        continue;
      }
      buffer.write(text);
      buffer.write(unit.separatorAfter);
    }
    return buffer.toString();
  }

  void start() {
    if (_disposed) {
      return;
    }
    _started = true;
    _paused = false;
    _allowedWhilePaused.clear();
    for (final AiTextUnit unit in _units) {
      if (unit.status == AiUnitStatus.error ||
          unit.status == AiUnitStatus.stopped) {
        unit.status = AiUnitStatus.pending;
        unit.error = null;
      }
    }
    _pump();
    _notifyNow();
  }

  void stop() {
    if (_disposed) {
      return;
    }
    _paused = true;
    _allowedWhilePaused.clear();
    final Map<int, CancelToken> tokens = Map<int, CancelToken>.from(
      _activeTokens,
    );
    _activeTokens.clear();
    for (final CancelToken token in tokens.values) {
      token.cancel('Stopped');
    }
    for (final AiTextUnit unit in _units) {
      if (unit.status == AiUnitStatus.running) {
        unit.partial = '';
        unit.reasoning = '';
        unit.error = null;
        unit.status = unit.result.isNotEmpty
            ? AiUnitStatus.done
            : AiUnitStatus.stopped;
      } else if (unit.status == AiUnitStatus.pending) {
        unit.status = AiUnitStatus.stopped;
        unit.error = null;
      }
    }
    _started = true;
    _notifyNow();
  }

  void stopUnit(int index) {
    if (_disposed || index < 0 || index >= _units.length) {
      return;
    }
    final AiTextUnit unit = _units[index];
    final CancelToken? token = _activeTokens.remove(index);
    if (token == null && unit.status != AiUnitStatus.pending) {
      return;
    }
    _allowedWhilePaused.remove(index);
    token?.cancel('Stopped');
    unit.partial = '';
    unit.reasoning = '';
    unit.error = null;
    if (token != null) {
      unit.status = unit.result.isNotEmpty
          ? AiUnitStatus.done
          : AiUnitStatus.stopped;
      _pump();
    } else {
      unit.status = AiUnitStatus.stopped;
    }
    _notifyNow();
  }

  void regenerateUnit(int index) {
    if (_disposed || index < 0 || index >= _units.length) {
      return;
    }
    if (_activeTokens.containsKey(index)) {
      return;
    }
    final AiTextUnit unit = _units[index];
    _started = true;
    unit.status = AiUnitStatus.pending;
    unit.error = null;
    if (_paused) {
      _allowedWhilePaused.add(index);
    }
    _pump();
    _notifyNow();
  }

  void regenerateAll() {
    if (_disposed) {
      return;
    }
    _cancelAllActive();
    _allowedWhilePaused.clear();
    _paused = false;
    final List<AiTextUnitSpec>? rebuilt = _rebuildUnits?.call();
    if (rebuilt != null && rebuilt.isNotEmpty) {
      _units = _createUnits(rebuilt);
    } else {
      for (final AiTextUnit unit in _units) {
        unit.status = AiUnitStatus.pending;
        unit.result = '';
        unit.partial = '';
        unit.reasoning = '';
        unit.error = null;
      }
    }
    _started = true;
    _pump();
    _notifyNow();
  }

  void setConcurrency(int value) {
    if (_disposed) {
      return;
    }
    final int next = value.clamp(aiMaxConcurrencyMin, aiMaxConcurrencyMax);
    if (_maxConcurrency == next) {
      return;
    }
    _maxConcurrency = next;
    _pump();
    _notifyNow();
  }

  void setStreaming(bool value) {
    if (_streamResponses == value) {
      return;
    }
    _streamResponses = value;
  }

  List<AiCachedUnit> toCachedUnits() {
    return [
      for (final AiTextUnit unit in _units)
        AiCachedUnit(
          label: unit.label,
          sourceText: unit.sourceText,
          separatorAfter: unit.separatorAfter,
          status: _cachedStatus(unit).name,
          result: unit.result,
          error: unit.error,
        ),
    ];
  }

  bool _pump() {
    if (_disposed) {
      return false;
    }
    bool launched = false;
    while (_activeTokens.length < _maxConcurrency) {
      AiTextUnit? candidate;
      for (final AiTextUnit unit in _units) {
        if (unit.status == AiUnitStatus.pending &&
            (!_paused || _allowedWhilePaused.contains(unit.index))) {
          candidate = unit;
          break;
        }
      }
      if (candidate == null) {
        break;
      }
      _allowedWhilePaused.remove(candidate.index);
      _launchUnit(candidate);
      launched = true;
    }
    return launched;
  }

  void _launchUnit(AiTextUnit unit) {
    final CancelToken token = CancelToken();
    _activeTokens[unit.index] = token;
    unit.status = AiUnitStatus.running;
    unit.partial = '';
    unit.reasoning = '';
    unit.error = null;
    unawaited(_executeUnit(unit, token));
  }

  Future<void> _executeUnit(AiTextUnit unit, CancelToken token) async {
    try {
      final String prompt = buildAiPrompt(settings, unit.sourceText);
      final String result = await _client.complete(
        baseUrl: settings.baseUrl,
        apiKey: settings.apiKey,
        model: settings.model,
        prompt: prompt,
        stream: _streamResponses,
        cancelToken: token,
        reasoningEffort: settings.reasoningEffort.apiValue,
        onDelta: (String delta) {
          if (_disposed || _activeTokens[unit.index] != token) {
            return;
          }
          final bool first = unit.partial.isEmpty && unit.reasoning.isEmpty;
          unit.partial += delta;
          if (first) {
            _notifyNow();
          } else {
            _scheduleStreamNotify();
          }
        },
        onReasoning: (String delta) {
          if (_disposed || _activeTokens[unit.index] != token) {
            return;
          }
          final bool first = unit.partial.isEmpty && unit.reasoning.isEmpty;
          unit.reasoning += delta;
          if (first) {
            _notifyNow();
          } else {
            _scheduleStreamNotify();
          }
        },
      );
      if (_disposed || _activeTokens[unit.index] != token) {
        return;
      }
      final String trimmed = result.trim();
      if (trimmed.isEmpty) {
        throw const AppNetworkException('The model returned an empty response');
      }
      _activeTokens.remove(unit.index);
      unit.result = trimmed;
      unit.partial = '';
      unit.status = AiUnitStatus.done;
      unit.error = null;
      _pump();
      _notifyNow();
    } on AiCancelledException {
      if (_disposed || _activeTokens[unit.index] != token) {
        return;
      }
      _activeTokens.remove(unit.index);
      unit.partial = '';
      unit.reasoning = '';
      unit.error = null;
      unit.status = unit.result.isNotEmpty
          ? AiUnitStatus.done
          : AiUnitStatus.stopped;
      _pump();
      _notifyNow();
    } catch (error) {
      if (_disposed || _activeTokens[unit.index] != token) {
        return;
      }
      _activeTokens.remove(unit.index);
      final String message = describeAppError(error);
      unit.partial = '';
      unit.status = AiUnitStatus.error;
      unit.error = message.isEmpty ? 'AI request failed' : message;
      _paused = true;
      _allowedWhilePaused.clear();
      _pump();
      _notifyNow();
    }
  }

  void _cancelAllActive() {
    final Map<int, CancelToken> tokens = Map<int, CancelToken>.from(
      _activeTokens,
    );
    _activeTokens.clear();
    for (final CancelToken token in tokens.values) {
      token.cancel('Stopped');
    }
  }

  AiUnitStatus _cachedStatus(AiTextUnit unit) {
    switch (unit.status) {
      case AiUnitStatus.running:
        return unit.result.isNotEmpty
            ? AiUnitStatus.done
            : AiUnitStatus.stopped;
      case AiUnitStatus.pending:
        return AiUnitStatus.stopped;
      default:
        return unit.status;
    }
  }

  void _scheduleStreamNotify() {
    if (_disposed || _streamTimer != null) {
      return;
    }
    _streamTimer = Timer(_streamNotifyInterval, () {
      _streamTimer = null;
      if (!_disposed) {
        notifyListeners();
      }
    });
  }

  void _cancelStreamTimer() {
    _streamTimer?.cancel();
    _streamTimer = null;
  }

  void _notifyNow() {
    _cancelStreamTimer();
    if (!_disposed) {
      notifyListeners();
    }
  }

  static List<AiTextUnit> _createUnits(List<AiTextUnitSpec> specs) {
    return [
      for (int i = 0; i < specs.length; i++)
        AiTextUnit(
          index: i,
          label: specs[i].label,
          sourceText: specs[i].text,
          separatorAfter: specs[i].separatorAfter,
        ),
    ];
  }

  static List<AiTextUnit> _createRestoredUnits(List<AiCachedUnit> cached) {
    return [
      for (int i = 0; i < cached.length; i++)
        AiTextUnit(
            index: i,
            label: cached[i].label,
            sourceText: cached[i].sourceText,
            separatorAfter: cached[i].separatorAfter,
          )
          ..status = _restoredStatus(cached[i])
          ..result = cached[i].result
          ..error = cached[i].error,
    ];
  }

  static AiUnitStatus _restoredStatus(AiCachedUnit unit) {
    final AiUnitStatus parsed = AiUnitStatus.values.firstWhere(
      (AiUnitStatus status) => status.name == unit.status,
      orElse: () => AiUnitStatus.stopped,
    );
    if (parsed == AiUnitStatus.done) {
      return AiUnitStatus.done;
    }
    if (parsed == AiUnitStatus.error) {
      return AiUnitStatus.error;
    }
    return unit.result.isNotEmpty ? AiUnitStatus.done : AiUnitStatus.stopped;
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelStreamTimer();
    _cancelAllActive();
    _allowedWhilePaused.clear();
    super.dispose();
  }
}
