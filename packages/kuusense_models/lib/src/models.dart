import 'dart:math';

part 'tutors.dart';
part 'staff.dart';
part 'children.dart';
part 'invites.dart';
part 'sessions.dart';
part 'session_context.dart';
part 'signals.dart';
part 'audit.dart';

/// Firestore layout (see firebase/firestore.rules for who can do what):
///
/// ```
/// tutors/{uid}                                 Tutor          the tutor and admins
/// tutors/{uid}/public/card                     TutorCard      any active tutor (get only)
/// staff/{uid}                                  StaffMember    the member and admins
/// children/{childId}                           Child          research-visible, pseudonymous
/// children/{childId}/private/profile           ChildProfile   linked tutors and admins
/// children/{childId}/sessions/{sessionId}      RecordingSession research-visible, no free text
/// children/{childId}/sessions/{sessionId}/notes/main  SessionNotes  linked tutors and admins
/// invites/{code}                               Invite
/// ```
abstract final class Collections {
  static const tutors = 'tutors';
  static const tutorPublic = 'public';
  static const tutorCardDoc = 'card';
  static const staff = 'staff';
  static const children = 'children';
  static const childPrivate = 'private';
  static const childProfileDoc = 'profile';
  static const sessions = 'sessions';
  static const sessionNotes = 'notes';
  static const sessionNotesDoc = 'main';
  static const invites = 'invites';
  static const auditLog = 'auditLog';
}

abstract final class StoragePaths {
  static String sessionDir(String childId, String sessionId) =>
      'children/$childId/sessions/$sessionId';

  /// A tutor's profile photo. A new name on every change, so caches never
  /// show the old one.
  static String tutorPhoto(String uid, int atMs, {bool png = false}) =>
      'tutors/$uid/photo-$atMs.${png ? 'png' : 'jpg'}';

  /// Per-second summary uploaded with each session (see [parseSignalsCsv]).
  static const signalsFile = 'signals.csv';

  /// Signal quality per 10 s window (see [parseQualityCsv]).
  static const qualityFile = 'quality.csv';
}

int _ms(Object? v) => (v as num?)?.toInt() ?? 0;

/// Unambiguous characters only (no 0/O, 1/I).
const _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

String _randomCode(int length, [Random? rng]) {
  final r = rng ?? Random.secure();
  return List.generate(
      length, (_) => _codeAlphabet[r.nextInt(_codeAlphabet.length)]).join();
}
