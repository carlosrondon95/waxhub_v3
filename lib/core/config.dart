import 'package:flutter/foundation.dart';

/// Configuración de la app. Los valores se inyectan en compilación:
///
/// ```
/// flutter run --dart-define=BFF_URL=https://mi-bff.workers.dev
/// flutter run --dart-define=USE_EMULATORS=true
/// ```
///
/// Aquí no hay secretos: las credenciales de Discogs viven solo en el BFF.
abstract final class AppConfig {
  static const _bffUrl = String.fromEnvironment('BFF_URL');
  static const _emulatorHost = String.fromEnvironment('EMULATOR_HOST');

  /// Usa los emuladores locales de Auth y Firestore en lugar de producción.
  static const useEmulators = bool.fromEnvironment('USE_EMULATORS');

  /// Host de la máquina de desarrollo visto desde la app. El emulador de
  /// Android llega al PC por 10.0.2.2.
  static String get localHost {
    if (_emulatorHost.isNotEmpty) return _emulatorHost;
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return isAndroid ? '10.0.2.2' : 'localhost';
  }

  /// URL base del BFF, sin barra final. Por defecto, `wrangler dev` en local.
  static String get bffUrl {
    final url = _bffUrl.isNotEmpty ? _bffUrl : 'http://$localHost:8787';
    return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  /// Client ID OAuth de tipo "web" del proyecto Firebase. Es un identificador
  /// público; Google Sign-In lo necesita en Android para emitir el ID token.
  static const googleServerClientId =
      '847614059163-7dm7t9dtkuq58rapamic8fv512n6p74l.apps.googleusercontent.com';

  /// Identificador que se envía a los servidores de teselas de OpenStreetMap.
  static const osmUserAgentPackage = 'com.example.waxhub_v3';
}
