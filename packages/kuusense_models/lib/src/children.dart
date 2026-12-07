part of 'models.dart';

// ------------------------------------------------------------------ children (NNA)

/// Sensory-processing quadrants of Dunn's model.
enum DunnQuadrant {
  seeking,
  avoiding,
  sensitivity,
  registration;

  String get label => switch (this) {
        DunnQuadrant.seeking => 'Búsqueda sensorial',
        DunnQuadrant.avoiding => 'Evitación sensorial',
        DunnQuadrant.sensitivity => 'Sensibilidad sensorial',
        DunnQuadrant.registration => 'Bajo registro',
      };
}

/// The research-visible, pseudonymous part of a child (NNA). It never holds
/// anything that identifies the child; see [ChildProfile] for that.
class Child {
  Child({
    required this.id,
    required this.code,
    required this.birthYear,
    required this.ownerUid,
    required this.tutorUids,
    required this.consentConfirmedAtMs,
    required this.createdAtMs,
    this.dunnQuadrant,
  });

  final String id;

  /// Pseudonymous code shown to researchers, e.g. `N-4F7Q`.
  final String code;
  final int birthYear;
  final DunnQuadrant? dunnQuadrant;

  /// Tutor who registered the child; the only one who can delete it or
  /// unlink other tutors.
  final String ownerUid;

  /// Every linked tutor, including [ownerUid].
  final List<String> tutorUids;

  /// When the registering tutor confirmed they have the caregiver's consent.
  final int consentConfirmedAtMs;
  final int createdAtMs;

  /// Age in whole years as of [now], from the birth year only (±1 year).
  int approximateAge([DateTime? now]) =>
      (now ?? DateTime.now()).year - birthYear;

  factory Child.fromMap(String id, Map<String, dynamic> m) => Child(
        id: id,
        code: m['code'] as String? ?? '',
        birthYear: _ms(m['birthYear']),
        dunnQuadrant: DunnQuadrant.values.asNameMap()[m['dunnQuadrant']],
        ownerUid: m['ownerUid'] as String? ?? '',
        tutorUids: List<String>.from(m['tutorUids'] as List? ?? const []),
        consentConfirmedAtMs: _ms(m['consentConfirmedAtMs']),
        createdAtMs: _ms(m['createdAtMs']),
      );

  Map<String, dynamic> toMap() => {
        'code': code,
        'birthYear': birthYear,
        'dunnQuadrant': dunnQuadrant?.name,
        'ownerUid': ownerUid,
        'tutorUids': tutorUids,
        'consentConfirmedAtMs': consentConfirmedAtMs,
        'createdAtMs': createdAtMs,
      };

  static String generateCode([Random? rng]) => 'N-${_randomCode(4, rng)}';
}

/// The private part of a child, visible only to linked tutors and admins.
class ChildProfile {
  ChildProfile(
      {required this.displayName, required this.avatarId, this.birthDate});

  /// Nickname or display name chosen by the tutor.
  final String displayName;

  /// One of the predefined avatars bundled with the app (no photos).
  final String avatarId;

  /// Full date of birth as `YYYY-MM-DD` (a calendar date, not an instant, so
  /// it has no time zone). Private: researchers only see [Child.birthYear].
  /// Null for children registered before it existed.
  final String? birthDate;

  /// [birthDate] parsed, or null when missing or malformed.
  DateTime? get birthDateValue => parseBirthDate(birthDate);

  /// Exact age in whole years as of [now], or null without [birthDate].
  int? exactAge([DateTime? now]) {
    final b = birthDateValue;
    if (b == null) return null;
    final n = now ?? DateTime.now();
    final hadBirthday =
        n.month > b.month || (n.month == b.month && n.day >= b.day);
    return n.year - b.year - (hadBirthday ? 0 : 1);
  }

  static String formatBirthDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime? parseBirthDate(String? s) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s ?? '');
    if (m == null) return null;
    final d = DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    // Reject impossible dates such as 2020-02-31 (DateTime rolls them over).
    return formatBirthDate(d) == s ? d : null;
  }

  factory ChildProfile.fromMap(Map<String, dynamic> m) => ChildProfile(
        displayName: m['displayName'] as String? ?? '',
        avatarId: m['avatarId'] as String? ?? '',
        birthDate: m['birthDate'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'displayName': displayName,
        'avatarId': avatarId,
        if (birthDate != null) 'birthDate': birthDate,
      };
}
