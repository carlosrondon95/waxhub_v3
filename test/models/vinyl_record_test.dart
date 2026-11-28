import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waxhub_v3/models/collection_stats.dart';
import 'package:waxhub_v3/models/track.dart';
import 'package:waxhub_v3/models/vinyl_record.dart';

VinylRecord record({
  String id = 'r',
  String artista = 'Kraftwerk',
  String titulo = 'Computer World',
  String genero = 'Electronic',
  String anio = '1981',
  bool favorito = false,
  RecordStatus estado = RecordStatus.coleccion,
  DateTime? addedAt,
  DateTime? favoritedAt,
}) => VinylRecord(
  id: id,
  userId: 'u1',
  artista: artista,
  titulo: titulo,
  genero: genero,
  anio: anio,
  favorito: favorito,
  estado: estado,
  addedAt: addedAt,
  favoritedAt: favoritedAt,
);

void main() {
  group('VinylRecord.fromMap', () {
    test('lee un documento antiguo sin los campos nuevos', () {
      final created = DateTime(2025, 6, 1);
      final r = VinylRecord.fromMap('abc', {
        'userId': 'u1',
        'referencia': '123',
        'artista': 'Daft Punk',
        'titulo': 'Discovery',
        'genero': 'Electronic',
        'anio': '2001',
        'sello': 'Virgin',
        'portadaUrl': 'https://i.discogs.com/x.jpg',
        'favorito': true,
        'timestamp': Timestamp.fromDate(created),
        'favoritedAt': null,
      });

      expect(r.id, 'abc');
      expect(r.titulo, 'Discovery');
      expect(r.favorito, isTrue);
      expect(r.estado, RecordStatus.coleccion);
      expect(r.tracklist, isEmpty);
      expect(r.listIds, isEmpty);
      expect(r.addedAt, created, reason: 'usa `timestamp` si falta addedAt');
      expect(r.year, 2001);
    });

    test('repara portadas guardadas por versiones anteriores', () {
      final viaProxy = VinylRecord.fromMap('a', {
        'titulo': 'x',
        'portadaUrl':
            'https://europe-west1-waxhub95.cloudfunctions.net/imageProxy'
            '?url=https%3A%2F%2Fi.discogs.com%2Fc.jpg',
      });
      expect(viaProxy.portadaUrl, 'https://i.discogs.com/c.jpg');

      final localPath = VinylRecord.fromMap('b', {
        'titulo': 'x',
        'portadaUrl': '/data/user/0/cache/picked.jpg',
      });
      expect(localPath.portadaUrl, '');
    });

    test('lee la ficha ampliada', () {
      final r = VinylRecord.fromMap('a', {
        'titulo': 'x',
        'estado': 'deseado',
        'estilos': ['Synth-pop', 7],
        'tracklist': [
          {'position': 'A1', 'title': 'Uno', 'duration': '3:00'},
          'basura',
        ],
        'listIds': ['l1'],
      });
      expect(r.isWishlist, isTrue);
      expect(r.estilos, ['Synth-pop']);
      expect(r.tracklist.single.title, 'Uno');
      expect(r.listIds, ['l1']);
    });

    test('estima la fecha de alta mientras la escritura está pendiente', () {
      final now = DateTime(2026, 1, 1);
      final r = VinylRecord.fromMap('a', {'titulo': 'x'}, pendingSince: now);
      expect(r.addedAt, now);
    });
  });

  group('mapas de escritura', () {
    final r = VinylRecord(
      id: 'a',
      userId: 'u1',
      artista: 'A',
      titulo: 'T',
      favorito: true,
      tracklist: const [Track(title: 'Uno', position: 'A1')],
      addedAt: DateTime(2025),
      favoritedAt: DateTime(2025, 2),
    );

    test('editar no toca dueño, favorito ni fecha de alta', () {
      final map = r.toUpdateMap();
      expect(map.containsKey('userId'), isFalse);
      expect(map.containsKey('favorito'), isFalse);
      expect(map.containsKey('addedAt'), isFalse);
      expect(map.containsKey('favoritedAt'), isFalse);
      expect(map['titulo'], 'T');
      expect(map['tracklist'], [
        {'position': 'A1', 'title': 'Uno', 'duration': ''},
      ]);
    });

    test('crear incluye dueño y fechas', () {
      final map = r.toCreateMap();
      expect(map['userId'], 'u1');
      expect(map['estado'], 'coleccion');
      expect(map.containsKey('addedAt'), isTrue);
    });

    test('restaurar conserva las fechas originales', () {
      final map = r.toRestoreMap();
      expect(map['addedAt'], Timestamp.fromDate(DateTime(2025)));
      expect(map['favoritedAt'], Timestamp.fromDate(DateTime(2025, 2)));
    });
  });

  group('CollectionStats', () {
    final now = DateTime(2026, 6, 30);
    final records = [
      record(id: '1', addedAt: now.subtract(const Duration(days: 2))),
      record(
        id: '2',
        titulo: 'Autobahn',
        anio: '1974',
        favorito: true,
        addedAt: now.subtract(const Duration(days: 40)),
        favoritedAt: now.subtract(const Duration(days: 3)),
      ),
      record(
        id: '3',
        artista: 'Björk',
        titulo: 'Homogenic',
        genero: 'Pop',
        anio: '1997',
        addedAt: now.subtract(const Duration(days: 400)),
      ),
      record(id: '4', artista: 'Burial', titulo: 'Untrue', anio: ''),
      record(
        id: '5',
        artista: 'Aphex Twin',
        titulo: 'Syro',
        estado: RecordStatus.deseado,
      ),
    ];

    test('cuenta totales sin incluir los deseados', () {
      final s = CollectionStats.compute(records, now: now);
      expect(s.total, 4);
      expect(s.wishlist, 1);
      expect(s.favorites, 1);
      expect(s.artists, 3);
    });

    test('acota añadidos y favoritos al periodo', () {
      final week = CollectionStats.compute(records, days: 7, now: now);
      expect(week.addedInPeriod, 1);
      expect(week.favoritedInPeriod, 1);

      final year = CollectionStats.compute(records, days: 365, now: now);
      expect(year.addedInPeriod, 2);
    });

    test('ordena los rankings y agrupa por décadas', () {
      final s = CollectionStats.compute(records, now: now);
      expect(s.topArtists.first.label, 'Kraftwerk');
      expect(s.topArtists.first.count, 2);
      expect(s.topGenres.first.label, 'Electronic');
      expect([for (final d in s.decades) d.label], ['1970s', '1980s', '1990s']);
    });

    test('colección vacía', () {
      final s = CollectionStats.compute(const [], days: 7, now: now);
      expect(s.total, 0);
      expect(s.topArtists, isEmpty);
    });
  });
}
