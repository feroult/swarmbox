// What an agent card says, on two axes (docs: ~/cards-taxonomy.md, summed up here):
// - the agent: what it is doing now (needs you, error, stuck, working, starting, done, idle);
// - its work: where the work of its worktree stands (uncommitted, conflict, to merge, in base), or nothing for a tab without one.
// Each value has one glyph and one word (never colour alone), and the pair gives one next step. Pure functions and a small cache;
// no DOM and no catalog, so tests/fast/test_card_status.py runs them under Node. tabs.js turns the keys into words (tabs.*).

// agentAxis(tState, { stuck, starting }) -> the agent axis of a tab: tState is tabState(), stuck the stuck detector's flag (only while working), starting a launcher still loading its stack or context
export function agentAxis(tState, { stuck = false, starting = false } = {}) {
  if (tState === 'blocked') return 'blocked';
  if (tState === 'error') return 'error';
  if (tState === 'working' && stuck) return 'stuck';
  if (starting) return 'starting';
  if (tState === 'working') return 'working';
  if (tState === 'done') return 'done';
  return 'idle';
}

// agentTitle(agent, background) -> { key, vars } of the tooltip of the agent axis (tabs.agent_title_<key>). done and idle both wait
// for a prompt; the words tell them apart (~/idle-vs-done.md): done = the last turn completed and its answer waits to be read;
// idle = no completed turn (none ran yet, or the user stopped it), or, with background jobs (IDLE ⟳n), a turn that left them running
export function agentTitle(agent, background = 0) {
  if (agent === 'idle' && Number.isInteger(background) && background > 0) return { key: 'idle_background', vars: { n: background } };
  return { key: agent, vars: {} };
}

export const AGENT_GLYPH = { blocked: '!', error: '✕', stuck: '◷', working: '⚡', starting: '…', done: '✓', idle: 'Z' };
export const WORK_GLYPH = { dirty: '●', conflict: '⚠', unmerged: '↑', merged: '✓', base_missing: '?' };

const count = (n) => (Number.isInteger(n) && n > 0 ? n : 0);

// workAxis(st) -> where a worktree's work stands, as the box says it (`worktrees/status`), or null when
// there is no status (not a worktree, not read yet, an error). Merged and "nothing was done" are one git fact (clean, 0 ahead):
// one value, "in {base}". behind and a dirty base are details of the value, not values of their own.
export function workAxis(st) {
  if (!st || typeof st !== 'object' || st.error || st.ok === false) return null;
  const base = String(st.base || 'main');
  const ahead = count(st.ahead);
  const detail = { base, ahead, behind: count(st.behind), mainDirty: Boolean(st.main_dirty), landedUpstream: Boolean(st.landed_upstream) };
  if (st.dirty) return { key: 'dirty', n: count(st.uncommitted_count) || 1, ...detail };
  // its base was deleted or renamed: nothing can be counted against it, so neither "in {base}" nor "safe to close"
  if (st.base_missing) return { key: 'base_missing', n: 0, ...detail };
  // a merge blocked for another reason (detached, base checked out elsewhere) is not a conflict
  if (ahead > 0 && st.can_merge === false && !st.merge_block) {
    const files = Array.isArray(st.conflict_files) ? st.conflict_files.filter(Boolean) : [];
    return { key: 'conflict', n: ahead, files, ...detail };
  }
  if (ahead > 0) return { key: 'unmerged', n: ahead, ...detail };
  return { key: 'merged', n: 0, ...detail };
}

// nextStep(agent, work) -> { key, vars } of the one hint a card gives (tabs.next_<key>), or null when there is nothing to do but
// wait. The agent wins while it needs you or is busy; a finished or idle agent is approached by its work.
export function nextStep(agent, work) {
  if (agent === 'blocked') return { key: 'blocked', vars: {} };
  if (agent === 'error') return { key: 'error', vars: {} };
  if (agent === 'stuck') return { key: 'stuck', vars: {} };
  if (agent === 'working' || agent === 'starting') return null;
  if (work) {
    const vars = { base: work.base, n: work.n };
    if (work.key === 'dirty') return { key: 'commit', vars };
    if (work.key === 'base_missing') return null;
    if (work.key === 'conflict') return { key: 'resolve', vars };
    // already in the base's upstream (a pull request merged it): pulling the base lands it, not a merge
    if (work.key === 'unmerged') return { key: work.landedUpstream ? 'pull' : work.mainDirty ? 'base_dirty' : 'merge', vars };
    return { key: 'close', vars };
  }
  return agent === 'done' ? { key: 'read', vars: {} } : null;
}

// --- the worktree status of live worktree tabs -------------------------------------------------------------------------------
// The snapshot does not carry it: it is read from the box, per tab, when its card first shows,
// when its agent ends a turn (leaves working), after WT_STATUS_TTL_MS otherwise, and when the worktree popover reads it anyway;
// at most WT_STATUS_PARALLEL at a time. A card shows nothing on the work axis until its status is known.

export const WT_STATUS_TTL_MS = 60000;
export const WT_STATUS_PARALLEL = 2;
const wtCache = new Map(); // address -> { st, at, agent, pending }
const wtQueue = [];
let wtRunning = 0;
let wtVersion = 0;
const GONE = Symbol('gone');

// wtStatusVersion() -> a number that changes whenever what a card shows of its work changes (part of tabs.js's render key)
export function wtStatusVersion() {
  return wtVersion;
}

