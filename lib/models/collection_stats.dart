import 'vinyl_record.dart';

class CountEntry {
  final String label;
  final int count;

  const CountEntry(this.label, this.count);
}

/// Estadísticas del "Informe de uso". Se calculan en el cliente sobre la
/// colección ya cargada: sin lecturas extra a Firestore y disponibles offline.
class CollectionStats {
  /// Discos en la colección (los deseados no cuentan).
  final int total;
  final int wishlist;
  final int favorites;
  final int artists;
  final int addedInPeriod;
  final int favoritedInPeriod;
  final List<CountEntry> topArtists;
  final List<CountEntry> topGenres;

  /// Discos por década, de más antigua a más reciente.
  final List<CountEntry> decades;

  const CollectionStats({
    this.total = 0,
    this.wishlist = 0,
    this.favorites = 0,
    this.artists = 0,
    this.addedInPeriod = 0,
    this.favoritedInPeriod = 0,
    this.topArtists = const [],
    this.topGenres = const [],
    this.decades = const [],
  });

  /// [days] acota el periodo de "añadidos" y "favoritos"; `null` = siempre.
  factory CollectionStats.compute(
    List<VinylRecord> records, {
    int? days,
    DateTime? now,
    int top = 5,
  }) {
    final since =
        days == null
            ? null
            : (now ?? DateTime.now()).subtract(Duration(days: days));
    bool inPeriod(DateTime? d) =>
        since == null ? d != null : (d != null && !d.isBefore(since));

    final owned = [for (final r in records) if (!r.isWishlist) r];
    final byArtist = <String, int>{};
    final byGenre = <String, int>{};
    final byDecade = <int, int>{};

    for (final r in owned) {
      final artist = r.artista.trim();
      if (artist.isNotEmpty) byArtist[artist] = (byArtist[artist] ?? 0) + 1;

      final genre = r.genero.trim();
      if (genre.isNotEmpty) byGenre[genre] = (byGenre[genre] ?? 0) + 1;

      final year = r.year;
      if (year != null && year >= 1900 && year <= 2100) {
        final decade = year - year % 10;
        byDecade[decade] = (byDecade[decade] ?? 0) + 1;
      }
    }

    final decadeKeys = byDecade.keys.toList()..sort();

    return CollectionStats(
      total: owned.length,
      wishlist: records.length - owned.length,
      favorites: owned.where((r) => r.favorito).length,
      artists: byArtist.length,
      addedInPeriod:
          since == null
              ? owned.length
              : owned.where((r) => inPeriod(r.addedAt)).length,
      favoritedInPeriod:
          since == null
              ? owned.where((r) => r.favorito).length
              : owned
                  .where((r) => r.favorito && inPeriod(r.favoritedAt))
                  .length,
      topArtists: _top(byArtist, top),
      topGenres: _top(byGenre, top),
      decades: [
        for (final d in decadeKeys) CountEntry('${d}s', byDecade[d]!),
      ],
    );
  }

  static List<CountEntry> _top(Map<String, int> counts, int n) {
    final entries =
        counts.entries.toList()..sort((a, b) {
          final byCount = b.value.compareTo(a.value);
          return byCount != 0
              ? byCount
              : a.key.toLowerCase().compareTo(b.key.toLowerCase());
        });
    return [for (final e in entries.take(n)) CountEntry(e.key, e.value)];
  }
}
