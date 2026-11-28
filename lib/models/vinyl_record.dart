import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/image_proxy.dart';
import 'track.dart';

/// Un disco puede estar en la colección o en la lista de deseados.
enum RecordStatus {
  coleccion,
  deseado;

  static RecordStatus parse(Object? raw) =>
      raw == 'deseado' ? RecordStatus.deseado : RecordStatus.coleccion;
}

class VinylRecord {
  final String id;
  final String userId;

  /// Id del lanzamiento en Discogs; vacío si el disco se añadió a mano.
  final String referencia;
  final String artista;
  final String titulo;
  final String genero;
  final String anio;
  final String sello;
  final String lugarCompra;
  final String descripcion;
  final String portadaUrl;
  final bool favorito;
  final RecordStatus estado;
  final List<String> estilos;
  final String formato;
  final String pais;
  final List<Track> tracklist;

  /// Ids de las listas personalizadas a las que pertenece.
  final List<String> listIds;
  final DateTime? addedAt;
  final DateTime? favoritedAt;
  final DateTime? updatedAt;

  const VinylRecord({
    required this.id,
    required this.userId,
    required this.artista,
    required this.titulo,
    this.referencia = '',
    this.genero = '',
    this.anio = '',
    this.sello = '',
    this.lugarCompra = '',
    this.descripcion = '',
    this.portadaUrl = '',
    this.favorito = false,
    this.estado = RecordStatus.coleccion,
    this.estilos = const [],
    this.formato = '',
    this.pais = '',
    this.tracklist = const [],
    this.listIds = const [],
    this.addedAt,
    this.favoritedAt,
    this.updatedAt,
  });

  bool get isWishlist => estado == RecordStatus.deseado;
  bool get hasDiscogs => referencia.isNotEmpty;
  int? get year => int.tryParse(anio.trim());

  VinylRecord copyWith({
    String? id,
    String? referencia,
    String? artista,
    String? titulo,
    String? genero,
    String? anio,
    String? sello,
    String? lugarCompra,
    String? descripcion,
    String? portadaUrl,
    bool? favorito,
    RecordStatus? estado,
    List<String>? estilos,
    String? formato,
    String? pais,
    List<Track>? tracklist,
    List<String>? listIds,
  }) => VinylRecord(
    id: id ?? this.id,
    userId: userId,
    referencia: referencia ?? this.referencia,
    artista: artista ?? this.artista,
    titulo: titulo ?? this.titulo,
    genero: genero ?? this.genero,
    anio: anio ?? this.anio,
    sello: sello ?? this.sello,
    lugarCompra: lugarCompra ?? this.lugarCompra,
    descripcion: descripcion ?? this.descripcion,
    portadaUrl: portadaUrl ?? this.portadaUrl,
    favorito: favorito ?? this.favorito,
    estado: estado ?? this.estado,
    estilos: estilos ?? this.estilos,
    formato: formato ?? this.formato,
    pais: pais ?? this.pais,
    tracklist: tracklist ?? this.tracklist,
    listIds: listIds ?? this.listIds,
    addedAt: addedAt,
    favoritedAt: favoritedAt,
    updatedAt: updatedAt,
  );

  /// Contenido que el usuario puede editar (sin dueño ni fechas).
  Map<String, dynamic> _content() => {
    'referencia': referencia,
    'artista': artista,
    'titulo': titulo,
    'genero': genero,
    'anio': anio,
    'sello': sello,
    'lugarCompra': lugarCompra,
    'descripcion': descripcion,
    'portadaUrl': portadaUrl,
    'estado': estado.name,
    'estilos': estilos,
    'formato': formato,
    'pais': pais,
    'tracklist': [for (final t in tracklist) t.toMap()],
    'listIds': listIds,
  };

  /// Documento completo para dar de alta un disco.
  Map<String, dynamic> toCreateMap() => {
    ..._content(),
    'userId': userId,
    'favorito': favorito,
    'favoritedAt': favorito ? FieldValue.serverTimestamp() : null,
    'addedAt': FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
  };

  /// Cambios parciales al editar: no toca dueño, favorito ni fecha de alta.
  Map<String, dynamic> toUpdateMap() => {
    ..._content(),
    'updatedAt': FieldValue.serverTimestamp(),
  };

  /// Documento idéntico al original, para deshacer un borrado.
  Map<String, dynamic> toRestoreMap() => {
    ..._content(),
    'userId': userId,
    'favorito': favorito,
    'favoritedAt': _stamp(favoritedAt),
    'addedAt': _stamp(addedAt) ?? FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
  };

  factory VinylRecord.fromDoc(DocumentSnapshot doc) {
    final data =
        doc.data() as Map<String, dynamic>? ?? const <String, dynamic>{};
    // Mientras una escritura no llega al servidor, sus marcas de tiempo son
    // nulas; se estima "ahora" para que el disco recién añadido ordene bien.
    return VinylRecord.fromMap(
      doc.id,
      data,
      pendingSince: doc.metadata.hasPendingWrites ? DateTime.now() : null,
    );
  }

  factory VinylRecord.fromMap(
    String id,
    Map<String, dynamic> data, {
    DateTime? pendingSince,
  }) {
    return VinylRecord(
      id: id,
      userId: _text(data['userId']),
      referencia: _text(data['referencia']),
      artista: _text(data['artista']),
      titulo: _text(data['titulo']),
      genero: _text(data['genero']),
      anio: _text(data['anio']),
      sello: _text(data['sello']),
      lugarCompra: _text(data['lugarCompra']),
      descripcion: _text(data['descripcion']),
      portadaUrl: normalizeCoverUrl(data['portadaUrl'] as String?),
      favorito: data['favorito'] as bool? ?? false,
      estado: RecordStatus.parse(data['estado']),
      estilos: _strings(data['estilos']),
      formato: _text(data['formato']),
      pais: _text(data['pais']),
      tracklist: Track.listFrom(data['tracklist']),
      listIds: _strings(data['listIds']),
      // Los documentos antiguos solo tienen `timestamp`.
      addedAt:
          _date(data['addedAt']) ?? _date(data['timestamp']) ?? pendingSince,
      favoritedAt: _date(data['favoritedAt']),
      updatedAt: _date(data['updatedAt']),
    );
  }

  static String _text(Object? v) => v is String ? v : (v?.toString() ?? '');

  static List<String> _strings(Object? v) =>
      v is List ? [for (final e in v) if (e is String) e] : const [];

  static DateTime? _date(Object? v) {
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    return null;
  }

  static Timestamp? _stamp(DateTime? d) =>
      d == null ? null : Timestamp.fromDate(d);
}
