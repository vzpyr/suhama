import 'package:material_ui/material_ui.dart';
import 'package:path_drawing/path_drawing.dart';

import '../theme/suhama_tokens.dart';

class AniListIcon extends StatelessWidget {
  const AniListIcon({super.key, this.size = SuhamaSizes.icon, this.color});

  final double size;
  final Color? color;

  static final Path _path = parseSvgPathData(
    'M24 17.53v2.421c0 .71-.391 1.101-1.1 1.101h-5l-.057-.165L11.84 3.736c.106-.502.46-.788 1.053-.788h2.422c.71 0 1.1.391 1.1 1.1v12.38H22.9c.71 0 1.1.392 1.1 1.101zM11.034 2.947l6.337 18.104h-4.918l-1.052-3.131H6.019l-1.077 3.131H0L6.361 2.948h4.673zm-.66 10.96-1.69-5.014-1.541 5.015h3.23z',
  );

  @override
  Widget build(BuildContext context) {
    final IconThemeData theme = IconTheme.of(context);
    return _SvgPathIcon(
      path: _path,
      viewBoxSize: 24,
      size: size,
      color: color ?? theme.color ?? Theme.of(context).colorScheme.onSurface,
    );
  }
}

class SimklIcon extends StatelessWidget {
  const SimklIcon({super.key, this.size = SuhamaSizes.icon, this.color});

  final double size;
  final Color? color;

  static final Path _path = parseSvgPathData(
    'M3.84 0A3.832 3.832 0 0 0 0 3.84v16.32A3.832 3.832 0 0 0 3.84 24h16.32A3.832 3.832 0 0 0 24 20.16V3.84A3.832 3.832 0 0 0 20.16 0zm8.567 4.11c2.074 0 3.538.061 4.393.186 1.127.168 1.94.46 2.438.877.672.578 1.009 1.613 1.009 3.104 0 .161-.004.417-.01.768h-4.234c-.014-.358-.039-.607-.074-.746-.098-.41-.42-.64-.966-.692-.484-.043-1.66-.066-3.53-.066-1.85 0-2.946.056-3.289.165-.385.133-.578.474-.578 1.024 0 .528.203.851.61.969.343.095 1.887.187 4.633.275 2.487.073 4.073.165 4.76.275.693.11 1.244.275 1.654.495.41.22.737.532.983.936.37.595.557 1.552.557 2.873 0 1.475-.182 2.557-.546 3.247-.364.683-.96 1.149-1.785 1.398-.812.25-3.05.374-6.71.374-2.226 0-3.832-.062-4.82-.187-1.204-.147-2.068-.434-2.593-.86-.567-.456-.903-1.1-1.008-1.93a10.522 10.522 0 0 1-.085-1.434v-.789H7.44c-.007.74.136 1.216.43 1.428.154.102.33.167.525.203.196.037.54.063 1.03.077a166.2 166.2 0 0 0 2.405.022c1.862-.007 2.94-.018 3.234-.033.553-.044.917-.12 1.092-.23.245-.161.368-.52.368-1.077 0-.38-.078-.648-.231-.802-.211-.212-.712-.325-1.503-.34-.547 0-1.688-.044-3.425-.132-1.794-.088-2.956-.14-3.488-.154-1.387-.044-2.364-.212-2.932-.505-.728-.373-1.205-1.01-1.429-1.91-.126-.498-.189-1.15-.189-1.956 0-1.698.309-2.895.925-3.59.462-.527 1.163-.875 2.102-1.044.848-.146 2.865-.22 6.053-.22z',
  );

  @override
  Widget build(BuildContext context) {
    final IconThemeData theme = IconTheme.of(context);
    return _SvgPathIcon(
      path: _path,
      viewBoxSize: 24,
      size: size,
      color: color ?? theme.color ?? Theme.of(context).colorScheme.onSurface,
    );
  }
}

class HardcoverIcon extends StatelessWidget {
  const HardcoverIcon({super.key, this.size = SuhamaSizes.icon, this.color});

