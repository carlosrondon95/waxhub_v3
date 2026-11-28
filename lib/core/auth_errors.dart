/// Traduce los códigos de error de Firebase Auth a mensajes en español.
String authErrorMessage(String code) {
  switch (code) {
    case 'invalid-email':
      return 'El correo no es válido.';
    case 'user-disabled':
      return 'Esta cuenta está deshabilitada.';
    case 'user-not-found':
    case 'wrong-password':
    case 'invalid-credential':
    case 'invalid-login-credentials':
      return 'Correo o contraseña incorrectos.';
    case 'email-already-in-use':
      return 'Ese correo ya está registrado.';
    case 'weak-password':
      return 'La contraseña es demasiado débil.';
    case 'too-many-requests':
      return 'Demasiados intentos. Espera unos minutos y vuelve a probar.';
    case 'network-request-failed':
      return 'Sin conexión. Comprueba tu red e inténtalo de nuevo.';
    case 'requires-recent-login':
      return 'Por seguridad, vuelve a iniciar sesión para continuar.';
    case 'popup-closed-by-user':
    case 'cancelled-popup-request':
    case 'canceled':
      return 'Inicio de sesión cancelado.';
    case 'popup-blocked':
      return 'El navegador ha bloqueado la ventana de inicio de sesión.';
    case 'account-exists-with-different-credential':
      return 'Ya existe una cuenta con ese correo y otro método de acceso.';
    case 'credential-already-in-use':
      return 'Esas credenciales ya pertenecen a otra cuenta.';
    case 'user-mismatch':
      return 'Las credenciales no corresponden a esta cuenta.';
    case 'operation-not-allowed':
      return 'Este método de acceso no está habilitado.';
    default:
      return 'Ha ocurrido un error. Inténtalo de nuevo.';
  }
}
