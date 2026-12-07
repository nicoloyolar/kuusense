// The emails KúuSense sends, in Spanish (Chile). Every one uses the shared
// layout (shared/email/layout.html), so they all look the same.
import { layout } from './layout.generated.js';

const escape = (s) => String(s)
  .replaceAll('&', '&amp;')
  .replaceAll('<', '&lt;')
  .replaceAll('>', '&gt;')
  .replaceAll('"', '&quot;')
  .replaceAll("'", '&#39;');

// Firebase password links expire after 1 hour and work once.
const LINK_NOTE = 'El enlace vence en <strong>1 hora</strong> y sirve una sola vez.';

/** Email kinds. Text in HTML may use <strong>; values are escaped. */
const KINDS = {
  // An admin created the account.
  welcome: ({ email, name }) => ({
    subject: 'Te damos la bienvenida a KúuSense',
    preheader: 'Elige tu contraseña para entrar a KúuSense.',
    eyebrow: 'Bienvenida',
    title: 'Te damos la bienvenida',
    greeting: name ? `Hola, ${escape(name)}:` : 'Hola:',
    intro: `Se creó tu cuenta de KúuSense con el correo <strong>${escape(email)}</strong>. `
      + 'Para entrar, solo falta que elijas tu contraseña.',
    button: 'Elegir mi contraseña',
    note: `${LINK_NOTE} Si vence, entra a KúuSense, toca «¿Olvidaste tu contraseña?» `
      + 'y escribe este mismo correo.',
  }),
  // An admin sent the access link again.
  access: ({ email, name }) => ({
    subject: 'Tu acceso a KúuSense',
    preheader: 'Elige tu contraseña para entrar a KúuSense.',
    eyebrow: 'Tu acceso',
    title: 'Elige tu contraseña',
    greeting: name ? `Hola, ${escape(name)}:` : 'Hola:',
    intro: `Te enviamos un enlace para elegir la contraseña de tu cuenta <strong>${escape(email)}</strong> `
      + 'y entrar a KúuSense.',
    button: 'Elegir mi contraseña',
    note: `${LINK_NOTE} Si no esperabas este correo, ignóralo: tu cuenta sigue igual.`,
  }),
  // The person asked for it ("¿Olvidaste tu contraseña?").
  reset: ({ email }) => ({
    subject: 'Elige tu nueva contraseña',
    preheader: 'Recibimos una solicitud para cambiar tu contraseña.',
    eyebrow: 'Recuperar acceso',
    title: 'Elige tu nueva contraseña',
    greeting: 'Hola:',
    intro: `Recibimos una solicitud para cambiar la contraseña de tu cuenta <strong>${escape(email)}</strong>.`,
    button: 'Elegir nueva contraseña',
    note: `${LINK_NOTE} Si no lo pediste, ignora este correo: tu contraseña no cambia.`,
  }),
};

export const emailKinds = Object.keys(KINDS);

/**
 * Builds one email. [link] is the Firebase action link; [logo] the absolute
 * URL of the logo image.
 * @returns {{subject: string, html: string, text: string}}
 */
export function renderEmail(kind, { email, name, link, logo }) {
  const build = KINDS[kind];
  if (!build) throw new Error(`unknown email kind: ${kind}`);
  const c = build({ email, name: name?.trim() || '' });
  const values = { ...c, subject: escape(c.subject), link: escape(link), logo: escape(logo) };
  const html = layout.replace(/\{\{(\w+)\}\}/g, (m, k) => {
    if (!(k in values)) throw new Error(`unfilled placeholder ${m}`);
    return values[k];
  });
  const plain = (s) => s.replace(/<[^>]+>/g, '').replaceAll('&amp;', '&');
  const text = [
    plain(c.greeting),
    '',
    plain(c.intro),
    '',
    `${c.button}: ${link}`,
    '',
    plain(c.note),
    '',
    'KúuSense · kuusense.cl',
  ].join('\n');
  return { subject: c.subject, html, text };
}

/** Firebase action links open a page that follows the `lang` parameter. */
export function withSpanish(link) {
  const url = new URL(link);
  url.searchParams.set('lang', 'es');
  return url.toString();
}
