// Moves the free text of sessions recorded before 2026-12-07 (context comment
// and note texts) out of the research-visible places into the session's
// notes/main document, which only linked tutors and admins read:
//  - the session document (`context.comment`, `events[].note`), and
//  - the uploaded events.csv, where notes were written as `note:<text>`.
//
// Dry run by default: it only reports what it would change. Pass --apply to
// write. Safe to run twice.
//
// Usage (from firebase/), with Application Default Credentials:
//   node admin/move-session-notes.mjs --project kuusense-test [--apply]
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';

const ALLOWED_PROJECTS = { 'kuusense-test': 'kuusense-test.firebasestorage.app' };

const argv = process.argv.slice(2);
const projectId = argv[argv.indexOf('--project') + 1];
const apply = argv.includes('--apply');
if (!ALLOWED_PROJECTS[projectId]) {
  console.error(`--project must be one of: ${Object.keys(ALLOWED_PROJECTS).join(', ')}`);
  process.exit(1);
}

initializeApp({
  credential: applicationDefault(),
  projectId,
  storageBucket: ALLOWED_PROJECTS[projectId],
});
const db = getFirestore();
const bucket = getStorage().bucket();

// `host_epoch_ms,device_ms,note:<text>` → `host_epoch_ms,device_ms,note`.
const NOTE_LINE = /^(\d+,[^,]*,note):.*$/;

let sessions = 0;
let withText = 0;
let files = 0;
for (const snap of (await db.collectionGroup('sessions').get()).docs) {
  sessions++;
  const s = snap.data();
  const comment = (s.context?.comment ?? '').trim();
  const events = s.events ?? [];
  const notes = events
    .filter((e) => typeof e.note === 'string' && e.note.trim() !== '')
    .map((e) => ({ atMs: e.atMs, text: e.note }));
  const where = snap.ref.path;

  if (comment || notes.length || events.some((e) => 'note' in e)) {
    withText++;
    console.log(`${where}: ${comment ? 'comment' : 'no comment'}, ${notes.length} note text(s)`);
    if (apply) {
      const notesDoc = snap.ref.collection('notes').doc('main');
      const batch = db.batch();
      const moved = {};
      if (comment) moved.comment = comment;
      if (notes.length) moved.notes = FieldValue.arrayUnion(...notes);
      if (Object.keys(moved).length) batch.set(notesDoc, moved, { merge: true });
      const update = {
        events: events.map(({ atMs, kind }) => ({ atMs, kind })),
      };
      if (s.context && 'comment' in s.context) {
        update['context.comment'] = FieldValue.delete();
      }
      batch.update(snap.ref, update);
      await batch.commit();
    }
  }

  const eventsPath = s.files?.['events.csv'];
  if (!eventsPath) continue;
  const file = bucket.file(eventsPath);
  const [exists] = await file.exists();
  if (!exists) continue;
  const [bytes] = await file.download();
  const lines = bytes.toString('utf8').split('\n');
  const cleaned = lines.map((l) => l.replace(NOTE_LINE, '$1'));
  if (cleaned.some((l, i) => l !== lines[i])) {
    files++;
    console.log(`${eventsPath}: note text in events.csv`);
    if (apply) {
      await file.save(cleaned.join('\n'), { contentType: 'text/csv' });
    }
  }
}

console.log(
  `\n${sessions} sessions checked; ${withText} with free text; ${files} events.csv with note text.` +
    (apply ? ' Moved.' : ' Dry run: nothing changed (use --apply).'),
);
