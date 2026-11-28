import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '/core/constants.dart';
import '/core/feedback.dart';
import '/core/validators.dart';
import '/models/record_list.dart';
import '/models/vinyl_record.dart';
import '/providers/collection_provider.dart';
import '/providers/lists_provider.dart';
import '/widgets/collection/record_actions.dart';
import '/widgets/common/empty_state.dart';

enum _ListAction { rename, delete }

/// Gestión de las listas personalizadas: crear, renombrar, borrar y abrir.
class ListsScreen extends StatelessWidget {
  const ListsScreen({super.key});

  /// Abre la colección filtrada por la lista elegida.
  void _open(BuildContext context, RecordList list) {
    context.read<CollectionProvider>()
      ..setStatus(RecordStatus.coleccion)
      ..setListFilter(list.id);
    context.goNamed('coleccion');
  }

  Future<void> _rename(BuildContext context, RecordList list) async {
    final lists = context.read<ListsProvider>();
    final name = await promptDialog(
      context,
      title: 'Renombrar lista',
      label: 'Nombre',
      initialValue: list.nombre,
      maxLength: Limits.listaNombreMax,
      validator: (v) {
        final error = Validators.required(v);
        if (error != null) return error;
        return lists.nameExists(v!, exceptId: list.id)
            ? 'Ya tienes una lista con ese nombre'
            : null;
      },
    );
    if (name == null || name.trim() == list.nombre) return;
    try {
      await lists.rename(list.id, name);
    } on Exception {
      if (context.mounted) {
        showSnack(context, 'No se pudo renombrar la lista.', error: true);
      }
    }
  }

  Future<void> _delete(BuildContext context, RecordList list) async {
    final lists = context.read<ListsProvider>();
    final collection = context.read<CollectionProvider>();
    final confirmed = await confirmDialog(
      context,
      title: 'Eliminar lista',
      message:
          'Se eliminará "${list.nombre}". Los discos seguirán en tu colección.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (!confirmed) return;
    try {
      await collection.removeListEverywhere(list.id);
      await lists.delete(list.id);
      if (context.mounted) showSnack(context, 'Lista eliminada.');
    } on Exception {
      if (context.mounted) {
        showSnack(context, 'No se pudo eliminar la lista.', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lists = context.watch<ListsProvider>().lists;
    final collection = context.watch<CollectionProvider>();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Mis listas')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Nueva lista'),
        onPressed: () => createListDialog(context),
      ),
      body: SafeArea(
        child:
            lists.isEmpty
                ? EmptyState(
                  icon: Icons.queue_music,
                  title: 'Aún no tienes listas',
                  message:
                      'Agrupa tus discos como quieras: por estilo, por '
                      'sesión, para regalar…',
                  actionLabel: 'Crear lista',
                  onAction: () => createListDialog(context),
                )
                : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 88),
                      itemCount: lists.length,
                      separatorBuilder: (_, _) => const Divider(height: 0),
                      itemBuilder: (context, i) {
                        final list = lists[i];
                        final count = collection.countInList(list.id);
                        return ListTile(
                          leading: const Icon(Icons.queue_music),
                          title: Text(list.nombre),
                          subtitle: Text(
                            count == 1 ? '1 disco' : '$count discos',
                          ),
                          onTap: () => _open(context, list),
                          trailing: PopupMenuButton<_ListAction>(
                            tooltip: 'Opciones',
                            onSelected:
                                (a) => switch (a) {
                                  _ListAction.rename => _rename(context, list),
                                  _ListAction.delete => _delete(context, list),
                                },
                            itemBuilder:
                                (_) => [
                                  const PopupMenuItem(
                                    value: _ListAction.rename,
                                    child: ListTile(
                                      leading: Icon(Icons.edit_outlined),
                                      title: Text('Renombrar'),
                                    ),
                                  ),
                                  PopupMenuItem(
                                    value: _ListAction.delete,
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
                        );
                      },
                    ),
                  ),
                ),
      ),
    );
  }
}
