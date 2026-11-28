import 'package:flutter/material.dart';

import '/models/vinyl_record.dart';
import '/widgets/common/cover_image.dart';

/// Vista de carrusel: un disco por página, con los vecinos asomando.
class CollectionCarousel extends StatefulWidget {
  const CollectionCarousel({
    super.key,
    required this.records,
    required this.onTap,
  });

  final List<VinylRecord> records;
  final ValueChanged<VinylRecord> onTap;

  @override
  State<CollectionCarousel> createState() => _CollectionCarouselState();
}

class _CollectionCarouselState extends State<CollectionCarousel> {
  final _controller = PageController(viewportFraction: 0.82);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PageView.builder(
      controller: _controller,
      itemCount: widget.records.length,
      itemBuilder: (context, index) {
        final r = widget.records[index];
        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 88),
          child: InkWell(
            onTap: () => widget.onTap(r),
            borderRadius: BorderRadius.circular(16),
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: CoverImage(
                        url: r.portadaUrl,
                        radius: 12,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  r.titulo,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  [r.artista, if (r.anio.isNotEmpty) r.anio].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '${index + 1} / ${widget.records.length}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
