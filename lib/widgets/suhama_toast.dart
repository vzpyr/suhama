import 'package:material_ui/material_ui.dart';

import '../theme/suhama_tokens.dart';

class SuhamaToast extends StatefulWidget {
  const SuhamaToast({
    super.key,
    required this.message,
    required this.onDismissed,
    this.duration = SuhamaMotion.blush,
  });

  final String message;
  final VoidCallback onDismissed;
  final Duration duration;

  static OverlayEntry show(
    BuildContext context,
    String message, {
    double bottomOffset = SuhamaSizes.navHeight + SuhamaSpacing.lg,
    VoidCallback? onDismissed,
  }) {
    final OverlayState overlay = Overlay.of(context, rootOverlay: true);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (BuildContext context) {
        return Positioned.fill(
          child: IgnorePointer(
            child: SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  SuhamaSpacing.lg,
                  0,
                  SuhamaSpacing.lg,
                  bottomOffset,
                ),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: SuhamaToast(
                    message: message,
                    onDismissed: () {
                      if (entry.mounted) {
                        entry.remove();
                      }
                      entry.dispose();
                      onDismissed?.call();
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(entry);
    return entry;
  }

  @override
  State<SuhamaToast> createState() => _SuhamaToastState();
}

class _SuhamaToastState extends State<SuhamaToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _opacity = TweenSequence<double>([
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: 0,
          end: 1,
        ).chain(CurveTween(curve: SuhamaMotion.enter)),
        weight: 6,
      ),
      TweenSequenceItem<double>(tween: ConstantTween<double>(1), weight: 82),
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: 1,
          end: 0,
        ).chain(CurveTween(curve: SuhamaMotion.exit)),
        weight: 12,
      ),
    ]).animate(_controller);
    _controller.addStatusListener((AnimationStatus status) {
      if (status == AnimationStatus.completed) {
        widget.onDismissed();
      }
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Widget surface = Material(
      color: scheme.inverseSurface,
      elevation: 3,
      shape: const RoundedRectangleBorder(borderRadius: SuhamaRadii.lg),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: SuhamaSpacing.lg,
          vertical: SuhamaSpacing.md,
        ),
        child: Text(
          widget.message,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onInverseSurface,
          ),
        ),
      ),
    );
    return Semantics(
      liveRegion: true,
      child: FadeTransition(
        opacity: _opacity,
        child: AnimatedBuilder(
          animation: _opacity,
          child: surface,
          builder: (BuildContext context, Widget? child) {
            return Transform.translate(
              offset: Offset(
                0,
                (1 - _opacity.value).clamp(0.0, 1.0) * SuhamaSpacing.lg,
              ),
              child: child,
            );
          },
        ),
      ),
    );
  }
}