  final double size;
  final Color? color;

  static final Path _path = parseSvgPathData(
    'M12.8889 32.5982C12.666 31.7661 13.1598 30.9108 13.9919 30.6879L30.2971 26.3189C31.1292 26.096 31.9845 26.5898 32.2075 27.4219L32.8739 29.9089C33.1711 31.0183 32.5127 32.1587 31.4033 32.456L18.1113 36.0176C15.8924 36.6121 13.6116 35.2953 13.0171 33.0764L12.8889 32.5982ZM7.62314 12.946C7.05137 10.8121 8.3177 8.61876 10.4516 8.04699L16.8851 32.0571L13.0214 33.0924L7.62314 12.946ZM26.4446 5.91475C26.1474 4.80529 25.007 4.14688 23.8975 4.44416L10.5286 8.02636C9.41911 8.32364 8.7607 9.46403 9.05798 10.5735L14.9532 32.5748L22.6461 30.5135C23.1986 30.3654 23.5265 29.7975 23.3785 29.245C23.2304 28.6925 23.5583 28.1245 24.1108 27.9765L29.7949 26.4535C30.9043 26.1562 31.5628 25.0158 31.2655 23.9063L26.4446 5.91475ZM14.9532 32.5748C14.6571 31.4697 15.3129 30.3339 16.4179 30.0378L29.8719 26.4328L30.9441 30.4345L17.4902 34.0395C16.3851 34.3356 15.2494 33.6798 14.9532 32.5748Z',
  );

  @override
  Widget build(BuildContext context) {
    final IconThemeData theme = IconTheme.of(context);
    return _SvgPathIcon(
      path: _path,
      viewBoxSize: 40,
      size: size,
      color: color ?? theme.color ?? Theme.of(context).colorScheme.onSurface,
    );
  }
}

class YamtrackIcon extends StatelessWidget {
  const YamtrackIcon({super.key, this.size = SuhamaSizes.icon, this.color});

  final double size;
  final Color? color;

  static final Path _path = parseSvgPathData(
    'm232.5.6c-1.6.2-6.8.9-11.5 1.5-24.8 3.2-53.5 12-76.8 23.4-27.7 13.5-47.5 27.7-69.3 49.4-40.9 41-66 91.6-73.4 148.4-2 15.5-2 47.4 0 63.7 7.2 57.9 32 108.7 73.4 150 32.1 32.1 69.3 54 111.6 65.8 26 7.3 46.8 9.7 77 8.9 38.1-1 69.5-8.5 103-24.6 43.9-21.2 81.1-54.4 107-95.6 19.2-30.5 32.9-69.5 37.1-106.1 2-16.7 1.4-50-1.1-66.4-8.3-54.7-33.2-104.6-71.5-143.1-6.9-6.9-16-15.3-20.3-18.8-28.1-22.6-64.4-40.9-98.7-49.6-21-5.4-32-6.7-58.5-7-13.7-.2-26.3-.1-28 .1m171.8 117.8c8.7 4.2 11.9 12.6 7.9 20.6-1.9 3.9-2.2 3.9-11.6 2-11-2.2-31.4 1.3-47.2 8-51.4 22-98.4 79.8-121.3 149.1-7.1 21.6-9.4 33.7-11 58-1.4 20.6-2.6 21.9-20.9 21.9-7.5 0-10.4.5-15.4 2.5-3.4 1.4-6.2 2.5-6.3 2.5s-1-1.8-2-3.9l-1.7-4 4.2-6.3c11.6-17.4 21.4-45.2 27.1-77.3 3-17 3.8-48.7 1.5-64.3-5-34.2-19.3-58.7-38.6-66.4-4.5-1.9-7.5-2.3-17-2.3-11 0-11.8.1-18.1 3.3-7.2 3.5-18 13.8-23.4 22.4-1.7 2.7-3.2 4.8-3.5 4.8s-2.4-1.8-4.5-4c-3.9-4-4-4.3-3.9-10.9 0-5.7.6-8 3.3-13.6 6.2-12.5 19.9-23.4 35-27.7 8.9-2.6 26.2-2.7 35.1-.4 32.8 8.8 55.4 45.1 62 99.6.6 5.2 1.3 9.6 1.5 9.8s2-2.8 3.9-6.7c4.6-9 9.1-16.2 17.9-28.1 30.7-41.7 69.9-74.7 102.6-86.4 17.1-6.1 34.6-7 44.4-2.2',
  );

