import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/record_list.dart';
import '../services/lists_repository.dart';

/// Listas personalizadas del usuario, en tiempo real.
class ListsProvider extends ChangeNotifier {
  ListsProvider({
    ListsRepository? repository,
    FirebaseAuth? auth,
    Stream<String?>? userIds,
  }) : _repo = repository ?? ListsRepository() {
    final uids =
        userIds ??
        (auth ?? FirebaseAuth.instance).authStateChanges().map((u) => u?.uid);
    _authSub = uids.listen(_onUser);
  }

  final ListsRepository _repo;
  late final StreamSubscription<String?> _authSub;
  StreamSubscription<List<RecordList>>? _sub;

  String? _uid;
  List<RecordList> _lists = const [];

  List<RecordList> get lists => List.unmodifiable(_lists);

  RecordList? byId(String? id) {
    for (final l in _lists) {
      if (l.id == id) return l;
    }
    return null;
  }

  /// Ya existe una lista con ese nombre (sin distinguir mayúsculas).
  bool nameExists(String nombre, {String? exceptId}) {
    final key = nombre.trim().toLowerCase();
    return _lists.any(
      (l) => l.id != exceptId && l.nombre.trim().toLowerCase() == key,
    );
  }

  void _onUser(String? uid) {
    if (uid == _uid && _sub != null) return;
    _sub?.cancel();
    _sub = null;
    _uid = uid;
    _lists = const [];
    notifyListeners();
    if (uid == null) return;

    _sub = _repo
        .watch(uid)
        .listen(
          (lists) {
            _lists = lists;
            notifyListeners();
          },
          onError: (Object e) => debugPrint('Error al escuchar listas: $e'),
        );
  }

  Future<String> create(String nombre) => _repo.create(_uid!, nombre);

  Future<void> rename(String listId, String nombre) =>
      _repo.rename(_uid!, listId, nombre);

  Future<void> delete(String listId) => _repo.delete(_uid!, listId);

  @override
  void dispose() {
    _authSub.cancel();
    _sub?.cancel();
    super.dispose();
  }
}
