part of 'models.dart';

// ------------------------------------------------------------------ tutors

enum TutorType {
  family,
  teacher,
  therapist;

  String get label => switch (this) {
        TutorType.family => 'Familiar',
        TutorType.teacher => 'Docente',
        TutorType.therapist => 'Terapeuta',
      };
}

/// A caregiver account (family member, teacher or therapist), created by an
/// admin from the web platform. The password lives only in Firebase Auth;
/// [email] is copied here so admins can list tutors.
class Tutor {
  Tutor({
    required this.uid,
    required this.displayName,
    required this.type,
    required this.createdAtMs,
    this.email = '',
    this.active = true,
    this.photoPath,
  });

  final String uid;

  /// How the tutor wants to be called in the app.
  final String displayName;
  final TutorType type;
  final int createdAtMs;

  /// Sign-in email (empty for tutors created before it was stored).
  final String email;

  /// A deactivated tutor cannot see or record anything.
  final bool active;

  /// Optional profile photo in Storage ([StoragePaths.tutorPhoto]); only the
  /// tutor and admins can open it.
  final String? photoPath;

  factory Tutor.fromMap(String uid, Map<String, dynamic> m) => Tutor(
        uid: uid,
        displayName: m['displayName'] as String? ?? '',
        type: TutorType.values.asNameMap()[m['type']] ?? TutorType.family,
        createdAtMs: _ms(m['createdAtMs']),
        email: m['email'] as String? ?? '',
        active: m['active'] as bool? ?? true,
        photoPath: m['photoPath'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'displayName': displayName,
        'type': type.name,
        'email': email,
        'active': active,
        if (photoPath != null) 'photoPath': photoPath,
        'createdAtMs': createdAtMs,
      };

  /// What other tutors may see (never the email).
  TutorCard get card => TutorCard(
        uid: uid,
        displayName: displayName,
        type: type,
        photoPath: photoPath,
      );
}

/// The part of a tutor that co-tutors of the same child can see: name, type
/// and photo, never the email. Kept equal to [Tutor] by the repository (the
/// rules reject a card that differs from its tutor doc).
class TutorCard {
  TutorCard({
    required this.uid,
    required this.displayName,
    required this.type,
    this.photoPath,
  });
  final String uid;
  final String displayName;
  final TutorType type;
  final String? photoPath;

  factory TutorCard.fromMap(String uid, Map<String, dynamic> m) => TutorCard(
        uid: uid,
        displayName: m['displayName'] as String? ?? '',
        type: TutorType.values.asNameMap()[m['type']] ?? TutorType.family,
        photoPath: m['photoPath'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'displayName': displayName,
        'type': type.name,
        'photoPath': photoPath,
      };
}
