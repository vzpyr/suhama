import 'dart:async';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:volume_controller/volume_controller.dart';

import '../../core/fullscreen.dart';
import '../../core/models.dart';
import '../../core/mpris.dart';
import '../../core/network.dart';
import '../../core/network_settings.dart';
import '../../core/pip.dart';
import '../../core/platform.dart';
import '../../discord/discord_models.dart';
import '../../discord/discord_providers.dart';
import '../../widgets/expressive_loader.dart';
import 'anime4k.dart';
import 'aniskip_client.dart';
import 'player_panels.dart';
import 'player_settings.dart';
import '../../theme/suhama_tokens.dart';

enum _ActivePanel { none, source, subtitles, audio, settings }

enum _VerticalGestureKind { brightness, volume }

Widget _fadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
      child: child,
    ),
  );
}

class VideoPlayerScreen extends ConsumerStatefulWidget {
  const VideoPlayerScreen({
    super.key,
    required this.title,
    required this.episodes,
    this.initialEpisodeIndex = 0,
    this.initialSourceIndex = 0,
    this.initialPosition,
    this.isAnime = false,
    this.malId,
    this.coverUrl,
    this.onProgressChanged,
    this.onEpisodeProgressChanged,
  });

  final String title;
  final List<PlayerEpisodeItem> episodes;
  final int initialEpisodeIndex;
  final int initialSourceIndex;
  final Duration? initialPosition;
  final bool isAnime;
  final int? malId;
  final String? coverUrl;
  final void Function(Duration position, Duration duration)? onProgressChanged;
  final void Function(
    int episodeIndex,
    Duration position,
    Duration duration,
    List<StreamOption> sources,
    int activeSourceIndex,
  )?
  onEpisodeProgressChanged;

