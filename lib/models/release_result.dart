/// Lanzamiento devuelto por la búsqueda de Discogs (vía BFF).
class ReleaseResult {
  final int id;
  final String title;
  final String? year;
  final String? thumb;
  final String? format;
  final String? label;
  final String? country;

  const ReleaseResult({
    required this.id,
    required this.title,
    this.year,
    this.thumb,
    this.format,
    this.label,
    this.country,
  });

  factory ReleaseResult.fromJson(Map<String, dynamic> j) => ReleaseResult(
    id: (j['id'] as num).toInt(),
    title: j['title'] as String,
    year: j['year'] as String?,
    thumb: j['thumb'] as String?,
    format: j['format'] as String?,
    label: j['label'] as String?,
    country: j['country'] as String?,
  );

  /// Línea secundaria para distinguir ediciones: "1981 · EMI · Germany".
  String get subtitle => [
    year,
    label,
    country,
  ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
}
