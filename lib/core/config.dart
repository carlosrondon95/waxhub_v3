import 'package:flutter/foundation.dart';

/// Configuración de la app.
///
/// Por defecto no hay que pasar nada: la app habla con el BFF publicado en
/// Netlify y con el proyecto real de Firebase. Para desarrollo se puede
/// cambiar en compilación:
///
/// ```
/// flutter run --dart-define-from-file=config/dev.json
/// flutter run --dart-define=BFF_URL=http://localhost:8888
/// ```
///
/// Aquí no hay secretos: las credenciales de Discogs viven solo en el BFF.
abstract final class AppConfig {
  static const _bffUrl = String.fromEnvironment('BFF_URL');
  static const _emulatorHost = String.fromEnvironment('EMULATOR_HOST');

  /// Sitio de Netlify que sirve la web y el BFF (`/v1/...`).
  static const siteUrl = 'https://waxhub-app.netlify.app';

  /// Usa los emuladores locales de Auth y Firestore en lugar de producción.
  static const useEmulators = bool.fromEnvironment('USE_EMULATORS');

  /// Host de la máquina de desarrollo visto desde la app. El emulador de
  /// Android llega al PC por 10.0.2.2.
  static String get localHost {
    if (_emulatorHost.isNotEmpty) return _emulatorHost;
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return isAndroid ? '10.0.2.2' : 'localhost';
  }

  /// URL base del BFF, sin barra final.
  ///
  /// - Si se define `BFF_URL`, manda esa.
  /// - La web desplegada usa su propio origen (web y BFF comparten sitio, así
  ///   que funciona igual con un dominio propio).
  /// - En el resto de casos (móvil, o `flutter run` en local) se usa el
  ///   sitio publicado, de modo que no hace falta arrancar nada más.
  static String get bffUrl => resolveBffUrl(
    override: _bffUrl,
    pageUri: kIsWeb ? Uri.base : null,
  );

  @visibleForTesting
  static String resolveBffUrl({required String override, Uri? pageUri}) {
    if (override.isNotEmpty) {
      return override.endsWith('/')
          ? override.substring(0, override.length - 1)
          : override;
    }
    if (pageUri != null && !_isLocalHost(pageUri.host)) return pageUri.origin;
    return siteUrl;
  }

  static bool _isLocalHost(String host) =>
      host.isEmpty || host == 'localhost' || host == '127.0.0.1';

  /// Client ID OAuth de tipo "web" del proyecto Firebase. Es un identificador
  /// público; Google Sign-In lo necesita en Android para emitir el ID token.
  static const googleServerClientId =
      '847614059163-7dm7t9dtkuq58rapamic8fv512n6p74l.apps.googleusercontent.com';

  /// Identificador que se envía a los servidores de teselas de OpenStreetMap.
  static const osmUserAgentPackage = 'com.example.waxhub_v3';
}
