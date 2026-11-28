import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '/models/vinyl_record.dart';
import '/providers/collection_provider.dart';
import '/providers/record_form_controller.dart';
import '/services/bff_client.dart';
import '/widgets/common/empty_state.dart';
import '/widgets/fields/record_form.dart';

/// Alta de un disco nuevo o edición de uno existente (si llega [recordId]).
class RecordFormScreen extends StatelessWidget {
  const RecordFormScreen({
    super.key,
    this.recordId,
    this.status = RecordStatus.coleccion,
  });

  final String? recordId;

  /// Estado inicial al dar de alta (colección o deseados).
  final RecordStatus status;

  bool get _isEditing => recordId != null;

  @override
  Widget build(BuildContext context) {
    final title = _isEditing ? 'Editar disco' : 'Añadir disco';

    // Solo importa si la colección aún carga o si el disco existe; los
    // cambios posteriores no deben recrear el formulario.
    final isLoading = context.select<CollectionProvider, bool>(
      (c) => c.isLoading,
    );
    final exists = context.select<CollectionProvider, bool>(
      (c) => recordId == null || c.byId(recordId!) != null,
    );
    final uid = context.select<CollectionProvider, String?>((c) => c.uid);

    // Al entrar por enlace directo la colección puede no estar lista aún.
    if (isLoading && (_isEditing || uid == null)) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (!exists || uid == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: EmptyState(
          icon: Icons.album_outlined,
          title: 'Disco no encontrado',
          actionLabel: 'Volver a la colección',
          onAction: () => context.goNamed('coleccion'),
        ),
      );
    }

    return ChangeNotifierProvider(
      create: (ctx) {
        final collection = ctx.read<CollectionProvider>();
        return RecordFormController(
          bff: ctx.read<BffClient>(),
          collection: collection,
          userId: uid,
          initial: recordId == null ? null : collection.byId(recordId!),
          status: status,
        );
      },
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const SafeArea(child: RecordForm()),
      ),
    );
  }
}
