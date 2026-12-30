// Background requests: the ones a timer of the page sends, that no person caused (box/docs/power.md, "Background requests"). They carry
// a mark a host's front door can read, so it does not wake a sleeping VM for them nor count them as use of an awake one: the header
// X-SwarmBox-Background: 1 on a fetch, and the query parameter swarmbox_background=1 on a WebSocket (a browser cannot add a header to
// one). A click, a key, a page load or the tab coming back into view never sends the mark.
//
// A host may answer a background request for a sleeping VM with 503 (and Retry-After): every caller reads that as "no news" and keeps
// what it shows, without an error, a toast or a retry of its own; its timer asks again at its usual pace.
//
// The page also notes when the person last used it (a key, a pointer, a wheel): studio-dock.js polls less often after a while
// without input.

export const BACKGROUND_HEADER = 'X-SwarmBox-Background';
export const BACKGROUND_PARAM = 'swarmbox_background';

/** The fetch options with the background mark added. */
export function backgroundInit(opts = {}) {
  return { ...opts, headers: { ...(opts.headers || {}), [BACKGROUND_HEADER]: '1' } };
}

/** fetch(url, opts) as a background request. */
export function backgroundFetch(url, opts = {}) {
  return fetch(url, backgroundInit(opts));
}

/** A WebSocket (or any) URL with the background mark in its query. */
export function backgroundUrl(url) {
  const s = String(url);
  const hash = s.indexOf('#');
  const base = hash < 0 ? s : s.slice(0, hash);
  const tail = hash < 0 ? '' : s.slice(hash);
  return `${base}${base.includes('?') ? '&' : '?'}${BACKGROUND_PARAM}=1${tail}`;
}

let lastInputAt = Date.now();
let lastGapMs = 0;
let watching = false;
const inputHandlers = [];

/** The person used the page now (the input listeners of watchInput call it). */
export function noteInput(at = Date.now()) {
  lastGapMs = Math.max(0, at - lastInputAt);
  lastInputAt = at;
}

/** For the handlers of watchInput: how long the page had been without input before this one, in ms. */
export function inputGap() {
  return lastGapMs;
}

/** How long, in ms, since the person last used the page (since it loaded, when they have not yet). */
export function idleFor(now = Date.now()) {
  return Math.max(0, now - lastInputAt);
}

/** Notes every key, pointer, touch and wheel of the page (the listeners are added once); onInput(event), when given, is called on
 *  each of them too. */
export function watchInput(onInput = null, doc = typeof document === 'undefined' ? null : document) {
  if (typeof onInput === 'function') inputHandlers.push(onInput);
  if (watching || !doc || typeof doc.addEventListener !== 'function') return;
  watching = true;
  const on = (e) => {
    noteInput();
    for (const fn of inputHandlers) {
      try { fn(e); } catch (_) {}
    }
  };
  for (const type of ['keydown', 'pointerdown', 'wheel', 'touchstart']) doc.addEventListener(type, on, { capture: true, passive: true });
}
