// KúuSense Cloud Functions: the emails the platform sends, from
// no-reply@kuusense.cl (Hostinger SMTP) with the KúuSense design.
//
// The SMTP password lives in Secret Manager (SMTP_PASSWORD), never in the
// repo. In the local emulators nothing is sent: the email is logged instead.
import { createHash } from 'node:crypto';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { logger, setGlobalOptions } from 'firebase-functions';
import { defineSecret } from 'firebase-functions/params';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import nodemailer from 'nodemailer';

import { renderEmail, withSpanish } from './src/emails.js';
import { decide } from './src/throttle.js';

initializeApp();

// Santiago, Chile. Must match `functionsRegion` in
// packages/kuusense_firebase/lib/src/bootstrap.dart.
const REGION = 'southamerica-west1';
setGlobalOptions({ region: REGION });

const smtpPassword = defineSecret('SMTP_PASSWORD');
const SENDER = 'no-reply@kuusense.cl';
const SMTP = { host: 'smtp.hostinger.com', port: 465, secure: true };
const inEmulator = process.env.FUNCTIONS_EMULATOR === 'true';
// Callable from the apps (signed out for "forgot password"), so the endpoint
// is public; each function checks who may use it.
const options = {
  secrets: [smtpPassword], invoker: 'public', maxInstances: 3, timeoutSeconds: 30,
};

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function cleanEmail(raw) {
  const email = typeof raw === 'string' ? raw.trim().toLowerCase() : '';
  if (!EMAIL_RE.test(email) || email.length > 254) {
    throw new HttpsError('invalid-argument', 'invalid email');
  }
  return email;
}

/** Address hash: logs and throttle records never hold the email itself. */
const hashOf = (email) => createHash('sha256').update(email).digest('hex').slice(0, 32);

/** Counts one email to [email]; throws resource-exhausted over the limit. */
async function throttle(email) {
  const ref = getFirestore().collection('mailThrottle').doc(hashOf(email));
  const allowed = await getFirestore().runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const result = decide(snap.exists ? snap.data() : null, Date.now());
    if (result.allowed) tx.set(ref, result.next);
    return result.allowed;
  });
  if (!allowed) throw new HttpsError('resource-exhausted', 'too many emails');
}

let transport;
async function send(kind, { email, name }) {
  const link = withSpanish(await getAuth().generatePasswordResetLink(email));
  const project = process.env.GCLOUD_PROJECT;
  const logo = `https://${project}.web.app/assets/packages/kuusense_ui/assets/brand/logo_horizontal.png`;
  const mail = renderEmail(kind, { email, name, link, logo });
  if (inEmulator) {
    logger.info(`[emulator] ${kind} email to ${email} not sent. Link: ${link}`);
    return;
  }
  transport ??= nodemailer.createTransport({
    ...SMTP,
    auth: { user: SENDER, pass: smtpPassword.value() },
  });
  await transport.sendMail({
    from: { name: 'KúuSense', address: SENDER },
    to: email,
    subject: mail.subject,
    html: mail.html,
    text: mail.text,
  });
  logger.info(`${kind} email sent`, { to: hashOf(email) });
}

/**
 * "¿Olvidaste tu contraseña?" from the apps. Open to anyone (the person is
 * signed out), so it never reveals whether the email has an account.
 */
export const requestPasswordReset = onCall(options, async (req) => {
  const email = cleanEmail(req.data?.email);
  await throttle(email);
  let user;
  try {
    user = await getAuth().getUserByEmail(email);
  } catch (e) {
    if (e.code === 'auth/user-not-found') return { ok: true };
    throw e;
  }
  if (!user.disabled) await send('reset', { email });
  return { ok: true };
});

/**
 * Welcome (new account) or access link again, asked by an admin from the
 * web platform.
 */
export const sendAccountEmail = onCall(options, async (req) => {
  const uid = req.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'sign in first');
  const staff = await getFirestore().collection('staff').doc(uid).get();
  if (!staff.exists || staff.get('role') !== 'admin' || staff.get('active') === false) {
    throw new HttpsError('permission-denied', 'admins only');
  }
  const kind = req.data?.kind;
  if (!['welcome', 'access'].includes(kind)) {
    throw new HttpsError('invalid-argument', 'unknown kind');
  }
  const email = cleanEmail(req.data?.email);
  const name = typeof req.data?.name === 'string' ? req.data.name.slice(0, 60) : '';
  await throttle(email);
  try {
    await getAuth().getUserByEmail(email);
  } catch (e) {
    if (e.code === 'auth/user-not-found') throw new HttpsError('not-found', 'no account');
    throw e;
  }
  await send(kind, { email, name });
  return { ok: true };
});
