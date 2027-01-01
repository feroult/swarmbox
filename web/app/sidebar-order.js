// The order and the folding of the Studio's agent list (box/docs/sidebar-order.md), as pure functions: the page draws with them and the
// server (layout-store.mjs) keeps the order with the same group keys. No imports: the server imports this module as it is.
//
// The order is the user's: the server keeps it (the layout: groups, the cards of each group, the folded groups and cards) and appends
// what is new at the end, so closing, opening or a change of state never moves anything. A quiet card goes down a ladder in its place
// as time passes (tideOf: a card, a one-line doze, a face in its repository's dock); what needs the user is listed at the top
// (attentionOf) instead of moving up.

// repoGroupInfo(t) -> the group of an agent tab: its git repository (the repo the server found, else the swarmbox.repo label), else its
// folder. `key` is what the layout keeps.
export function repoGroupInfo(t) {
  if (t && t.repo && t.repo.root) {
    return {
      key: `repo:${t.repo.root}`,
      isGit: true,
      root: t.repo.root,
      name: t.repo.name || t.repo.root.split('/').pop() || 'repo',
      cwd: t.repo.root,
    };
  }
  const lblRepo = t && t.labels && t.labels['swarmbox.repo'];
  if (lblRepo) {
    return {
      key: `repo:${lblRepo}`,
      isGit: true,
      root: lblRepo,
      name: String(lblRepo).replace(/\/+$/, '').split('/').pop() || 'repo',
      cwd: lblRepo,
    };
  }
  const rawCwd = String((t && t.foreground && t.foreground.cwd) || (t && t.cwd) || '').replace(/\/+$/, '');
  if (rawCwd && rawCwd !== '/home/agent' && rawCwd !== '/') {
    const base = rawCwd.slice(rawCwd.lastIndexOf('/') + 1) || rawCwd;
    return { key: `dir:${rawCwd}`, isGit: false, root: '', name: base, cwd: rawCwd };
  }
  return { key: 'dir:~', isGit: false, root: '', name: '~', cwd: rawCwd || '/home/agent' };
}

// cardKey(t) -> a card's key in the layout: its session, which stays the same when it goes from the Chat to a terminal or is parked; for
// the moment before the box has named it, its address and when it was made
export const cardKey = (t) => (t && t.session) || `${(t && t.address) || ''}@${Number(t && t.created_ms) || 0}`;

// How many colours the groups take them from (icons.js REPO_GROUP_ACCENTS has as many)
export const ACCENT_COUNT = 6;

function hashOf(key) {
  let h = 2166136261;
  for (const ch of String(key)) {
    h ^= ch.codePointAt(0);
    h = Math.imul(h, 16777619) >>> 0;
  }
  return h;
}

// pickAccent(key, taken, count) -> the colour (an index) a group gets when it shows: one no other group on screen has (taken: their
// indexes), the one its key hashes to first; with every colour taken, the one the fewest groups have. The layout keeps it, so a group
// keeps its colour when it moves or the others come and go.
export function pickAccent(key, taken, count = ACCENT_COUNT) {
  const uses = new Array(count).fill(0);
  for (const i of taken || []) if (Number.isInteger(i) && i >= 0 && i < count) uses[i] += 1;
  const start = hashOf(key) % count;
  let best = start;
  for (let n = 0; n < count; n += 1) {
    const i = (start + n) % count;
    if (uses[i] < uses[best]) best = i;
    if (uses[i] === 0) return i;
  }
  return best;
}

// accentOf(key, palette, layout) -> the colour of a group: the one the layout gave it, else one from its key
export function accentOf(key, palette, layout = null) {
  if (!Array.isArray(palette) || palette.length === 0) return '';
  const i = layout && layout.accents ? layout.accents[key] : undefined;
  if (Number.isInteger(i) && i >= 0 && i < palette.length) return palette[i];
  return palette[hashOf(key) % palette.length];
}

// What the list is grouped by: 'project' (the user's order, each project a line with its agents under it) or 'state' (what
// waits on the user, what works, what is quiet)
export const GROUPINGS = ['project', 'state'];
export const GROUPING_DEFAULT = 'project';
export const SECTIONS = ['needs', 'working', 'quiet'];

// sectionOf(axis, unseen, background) -> the section of an agent when the list is grouped by state. One whose turn is over with something still
// running (`background`: how many) is with those at work: it goes on by itself when that ends
export function sectionOf(axis, unseen = false, background = 0) {
  if (unseen || axis === 'blocked' || axis === 'stuck' || axis === 'error') return 'needs';
  if (QUIET.has(axis) && background > 0) return 'working';
  return QUIET.has(axis) || axis === 'starting' ? 'quiet' : 'working'; // one that starts has no work yet: it stays where it will be
}

