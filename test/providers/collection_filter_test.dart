import 'package:flutter_test/flutter_test.dart';
import 'package:waxhub_v3/models/vinyl_record.dart';
import 'package:waxhub_v3/providers/collection_filter.dart';

VinylRecord r(
  String id,
  String artista,
  String titulo, {
  String anio = '',
  String genero = '',
  bool favorito = false,
  RecordStatus estado = RecordStatus.coleccion,
  List<String> listIds = const [],
  DateTime? addedAt,
}) => VinylRecord(
  id: id,
  userId: 'u',
  artista: artista,
  titulo: titulo,
  anio: anio,
  genero: genero,
  favorito: favorito,
  estado: estado,
  listIds: listIds,
  addedAt: addedAt,
);

List<String> ids(List<VinylRecord> list) => [for (final x in list) x.id];

void main() {
  final all = [
    r('1', 'Kraftwerk', 'Computer World', anio: '1981', genero: 'Electronic'),
    r(
      '2',
      'Björk',
      'Homogenic',
      anio: '1997',
      favorito: true,
      listIds: ['l1'],
      addedAt: DateTime(2026, 3),
    ),
    r('3', 'Burial', 'Untrue', addedAt: DateTime(2026, 5)),
    r('4', 'aphex twin', 'Syro', anio: '2014', estado: RecordStatus.deseado),
    r('5', 'Kraftwerk', 'Autobahn', anio: '1974', addedAt: DateTime(2026, 1)),
  ];

  test('foldText ignora mayúsculas y acentos', () {
    expect(foldText('BJÖRK Ñandú'), 'bjork nandu');
  });

  test('por defecto muestra solo la colección, ordenada por título', () {
    final out = applyCollectionQuery(all, const CollectionQuery());
    expect(ids(out), ['5', '1', '2', '3']);
  });

  test('el estado separa colección y deseados', () {
    final out = applyCollectionQuery(
      all,
      const CollectionQuery(status: RecordStatus.deseado),
    );
    expect(ids(out), ['4']);
  });

  test('la búsqueda ignora acentos y combina varias palabras', () {
    expect(
      ids(applyCollectionQuery(all, const CollectionQuery(search: 'bjork'))),
      ['2'],
    );
    expect(
      ids(
        applyCollectionQuery(
          all,
          const CollectionQuery(search: 'kraftwerk auto'),
        ),
      ),
      ['5'],
    );
    expect(
      ids(applyCollectionQuery(all, const CollectionQuery(search: '1981'))),
      ['1'],
    );
    expect(
      applyCollectionQuery(all, const CollectionQuery(search: 'zzz')),
      isEmpty,
    );
  });

  test('filtra por favoritos y por lista', () {
    expect(
      ids(applyCollectionQuery(all, const CollectionQuery(favoritesOnly: true))),
      ['2'],
    );
    expect(
      ids(applyCollectionQuery(all, const CollectionQuery(listId: 'l1'))),
      ['2'],
    );
    expect(
      applyCollectionQuery(all, const CollectionQuery(listId: 'otra')),
      isEmpty,
    );
  });

  test('ordena por artista y, a igualdad, por título', () {
    final out = applyCollectionQuery(
      all,
      const CollectionQuery(sort: CollectionSort.artista),
    );
    expect(ids(out), ['2', '3', '5', '1']);
  });

  test('ordena el año como número y deja al final los que no lo tienen', () {
    final asc = applyCollectionQuery(
      all,
      const CollectionQuery(sort: CollectionSort.anio),
    );
    expect(ids(asc), ['5', '1', '2', '3']);

    final desc = applyCollectionQuery(
      all,
      const CollectionQuery(sort: CollectionSort.anio, ascending: false),
    );
    expect(ids(desc), ['2', '1', '5', '3']);
  });

  test('"Añadido" pone primero lo más reciente', () {
    final out = applyCollectionQuery(
      all,
      const CollectionQuery(sort: CollectionSort.recientes),
    );
    expect(ids(out), ['3', '2', '5', '1']);
  });

  test('copyWith puede quitar el filtro de lista', () {
    const q = CollectionQuery(listId: 'l1', search: 'x');
    expect(q.copyWith(listId: () => null).listId, isNull);
    expect(q.copyWith(search: 'y').listId, 'l1');
    expect(q.isFiltering, isTrue);
    expect(const CollectionQuery().isFiltering, isFalse);
  });

  test('no modifica la lista original', () {
    final copy = [...all];
    applyCollectionQuery(all, const CollectionQuery(sort: CollectionSort.anio));
    expect(ids(all), ids(copy));
  });
}
