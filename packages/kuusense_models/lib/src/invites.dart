part of 'models.dart';

// ------------------------------------------------------------------ invites

/// Single-use code a linked tutor shares so another tutor can join a child.
class Invite {
  Invite({
    required this.code,
    required this.childId,
    required this.createdByUid,
    required this.createdAtMs,
    required this.expiresAtMs,
  });

  static const validFor = Duration(hours: 48);
  static const codeLength = 6;

  final String code;
  final String childId;
  final String createdByUid;
  final int createdAtMs;
  final int expiresAtMs;

  bool isExpired([DateTime? now]) =>
      (now ?? DateTime.now()).millisecondsSinceEpoch >= expiresAtMs;

  factory Invite.fromMap(String code, Map<String, dynamic> m) => Invite(
        code: code,
        childId: m['childId'] as String? ?? '',
        createdByUid: m['createdByUid'] as String? ?? '',
        createdAtMs: _ms(m['createdAtMs']),
        expiresAtMs: _ms(m['expiresAtMs']),
      );

  Map<String, dynamic> toMap() => {
        'childId': childId,
        'createdByUid': createdByUid,
        'createdAtMs': createdAtMs,
        'expiresAtMs': expiresAtMs,
      };

  static String generateCode([Random? rng]) => _randomCode(codeLength, rng);

  /// Uppercases and strips anything outside the code alphabet.
  static String normalize(String input) =>
      input.toUpperCase().replaceAll(RegExp('[^$_codeAlphabet]'), '');
}
