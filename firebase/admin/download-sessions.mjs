// Downloads every session of kuusense-cl (metadata + Storage files) into a
// local, git-ignored folder for offline analysis (signal-quality calibration,
// model work). Read-only, except for one auditLog entry, like every research
// download (CLAUDE.md).
//
// Free text (sessions/{id}/notes) is never downloaded. Files already present
// with the same size are skipped, so re-running only fetches new sessions.
//
// Output: <out>/<childId>/<sessionId>/{session.json, raw.csv, sync.csv, ...}
//
// Usage (from firebase/), with Application Default Credentials:
//   node admin/download-sessions.mjs --project kuusense-cl --out ../recordings/kuusense-cl
import { existsSync, mkdirSync, statSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';

const ALLOWED_PROJECTS = { 'kuusense-cl': 'kuusense-cl.firebasestorage.app' };

const args = Object.fromEntries(
  process.argv.slice(2).reduce((acc, a, i, all) => {
    if (a.startsWith('--')) {
      const next = all[i + 1];
      acc.push([a.slice(2), next && !next.startsWith('--') ? next : true]);
    }
    return acc;
  }, []),
);
const { project, out } = args;
if (!project || !out) {
  console.error('Uso: node admin/download-sessions.mjs --project kuusense-cl --out <carpeta>');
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
const root = resolve(out);

const snap = await db.collectionGroup('sessions').get();
const ids = [];
let downloaded = 0;
let skipped = 0;
for (const doc of snap.docs) {
  const s = doc.data();
  const childId = s.childId || doc.ref.parent.parent?.id || 'sin-nna';
  const dir = join(root, childId, doc.id);
  mkdirSync(dir, { recursive: true });
  // Who recorded it is not needed for analysis.
  const { createdByUid, ...meta } = s;
  writeFileSync(join(dir, 'session.json'), JSON.stringify({ id: doc.id, ...meta }, null, 2));
  ids.push(doc.id);
  for (const [name, path] of Object.entries(s.files ?? {})) {
    const file = bucket.file(path);
    const [m] = await file.getMetadata().catch(() => [null]);
    if (!m) {
      console.warn(`  falta en Storage: ${path}`);
      continue;
    }
    const target = join(dir, name);
    if (existsSync(target) && statSync(target).size === Number(m.size)) {
      skipped++;
      continue;
    }
    await file.download({ destination: target });
    downloaded++;
  }
  console.log(`${childId}/${doc.id}  ${s.status}  ${Object.keys(s.files ?? {}).length} archivos`);
}

if (ids.length > 0) {
  await db.collection('auditLog').add({
    actorUid: 'admin-terminal',
    atMs: Date.now(),
    action: 'exportDataset',
    sessions: ids.slice(0, 2000),
    files: [],
    summary: `Descarga local desde terminal (download-sessions.mjs) para análisis: ${ids.length} sesiones.`,
  });
}
console.log(`\n${ids.length} sesiones · ${downloaded} archivos descargados · ${skipped} ya estaban · en ${root}`);
