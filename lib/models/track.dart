/// Una pista del tracklist de un disco.
class Track {
  final String position;
  final String title;
  final String duration;

  const Track({required this.title, this.position = '', this.duration = ''});

  factory Track.fromMap(Map<String, dynamic> m) => Track(
    position: m['position'] as String? ?? '',
    title: m['title'] as String? ?? '',
    duration: m['duration'] as String? ?? '',
  );

  Map<String, dynamic> toMap() => {
    'position': position,
    'title': title,
    'duration': duration,
  };

  /// Convierte una lista dinámica (Firestore o JSON) ignorando entradas rotas.
  static List<Track> listFrom(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final e in raw)
        if (e is Map) Track.fromMap(Map<String, dynamic>.from(e)),
    ];
  }
}
