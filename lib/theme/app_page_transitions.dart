import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class ExpressivePredictiveBackPageTransitionsBuilder
    extends PageTransitionsBuilder {
  const ExpressivePredictiveBackPageTransitionsBuilder({this.fallbackColor});

  final Color? fallbackColor;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 450);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _ExpressiveBackGestureDetector(
      route: route,
      builder:
          (
            BuildContext context,
            _PredictiveBackPhase phase,
            PredictiveBackEvent? startBackEvent,
            PredictiveBackEvent? currentBackEvent,
          ) {
            if (route.popGestureInProgress) {
              return _ExpressivePredictiveBackTransition(
                animation: animation,
                phase: phase,
                startBackEvent: startBackEvent,
                currentBackEvent: currentBackEvent,
                child: child,
              );
            }
            return FadeForwardsPageTransitionsBuilder(
              allowSnapshotting: false,
              backgroundColor: fallbackColor,
            ).buildTransitions(
              route,
              context,
              animation,
              secondaryAnimation,
              child,
            );
          },
    );
  }
}

enum _PredictiveBackPhase { idle, start, update, commit, cancel }

typedef _ExpressiveBackGestureWidgetBuilder = Widget Function(
  BuildContext context,
  _PredictiveBackPhase phase,
  PredictiveBackEvent? startBackEvent,
  PredictiveBackEvent? currentBackEvent,
);

double _boostBackProgress(double raw) {
  final double clamped = raw.clamp(0.0, 1.0).toDouble();
  if (clamped == 0.0 || clamped == 1.0) {
    return clamped;
  }
  return math.pow(clamped, 0.55).toDouble();
}

class _ExpressiveBackGestureDetector extends StatefulWidget {
  const _ExpressiveBackGestureDetector({
    required this.route,
    required this.builder,
  });

  final PageRoute<dynamic> route;
  final _ExpressiveBackGestureWidgetBuilder builder;

  @override
  State<_ExpressiveBackGestureDetector> createState() =>
      _ExpressiveBackGestureDetectorState();
}

