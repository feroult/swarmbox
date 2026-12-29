// The connection card for a page of the Studio open in a tab of its own (/browser, /previews, /usage, /view): the same card and the same
// waits as in the Studio (connection.js, box-call.js). In the Studio's panel the page has none: the Studio around it speaks (box-host.js).
//
// Such a page has no events socket. What it knows of the box comes from its calls and from its reads (pageRead).

import { state } from './state.js';
import { initConnectionCard, setConnProbe, syncConnection } from './connection.js';
import { cancelBoxCalls, initBoxCalls, noteBoxHeard, retryBoxCalls } from './box-call.js';
import { backgroundFetch } from './background.js';
import { hostFetch, inStudio } from './box-host.js';

let alone = false;
let silentAt = null;

/** retry(): the page's own read, for Retry now. */
export function initPageBox({ retry = () => {} } = {}) {
  if (alone || inStudio()) return;
  alone = true;
  state.eventsConnected = true;   // there is no socket to be down
  syncConnection();
  initConnectionCard({ retry: () => { retryBoxCalls(); retry(); }, cancel: cancelBoxCalls });
  initBoxCalls();
}

// What a read says of the box, asked at `since`: its answer, or none (null, or an answer that is not the box's). A 503 to a background
// read is a machine that sleeps while nobody asks anything of it (background.js): no news.
function heard(r, since) {
  if (!alone) return;
  const own = Boolean(r && r.headers.get('X-SwarmBox-Instance'));
  if (!own && r && r.status === 503) return;
  if (own) noteBoxHeard();
  silentAt = own ? null : silentAt || since;
  setConnProbe(silentAt);
}

const READ_MS = 10000;

/** A read of the page: `background` for a timer's, which does not wait for the box (it throws, as fetch does, and the next one asks
 *  again) and is let go after `limit` ms, so that a box that holds its answers does not use up the browser's connections. */
export async function pageRead(url, init = {}, { background = false, limit = READ_MS } = {}) {
  const asked = Date.now();
  if (!background) {
    const r = await hostFetch(url, init);
    heard(r, asked);
    return r;
  }
  const ctl = new AbortController();
  const timer = setTimeout(() => ctl.abort(), limit);
  try {
    const r = await backgroundFetch(url, { ...init, signal: ctl.signal });
    heard(r, asked);
    return r;
  } catch (e) {
    heard(null, asked);
    throw e;
  } finally {
    clearTimeout(timer);
  }
}
