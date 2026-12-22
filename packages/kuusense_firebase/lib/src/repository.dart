import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:kuusense_models/kuusense_models.dart';

import 'auth/account_emails.dart';
import 'auth/tutor_accounts.dart';

/// Why an invite code could not be used.
enum InviteFailureReason { notFound, expired, alreadyLinked }

class InviteFailure implements Exception {
  const InviteFailure(this.reason);
  final InviteFailureReason reason;

  /// User-facing message in Spanish (Chile).
  String get message => switch (reason) {
        InviteFailureReason.notFound => 'El código no existe o ya fue usado.',
        InviteFailureReason.expired => 'El código venció. Pide uno nuevo.',
        InviteFailureReason.alreadyLinked =>
          'Ya estás vinculado/a a este niño/a.',
      };

  @override
  String toString() => 'InviteFailure($reason)';
}

/// All Firestore / Storage access goes through here, so security-rule
/// assumptions live in one place (see firebase/firestore.rules).
class KuusenseRepository {
  KuusenseRepository(
      {FirebaseFirestore? db, FirebaseAuth? auth, FirebaseStorage? storage})
      : db = db ?? FirebaseFirestore.instance,
        auth = auth ?? FirebaseAuth.instance,
        storage = storage ?? FirebaseStorage.instance;

  final FirebaseFirestore db;
  final FirebaseAuth auth;
  final FirebaseStorage storage;

  String get uid => auth.currentUser!.uid;
  int get _now => DateTime.now().millisecondsSinceEpoch;

  CollectionReference<Map<String, dynamic>> get _tutors =>
      db.collection(Collections.tutors);
  DocumentReference<Map<String, dynamic>> _tutorCard(String tutorUid) => _tutors
      .doc(tutorUid)
      .collection(Collections.tutorPublic)
      .doc(Collections.tutorCardDoc);

  /// Updates a tutor doc and its public card together, so co-tutors always
  /// see the current name, type and photo (the rules require them equal).
  Future<void> _updateTutor(String tutorUid, Map<String, dynamic> changes) =>
      db.runTransaction((tx) async {
        final ref = _tutors.doc(tutorUid);
        final snap = await tx.get(ref);
        final merged = Tutor.fromMap(tutorUid, {...?snap.data(), ...changes});
        tx.update(ref, changes);
        tx.set(_tutorCard(tutorUid), merged.card.toMap());
      });
  CollectionReference<Map<String, dynamic>> get _children =>
      db.collection(Collections.children);
  CollectionReference<Map<String, dynamic>> get _invites =>
      db.collection(Collections.invites);
  DocumentReference<Map<String, dynamic>> _profile(String childId) => _children
      .doc(childId)
      .collection(Collections.childPrivate)
      .doc(Collections.childProfileDoc);
  CollectionReference<Map<String, dynamic>> _sessions(String childId) =>
      _children.doc(childId).collection(Collections.sessions);

  DocumentReference<Map<String, dynamic>> _notes(
          String childId, String sessionId) =>
      _sessions(childId)
          .doc(sessionId)
          .collection(Collections.sessionNotes)
          .doc(Collections.sessionNotesDoc);

  // ------------------------------------------------------------ tutor

  /// The signed-in user's tutor profile, or null when an admin has not
  /// created one for this account.
  Stream<Tutor?> watchMyTutorProfile() => _tutors
      .doc(uid)
      .snapshots()
      .map((d) => d.exists ? Tutor.fromMap(d.id, d.data()!) : null);

  /// The tutor edits their own name and type (the rest is admin-only).
  Future<void> saveMyTutorProfile(
          {required String displayName, required TutorType type}) =>
      _updateTutor(uid, {'displayName': displayName.trim(), 'type': type.name});

  /// Public cards (name, type, photo) of the given tutors, e.g. a child's
  /// [Child.tutorUids]. Tutors without a card yet are left out.
  Future<List<TutorCard>> tutorCards(List<String> tutorUids) async {
    final snaps = await Future.wait(tutorUids.map((u) => _tutorCard(u).get()));
    return [
      for (final s in snaps)
        if (s.exists)
          TutorCard.fromMap(s.reference.parent.parent!.id, s.data()!),
    ];
  }

