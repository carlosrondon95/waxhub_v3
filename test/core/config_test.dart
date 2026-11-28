import 'package:flutter_test/flutter_test.dart';
import 'package:waxhub_v3/core/config.dart';

void main() {
  group('AppConfig.resolveBffUrl', () {
    test('BFF_URL manda sobre todo lo demás y pierde la barra final', () {
      expect(
        AppConfig.resolveBffUrl(
          override: 'http://localhost:8888/',
          pageUri: Uri.parse('https://waxhub.example/#/home'),
        ),
        'http://localhost:8888',
      );
    });

    test('la web desplegada usa su propio origen', () {
      expect(
        AppConfig.resolveBffUrl(
          override: '',
          pageUri: Uri.parse('https://discos.midominio.es/#/home/coleccion'),
        ),
        'https://discos.midominio.es',
      );
    });

    test('la web en local usa el sitio publicado', () {
      for (final page in ['http://localhost:51234/#/login', 'http://127.0.0.1:8080/']) {
        expect(
          AppConfig.resolveBffUrl(override: '', pageUri: Uri.parse(page)),
          AppConfig.siteUrl,
        );
      }
    });

    test('el móvil usa el sitio publicado', () {
      expect(AppConfig.resolveBffUrl(override: ''), AppConfig.siteUrl);
    });
  });
}
