// One-off: adds signal quality to sessions uploaded before the phone wrote
// it. For each local copy under --dir (from `make download-sessions`) that
// has quality.csv and quality.json (from `make quality`), uploads quality.csv
// to the session's Storage folder and sets files['quality.csv'] and
// stats.quality on the session document. Nothing else is touched.
//
// Sessions that already have quality.csv are skipped. Uploaded sessions are
// otherwise final; this only adds a file derived from their own raw.csv.
//
// Usage (from firebase/), with Application Default Credentials:
//   node admin/backfill-quality.mjs --project kuusense-cl --dir ../recordings/kuusense-cl [--dry-run]
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { FieldPath, getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';

const ALLOWED_PROJECTS = { 'kuusense-cl': 'kuusense-cl.firebasestorage.app' };
const QUALITY_KEYS = [
  'windows', 'edaGoodPercent', 'edaDoubtfulPercent', 'heartRateGoodPercent',
  'heartRateDoubtfulPercent', 'noDataPercent', 'strongMotionPercent',
];

const args = Object.fromEntries(
  process.argv.slice(2).reduce((acc, a, i, all) => {
    if (a.startsWith('--')) {
      const next = all[i + 1];
      acc.push([a.slice(2), next && !next.startsWith('--') ? next : true]);
    }
    return acc;
  }, []),
);
const { project, dir } = args;
const dryRun = args['dry-run'] === true;
if (!project || !dir) {
  console.error('Uso: node admin/backfill-quality.mjs --project kuusense-cl --dir <carpeta> [--dry-run]');
  process.exit(1);
}
if (!ALLOWED_PROJECTS[project]) {
  console.error(`Proyecto no permitido: ${project}`);
  process.exit(1);
}

initializeApp({
  credential: applicationDefault(),
  projectId: project,
  storageBucket: ALLOWED_PROJECTS[project],
});
const db = getFirestore();
const bucket = getStorage().bucket();
const root = resolve(dir);

let updated = 0;
let skipped = 0;
for (const childId of readdirSync(root, { withFileTypes: true }).filter((d) => d.isDirectory()).map((d) => d.name)) {
  for (const sessionId of readdirSync(join(root, childId), { withFileTypes: true }).filter((d) => d.isDirectory()).map((d) => d.name)) {
    const folder = join(root, childId, sessionId);
    const csv = join(folder, 'quality.csv');
    const summary = join(folder, 'quality.json');
    if (!existsSync(csv) || !existsSync(summary)) {
      console.warn(`${childId}/${sessionId}: falta quality.csv o quality.json (corre make quality)`);
      skipped++;
      continue;
    }
    const ref = db.doc(`children/${childId}/sessions/${sessionId}`);
    const snap = await ref.get();
    if (!snap.exists) {
      console.warn(`${childId}/${sessionId}: la sesión no existe en ${project}`);
      skipped++;
      continue;
    }
    const s = snap.data();
    if (s.files?.['quality.csv']) {
      console.log(`${childId}/${sessionId}: ya tiene calidad, se omite`);
      skipped++;
      continue;
    }
    const q = JSON.parse(readFileSync(summary, 'utf8'));
    const quality = Object.fromEntries(QUALITY_KEYS.map((k) => [k, Number(q[k] ?? 0)]));
    const path = `children/${childId}/sessions/${sessionId}/quality.csv`;
    console.log(`${childId}/${sessionId}: EDA buena ${quality.edaGoodPercent} %, pulso bueno ${quality.heartRateGoodPercent} %${dryRun ? ' (simulación)' : ''}`);
    if (dryRun) continue;
    await bucket.upload(csv, { destination: path, contentType: 'text/csv' });
    // FieldPath: the file name has a dot, which a dotted path would split.
    await ref.update(new FieldPath('files', 'quality.csv'), path, new FieldPath('stats', 'quality'), quality);
    updated++;
  }
}
console.log(`\n${updated} sesiones actualizadas · ${skipped} omitidas${dryRun ? ' · simulación, no se escribió nada' : ''}`);