// wtStatusDue(entry, agent, now) -> whether a tab's cached status (entry, or undefined) should be read again
export function wtStatusDue(entry, agent, now) {
  if (!entry) return true;
  if (entry.pending) return false;
  if (entry.stale) return true; // something here changed the work (a merge): read it now, mid-turn too
  if (agent !== 'working' && entry.agent === 'working') return true; // a turn just ended: the work moved
  if (agent === 'working') return false; // mid-turn the work moves every second: read it when the turn ends
  return now - entry.at >= WT_STATUS_TTL_MS;
}

function pump(read, onChange) {
  while (wtRunning < WT_STATUS_PARALLEL && wtQueue.length > 0) {
    const addr = wtQueue.shift();
    const entry = wtCache.get(addr);
    if (!entry) continue;
    wtRunning += 1;
    Promise.resolve()
      .then(() => read(addr))
      // a 404 means the tab or its worktree is gone: its chip clears; any other failure keeps the last known status
      .catch((err) => (err && err.status === 404 ? GONE : null))
      .then((st) => {
        wtRunning -= 1;
        const cur = wtCache.get(addr);
        if (cur) {
          const before = JSON.stringify(workAxis(cur.st));
          cur.st = st === GONE ? null : (st || cur.st);
          cur.at = Date.now();
          cur.pending = false;
          if (JSON.stringify(workAxis(cur.st)) !== before) {
            wtVersion += 1;
            if (typeof onChange === 'function') onChange();
          }
        }
        pump(read, onChange);
      });
  }
}

// wtStatusOf(addr, agent, { read, onChange, now }) (read(addr) -> its status, or an error with `status`) -> the last known status of worktree tab addr (or null), reading it again in
// the background when due; onChange runs when what the card would show changes
export function wtStatusOf(addr, agent, { read, onChange, now = Date.now() } = {}) {
  if (!addr) return null;
  let entry = wtCache.get(addr);
  if (typeof read === 'function' && wtStatusDue(entry, agent, now)) {
    if (!entry) { entry = { st: null, at: 0, agent, pending: false }; wtCache.set(addr, entry); }
    entry.pending = true;
    entry.stale = false; // this read starts after the change; one marked stale while it runs reads again after it
    wtQueue.push(addr);
    pump(read, onChange);
  }
  if (entry) entry.agent = agent;
  return entry ? entry.st : null;
}

// noteWtStatus(addr, st): a status read elsewhere (the worktree popover) refreshes the card too
export function noteWtStatus(addr, st) {
  if (!addr || !st || typeof st !== 'object') return;
  const entry = wtCache.get(addr) || { agent: 'idle', pending: false };
  if (JSON.stringify(workAxis(entry.st)) !== JSON.stringify(workAxis(st))) wtVersion += 1;
  wtCache.set(addr, { ...entry, st, at: Date.now() });
}

// expireWtStatus(addr): the work of tab addr just changed here (merged into its base and kept): its next render reads it again
export function expireWtStatus(addr) {
  const entry = wtCache.get(addr);
  if (entry) entry.stale = true;
}

// forgetWtStatuses(live): drop the tabs that are gone
export function forgetWtStatuses(live) {
  for (const addr of [...wtCache.keys()]) if (!live.has(addr)) wtCache.delete(addr);
}

// --- unseen turn completions -------------------------------------------------------------------------------------------------
// Tracks agent tabs whose turn finished (working/blocked/stuck/starting -> done/idle) while the user was on another tab or the
// page was hidden. Clears as soon as the user visits the tab while visible, the agent resumes work/alerts, or the tab closes.
const UNSEEN_FROM = new Set(['working', 'blocked', 'stuck', 'starting']);
const UNSEEN_TO = new Set(['done', 'idle']);

export function createUnseenTracker() {
  const prevAxis = new Map();
  const unseen = new Set();
  const ended = new Set(); // its turn ended while this page looked, read or not
  return {
    update(entries, { activeId = null, visible = true } = {}) {
      const live = new Set();
      for (const { address, axis } of entries) {
        if (!address) continue;
        live.add(address);
        const prev = prevAxis.get(address);
        if (prev && UNSEEN_FROM.has(prev) && UNSEEN_TO.has(axis) && (address !== activeId || !visible)) {
          unseen.add(address);
        } else if (!UNSEEN_TO.has(axis)) {
          unseen.delete(address);
        }
        if (!UNSEEN_TO.has(axis)) ended.delete(address);
        else if (prev && prev !== 'starting' && UNSEEN_FROM.has(prev)) ended.add(address);
        if (visible && address === activeId) unseen.delete(address);
        prevAxis.set(address, axis);
      }
      for (const addr of [...prevAxis.keys()]) if (!live.has(addr)) prevAxis.delete(addr);
      for (const addr of [...unseen]) if (!live.has(addr)) unseen.delete(addr);
      for (const addr of [...ended]) if (!live.has(addr)) ended.delete(addr);
      return unseen;
    },
    has(address) { return unseen.has(address); },
    ended(address) { return ended.has(address); },
    list() { return [...unseen].sort(); },
    // markSeen(addresses) -> the ones that were unseen ("mark as read"); unmark(addresses) puts them back (its undo)
    markSeen(addresses) {
      const was = (addresses || []).filter((a) => unseen.has(a));
      for (const a of was) unseen.delete(a);
      return was;
    },
    unmark(addresses) {
      for (const a of addresses || []) if (prevAxis.has(a) && UNSEEN_TO.has(prevAxis.get(a))) unseen.add(a);
    },
  };
}
