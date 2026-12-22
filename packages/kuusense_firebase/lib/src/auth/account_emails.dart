import 'package:cloud_functions/cloud_functions.dart';

import '../bootstrap.dart';
import 'auth_service.dart';

/// Account emails (welcome, access link, forgot password). They are sent by
/// the KúuSense email service (Cloud Functions in `firebase/functions`) from
/// no-reply@kuusense.cl with the KúuSense design, not by Firebase Auth.
abstract final class AccountEmails {
  /// "¿Olvidaste tu contraseña?". Succeeds whether or not the email has an
  /// account, so the screen never reveals it.
  static Future<void> requestPasswordReset(String email) =>
      _call('requestPasswordReset', {'email': email.trim()});

  /// Welcome to a new account, with the link to choose a password. Admin only.
  static Future<void> sendWelcome(String email, {String? name}) => _call(
      'sendAccountEmail',
      {'email': email.trim(), 'kind': 'welcome', 'name': name ?? ''});

  /// The link to choose a password, again. Admin only.
  static Future<void> sendAccess(String email, {String? name}) => _call(
      'sendAccountEmail',
      {'email': email.trim(), 'kind': 'access', 'name': name ?? ''});

  static Future<void> _call(String name, Map<String, Object?> data) async {
    try {
      await kuusenseFunctions.httpsCallable(name).call(data);
    } on FirebaseFunctionsException catch (e) {
      throw AuthFailure(_reasonFor(e.code), '${e.code}: ${e.message}');
    }
  }

  static AuthFailureReason _reasonFor(String code) => switch (code) {
        'resource-exhausted' => AuthFailureReason.tooManyRequests,
        'unavailable' || 'deadline-exceeded' => AuthFailureReason.network,
        'invalid-argument' => AuthFailureReason.invalidEmail,
        'not-found' => AuthFailureReason.accountNotFound,
        _ => AuthFailureReason.unknown,
      };
}
