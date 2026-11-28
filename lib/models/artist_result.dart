/// Artista devuelto por la búsqueda de Discogs (vía BFF).
class ArtistResult {
  final int id;
  final String name;

  const ArtistResult({required this.id, required this.name});

  factory ArtistResult.fromJson(Map<String, dynamic> j) =>
      ArtistResult(id: (j['id'] as num).toInt(), name: j['name'] as String);
}