  /// Uploads [bytes] (JPEG or PNG) as the signed-in tutor's profile photo,
  /// replacing the previous one. Resize before calling (about 512 px).
  Future<void> setMyTutorPhoto(Uint8List bytes, {String? previousPath}) async {
    final png = bytes.length > 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
    final path = StoragePaths.tutorPhoto(uid, _now, png: png);
    await storage.ref(path).putData(
        bytes, SettableMetadata(contentType: png ? 'image/png' : 'image/jpeg'));
    await _updateTutor(uid, {'photoPath': path});
    if (previousPath != null) await _deleteQuietly(previousPath);
  }

  /// Removes the signed-in tutor's profile photo.
  Future<void> removeMyTutorPhoto(String path) async {
    await _updateTutor(uid, {'photoPath': null});
    await _deleteQuietly(path);
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      await storage.ref(path).delete();
    } on FirebaseException catch (_) {
      // Already gone; the profile no longer points to it.
    }
  }

  // ------------------------------------------------------------ children (tutor side)

  Stream<List<Child>> watchMyChildren() => _children
      .where('tutorUids', arrayContains: uid)
      .orderBy('createdAtMs', descending: true)
      .snapshots()
      .map((s) => s.docs.map((d) => Child.fromMap(d.id, d.data())).toList());

  Stream<Child?> watchChild(String childId) => _children
      .doc(childId)
      .snapshots()
      .map((d) => d.exists ? Child.fromMap(d.id, d.data()!) : null);

  /// Private profile (nickname, avatar, birth date). Only linked tutors and
  /// admins can read it.
  Stream<ChildProfile?> watchChildProfile(String childId) => _profile(childId)
      .snapshots()
      .map((d) => d.exists ? ChildProfile.fromMap(d.data()!) : null);

  /// Registers a child. A tutor registers it for themself; an admin passes
  /// the owning tutor as [ownerUid]. [consentConfirmed] must be true: whoever
  /// registers confirms they have the caregiver's consent. The full
  /// [birthDate] stays in the private profile; researchers only get its year.
  Future<Child> registerChild({
    required String displayName,
    required String avatarId,
    required DateTime birthDate,
    required bool consentConfirmed,
    DunnQuadrant? dunnQuadrant,
    String? ownerUid,
  }) async {
    if (!consentConfirmed) {
      throw ArgumentError.value(
          consentConfirmed, 'consentConfirmed', 'consent is required');
    }
    final ref = _children.doc();
    final now = _now;
    final child = Child(
      id: ref.id,
      code: Child.generateCode(),
      birthYear: birthDate.year,
      dunnQuadrant: dunnQuadrant,
      ownerUid: ownerUid ?? uid,
      tutorUids: [ownerUid ?? uid],
      consentConfirmedAtMs: now,
      createdAtMs: now,
    );
    final batch = db.batch()
      ..set(ref, child.toMap())
      ..set(_profile(ref.id),
          _profileOf(displayName, avatarId, birthDate).toMap());
    await batch.commit();
    return child;
  }

  /// Saves the child form (profile and private part) in one batch. Linked
  /// tutors and admins.
  Future<void> editChild(
    String childId, {
    required String displayName,
    required String avatarId,
    required DateTime birthDate,
    DunnQuadrant? dunnQuadrant,
  }) async {
    final batch = db.batch()
      ..update(_children.doc(childId),
          {'birthYear': birthDate.year, 'dunnQuadrant': dunnQuadrant?.name})
      ..set(_profile(childId),
          _profileOf(displayName, avatarId, birthDate).toMap());
    await batch.commit();
  }

  ChildProfile _profileOf(
          String displayName, String avatarId, DateTime birthDate) =>
      ChildProfile(
        displayName: displayName.trim(),
        avatarId: avatarId,
        birthDate: ChildProfile.formatBirthDate(birthDate),
      );

  /// The signed-in tutor stops following a child (not allowed for the owner).
  Future<void> leaveChild(String childId) => _children.doc(childId).update({
        'tutorUids': FieldValue.arrayRemove([uid])
      });

  /// Owner only: unlinks another tutor.
  Future<void> unlinkTutor(String childId, String tutorUid) =>
      _children.doc(childId).update({
        'tutorUids': FieldValue.arrayRemove([tutorUid])
      });

  /// Owner or admin. Sessions are research data and stay (pseudonymous)
  /// until the retention policy removes them with admin tooling.
  Future<void> deleteChild(String childId) async {
    final batch = db.batch()
      ..delete(_profile(childId))
      ..delete(_children.doc(childId));
    await batch.commit();
  }

  // ------------------------------------------------------------ invites

  /// Creates a single-use code another tutor can enter to join [childId].
  Future<Invite> createInvite(String childId) async {
    final now = _now;
    // A code collision is rejected by the rules (create never overwrites):
    // retry with a fresh code.
    for (var attempt = 0;; attempt++) {
      final invite = Invite(
        code: Invite.generateCode(),
        childId: childId,
        createdByUid: uid,
        createdAtMs: now,
        expiresAtMs: now + Invite.validFor.inMilliseconds,
      );
      try {
        await _invites.doc(invite.code).set(invite.toMap());
        return invite;
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied' || attempt >= 2) rethrow;
      }
    }
  }

  /// Links the signed-in tutor to the invite's child and consumes the code.
  /// Returns the child id. Throws [InviteFailure] for unknown, expired or
  /// redundant codes.
  Future<String> acceptInvite(String rawCode) async {
    final code = Invite.normalize(rawCode);
    if (code.length != Invite.codeLength) {
      throw const InviteFailure(InviteFailureReason.notFound);
    }
    final snap = await _invites.doc(code).get();
    if (!snap.exists) throw const InviteFailure(InviteFailureReason.notFound);
    final invite = Invite.fromMap(code, snap.data()!);
    if (invite.isExpired()) {
      throw const InviteFailure(InviteFailureReason.expired);
    }

    final batch = db.batch()
      ..update(_children.doc(invite.childId), {
        'tutorUids': FieldValue.arrayUnion([uid]),
        'lastInviteCode': code,
      })
      ..delete(_invites.doc(code));
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      // The only legitimate denial left is a tutor who is already linked.
      if (e.code == 'permission-denied') {
        throw const InviteFailure(InviteFailureReason.alreadyLinked);
      }
      rethrow;
    }
    return invite.childId;
  }

  // ------------------------------------------------------------ admin (web)

  /// Every tutor, newest first. Admin only.
  Stream<List<Tutor>> watchAllTutors() => _tutors
      .orderBy('createdAtMs', descending: true)
      .snapshots()
      .map((s) => s.docs.map((d) => Tutor.fromMap(d.id, d.data())).toList());

  /// Private profile (nickname, avatar) of every child, by child id. Admin only.
  Stream<Map<String, ChildProfile>> watchAllChildProfiles() =>
      db.collectionGroup(Collections.childPrivate).snapshots().map((s) => {
            for (final d in s.docs)
              if (d.id == Collections.childProfileDoc &&
                  d.reference.parent.parent != null)
                d.reference.parent.parent!.id: ChildProfile.fromMap(d.data()),
          });

  /// Creates the sign-in account and the tutor profile. The tutor gets an
  /// email to choose their own password. Admin only. Throws `AuthFailure`
  /// (e.g. the email already has an account).
  Future<Tutor> createTutor({
    required String email,
    required String displayName,
    required TutorType type,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final newUid = await createAccount(cleanEmail);
    final tutor = Tutor(
      uid: newUid,
      displayName: displayName.trim(),
      type: type,
      createdAtMs: _now,
      email: cleanEmail,
    );
    final batch = db.batch()
      ..set(_tutors.doc(newUid), tutor.toMap())
      ..set(_tutorCard(newUid), tutor.card.toMap());
    await batch.commit();
    await welcomeNewAccount(cleanEmail, name: tutor.displayName);
    return tutor;
  }

  /// Admin only. The sign-in email itself is not changed here.
  Future<void> updateTutor(String tutorUid,
          {required String displayName, required TutorType type}) =>
      _updateTutor(
          tutorUid, {'displayName': displayName.trim(), 'type': type.name});

  /// Admin only. A deactivated tutor keeps their links but cannot see or
  /// record anything until reactivated.
  Future<void> setTutorActive(String tutorUid, bool active) =>
      _tutors.doc(tutorUid).update({'active': active});

  /// Sends the "choose your password" email again. Admin only.
  Future<void> resendTutorAccess(String email, {String? name}) =>
      AccountEmails.sendAccess(email, name: name);

  /// Admin only: sets which tutors follow a child and who owns it (the owner
  /// is always kept in [tutorUids]).
  Future<void> setChildTutors(String childId,
          {required String ownerUid, required List<String> tutorUids}) =>
      _children.doc(childId).update({
        'ownerUid': ownerUid,
        'tutorUids': {ownerUid, ...tutorUids}.toList(),
      });

  // ------------------------------------------------------------ staff (web)

  /// Every staff member (admins and researchers). Admin only.
  Stream<List<StaffMember>> watchStaff() =>
      db.collection(Collections.staff).snapshots().map(
          (s) => [for (final d in s.docs) StaffMember.fromMap(d.id, d.data())]);

  /// Admin only: creates a researcher's sign-in account (they get an email to
  /// choose their password) and grants web access.
  Future<StaffMember> createResearcher(
      {required String email, required String displayName}) async {
    final cleanEmail = email.trim().toLowerCase();
    final newUid = await createAccount(cleanEmail);
    final member = StaffMember(
      uid: newUid,
      role: StaffRole.researcher,
      displayName: displayName.trim(),
      email: cleanEmail,
      createdAtMs: _now,
    );
    await db.collection(Collections.staff).doc(newUid).set(member.toMap());
    await welcomeNewAccount(cleanEmail, name: member.displayName);
    return member;
  }

  /// Admin only, researchers only.
  Future<void> updateResearcher(String staffUid,
          {required String displayName}) =>
      db
          .collection(Collections.staff)
          .doc(staffUid)
          .update({'displayName': displayName.trim()});

  /// Admin only, researchers only. A deactivated researcher keeps their
  /// account but cannot enter the platform until reactivated.
  Future<void> setResearcherActive(String staffUid, bool active) =>
      db.collection(Collections.staff).doc(staffUid).update({'active': active});

  /// Sends the "choose your password" email again (any account).
  Future<void> resendAccessEmail(String email, {String? name}) =>
      AccountEmails.sendAccess(email, name: name);

  /// The signed-in user's staff membership, or null for tutors.
  Stream<StaffMember?> watchMyStaffMembership() => db
      .collection(Collections.staff)
      .doc(uid)
      .snapshots()
      .map((d) => d.exists ? StaffMember.fromMap(d.id, d.data()!) : null);

  /// Every child (pseudonymous part only). Staff only.
  Stream<List<Child>> watchAllChildren() => _children
      .orderBy('createdAtMs', descending: true)
      .snapshots()
      .map((s) => s.docs.map((d) => Child.fromMap(d.id, d.data())).toList());

  /// Sessions of every child, newest first. Staff only.
  Stream<List<RecordingSession>> watchAllSessions({int limit = 200}) => db
      .collectionGroup(Collections.sessions)
      .orderBy('startedAtMs', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) =>
          s.docs.map((d) => RecordingSession.fromMap(d.id, d.data())).toList());

  /// One session, live. Staff or linked tutors.
  Stream<RecordingSession?> watchSession(String childId, String sessionId) =>
      _sessions(childId).doc(sessionId).snapshots().map(
          (d) => d.exists ? RecordingSession.fromMap(d.id, d.data()!) : null);

  /// Display URL of a tutor photo. Only for photos: session files are
  /// fetched with [fileBytes], because these URLs never expire and work
  /// without signing in.
  Future<String> photoUrl(String storagePath) =>
      storage.ref(storagePath).getDownloadURL();

  /// Every session of every child, newest first, without the dashboard's
  /// limit (dataset export). Staff only.
  Future<List<RecordingSession>> allSessions() async {
    final s = await db
        .collectionGroup(Collections.sessions)
        .orderBy('startedAtMs', descending: true)
        .get();
    return [for (final d in s.docs) RecordingSession.fromMap(d.id, d.data())];
  }

  /// Contents of a session file (staff only). Null if it does not exist.
  Future<Uint8List?> fileBytes(String storagePath) =>
      storage.ref(storagePath).getData(_maxSessionFileBytes);

  /// Same bound as storage.rules for uploads.
  static const _maxSessionFileBytes = 500 * 1024 * 1024;

  // ------------------------------------------------------------ audit

  /// Records a data access by the signed-in staff member. Called before the
  /// download, so a download that cannot be logged does not happen.
  Future<void> logAudit(AuditAction action,
          {List<String> sessions = const [],
          List<String> files = const [],
          String summary = ''}) =>
      db.collection(Collections.auditLog).add(AuditEntry(
            actorUid: uid,
            atMs: _now,
            action: action,
            sessions: sessions,
            files: files,
            summary: summary,
          ).toMap());

  /// Latest audit entries, newest first. Admin only.
  Stream<List<AuditEntry>> watchAuditLog({int limit = 1000}) => db
      .collection(Collections.auditLog)
      .orderBy('atMs', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => [for (final d in s.docs) AuditEntry.fromMap(d.id, d.data())]);

  /// Per-second signal summary of a session (staff only, like every session
  /// file). Empty when the session has no `signals.csv`.
  Future<List<SignalPoint>> loadSignals(RecordingSession session) async {
    final path = session.files[StoragePaths.signalsFile];
    if (path == null) return const [];
    final bytes = await storage.ref(path).getData(20 * 1024 * 1024);
    return bytes == null ? const [] : parseSignalsCsv(utf8.decode(bytes));
  }

  /// Signal quality per 10 s window (staff only, like every session file).
  /// Empty when the session has no `quality.csv` (recorded before it existed).
  Future<List<QualityPoint>> loadQuality(RecordingSession session) async {
    final path = session.files[StoragePaths.qualityFile];
    if (path == null) return const [];
    final bytes = await storage.ref(path).getData(20 * 1024 * 1024);
    return bytes == null ? const [] : parseQualityCsv(utf8.decode(bytes));
  }

  // ------------------------------------------------------------ sessions

  Stream<List<RecordingSession>> watchSessions(
          String childId) =>
      _sessions(childId)
          .orderBy('startedAtMs', descending: true)
          .snapshots()
          .map((s) => s.docs
              .map((d) => RecordingSession.fromMap(d.id, d.data()))
              .toList());

  Future<RecordingSession> startSession({
    required String childId,
    required String deviceId,
    String appVersion = '',
    SessionContext context = const SessionContext(),
  }) async {
    final ref = _sessions(childId).doc();
    final s = RecordingSession(
      id: ref.id,
      childId: childId,
      deviceId: deviceId,
      createdByUid: uid,
      startedAtMs: _now,
      status: SessionStatus.recording,
      appVersion: appVersion,
      context: context,
    );
    final comment = context.comment?.trim() ?? '';
    final batch = db.batch()..set(ref, s.toMap());
    if (comment.isNotEmpty) {
      batch.set(_notes(childId, ref.id), {'comment': comment});
    }
    await batch.commit();
    return s;
  }

  /// A session's free text. Linked tutors and admins only (researchers get
  /// a permission error, so never call this for them).
  Stream<SessionNotes> watchSessionNotes(String childId, String sessionId) =>
      _notes(childId, sessionId).snapshots().map((d) =>
          d.exists ? SessionNotes.fromMap(d.data()!) : SessionNotes.empty);

  /// Saves every note text of a session again (upload time), in case a live
  /// write was lost offline. Keeps the context comment.
  Future<void> saveSessionNotes(
      String childId, String sessionId, List<SessionNote> notes) async {
    if (notes.isEmpty) return;
    await _notes(childId, sessionId).set({
      'notes': [for (final n in notes) n.toMap()]
    }, SetOptions(merge: true));
  }

  Future<void> pushLive(String childId, String sessionId, LiveSnapshot live) =>
      _sessions(childId).doc(sessionId).update({'live': live.toMap()});

  /// Appends an event as soon as it is marked, so other tutors see it live.
  /// A note's text goes to the session's notes, not to the session.
  Future<void> addSessionEvent(
      String childId, String sessionId, SessionEvent event) async {
    final batch = db.batch()
      ..update(_sessions(childId).doc(sessionId), {
        'events': FieldValue.arrayUnion([event.toMap()]),
      });
    if ((event.note ?? '').isNotEmpty) {
      batch.set(
          _notes(childId, sessionId),
          {
            'notes': FieldValue.arrayUnion(
                [SessionNote(atMs: event.atMs, text: event.note!).toMap()]),
          },
          SetOptions(merge: true));
    }
    await batch.commit();
  }

  Future<void> removeSessionEvent(
      String childId, String sessionId, SessionEvent event) async {
    final batch = db.batch()
      ..update(_sessions(childId).doc(sessionId), {
        'events': FieldValue.arrayRemove([event.toMap()]),
      });
    if ((event.note ?? '').isNotEmpty) {
      batch.set(
          _notes(childId, sessionId),
          {
            'notes': FieldValue.arrayRemove(
                [SessionNote(atMs: event.atMs, text: event.note!).toMap()]),
          },
          SetOptions(merge: true));
    }
    await batch.commit();
  }

  Future<void> updateSession(
          String childId, String sessionId, Map<String, Object?> fields) =>
      _sessions(childId).doc(sessionId).update(fields);

  Reference sessionFileRef(String childId, String sessionId, String fileName) =>
      storage.ref('${StoragePaths.sessionDir(childId, sessionId)}/$fileName');
}
