// The order of the Studio's agent list (box/docs/sidebar-order.md): the repository groups in the user's order, the cards of each group, the groups the user
// collapsed, the cards the user folded or kept awake, each group's color, the tide's preferences (after how many quiet minutes a card dozes, the list's
// density) and its clocks (when the user last was on each card, when they last woke it). The box keeps one for every page (`clients` of its core), so a
// phone and a laptop see the same list.
//
// What is new goes at the end: sync() appends a group or a card the layout does not know, and drops the cards whose session is over, so closing or
// opening an agent never moves another one. A group that empties keeps its place (it comes back there) up to MAX_GROUPS groups. patch() takes the user's
// moves: a list that names keys the layout does not have, or forgets some, is mended (unknown keys dropped, forgotten ones kept after the named ones).
import { cardKey, repoGroupInfo, pickAccent, ACCENT_COUNT, TIDE_CHOICES, TIDE_DEFAULT, DENSITIES, DENSITY_DEFAULT, GROUPINGS, GROUPING_DEFAULT, PROJECT_ICON_NAMES } from './sidebar-order.js';

export const MAX_GROUPS = 200;
const MAX_KEY = 4096;

// a clock from a page is its own Date.now(); one more than this ahead of this one's is refused (a page with a wrong clock would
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
  return { groups: [], cards: {}, collapsed: [], folded: {}, accents: {}, icons: {},
    prefs: { fold_after_min: TIDE_DEFAULT, density: DENSITY_DEFAULT, group_by: GROUPING_DEFAULT },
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
  if (raw.icons && typeof raw.icons === 'object' && !Array.isArray(raw.icons)) {
    for (const [g, name] of Object.entries(raw.icons)) if (groups.has(g) && PROJECT_ICON_NAMES.includes(name)) out.icons[g] = name;
  }
  for (const clock of ['seen', 'woke']) {
    const m = raw[clock];
    if (m && typeof m === 'object' && !Array.isArray(m)) for (const [k, v] of Object.entries(m)) if (isKey(k) && isClock(v)) out[clock][k] = v;
  }
  const prefs = raw.prefs && typeof raw.prefs === 'object' ? raw.prefs : {};
  if (TIDE_CHOICES.includes(prefs.fold_after_min)) out.prefs.fold_after_min = prefs.fold_after_min;
  if (DENSITIES.includes(prefs.density)) out.prefs.density = prefs.density;
  if (GROUPINGS.includes(prefs.group_by)) out.prefs.group_by = prefs.group_by;
  return out;
}

/** The order as this page has it. `load(value)` takes what the box keeps; `get()` gives what it is to keep. */
export function createLayout(value = null) {
  let data = readLayout(value);
  let shownBefore = null; // the groups on screen at the last sync (null: none yet, the saved colours stand)

  // sync(rows, stays) -> true when the layout changed: the agents on screen, in the order they were made. New groups and cards go at the
  // end; the cards that are gone leave, but for one of a session that is still there (`stays(key)`: it is parked, or its program is away);
  // a card that works again forgets that the user kept it open (it may fold by itself after this turn).
  function sync(rows, stays = () => false) {
    let changed = false;
    const live = new Map(); // group -> [card keys, in the order they came]
    const liveCards = new Set();
    const working = new Set();
    for (const t of rows || []) {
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
      if (live.has(g)) continue;
      const left = data.cards[g].filter((k) => !liveCards.has(k) && stays(k));
      if (left.length === data.cards[g].length) continue;
      if (left.length) data.cards[g] = left; else delete data.cards[g];
      changed = true;
    }
    for (const [g, keys] of live) {
      const was = data.cards[g] || [];
      const now = was.filter((k) => keys.includes(k) || (!liveCards.has(k) && stays(k))).concat(keys.filter((k) => !was.includes(k)));
      if (!sameList(was, now)) { data.cards[g] = now; changed = true; }
    }
    for (const [k, v] of Object.entries(data.folded)) {
      // a card kept awake goes back to the tide once it works again
      if ((!liveCards.has(k) && !stays(k)) || (v === false && working.has(k))) { delete data.folded[k]; changed = true; }
    }
    for (const clock of [data.seen, data.woke]) {
      for (const k of Object.keys(clock)) if (!liveCards.has(k) && !stays(k)) { delete clock[k]; changed = true; }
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
      for (const look of [data.accents, data.icons]) for (const g of Object.keys(look)) if (!groups.has(g)) delete look[g];
      changed = true;
    }
    return changed;
  }

  // patch(p) -> true when the layout changed. p: { groups: [keys] } (the groups in a new order), { cards: { group: [keys] } }, { collapsed:
  // { group: bool } }, { folded: { card: true | false | null } } (true: folded; false: kept awake; null: back to the tide), { prefs: {
  // fold_after_min, density, group_by } }, { accents: { group: index } } (a project on screen that has the color takes this one's), { icons: {
  // group: name | null } } (null: its letter), { seen: { card: ms } } (the user was on it then: only a later time counts, so a page a step behind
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
    if (p.accents && typeof p.accents === 'object') {
      for (const [g, i] of Object.entries(p.accents)) {
        if (!data.groups.includes(g) || !Number.isInteger(i) || i < 0 || i >= ACCENT_COUNT || data.accents[g] === i) continue;
        // two projects on screen keep two colors: the one that had it takes the other's
        for (const other of shownBefore || []) if (other !== g && data.accents[other] === i && Number.isInteger(data.accents[g])) data.accents[other] = data.accents[g];
        data.accents[g] = i;
        changed = true;
      }
    }
    if (p.icons && typeof p.icons === 'object') {
      for (const [g, name] of Object.entries(p.icons)) {
        if (!data.groups.includes(g)) continue;
        if (name === null) { if (g in data.icons) { delete data.icons[g]; changed = true; } }
        else if (PROJECT_ICON_NAMES.includes(name) && data.icons[g] !== name) { data.icons[g] = name; changed = true; }
      }
    }
    if (p.prefs && typeof p.prefs === 'object') {
      const { fold_after_min: after, density, group_by: by } = p.prefs;
      if (TIDE_CHOICES.includes(after) && after !== data.prefs.fold_after_min) { data.prefs.fold_after_min = after; changed = true; }
      if (DENSITIES.includes(density) && density !== data.prefs.density) { data.prefs.density = density; changed = true; }
      if (GROUPINGS.includes(by) && by !== data.prefs.group_by) { data.prefs.group_by = by; changed = true; }
    }
    return changed;
  }

  /** A copy of it, for the box and for who draws. */
  const get = () => structuredClone(data);

  return { sync, patch, get, load(kept) { data = readLayout(kept); } };
}

