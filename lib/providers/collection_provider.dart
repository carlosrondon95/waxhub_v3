import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../models/collection_stats.dart';
import '../models/vinyl_record.dart';
import '../services/bff_client.dart';
import '../services/records_repository.dart';
import 'collection_filter.dart';

/// Colección del usuario en tiempo real, con búsqueda, filtros y orden.
class CollectionProvider extends ChangeNotifier {
  CollectionProvider({
    RecordsRepository? records,
    BffClient? bff,
    FirebaseAuth? auth,
    Stream<String?>? userIds,
  }) : _records = records ?? RecordsRepository(),
       _bff = bff ?? BffClient() {
    final uids =
        userIds ??
        (auth ?? FirebaseAuth.instance).authStateChanges().map((u) => u?.uid);
    _authSub = uids.listen(_onUser);
    _loadPrefs();
  }

  final RecordsRepository _records;
  final BffClient _bff;
  late final StreamSubscription<String?> _authSub;
  StreamSubscription<List<VinylRecord>>? _sub;

  String? _uid;
  List<VinylRecord> _all = const [];
  List<VinylRecord>? _filtered;
  bool _isLoading = true;
  bool _hasError = false;
  CollectionQuery _query = const CollectionQuery();
  CollectionView _view = CollectionView.lista;

  // ───────────────────────────── Estado ─────────────────────────────

  bool get isLoading => _isLoading;
  bool get hasError => _hasError;
  CollectionQuery get query => _query;
  CollectionView get view => _view;
  String? get uid => _uid;

  List<VinylRecord> get allRecords => List.unmodifiable(_all);

  /// Resultado de aplicar la consulta actual (se recalcula solo si cambia).
  List<VinylRecord> get filteredRecords =>
      _filtered ??= List.unmodifiable(applyCollectionQuery(_all, _query));

  int get ownedCount => _all.where((r) => !r.isWishlist).length;
  int get wishlistCount => _all.where((r) => r.isWishlist).length;

  VinylRecord? byId(String id) {
    for (final r in _all) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// Ya hay otro disco con ese lanzamiento de Discogs.
  bool hasRelease(String referencia, {String? exceptId}) =>
      referencia.isNotEmpty &&
      _all.any((r) => r.referencia == referencia && r.id != exceptId);

  int countInList(String listId) =>
      _all.where((r) => r.listIds.contains(listId)).length;

  CollectionStats stats({int? days}) =>
      CollectionStats.compute(_all, days: days);

  // ───────────────────────────── Suscripción ─────────────────────────────

  void _onUser(String? uid) {
    if (uid == _uid && _sub != null) return;
    _sub?.cancel();
    _sub = null;
    _uid = uid;
    _all = const [];
    _filtered = null;
    _hasError = false;

    if (uid == null) {
      _isLoading = false;
      _query = CollectionQuery(sort: _query.sort, ascending: _query.ascending);
      notifyListeners();
      return;
    }

    _isLoading = true;
    notifyListeners();
    _sub = _records
        .watch(uid)
        .listen(
          (records) {
            _all = records;
            _filtered = null;
            _isLoading = false;
            _hasError = false;
            notifyListeners();
          },
          onError: (Object e) {
            debugPrint('Error al escuchar la colección: $e');
            _isLoading = false;
            _hasError = true;
            notifyListeners();
          },
        );
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    _view = CollectionView.parse(prefs.getString(PrefsKeys.collectionView));
    _query = _query.copyWith(
      sort: CollectionSort.parse(prefs.getString(PrefsKeys.collectionSort)),
      ascending: prefs.getBool(PrefsKeys.collectionSortAsc) ?? true,
    );
    _filtered = null;
    notifyListeners();
  }

  // ───────────────────────────── Filtros ─────────────────────────────

  void _setQuery(CollectionQuery next) {
    _query = next;
    _filtered = null;
    notifyListeners();
  }

  void setSearch(String q) => _setQuery(_query.copyWith(search: q));

  void setFavoritesOnly(bool v) => _setQuery(_query.copyWith(favoritesOnly: v));

  void setListFilter(String? listId) =>
      _setQuery(_query.copyWith(listId: () => listId));

  void setStatus(RecordStatus status) =>
      _setQuery(_query.copyWith(status: status));

  void clearFilters() => _setQuery(
    _query.copyWith(search: '', favoritesOnly: false, listId: () => null),
  );

  Future<void> setSort(CollectionSort sort) async {
    _setQuery(_query.copyWith(sort: sort));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(PrefsKeys.collectionSort, sort.name);
  }

  Future<void> toggleSortDirection() async {
    _setQuery(_query.copyWith(ascending: !_query.ascending));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(PrefsKeys.collectionSortAsc, _query.ascending);
  }

  Future<void> setView(CollectionView view) async {
    _view = view;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(PrefsKeys.collectionView, view.name);
  }

  // ───────────────────────────── Operaciones ─────────────────────────────

  Future<String> add(VinylRecord record) => _records.add(record);

  Future<void> update(VinylRecord record) => _records.update(record);

  /// Borra el disco. La portada subida se conserva hasta [purgeMedia] para
  /// que "Deshacer" pueda restaurarlo completo.
  Future<void> delete(VinylRecord record) => _records.delete(record.id);

  Future<void> restore(VinylRecord record) => _records.restore(record);

  /// Elimina del BFF la portada propia de un disco ya borrado.
  Future<void> purgeMedia(VinylRecord record) async {
    try {
      await _bff.deleteCover(record.portadaUrl);
    } on BffException catch (e) {
      debugPrint('No se pudo borrar la portada: $e');
    }
  }

  Future<void> toggleFavorite(VinylRecord record) =>
      _records.setFavorite(record.id, !record.favorito);

  Future<void> setLists(VinylRecord record, List<String> listIds) =>
      _records.setLists(record.id, listIds);

  Future<void> setRecordStatus(VinylRecord record, RecordStatus status) =>
      _records.setStatus(record.id, status);

  /// Saca una lista de todos los discos que la tenían (al borrarla).
  Future<void> removeListEverywhere(String listId) async {
    final ids = [
      for (final r in _all)
        if (r.listIds.contains(listId)) r.id,
    ];
    if (_query.listId == listId) setListFilter(null);
    await _records.removeListFrom(ids, listId);
  }

  @override
  void dispose() {
    _authSub.cancel();
    _sub?.cancel();
    super.dispose();
  }
}
