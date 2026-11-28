import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../core/image_utils.dart';
import '../models/artist_result.dart';
import '../models/release_detail.dart';
import '../models/release_result.dart';
import '../models/track.dart';
import '../models/vinyl_record.dart';
import '../services/bff_client.dart';
import 'collection_provider.dart';

/// Estado del formulario de alta y edición de un disco.
///
/// Se crea uno por pantalla, de modo que cada visita empieza limpia. Discogs
/// es una ayuda opcional: el disco se puede rellenar entero a mano.
class RecordFormController extends ChangeNotifier {
  RecordFormController({
    required BffClient bff,
    required CollectionProvider collection,
    required String userId,
    VinylRecord? initial,
    RecordStatus status = RecordStatus.coleccion,
  }) : _bff = bff,
       _collection = collection,
       _userId = userId,
       _initial = initial,
       estado = initial?.estado ?? status,
       referencia = initial?.referencia ?? '',
       coverUrl = initial?.portadaUrl ?? '',
       tracklist = initial?.tracklist ?? const [],
       estilos = initial?.estilos ?? const [],
       formato = initial?.formato ?? '',
       pais = initial?.pais ?? '' {
    artist.text = initial?.artista ?? '';
    title.text = initial?.titulo ?? '';
    genre.text = initial?.genero ?? '';
    year.text = initial?.anio ?? '';
    label.text = initial?.sello ?? '';
    origin.text = initial?.lugarCompra ?? '';
    notes.text = initial?.descripcion ?? '';
  }

  final BffClient _bff;
  final CollectionProvider _collection;
  final String _userId;
  final VinylRecord? _initial;

  final artist = TextEditingController();
  final title = TextEditingController();
  final genre = TextEditingController();
  final year = TextEditingController();
  final label = TextEditingController();
  final origin = TextEditingController();
  final notes = TextEditingController();

  ArtistResult? selectedArtist;
  RecordStatus estado;

  /// Id del lanzamiento de Discogs elegido; vacío si es un alta manual.
  String referencia;
  List<Track> tracklist;
  List<String> estilos;
  String formato;
  String pais;

  /// Portada remota actual (Discogs o ya subida). Vacía si no hay.
  String coverUrl;

  /// Portada elegida de la galería, pendiente de subir al guardar.
  PreparedImage? pickedCover;

  bool isLoadingDetail = false;
  bool isSaving = false;
  bool _disposed = false;

  bool get isEditing => _initial != null;
  bool get hasCover => pickedCover != null || coverUrl.isNotEmpty;
  bool get canRefreshFromDiscogs => int.tryParse(referencia) != null;

  /// El lanzamiento elegido ya está en la colección (en otro disco).
  bool get isDuplicate =>
      _collection.hasRelease(referencia, exceptId: _initial?.id);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  static String _clip(String value, int max) {
    final text = value.trim();
    return text.length <= max ? text : text.substring(0, max).trim();
  }

  // ───────────────────────────── Discogs ─────────────────────────────

  Future<List<ArtistResult>> searchArtists(String q) async {
    if (q.trim().length < 2) return const [];
    return _bff.searchArtists(q);
  }

  void selectArtist(ArtistResult a) {
    selectedArtist = a;
    artist.text = a.name;
    _notify();
  }

  /// Si el usuario reescribe el artista, la selección de Discogs deja de valer.
  void onArtistChanged(String text) {
    if (selectedArtist != null && text.trim() != selectedArtist!.name) {
      selectedArtist = null;
      _notify();
    }
  }

  Future<List<ReleaseResult>> searchReleases(String q) async {
    final a = selectedArtist;
    if (a == null || q.trim().isEmpty) return const [];
    return _bff.searchReleases(artistId: a.id, q: q);
  }

  /// Rellena el formulario con la ficha del lanzamiento elegido.
  /// Devuelve un mensaje de error o `null`.
  Future<String?> selectRelease(ReleaseResult release) async {
    title.text = release.title;
    return _loadDetail(release.id, overwrite: true);
  }

