part of 'models.dart';

// ------------------------------------------------------------------ staff

enum StaffRole {
  researcher,
  admin;

  String get label => switch (this) {
        StaffRole.researcher => 'Investigador/a',
        StaffRole.admin => 'Administrador/a',
      };
}

/// Research team / KúuSense admin. Researchers are created by an admin in
/// the web platform; admins only with admin tooling (`make staff`).
class StaffMember {
  StaffMember({
    required this.uid,
    required this.role,
    this.displayName = '',
    this.email = '',
    this.active = true,
    this.createdAtMs = 0,
  });
  final String uid;
  final StaffRole role;

  /// Empty for older staff docs created with only a role.
  final String displayName;
  final String email;

  /// A deactivated member cannot use the web platform or read research data.
  final bool active;
  final int createdAtMs;

  factory StaffMember.fromMap(String uid, Map<String, dynamic> m) =>
      StaffMember(
        uid: uid,
        role: StaffRole.values.asNameMap()[m['role']] ?? StaffRole.researcher,
        displayName: m['displayName'] as String? ?? '',
        email: m['email'] as String? ?? '',
        active: m['active'] as bool? ?? true,
        createdAtMs: _ms(m['createdAtMs']),
      );

  bool get isAdmin => role == StaffRole.admin;

  Map<String, dynamic> toMap() => {
        'role': role.name,
        'displayName': displayName,
        'email': email,
        'active': active,
        'createdAtMs': createdAtMs,
      };
}
