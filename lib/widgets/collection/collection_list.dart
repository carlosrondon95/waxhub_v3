import 'package:flutter/material.dart';
import 'package:responsive_framework/responsive_framework.dart';

import '/models/vinyl_record.dart';
import '/widgets/common/cover_image.dart';

enum RecordMenuAction { edit, lists, delete }

/// Vista de lista de la colección.
class CollectionList extends StatelessWidget {
  const CollectionList({
    super.key,
    required this.records,
    required this.onTap,
    required this.onFavoriteToggle,
    required this.onMenuAction,
  });

  final List<VinylRecord> records;
  final ValueChanged<VinylRecord> onTap;
  final ValueChanged<VinylRecord> onFavoriteToggle;
  final void Function(VinylRecord record, RecordMenuAction action) onMenuAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDesktop = ResponsiveBreakpoints.of(context).largerThan(TABLET);
    final coverSize = isDesktop ? 72.0 : 60.0;

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 88),
      itemCount: records.length,
      itemBuilder: (context, index) {
        final r = records[index];
        final subtitle = [r.titulo, if (r.anio.isNotEmpty) r.anio].join(' • ');

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: Card(
              margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: theme.dividerColor.withValues(alpha: 0.2),
                ),
              ),
              child: InkWell(
                onTap: () => onTap(r),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  child: Row(
                    children: [
                      CoverImage(url: r.portadaUrl, size: coverSize),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.artista,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip:
                            r.favorito
                                ? 'Quitar de favoritos'
                                : 'Marcar como favorito',
                        icon: Icon(
                          r.favorito ? Icons.favorite : Icons.favorite_border,
                          color: r.favorito ? theme.colorScheme.error : null,
                        ),
                        onPressed: () => onFavoriteToggle(r),
                      ),
                      PopupMenuButton<RecordMenuAction>(
                        tooltip: 'Opciones',
                        onSelected: (action) => onMenuAction(r, action),
                        itemBuilder:
                            (_) => [
                              const PopupMenuItem(
                                value: RecordMenuAction.edit,
                                child: ListTile(
                                  leading: Icon(Icons.edit_outlined),
                                  title: Text('Editar'),
                                ),
                              ),
                              const PopupMenuItem(
                                value: RecordMenuAction.lists,
                                child: ListTile(
                                  leading: Icon(Icons.playlist_add),
                                  title: Text('Listas'),
                                ),
                              ),
                              PopupMenuItem(
                                value: RecordMenuAction.delete,
                                child: ListTile(
                                  leading: Icon(
                                    Icons.delete_outline,
                                    color: theme.colorScheme.error,
                                  ),
                                  title: const Text('Eliminar'),
                                ),
                              ),
                            ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
