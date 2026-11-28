import 'package:flutter_test/flutter_test.dart';
import 'package:waxhub_v3/core/config.dart';
import 'package:waxhub_v3/core/image_proxy.dart';

void main() {
  const discogs = 'https://i.discogs.com/abc/cover.jpeg';

  group('normalizeCoverUrl', () {
    test('devuelve vacío para nulos, vacíos y rutas locales', () {
      expect(normalizeCoverUrl(null), '');
      expect(normalizeCoverUrl('   '), '');
      expect(normalizeCoverUrl('/data/user/0/cache/image.jpg'), '');
      expect(normalizeCoverUrl(r'C:\Users\x\foto.png'), '');
      expect(normalizeCoverUrl('blob:http://localhost/1234'), '');
    });

    test('deshace el antiguo proxy de Cloud Functions', () {
      final old =
          'https://europe-west1-waxhub95.cloudfunctions.net/imageProxy'
          '?url=${Uri.encodeComponent(discogs)}';
      expect(normalizeCoverUrl(old), discogs);
    });

    test('descarta enlaces a Firebase Storage, que ya no existe', () {
      expect(
        normalizeCoverUrl(
          'https://firebasestorage.googleapis.com/v0/b/x/o/covers%2Fa.jpg',
        ),
        '',
      );
    });

    test('fuerza https salvo en hosts de desarrollo', () {
      expect(
        normalizeCoverUrl('http://i.discogs.com/a.jpg'),
        'https://i.discogs.com/a.jpg',
      );
      expect(
        normalizeCoverUrl('http://localhost:8787/v1/media/covers/u/a.jpg'),
        'http://localhost:8787/v1/media/covers/u/a.jpg',
      );
    });
  });

  group('proxiedImage', () {
    test('en móvil devuelve la URL directa', () {
      expect(proxiedImage(discogs, isWeb: false), discogs);
    });

    test('en web pasa las imágenes de Discogs por el BFF', () {
      final url = proxiedImage(discogs, isWeb: true);
      expect(url, startsWith('${AppConfig.bffUrl}/v1/img?u='));
      expect(Uri.parse(url).queryParameters['u'], discogs);
    });

    test('en web no vuelve a pasar por el proxy las imágenes propias', () {
      const own = 'https://bff.example.dev/v1/media/covers/u/a.jpg';
      expect(proxiedImage(own, isWeb: true), own);
    });

    test('devuelve vacío si no hay portada utilizable', () {
      expect(proxiedImage('', isWeb: true), '');
      expect(proxiedImage('/ruta/local.jpg', isWeb: false), '');
    });
  });
}