// newestFirst(list, sinceOf) -> a new list, the ones whose time is the latest first; the order they came in for the same time
export const newestFirst = (list, sinceOf) => list.map((x, i) => ({ x, i, at: sinceOf(x) })).sort((a, b) => b.at - a.at || a.i - b.i).map((r) => r.x);

// The drawings a project's tile can have instead of its letters (icons.js PROJECT_ICONS has the same names)
export const PROJECT_ICON_NAMES = ['box', 'code', 'play', 'cloud', 'globe', 'phone', 'book', 'bolt', 'heart', 'star', 'wrench'];

// projectLetters(name) -> the two letters of a project's tile: the first ones of its first and its last word ("shop-media", "ShopMedia": SM),
// or of its only word ("cloud": CL)
export function projectLetters(name) {
  const words = String(name || '').replace(/(\p{Ll})(\p{Lu})/gu, '$1 $2').split(/[^\p{L}\p{N}]+/u).filter(Boolean).map((w) => [...w]);
  if (!words.length) return '~';
  const two = words.length > 1 ? [words[0][0], words[words.length - 1][0]] : words[0].slice(0, 2);
  return two.join('').toUpperCase();
}

const rankMap = (list) => new Map((Array.isArray(list) ? list : []).map((k, i) => [k, i]));

// orderTabs(terms, layout, isAgent) -> the tabs in the order the user sees them: the agents group by group and card by card as the
// layout says, then the shells as they came. What the layout does not know yet (a page ahead of the server) goes after what it knows,
// in the order it came. Alt+1..9 and the top tabs follow this order.
export function orderTabs(terms, layout, isAgent) {
  const list = Array.isArray(terms) ? terms : [];
  const gRank = rankMap(layout && layout.groups);
  const cardsOf = (layout && layout.cards) || {};
  const firstSeen = new Map();
  const rows = [];
  const shells = [];
  list.forEach((t, i) => {
    if (!isAgent(t)) { shells.push(t); return; }
    const g = repoGroupInfo(t).key;
    if (!firstSeen.has(g)) firstSeen.set(g, i);
    rows.push({ t, i, g });
  });
  const cRanks = new Map();
  const cRank = (g, k) => {
    let m = cRanks.get(g);
    if (!m) cRanks.set(g, (m = rankMap(cardsOf[g])));
    return m.has(k) ? m.get(k) : Infinity;
  };
  const rankOfGroup = (g) => (gRank.has(g) ? gRank.get(g) : Infinity);
  rows.sort((a, b) => {
    if (a.g !== b.g) return (rankOfGroup(a.g) - rankOfGroup(b.g)) || (firstSeen.get(a.g) - firstSeen.get(b.g));
    const ra = cRank(a.g, cardKey(a.t));
    const rb = cRank(b.g, cardKey(b.t));
    return ra === rb ? a.i - b.i : (ra < rb ? -1 : 1);
  });
  return rows.map((r) => r.t).concat(shells);
}

// moveKey(list, key, how) -> a new list with `key` moved: how is -1 / +1 (one place), 'top' or 'bottom', or { before: otherKey }
// (null: the end). The same list (===) when nothing moves.
export function moveKey(list, key, how) {
  const src = Array.isArray(list) ? list : [];
  const i = src.indexOf(key);
  if (i < 0) return src;
  const rest = src.slice(0, i).concat(src.slice(i + 1));
  let j;
  if (how === 'top') j = 0;
  else if (how === 'bottom') j = rest.length;
  else if (how && typeof how === 'object') {
    const b = how.before == null ? -1 : rest.indexOf(how.before);
    j = b < 0 ? rest.length : b;
  } else j = Math.max(0, Math.min(rest.length, i + Number(how || 0)));
  if (j === i) return src;
  rest.splice(j, 0, key);
  return rest;
}

// placeLive(full, liveOrder) -> `full` (every group the layout keeps, an empty one too) with the groups of `liveOrder` (the ones on
// screen, in their new order) put back in the places those groups held: a move on screen never moves an empty group's place. Keys of
// liveOrder that full does not have go at the end.
export function placeLive(full, liveOrder) {
  const src = Array.isArray(full) ? full : [];
  const live = (Array.isArray(liveOrder) ? liveOrder : []).filter((k, i, a) => a.indexOf(k) === i);
  const liveSet = new Set(live);
  const queue = live.filter((k) => src.includes(k));
  const out = src.map((k) => (liveSet.has(k) ? queue.shift() : k));
  return out.concat(live.filter((k) => !src.includes(k)));
}