const SAVE_MS = 400; // what comes by itself (an agent opened) is saved together
const TRIES = 6;
const QUIET_MS = 1000; // a move of the person waits this long for a save of what the page notes by itself, which nobody is told of
const isAsked = (p) => Object.keys(p).some((k) => k !== 'seen');

/**
 * Keeps it in the box: read() gives { revision, value }, write(revision, value) the new revision, or fails with `changed_meanwhile` when another page
 * wrote first. Then that one's is taken and what the person did here is done again on top, so neither is lost. changed(): another page's change is here.
 */
export function createKeeper({ read, write, changed = () => {}, layout = createLayout(), saveMs = SAVE_MS, quietMs = QUIET_MS }) {
  let revision = null;       // null: not read yet
  let kept = null;           // as the box has it, for a move it did not take
  let missed = false;        // another page wrote while this one saved
  let undone = [];           // the moves of this page the box does not have yet
  let dirty = false;
  let saving = null;
  let quiet = false;         // what is being saved is only what the page noted by itself
  let turn = 0;              // the save that counts: one left behind changes nothing when its answer comes
  let timer = null;

  async function load() {
    const had = revision;
    const o = await read();
    if (had !== null && revision !== had && o.revision < revision) return; // read before what this page wrote meanwhile: that one is newer
    revision = o.revision;
    kept = o.value;
    layout.load(kept);
    for (const p of undone) layout.patch(p);
  }

  async function writeAll() {
    const mine = ++turn;
    for (let left = TRIES; left > 0 && (dirty || undone.length); left -= 1) {
      const sent = undone.length;
      const asked = undone.some(isAsked); // or only what the page notes by itself
      quiet = !asked;
      dirty = false;
      const value = structuredClone(layout.get());
      try {
        const now = await write(revision, value, { asked });
        if (mine !== turn) return saving;
        revision = now;
        kept = value;
        undone = undone.slice(sent);
      } catch (err) {
        if (mine !== turn) return saving;
        if (err && err.data && err.data.error === 'changed_meanwhile') { await load(); if (mine !== turn) return saving; continue; }
        dirty = true; // what the page notes by itself goes with the next one
        if (asked) { // the page shows no choice that the box does not have
          undone = undone.slice(sent);
          layout.load(kept);
          for (const p of undone) layout.patch(p);
          dirty = false;
          changed();
        }
        throw err;
      }
    }
    return true;
  }
  // over: in place of the save on its way (when the box did take that one, this one finds `changed_meanwhile` and is done again on top)
  const save = (over = false) => {
    clearTimeout(timer);
    timer = null;
    if (saving && !over) return saving;
    const mine = writeAll().finally(() => {
      if (saving !== mine) return;
      saving = null;
      if (missed) { missed = false; heard().catch(() => {}); }
    });
    return (saving = mine);
  };
  /** Somebody wrote it: this page too, maybe, which then finds nothing new. One heard while this page saves is read after it. */
  async function heard() {
    if (saving) { missed = true; return; }
    if (undone.length || dirty) return; // the write to come takes it
    const was = JSON.stringify(layout.get());
    try { await load(); } catch (_) { return; }
    if (JSON.stringify(layout.get()) !== was) changed();
  }

  return {
    layout,
    ready: () => revision !== null,
    load,
    /** A move of the person: here at once, and true once the box has it. */
    async patch(p) {
      if (!layout.patch(p)) return true;
      undone.push(p);
      if (saving && quiet && isAsked(p)) {
        const before = saving;
        await Promise.race([before.catch(() => {}), new Promise((r) => { setTimeout(r, quietMs); })]);
        if (saving === before && quiet) return save(true).catch(() => false); // the box does not answer: this one is told on the card
      }
      if (saving) await saving.catch(() => {});
      return undone.length || dirty ? save().catch(() => false) : true;
    },
    sync(rows, stays) {
      if (revision === null) return;
      if (layout.sync(rows, stays)) dirty = true;
      if (dirty && !saving) timer ||= setTimeout(() => save().catch(() => {}), saveMs);
    },
    heard,
  };
}
