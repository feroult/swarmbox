// The order of the Studio's agent list, kept by the server (docs/sidebar-order.md): the repository groups in the user's order, the
// cards of each group, the groups the user collapsed, the cards the user folded or kept awake, each group's color, the tide's
// preferences (after how many quiet minutes a card dozes, the list's density) and its clocks (when the user last was on each card, when
// they last woke it). One layout for every page (a phone and a laptop see the same list), saved to one JSON file a moment after a
// change.
//
// What is new goes at the end: sync() appends a group or a card the layout does not know, and drops the cards that are gone, so closing
// or opening an agent never moves another one. A group that empties keeps its place (it comes back there) up to MAX_GROUPS groups.
// patch() takes the user's moves: a list that names keys the layout does not have, or forgets some, is mended (unknown keys dropped,
// forgotten ones kept after the named ones), so a page a step behind can never lose a card.
import fs from 'node:fs';
import path from 'node:path';
import { cardKey, repoGroupInfo, pickAccent, ACCENT_COUNT, TIDE_CHOICES, TIDE_DEFAULT, DENSITIES, DENSITY_DEFAULT } from './public/app/sidebar-order.js';

export const MAX_GROUPS = 200;
const SAVE_DELAY_MS = 400;
const MAX_KEY = 4096;

// a clock from a page is its own Date.now(); one more than this ahead of the server's is refused (a page with a wrong clock would
// keep a card awake for good)
const CLOCK_AHEAD_MS = 3600000;

const isKey = (k) => typeof k === 'string' && k.length > 0 && k.length <= MAX_KEY;
const isClock = (v, now = Date.now()) => Number.isFinite(v) && v > 0 && v <= now + CLOCK_AHEAD_MS;
const uniqKeys = (list) => Array.from(new Set((Array.isArray(list) ? list : []).filter(isKey)));

// reorder(current, wanted) -> current in the wanted order: the keys of `wanted` that current has, then the ones it did not name
function reorder(current, wanted) {
  const have = new Set(current);
  const named = uniqKeys(wanted).filter((k) => have.has(k));
  const seen = new Set(named);
  return named.concat(current.filter((k) => !seen.has(k)));
}

const sameList = (a, b) => a.length === b.length && a.every((k, i) => k === b[i]);

function emptyLayout() {
  return { groups: [], cards: {}, collapsed: [], folded: {}, accents: {}, prefs: { fold_after_min: TIDE_DEFAULT, density: DENSITY_DEFAULT },
    seen: {}, woke: {} };
}

// A saved layout, checked: anything of the wrong shape is left out
function readLayout(raw) {
  const out = emptyLayout();
  if (!raw || typeof raw !== 'object') return out;
  out.groups = uniqKeys(raw.groups);
  if (raw.cards && typeof raw.cards === 'object' && !Array.isArray(raw.cards)) {
    for (const [g, list] of Object.entries(raw.cards)) {
      const keys = uniqKeys(list);
      if (isKey(g) && keys.length) out.cards[g] = keys;
    }
  }
  const groups = new Set(out.groups);
  out.collapsed = uniqKeys(raw.collapsed).filter((g) => groups.has(g));
  if (raw.folded && typeof raw.folded === 'object' && !Array.isArray(raw.folded)) {
    // true: folded by the user; false: kept awake by the user
    for (const [k, v] of Object.entries(raw.folded)) if (isKey(k) && typeof v === 'boolean') out.folded[k] = v;
  }
  if (raw.accents && typeof raw.accents === 'object' && !Array.isArray(raw.accents)) {
    for (const [g, i] of Object.entries(raw.accents)) if (groups.has(g) && Number.isInteger(i) && i >= 0 && i < ACCENT_COUNT) out.accents[g] = i;
  }
  for (const clock of ['seen', 'woke']) {
    const m = raw[clock];
    if (m && typeof m === 'object' && !Array.isArray(m)) for (const [k, v] of Object.entries(m)) if (isKey(k) && isClock(v)) out[clock][k] = v;
  }
  const prefs = raw.prefs && typeof raw.prefs === 'object' ? raw.prefs : {};
  if (TIDE_CHOICES.includes(prefs.fold_after_min)) out.prefs.fold_after_min = prefs.fold_after_min;
  if (DENSITIES.includes(prefs.density)) out.prefs.density = prefs.density;
  return out;
}

