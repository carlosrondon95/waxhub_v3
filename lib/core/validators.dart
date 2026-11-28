import 'constants.dart';

/// Validadores de formulario compartidos. Devuelven el mensaje de error o
/// `null` si el valor es válido.
abstract final class Validators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _username = RegExp(r'^[\p{L}\p{N} ._-]+$', unicode: true);
  static final _year = RegExp(r'^\d{4}$');

  static String? required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Campo requerido' : null;

  static String? email(String? v) {
    final value = v?.trim() ?? '';
    if (value.isEmpty) return 'Campo requerido';
    if (!_email.hasMatch(value)) return 'Email no válido';
    return null;
  }

  static String? password(String? v) {
    if (v == null || v.length < 7) return 'Mínimo 7 caracteres';
    if (!RegExp(r'[A-Z]').hasMatch(v)) return 'Debe incluir una mayúscula';
    if (!RegExp(r'\d').hasMatch(v)) return 'Debe incluir un número';
    return null;
  }

  static String? username(String? v) {
    final value = v?.trim() ?? '';
    if (value.length < Limits.nombreMin) {
      return 'Mínimo ${Limits.nombreMin} caracteres';
    }
    if (value.length > Limits.nombreMax) {
      return 'Máximo ${Limits.nombreMax} caracteres';
    }
    if (!_username.hasMatch(value)) {
      return 'Solo letras, números, espacios, punto, guion y guion bajo';
    }
    return null;
  }

  /// Año opcional: vacío o cuatro dígitos.
  static String? year(String? v) {
    final value = v?.trim() ?? '';
    if (value.isEmpty) return null;
    return _year.hasMatch(value) ? null : 'Año de 4 cifras';
  }
}

/// Clave con la que se reserva un nombre de usuario (id del documento en
/// `usernames`). Debe coincidir con la que calculan las reglas de Firestore.
String usernameKey(String name) => name.trim().toLowerCase();
