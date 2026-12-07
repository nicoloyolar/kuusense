// Limits how many emails one address gets, so the public "forgot password"
// endpoint cannot be used to flood someone's inbox.

export const LIMITS = {
  // At most this many emails per address in a rolling window…
  maxPerWindow: 5,
  windowMs: 60 * 60 * 1000,
  // …and never two closer than this.
  minGapMs: 60 * 1000,
};

/**
 * Decides whether one more email may go to an address, given what was stored
 * for it ([state], or null). Returns the new state to store when allowed.
 */
export function decide(state, nowMs, limits = LIMITS) {
  const fresh = !state || nowMs - state.windowStartMs >= limits.windowMs;
  const s = fresh ? { windowStartMs: nowMs, count: 0, lastMs: 0 } : state;
  if (!fresh && nowMs - s.lastMs < limits.minGapMs) return { allowed: false };
  if (s.count >= limits.maxPerWindow) return { allowed: false };
  return { allowed: true, next: { windowStartMs: s.windowStartMs, count: s.count + 1, lastMs: nowMs } };
}