// The agent states that have nothing for the user: an idle or done agent. Only these go down the tide.
const QUIET = new Set(['idle', 'done']);

export function isQuiet(axis) {
  return QUIET.has(axis);
}

// The tide (box/docs/sidebar-order.md): after how many quiet minutes a card dozes (0: never; it goes to the dock after DOCK_TIMES that),
// and the list's density: 'all' (every card whole), 'tide' (the ladder), 'focus' (only what works or waits on the user stays a card)
export const TIDE_CHOICES = [0, 5, 15, 60];
export const TIDE_DEFAULT = 15;
export const DOCK_TIMES = 3;
export const DENSITIES = ['all', 'tide', 'focus'];
export const DENSITY_DEFAULT = 'tide';
const MIN = 60000;

// A card the user reads: the pointer or the focus still on a whole card for READ_MS counts as being on its tab (its clock starts
// again from the moment they leave it); a pointer that only passes over counts for nothing.
export const READ_MS = 2000;

// readOf(reading, now) -> the address of the card the user reads ({ address, since }: on it since then), '' when none or not yet
export function readOf(reading, now = Date.now()) {
  return reading && reading.address && Number.isFinite(reading.since) && now - reading.since >= READ_MS ? reading.address : '';
}

// tideOf({ axis, unseen, background, active, override, density, afterMin, sinceMs, wokeMs, now }) -> 'card' | 'doze' | 'dock': how a card is
// drawn. override is the user's (true: folded to a doze until they open it; false: kept awake until it works again). The open tab, an
// answer not read yet and an agent that works or waits on the user are always cards. A quiet one: in 'all' a card; woken by the user
// (wokeMs) a card for one more round; in 'focus' in the dock; in 'tide' a card until afterMin minutes from sinceMs (its last change
// of state or the last time the user was on it), a doze until DOCK_TIMES that, then in the dock.
export function tideOf({ axis, unseen = false, background = 0, active = false, override = null, density = DENSITY_DEFAULT, afterMin = TIDE_DEFAULT,
  sinceMs = 0, wokeMs = 0, now = Date.now() } = {}) {
  if (override === true) return 'doze';
  if (active || unseen || background > 0 || !QUIET.has(axis) || override === false || density === 'all') return 'card';
  const after = Number(afterMin) > 0 ? Number(afterMin) : 0;
  if (wokeMs && now - wokeMs < (after || TIDE_DEFAULT) * MIN) return 'card';
  if (density === 'focus') return 'dock';
  if (!after) return 'card';
  const quietFor = now - (Number(sinceMs) || 0);
  if (quietFor >= DOCK_TIMES * after * MIN) return 'dock';
  return quietFor >= after * MIN ? 'doze' : 'card';
}

// fuseOf(same as tideOf) -> how much of a quiet card's way to its doze is left (1 .. 0), or null when it is not on its way (not a
// quiet card of the tide)
export function fuseOf(o = {}) {
  const { axis, unseen = false, background = 0, active = false, override = null, density = DENSITY_DEFAULT, afterMin = TIDE_DEFAULT, sinceMs = 0,
    wokeMs = 0, now = Date.now() } = o;
  if (density !== 'tide' || !(Number(afterMin) > 0) || tideOf(o) !== 'card') return null;
  if (active || unseen || background > 0 || override !== null || !QUIET.has(axis)) return null;
  const from = Math.max(Number(sinceMs) || 0, wokeMs && now - wokeMs < afterMin * MIN ? wokeMs : 0);
  return Math.max(0, Math.min(1, 1 - (now - from) / (afterMin * MIN)));
}

// attentionOf(entries) -> what waits on the user, in the order of the list: the agents that need them (a dialog, a question) first,
// then the answers not read yet. entries: [{ address, axis, unseen }] in the order the user sees them.
export function attentionOf(entries) {
  const list = Array.isArray(entries) ? entries : [];
  const needs = list.filter((e) => e && e.axis === 'blocked').map((e) => ({ address: e.address, kind: 'needs' }));
  const ready = list.filter((e) => e && e.axis !== 'blocked' && e.unseen).map((e) => ({ address: e.address, kind: 'ready' }));
  return needs.concat(ready);
}

// nextAttention(list, current) -> the address after `current` in the attention list, going round; the first when current is not in
// it; '' when the list is empty
export function nextAttention(list, current) {
  const addrs = (Array.isArray(list) ? list : []).map((e) => e.address);
  if (!addrs.length) return '';
  const i = addrs.indexOf(current);
  return addrs[(i + 1) % addrs.length];
}
