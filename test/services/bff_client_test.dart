import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:waxhub_v3/services/bff_client.dart';

const base = 'https://bff.test';

BffClient clientWith(
  Future<http.Response> Function(http.Request) handler, {
  String? token = 'tok',
}) => BffClient(
  httpClient: MockClient(handler),
  baseUrl: base,
  tokenProvider: () async => token,
);

http.Response json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test('busca artistas enviando el token y la consulta', () async {
    late http.Request seen;
    final client = clientWith((req) async {
      seen = req;
      return json({
        'results': [
          {'id': 4, 'name': 'Kraftwerk'},
        ],
      });
    });

    final artists = await client.searchArtists('  kraft ');

    expect(seen.method, 'GET');
    expect(seen.url.path, '/v1/discogs/artists');
    expect(seen.url.queryParameters['q'], 'kraft');
    expect(seen.headers['Authorization'], 'Bearer tok');
    expect(artists.single.id, 4);
    expect(artists.single.name, 'Kraftwerk');
  });

  test('interpreta la ficha de un lanzamiento con acentos', () async {
    final client = clientWith(
      (req) async => json({
        'id': 9,
        'title': 'Homogénic',
        'artists': ['Björk'],
        'year': '1997',
        'genres': ['Electronic'],
        'styles': ['Trip Hop'],
        'labels': ['One Little Indian'],
        'country': 'UK',
        'formats': ['Vinyl', 'LP'],
        'coverUrl': 'https://i.discogs.com/c.jpg',
        'tracklist': [
          {'position': 'A1', 'title': 'Hunter', 'duration': '4:15'},
        ],
        'discogsUrl': 'https://www.discogs.com/release/9',
      }),
    );

    final d = await client.fetchRelease(9);

    expect(d.title, 'Homogénic');
    expect(d.genre, 'Electronic');
    expect(d.label, 'One Little Indian');
    expect(d.format, 'Vinyl, LP');
    expect(d.tracklist.single.title, 'Hunter');
  });

  test('pide tiendas con coordenadas y radio', () async {
    late Uri url;
    final client = clientWith((req) async {
      url = req.url;
      return json({
        'results': [
          {
            'id': 'node/1',
            'name': 'Discos Paco',
            'lat': 40.4,
            'lng': -3.7,
            'address': ' ',
            'vinyl': true,
          },
        ],
      });
    });

    final shops = await client.nearbyShops(lat: 40.41, lng: -3.7, radius: 5000);

    expect(url.path, '/v1/shops');
    expect(url.queryParameters['radius'], '5000');
    expect(shops.single.name, 'Discos Paco');
    expect(shops.single.vinyl, isTrue);
    expect(shops.single.address, isNull, reason: 'los textos vacíos son null');
  });

  test('traduce el error del BFF', () async {
    final client = clientWith(
      (req) async => json({
        'error': {'code': 'rate_limited', 'message': 'slow down'},
      }, 429),
    );

    await expectLater(
      client.searchArtists('ab'),
      throwsA(
        isA<BffException>()
            .having((e) => e.status, 'status', 429)
            .having((e) => e.code, 'code', 'rate_limited')
            .having((e) => e.userMessage, 'userMessage', contains('Espera')),
      ),
    );
  });

  test('deduce el código cuando el error no es JSON', () async {
    final client = clientWith((req) async => http.Response('nope', 401));
    await expectLater(
      client.searchArtists('ab'),
      throwsA(isA<BffException>().having((e) => e.code, 'code', 'unauthorized')),
    );
  });

  test('convierte los fallos de red en un error propio', () async {
    final client = clientWith(
      (req) async => throw http.ClientException('sin red'),
    );
    await expectLater(
      client.searchArtists('ab'),
      throwsA(isA<BffException>().having((e) => e.code, 'code', 'network')),
    );
    expect(describeError(const BffException(0, 'network', '')), contains('conexión'));
    expect(describeError(StateError('x')), isNotEmpty);
  });

  test('sube una portada como cuerpo binario con su tipo', () async {
    late http.Request seen;
    final client = clientWith((req) async {
      seen = req;
      return json({'url': '$base/v1/media/covers/u1/a.jpg'});
    });
    final bytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 1, 2, 3]);

    final url = await client.uploadCover(bytes, 'image/jpeg');

    expect(seen.method, 'POST');
    expect(seen.url.path, '/v1/media/covers');
    expect(seen.headers['Content-Type'], 'image/jpeg');
    expect(seen.bodyBytes, bytes);
    expect(url, '$base/v1/media/covers/u1/a.jpg');
    expect(client.isOwnMedia(url), isTrue);
  });

  test('el avatar se sube con PUT', () async {
    late http.Request seen;
    final client = clientWith((req) async {
      seen = req;
      return json({'url': '$base/v1/media/avatars/u1/a.png'});
    });
    await client.uploadAvatar(Uint8List(4), 'image/png');
    expect(seen.method, 'PUT');
    expect(seen.url.path, '/v1/media/avatar');
  });

  test('solo borra portadas propias; ignora las de Discogs', () async {
    final calls = <http.Request>[];
    final client = clientWith((req) async {
      calls.add(req);
      return http.Response('', 204);
    });

    await client.deleteCover('https://i.discogs.com/c.jpg');
    await client.deleteCover('');
    expect(calls, isEmpty);

    await client.deleteCover('$base/v1/media/covers/u1/a.jpg');
    expect(calls.single.method, 'DELETE');
    expect(calls.single.url.path, '/v1/media/covers/u1/a.jpg');
  });

  test('una portada guardada con otro dominio se borra en nuestro BFF', () async {
    final calls = <http.Request>[];
    final client = clientWith((req) async {
      calls.add(req);
      return http.Response('', 204);
    });
    const other = 'https://otro-dominio.example/v1/media/covers/u1/b.png';

    expect(client.isOwnMedia(other), isTrue);
    await client.deleteCover(other);

    expect(calls.single.url.toString(), '$base/v1/media/covers/u1/b.png');
  });

  test('no envía cabecera de autorización sin sesión', () async {
    late http.Request seen;
    final client = clientWith((req) async {
      seen = req;
      return json({'results': []});
    }, token: null);
    await client.searchArtists('ab');
    expect(seen.headers.containsKey('Authorization'), isFalse);
  });
}
