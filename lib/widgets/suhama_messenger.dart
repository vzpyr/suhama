import 'package:material_ui/material_ui.dart';

import '../theme/suhama_tokens.dart';

class SuhamaScaffoldMessenger extends ScaffoldMessenger {
  const SuhamaScaffoldMessenger({super.key, required super.child});

  @override
  SuhamaScaffoldMessengerState createState() => SuhamaScaffoldMessengerState();
}

class SuhamaScaffoldMessengerState extends ScaffoldMessengerState {
  @override
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBar(
    SnackBar snackBar, {
    AnimationStyle? snackBarAnimationStyle,
  }) {
    final Duration duration = snackBar.duration;
    return super.showSnackBar(
      SnackBar(
        key: snackBar.key,
        content: SuhamaSnackBarContent(
          duration: duration,
          child: snackBar.content,
        ),
        duration: duration,
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        margin: const EdgeInsets.fromLTRB(
          SuhamaSpacing.lg,
          0,
          SuhamaSpacing.lg,
          SuhamaSpacing.lg,
        ),
        dismissDirection: snackBar.dismissDirection,
        hitTestBehavior: snackBar.hitTestBehavior,
      ),
      snackBarAnimationStyle: AnimationStyle.noAnimation,
    );
  }
}

class SuhamaSnackBarContent extends StatefulWidget {
  const SuhamaSnackBarContent({
    super.key,
    required this.child,
    required this.duration,
  });

  final Widget child;
  final Duration duration;

  @override
  State<SuhamaSnackBarContent> createState() => _SuhamaSnackBarContentState();
}

class _SuhamaSnackBarContentState extends State<SuhamaSnackBarContent>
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
    return FadeTransition(
      opacity: _opacity,
      child: AnimatedBuilder(
        animation: _opacity,
        child: Material(
          color: scheme.inverseSurface,
          elevation: 3,
          shape: const RoundedRectangleBorder(borderRadius: SuhamaRadii.lg),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: SuhamaSpacing.lg,
              vertical: SuhamaSpacing.md,
            ),
            child: DefaultTextStyle(
              style: theme.textTheme.bodyMedium!.copyWith(
                color: scheme.onInverseSurface,
              ),
              child: widget.child,
            ),
          ),
        ),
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
    );
  }
}
