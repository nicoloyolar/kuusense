/// Authentication contract used by the login screens of both apps.
///
/// Screens depend only on this interface; each app's `main.dart` passes the
/// Firebase Auth implementation (`FirebaseAuthService`).
abstract interface class AuthService {
  /// Current signed-in user id, or null.
  String? get currentUserId;

  /// Email of the signed-in account, or null.
  String? get currentEmail;

  /// Emits the user id on sign-in and null on sign-out.
  Stream<String?> get userChanges;

  Future<void> signIn({required String email, required String password});

  Future<void> sendPasswordReset({required String email});

  Future<void> signOut();
}

/// Failure reasons the UI knows how to explain. Implementations map their
/// provider-specific errors (e.g. Firebase `auth/wrong-password`) to these.
enum AuthFailureReason {
  invalidCredentials,
  emailAlreadyInUse,
  weakPassword,
  invalidEmail,
  userDisabled,
  tooManyRequests,
  network,
  notConfigured,
  accountNotFound,
  emailNotSent,
  unknown,
}

class AuthFailure implements Exception {
  const AuthFailure(this.reason, [this.detail]);

  final AuthFailureReason reason;
  final String? detail;

  /// User-facing message in Spanish (Chile).
  String get message => switch (reason) {
        AuthFailureReason.invalidCredentials =>
          'Correo o contraseña incorrectos.',
        AuthFailureReason.emailAlreadyInUse =>
          'Ya existe una cuenta con ese correo.',
        AuthFailureReason.weakPassword => 'La contraseña es muy débil.',
        AuthFailureReason.invalidEmail => 'El correo no es válido.',
        AuthFailureReason.userDisabled => 'Esta cuenta está deshabilitada.',
        AuthFailureReason.tooManyRequests =>
          'Demasiados intentos. Espera un momento e inténtalo de nuevo.',
        AuthFailureReason.network => 'Sin conexión. Revisa tu internet.',
        AuthFailureReason.notConfigured =>
          'El inicio de sesión aún no está disponible.',
        AuthFailureReason.accountNotFound =>
          'No existe una cuenta con ese correo.',
        AuthFailureReason.emailNotSent =>
          'La cuenta se creó, pero no se pudo enviar el correo de bienvenida. '
              'Usa «Reenviar acceso» en unos minutos.',
        AuthFailureReason.unknown =>
          'Ocurrió un error inesperado. Inténtalo de nuevo.',
      };

  @override
  String toString() =>
      'AuthFailure($reason${detail == null ? '' : ': $detail'})';
}