  @override
  ConsumerState<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends ConsumerState<VideoPlayerScreen>
    with WidgetsBindingObserver {
  late final Player _player;
  late final VideoController _controller;

  late int _episodeIndex;
  late int _sourceIndex;
  late List<StreamOption> _sources;
  final Map<int, List<StreamOption>> _loadedEpisodeSources = {};
  final List<ExternalSubtitle> _importedSubtitles = [];

  bool _controlsVisible = true;
  bool _controlsDismissedByTap = false;
  bool _isLocked = false;
  _ActivePanel _activePanel = _ActivePanel.none;
  bool _isSeeking = false;
  double _seekDraftMs = 0;

  Timer? _hideTimer;
  Timer? _seekFeedbackTimer;
  Timer? _skipNoticeTimer;
  Timer? _gestureHudTimer;
  Timer? _progressTimer;
  Timer? _resizeTimer;
  Duration? _pendingResumePosition;

  SkipInterval? _introInterval;
  int? _fetchedAniSkipEpisodeIndex;
  int _aniSkipToken = 0;
  final Set<int> _autoSkippedEpisodes = {};
  bool _isAutoSkipping = false;
  bool _showSkippedIntroNotice = false;

  int _seekFeedbackSeconds = 0;
  bool _seekFeedbackRight = true;
  bool _isSpeedBoostActive = false;
  bool _speedBoostRight = true;
  double _speedBoostRestoreRate = 1.0;
  Timer? _spaceHoldTimer;
  bool _spaceDown = false;
  bool _spaceBoostTriggered = false;
  bool _isMuted = false;
  double _volumeBeforeMute = 0.5;
  bool _desktopFullscreenBefore = false;
  bool _desktopFullscreen = false;

  _VerticalGestureKind? _gestureKind;
  double _gestureStartValue = 0;
  double _gestureCurrentValue = 0;
  double _gestureAccumulatedDy = 0;
  bool _showGestureHud = false;

  bool _isPlaying = false;
  bool _isBuffering = true;
  bool _loadingEpisodeSources = false;
  bool _closing = false;
  bool _allowPop = false;
  bool _playerDisposed = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _buffer = Duration.zero;
  Tracks _tracks = const Tracks();
  Track _track = const Track();
  String? _errorMessage;
  int _openToken = 0;
  int _episodeLoadToken = 0;
  int _anime4kApplyToken = 0;
  String? _appliedAnime4kSignature;
  int _videoWidth = 0;
  int _videoHeight = 0;

  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final Stopwatch _pipUpdateClock = Stopwatch();
  StreamSubscription<SuhamaPipEvent>? _pipSubscription;
  final Stopwatch _mprisUpdateClock = Stopwatch();
  StreamSubscription<SuhamaMprisEvent>? _mprisSubscription;
  bool _mprisActive = false;
  double _playerRate = 1.0;
  double _playerVolume = 1.0;
  bool _pipSupported = false;
  bool _isPip = false;
  late final DiscordPresenceController _discord;
  final Object _discordOwner = Object();
  Duration _lastDiscordPosition = Duration.zero;
  DateTime? _lastDiscordSyncAt;
  bool _lastDiscordPlaying = false;
  int _lastDiscordEpisodeIndex = -1;
  Duration _lastDiscordDuration = Duration.zero;
  bool _disposing = false;

  PlayerEpisodeItem get _currentEpisode => widget.episodes[_episodeIndex];

  bool get _hasPreviousEpisode => _episodeIndex > 0;
  bool get _hasNextEpisode => _episodeIndex < widget.episodes.length - 1;

  List<ExternalSubtitle> get _availableExternalSubtitles {
    final List<ExternalSubtitle> list = [];
    if (_sourceIndex >= 0 && _sourceIndex < _sources.length) {
      list.addAll(_sources[_sourceIndex].subtitles);
    }
    list.addAll(_importedSubtitles);
    return list;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _episodeIndex = widget.initialEpisodeIndex.clamp(
      0,
      widget.episodes.length - 1,
    );
    _sources = List<StreamOption>.from(_currentEpisode.sources);
    if (_sources.isNotEmpty) {
      _loadedEpisodeSources[_episodeIndex] = List<StreamOption>.from(_sources);
    }
    _sourceIndex = _sources.isEmpty
        ? 0
        : widget.initialSourceIndex.clamp(0, _sources.length - 1);

    _player = Player(
      configuration: const PlayerConfiguration(
        libass: false,
        title: 'Suhama',
        protocolWhitelist: [
          'udp',
          'rtp',
          'tcp',
          'tls',
          'data',
          'file',
          'http',
          'https',
          'crypto',
          'httpproxy',
        ],
      ),
    );
    final PlayerSettings initialSettings = ref.read(playerSettingsProvider);
    _controller = VideoController(
      _player,
      configuration: VideoControllerConfiguration(
        hwdec: anime4kHwdec(initialSettings.anime4k != Anime4kPreset.off),
      ),
    );

    final Duration? initialPosition = widget.initialPosition;
    if (initialPosition != null && initialPosition > Duration.zero) {
      _pendingResumePosition = initialPosition;
      _position = initialPosition;
    }

    if (suhamaIsDesktopPlatform) {
      _desktopFullscreenBefore = SuhamaFullscreen.isDesktopFullScreen;
      _desktopFullscreen = _desktopFullscreenBefore;
    } else {
      _enterFullscreen();
    }
    if (suhamaIsMobilePlatform) {
      VolumeController.instance.showSystemUI = false;
    }
    _attachStreams();
    _scheduleProgressSave();
    _playerRate = initialSettings.playbackSpeed.clamp(0.25, 3.0);
    _playerVolume = (_player.state.volume / 100.0).clamp(0.0, 1.0);
    _discord = ref.read(discordPresenceControllerProvider.notifier);
    _updateDiscordPresence(force: true);
    if (SuhamaMpris.isSupported) {
      _mprisSubscription = SuhamaMpris.events.listen(
        _handleMprisEvent,
        onError: (Object _) {},
      );
      _mprisActive = true;
      unawaited(SuhamaMpris.activate());
      _updateMpris(force: true);
    }
    _pipSubscription = SuhamaPip.events.listen(
      _handlePipEvent,
      onError: (Object _) {},
    );
    unawaited(_configurePip());
    Future.microtask(_bootPlayback);
  }

  Future<void> _configurePip() async {
    final bool supported = await SuhamaPip.isSupported();
    if (!mounted || !supported) {
      return;
    }
    setState(() => _pipSupported = true);
    final bool inPip = await SuhamaPip.isInPip();
    if (!mounted) {
      return;
    }
    if (inPip) {
      _handlePipEvent(const SuhamaPipEvent.started());
    }
    await _syncPipEnabled();
    _maybeUpdatePipPlayback(force: true);
  }

  Future<void> _syncPipEnabled() async {
    if (!_pipSupported) {
      return;
    }
    await SuhamaPip.setEnabled(
      enabled: true,
      width: _videoWidth > 0 ? _videoWidth : 16,
      height: _videoHeight > 0 ? _videoHeight : 9,
    );
  }

  void _handlePipEvent(SuhamaPipEvent event) {
    if (!mounted) {
      return;
    }
    switch (event.type) {
      case SuhamaPipEventType.started:
        _hideTimer?.cancel();
        if (_isSpeedBoostActive) {
          unawaited(_endSpeedBoost());
        }
        setState(() {
          _isPip = true;
          _controlsVisible = false;
          _isLocked = false;
          _activePanel = _ActivePanel.none;
          _isSeeking = false;
        });
      case SuhamaPipEventType.stopped:
        _pipUpdateClock.reset();
        setState(() {
          _isPip = false;
          _controlsVisible = true;
          _controlsDismissedByTap = false;
        });
        _scheduleAutoHide();
        _maybeUpdatePipPlayback(force: true);
      case SuhamaPipEventType.play:
        unawaited(event.playing ? _player.play() : _player.pause());
      case SuhamaPipEventType.seekBy:
        unawaited(_seekPipBySeconds(event.seconds));
      case SuhamaPipEventType.failed:
        break;
    }
  }

  Future<void> _seekPipBySeconds(double seconds) async {
    final Duration delta = Duration(
      microseconds: (seconds * Duration.microsecondsPerSecond).round(),
    );
    final Duration target = _clampDuration(_position + delta);
    await _player.seek(target);
    if (!mounted) {
      return;
    }
    _pendingResumePosition = null;
    setState(() => _position = target);
    _emitProgress();
    _maybeUpdatePipPlayback(force: true);
    _emitMprisSeeked(target);
  }

  void _handleMprisEvent(SuhamaMprisEvent event) {
    if (!mounted || _closing || _disposing || _playerDisposed) {
      return;
    }
    switch (event.type) {
      case SuhamaMprisEventType.play:
        unawaited(_player.play());
      case SuhamaMprisEventType.pause:
        unawaited(_player.pause());
      case SuhamaMprisEventType.playPause:
        unawaited(_player.playOrPause());
      case SuhamaMprisEventType.stop:
        unawaited(_closePlayer());
      case SuhamaMprisEventType.next:
        if (_hasNextEpisode) {
          unawaited(_switchEpisode(_episodeIndex + 1));
        }
      case SuhamaMprisEventType.previous:
        if (_hasPreviousEpisode) {
          unawaited(_switchEpisode(_episodeIndex - 1));
        }
      case SuhamaMprisEventType.seek:
        unawaited(
          _seekMprisTo(_position + Duration(microseconds: event.offsetUs)),
        );
      case SuhamaMprisEventType.setPosition:
        unawaited(_seekMprisTo(Duration(microseconds: event.positionUs)));
      case SuhamaMprisEventType.setVolume:
        _playerVolume = event.volume.clamp(0.0, 1.0);
        unawaited(_player.setVolume(_playerVolume * 100.0));
      case SuhamaMprisEventType.setRate:
        _playerRate = event.rate.clamp(0.25, 3.0);
        unawaited(_player.setRate(_playerRate));
    }
  }

  Future<void> _seekMprisTo(Duration rawTarget) async {
    final Duration target = _clampDuration(rawTarget);
    await _player.seek(target);
    if (!mounted) {
      return;
    }
    _pendingResumePosition = null;
    setState(() => _position = target);
    _emitProgress();
    _maybeUpdatePipPlayback(force: true);
    _emitMprisSeeked(target);
  }

  void _emitMprisSeeked(Duration position) {
    if (!_mprisActive || _closing || _disposing) {
      return;
    }
    _mprisUpdateClock
      ..reset()
      ..start();
    unawaited(SuhamaMpris.seeked(position));
  }

  void _deactivateMpris() {
    if (!_mprisActive) {
      return;
    }
    _mprisActive = false;
    _mprisUpdateClock.stop();
    unawaited(SuhamaMpris.deactivate());
  }

  void _updateMpris({bool force = false}) {
    if (!_mprisActive || _closing || _disposing) {
      return;
    }
    if (!force &&
        _mprisUpdateClock.isRunning &&
        _mprisUpdateClock.elapsed < SuhamaMpris.playbackUpdateInterval) {
      return;
    }
    _mprisUpdateClock
      ..reset()
      ..start();
    final bool canControlPlayback = _errorMessage == null;
    unawaited(
      SuhamaMpris.update(
        playbackStatus: _isPlaying ? 'Playing' : 'Paused',
        trackId: 'ep_$_episodeIndex',
        title: widget.title,
        artist: _episodeDisplaySubtitle(),
        artUrl: widget.coverUrl,
        position: _position,
        duration: _duration,
        rate: _playerRate,
        volume: _playerVolume,
        canGoNext: _hasNextEpisode,
        canGoPrevious: _hasPreviousEpisode,
        canPlay: canControlPlayback,
        canPause: canControlPlayback,
        canSeek: canControlPlayback && _duration > Duration.zero,
      ),
    );
  }

  void _maybeUpdatePipPlayback({bool force = false}) {
    if (!_pipSupported) {
      return;
    }
    if (!force &&
        _pipUpdateClock.isRunning &&
        _pipUpdateClock.elapsed < SuhamaPip.playbackUpdateInterval) {
      return;
    }
    _pipUpdateClock
      ..reset()
      ..start();
    unawaited(
      SuhamaPip.updatePlayback(
        position: _position,
        duration: _duration,
        playing: _isPlaying,
      ),
    );
  }

  Future<void> _enterPip() async {
    if (!_pipSupported || _isPip) {
      return;
    }
    HapticFeedback.selectionClick();
    await SuhamaPip.enter();
  }

  void _scheduleProgressSave() {
    _progressTimer?.cancel();
    _progressTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted) {
        return;
      }
      if (_isPlaying && !_isSeeking) {
        _emitProgress();
      }
      _scheduleProgressSave();
    });
  }

  void _emitProgress() {
    if (_pendingResumePosition != null) {
      return;
    }
    widget.onProgressChanged?.call(_position, _duration);
    widget.onEpisodeProgressChanged?.call(
      _episodeIndex,
      _position,
      _duration,
      _sources,
      _sourceIndex,
    );
  }

  Future<void> _enterFullscreen() async {
    if (suhamaIsDesktopPlatform) {
      _desktopFullscreenBefore = SuhamaFullscreen.isDesktopFullScreen;
      SuhamaFullscreen.setDesktop(true);
      return;
    }
    await SuhamaFullscreen.enter(lockLandscape: true);
  }

  Future<void> _exitFullscreen() async {
    if (suhamaIsDesktopPlatform) {
      SuhamaFullscreen.setDesktop(_desktopFullscreenBefore);
      return;
    }
    try {
      unawaited(
        ScreenBrightness.instance.resetApplicationScreenBrightness().catchError(
          (_) {},
        ),
      );
    } catch (_) {}
    await SuhamaFullscreen.exit(restoreOrientation: true);
  }

  Future<void> _stopPlayer() async {
    try {
      await _player.stop();
    } catch (_) {}
  }

  Future<void> _disposePlayer() async {
    if (_playerDisposed) {
      return;
    }
    _playerDisposed = true;
    try {
      await _player.dispose();
    } catch (_) {}
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    _scheduleResizeVideoOutput();
  }

  void _scheduleResizeVideoOutput({bool immediate = false}) {
    if (defaultTargetPlatform == TargetPlatform.android ||
        _closing ||
        _disposing ||
        _playerDisposed ||
        _videoWidth <= 0 ||
        _videoHeight <= 0) {
      return;
    }
    _resizeTimer?.cancel();
    if (immediate) {
      unawaited(_resizeVideoOutput(_videoWidth, _videoHeight));
      return;
    }
    _resizeTimer = Timer(const Duration(milliseconds: 80), () {
      if (!mounted) {
        return;
      }
      unawaited(_resizeVideoOutput(_videoWidth, _videoHeight));
    });
  }

  Future<void> _closePlayer() async {
    if (_closing) {
      return;
    }
    _closing = true;
    if (_pipSupported) {
      unawaited(SuhamaPip.setEnabled(enabled: false));
    }
    _deactivateMpris();
    _hideTimer?.cancel();
    _seekFeedbackTimer?.cancel();
    _skipNoticeTimer?.cancel();
    _gestureHudTimer?.cancel();
    _progressTimer?.cancel();
    _resizeTimer?.cancel();
    if (!_playerDisposed) {
      await _stopPlayer();
    }
    unawaited(_disposePlayer());
    await _exitFullscreen();
    if (!mounted) {
      return;
    }
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.of(context).pop();
      }
    });
  }

  void _attachStreams() {
    _subscriptions.add(
      _player.stream.videoParams.listen((params) {
        final int? width = (params.dw != null && params.dw! > 0)
            ? params.dw
            : params.w;
        final int? height = (params.dh != null && params.dh! > 0)
            ? params.dh
            : params.h;
        if (!mounted || width == null || height == null) return;
        if (width <= 0 || height <= 0) return;
        _videoWidth = width;
        _videoHeight = height;
        _scheduleResizeVideoOutput(immediate: true);
        unawaited(_applyAnime4kForCurrentVideo());
        if (_pipSupported) {
          unawaited(_syncPipEnabled());
        }
      }),
    );
    _subscriptions.add(
      _player.stream.playing.listen((playing) {
        if (!mounted) return;
        setState(() => _isPlaying = playing);
        _maybeUpdatePipPlayback(force: true);
        _updateDiscordPresence(force: true);
        _updateMpris(force: true);
        if (playing) {
          _scheduleAutoHide();
        } else {
          _hideTimer?.cancel();
          _emitProgress();
        }
      }),
    );
    _subscriptions.add(
      _player.stream.rate.listen((rate) {
        if (!mounted || !rate.isFinite || rate <= 0) return;
        final double clamped = rate.clamp(0.25, 3.0);
        if ((clamped - _playerRate).abs() < 0.0001) return;
        _playerRate = clamped;
        _updateMpris(force: true);
      }),
    );
    _subscriptions.add(
      _player.stream.volume.listen((volume) {
        if (!mounted || !volume.isFinite) return;
        final double clamped = (volume / 100.0).clamp(0.0, 1.0);
        if ((clamped - _playerVolume).abs() < 0.0001) return;
        _playerVolume = clamped;
        _updateMpris(force: true);
      }),
    );
    _subscriptions.add(
      _player.stream.buffering.listen((buffering) {
        if (!mounted) return;
        setState(() => _isBuffering = buffering);
      }),
    );
    _subscriptions.add(
      _player.stream.position.listen((position) {
        if (!mounted || _isSeeking) return;
        if (_pendingResumePosition != null) {
          if (position <= Duration.zero) {
            return;
          }
          _pendingResumePosition = null;
        }
        setState(() {
          _position = position;
          if (_isPlaying && _errorMessage != null) {
            _errorMessage = null;
          }
        });
        _maybeUpdatePipPlayback();
        _updateMpris();
        if ((position - _lastDiscordPosition).abs().inMilliseconds > 5000) {
          _updateDiscordPresence();
        }
        _maybeAutoSkipIntro(position);
      }),
    );
    _subscriptions.add(
      _player.stream.duration.listen((duration) {
        if (!mounted) return;
        setState(() => _duration = duration);
        _maybeUpdatePipPlayback(force: true);
        _updateMpris(force: true);
        if (duration > Duration.zero && _lastDiscordDuration == Duration.zero) {
          _updateDiscordPresence(force: true);
        }
        if (duration > Duration.zero) {
          _maybeFetchAniSkip(duration);
        }
      }),
    );
    _subscriptions.add(
      _player.stream.buffer.listen((buffer) {
        if (!mounted) return;
        setState(() => _buffer = buffer);
      }),
    );
    _subscriptions.add(
      _player.stream.tracks.listen((tracks) {
        if (!mounted) return;
        setState(() => _tracks = tracks);
      }),
    );
    _subscriptions.add(
      _player.stream.track.listen((track) {
        if (!mounted) return;
        setState(() => _track = track);
      }),
    );
    _subscriptions.add(
      _player.stream.error.listen((error) {
        if (!mounted || error.trim().isEmpty) return;
        if (_isNonFatalPlayerError(error)) return;
        setState(() => _errorMessage = error);
      }),
    );
  }

  Future<void> _applyAnime4kForCurrentVideo({bool force = false}) async {
    if (_closing || _disposing || _playerDisposed) {
      return;
    }
    final PlayerSettings settings = ref.read(playerSettingsProvider);
    final int? height = _videoHeight > 0 ? _videoHeight : null;
    final String signature = settings.anime4k.signatureFor(height);
    if (!force && signature == _appliedAnime4kSignature) {
      return;
    }
    final int token = ++_anime4kApplyToken;
    final bool ok = await Anime4kShaderManager.instance.apply(
      _player,
      settings.anime4k,
      videoHeight: height,
    );
    if (!mounted ||
        token != _anime4kApplyToken ||
        _closing ||
        _disposing ||
        _playerDisposed) {
      return;
    }
    _appliedAnime4kSignature = ok ? signature : null;
  }

  Future<void> _resizeVideoOutput(int width, int height) async {
    if (defaultTargetPlatform == TargetPlatform.android ||
        !mounted ||
        _closing ||
        _disposing ||
        _playerDisposed ||
        width <= 0 ||
        height <= 0) {
      return;
    }
    try {
      await _controller.platform.future;
      if (!mounted || _closing || _disposing || _playerDisposed) {
        return;
      }
      if (ref.read(playerSettingsProvider).anime4k == Anime4kPreset.off) {
        await _controller.setSize();
        return;
      }
      final FlutterView view = View.of(context);
      final Size physical = view.physicalSize;
      if (!physical.width.isFinite ||
          !physical.height.isFinite ||
          physical.width <= 0 ||
          physical.height <= 0) {
        return;
      }
      final double scale;
      if (suhamaIsDesktopPlatform) {
        scale = math.min(physical.width / width, physical.height / height);
      } else {
        final double videoLong = math.max(width, height).toDouble();
        final double videoShort = math.min(width, height).toDouble();
        final double screenLong = math.max(physical.width, physical.height);
        final double screenShort = math.min(physical.width, physical.height);
        scale = math.min(screenLong / videoLong, screenShort / videoShort);
      }
      if (!scale.isFinite || scale <= 0) {
        return;
      }
      await _controller.setSize(
        width: math.max(1, (width * scale).round()),
        height: math.max(1, (height * scale).round()),
      );
    } on UnsupportedError {
      return;
    } catch (_) {
      return;
    }
  }

  bool _isNonFatalPlayerError(String error) {
    final String lower = error.toLowerCase();
    return lower.contains('ffurl_read') ||
        lower.contains('tcp:') ||
        lower.contains('tls:') ||
        lower.contains('0xdfb9b0bb') ||
        lower.contains('reconnect') ||
        lower.contains('broken pipe');
  }

  Future<void> _bootPlayback() async {
    final PlayerSettings settings = ref.read(playerSettingsProvider);
    await _player.setRate(settings.playbackSpeed);
    await _controller.platform.future;
    if (!mounted) return;
    if (_sources.isNotEmpty) {
      await _openSource(_sourceIndex, startAt: widget.initialPosition);
    } else if (_currentEpisode.loadSources != null) {
      await _loadEpisodeSources(_episodeIndex);
    }
    _scheduleAutoHide();
  }

  Future<void> _loadEpisodeSources(int episodeIndex) async {
    if (episodeIndex < 0 || episodeIndex >= widget.episodes.length) {
      return;
    }
    final PlayerEpisodeItem episode = widget.episodes[episodeIndex];
    final List<StreamOption>? cached = _loadedEpisodeSources[episodeIndex];
    if (cached != null && cached.isNotEmpty) {
      setState(() {
        _sources = List<StreamOption>.from(cached);
        _sourceIndex = 0;
        _loadingEpisodeSources = false;
      });
      await _openSource(0);
      return;
    }
    final PlayerEpisodeSourcesLoader? loader = episode.loadSources;
    if (loader == null) {
      setState(() {
        _loadingEpisodeSources = false;
        _errorMessage = 'Could not load streams: No streams found';
        _isBuffering = false;
      });
      return;
    }
    final int token = ++_episodeLoadToken;
    setState(() {
      _errorMessage = null;
      _isBuffering = true;
      _loadingEpisodeSources = true;
    });
    try {
      final List<StreamOption> loaded = await loader();
      if (!mounted ||
          token != _episodeLoadToken ||
          episodeIndex != _episodeIndex) {
        return;
      }
      if (loaded.isEmpty) {
        throw Exception('No streams found');
      }
      _loadedEpisodeSources[episodeIndex] = List<StreamOption>.from(loaded);
      setState(() {
        _sources = List<StreamOption>.from(loaded);
        _sourceIndex = 0;
        _loadingEpisodeSources = false;
      });
      await _openSource(0);
    } catch (error) {
      if (!mounted ||
          token != _episodeLoadToken ||
          episodeIndex != _episodeIndex) {
        return;
      }
      setState(() {
        _loadingEpisodeSources = false;
        _errorMessage = 'Could not load streams: ${describeAppError(error)}';
        _isBuffering = false;
      });
    }
  }

  Future<void> _retryCurrentPlayback() async {
    if (_sources.isEmpty && _currentEpisode.loadSources != null) {
      await _loadEpisodeSources(_episodeIndex);
      return;
    }
    await _openSource(_sourceIndex);
  }

  bool get _isPlaybackLoading => _isBuffering || _loadingEpisodeSources;

  Future<void> _openSource(int index, {Duration? startAt}) async {
    if (index < 0 || index >= _sources.length) return;
    final int token = ++_openToken;
    final StreamOption source = _sources[index];
    final Duration? resume = startAt != null && startAt > Duration.zero
        ? startAt
        : null;
    setState(() {
      _sourceIndex = index;
      _errorMessage = null;
      _isBuffering = true;
      _buffer = Duration.zero;
      _duration = Duration.zero;
      _tracks = const Tracks();
      _track = const Track();
    });
    try {
      await _player.stop();
      if (!mounted || token != _openToken) return;
      final NetworkSettings networkSettings = ref.read(networkSettingsProvider);
      final Map<String, String> headers = networkSettings.applyUserAgent(
        source.headers,
      );
      final dynamic platform = _player.platform;
      if (platform is NativePlayer) {
        final Uri? uri = Uri.tryParse(source.url.trim());
        final bool isNetworkUrl =
            uri != null &&
            uri.isAbsolute &&
            (uri.scheme == 'http' || uri.scheme == 'https');
        if (networkSettings.isDohEnabled && isNetworkUrl) {
          final String proxyUrl = await appDohProxy.ensureStarted();
          if (!mounted || token != _openToken) return;
          await platform.setProperty('http-proxy', proxyUrl);
        } else {
          await platform.setProperty('http-proxy', '');
        }
      }
      await _applyAnime4kForCurrentVideo(force: true);
      if (!mounted || token != _openToken) return;
      await _player.open(
        Media(
          source.url,
          httpHeaders: headers.isEmpty ? null : headers,
          start: resume,
        ),
      );
      if (!mounted || token != _openToken) return;
      final PlayerSettings settings = ref.read(playerSettingsProvider);
      await _player.setRate(settings.playbackSpeed);
    } catch (error) {
      if (!mounted || token != _openToken) return;
      setState(() {
        _errorMessage = 'Could not play video: ${describeAppError(error)}';
        _isBuffering = false;
      });
    }
  }

  Future<void> _maybeFetchAniSkip(Duration duration) async {
    if (!widget.isAnime ||
        widget.malId == null ||
        !ref.read(playerSettingsProvider).aniSkipAutoSkip) {
      return;
    }
    if (_fetchedAniSkipEpisodeIndex == _episodeIndex) {
      return;
    }
    final int episodeIndex = _episodeIndex;
    _fetchedAniSkipEpisodeIndex = episodeIndex;
    final int token = ++_aniSkipToken;
    final SkipInterval? interval = await fetchAniSkipIntro(
      malId: widget.malId!,
      episodeNumber: _currentEpisode.number,
      episodeLength: duration,
    );
    if (!mounted || token != _aniSkipToken || episodeIndex != _episodeIndex) {
      return;
    }
    setState(() {
      _introInterval = interval;
    });
  }

  Future<void> _maybeAutoSkipIntro(Duration position) async {
    if (!widget.isAnime || _isAutoSkipping || _isSeeking) {
      return;
    }
    final PlayerSettings settings = ref.read(playerSettingsProvider);
    if (!settings.aniSkipAutoSkip) {
      return;
    }
    final SkipInterval? interval = _introInterval;
    if (interval == null) {
      return;
    }
    if (settings.aniSkipOncePerSession &&
        _autoSkippedEpisodes.contains(_episodeIndex)) {
      return;
    }
    final double seconds = position.inMilliseconds / 1000.0;
    if (!interval.contains(seconds)) {
      return;
    }
    _isAutoSkipping = true;
    _autoSkippedEpisodes.add(_episodeIndex);
    final Duration target = _clampDuration(
      Duration(milliseconds: (interval.endTime * 1000).round()),
    );
    try {
      await _player.seek(target);
      if (!mounted) {
        return;
      }
      _pendingResumePosition = null;
      _skipNoticeTimer?.cancel();
      setState(() {
        _position = target;
        _showSkippedIntroNotice = true;
      });
      _emitProgress();
      _emitMprisSeeked(target);
      _skipNoticeTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) {
          setState(() => _showSkippedIntroNotice = false);
        }
      });
    } finally {
      _isAutoSkipping = false;
    }
  }

  static const int _defaultIntroSkipSeconds = 85;

  Future<void> _skipIntroOr85Seconds() async {
    final SkipInterval? interval = _introInterval;
    final double currentSeconds = _position.inMilliseconds / 1000.0;
    final Duration target =
        interval != null && interval.contains(currentSeconds)
        ? _clampDuration(
            Duration(milliseconds: (interval.endTime * 1000).round()),
          )
        : _clampDuration(
            _position + const Duration(seconds: _defaultIntroSkipSeconds),
          );
    await _player.seek(target);
    if (!mounted) {
      return;
    }
    _pendingResumePosition = null;
    if (interval != null && interval.contains(currentSeconds)) {
      _autoSkippedEpisodes.add(_episodeIndex);
    }
    HapticFeedback.selectionClick();
    setState(() => _position = target);
    _emitProgress();
    _emitMprisSeeked(target);
    _scheduleAutoHide();
  }

  bool get _isInsideIntro {
    final SkipInterval? interval = _introInterval;
    if (interval == null) {
      return false;
    }
    return interval.contains(_position.inMilliseconds / 1000.0);
  }

  Future<void> _switchEpisode(int newIndex) async {
    if (newIndex < 0 || newIndex >= widget.episodes.length) return;
    _pendingResumePosition = null;
    _aniSkipToken += 1;
    _episodeLoadToken += 1;
    _openToken += 1;
    setState(() {
      _episodeIndex = newIndex;
      _sources = List<StreamOption>.from(
        _loadedEpisodeSources[newIndex] ?? const [],
      );
      _sourceIndex = 0;
      _importedSubtitles.clear();
      _position = Duration.zero;
      _duration = Duration.zero;
      _buffer = Duration.zero;
      _tracks = const Tracks();
      _track = const Track();
      _videoWidth = 0;
      _videoHeight = 0;
      _appliedAnime4kSignature = null;
      _introInterval = null;
      _fetchedAniSkipEpisodeIndex = null;
      _showSkippedIntroNotice = false;
      _activePanel = _ActivePanel.none;
      _errorMessage = null;
      _isBuffering = true;
      _loadingEpisodeSources = false;
    });
    _emitProgress();
    _updateDiscordPresence(force: true);
    _updateMpris(force: true);
    unawaited(_player.stop());
    if (_sources.isNotEmpty) {
      await _openSource(0);
    } else {
      await _loadEpisodeSources(newIndex);
    }
    _scheduleAutoHide();
  }

  Future<void> _importSubtitleFile() async {
    final PlatformFile? file = await FilePicker.pickFile(
      dialogTitle: 'Select subtitle file',
      type: FileType.custom,
      allowedExtensions: const ['srt', 'ass', 'ssa', 'vtt', 'sub'],
    );
    final String? path = file?.path;
    if (path == null || path.isEmpty || !mounted) return;
    final ExternalSubtitle sub = ExternalSubtitle(
      label: file?.name ?? 'Imported subtitle',
      url: path,
      language: 'Local',
    );
    setState(() {
      _importedSubtitles.add(sub);
    });
    await _player.setSubtitleTrack(SubtitleTrack.uri(path, title: sub.label));
  }

  void _toggleControls() {
    if (_activePanel != _ActivePanel.none) {
      setState(() => _activePanel = _ActivePanel.none);
      _scheduleAutoHide();
      return;
    }
    setState(() {
      _controlsVisible = !_controlsVisible;
      _controlsDismissedByTap = !_controlsVisible;
    });
    if (_controlsVisible) {
      _scheduleAutoHide();
    } else {
      _hideTimer?.cancel();
    }
  }

  void _handleSurfaceTap(TapUpDetails details) {
    if (_isLocked) {
      _toggleLockHint();
      return;
    }
    _toggleControls();
  }

  Future<void> _togglePlayPause() async {
    if (_isLocked || _isPlaybackLoading || _errorMessage != null) {
      return;
    }
    HapticFeedback.selectionClick();
    await _player.playOrPause();
    if (!mounted) {
      return;
    }
    if (_isPlaying && _controlsVisible) {
      _scheduleAutoHide();
    }
  }

  void _handlePointerHover(PointerHoverEvent event) {
    if (!suhamaIsDesktop(context) ||
        _isLocked ||
        ref.read(playerSettingsProvider).ignoreCursorMovement) {
      return;
    }
    if (!_controlsVisible) {
      if (_controlsDismissedByTap && !_isPlaying) {
        return;
      }
      setState(() {
        _controlsVisible = true;
        _controlsDismissedByTap = false;
      });
    }
    if (_isPlaying && !_isSeeking && _activePanel == _ActivePanel.none) {
      _scheduleAutoHide();
    }
  }

  MouseCursor _cursorFor(BuildContext context) {
    if (!suhamaIsDesktop(context) ||
        _isLocked ||
        ref.read(playerSettingsProvider).keepCursorVisible) {
      return SystemMouseCursors.basic;
    }
    if (!_controlsVisible && _isPlaying) {
      return SystemMouseCursors.none;
    }
    return SystemMouseCursors.basic;
  }

  void _handleEscapeKey() {
    if (_activePanel != _ActivePanel.none) {
      setState(() => _activePanel = _ActivePanel.none);
      _scheduleAutoHide();
      return;
    }
    unawaited(_closePlayer());
  }

  Future<void> _toggleFullscreen() async {
    if (suhamaIsDesktopPlatform) {
      final bool next = !_desktopFullscreen;
      SuhamaFullscreen.setDesktop(next);
      setState(() => _desktopFullscreen = next);
      _scheduleResizeVideoOutput();
      if (_controlsVisible) {
        _scheduleAutoHide();
      }
      return;
    }
    await SuhamaFullscreen.toggle(
      lockLandscape: true,
      restoreOrientation: false,
    );
    if (mounted && _controlsVisible) {
      _scheduleAutoHide();
    }
  }

  Future<double> _readVolume() async {
    try {
      return (await VolumeController.instance.getVolume()).clamp(0.0, 1.0);
    } catch (_) {
      return (_player.state.volume / 100.0).clamp(0.0, 1.0);
    }
  }

  Future<void> _writeVolume(double value) async {
    final double next = value.clamp(0.0, 1.0);
    try {
      await VolumeController.instance.setVolume(next);
    } catch (_) {
      await _player.setVolume(next * 100);
    }
  }

  void _showVolumeHud(double value) {
    if (!mounted) {
      return;
    }
    _gestureHudTimer?.cancel();
    setState(() {
      _gestureKind = _VerticalGestureKind.volume;
      _gestureCurrentValue = value;
      _showGestureHud = true;
    });
    _gestureHudTimer = Timer(const Duration(milliseconds: 850), () {
      if (mounted) {
        setState(() {
          _showGestureHud = false;
          _gestureKind = null;
        });
      }
    });
  }

  Future<void> _adjustVolume(double delta) async {
    if (_isLocked || _activePanel != _ActivePanel.none) {
      return;
    }
    final double current = await _readVolume();
    final double next = (current + delta).clamp(0.0, 1.0);
    await _writeVolume(next);
    _isMuted = next <= 0.001;
    if (!_isMuted) {
      _volumeBeforeMute = next;
    }
    _showVolumeHud(next);
  }

  Future<void> _toggleMute() async {
    if (_isLocked || _activePanel != _ActivePanel.none) {
      return;
    }
    final double current = await _readVolume();
    if (current <= 0.001 || _isMuted) {
      final double restore = _volumeBeforeMute.clamp(0.01, 1.0);
      await _writeVolume(restore);
      _isMuted = false;
      _showVolumeHud(restore);
      return;
    }
    _volumeBeforeMute = current;
    await _writeVolume(0);
    _isMuted = true;
    _showVolumeHud(0);
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    final LogicalKeyboardKey key = event.logicalKey;
    if (event is KeyUpEvent) {
      if (key == LogicalKeyboardKey.space && _spaceDown) {
        _spaceHoldTimer?.cancel();
        _spaceHoldTimer = null;
        _spaceDown = false;
        if (_spaceBoostTriggered) {
          _spaceBoostTriggered = false;
          unawaited(_endSpeedBoost());
        } else if (_activePanel == _ActivePanel.none && !_isLocked) {
          unawaited(_togglePlayPause());
        }
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final bool repeat = event is KeyRepeatEvent;
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (!repeat) {
        _handleEscapeKey();
      }
      return KeyEventResult.handled;
    }
    if (_activePanel != _ActivePanel.none || _isLocked) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.space) {
      if (!repeat && !_spaceDown) {
        _spaceDown = true;
        _spaceBoostTriggered = false;
        _spaceHoldTimer?.cancel();
        _spaceHoldTimer = Timer(const Duration(milliseconds: 250), () {
          if (!mounted ||
              !_spaceDown ||
              _isLocked ||
              _activePanel != _ActivePanel.none ||
              !_isPlaying ||
              _isPlaybackLoading ||
              _errorMessage != null) {
            return;
          }
          _spaceBoostTriggered = true;
          unawaited(_beginSpeedBoost(rightSide: true));
        });
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyK) {
      if (!repeat) {
        unawaited(_togglePlayPause());
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      final bool forward = key == LogicalKeyboardKey.arrowRight;
      if (keyboard.isShiftPressed) {
        if (!repeat) {
          unawaited(_switchEpisode(_episodeIndex + (forward ? 1 : -1)));
        }
        return KeyEventResult.handled;
      }
      final int seconds = ref.read(playerSettingsProvider).doubleTapSeekSeconds;
      unawaited(_seekBySeconds(forward ? seconds : -seconds));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown) {
      unawaited(
        _adjustVolume(key == LogicalKeyboardKey.arrowUp ? 0.05 : -0.05),
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyM) {
      if (!repeat) {
        unawaited(_toggleMute());
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyF || key == LogicalKeyboardKey.f11) {
      if (!repeat) {
        unawaited(_toggleFullscreen());
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyN) {
      if (!repeat) {
        unawaited(_switchEpisode(_episodeIndex + 1));
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyP) {
      if (!repeat) {
        unawaited(_switchEpisode(_episodeIndex - 1));
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _scheduleAutoHide() {
    _hideTimer?.cancel();
    if (!_isPlaying || _isSeeking || _activePanel != _ActivePanel.none) {
      return;
    }
    _hideTimer = Timer(const Duration(milliseconds: 3500), () {
      if (mounted &&
          _isPlaying &&
          !_isSeeking &&
          _activePanel == _ActivePanel.none) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _openPanel(_ActivePanel panel) {
    HapticFeedback.selectionClick();
    _hideTimer?.cancel();
    setState(() {
      _activePanel = _activePanel == panel ? _ActivePanel.none : panel;
      _controlsVisible = true;
      _controlsDismissedByTap = false;
    });
    if (_activePanel == _ActivePanel.none) {
      _scheduleAutoHide();
    }
  }

  Future<void> _seekBySeconds(int signedSeconds) async {
    if (signedSeconds == 0) {
      return;
    }
    final Duration target = _clampDuration(
      _position + Duration(seconds: signedSeconds),
    );
    await _player.seek(target);
    if (!mounted) {
      return;
    }
    _pendingResumePosition = null;
    HapticFeedback.selectionClick();
    _seekFeedbackTimer?.cancel();
    final bool isRight = signedSeconds > 0;
    setState(() {
      _position = target;
      _seekFeedbackRight = isRight;
      _seekFeedbackSeconds =
          (_seekFeedbackRight == isRight ? _seekFeedbackSeconds : 0) +
          signedSeconds.abs();
    });
    _emitProgress();
    _emitMprisSeeked(target);
    _seekFeedbackTimer = Timer(const Duration(milliseconds: 750), () {
      if (mounted) {
        setState(() => _seekFeedbackSeconds = 0);
      }
    });
    if (_controlsVisible) {
      _scheduleAutoHide();
    }
  }

  Future<void> _handleDoubleTap(TapDownDetails details, double width) async {
    if (_isLocked || _activePanel != _ActivePanel.none) return;
    final int seconds = ref.read(playerSettingsProvider).doubleTapSeekSeconds;
    final bool isRight = details.localPosition.dx >= width / 2;
    await _seekBySeconds(isRight ? seconds : -seconds);
  }

  Future<void> _startSpeedBoost(
    LongPressStartDetails details,
    double width,
  ) async {
    await _beginSpeedBoost(rightSide: details.localPosition.dx >= width / 2);
  }

  Future<void> _beginSpeedBoost({required bool rightSide}) async {
    if (_isLocked ||
        _activePanel != _ActivePanel.none ||
        _errorMessage != null ||
        _isPlaybackLoading ||
        _isSpeedBoostActive) {
      return;
    }
    _speedBoostRestoreRate = ref.read(playerSettingsProvider).playbackSpeed;
    _hideTimer?.cancel();
    _seekFeedbackTimer?.cancel();
    HapticFeedback.selectionClick();
    setState(() {
      _isSpeedBoostActive = true;
      _speedBoostRight = rightSide;
      _seekFeedbackSeconds = 0;
    });
    try {
      await _player.setRate(2.0);
    } catch (_) {
      if (mounted) {
        setState(() => _isSpeedBoostActive = false);
      }
    }
  }

  Future<void> _endSpeedBoost() async {
    if (!_isSpeedBoostActive) {
      return;
    }
    final double restoreRate = _speedBoostRestoreRate;
    _isSpeedBoostActive = false;
    if (mounted) {
      setState(() => _isSpeedBoostActive = false);
    }
    try {
      await _player.setRate(restoreRate);
    } catch (_) {}
    if (mounted && _controlsVisible) {
      _scheduleAutoHide();
    }
  }

  static const double _brightnessGamma = 2.2;

  double _linearToPerceptualBrightness(double value) {
    return math.pow(value.clamp(0.0, 1.0), 1.0 / _brightnessGamma).toDouble();
  }

  double _perceptualToLinearBrightness(double value) {
    return math.pow(value.clamp(0.0, 1.0), _brightnessGamma).toDouble();
  }

  Future<void> _onVerticalDragStart(
    DragStartDetails details,
    double width,
  ) async {
    if (_isLocked ||
        _activePanel != _ActivePanel.none ||
        !suhamaIsMobilePlatform ||
        !ref.read(playerSettingsProvider).volumeBrightnessGestures) {
      return;
    }
    _gestureHudTimer?.cancel();
    final bool isLeft = details.localPosition.dx < width / 2;
    if (isLeft && !suhamaSupportsScreenBrightness) {
      return;
    }
    _gestureKind = isLeft
        ? _VerticalGestureKind.brightness
        : _VerticalGestureKind.volume;
    _gestureAccumulatedDy = 0;
    try {
      _gestureStartValue = isLeft
          ? _linearToPerceptualBrightness(
              await ScreenBrightness.instance.application,
            )
          : await VolumeController.instance.getVolume();
    } catch (_) {
      _gestureStartValue = 0.5;
    }
    if (!mounted || _gestureKind == null) {
      return;
    }
    _gestureCurrentValue = _gestureStartValue;
    setState(() => _showGestureHud = true);
  }

  Future<void> _onVerticalDragUpdate(
    DragUpdateDetails details,
    double height,
  ) async {
    final _VerticalGestureKind? kind = _gestureKind;
    if (kind == null ||
        _isLocked ||
        !suhamaIsMobilePlatform ||
        !ref.read(playerSettingsProvider).volumeBrightnessGestures) {
      return;
    }
    _gestureAccumulatedDy -= details.delta.dy;
    final double deltaFraction = _gestureAccumulatedDy / (height * 0.7);
    final double next = (_gestureStartValue + deltaFraction).clamp(0.0, 1.0);
    _gestureCurrentValue = next;
    try {
      if (kind == _VerticalGestureKind.brightness) {
        await ScreenBrightness.instance.setApplicationScreenBrightness(
          _perceptualToLinearBrightness(next),
        );
      } else {
        await VolumeController.instance.setVolume(next);
      }
    } catch (_) {}
    if (mounted) {
      setState(() {});
    }
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    _gestureHudTimer?.cancel();
    _gestureHudTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) {
        setState(() {
          _showGestureHud = false;
          _gestureKind = null;
        });
      }
    });
  }

  void _onVerticalDragCancel() {
    _onVerticalDragEnd(DragEndDetails());
  }

  Duration _clampDuration(Duration value) {
    if (value < Duration.zero) return Duration.zero;
    if (_duration > Duration.zero && value > _duration) return _duration;
    return value;
  }

  String _formatDuration(Duration duration) {
    final int totalSeconds = duration.inSeconds.clamp(0, 359999);
    final int hours = totalSeconds ~/ 3600;
    final int minutes = (totalSeconds % 3600) ~/ 60;
    final int seconds = totalSeconds % 60;
    final String mm = hours > 0
        ? minutes.toString().padLeft(2, '0')
        : '$minutes';
    final String ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$mm:$ss';
    }
    return '$mm:$ss';
  }

  String _episodeDisplaySubtitle() {
    final PlayerEpisodeItem episode = _currentEpisode;
    final String epTitle = episode.title.trim();
    return widget.episodes.length == 1 && epTitle.isEmpty
        ? 'Movie'
        : epTitle.isEmpty
        ? 'Episode ${episode.number}'
        : epTitle.toLowerCase().startsWith('episode ') ||
              epTitle.toLowerCase().startsWith('ep ')
        ? epTitle
        : 'Episode ${episode.number} · $epTitle';
  }

  void _updateDiscordPresence({bool force = false}) {
    if (_disposing) {
      return;
    }
    final DateTime now = DateTime.now();
    if (!force &&
        _lastDiscordEpisodeIndex == _episodeIndex &&
        _lastDiscordPlaying == _isPlaying &&
        _lastDiscordSyncAt != null &&
        now.difference(_lastDiscordSyncAt!).inMilliseconds < 2000) {
      return;
    }
    _lastDiscordSyncAt = now;
    _lastDiscordPosition = _position;
    _lastDiscordPlaying = _isPlaying;
    _lastDiscordEpisodeIndex = _episodeIndex;
    _lastDiscordDuration = _duration;
    final String subtitle = _episodeDisplaySubtitle();
    final DateTime startedAt = now.subtract(_position);
    final DateTime? endsAt = _duration > _position
        ? now.add(_duration - _position)
        : null;
    _discord.setActivity(
      _discordOwner,
      DiscordActivity(
        kind: widget.isAnime
            ? DiscordActivityKind.anime
            : DiscordActivityKind.video,
        title: widget.title,
        subtitle: subtitle,
        coverUrl: widget.coverUrl,
        startedAt: startedAt,
        endsAt: endsAt,
        isPaused: !_isPlaying,
      ),
    );
  }

  @override
  void dispose() {
    _disposing = true;
    WidgetsBinding.instance.removeObserver(this);
    _discord.clearActivity(_discordOwner);
    try {
      _emitProgress();
    } catch (_) {}
    _hideTimer?.cancel();
    _seekFeedbackTimer?.cancel();
    _skipNoticeTimer?.cancel();
    _gestureHudTimer?.cancel();
    _progressTimer?.cancel();
    _resizeTimer?.cancel();
    _spaceHoldTimer?.cancel();
    _pipUpdateClock.stop();
    _pipSubscription?.cancel();
    _mprisSubscription?.cancel();
    _deactivateMpris();
    if (_pipSupported) {
      unawaited(SuhamaPip.setEnabled(enabled: false));
    }
    for (final StreamSubscription<dynamic> sub in _subscriptions) {
      sub.cancel();
    }
    if (suhamaIsMobilePlatform) {
      VolumeController.instance.showSystemUI = true;
    }
    unawaited(_exitFullscreen());
    if (!_playerDisposed) {
      unawaited(_stopPlayer());
      unawaited(_disposePlayer());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<Anime4kPreset>(
      playerSettingsProvider.select((settings) => settings.anime4k),
      (Anime4kPreset? previous, Anime4kPreset next) {
        if (previous == next) {
          return;
        }
        _scheduleResizeVideoOutput(immediate: true);
        unawaited(_applyAnime4kForCurrentVideo(force: true));
      },
    );
    final PlayerSettings settings = ref.watch(playerSettingsProvider);
    final bool verticalGesturesEnabled =
        suhamaIsMobile(context) && settings.volumeBrightnessGestures;
    final List<AudioTrack> realAudioTracks = _tracks.audio
        .where((track) => track.id != 'auto' && track.id != 'no')
        .toList();

    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          return;
        }
        if (_activePanel != _ActivePanel.none) {
          setState(() => _activePanel = _ActivePanel.none);
          _scheduleAutoHide();
          return;
        }
        unawaited(_closePlayer());
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Scaffold(
          backgroundColor: SuhamaColors.canvas,
          body: MouseRegion(
            cursor: _cursorFor(context),
            onHover: _handlePointerHover,
            child: LayoutBuilder(
              builder: (context, constraints) {
                return AbsorbPointer(
                  absorbing: _isPip,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(
                        child: Video(
                          controller: _controller,
                          controls: NoVideoControls,
                          fit: settings.fitMode.boxFit,
                          pauseUponEnteringBackgroundMode: !_pipSupported,
                          subtitleViewConfiguration: SubtitleViewConfiguration(
                            style: TextStyle(
                              height: 1.35,
                              fontSize: 30 * settings.subtitleScale,
                              fontWeight: FontWeight.w600,
                              color: settings.subtitleColor.color,
                              shadows: [
                                const Shadow(
                                  blurRadius: 6,
                                  color: SuhamaColors.canvas,
                                  offset: Offset(0, 1.5),
                                ),
                                Shadow(
                                  blurRadius: 12,
                                  color: SuhamaColors.canvas.withValues(
                                    alpha: 0.87,
                                  ),
                                ),
                              ],
                            ),
                            padding: EdgeInsets.fromLTRB(
                              24,
                              24,
                              24,
                              settings.subtitleBottomOffset,
                            ),
                          ),
                        ),
                      ),
                      IgnorePointer(
                        child: AnimatedOpacity(
                          opacity: !_isLocked && _controlsVisible ? 1 : 0,
                          duration: SuhamaMotion.medium,
                          curve: SuhamaMotion.enter,
                          child: ColoredBox(
                            color: SuhamaColors.canvas.withValues(alpha: 0.42),
                          ),
                        ),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: _handleSurfaceTap,
                        onDoubleTap: () {},
                        onDoubleTapDown: (details) =>
                            _handleDoubleTap(details, constraints.maxWidth),
                        onLongPressStart: (details) =>
                            _startSpeedBoost(details, constraints.maxWidth),
                        onLongPressEnd: (_) => _endSpeedBoost(),
                        onLongPressCancel: _endSpeedBoost,
                        onVerticalDragStart: verticalGesturesEnabled
                            ? (details) => _onVerticalDragStart(
                                details,
                                constraints.maxWidth,
                              )
                            : null,
                        onVerticalDragUpdate: verticalGesturesEnabled
                            ? (details) => _onVerticalDragUpdate(
                                details,
                                constraints.maxHeight,
                              )
                            : null,
                        onVerticalDragEnd: verticalGesturesEnabled
                            ? _onVerticalDragEnd
                            : null,
                        onVerticalDragCancel: verticalGesturesEnabled
                            ? _onVerticalDragCancel
                            : null,
                      ),
                      AnimatedSwitcher(
                        duration: SuhamaMotion.medium,
                        switchInCurve: SuhamaMotion.enter,
                        switchOutCurve: SuhamaMotion.exit,
                        transitionBuilder: _fadeScaleTransition,
                        child:
                            _isPlaybackLoading &&
                                _errorMessage == null &&
                                !_isPip
                            ? const IgnorePointer(
                                key: ValueKey<String>('buffering'),
                                child: SafeArea(
                                  child: Center(
                                    child: ExpressiveLoader(
                                      contained: true,
                                      size: 44,
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(
                                key: ValueKey<String>('not-buffering'),
                              ),
                      ),
                      AnimatedSwitcher(
                        duration: SuhamaMotion.fast,
                        switchInCurve: SuhamaMotion.enter,
                        switchOutCurve: SuhamaMotion.exit,
                        transitionBuilder: _fadeScaleTransition,
                        child: _seekFeedbackSeconds > 0
                            ? IgnorePointer(
                                key: ValueKey<String>(
                                  'seek-feedback-$_seekFeedbackRight',
                                ),
                                child: _SeekFeedbackPill(
                                  seconds: _seekFeedbackSeconds,
                                  isRight: _seekFeedbackRight,
                                ),
                              )
                            : const SizedBox.shrink(
                                key: ValueKey<String>('seek-feedback-hidden'),
                              ),
                      ),
                      AnimatedSwitcher(
                        duration: SuhamaMotion.fast,
                        switchInCurve: SuhamaMotion.enter,
                        switchOutCurve: SuhamaMotion.exit,
                        transitionBuilder: _fadeScaleTransition,
                        child: _isSpeedBoostActive
                            ? IgnorePointer(
                                key: ValueKey<String>(
                                  'speed-boost-$_speedBoostRight',
                                ),
                                child: _SpeedBoostPill(
                                  isRight: _speedBoostRight,
                                ),
                              )
                            : const SizedBox.shrink(
                                key: ValueKey<String>('speed-boost-hidden'),
                              ),
                      ),
                      AnimatedSwitcher(
                        duration: SuhamaMotion.medium,
                        switchInCurve: SuhamaMotion.enter,
                        switchOutCurve: SuhamaMotion.exit,
                        transitionBuilder: _fadeScaleTransition,
                        child: _showSkippedIntroNotice
                            ? const IgnorePointer(
                                key: ValueKey<String>('skipped-intro'),
                                child: _SkippedIntroPill(),
                              )
                            : const SizedBox.shrink(
                                key: ValueKey<String>('skipped-intro-hidden'),
                              ),
                      ),
                      AnimatedSwitcher(
                        duration: SuhamaMotion.fast,
                        switchInCurve: SuhamaMotion.enter,
                        switchOutCurve: SuhamaMotion.exit,
                        transitionBuilder: _fadeScaleTransition,
                        child: _showGestureHud && _gestureKind != null
                            ? IgnorePointer(
                                key: ValueKey<_VerticalGestureKind>(
                                  _gestureKind!,
                                ),
                                child: _VerticalGestureHud(
                                  kind: _gestureKind!,
                                  value: _gestureCurrentValue,
                                ),
                              )
                            : const SizedBox.shrink(
                                key: ValueKey<String>('gesture-hidden'),
                              ),
                      ),
                      AnimatedSwitcher(
                        duration: SuhamaMotion.medium,
                        switchInCurve: SuhamaMotion.enter,
                        switchOutCurve: SuhamaMotion.exit,
                        transitionBuilder: _fadeScaleTransition,
                        child: _errorMessage != null && !_isPip
                            ? _PlayerErrorOverlay(
                                key: const ValueKey<String>('player-error'),
                                message: _errorMessage!,
                                onRetry: _retryCurrentPlayback,
                                onPickSource: () =>
                                    _openPanel(_ActivePanel.source),
                              )
                            : const SizedBox.shrink(
                                key: ValueKey<String>('player-error-hidden'),
                              ),
                      ),
                      AnimatedSwitcher(
                        duration: SuhamaMotion.medium,
                        switchInCurve: SuhamaMotion.enter,
                        switchOutCurve: SuhamaMotion.exit,
                        transitionBuilder: _fadeScaleTransition,
                        child: _isLocked && !_isPip
                            ? IgnorePointer(
                                key: const ValueKey<String>('locked'),
                                ignoring: !_isLocked,
                                child: SafeArea(
                                  child: Align(
                                    alignment: Alignment.topLeft,
                                    child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: FilledButton.tonalIcon(
                                        onPressed: () {
                                          HapticFeedback.selectionClick();
                                          setState(() {
                                            _isLocked = false;
                                            _controlsVisible = true;
                                            _controlsDismissedByTap = false;
                                          });
                                          _scheduleAutoHide();
                                        },
                                        style: FilledButton.styleFrom(
                                          backgroundColor: SuhamaColors.scrim
                                              .withValues(alpha: 0.72),
                                          foregroundColor: SuhamaColors.onMedia,
                                        ),
                                        icon: const Icon(
                                          Icons.lock_open_rounded,
                                          size: 18,
                                        ),
                                        label: const Text('Unlock'),
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(
                                key: ValueKey<String>('unlocked'),
                              ),
                      ),
                      IgnorePointer(
                        ignoring: _isLocked || !_controlsVisible,
                        child: AnimatedOpacity(
                          opacity: _isLocked || !_controlsVisible ? 0 : 1,
                          duration: SuhamaMotion.medium,
                          curve: SuhamaMotion.enter,
                          child: _buildControlsOverlay(
                            context,
                            hasMultipleAudio: realAudioTracks.length > 1,
                          ),
                        ),
                      ),
                      SafeArea(
                        child: AnimatedSwitcher(
                          duration: SuhamaMotion.medium,
                          switchInCurve: SuhamaMotion.enter,
                          switchOutCurve: SuhamaMotion.exit,
                          transitionBuilder:
                              (Widget child, Animation<double> animation) {
                                final Animation<Offset> position =
                                    Tween<Offset>(
                                      begin: const Offset(0.12, 0),
                                      end: Offset.zero,
                                    ).animate(
                                      CurvedAnimation(
                                        parent: animation,
                                        curve: SuhamaMotion.enter,
                                        reverseCurve: SuhamaMotion.exit,
                                      ),
                                    );
                                return FadeTransition(
                                  opacity: animation,
                                  child: SlideTransition(
                                    position: position,
                                    child: child,
                                  ),
                                );
                              },
                          child: _activePanel == _ActivePanel.none
                              ? const SizedBox.shrink(
                                  key: ValueKey<String>('none'),
                                )
                              : KeyedSubtree(
                                  key: ValueKey<_ActivePanel>(_activePanel),
                                  child: Builder(
                                    builder: (BuildContext panelContext) =>
                                        Theme(
                                          data: playerPanelTheme(
                                            Theme.of(panelContext).colorScheme,
                                          ),
                                          child: _buildActivePanel(settings),
                                        ),
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  void _toggleLockHint() {
    HapticFeedback.selectionClick();
  }

  Widget _buildControlsOverlay(
    BuildContext context, {
    required bool hasMultipleAudio,
  }) {
    final double maxMs = _duration.inMilliseconds.toDouble();
    final double currentMs = _isSeeking
        ? _seekDraftMs
        : _position.inMilliseconds.toDouble().clamp(0, maxMs > 0 ? maxMs : 1);
    final double bufferFraction = maxMs > 0
        ? (_buffer.inMilliseconds / maxMs).clamp(0.0, 1.0)
        : 0.0;
    final String epSubtitle = _currentEpisode.subtitle?.isNotEmpty == true
        ? _currentEpisode.subtitle!
        : 'Episode ${_currentEpisode.number}';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    color: SuhamaColors.onMedia,
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(color: SuhamaColors.onMedia),
                        ),
                        Text(
                          epSubtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: SuhamaColors.onMedia.withValues(
                                  alpha: 0.70,
                                ),
                              ),
                        ),
                      ],
                    ),
                  ),
                  if (_pipSupported && suhamaIsMobilePlatform)
                    IconButton(
                      tooltip: 'Picture in picture',
                      color: SuhamaColors.onMedia,
                      icon: const Icon(Icons.picture_in_picture_alt_rounded),
                      onPressed: _enterPip,
                    ),
                  IconButton(
                    tooltip: 'Lock controls',
                    color: SuhamaColors.onMedia,
                    icon: const Icon(Icons.lock_outline_rounded),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      _hideTimer?.cancel();
                      setState(() {
                        _isLocked = true;
                        _activePanel = _ActivePanel.none;
                      });
                    },
                  ),
                  IconButton(
                    tooltip: 'Source',
                    color: SuhamaColors.onMedia,
                    icon: const Icon(Icons.dns_outlined),
                    onPressed: () => _openPanel(_ActivePanel.source),
                  ),
                  IconButton(
                    tooltip: 'Subtitles',
                    color: SuhamaColors.onMedia,
                    icon: const Icon(Icons.subtitles_outlined),
                    onPressed: () => _openPanel(_ActivePanel.subtitles),
                  ),
                  if (hasMultipleAudio)
                    IconButton(
                      tooltip: 'Audio',
                      color: SuhamaColors.onMedia,
                      icon: const Icon(Icons.audiotrack_outlined),
                      onPressed: () => _openPanel(_ActivePanel.audio),
                    ),
                  IconButton(
                    tooltip: 'Settings',
                    color: SuhamaColors.onMedia,
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: () => _openPanel(_ActivePanel.settings),
                  ),
                ],
              ),
            ),
            Center(
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _hasPreviousEpisode
                          ? Padding(
                              padding: const EdgeInsets.only(right: 24),
                              child: IconButton(
                                tooltip: 'Previous episode',
                                iconSize: 34,
                                color: SuhamaColors.onMedia,
                                onPressed: () =>
                                    _switchEpisode(_episodeIndex - 1),
                                icon: const Icon(Icons.skip_previous_rounded),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: SuhamaMotion.label,
                    switchInCurve: SuhamaMotion.enter,
                    switchOutCurve: SuhamaMotion.exit,
                    transitionBuilder: _fadeScaleTransition,
                    child: _isPlaybackLoading
                        ? const SizedBox(
                            key: ValueKey<String>('center-placeholder'),
                            width: 72,
                            height: 72,
                          )
                        : Tooltip(
                            key: const ValueKey<String>('center-play-toggle'),
                            message: _isPlaying ? 'Pause' : 'Play',
                            child: Semantics(
                              button: true,
                              label: _isPlaying ? 'Pause' : 'Play',
                              excludeSemantics: true,
                              onTap: () async {
                                HapticFeedback.selectionClick();
                                await _player.playOrPause();
                                _scheduleAutoHide();
                              },
                              child: Material(
                                color: SuhamaColors.onMedia.withValues(
                                  alpha: 0.18,
                                ),
                                shape: const CircleBorder(),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: () async {
                                    HapticFeedback.selectionClick();
                                    await _player.playOrPause();
                                    _scheduleAutoHide();
                                  },
                                  child: SizedBox(
                                    width: 72,
                                    height: 72,
                                    child: AnimatedSwitcher(
                                      duration: SuhamaMotion.label,
                                      switchInCurve: SuhamaMotion.enter,
                                      switchOutCurve: SuhamaMotion.exit,
                                      transitionBuilder: _fadeScaleTransition,
                                      child: Icon(
                                        _isPlaying
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
                                        key: ValueKey<bool>(_isPlaying),
                                        size: 42,
                                        color: SuhamaColors.onMedia,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _hasNextEpisode
                          ? Padding(
                              padding: const EdgeInsets.only(left: 24),
                              child: IconButton(
                                tooltip: 'Next episode',
                                iconSize: 34,
                                color: SuhamaColors.onMedia,
                                onPressed: () =>
                                    _switchEpisode(_episodeIndex + 1),
                                icon: const Icon(Icons.skip_next_rounded),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.isAnime)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: FilledButton.tonalIcon(
                            onPressed: _skipIntroOr85Seconds,
                            style: FilledButton.styleFrom(
                              backgroundColor: SuhamaColors.scrim.withValues(
                                alpha: 0.72,
                              ),
                              foregroundColor: SuhamaColors.onMedia,
                            ),
                            icon: const Icon(
                              Icons.fast_forward_rounded,
                              size: 18,
                            ),
                            label: Text(
                              _isInsideIntro ? 'Skip intro' : '+85 s',
                            ),
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        Text(
                          _formatDuration(
                            Duration(milliseconds: currentMs.round()),
                          ),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: SuhamaColors.onMedia,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                        Expanded(
                          child: SliderTheme(
                            data: SuhamaPlayerColors.sliderTheme,
                            child: Slider(
                              value: maxMs > 0 ? currentMs.clamp(0, maxMs) : 0,
                              secondaryTrackValue: maxMs > 0
                                  ? bufferFraction * maxMs
                                  : 0,
                              min: 0,
                              max: maxMs > 0 ? maxMs : 1,
                              onChangeStart: (value) {
                                _hideTimer?.cancel();
                                setState(() {
                                  _isSeeking = true;
                                  _seekDraftMs = value;
                                });
                              },
                              onChanged: (value) {
                                setState(() => _seekDraftMs = value);
                              },
                              onChangeEnd: (value) async {
                                final Duration target = Duration(
                                  milliseconds: value.round(),
                                );
                                await _player.seek(target);
                                if (!mounted) return;
                                _pendingResumePosition = null;
                                setState(() {
                                  _isSeeking = false;
                                  _position = target;
                                });
                                _emitProgress();
                                _emitMprisSeeked(target);
                                _scheduleAutoHide();
                              },
                            ),
                          ),
                        ),
                        Text(
                          _formatDuration(_duration),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: SuhamaColors.onMedia.withValues(
                                  alpha: 0.70,
                                ),
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                        if (suhamaIsDesktop(context)) ...[
                          const SizedBox(width: SuhamaSpacing.xs),
                          IconButton(
                            tooltip: _desktopFullscreen
                                ? 'Exit fullscreen'
                                : 'Enter fullscreen',
                            iconSize: SuhamaSizes.icon,
                            color: SuhamaColors.onMedia,
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              _desktopFullscreen
                                  ? Icons.fullscreen_exit_rounded
                                  : Icons.fullscreen_rounded,
                            ),
                            onPressed: _toggleFullscreen,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActivePanel(PlayerSettings settings) {
    void close() {
      setState(() => _activePanel = _ActivePanel.none);
      _scheduleAutoHide();
    }

    return switch (_activePanel) {
      _ActivePanel.source => PlayerSourcePanel(
        sources: _sources,
        activeIndex: _sourceIndex,
        onSelectSource: (index) async {
          final Duration resumeAt = _position;
          setState(() => _activePanel = _ActivePanel.none);
          await _openSource(index, startAt: resumeAt);
          _emitProgress();
        },
        onClose: close,
      ),
      _ActivePanel.subtitles => PlayerSubtitlePanel(
        embeddedTracks: _tracks.subtitle,
        activeTrack: _track.subtitle,
        externalSubtitles: _availableExternalSubtitles,
        settings: settings,
        onSelectTrack: (track) async {
          await _player.setSubtitleTrack(track);
        },
        onSelectExternal: (sub) async {
          await _player.setSubtitleTrack(
            SubtitleTrack.uri(
              sub.url,
              title: sub.label,
              language: sub.language,
            ),
          );
        },
        onImportFile: _importSubtitleFile,
        onScaleChanged: (value) {
          ref.read(playerSettingsProvider.notifier).setSubtitleScale(value);
        },
        onBottomOffsetChanged: (value) {
          ref
              .read(playerSettingsProvider.notifier)
              .setSubtitleBottomOffset(value);
        },
        onColorChanged: (value) {
          ref.read(playerSettingsProvider.notifier).setSubtitleColor(value);
        },
        onClose: close,
      ),
      _ActivePanel.audio => PlayerAudioPanel(
        tracks: _tracks.audio,
        activeTrack: _track.audio,
        onSelectTrack: (track) async {
          await _player.setAudioTrack(track);
        },
        onClose: close,
      ),
      _ActivePanel.settings => PlayerSettingsPanel(
        settings: settings,
        onFitModeChanged: (mode) {
          ref.read(playerSettingsProvider.notifier).setFitMode(mode);
        },
        onSpeedChanged: (speed) async {
          await _player.setRate(speed);
          await ref
              .read(playerSettingsProvider.notifier)
              .setPlaybackSpeed(speed);
        },
        onAnime4kChanged: (preset) async {
          await ref.read(playerSettingsProvider.notifier).setAnime4k(preset);
        },
        onDoubleTapSeekChanged: (seconds) {
          ref
              .read(playerSettingsProvider.notifier)
              .setDoubleTapSeekSeconds(seconds);
        },
        onVolumeBrightnessGesturesChanged: (enabled) {
          if (!enabled && (_gestureKind != null || _showGestureHud)) {
            _gestureHudTimer?.cancel();
            setState(() {
              _gestureKind = null;
              _showGestureHud = false;
            });
          }
          ref
              .read(playerSettingsProvider.notifier)
              .setVolumeBrightnessGestures(enabled);
        },
        onIgnoreCursorMovementChanged: (enabled) {
          ref
              .read(playerSettingsProvider.notifier)
              .setIgnoreCursorMovement(enabled);
        },
        onKeepCursorVisibleChanged: (enabled) {
          ref
              .read(playerSettingsProvider.notifier)
              .setKeepCursorVisible(enabled);
        },
        onAniSkipAutoSkipChanged: (enabled) async {
          await ref
              .read(playerSettingsProvider.notifier)
              .setAniSkipAutoSkip(enabled);
          if (!mounted) {
            return;
          }
          if (!enabled) {
            _aniSkipToken += 1;
            setState(() {
              _introInterval = null;
              _fetchedAniSkipEpisodeIndex = null;
            });
            return;
          }
          if (_duration > Duration.zero) {
            _maybeFetchAniSkip(_duration);
          }
        },
        onAniSkipOncePerSessionChanged: (enabled) {
          ref
              .read(playerSettingsProvider.notifier)
              .setAniSkipOncePerSession(enabled);
        },
        onClose: close,
      ),
      _ActivePanel.none => const SizedBox.shrink(),
    };
  }
}

class _SkippedIntroPill extends StatelessWidget {
  const _SkippedIntroPill();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 64),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: SuhamaColors.canvas.withValues(alpha: 0.72),
              borderRadius: SuhamaRadii.pill,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.fast_forward_rounded,
                  color: SuhamaColors.onMedia,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  'Skipped intro',
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: SuhamaColors.onMedia),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SeekFeedbackPill extends StatelessWidget {
  const _SeekFeedbackPill({required this.seconds, required this.isRight});

  final int seconds;
  final bool isRight;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: isRight ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 56),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: SuhamaColors.canvas.withValues(alpha: 0.65),
            borderRadius: SuhamaRadii.pill,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: SuhamaMotion.label,
                switchInCurve: SuhamaMotion.enter,
                switchOutCurve: SuhamaMotion.exit,
                transitionBuilder: _fadeScaleTransition,
                child: Icon(
                  isRight
                      ? Icons.fast_forward_rounded
                      : Icons.fast_rewind_rounded,
                  key: ValueKey<bool>(isRight),
                  color: SuhamaColors.onMedia,
                  size: 22,
                ),
              ),
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: SuhamaMotion.label,
                switchInCurve: SuhamaMotion.enter,
                switchOutCurve: SuhamaMotion.exit,
                transitionBuilder: (Widget child, Animation<double> animation) {
                  final Animation<Offset> slide = Tween<Offset>(
                    begin: const Offset(0, 0.35),
                    end: Offset.zero,
                  ).animate(animation);
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(position: slide, child: child),
                  );
                },
                child: Text(
                  isRight ? '+$seconds s' : '-$seconds s',
                  key: ValueKey<String>('$seconds-$isRight'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: SuhamaColors.onMedia,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpeedBoostPill extends StatelessWidget {
  const _SpeedBoostPill({required this.isRight});

  final bool isRight;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: isRight ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 56),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: SuhamaColors.canvas.withValues(alpha: 0.65),
            borderRadius: SuhamaRadii.pill,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.fast_forward_rounded,
                color: SuhamaColors.onMedia,
                size: 22,
              ),
              const SizedBox(width: 8),
              Text(
                '2× speed',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: SuhamaColors.onMedia,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VerticalGestureHud extends StatelessWidget {
  const _VerticalGestureHud({required this.kind, required this.value});

  final _VerticalGestureKind kind;
  final double value;

  @override
  Widget build(BuildContext context) {
    final bool isBrightness = kind == _VerticalGestureKind.brightness;
    final IconData icon = isBrightness
        ? Icons.brightness_6_rounded
        : (value <= 0.01 ? Icons.volume_off_rounded : Icons.volume_up_rounded);
    final int percent = (value * 100).round();

    return Align(
      alignment: isBrightness ? Alignment.centerLeft : Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 42),
        child: Container(
          width: 58,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          decoration: BoxDecoration(
            color: SuhamaColors.canvas.withValues(alpha: 0.68),
            borderRadius: SuhamaRadii.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: SuhamaColors.onMedia, size: 22),
              const SizedBox(height: 10),
              SizedBox(
                height: 112,
                width: 6,
                child: ClipRRect(
                  borderRadius: SuhamaRadii.pill,
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      Container(
                        color: SuhamaColors.onMedia.withValues(alpha: 0.24),
                      ),
                      FractionallySizedBox(
                        heightFactor: value.clamp(0.0, 1.0),
                        child: Container(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '$percent%',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: SuhamaColors.onMedia,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlayerErrorOverlay extends StatelessWidget {
  const _PlayerErrorOverlay({
    super.key,
    required this.message,
    required this.onRetry,
    required this.onPickSource,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onPickSource;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: SuhamaColors.canvas.withValues(alpha: 0.72),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: SuhamaColors.onMedia,
              size: 42,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: SuhamaColors.onMedia),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 12,
              children: [
                OutlinedButton(
                  onPressed: onPickSource,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: SuhamaColors.onMedia,
                    side: BorderSide(
                      color: SuhamaColors.onMedia.withValues(alpha: 0.38),
                    ),
                  ),
                  child: const Text('Source'),
                ),
                FilledButton(
                  onPressed: onRetry,
                  style: FilledButton.styleFrom(
                    backgroundColor: SuhamaColors.onMedia,
                    foregroundColor: SuhamaColors.canvas,
                  ),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