class _ExpressiveBackGestureDetectorState
    extends State<_ExpressiveBackGestureDetector>
    with WidgetsBindingObserver {
  _PredictiveBackPhase _phase = _PredictiveBackPhase.idle;
  PredictiveBackEvent? _startBackEvent;
  PredictiveBackEvent? _currentBackEvent;

  bool get _isEnabled =>
      widget.route.isCurrent && widget.route.popGestureEnabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    _phase = _PredictiveBackPhase.start;
    final bool gestureInProgress = !backEvent.isButtonEvent && _isEnabled;
    if (!gestureInProgress) {
      return false;
    }
    widget.route.handleStartBackGesture(
      progress: 1 - _boostBackProgress(backEvent.progress),
    );
    _startBackEvent = backEvent;
    _currentBackEvent = backEvent;
    if (mounted) {
      setState(() {});
    }
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    _phase = _PredictiveBackPhase.update;
    widget.route.handleUpdateBackGestureProgress(
      progress: 1 - _boostBackProgress(backEvent.progress),
    );
    _currentBackEvent = backEvent;
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void handleCancelBackGesture() {
    _phase = _PredictiveBackPhase.cancel;
    widget.route.handleCancelBackGesture();
    _startBackEvent = null;
    _currentBackEvent = null;
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void handleCommitBackGesture() {
    _phase = _PredictiveBackPhase.commit;
    _startBackEvent = null;
    _currentBackEvent = null;
    if (mounted) {
      setState(() {});
    }
    widget.route.handleCommitBackGesture();
  }

  @override
  Widget build(BuildContext context) {
    final _PredictiveBackPhase effectivePhase =
        widget.route.popGestureInProgress ? _phase : _PredictiveBackPhase.idle;
    return widget.builder(
      context,
      effectivePhase,
      _startBackEvent,
      _currentBackEvent,
    );
  }
}

class _ExpressivePredictiveBackTransition extends StatefulWidget {
  const _ExpressivePredictiveBackTransition({
    required this.animation,
    required this.phase,
    required this.startBackEvent,
    required this.currentBackEvent,
    required this.child,
  });

  final Animation<double> animation;
  final _PredictiveBackPhase phase;
  final PredictiveBackEvent? startBackEvent;
  final PredictiveBackEvent? currentBackEvent;
  final Widget child;

  @override
  State<_ExpressivePredictiveBackTransition> createState() =>
      _ExpressivePredictiveBackTransitionState();
}

class _ExpressivePredictiveBackTransitionState
    extends State<_ExpressivePredictiveBackTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _commitController;
  SwipeEdge _swipeEdge = SwipeEdge.left;
  double _lastScale = 1;
  double _lastRadius = 0;
  Offset _lastOffset = Offset.zero;
  Offset _commitFromOffset = Offset.zero;
  double _commitFromScale = 1;
  double _commitFromRadius = 0;
  bool _commitStarted = false;

  @override
  void initState() {
    super.initState();
    _commitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
  }

  @override
  void didUpdateWidget(_ExpressivePredictiveBackTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    final SwipeEdge? edge =
        widget.currentBackEvent?.swipeEdge ??
        widget.startBackEvent?.swipeEdge ??
        oldWidget.currentBackEvent?.swipeEdge ??
        oldWidget.startBackEvent?.swipeEdge;
    if (edge != null) {
      _swipeEdge = edge;
    }
    if (widget.phase == _PredictiveBackPhase.commit &&
        oldWidget.phase != _PredictiveBackPhase.commit) {
      _commitFromOffset = _lastOffset;
      _commitFromScale = _lastScale;
      _commitFromRadius = _lastRadius;
      _commitStarted = true;
      _commitController.forward(from: 0);
    } else if (widget.phase != _PredictiveBackPhase.commit &&
        oldWidget.phase == _PredictiveBackPhase.commit) {
      _commitStarted = false;
      _commitController.reset();
    }
  }

  @override
  void dispose() {
    _commitController.dispose();
    super.dispose();
  }

  double _yShiftFor(BuildContext context) {
    final Offset? start = widget.startBackEvent?.touchOffset;
    final Offset? current = widget.currentBackEvent?.touchOffset;
    if (start == null || current == null) {
      return 0;
    }
    final double screenHeight = MediaQuery.sizeOf(context).height;
    final double maxShift = screenHeight * 0.04;
    final double raw = (current.dy - start.dy) * 0.35;
    return raw.clamp(-maxShift, maxShift).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final Size screenSize = MediaQuery.sizeOf(context);
    final double screenWidth = screenSize.width;
    final int direction = _swipeEdge == SwipeEdge.right ? -1 : 1;
    final BorderRadius? displayRadius = MediaQuery.displayCornerRadiiOf(
      context,
    );

    return AnimatedBuilder(
      animation: Listenable.merge([widget.animation, _commitController]),
      child: widget.child,
      builder: (BuildContext context, Widget? child) {
        final double progress = (1 - widget.animation.value)
            .clamp(0.0, 1.0)
            .toDouble();
        Offset offset;
        double scale;
        double radius;
        double opacity = 1;

        if (widget.phase == _PredictiveBackPhase.commit && _commitStarted) {
          final double t = Easing.emphasizedAccelerate
              .transform(_commitController.value.clamp(0.0, 1.0))
              .clamp(0.0, 1.0)
              .toDouble();
          offset = Offset.lerp(
            _commitFromOffset,
            Offset(direction * screenWidth * 0.55, 0),
            t,
          )!;
          scale = _commitFromScale - 0.04 * t;
          radius = _commitFromRadius + (28 - _commitFromRadius) * t;
          opacity = (1 - t).clamp(0.0, 1.0).toDouble();
        } else {
          final double maxX = screenWidth * 0.24;
          offset = Offset(direction * maxX * progress, _yShiftFor(context));
          scale = 1 - 0.10 * progress;
          radius = 28 * progress;
          _lastOffset = offset;
          _lastScale = scale;
          _lastRadius = radius;
        }

        return Transform.translate(
          offset: offset,
          child: Transform.scale(
            scale: scale,
            child: Opacity(
              opacity: opacity,
              child: ClipRRect(
                borderRadius: displayRadius ?? BorderRadius.circular(radius),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}
