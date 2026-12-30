// boxFetch(url, init): fetch for what a person asked of the box, which does not get lost while the box is away (box/docs/web-terminal.md
// "When the box does not answer"). It takes and returns what fetch does; the callers do not know of the wait.
//
//   - After a quiet spell, or with a connection in doubt, it first asks the box for a sign of life (GET /gateway/v1) and sends the
//     action only once there is one. Meanwhile the connection card shows, names what waits, and offers Cancel.
//   - An answer counts only when it is the box's: the door of the box puts X-SwarmBox-Instance on each one (box/container/gateway/door.mjs). Anything else (no network, a
//     proxy's error, a sign-in page) is "the box did not answer", whoever wrote it.
//   - An action whose answer did not come is sent again. Its name is in its body (`request.id`) and the block it was asked of keeps it on disk, so it is
//     done once.
//   - A cancelled action gets an answer too, made here ({ error: 'action_cancelled' }), so each caller words it as any refusal.
//   - Changes to the same address go one after the other, in the order they were made: the last value chosen is the one that stays.
//
// Three requests do not fit it, and each has its own way:
//   - boxNow(url, init): what means something only now (a key, an interrupt, a look at a link under the pointer). It goes at once or not
//     at all: a Ctrl+C kept for a box that sleeps would stop whatever runs when it wakes.
//   - boxReady(what): an upload that a route or another server reads by itself (an image, a recording) waits for the box first, and is
//     then sent once by its caller.
//   - A timer's request is backgroundFetch's (background.js): it never waits here.
//
// The Studio's other pages and the file viewer reach these through box-host.js.
// Before initBoxCalls (a page with no card to tell of the wait) boxFetch and boxNow are fetch.

import { t } from './i18n.js';
import { state } from './state.js';
import { boxInDoubt, setCallsWaiting } from './connection.js';

const FRESH_MS = 5000;       // heard from the box this recently: the action goes at once
const WATCH_MS = 3000;       // an action without an answer for this long: is the box still there?
const LATE_MS = 2000;        // the box is back: how long the first request may still bring its answer
const HEALTH_MS = 20000;     // one sign of life may take this long: a front door may hold it while a machine wakes
const HEDGE_MS = 2000;       // no answer yet: a second request beside it, as the first may be stuck on a dead connection
const STALE_MS = 1000;       // the box is heard while a sign of life has hung for this long: ask again, on a new connection
const NOW_MS = 5000;         // boxNow: later than this is not now
const PAUSES = [500, 1000, 2000, 3000, 5000];

let on = false;
let heardAt = 0;
let onChange = () => {};
const pending = new Set();   // the actions not answered yet: { what, sent, waiting, cancel }
const lanes = new Map();     // address -> the last change on its way there

function fromBox(r) {
  if (!r.headers.get('X-SwarmBox-Instance')) return false;
  heardAt = Date.now();
  return true;
}

// ---- the sign of life: one loop, shared by all that wait ----
let life = null;             // { promise, since, wake }

function boxAnswers(call) {
  if (life) {
    life.calls.add(call);
    return life.promise;
  }
  const me = { since: Date.now(), wake: () => {}, calls: new Set([call]) };
  life = me;
  const loop = async () => {
    for (let n = 0; me.calls.size; n += 1) {   // with everything cancelled, nobody asks
      const ctl = new AbortController();
      const started = Date.now();
      const limit = setTimeout(() => ctl.abort(), HEALTH_MS);
      me.wake = (force) => { if (force || Date.now() - started >= STALE_MS) ctl.abort(); };
      const own = await askLife(ctl.signal);
      clearTimeout(limit);
      ctl.abort();   // the one that hangs, when the other answered
      if (own) return Date.now() - me.since;
      await new Promise((resolve) => {
        const pause = setTimeout(resolve, PAUSES[Math.min(n, PAUSES.length - 1)]);
        me.wake = () => { clearTimeout(pause); resolve(); };
      });
    }
    return 0;
  };
  me.promise = loop().finally(() => { life = null; tell(); });
  tell();
  return me.promise;
}

// Asks once, and once more beside it when the answer is late; true with the first one that is the box's
function askLife(signal) {
  return new Promise((resolve) => {
    let open = 0;
    let hedge = null;
    const ask = async () => {
      open += 1;
      const r = await fetch('/gateway/v1', { cache: 'no-store', signal }).catch(() => null);
      open -= 1;
      const own = Boolean(r) && fromBox(r);
      if (!own && open) return;
      clearTimeout(hedge);
      resolve(own);
    };
    hedge = setTimeout(ask, HEDGE_MS);
    ask();
  });
}

/** When the box was last heard, by any way (ms), 0 before the first. */
export const boxHeardAt = () => heardAt;

// The box was heard by another way (a message of the events socket): what waits asks again now
export function noteBoxHeard() {
  heardAt = Date.now();
  if (life) life.wake(false);
}

// Retry now, on the card
export function retryBoxCalls() {
  if (life) life.wake(true);
}

export function cancelBoxCalls() {
  for (const call of [...pending]) {
    if (!call.waiting) continue;
    call.cancel();
    if (life) life.calls.delete(call);
  }
  if (life && !life.calls.size) life.wake(true);
}

