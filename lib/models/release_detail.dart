import 'track.dart';

/// Ficha completa de un lanzamiento de Discogs (vía BFF).
class ReleaseDetail {
  final int id;
  final String title;
  final List<String> artists;
  final String? year;
  final List<String> genres;
  final List<String> styles;
  final List<String> labels;
  final String? country;
  final List<String> formats;
  final String? coverUrl;
  final List<Track> tracklist;
  final String? discogsUrl;

  const ReleaseDetail({
    required this.id,
    required this.title,
    this.artists = const [],
    this.year,
    this.genres = const [],
    this.styles = const [],
    this.labels = const [],
    this.country,
    this.formats = const [],
    this.coverUrl,
    this.tracklist = const [],
    this.discogsUrl,
  });

  String get genre => genres.isEmpty ? '' : genres.first;
  String get label => labels.isEmpty ? '' : labels.first;
  String get format => formats.join(', ');

  factory ReleaseDetail.fromJson(Map<String, dynamic> j) => ReleaseDetail(
    id: (j['id'] as num).toInt(),
    title: j['title'] as String,
    artists: _strings(j['artists']),
    year: j['year'] as String?,
    genres: _strings(j['genres']),
    styles: _strings(j['styles']),
    labels: _strings(j['labels']),
    country: j['country'] as String?,
    formats: _strings(j['formats']),
    coverUrl: j['coverUrl'] as String?,
    tracklist: Track.listFrom(j['tracklist']),
    discogsUrl: j['discogsUrl'] as String?,
  );

  static List<String> _strings(Object? v) =>
      v is List ? [for (final e in v) if (e is String) e] : const [];
}
