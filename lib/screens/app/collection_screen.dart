import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '/core/feedback.dart';
import '/models/vinyl_record.dart';
import '/providers/collection_filter.dart';
import '/providers/collection_provider.dart';
import '/widgets/collection/collection_carousel.dart';
import '/widgets/collection/collection_filters.dart';
import '/widgets/collection/collection_grid.dart';
import '/widgets/collection/collection_list.dart';
import '/widgets/collection/record_actions.dart';
import '/widgets/common/empty_state.dart';

class CollectionScreen extends StatelessWidget {
  const CollectionScreen({super.key});

  void _open(BuildContext context, VinylRecord r) =>
      context.goNamed('detalle_disco', pathParameters: {'id': r.id});

  void _addRecord(BuildContext context, RecordStatus status) =>
      context.pushNamed(
        'nuevo_disco',
        queryParameters: {'estado': status.name},
      );

  Future<void> _toggleFavorite(BuildContext context, VinylRecord r) async {
    try {
      await context.read<CollectionProvider>().toggleFavorite(r);
    } on Exception {
      if (context.mounted) {
        showSnack(context, 'No se pudo actualizar el favorito.', error: true);
      }
    }
  }

  void _onMenu(BuildContext context, VinylRecord r, RecordMenuAction action) {
    switch (action) {
      case RecordMenuAction.edit:
        context.goNamed('editar_disco', pathParameters: {'id': r.id});
      case RecordMenuAction.lists:
        showRecordListsSheet(context, r);
      case RecordMenuAction.delete:
        deleteRecordWithUndo(context, r);
    }
  }

  @override
  Widget build(BuildContext context) {
    final collection = context.watch<CollectionProvider>();
    final query = collection.query;
    final isWishlist = query.status == RecordStatus.deseado;

    return Scaffold(
      appBar: AppBar(title: const Text('Mi colección')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: Text(isWishlist ? 'Añadir deseado' : 'Añadir disco'),
        onPressed: () => _addRecord(context, query.status),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const CollectionFilters(),
            Expanded(child: _content(context, collection)),
          ],
        ),
      ),
    );
  }

  Widget _content(BuildContext context, CollectionProvider collection) {
    if (collection.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (collection.hasError) {
      return const EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo cargar la colección',
        message: 'Comprueba tu conexión e inténtalo de nuevo.',
      );
    }

    final items = collection.filteredRecords;
    final query = collection.query;
    final isWishlist = query.status == RecordStatus.deseado;

    if (items.isEmpty) {
      if (query.isFiltering) {
        return EmptyState(
          icon: Icons.search_off,
          title: 'Sin resultados',
          message: 'Ningún disco coincide con los filtros actuales.',
          actionLabel: 'Quitar filtros',
          onAction: collection.clearFilters,
        );
      }
      return EmptyState(
        icon: isWishlist ? Icons.bookmark_border : Icons.album_outlined,
        title:
            isWishlist
                ? 'Tu lista de deseados está vacía'
                : 'Tu colección está vacía',
        message:
            isWishlist
                ? 'Guarda aquí los discos que quieres conseguir.'
                : 'Añade tu primer disco buscándolo en Discogs o a mano.',
        actionLabel: 'Añadir disco',
        onAction: () => _addRecord(context, query.status),
      );
    }

    switch (collection.view) {
      case CollectionView.cuadricula:
        return CollectionGrid(records: items, onTap: (r) => _open(context, r));
      case CollectionView.carrusel:
        return CollectionCarousel(
          records: items,
          onTap: (r) => _open(context, r),
        );
      case CollectionView.lista:
        return CollectionList(
          records: items,
          onTap: (r) => _open(context, r),
          onFavoriteToggle: (r) => _toggleFavorite(context, r),
          onMenuAction: (r, action) => _onMenu(context, r, action),
        );
    }
  }
}
