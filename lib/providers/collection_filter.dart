import '../models/vinyl_record.dart';

enum CollectionSort {
  titulo('Título'),
  artista('Artista'),
  anio('Año'),
  recientes('Añadido');

  const CollectionSort(this.label);
  final String label;

  static CollectionSort parse(String? name) => values.firstWhere(
    (v) => v.name == name,
    orElse: () => CollectionSort.titulo,
  );
}

enum CollectionView {
  lista('Lista'),
  cuadricula('Cuadrícula'),
  carrusel('Carrusel');

  const CollectionView(this.label);
  final String label;

  static CollectionView parse(String? name) => values.firstWhere(
    (v) => v.name == name,
    orElse: () => CollectionView.lista,
  );
}

/// Criterios con los que se muestra la colección.
class CollectionQuery {
  final String search;
  final CollectionSort sort;
  final bool ascending;
  final bool favoritesOnly;
  final RecordStatus status;

  /// Id de la lista personalizada por la que se filtra, o `null` para todas.
  final String? listId;

  const CollectionQuery({
    this.search = '',
    this.sort = CollectionSort.titulo,
    this.ascending = true,
    this.favoritesOnly = false,
    this.status = RecordStatus.coleccion,
    this.listId,
  });

  CollectionQuery copyWith({
    String? search,
    CollectionSort? sort,
    bool? ascending,
    bool? favoritesOnly,
    RecordStatus? status,
    String? Function()? listId,
  }) => CollectionQuery(
    search: search ?? this.search,
    sort: sort ?? this.sort,
    ascending: ascending ?? this.ascending,
    favoritesOnly: favoritesOnly ?? this.favoritesOnly,
    status: status ?? this.status,
    listId: listId == null ? this.listId : listId(),
  );

  /// Hay algún filtro activo además del estado (colección / deseados).
  bool get isFiltering =>
      search.trim().isNotEmpty || favoritesOnly || listId != null;
}

const _accents = {
  'á': 'a', 'à': 'a', 'ä': 'a', 'â': 'a', 'ã': 'a', 'å': 'a',
  'é': 'e', 'è': 'e', 'ë': 'e', 'ê': 'e',
  'í': 'i', 'ì': 'i', 'ï': 'i', 'î': 'i',
  'ó': 'o', 'ò': 'o', 'ö': 'o', 'ô': 'o', 'õ': 'o', 'ø': 'o',
  'ú': 'u', 'ù': 'u', 'ü': 'u', 'û': 'u',
  'ñ': 'n', 'ç': 'c',
};

/// Minúsculas y sin acentos, para que "bjork" encuentre "Björk".
String foldText(String input) {
  final lower = input.toLowerCase();
  final out = StringBuffer();
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    out.write(_accents[ch] ?? ch);
  }
  return out.toString();
}

/// Aplica búsqueda, filtros y orden. Función pura: no modifica [all].
List<VinylRecord> applyCollectionQuery(
  List<VinylRecord> all,
  CollectionQuery query,
) {
  final terms =
      foldText(query.search).split(RegExp(r'\s+')).where((t) => t.isNotEmpty);

  final out = [
    for (final r in all)
      if (r.estado == query.status &&
          (!query.favoritesOnly || r.favorito) &&
          (query.listId == null || r.listIds.contains(query.listId)) &&
          _matches(r, terms))
        r,
  ];

  int byText(String a, String b) => foldText(a).compareTo(foldText(b));

  out.sort((a, b) {
    final int result;
    switch (query.sort) {
      case CollectionSort.artista:
        final c = byText(a.artista, b.artista);
        result = c != 0 ? c : byText(a.titulo, b.titulo);
      case CollectionSort.anio:
        // Los discos sin año van siempre al final.
        final ya = a.year, yb = b.year;
        if (ya == null && yb == null) return byText(a.titulo, b.titulo);
        if (ya == null) return 1;
        if (yb == null) return -1;
        final c = ya.compareTo(yb);
        result = c != 0 ? c : byText(a.titulo, b.titulo);
      case CollectionSort.recientes:
        final da = a.addedAt, db = b.addedAt;
        if (da == null && db == null) return byText(a.titulo, b.titulo);
        if (da == null) return 1;
        if (db == null) return -1;
        // "Ascendente" en esta vista significa lo más nuevo primero.
        result = db.compareTo(da);
      case CollectionSort.titulo:
        final c = byText(a.titulo, b.titulo);
        result = c != 0 ? c : byText(a.artista, b.artista);
    }
    return query.ascending ? result : -result;
  });

  return out;
}

bool _matches(VinylRecord r, Iterable<String> terms) {
  if (terms.isEmpty) return true;
  final haystack = foldText(
    '${r.titulo} ${r.artista} ${r.genero} ${r.sello} ${r.anio} '
    '${r.estilos.join(' ')}',
  );
  return terms.every(haystack.contains);
}
