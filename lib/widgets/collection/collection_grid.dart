import 'package:flutter/material.dart';
import 'package:responsive_framework/responsive_framework.dart';

import '/models/vinyl_record.dart';
import '/widgets/common/cover_image.dart';

/// Vista de cuadrícula de la colección.
class CollectionGrid extends StatelessWidget {
  const CollectionGrid({super.key, required this.records, required this.onTap});

  final List<VinylRecord> records;
  final ValueChanged<VinylRecord> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bp = ResponsiveBreakpoints.of(context);

    var cols = 2;
    if (bp.largerThan(MOBILE)) cols = 3;
    if (bp.largerThan(TABLET)) cols = 4;
    if (bp.largerThan(DESKTOP)) cols = 6;

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        childAspectRatio: 0.74,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: records.length,
      itemBuilder: (context, i) {
        final r = records[i];
        return InkWell(
          onTap: () => onTap(r),
          borderRadius: BorderRadius.circular(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CoverImage(url: r.portadaUrl, radius: 6),
                    if (r.favorito)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            color: Colors.black54,
                            shape: BoxShape.circle,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              Icons.favorite,
                              size: 16,
                              color: theme.colorScheme.error,
                              semanticLabel: 'Favorito',
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                r.titulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                [r.artista, if (r.anio.isNotEmpty) r.anio].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        );
      },
    );
  }
}
