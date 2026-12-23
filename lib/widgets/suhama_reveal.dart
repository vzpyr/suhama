import 'package:material_ui/material_ui.dart';

import '../theme/suhama_tokens.dart';

class SuhamaReveal extends StatelessWidget {
  const SuhamaReveal({
    super.key,
    required this.child,
    this.offset = const Offset(0, 10),
  });

  final Widget child;
  final Offset offset;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: SuhamaMotion.medium,
      curve: SuhamaMotion.enter,
      builder: (BuildContext context, double value, Widget? child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(offset.dx * (1 - value), offset.dy * (1 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
