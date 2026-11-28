import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../core/constants.dart';
import '../core/validators.dart';
import '../models/user_profile.dart';
import 'bff_client.dart';
import 'google_auth.dart';
import 'lists_repository.dart';
import 'records_repository.dart';

/// El nombre de usuario elegido ya está reservado por otra persona.
class NameTakenException implements Exception {
  const NameTakenException();
}

/// Perfil del usuario y operaciones sobre su cuenta.
///
/// Los nombres de usuario son únicos: cada uno se reserva con un documento
/// en `usernames/{clave}` que se escribe en el mismo lote que el perfil, y
/// las reglas de Firestore garantizan que ambos coinciden.
class UserService {
  UserService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    BffClient? bff,
    RecordsRepository? records,
    ListsRepository? lists,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _db = firestore ?? FirebaseFirestore.instance,
       _bff = bff ?? BffClient(),
       _records = records ?? RecordsRepository(firestore: firestore),
       _lists = lists ?? ListsRepository(firestore: firestore);

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final BffClient _bff;
  final RecordsRepository _records;
  final ListsRepository _lists;

  User get _user => _auth.currentUser!;

  DocumentReference<Map<String, dynamic>> _profileRef(String uid) =>
      _db.collection(FirestoreCollections.usuarios).doc(uid);

  DocumentReference<Map<String, dynamic>> _nameRef(String key) =>
      _db.collection(FirestoreCollections.usernames).doc(key);

  static bool isGoogleUser(User user) =>
      user.providerData.any((p) => p.providerId == 'google.com');

  // ───────────────────────────── Lectura ─────────────────────────────

  Future<UserProfile> loadProfile() async {
    final user = _user;
    final data = (await _profileRef(user.uid).get()).data() ?? const {};
    return UserProfile(
      uid: user.uid,
      email: user.email ?? '',
      nombre: data['nombre'] as String? ?? user.displayName ?? '',
      nombreCambioCount: (data['nombreCambioCount'] as num?)?.toInt() ?? 0,
      avatarUrl: data['avatarUrl'] as String? ?? user.photoURL,
      isGoogle: isGoogleUser(user),
    );
  }

  /// `true` si nadie ha reservado ese nombre (o si ya es del usuario actual).
  Future<bool> isNameAvailable(String name) async {
    final snap = await _nameRef(usernameKey(name)).get();
    if (!snap.exists) return true;
    return snap.data()?['uid'] == _auth.currentUser?.uid;
  }

  // ───────────────────────────── Perfil ─────────────────────────────

  /// Crea el perfil y reserva el nombre de forma atómica.
  Future<void> createProfile(String uid, String nombre) async {
    final name = nombre.trim();
    final key = usernameKey(name);
    final batch = _db.batch();
    batch.set(_profileRef(uid), {
      'nombre': name,
      'nombreKey': key,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(_nameRef(key), {
      'uid': uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') throw const NameTakenException();
      rethrow;
    }
  }

  /// Garantiza que el usuario tiene perfil y nombre reservado. Cubre el primer
  /// acceso con Google y las cuentas creadas con versiones anteriores.
  Future<void> ensureProfile(User user) async {
    final snap = await _profileRef(user.uid).get();
    final data = snap.data();

    if (data == null) {
      await _createWithFreeName(user.uid, user.displayName ?? '');
      return;
    }
    if (data['nombreKey'] != null) return;

    // Cuenta antigua: intenta reclamar su nombre sin gastar un cambio.
    final nombre = (data['nombre'] as String? ?? '').trim();
    if (Validators.username(nombre) != null) return;
    final key = usernameKey(nombre);
    final batch = _db.batch();
    batch.update(_profileRef(user.uid), {'nombreKey': key});
    batch.set(_nameRef(key), {
      'uid': user.uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    try {
      await batch.commit();
    } on FirebaseException {
      // El nombre ya es de otra persona: se queda sin reserva hasta que lo
      // cambie desde su cuenta.
    }
  }

  Future<void> _createWithFreeName(String uid, String wanted) async {
    final base =
        Validators.username(wanted) == null ? wanted.trim() : 'Coleccionista';
    final random = Random();
    var candidate = base;
    for (var attempt = 0; attempt < 5; attempt++) {
      try {
        await createProfile(uid, candidate);
        return;
      } on NameTakenException {
        final suffix = ' ${1000 + random.nextInt(9000)}';
        final room = Limits.nombreMax - suffix.length;
        candidate = '${base.length > room ? base.substring(0, room) : base}$suffix';
      }
    }
    throw const NameTakenException();
  }

  /// Cambia el nombre moviendo la reserva y contando el cambio (máximo 2).
  Future<void> updateName(String newName) async {
    final uid = _user.uid;
    final name = newName.trim();
    final newKey = usernameKey(name);
    final oldKey = (await _profileRef(uid).get()).data()?['nombreKey'] as String?;

    final batch = _db.batch();
    batch.set(_profileRef(uid), {
      'nombre': name,
      'nombreKey': newKey,
      'nombreCambioCount': FieldValue.increment(1),
    }, SetOptions(merge: true));
    if (oldKey != newKey) {
      batch.set(_nameRef(newKey), {
        'uid': uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (oldKey != null) batch.delete(_nameRef(oldKey));
    }
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') throw const NameTakenException();
      rethrow;
    }
    await _user.updateDisplayName(name);
  }

  /// Sube el avatar al BFF y lo guarda en el perfil. Devuelve la URL.
  Future<String> updateAvatar(Uint8List bytes, String contentType) async {
    final url = await _bff.uploadAvatar(bytes, contentType);
    await _profileRef(_user.uid).set({
      'avatarUrl': url,
    }, SetOptions(merge: true));
    await _user.updatePhotoURL(url);
    return url;
  }

  // ───────────────────────────── Credenciales ─────────────────────────────

  Future<void> reauthenticateWithPassword(String password) {
    final user = _user;
    return user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: user.email!, password: password),
    );
  }

  Future<void> reauthenticateWithGoogle() async {
    final user = _user;
    if (kIsWeb) {
      await user.reauthenticateWithPopup(GoogleAuthProvider());
      return;
    }
    final idToken = await GoogleAuth.requestIdToken();
    await user.reauthenticateWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
  }

  Future<void> updatePassword(String oldPass, String newPass) async {
    await reauthenticateWithPassword(oldPass);
    await _user.updatePassword(newPass);
  }

  /// Envía un enlace de confirmación al correo nuevo. El cambio se aplica
  /// cuando el usuario lo abre.
  Future<void> updateEmail(String password, String newEmail) async {
    await reauthenticateWithPassword(password);
    await _user.verifyBeforeUpdateEmail(newEmail.trim());
  }

  // ───────────────────────────── Baja ─────────────────────────────

  /// Elimina la cuenta y todos sus datos. Hay que reautenticar justo antes
  /// (Firebase exige un inicio de sesión reciente para borrar el usuario).
  Future<void> deleteAccount() async {
    final user = _user;
    final uid = user.uid;

    await _records.deleteAllForUser(uid);
    await _lists.deleteAllForUser(uid);
    try {
      await _bff.deleteAllMedia();
    } on BffException {
      // Las imágenes huérfanas no impiden borrar la cuenta.
    }

    final key = (await _profileRef(uid).get()).data()?['nombreKey'] as String?;
    final batch = _db.batch();
    batch.delete(_profileRef(uid));
    if (key != null) batch.delete(_nameRef(key));
    await batch.commit();

    await user.delete();
  }
}