export function createLayoutStore({ file = '', saveDelayMs = SAVE_DELAY_MS } = {}) {
  let data = emptyLayout();
  let timer = null;
  let shownBefore = null; // the groups on screen at the last sync (null: none yet, the saved colours stand)
  if (file) {
    try { data = readLayout(JSON.parse(fs.readFileSync(file, 'utf8'))); } catch (_) {}
  }

  function save() {
    if (!file) return;
    if (timer) clearTimeout(timer);
    timer = setTimeout(flush, saveDelayMs);
    if (timer.unref) timer.unref();
  }

  function flush() {
    if (timer) { clearTimeout(timer); timer = null; }
    if (!file) return;
    try {
      fs.mkdirSync(path.dirname(file), { recursive: true, mode: 0o700 });
      const tmp = `${file}.${process.pid}.tmp`;
      fs.writeFileSync(tmp, JSON.stringify({ schema: 1, ...data }), { mode: 0o600 });
      fs.renameSync(tmp, file);
    } catch (_) {}
  }

  // sync(agentTabs) -> true when the layout changed: the live agent tabs (each with its repo, as the snapshot has them), in the order
  // they were made. New groups and cards go at the end; the cards that are gone leave; a card that works again forgets that the user
  // kept it open (it may fold by itself after this turn).
  function sync(agentTabs) {
    let changed = false;
    const live = new Map(); // group -> [card keys, in the order they came]
    const liveCards = new Set();
    const working = new Set();
    for (const t of agentTabs || []) {
      if (!t || !t.address) continue;
      const g = repoGroupInfo(t).key;
      const k = cardKey(t);
      if (!live.has(g)) live.set(g, []);
      live.get(g).push(k);
      liveCards.add(k);
      if (t.status && t.status.state === 'working') working.add(k);
    }
    for (const g of live.keys()) {
      if (!data.groups.includes(g)) { data.groups.push(g); changed = true; }
    }
    // colours: a group on screen since the last sync keeps its own; one that shows now (new, back, or the first sync) keeps the one it
    // had unless a group above it on screen has it (and a free one is left), else it takes a free one (pickAccent)
    const liveKeys = data.groups.filter((g) => live.has(g));
    const prev = shownBefore || new Set();
    const stay = liveKeys.filter((g) => prev.has(g) && Number.isInteger(data.accents[g]));
    const taken = stay.map((g) => data.accents[g]);
    for (const g of liveKeys) {
      if (stay.includes(g)) continue;
      const mine = data.accents[g];
      if (!Number.isInteger(mine) || (taken.includes(mine) && new Set(taken).size < ACCENT_COUNT)) {
        data.accents[g] = pickAccent(g, taken);
        changed = true;
      }
      taken.push(data.accents[g]);
    }
    shownBefore = new Set(liveKeys);
    // the cards of each group: the known ones that are still there, then the new ones
    for (const g of Object.keys(data.cards)) {
      if (!live.has(g)) { delete data.cards[g]; changed = true; }
    }
    for (const [g, keys] of live) {
      const was = data.cards[g] || [];
      const now = was.filter((k) => keys.includes(k)).concat(keys.filter((k) => !was.includes(k)));
      if (!sameList(was, now)) { data.cards[g] = now; changed = true; }
    }
    for (const [k, v] of Object.entries(data.folded)) {
      // a card kept awake goes back to the tide once it works again
      if (!liveCards.has(k) || (v === false && working.has(k))) { delete data.folded[k]; changed = true; }
    }
    for (const clock of [data.seen, data.woke]) {
      for (const k of Object.keys(clock)) if (!liveCards.has(k)) { delete clock[k]; changed = true; }
    }
    // past the cap, the groups with no agent go, the earliest in the list first
    if (data.groups.length > MAX_GROUPS) {
      let drop = data.groups.length - MAX_GROUPS;
      data.groups = data.groups.filter((g) => {
        if (drop > 0 && !live.has(g)) { drop -= 1; return false; }
        return true;
      });
      const groups = new Set(data.groups);
      data.collapsed = data.collapsed.filter((g) => groups.has(g));
      for (const g of Object.keys(data.accents)) if (!groups.has(g)) delete data.accents[g];
      changed = true;
    }
    if (changed) save();
    return changed;
  }

  // patch(p) -> true when the layout changed. p: { groups: [keys] } (the groups in a new order), { cards: { group: [keys] } }, { collapsed:
  // { group: bool } }, { folded: { card: true | false | null } } (true: folded; false: kept awake; null: back to the tide), { prefs: {
  // fold_after_min, density } }, { seen: { card: ms } } (the user was on it then: only a later time counts, so a page a step behind
  // never takes it back), { woke: { card: ms | null } } (the user woke it then; null: never, an undo)
  function patch(p) {
    if (!p || typeof p !== 'object') return false;
    let changed = false;
    if (Array.isArray(p.groups)) {
      const now = reorder(data.groups, p.groups);
      if (!sameList(now, data.groups)) { data.groups = now; changed = true; }
    }
    if (p.cards && typeof p.cards === 'object' && !Array.isArray(p.cards)) {
      for (const [g, list] of Object.entries(p.cards)) {
        if (!data.cards[g] || !Array.isArray(list)) continue;
        const now = reorder(data.cards[g], list);
        if (!sameList(now, data.cards[g])) { data.cards[g] = now; changed = true; }
      }
    }
    if (p.collapsed && typeof p.collapsed === 'object' && !Array.isArray(p.collapsed)) {
      for (const [g, v] of Object.entries(p.collapsed)) {
        if (!data.groups.includes(g) || typeof v !== 'boolean') continue;
        const has = data.collapsed.includes(g);
        if (v && !has) { data.collapsed.push(g); changed = true; }
        if (!v && has) { data.collapsed = data.collapsed.filter((x) => x !== g); changed = true; }
      }
    }
    if (p.folded && typeof p.folded === 'object' && !Array.isArray(p.folded)) {
      const known = new Set(Object.values(data.cards).flat());
      for (const [k, v] of Object.entries(p.folded)) {
        if (!known.has(k)) continue;
        if (v === null) {
          if (k in data.folded) { delete data.folded[k]; changed = true; }
        } else if (typeof v === 'boolean' && data.folded[k] !== v) { data.folded[k] = v; changed = true; }
      }
    }
    if ((p.seen && typeof p.seen === 'object') || (p.woke && typeof p.woke === 'object')) {
      const known = new Set(Object.values(data.cards).flat());
      const now = Date.now();
      for (const [k, v] of Object.entries(p.seen || {})) {
        if (known.has(k) && isClock(v, now) && !(data.seen[k] >= v)) { data.seen[k] = v; changed = true; }
      }
      for (const [k, v] of Object.entries(p.woke || {})) {
        if (!known.has(k)) continue;
        if (v === null) {
          if (k in data.woke) { delete data.woke[k]; changed = true; }
        } else if (isClock(v, now) && data.woke[k] !== v) { data.woke[k] = v; changed = true; }
      }
    }
    if (p.prefs && typeof p.prefs === 'object') {
      const { fold_after_min: after, density } = p.prefs;
      if (TIDE_CHOICES.includes(after) && after !== data.prefs.fold_after_min) { data.prefs.fold_after_min = after; changed = true; }
      if (DENSITIES.includes(density) && density !== data.prefs.density) { data.prefs.density = density; changed = true; }
    }
    if (changed) save();
    return changed;
  }

  // get() -> a copy of the layout, for a snapshot or a page
  function get() {
    return {
      groups: data.groups.slice(),
      cards: Object.fromEntries(Object.entries(data.cards).map(([g, l]) => [g, l.slice()])),
      collapsed: data.collapsed.slice(),
      folded: { ...data.folded },
      accents: { ...data.accents },
      prefs: { ...data.prefs },
      seen: { ...data.seen },
      woke: { ...data.woke },
    };
  }

  return { sync, patch, get, flush };
}
