import 'package:material_ui/material_ui.dart';
import 'package:path_drawing/path_drawing.dart';

import '../theme/suhama_tokens.dart';
import 'suhama_toast.dart';

class SuhamaLogo extends StatelessWidget {
  const SuhamaLogo({super.key, required this.size, this.onTap});

  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget glyph = SizedBox.square(
      dimension: size,
      child: const CustomPaint(
        painter: _SuhamaLogoPainter(color: SuhamaLogoColors.foreground),
      ),
    );
    return Material(
      color: SuhamaLogoColors.background,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? glyph
          : InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: glyph,
            ),
    );
  }
}

class SuhamaLogoPill extends StatefulWidget {
  const SuhamaLogoPill({
    super.key,
    this.width = SuhamaSizes.headerLogoWidth,
    this.height = SuhamaSizes.headerLogoHeight,
  });

  final double width;
  final double height;

  @override
  State<SuhamaLogoPill> createState() => _SuhamaLogoPillState();
}

class _SuhamaLogoPillState extends State<SuhamaLogoPill>
    with SingleTickerProviderStateMixin {
  static const List<String> _tapMessages = [
    "Hmph, I didn't blush because you tapped me (¬_¬)",
    "Don't get the wrong idea, I wasn't happy to see you (￣^￣)",
    "It's not like I missed you or anything (｀へ´)",
    "You've got some nerve tapping me so casually (・`ω´・)",
    "I only let you tap me 'cause I had no choice (⁄ ⁄•⁄ω⁄•⁄ ⁄)",
  ];

  late final AnimationController _blushController;
  late final Animation<double> _blush;
  OverlayEntry? _toastEntry;
  int _messageIndex = 0;

  @override
  void initState() {
    super.initState();
    _blushController = AnimationController(
      vsync: this,
      duration: SuhamaMotion.blush,
    );
    _blush = TweenSequence<double>([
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
    ]).animate(_blushController);
  }

  @override
  void dispose() {
    _removeToast();
    _blushController.dispose();
    super.dispose();
  }

  void _removeToast() {
    final OverlayEntry? entry = _toastEntry;
    if (entry == null) {
      return;
    }
    _toastEntry = null;
    entry.remove();
    entry.dispose();
  }

  void _blushOnTap() {
    _blushController.forward(from: 0);
    final String message = _tapMessages[_messageIndex % _tapMessages.length];
    _messageIndex += 1;
    _removeToast();
    late final OverlayEntry entry;
    entry = SuhamaToast.show(
      context,
      message,
      onDismissed: () {
        if (identical(_toastEntry, entry)) {
          _toastEntry = null;
        }
      },
    );
    _toastEntry = entry;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: SuhamaRadii.pill,
        splashFactory: NoSplash.splashFactory,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        focusColor: Colors.transparent,
        onTap: _blushOnTap,
        child: AnimatedBuilder(
          animation: _blush,
          builder: (BuildContext context, Widget? child) {
            return SizedBox(
              width: widget.width,
              height: widget.height,
              child: CustomPaint(
                painter: _SuhamaLogoPainter(
                  color: scheme.onSurface,
                  blush: _blush.value,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SuhamaLogoPainter extends CustomPainter {
  const _SuhamaLogoPainter({required this.color, this.blush = 0});

  final Color color;
  final double blush;

  static const String _leftPath =
      'M37.35 65.84 34.76 63.68Q35.66 62.7 36.29 61.65Q36.91 60.59 37.3 59.29Q37.69 57.98 37.86 56.24Q38.04 54.5 38.04 52.16V42.52H41.24V53.49Q41.24 56.41 40.82 58.66Q40.39 60.92 39.54 62.67Q38.69 64.41 37.35 65.84ZM31.86 65.66 29.13 64Q30 62.28 30.79 60.18Q31.58 58.09 32.13 55.99L34.94 57.09Q34.59 58.58 34.1 60.11Q33.6 61.64 33.03 63.06Q32.46 64.48 31.86 65.66ZM33.29 54.37Q32.29 53.37 31.15 52.37Q30.01 51.36 28.75 50.35L30.69 48.12Q31.96 49.09 33.11 50.08Q34.27 51.07 35.27 52.06ZM36.43 57.25 33.93 56.62Q34.48 54.54 34.88 52.41Q35.27 50.29 35.52 48.13L37.99 48.49Q37.77 50.88 37.37 53.08Q36.98 55.28 36.43 57.25ZM33.64 47.97Q32.74 47.06 31.69 46.14Q30.63 45.22 29.49 44.3L31.44 42.16Q32.59 43.05 33.65 43.96Q34.71 44.87 35.61 45.75ZM42.56 56.76Q42.31 55.61 41.96 54.21Q41.61 52.81 41.22 51.41Q40.83 50.01 40.46 48.88L42.7 48.04Q43.07 49.17 43.46 50.57Q43.85 51.97 44.2 53.37Q44.55 54.77 44.8 55.92ZM44.01 64.07V43.24H47.2V64.07ZM48.51 56.76Q48.26 55.61 47.91 54.21Q47.56 52.81 47.17 51.41Q46.78 50.01 46.41 48.88L48.65 48.04Q49.02 49.17 49.41 50.57Q49.8 51.97 50.15 53.37Q50.5 54.77 50.75 55.92ZM49.97 65.58V42.52H53.25V65.58Z';
  static const String _rightPath =
      'M61.54 59.38V56.49H63.39V43.9H66.82V48.07H78.52V50.86H75.94V56.49H72.59V50.86H66.82V56.49H79.25V59.38ZM58.09 65.39 55.4 63.67Q56.42 61.99 57.31 59.9Q58.2 57.82 58.83 55.69L61.66 57.09Q61.27 58.54 60.71 60.03Q60.14 61.52 59.47 62.9Q58.81 64.27 58.09 65.39ZM62.11 65.73 60.72 62.9Q62.8 62 64.61 60.9Q66.41 59.81 67.74 58.69L69.36 61.3Q67.9 62.59 65.98 63.75Q64.07 64.92 62.11 65.73ZM59.7 54.43Q58.6 53.39 57.37 52.37Q56.14 51.35 54.75 50.35L56.67 48.03Q58.07 49 59.31 50.02Q60.55 51.03 61.63 52.07ZM77.49 65.91Q76.16 64.75 74.45 63.61Q72.75 62.46 70.9 61.49L72.47 58.81Q74.54 59.84 76.24 60.97Q77.94 62.1 79.21 63.21ZM60.34 48.27Q59.36 47.36 58.24 46.44Q57.12 45.52 55.87 44.62L57.81 42.32Q59.05 43.19 60.17 44.11Q61.3 45.03 62.28 45.93ZM63.39 46.77V43.9Q65.38 43.9 67.36 43.76Q69.34 43.62 71.13 43.37Q72.93 43.13 74.42 42.8Q75.91 42.47 76.93 42.09L77.87 45.06Q76.92 45.39 75.36 45.71Q73.79 46.02 71.85 46.25Q69.91 46.49 67.74 46.63Q65.58 46.77 63.39 46.77Z';

  static final Path _left = parseSvgPathData(_leftPath);
  static final Path _right = parseSvgPathData(_rightPath);

  @override
  void paint(Canvas canvas, Size size) {
    final double scale = size.width / 72;
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-54, -54);
    canvas.drawPath(_left, paint);
    canvas.drawPath(_right, paint);
    if (blush > 0) {
      final double intensity = blush.clamp(0.0, 1.0).toDouble();
      final Paint halo = Paint()
        ..color = SuhamaLogoColors.blush.withValues(alpha: 0.62 * intensity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.8);
      final Paint core = Paint()
        ..color = SuhamaLogoColors.blush.withValues(alpha: 0.92 * intensity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0);
      for (final double centerX in const [41.5, 67.5]) {
        canvas.drawOval(
          Rect.fromCenter(center: Offset(centerX, 61.8), width: 24, height: 11),
          halo,
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(centerX, 61.8),
            width: 17,
            height: 6.8,
          ),
          core,
        );
      }
      final Paint slash = Paint()
        ..color = SuhamaLogoColors.blush.withValues(alpha: intensity)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      for (final double centerX in const [41.5, 67.5]) {
        for (final double offset in const [-4.2, 0.0, 4.2]) {
          final double startX = centerX + offset - 1.0;
          canvas.drawLine(
            Offset(startX, 63.7),
            Offset(startX + 2.0, 59.9),
            slash,
          );
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SuhamaLogoPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.blush != blush;
}
