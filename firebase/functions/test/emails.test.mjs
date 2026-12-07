import assert from 'node:assert/strict';
import { test } from 'node:test';

import { emailKinds, renderEmail, withSpanish } from '../src/emails.js';
import { decide, LIMITS } from '../src/throttle.js';

const base = {
  email: 'ana@test.cl',
  link: 'https://x.firebaseapp.com/__/auth/action?mode=resetPassword&oobCode=abc',
  logo: 'https://x.web.app/logo.png',
};

test('every kind fills the whole layout, with the link and the brand', () => {
  for (const kind of emailKinds) {
    const { subject, html, text } = renderEmail(kind, { ...base, name: 'Ana' });
    assert.ok(subject.length > 0);
    assert.doesNotMatch(html, /\{\{\w+\}\}/, `${kind}: unfilled placeholder`);
    assert.match(html, /oobCode=abc/);
    assert.match(html, /#1E3A8A/i, `${kind}: brand color from tokens`);
    assert.match(html, /ana@test\.cl/);
    assert.match(text, /oobCode=abc/);
    assert.doesNotMatch(text, /<[a-z]/);
  }
});

test('names and emails are escaped', () => {
  const { html } = renderEmail('welcome', { ...base, name: '<script>x</script>' });
  assert.doesNotMatch(html, /<script>/);
  assert.match(html, /&lt;script&gt;/);
});

test('greets by name when there is one', () => {
  assert.match(renderEmail('welcome', { ...base, name: 'Ana' }).html, /Hola, Ana:/);
  assert.match(renderEmail('welcome', { ...base, name: '' }).html, /Hola:/);
  assert.throws(() => renderEmail('nope', base));
});

test('action links open in Spanish', () => {
  assert.equal(new URL(withSpanish(base.link)).searchParams.get('lang'), 'es');
  assert.equal(new URL(withSpanish(`${base.link}&lang=en`)).searchParams.get('lang'), 'es');
});

test('throttle: a gap between emails and a cap per window', () => {
  const t0 = 1_000_000;
  let r = decide(null, t0);
  assert.ok(r.allowed);
  assert.equal(decide(r.next, t0 + 1000).allowed, false, 'too soon');
  let state = r.next;
  for (let i = 1; i < LIMITS.maxPerWindow; i++) {
    r = decide(state, t0 + i * LIMITS.minGapMs);
    assert.ok(r.allowed, `email ${i + 1}`);
    state = r.next;
  }
  assert.equal(decide(state, t0 + 10 * LIMITS.minGapMs).allowed, false, 'cap reached');
  assert.ok(decide(state, t0 + LIMITS.windowMs).allowed, 'new window');
});
