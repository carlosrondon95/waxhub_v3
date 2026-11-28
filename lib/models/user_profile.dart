import '../core/constants.dart';

/// Datos de la cuenta que muestra la pantalla de perfil.
class UserProfile {
  final String uid;
  final String email;
  final String nombre;
  final int nombreCambioCount;
  final String? avatarUrl;

  /// La cuenta entra con Google: no tiene contraseña que cambiar.
  final bool isGoogle;

  const UserProfile({
    required this.uid,
    required this.email,
    required this.nombre,
    this.nombreCambioCount = 0,
    this.avatarUrl,
    this.isGoogle = false,
  });

  int get remainingNameChanges =>
      (Limits.maxNameChanges - nombreCambioCount).clamp(0, Limits.maxNameChanges);
}