  @override
  Widget build(BuildContext context) {
    final IconThemeData theme = IconTheme.of(context);
    return _SvgPathIcon(
      path: _path,
      viewBoxSize: 512,
      size: size,
      color: color ?? theme.color ?? Theme.of(context).colorScheme.onSurface,
    );
  }
}

class DiscordIcon extends StatelessWidget {
  const DiscordIcon({super.key, this.size = SuhamaSizes.icon, this.color});

  final double size;
  final Color? color;

  static final Path _path = parseSvgPathData(
    'M20.317 4.37a19.791 19.791 0 0 0-4.885-1.515.074.074 0 0 0-.079.037c-.21.375-.444.864-.608 1.25a18.27 18.27 0 0 0-5.487 0 12.64 12.64 0 0 0-.617-1.25.077.077 0 0 0-.079-.037A19.736 19.736 0 0 0 3.677 4.37a.07.07 0 0 0-.032.027C.533 9.046-.32 13.58.099 18.057a.082.082 0 0 0 .031.057 19.9 19.9 0 0 0 5.993 3.03.078.078 0 0 0 .084-.028 14.09 14.09 0 0 0 1.226-1.994.076.076 0 0 0-.041-.106 13.107 13.107 0 0 1-1.872-.892.077.077 0 0 1-.008-.128 10.2 10.2 0 0 0 .372-.292.074.074 0 0 1 .077-.01c3.928 1.793 8.18 1.793 12.062 0a.074.074 0 0 1 .078.01c.12.098.246.198.373.292a.077.077 0 0 1-.006.127 12.299 12.299 0 0 1-1.873.892.077.077 0 0 0-.041.107c.36.698.772 1.362 1.225 1.993a.076.076 0 0 0 .084.028 19.839 19.839 0 0 0 6.002-3.03.077.077 0 0 0 .032-.054c.5-5.177-.838-9.674-3.549-13.66a.061.061 0 0 0-.031-.028zM8.02 15.33c-1.183 0-2.157-1.085-2.157-2.419 0-1.333.956-2.419 2.157-2.419 1.21 0 2.176 1.096 2.157 2.42 0 1.333-.956 2.418-2.157 2.418zm7.975 0c-1.183 0-2.157-1.085-2.157-2.419 0-1.333.955-2.419 2.157-2.419 1.21 0 2.176 1.096 2.157 2.42 0 1.333-.946 2.418-2.157 2.418z',
  );

  @override
  Widget build(BuildContext context) {
    final IconThemeData theme = IconTheme.of(context);
    return _SvgPathIcon(
      path: _path,
      viewBoxSize: 24,
      size: size,
      color: color ?? theme.color ?? Theme.of(context).colorScheme.onSurface,
    );
  }
}

class _SvgPathIcon extends StatelessWidget {
  const _SvgPathIcon({
    required this.path,
    required this.viewBoxSize,
    required this.size,
    required this.color,
  });

  final Path path;
  final double viewBoxSize;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _SvgPathPainter(
          path: path,
          viewBoxSize: viewBoxSize,
          color: color,
        ),
      ),
    );
  }
}

class _SvgPathPainter extends CustomPainter {
  const _SvgPathPainter({
    required this.path,
    required this.viewBoxSize,
    required this.color,
  });

  final Path path;
  final double viewBoxSize;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double scaleX = size.width / viewBoxSize;
    final double scaleY = size.height / viewBoxSize;
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.save();
    canvas.scale(scaleX, scaleY);
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SvgPathPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.path != path ||
      oldDelegate.viewBoxSize != viewBoxSize;
}
