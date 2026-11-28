import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '/core/image_proxy.dart';

/// Portada de un disco: con caché, decodificada al tamaño en que se pinta y
/// con un marcador uniforme cuando falta o no carga.
class CoverImage extends StatelessWidget {
  const CoverImage({
    super.key,
    required this.url,
    this.size,
    this.fit = BoxFit.cover,
    this.radius = 8,
  });

  final String url;

  /// Lado en píxeles lógicos. Si es `null`, ocupa el espacio del padre.
  final double? size;
  final BoxFit fit;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final resolved = proxiedImage(url);
    final Widget child;

    if (resolved.isEmpty) {
      child = _Placeholder(size: size);
    } else {
      final ratio = MediaQuery.devicePixelRatioOf(context);
      final decodeSide = ((size ?? 400) * ratio).round();
      child = CachedNetworkImage(
        imageUrl: resolved,
        width: size,
        height: size,
        fit: fit,
        memCacheWidth: decodeSide,
        fadeInDuration: const Duration(milliseconds: 150),
        placeholder: (_, _) => _Placeholder(size: size, loading: true),
        errorWidget: (_, _, _) => _Placeholder(size: size),
      );
    }

    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: child);
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({this.size, this.loading = false});

  final double? size;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side =
              constraints.biggest.shortestSide.isFinite
                  ? constraints.biggest.shortestSide
                  : (size ?? 80);
          return Icon(
            Icons.album,
            size: (side * 0.45).clamp(16, 96),
            color: scheme.onSurfaceVariant.withValues(
              alpha: loading ? 0.25 : 0.5,
            ),
          );
        },
      ),
    );
  }
}
