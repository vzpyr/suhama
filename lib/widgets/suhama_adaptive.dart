import 'package:material_ui/material_ui.dart';

import '../theme/suhama_tokens.dart';

bool suhamaIsWide(BuildContext context) {
  return MediaQuery.sizeOf(context).width >= SuhamaBreakpoints.wide;
}

class SuhamaAdaptiveContent extends StatelessWidget {
  const SuhamaAdaptiveContent({
    super.key,
    required this.child,
    this.maxWidth = SuhamaSizes.goodContentMaxWidth,
    this.expand = true,
  });

  final Widget child;
  final double maxWidth;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: expand
            ? SizedBox(
                width: double.infinity,
                height: double.infinity,
                child: child,
              )
            : child,
      ),
    );
  }
}
