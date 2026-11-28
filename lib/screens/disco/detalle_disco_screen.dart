import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '/core/feedback.dart';
import '/models/vinyl_record.dart';
import '/providers/collection_provider.dart';
import '/providers/lists_provider.dart';
import '/widgets/collection/record_actions.dart';
import '/widgets/common/cover_image.dart';
import '/widgets/common/empty_state.dart';

enum _DetailAction { edit, lists, moveStatus, delete }

/// Ficha de un disco. Recibe solo el id y lee el disco del provider, así
/// funciona también al abrir un enlace directo o recargar en web.
class DetalleDiscoScreen extends StatelessWidget {
  const DetalleDiscoScreen({super.key, required this.recordId});

  final String recordId;

  Future<void> _open(BuildContext context, Uri url) async {
    var ok = false;
    try {
      ok = await launchUrl(url, mode: LaunchMode.externalApplication);
    } on Exception {
      ok = false;
    }
    if (!ok && context.mounted) {
      showSnack(context, 'No se pudo abrir el enlace.', error: true);
    }
  }

  Future<void> _onAction(
    BuildContext context,
    VinylRecord record,
    _DetailAction action,
  ) async {
    final collection = context.read<CollectionProvider>();
    switch (action) {
      case _DetailAction.edit:
        context.goNamed('editar_disco', pathParameters: {'id': record.id});
      case _DetailAction.lists:
        await showRecordListsSheet(context, record);
      case _DetailAction.moveStatus:
        final target =
            record.isWishlist ? RecordStatus.coleccion : RecordStatus.deseado;
        try {
          await collection.setRecordStatus(record, target);
          if (context.mounted) {
            showSnack(
              context,
              target == RecordStatus.coleccion
                  ? 'Movido a tu colección.'
                  : 'Movido a deseados.',
            );
          }
        } on Exception {
          if (context.mounted) {
            showSnack(context, 'No se pudo mover el disco.', error: true);
          }
        }
      case _DetailAction.delete:
        final deleted = await deleteRecordWithUndo(context, record);
        if (deleted && context.mounted) context.goNamed('coleccion');
    }
  }

  @override
  Widget build(BuildContext context) {
    final collection = context.watch<CollectionProvider>();
    final record = collection.byId(recordId);

    if (record == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Disco')),
        body:
            collection.isLoading
                ? const Center(child: CircularProgressIndicator())
                : EmptyState(
                  icon: Icons.album_outlined,
                  title: 'Disco no encontrado',
                  message: 'Puede que lo hayas eliminado.',
                  actionLabel: 'Volver a la colección',
                  onAction: () => context.goNamed('coleccion'),
                ),
      );
    }

    final theme = Theme.of(context);
    final lists = context.watch<ListsProvider>();
    final listNames = [
      for (final id in record.listIds)
        if (lists.byId(id) case final list?) list.nombre,
    ];
    final search = Uri.encodeQueryComponent(
      '${record.artista} ${record.titulo}',
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(record.titulo, overflow: TextOverflow.ellipsis),
        actions: [
          PopupMenuButton<_DetailAction>(
            tooltip: 'Opciones',
            onSelected: (a) => _onAction(context, record, a),
            itemBuilder:
                (_) => [
                  const PopupMenuItem(
                    value: _DetailAction.edit,
                    child: ListTile(
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Editar'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: _DetailAction.lists,
                    child: ListTile(
                      leading: Icon(Icons.playlist_add),
                      title: Text('Listas'),
                    ),
                  ),
                  PopupMenuItem(
                    value: _DetailAction.moveStatus,
                    child: ListTile(
                      leading: Icon(
                        record.isWishlist
                            ? Icons.library_add_check_outlined
                            : Icons.bookmark_add_outlined,
                      ),
                      title: Text(
                        record.isWishlist
                            ? 'Ya lo tengo'
                            : 'Mover a deseados',
                      ),
                    ),
                  ),
                  PopupMenuItem(
                    value: _DetailAction.delete,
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
      floatingActionButton: FloatingActionButton(
        tooltip:
            record.favorito ? 'Quitar de favoritos' : 'Marcar como favorito',
        onPressed: () async {
          try {
            await collection.toggleFavorite(record);
          } on Exception {
            if (context.mounted) {
              showSnack(
                context,
                'No se pudo actualizar el favorito.',
                error: true,
              );
            }
          }
        },
        child: Icon(record.favorito ? Icons.favorite : Icons.favorite_border),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 280),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: CoverImage(url: record.portadaUrl, radius: 12),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  record.titulo,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  record.artista,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
                if (record.isWishlist || listNames.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (record.isWishlist)
                        const Chip(
                          avatar: Icon(Icons.bookmark, size: 18),
                          label: Text('Deseado'),
                        ),
                      for (final name in listNames)
                        Chip(
                          avatar: const Icon(Icons.queue_music, size: 18),
                          label: Text(name),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Column(
                      children: [
                        _InfoTile(
                          icon: Icons.music_note,
                          label: 'Género',
                          value: [
                            record.genero,
                            ...record.estilos,
                          ].where((s) => s.isNotEmpty).join(' · '),
                        ),
                        _InfoTile(
                          icon: Icons.calendar_today,
                          label: 'Año',
                          value: record.anio,
                        ),
                        _InfoTile(
                          icon: Icons.library_music,
                          label: 'Sello',
                          value: record.sello,
                        ),
                        _InfoTile(
                          icon: Icons.album,
                          label: 'Formato',
                          value: record.formato,
                        ),
                        _InfoTile(
                          icon: Icons.public,
                          label: 'País',
                          value: record.pais,
                        ),
                        _InfoTile(
                          icon: Icons.store_mall_directory,
                          label: 'Procedencia',
                          value: record.lugarCompra,
                        ),
                        _InfoTile(
                          icon: Icons.notes,
                          label: 'Notas',
                          value: record.descripcion,
                        ),
                      ],
                    ),
                  ),
                ),
                if (record.tracklist.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Tracklist',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          for (final t in record.tracklist)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 36,
                                    child: Text(
                                      t.position,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                  Expanded(child: Text(t.title)),
                                  if (t.duration.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 8),
                                      child: Text(
                                        t.duration,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1DB954),
                        foregroundColor: Colors.white,
                      ),
                      onPressed:
                          () => _open(
                            context,
                            Uri.parse('https://open.spotify.com/search/$search'),
                          ),
                      icon: const FaIcon(FontAwesomeIcons.spotify, size: 18),
                      label: const Text('Spotify'),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFE53935),
                        foregroundColor: Colors.white,
                      ),
                      onPressed:
                          () => _open(
                            context,
                            Uri.parse(
                              'https://www.youtube.com/results?search_query=$search',
                            ),
                          ),
                      icon: const FaIcon(FontAwesomeIcons.youtube, size: 18),
                      label: const Text('YouTube'),
                    ),
                    if (record.hasDiscogs)
                      OutlinedButton.icon(
                        onPressed:
                            () => _open(
                              context,
                              Uri.parse(
                                'https://www.discogs.com/release/${record.referencia}',
                              ),
                            ),
                        icon: const Icon(Icons.open_in_new, size: 18),
                        label: const Text('Ver en Discogs'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fila de dato; no se pinta si el valor está vacío.
class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, size: 24),
      title: Text(label, style: theme.textTheme.bodySmall),
      subtitle: Text(value, style: theme.textTheme.bodyLarge),
    );
  }
}
