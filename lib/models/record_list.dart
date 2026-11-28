import 'package:cloud_firestore/cloud_firestore.dart';

/// Lista personalizada del usuario ("Techno", "Ambient"…). Los discos
/// guardan a qué listas pertenecen en su campo `listIds`.
class RecordList {
  final String id;
  final String nombre;
  final DateTime? createdAt;

  const RecordList({required this.id, required this.nombre, this.createdAt});

  factory RecordList.fromDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? const {};
    final created = data['createdAt'];
    return RecordList(
      id: doc.id,
      nombre: data['nombre'] as String? ?? '',
      createdAt: created is Timestamp ? created.toDate() : null,
    );
  }
}
