// The main page's title (the browser tab, the window list, the iOS app switcher): the active tab's name in the format of every page
// of the Studio, "<name> · SwarmBox", led by "(n)" while n agents need you (blocked or in error on the agent axis, card-status.js).
// No DOM import, so tests/fast/test_doc_title.py runs it under Node; app.js hands it the readers of the tabs and the words.

import { agentAxis } from './card-status.js';

export const DOC_TITLE_MIN_MS = 1000; // at most one update a second, however often the snapshot moves
const NEEDS_YOU = new Set(['blocked', 'error']);

// docTitle({ terminals, activeId }, { tabState, tabName, isAgent, tr }) -> the page title
export function docTitle({ terminals = [], activeId = null } = {}, { tabState, tabName, isAgent, tr }) {
  const n = terminals.filter((t) => isAgent(t) && NEEDS_YOU.has(agentAxis(tabState(t)))).length;
  const active = terminals.find((t) => t.address === activeId);
  // a name only, never a path: a title that holds one shows its last part
  const name = active ? String(tabName(active) || '').replace(/\/+$/, '').split('/').pop().trim() : '';
  if (!name) return n > 0 ? tr('page.doc_title_attention_bare', { n }) : 'SwarmBox';
  return n > 0 ? tr('page.doc_title_attention', { n, name }) : tr('page.doc_title', { name });
}

// createDocTitle(read, readers, { doc, now, setTimer }) -> schedule(): call it on any change; the title is computed at most once per
// DOC_TITLE_MIN_MS (at once when the last update is older, else at the end of that second) and written only when it changes
export function createDocTitle(read, readers, {
  doc = typeof document !== 'undefined' ? document : null,
  now = () => Date.now(),
  setTimer = (fn, ms) => setTimeout(fn, ms),
} = {}) {
  let last = -Infinity;
  let timer = null;
  const apply = () => {
    timer = null;
    last = now();
    if (!doc) return;
    const title = docTitle(read(), readers);
    if (doc.title !== title) doc.title = title;
  };
  return function schedule() {
    if (timer) return;
    const wait = last + DOC_TITLE_MIN_MS - now();
    if (wait <= 0) apply();
    else timer = setTimer(apply, wait);
  };
}
