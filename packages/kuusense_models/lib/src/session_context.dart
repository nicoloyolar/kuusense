part of 'models.dart';

/// Where a session took place.
enum SessionPlace {
  home,
  school,
  therapy,
  other;

  String get label => switch (this) {
        SessionPlace.home => 'Casa',
        SessionPlace.school => 'Colegio',
        SessionPlace.therapy => 'Terapia',
        SessionPlace.other => 'Otro',
      };
}

/// What the child was mainly doing during a session.
enum SessionActivity {
  freePlay,
  classwork,
  meal,
  transition,
  therapy,
  rest,
  other;

  String get label => switch (this) {
        SessionActivity.freePlay => 'Juego libre',
        SessionActivity.classwork => 'Clase o tarea',
        SessionActivity.meal => 'Comida',
        SessionActivity.transition => 'Transición',
        SessionActivity.therapy => 'Sesión de terapia',
        SessionActivity.rest => 'Descanso',
        SessionActivity.other => 'Otra',
      };
}

/// Context of a session, filled in by the tutor when recording starts. Every
/// field is optional so the tutor can skip it. No personal data: only kinds.
class SessionContext {
  const SessionContext({
    this.place,
    this.activity,
    this.present = const [],
    this.comment,
  });

  static const commentMaxLength = 500;

  final SessionPlace? place;
  final SessionActivity? activity;

  /// Kinds of tutors present during the session.
  final List<TutorType> present;

  /// Free text from the tutor: where the sensor was worn, circumstances…
  /// Never stored on the session document: it goes to [SessionNotes], which
  /// researchers cannot read (it may contain names).
  final String? comment;

  bool get isEmpty =>
      place == null &&
      activity == null &&
      present.isEmpty &&
      (comment ?? '').isEmpty;

  factory SessionContext.fromMap(Map<String, dynamic> m) => SessionContext(
        place: SessionPlace.values.asNameMap()[m['place']],
        activity: SessionActivity.values.asNameMap()[m['activity']],
        present: [
          for (final t in (m['present'] as List? ?? const []))
            if (TutorType.values.asNameMap()[t] case final type?) type,
        ],
      );

  SessionContext withComment(String? comment) => SessionContext(
      place: place, activity: activity, present: present, comment: comment);

  /// Research-visible fields only; [comment] goes to [SessionNotes].
  Map<String, dynamic> toMap() => {
        'place': place?.name,
        'activity': activity?.name,
        'present': [for (final t in present) t.name],
      };
}

/// A behavior or event the tutor can mark with one tap while recording.
/// These are the labels the AI team trains on.
class BehaviorMarker {
  const BehaviorMarker(this.id, this.label);

  /// Stable identifier stored with the event; never rename an existing id.
  final String id;
  final String label;
}

/// Markers offered in the app.
///
/// PROVISIONAL list until the client's therapists define the official one
/// (open question in docs/REQUISITOS.md). Adding markers is safe; ids already
/// used in recorded sessions must keep their meaning.
abstract final class BehaviorCatalog {
  static const noteId = 'note';

  static const markers = [
    BehaviorMarker('restless', 'Inquietud'),
    BehaviorMarker('coversEars', 'Se tapa los oídos'),
    BehaviorMarker('repetitiveMovement', 'Movimientos repetitivos'),
    BehaviorMarker('crying', 'Llanto'),
    BehaviorMarker('crisisStart', 'Inicio de crisis'),
    BehaviorMarker('crisisEnd', 'Fin de crisis'),
    BehaviorMarker('strategyApplied', 'Se aplicó estrategia'),
    BehaviorMarker('calmed', 'Se calmó'),
  ];

  /// Display label for a stored event kind (unknown ids are shown as is).
  static String labelOf(String id) => id == noteId
      ? 'Nota'
      : markers
          .firstWhere((m) => m.id == id, orElse: () => BehaviorMarker(id, id))
          .label;
}

/// One marked event in a session. [atMs] is phone time; the same event is
/// also written to the session's `events.csv` with the device clock for
/// alignment with the signals.
class SessionEvent {
  const SessionEvent({required this.atMs, required this.kind, this.note});

  /// Upper bound kept by the security rules.
  static const maxPerSession = 1000;
  static const maxNoteLength = 280;

  final int atMs;

  /// A [BehaviorMarker.id] or [BehaviorCatalog.noteId].
  final String kind;

  /// Free text, only for notes. Kept on the phone and in [SessionNotes];
  /// never on the session document or in the uploaded files.
  final String? note;

  String get label => kind == BehaviorCatalog.noteId
      ? (note ?? '')
      : BehaviorCatalog.labelOf(kind);

  factory SessionEvent.fromMap(Map<String, dynamic> m) => SessionEvent(
        atMs: _ms(m['atMs']),
        kind: m['kind'] as String? ?? '',
        note: m['note'] as String?,
      );

  SessionEvent withNote(String? note) =>
      SessionEvent(atMs: atMs, kind: kind, note: note);

  /// Research-visible fields only (the session document).
  Map<String, dynamic> toMap() => {'atMs': atMs, 'kind': kind};

  /// Including the note text, for the phone's own copy (session.json).
  Map<String, dynamic> toLocalMap() => {
        ...toMap(),
        if (note != null) 'note': note,
      };
}

/// One note's text, matched to its [SessionEvent] by [atMs].
class SessionNote {
  const SessionNote({required this.atMs, required this.text});
  final int atMs;
  final String text;

  factory SessionNote.fromMap(Map<String, dynamic> m) =>
      SessionNote(atMs: _ms(m['atMs']), text: m['text'] as String? ?? '');

  Map<String, dynamic> toMap() => {'atMs': atMs, 'text': text};
}

/// A session's free text (context comment and note texts), kept apart from
/// the session document because it may identify the child. Linked tutors and
/// admins read it; researchers never do, and it is never exported.
class SessionNotes {
  const SessionNotes({this.comment, this.notes = const []});

  static const empty = SessionNotes();

  final String? comment;
  final List<SessionNote> notes;

  bool get isEmpty => (comment ?? '').isEmpty && notes.isEmpty;

  factory SessionNotes.fromMap(Map<String, dynamic> m) => SessionNotes(
        comment: m['comment'] as String?,
        notes: [
          for (final n in (m['notes'] as List? ?? const []))
            SessionNote.fromMap(Map<String, dynamic>.from(n as Map)),
        ],
      );

  /// The free text of events marked on the phone.
  static List<SessionNote> ofEvents(Iterable<SessionEvent> events) => [
        for (final e in events)
          if ((e.note ?? '').isNotEmpty)
            SessionNote(atMs: e.atMs, text: e.note!),
      ];
}
