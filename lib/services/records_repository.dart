import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants.dart';
import '../models/vinyl_record.dart';

/// Acceso a la colección `discos` de Firestore.
class RecordsRepository {
  RecordsRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection(FirestoreCollections.discos);

  /// Discos del usuario en tiempo real (incluye escrituras aún sin sincronizar).
  Stream<List<VinylRecord>> watch(String uid) => _col
      .where('userId', isEqualTo: uid)
      .snapshots()
      .map((s) => [for (final d in s.docs) VinylRecord.fromDoc(d)]);

  /// Da de alta un disco y devuelve su id.
  Future<String> add(VinylRecord record) async {
    final ref = _col.doc();
    await settle(ref.set(record.toCreateMap()));
    return ref.id;
  }

  Future<void> update(VinylRecord record) =>
      settle(_col.doc(record.id).update(record.toUpdateMap()));

  Future<void> delete(String id) => settle(_col.doc(id).delete());

  /// Vuelve a crear un disco borrado conservando sus fechas ("Deshacer").
  Future<void> restore(VinylRecord record) =>
      settle(_col.doc(record.id).set(record.toRestoreMap()));

  Future<void> setFavorite(String id, bool value) => settle(
    _col.doc(id).update({
      'favorito': value,
      'favoritedAt': value ? FieldValue.serverTimestamp() : null,
      'updatedAt': FieldValue.serverTimestamp(),
    }),
  );

  Future<void> setLists(String id, List<String> listIds) => settle(
    _col.doc(id).update({
      'listIds': listIds,
      'updatedAt': FieldValue.serverTimestamp(),
    }),
  );

  Future<void> setStatus(String id, RecordStatus status) => settle(
    _col.doc(id).update({
      'estado': status.name,
      'updatedAt': FieldValue.serverTimestamp(),
    }),
  );

  /// Saca una lista de todos los discos indicados (al borrar la lista).
  Future<void> removeListFrom(Iterable<String> recordIds, String listId) async {
    final ids = recordIds.toList();
    for (var i = 0; i < ids.length; i += 400) {
      final batch = _db.batch();
      for (final id in ids.skip(i).take(400)) {
        batch.update(_col.doc(id), {
          'listIds': FieldValue.arrayRemove([listId]),
        });
      }
      await settle(batch.commit());
    }
  }

  /// Borra todos los discos del usuario (al eliminar la cuenta).
  Future<void> deleteAllForUser(String uid) async {
    while (true) {
      final snap = await _col.where('userId', isEqualTo: uid).limit(300).get();
      if (snap.docs.isEmpty) return;
      final batch = _db.batch();
      for (final d in snap.docs) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
  }
}

/// Espera a que el servidor confirme una escritura, pero sin bloquear la
/// interfaz cuando no hay conexión: Firestore la guarda en local y la
/// sincroniza al reconectar. Los errores inmediatos (permisos, validación)
/// sí se propagan.
Future<void> settle(
  Future<void> write, {
  Duration wait = const Duration(seconds: 4),
}) {
  final done = Completer<void>();
  final timer = Timer(wait, () {
    if (!done.isCompleted) done.complete();
  });
  write.then(
    (_) {
      timer.cancel();
      if (!done.isCompleted) done.complete();
    },
    onError: (Object e, StackTrace s) {
      timer.cancel();
      if (!done.isCompleted) done.completeError(e, s);
    },
  );
  return done.future;
}
