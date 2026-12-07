part of 'models.dart';

// ------------------------------------------------------------------ audit

/// What a staff member did with research data.
enum AuditAction {
  /// Downloaded one file of a session.
  downloadFile,

  /// Downloaded a dataset ZIP of one or more sessions.
  exportDataset;

  String get label => switch (this) {
        AuditAction.downloadFile => 'Descarga de archivo',
        AuditAction.exportDataset => 'Exportación de dataset',
      };
}

/// One entry of the data-access audit log. Written by the web platform before
/// each download; only admins read it and nobody edits or deletes it (see
/// firebase/firestore.rules).
class AuditEntry {
  AuditEntry({
    this.id = '',
    required this.actorUid,
    required this.atMs,
    required this.action,
    this.sessions = const [],
    this.files = const [],
    this.summary = '',
  });

  /// Upper bounds kept by the security rules.
  static const maxSessions = 2000;
  static const maxFiles = 50;
  static const maxSummaryLength = 500;

  final String id;
  final String actorUid;
  final int atMs;
  final AuditAction action;

  /// Sessions involved, as `childId/sessionId`.
  final List<String> sessions;

  /// File names (one download) or the kinds of content exported.
  final List<String> files;

  /// Human-readable detail: filters used, size.
  final String summary;

  static String sessionKey(RecordingSession s) => '${s.childId}/${s.id}';

  factory AuditEntry.fromMap(String id, Map<String, dynamic> m) => AuditEntry(
        id: id,
        actorUid: m['actorUid'] as String? ?? '',
        atMs: _ms(m['atMs']),
        action: AuditAction.values.asNameMap()[m['action']] ??
            AuditAction.downloadFile,
        sessions: List<String>.from(m['sessions'] as List? ?? const []),
        files: List<String>.from(m['files'] as List? ?? const []),
        summary: m['summary'] as String? ?? '',
      );

  Map<String, dynamic> toMap() => {
        'actorUid': actorUid,
        'atMs': atMs,
        'action': action.name,
        'sessions': sessions,
        'files': files,
        'summary': summary,
      };
}
