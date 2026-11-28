import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../core/auth_errors.dart';
import '../services/google_auth.dart';
import '../services/user_service.dart';

enum AuthStatus {
  /// Firebase aún no ha dicho si hay sesión (arranque).
  unknown,
  signedOut,

  /// Sesión iniciada pero con el correo sin verificar.
  unverified,
  signedIn,
}

/// Estado de la sesión. El router se redibuja con cada cambio.
class AuthProvider extends ChangeNotifier {
  AuthProvider({FirebaseAuth? auth, UserService? users})
    : _auth = auth ?? FirebaseAuth.instance,
      _users = users ?? UserService() {
    _sub = _auth.userChanges().listen(_onUser);
  }

  final FirebaseAuth _auth;
  final UserService _users;
  late final StreamSubscription<User?> _sub;

  AuthStatus _status = AuthStatus.unknown;
  bool _isLoading = false;

  /// Mientras dura un alta o un acceso no se publica el cambio de sesión,
  /// para que el router no navegue antes de terminar de preparar el perfil.
  bool _holdStatus = false;

  AuthStatus get status => _status;
  bool get isLoading => _isLoading;
  User? get currentUser => _auth.currentUser;
  bool get isAuthenticated => _status == AuthStatus.signedIn;

  static AuthStatus _statusOf(User? user) {
    if (user == null) return AuthStatus.signedOut;
    return user.emailVerified ? AuthStatus.signedIn : AuthStatus.unverified;
  }

  void _onUser(User? user) {
    if (_holdStatus) return;
    _status = _statusOf(user);
    notifyListeners();
  }

  /// Ejecuta una operación de acceso mostrando carga y traduciendo errores.
  Future<String?> _run(Future<String?> Function() action) async {
    _isLoading = true;
    _holdStatus = true;
    notifyListeners();
    try {
      return await action();
    } on FirebaseAuthException catch (e) {
      return authErrorMessage(e.code);
    } on GoogleSignInException catch (e) {
      return e.code == GoogleSignInExceptionCode.canceled
          ? 'Inicio de sesión cancelado.'
          : 'No se pudo iniciar sesión con Google.';
    } on NameTakenException {
      return 'Ese nombre ya está en uso.';
    } on Exception catch (e) {
      debugPrint('Auth: $e');
      return 'Ha ocurrido un error. Inténtalo de nuevo.';
    } finally {
      _isLoading = false;
      _holdStatus = false;
      _status = _statusOf(_auth.currentUser);
      notifyListeners();
    }
  }

  /// Completa el perfil tras entrar; un fallo aquí no debe impedir el acceso.
  Future<void> _ensureProfile() async {
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      await _users.ensureProfile(user);
    } on Exception catch (e) {
      debugPrint('No se pudo preparar el perfil: $e');
    }
  }

  /* ───────────── Acceso con e-mail ───────────── */

  /// [remember] solo aplica en web: decide si la sesión sobrevive al cierre
  /// del navegador. En móvil la sesión siempre se conserva.
  Future<String?> signIn(
    String email,
    String password, {
    bool remember = true,
  }) => _run(() async {
    if (kIsWeb) {
      await _auth.setPersistence(
        remember ? Persistence.LOCAL : Persistence.SESSION,
      );
    }
    await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await _ensureProfile();
    return null;
  });

  /* ───────────── Acceso con Google ───────────── */

  Future<String?> signInWithGoogle() => _run(() async {
    if (kIsWeb) {
      await _auth.signInWithPopup(GoogleAuthProvider());
    } else {
      final idToken = await GoogleAuth.requestIdToken();
      await _auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
    }
    await _ensureProfile();
    return null;
  });

  /* ───────────── Registro ───────────── */

  Future<String?> register(String name, String email, String password) =>
      _run(() async {
        if (!await _users.isNameAvailable(name)) {
          return 'Ese nombre ya está en uso.';
        }
        final cred = await _auth.createUserWithEmailAndPassword(
          email: email.trim(),
          password: password,
        );
        final user = cred.user!;
        try {
          await _users.createProfile(user.uid, name);
        } on NameTakenException {
          // Otra persona reservó el nombre entre la comprobación y el alta.
          await user.delete();
          rethrow;
        }
        await user.updateDisplayName(name.trim());
        await user.sendEmailVerification();
        return null;
      });

  /* ───────────── Verificación y contraseña ───────────── */

  Future<String?> resendEmailVerification() async {
    final user = _auth.currentUser;
    if (user == null || user.emailVerified) {
      return 'No hay ningún correo pendiente de verificar.';
    }
    try {
      await user.sendEmailVerification();
      return null;
    } on FirebaseAuthException catch (e) {
      return authErrorMessage(e.code);
    }
  }

  /// Vuelve a consultar a Firebase si el correo ya está verificado.
  Future<bool> refreshEmailVerified() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    try {
      await user.reload();
      final fresh = _auth.currentUser;
      if (fresh != null && fresh.emailVerified) {
        // Renueva el token para que el BFF vea el correo como verificado.
        await fresh.getIdToken(true);
      }
    } on FirebaseAuthException catch (e) {
      debugPrint('No se pudo recargar el usuario: ${e.code}');
    }
    _status = _statusOf(_auth.currentUser);
    notifyListeners();
    return _status == AuthStatus.signedIn;
  }

  Future<String?> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
      return null;
    } on FirebaseAuthException catch (e) {
      return authErrorMessage(e.code);
    }
  }

  /* ───────────── Salida ───────────── */

  Future<void> logout() async {
    await GoogleAuth.signOut();
    await _auth.signOut();
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