// ---- what waits, for the card and Settings ----
const SETTING = /^\/(box\/v1\/settings\/actions|bots\/v1(\/bots\/[^/]+\/settings)?)$/;
const isSetting = (url, init) => Boolean(init.setting) || SETTING.test(url.split('?')[0]);

function tell() {
  const waiting = [...pending].filter((c) => c.waiting);
  setCallsWaiting(life ? life.since : null, waiting.length > 1 ? t('chrome.call_many', { n: waiting.length }) : waiting.length ? waiting[0].what : '');
  onChange([...pending].filter((c) => c.setting).length);
}

const sure = () => state.eventsConnected && !life && Date.now() - heardAt < FRESH_MS;

// One request, watched: the box's answer, or null when it did not come and the request is to be sent again
function send(url, init, call) {
  return new Promise((resolve) => {
    const ctl = new AbortController();
    let timer = null;
    let over = false;
    const end = (v) => {
      if (over) return;
      over = true;
      clearTimeout(timer);
      resolve(v);
    };
    const watch = async () => {
      call.waiting = true;
      const waited = await boxAnswers(call);
      if (over) return;
      call.waiting = false;
      tell();
      // the box was there all along (the action is only slow), or it is back: the first request is given a moment, then sent again
      timer = waited < STALE_MS ? setTimeout(watch, WATCH_MS) : setTimeout(() => { ctl.abort(); end(null); }, LATE_MS);
    };
    call.cancelled.then(() => { ctl.abort(); end(null); });
    timer = setTimeout(watch, WATCH_MS);
    fetch(url, { ...init, signal: ctl.signal }).then((r) => end(fromBox(r) ? r : null), () => end(null));
  });
}

const cancelled = (call) => new Response(JSON.stringify({ error: call.sent ? 'action_cancelled_sent' : 'action_cancelled' }),
  { status: 499, headers: { 'Content-Type': 'application/json' } });

async function run(url, init, call) {
  for (let n = 0; ; n += 1) {
    if (!call.stopped && (n > 0 || !sure())) {
      call.waiting = true;
      const alive = boxAnswers(call);
      tell();
      await Promise.race([alive, call.cancelled]);
      call.waiting = false;
    }
    if (call.stopped) return cancelled(call);
    call.sent = true;
    const r = await send(url, init, call);
    call.waiting = false;
    if (r) return r;
    // a box that answers the sign of life but not this: not in a tight loop
    if (n > 0 && !call.stopped) await new Promise((resolve) => { setTimeout(resolve, PAUSES[Math.min(n, PAUSES.length - 1)]); });
  }
}

/** `init.what`: its words on the connection card; `init.lane`: the changes it takes its turn among; `init.setting`: it is saved in Settings. */
export async function boxFetch(url, init = {}) {
  if (!on) return fetch(url, init);
  const method = String(init.method || 'GET').toUpperCase();
  const call = { what: '', sent: false, waiting: false, stopped: false };
  call.cancelled = new Promise((resolve) => { call.cancel = () => { call.stopped = true; resolve(); }; });
  if (method === 'GET') return run(url, init, call);

  call.setting = isSetting(url, init);
  call.what = init.what || t(call.setting ? 'chrome.call_setting' : 'chrome.call_action');
  pending.add(call);
  tell();
  const lane = init.lane ?? `${method} ${url}`; // '': beside any other
  const before = lanes.get(lane);
  const mine = (async () => {
    if (lane && before) {
      call.waiting = true;   // behind one that may wait: Cancel takes both
      await before;
      call.waiting = false;
    }
    return run(url, init, call);
  })();
  const settled = mine.then(() => {}, () => {});
  if (lane) lanes.set(lane, settled);
  try {
    return await mine;
  } finally {
    pending.delete(call);
    if (lanes.get(lane) === settled) lanes.delete(lane);
    tell();
  }
}

/** fetch, now or not at all: with the box in doubt, or no answer in time, it is a made 499 (action_cancelled) and nothing is kept. */
export async function boxNow(url, init = {}) {
  if (!on) return fetch(url, init);
  const refused = () => cancelled({ sent: false });
  if (life || boxInDoubt()) return refused();
  const ctl = new AbortController();
  const limit = setTimeout(() => ctl.abort(), NOW_MS);
  try {
    return await fetch(url, { ...init, signal: ctl.signal });
  } catch (_) {
    return refused();
  } finally {
    clearTimeout(limit);
  }
}

/** Resolves true once the box answers, or false when Cancel ended the wait; `what` names on the card what waits. */
export async function boxReady(what = t('chrome.call_action')) {
  if (!on || sure()) return true;
  const call = { what, sent: false, waiting: true, stopped: false };
  call.cancelled = new Promise((resolve) => { call.cancel = () => { call.stopped = true; resolve(); }; });
  pending.add(call);
  const alive = boxAnswers(call);
  tell();
  await Promise.race([alive, call.cancelled]);
  pending.delete(call);
  tell();
  return !call.stopped;
}

/** The page has the card: from here on boxFetch waits. onPending(n): how many settings are being saved, at each change. */
export function initBoxCalls({ onPending = () => {} } = {}) {
  on = true;
  if (typeof window !== 'undefined') window.SwarmBoxCalls = { boxFetch };   // box-host.js
  onChange = onPending;
}
