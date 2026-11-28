import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '/core/constants.dart';
import '/core/feedback.dart';
import '/core/validators.dart';
import '/models/vinyl_record.dart';
import '/providers/collection_provider.dart';
import '/providers/lists_provider.dart';

/// Borra un disco tras confirmar y ofrece "Deshacer" durante unos segundos.
/// Devuelve `true` si el disco se borró.
Future<bool> deleteRecordWithUndo(
  BuildContext context,
  VinylRecord record,
) async {
  final confirmed = await confirmDialog(
    context,
    title: 'Eliminar disco',
    message: '¿Quieres eliminar "${record.titulo}" de tu colección?',
    confirmLabel: 'Eliminar',
    destructive: true,
  );
  if (!confirmed || !context.mounted) return false;

  final collection = context.read<CollectionProvider>();
  final messenger = ScaffoldMessenger.of(context);

  try {
    await collection.delete(record);
  } on Exception {
    if (context.mounted) {
      showSnack(context, 'No se pudo eliminar el disco.', error: true);
    }
    return false;
  }

  var undone = false;
  final snack = messenger.showSnackBar(
    SnackBar(
      content: Text('"${record.titulo}" eliminado'),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 6),
      action: SnackBarAction(
        label: 'Deshacer',
        onPressed: () {
          undone = true;
          collection.restore(record);
        },
      ),
    ),
  );
  // La portada subida solo se borra cuando ya no se puede deshacer.
  snack.closed.then((_) {
    if (!undone) collection.purgeMedia(record);
  });
  return true;
}

/// Pide un nombre y crea una lista. Devuelve su id, o `null` si se cancela.
Future<String?> createListDialog(BuildContext context) async {
  final lists = context.read<ListsProvider>();
  final name = await promptDialog(
    context,
    title: 'Nueva lista',
    label: 'Nombre',
    confirmLabel: 'Crear',
    maxLength: Limits.listaNombreMax,
    validator: (v) {
      final error = Validators.required(v);
      if (error != null) return error;
      return lists.nameExists(v!) ? 'Ya tienes una lista con ese nombre' : null;
    },
  );
  if (name == null) return null;
  try {
    return await lists.create(name);
  } on Exception {
    if (context.mounted) {
      showSnack(context, 'No se pudo crear la lista.', error: true);
    }
    return null;
  }
}

/// Hoja inferior para marcar en qué listas está un disco.
Future<void> showRecordListsSheet(BuildContext context, VinylRecord record) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _RecordListsSheet(recordId: record.id),
  );
}

class _RecordListsSheet extends StatelessWidget {
  const _RecordListsSheet({required this.recordId});

  final String recordId;

  @override
  Widget build(BuildContext context) {
    final collection = context.watch<CollectionProvider>();
    final lists = context.watch<ListsProvider>().lists;
    final record = collection.byId(recordId);
    if (record == null) return const SizedBox.shrink();

    Future<void> toggle(String listId, bool selected) async {
      final next = [
        for (final id in record.listIds)
          if (id != listId) id,
        if (selected) listId,
      ];
      try {
        await collection.setLists(record, next);
      } on Exception {
        if (context.mounted) {
          showSnack(context, 'No se pudo actualizar la lista.', error: true);
        }
      }
    }

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                'Listas de "${record.titulo}"',
                style: Theme.of(context).textTheme.titleMedium,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (lists.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                child: Text(
                  'Aún no tienes listas. Crea una para organizar tus discos.',
                ),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final list in lists)
                      CheckboxListTile(
                        value: record.listIds.contains(list.id),
                        title: Text(list.nombre),
                        controlAffinity: ListTileControlAffinity.leading,
                        onChanged: (v) => toggle(list.id, v ?? false),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Nueva lista'),
                  onPressed: () async {
                    final id = await createListDialog(context);
                    if (id != null) await toggle(id, true);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
