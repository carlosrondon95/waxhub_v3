import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants.dart';
import '../models/record_list.dart';
import 'records_repository.dart' show settle;

/// Acceso a las listas personalizadas: `usuarios/{uid}/listas`.
class ListsRepository {
  ListsRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _col(String uid) => _db
      .collection(FirestoreCollections.usuarios)
      .doc(uid)
      .collection(FirestoreCollections.listas);

  Stream<List<RecordList>> watch(String uid) => _col(uid).snapshots().map((s) {
    final lists = [for (final d in s.docs) RecordList.fromDoc(d)];
    lists.sort(
      (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
    );
    return lists;
  });

  Future<String> create(String uid, String nombre) async {
    final ref = _col(uid).doc();
    await settle(
      ref.set({
        'nombre': nombre.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      }),
    );
    return ref.id;
  }

  Future<void> rename(String uid, String listId, String nombre) => settle(
    _col(uid).doc(listId).update({
      'nombre': nombre.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    }),
  );

  Future<void> delete(String uid, String listId) =>
      settle(_col(uid).doc(listId).delete());

  /// Borra todas las listas del usuario (al eliminar la cuenta).
  Future<void> deleteAllForUser(String uid) async {
    final snap = await _col(uid).get();
    if (snap.docs.isEmpty) return;
    final batch = _db.batch();
    for (final d in snap.docs) {
      batch.delete(d.reference);
    }
    await batch.commit();
  }
}
