// What a person just asked of the list of agents, on the screen before the box has done it: an agent being opened has its row and the stage at
// once (the box makes its worktree and its terminal meanwhile), and one being closed is gone at once. The box has the last word: what it refuses
// comes back, with its words.
import { state, actions } from './state.js';
import { tabAgentKind } from './icons.js';
import { repoGroupInfo } from './sidebar-order.js';

const GONE_MS = 10000;      // a closed one the box still lists after this is shown again: what runs is never hidden

const leaving = new Set();  // the addresses that are being closed
const became = new Map();   // address -> the coming row it took the place of (the list slides from there)
let told = [];              // the sessions as the box last listed them
let seq = 0;

const plain = (dir) => String(dir || '').replace(/\/+$/, '');
const inside = (dir, root) => dir === root || dir.startsWith(`${root}/`);
const draw = () => { if (typeof actions.renderTabs === 'function') actions.renderTabs(true); };
const go = (address) => { if (typeof actions.connectPty === 'function') actions.connectPty(address); };

/** The row of an agent that is being opened and has the stage, or null. Any tab the person goes to takes the stage from it. */
export const comingShown = () => (state.activeId ? null : state.coming.find((c) => c.address === state.comingOn) || null);
export const cameFrom = (address) => became.get(address) || '';

/** An agent being opened takes the stage: no terminal has the keys until it is there. */
export function showComing(address) {
  state.comingOn = address;
  if (typeof actions.leaveStage === 'function') actions.leaveStage();
  draw();
}

// The name the box gives a new terminal (swarmbox-tabs, _free_name), so the row keeps it
function freeName(agent) {
  const used = new Set([...told, ...state.coming].map((t) => String(t.name || '').toLowerCase()));
  for (let n = 1; ; n += 1) { const name = n === 1 ? agent : `${agent}-${n}`; if (!used.has(name)) return name; }
}

// The repository of a folder, from what is open and what the box said of the repositories
function repoAt(dir) {
  const here = told.find((t) => t.repo && plain(t.cwd) === dir);
  if (here) return here.repo;
  const root = Object.keys(state.repoStatuses || {}).filter((r) => inside(dir, plain(r))).sort((a, b) => b.length - a.length)[0];
  return root ? { root, name: plain(root).split('/').pop(), branch: '', is_worktree: false } : null;
}

// The session of a coming row, once the box lists it: one that was not there, of the same agent, in the folder (or in a new worktree of the repository)
function isIt(c, t) {
  if (c.is) return t.address === c.is;
  if (!t.session || c.before.has(t.address) || became.has(t.address) || tabAgentKind(t) !== c.agent) return false;
  return c.apart ? Boolean(t.labels['swarmbox.worktree']) && (!c.repo || repoGroupInfo(t).root === c.repo.root) : plain(t.cwd) === c.cwd;
}

function arrived(c, address) {
  state.coming = state.coming.filter((x) => x !== c);
  if (address) became.set(address, c.address);
}

/** The sessions the page shows, from those the box lists. `opened`: the one that takes the stage from its coming row, or ''. */
export function shownOf(terminals) {
  told = terminals;
  const there = new Set(terminals.map((t) => t.address));
  for (const set of [leaving, became]) for (const a of [...set.keys()]) if (!there.has(a)) set.delete(a);
  let opened = '';
  for (const c of [...state.coming]) {
    const it = terminals.find((t) => isIt(c, t));
    if (!it) continue;
    if (comingShown() === c) opened = it.address;
    arrived(c, it.address);
  }
  return { terminals: terminals.filter((t) => !leaving.has(t.address)), opened };
}

/** An agent is being opened by `does(begun)`, which calls begun({ agent, cwd, apart, view }) once nothing more is asked of the person. Gives what `does` gives. */
export async function opens(does) {
  let c = null;
  const from = state.activeId;
  const begun = ({ agent, cwd, apart, view }) => {
    const dir = plain(cwd);
    const repo = repoAt(dir);
    seq += 1;
    // A chat has no name until its first words: it reads as its folder (icons.js, tabTitleParts). One in a worktree the box is still to make, or in
    // the home, has a name nobody knows yet
    const chat = view === 'chat';
    const unnamed = chat && (apart || !dir || dir === plain(state.serverHomeDir));
    c = {
      address: `coming:${seq}`, coming: true, unnamed, kind: chat ? 'chat' : 'terminal', name: chat ? `coming:${seq}` : freeName(agent), agent, cwd: dir, apart, repo: repo && apart ? { ...repo, branch: '', is_worktree: true } : repo,
      labels: { 'swarmbox.agent': agent }, created_ms: Date.now(), before: new Set(told.map((t) => t.address)),
    };
    state.coming = [...state.coming, c];
    showComing(c.address);
  };
  let o = null;
  try { o = await does(begun); return o; } finally {
    const address = (o && o.address) || '';
    // the box has it and the list does not yet: its row stays until the list does (shownOf), so at no moment there is none
    if (c && address && state.coming.includes(c) && !told.some((t) => t.address === address)) {
      c.is = address;
      const timer = setTimeout(() => { if (state.coming.includes(c)) settle(address); }, GONE_MS);
      if (timer && timer.unref) timer.unref();
    } else settle(address);
  }
  function settle(address) {
    const waited = c && state.coming.includes(c);
    const shown = waited && comingShown() === c;
    if (waited) arrived(c, address);
    // the person may have gone to another tab meanwhile, and stays there
    if (shown || (!c && address)) {
      const listed = (a) => Boolean(a) && state.terminals.some((t) => t.address === a);
      const to = address || (listed(from) ? from : (state.terminals[0] || {}).address); // the list may not have the new one yet
      if (to) go(to);
    }
    else if (c && address && became.get(state.activeId) === c.address && state.activeId !== address) go(address); // another one came at the same moment
    if (waited) draw();
  }
}

// Who takes the stage when `address` leaves it: the next one of the list, else the one before
function neighbour(address) {
  const order = (state.visualOrder || []).filter((a) => a === address || state.terminals.some((t) => t.address === a));
  const i = order.indexOf(address);
  return order[i + 1] || order[i - 1] || (state.terminals.find((t) => t.address !== address) || {}).address || '';
}

function back(address) {
  if (!leaving.delete(address)) return;
  state.terminals = told.filter((t) => !leaving.has(t.address));
  draw();
}

/** The session at an address is being closed by `does`: its row goes now, and comes back if the box refuses. */
export async function leaves(address, does) {
  const next = state.activeId === address ? neighbour(address) : '';
  const last = state.activeId === address && !next;
  if (!told.length) told = state.terminals;
  leaving.add(address);
  state.terminals = state.terminals.filter((t) => t.address !== address);
  if (next) go(next); // first, so the box does not choose another one when this one ends
  if (last && typeof actions.leaveStage === 'function') actions.leaveStage();
  draw();
  try {
    const o = await does();
    const timer = setTimeout(() => back(address), GONE_MS);
    if (timer && timer.unref) timer.unref();
    return o;
  } catch (err) { back(address); throw err; }
}

/** While the box is asked what a worktree holds before its agent closes, the row says that the press was taken. */
export async function asking(address, does) {
  state.leavingSoon = new Set(state.leavingSoon).add(address);
  draw();
  try { return await does(); } finally {
    state.leavingSoon = new Set([...state.leavingSoon].filter((a) => a !== address));
    draw();
  }
}
