import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../services/cache_service.dart';
import '../app_glyphs.dart';

class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.memCacheWidth,
    this.fallback,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final int? memCacheWidth;

  /// Shown while loading or when the image fails; defaults to an icon.
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final Widget placeholder =
        fallback ??
        Container(
          width: width,
          height: height,
          color: colors.surfaceContainerHigh,
          alignment: Alignment.center,
          child: GlyphIcon(
            AppGlyphs.photos,
            size: 18,
            color: colors.onSurfaceVariant,
          ),
        );

    final bool remote = url.startsWith('http://') || url.startsWith('https://');
    final Widget image = !remote
        ? placeholder
        : CachedNetworkImage(
            imageUrl: url,
            cacheManager: CacheService.imageCache,
            width: width,
            height: height,
            fit: fit,
            memCacheWidth: memCacheWidth,
            fadeInDuration: const Duration(milliseconds: 180),
            placeholder: (BuildContext context, String _) => placeholder,
            errorWidget: (BuildContext context, String _, Object _) =>
                placeholder,
          );

    if (borderRadius == null) return image;
    return ClipRRect(borderRadius: borderRadius!, child: image);
  }
}
