import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../core/config.dart';

/// Inicialización compartida de Google Sign-In (solo Android e iOS; en web
/// se usa la ventana emergente de Firebase Auth).
abstract final class GoogleAuth {
  static Future<void>? _init;

  /// Plataformas donde se ofrece "Entrar con Google".
  static bool get isSupported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  /// `initialize` solo puede llamarse una vez por ejecución.
  static Future<void> ensureInitialized() =>
      _init ??= GoogleSignIn.instance.initialize(
        serverClientId: AppConfig.googleServerClientId,
      );

  /// Abre el selector de cuenta y devuelve el ID token de Google.
  static Future<String?> requestIdToken() async {
    await ensureInitialized();
    final account = await GoogleSignIn.instance.authenticate();
    return account.authentication.idToken;
  }

  /// Olvida la cuenta elegida para que el selector vuelva a aparecer.
  static Future<void> signOut() async {
    if (kIsWeb || _init == null) return;
    try {
      await GoogleSignIn.instance.signOut();
    } on Exception {
      // Cerrar sesión en Google es opcional: no debe impedir salir de la app.
    }
  }
}
