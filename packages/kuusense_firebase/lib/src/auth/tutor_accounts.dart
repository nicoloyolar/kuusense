import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../bootstrap.dart';
import 'account_emails.dart';
import 'auth_service.dart';
import 'firebase_auth_service.dart';

/// Creating someone else's account with the client SDK would sign the admin
/// out, so it runs on a second, throw-away Firebase app. No Cloud Functions
/// needed.
const _secondaryAppName = 'kuusense-accounts';

Future<T> _withSecondaryAuth<T>(
    Future<T> Function(FirebaseAuth auth) action) async {
  final app =
      Firebase.apps.where((a) => a.name == _secondaryAppName).firstOrNull ??
          await Firebase.initializeApp(
              name: _secondaryAppName, options: Firebase.app().options);
  final auth = FirebaseAuth.instanceFor(app: app);
  // The new tutor's sign-in must never be stored in the admin's browser.
  if (kIsWeb) await auth.setPersistence(Persistence.NONE);
  if (KuusenseEnv.useEmulators) {
    await auth.useAuthEmulator(KuusenseEnv.emulatorHost, 9099);
  }
  await auth.setLanguageCode('es');
  try {
    return await action(auth);
  } on FirebaseAuthException catch (e) {
    throw AuthFailure(authFailureReasonFor(e.code), e.code);
  } finally {
    await auth.signOut();
  }
}

/// Creates a sign-in account (tutor or researcher) for [email] with a random
/// password nobody knows; the caller then sends the welcome email (see
/// [AccountEmails]). Test builds use the shared test password instead, so the
/// team can enter any account. Returns the new account's uid.
Future<String> createAccount(String email) => _withSecondaryAuth((auth) async {
      const testPassword = KuusenseEnv.testPassword;
      final cred = await auth.createUserWithEmailAndPassword(
          email: email,
          password: testPassword.isNotEmpty ? testPassword : _randomPassword());
      return cred.user!.uid;
    });

/// Welcome email for an account just created. Not sent in test builds (with
/// the shared password, choosing a new one would lock the team out).
/// Throws [AuthFailure] `emailNotSent` if it fails: the account exists anyway.
Future<void> welcomeNewAccount(String email, {required String name}) async {
  if (KuusenseEnv.testPassword.isNotEmpty) return;
  try {
    await AccountEmails.sendWelcome(email, name: name);
  } catch (e) {
    debugPrint('welcome email failed: $e');
    throw const AuthFailure(AuthFailureReason.emailNotSent);
  }
}

String _randomPassword() {
  const chars =
      'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!#%&*';
  final r = Random.secure();
  return List.generate(32, (_) => chars[r.nextInt(chars.length)]).join();
}
