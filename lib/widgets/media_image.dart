import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../core/network.dart';
import '../theme/suhama_tokens.dart';

class MediaImage extends StatelessWidget {
  const MediaImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.memCacheWidth,
    this.width,
    this.height,
    this.borderRadius,
  });

  final String? url;
  final BoxFit fit;
  final int? memCacheWidth;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String? cleanUrl = url?.trim();
    final int? safeCacheWidth = memCacheWidth?.clamp(64, 2400);

    Widget content;
    if (cleanUrl == null || cleanUrl.isEmpty) {
      content = _Placeholder(
        color: scheme.surfaceContainerHighest,
        iconColor: scheme.onSurfaceVariant.withValues(alpha: 0.45),
        icon: Icons.image_outlined,
        width: width,
        height: height,
      );
    } else {
      content = CachedNetworkImage(
        imageUrl: cleanUrl,
        httpHeaders: {'User-Agent': activeNetworkSettings.resolvedUserAgent},
        fit: fit,
        width: width,
        height: height,
        memCacheWidth: safeCacheWidth,
        fadeInDuration: SuhamaMotion.medium,
        fadeOutDuration: SuhamaMotion.fast,
        fadeInCurve: SuhamaMotion.enter,
        placeholder: (context, _) => _Placeholder(
          color: scheme.surfaceContainerHighest,
          iconColor: scheme.onSurfaceVariant.withValues(alpha: 0.25),
          icon: Icons.image_outlined,
          width: width,
          height: height,
        ),
        errorWidget: (context, _, _) => _Placeholder(
          color: scheme.surfaceContainerHighest,
          iconColor: scheme.onSurfaceVariant.withValues(alpha: 0.5),
          icon: Icons.broken_image_outlined,
          width: width,
          height: height,
        ),
      );
    }

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: content);
    }
    return content;
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({
    required this.color,
    required this.iconColor,
    required this.icon,
    this.width,
    this.height,
  });

  final Color color;
  final Color iconColor;
  final IconData icon;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      color: color,
      alignment: Alignment.center,
      child: Icon(icon, color: iconColor, size: 26),
    );
  }
}
