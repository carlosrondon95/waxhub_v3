import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '/models/vinyl_record.dart';
import '/providers/collection_filter.dart';
import '/providers/collection_provider.dart';
import '/providers/lists_provider.dart';

/// Búsqueda, estado, orden, vista y listas de la pantalla de colección.
class CollectionFilters extends StatefulWidget {
  const CollectionFilters({super.key});

  @override
  State<CollectionFilters> createState() => _CollectionFiltersState();
}

class _CollectionFiltersState extends State<CollectionFilters> {
  // El texto se recupera del provider: al volver a la pantalla el filtro
  // activo sigue visible.
  late final _searchCtrl = TextEditingController(
    text: context.read<CollectionProvider>().query.search,
  );

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  static IconData _viewIcon(CollectionView view) => switch (view) {
    CollectionView.lista => Icons.view_list,
    CollectionView.cuadricula => Icons.grid_view,
    CollectionView.carrusel => Icons.view_carousel,
  };

  @override
  Widget build(BuildContext context) {
    final collection = context.watch<CollectionProvider>();
    final lists = context.watch<ListsProvider>().lists;
    final query = collection.query;

    // Si el filtro se limpió desde fuera, el campo debe reflejarlo.
    if (query.search.isEmpty && _searchCtrl.text.isNotEmpty) {
      _searchCtrl.clear();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _searchCtrl,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Buscar por título, artista, género…',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              suffixIcon:
                  query.search.isEmpty
                      ? null
                      : IconButton(
                        tooltip: 'Borrar búsqueda',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          collection.setSearch('');
                        },
                      ),
            ),
            onChanged: collection.setSearch,
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                SegmentedButton<RecordStatus>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                  segments: [
                    ButtonSegment(
                      value: RecordStatus.coleccion,
                      label: Text('Colección (${collection.ownedCount})'),
                    ),
                    ButtonSegment(
                      value: RecordStatus.deseado,
                      label: Text('Deseados (${collection.wishlistCount})'),
                    ),
                  ],
                  selected: {query.status},
                  onSelectionChanged: (s) => collection.setStatus(s.first),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Favoritos'),
                  avatar: Icon(
                    query.favoritesOnly ? Icons.favorite : Icons.favorite_border,
                    size: 18,
                  ),
                  showCheckmark: false,
                  selected: query.favoritesOnly,
                  onSelected: collection.setFavoritesOnly,
                ),
                const SizedBox(width: 8),
                PopupMenuButton<CollectionSort>(
                  tooltip: 'Ordenar por',
                  initialValue: query.sort,
                  onSelected: collection.setSort,
                  itemBuilder:
                      (_) => [
                        for (final s in CollectionSort.values)
                          PopupMenuItem(value: s, child: Text(s.label)),
                      ],
                  child: Chip(
                    avatar: const Icon(Icons.sort, size: 18),
                    label: Text(query.sort.label),
                  ),
                ),
                IconButton(
                  tooltip:
                      query.ascending ? 'Orden ascendente' : 'Orden descendente',
                  icon: Icon(
                    query.ascending ? Icons.arrow_upward : Icons.arrow_downward,
                  ),
                  onPressed: collection.toggleSortDirection,
                ),
                PopupMenuButton<CollectionView>(
                  tooltip: 'Cambiar vista',
                  initialValue: collection.view,
                  onSelected: collection.setView,
                  icon: Icon(_viewIcon(collection.view)),
                  itemBuilder:
                      (_) => [
                        for (final v in CollectionView.values)
                          PopupMenuItem(
                            value: v,
                            child: Row(
                              children: [
                                Icon(_viewIcon(v), size: 20),
                                const SizedBox(width: 12),
                                Text(v.label),
                              ],
                            ),
                          ),
                      ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final list in lists)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(list.nombre),
                      selected: query.listId == list.id,
                      onSelected:
                          (selected) => collection.setListFilter(
                            selected ? list.id : null,
                          ),
                    ),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.playlist_add, size: 18),
                  label: Text(lists.isEmpty ? 'Crear listas' : 'Gestionar'),
                  onPressed: () => context.goNamed('listas'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}