  /// Vuelve a traer tracklist y datos de Discogs para un disco ya guardado,
  /// sin pisar lo que el usuario haya escrito.
  Future<String?> refreshFromDiscogs() {
    final id = int.tryParse(referencia);
    if (id == null) return Future.value('Este disco no viene de Discogs.');
    return _loadDetail(id, overwrite: false);
  }

  Future<String?> _loadDetail(int id, {required bool overwrite}) async {
    isLoadingDetail = true;
    _notify();
    try {
      _apply(await _bff.fetchRelease(id), overwrite: overwrite);
      return null;
    } on Exception catch (e) {
      return describeError(e);
    } finally {
      isLoadingDetail = false;
      _notify();
    }
  }

  void _apply(ReleaseDetail d, {required bool overwrite}) {
    void fill(TextEditingController c, String value) {
      if (value.isNotEmpty && (overwrite || c.text.trim().isEmpty)) {
        c.text = value;
      }
    }

    referencia = '${d.id}';
    fill(title, d.title);
    fill(genre, d.genre);
    fill(year, d.year ?? '');
    fill(label, d.label);
    tracklist = d.tracklist;
    estilos = d.styles;
    formato = d.format;
    pais = d.country ?? '';

    final cover = d.coverUrl ?? '';
    if (cover.isNotEmpty && (overwrite || !hasCover)) {
      coverUrl = cover;
      pickedCover = null;
    }
  }

  // ───────────────────────────── Portada ─────────────────────────────

  /// Devuelve un mensaje de error o `null` (también si se cancela).
  Future<String?> pickCover() async {
    try {
      final image = await pickPreparedImage(maxSide: Limits.coverMaxSide);
      if (image == null) return null;
      pickedCover = image;
      _notify();
      return null;
    } on ImageException catch (e) {
      return e.message;
    } on Exception {
      return 'No se pudo abrir la galería.';
    }
  }

  void removeCover() {
    pickedCover = null;
    coverUrl = '';
    _notify();
  }

  void setStatus(RecordStatus value) {
    estado = value;
    _notify();
  }

  // ───────────────────────────── Guardar ─────────────────────────────

  /// Guarda el disco. Devuelve un mensaje de error o `null` si todo fue bien.
  Future<String?> save() async {
    if (isSaving) return null;
    isSaving = true;
    _notify();
    try {
      var cover = coverUrl;
      final picked = pickedCover;
      if (picked != null) {
        cover = await _bff.uploadCover(picked.bytes, picked.contentType);
      }

      // Los máximos coinciden con los que validan las reglas de Firestore:
      // un dato de Discogs demasiado largo no debe impedir guardar.
      final record = VinylRecord(
        id: _initial?.id ?? '',
        userId: _initial?.userId ?? _userId,
        referencia: referencia,
        artista: _clip(artist.text, 200),
        titulo: _clip(title.text, 200),
        genero: _clip(genre.text, 100),
        anio: _clip(year.text, 10),
        sello: _clip(label.text, 200),
        lugarCompra: _clip(origin.text, 200),
        descripcion: _clip(notes.text, 2000),
        portadaUrl: cover,
        favorito: _initial?.favorito ?? false,
        estado: estado,
        estilos: estilos.take(20).toList(),
        formato: _clip(formato, 100),
        pais: _clip(pais, 60),
        tracklist: tracklist.take(300).toList(),
        listIds: _initial?.listIds ?? const [],
        addedAt: _initial?.addedAt,
        favoritedAt: _initial?.favoritedAt,
      );

      final previous = _initial;
      if (previous == null) {
        await _collection.add(record);
      } else {
        await _collection.update(record);
        // La portada anterior, si era nuestra y se ha sustituido, sobra.
        if (previous.portadaUrl != cover) {
          await _collection.purgeMedia(previous);
        }
      }
      pickedCover = null;
      coverUrl = cover;
      return null;
    } on Exception catch (e) {
      debugPrint('Error al guardar el disco: $e');
      return e is BffException
          ? e.userMessage
          : 'No se pudo guardar el disco. Inténtalo de nuevo.';
    } finally {
      isSaving = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    artist.dispose();
    title.dispose();
    genre.dispose();
    year.dispose();
    label.dispose();
    origin.dispose();
    notes.dispose();
    super.dispose();
  }
}
