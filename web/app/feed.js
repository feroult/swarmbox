// What the page draws from, as the box tells it: the core (contracts/box-v1) on one WebSocket, its groups when it says they changed, the bot of the panel
// (bot-link.js) and the order of the list (layout.js), put together as one picture each time something of it is new.
//
//   openFeed()   a connection, with the face of a WebSocket: readyState, close(), onopen, onclose, and onmessage(m) with the message itself
//     m.type     'picture' (all the page draws), 'live' (a turn of the bot being written), 'merge', 'open_url', 'open_file', 'beat' (the box answers)
//
// What was read stays when a connection ends, so the page shows it until the next one brings what is new.
import { api, actGroup, readGroup } from './box-api.js';
import { backgroundUrl, idleFor } from './background.js';
import { createBotLink } from './bot-link.js';
import { t } from './i18n.js';
import { createKeeper } from './layout.js';
import { state } from './state.js';
import { pathOf, pictureOf, repositoryOf, rootsOf } from './box-rows.js';

const TOGETHER_MS = 40;
const LOOK_MS = 15000;         // what is done in a terminal tells nobody: the repositories are read again now and then
const LOOK_IDLE_MS = 60000;    // with nobody at the page
const FEED = 'studio';

const quietly = { background: true };
const READS = {                // group -> where its state goes
  settings: (f, o) => { f.settings = o.items; },
  agents: (f, o) => { f.agents = o; },
  worktrees: (f, o) => { f.worktrees = o.worktrees; },
};

const socketUrl = (where) => `${location.protocol === 'https:' ? 'wss:' : 'ws:'}//${location.host}${where}`;

/** One for the page; `openFeed` is its only connection at a time. The parts are given so that a test can be the box. */
export function createFeed({ read = readGroup, call = api, act = actGroup, socket = (where, background) => new WebSocket(background ? backgroundUrl(socketUrl(where)) : socketUrl(where)), seen = () => document.visibilityState === 'visible' } = {}) {
  const facts = { home: '', sessions: new Map(), screens: new Map(), front: { tab: null, by: null }, worktrees: [], closing: new Set(), repositories: new Map(), settings: null, agents: null, gone: new Set() };
  const checked = new Map();   // the folder of a parked session -> whether it was looked for
  let now = null;              // the connection
  let last = '';
  let timer = null;
  let looking = null;

  const bots = createBotLink({ call, socket: () => socket('/bots/v1/listen', true) });
  const keeper = createKeeper({
    read: () => read('clients', { view: 'kept', query: { client: FEED }, ...quietly }),
    // what the page notes by itself waits for no box, and the connection card does not name it
    write: async (revision, value, { asked }) => (await act('clients', 'keep', FEED, { revision, value }, asked ? { what: t(state.settingsOpen ? 'chrome.call_setting' : 'chrome.call_layout'), setting: Boolean(state.settingsOpen) } : quietly)).result.revision,
    changed: () => soon(),
  });

  const give = (m) => { if (now && now.readyState === 1 && now.onmessage) now.onmessage(m); };
  const complete = () => facts.settings && facts.agents && facts.home && now && now.has.sessions && now.has.screens;

  function picture() {
    const p = pictureOf({ ...facts, closing: [...facts.closing] });
    const agents = p.terminals.filter((t) => t.labels['swarmbox.agent']);
    keeper.sync(agents, (key) => facts.sessions.has(key));
    return { type: 'picture', ...p, layout: keeper.ready() ? keeper.layout.get() : null, summaries: bots.summaries(), sysop: bots.panel(p.terminals, facts.home) };
  }

  /** `at once`: who asked for something sees it before anything else. */
  function show() {
    clearTimeout(timer);
    timer = null;
    if (!complete()) return;
    const m = picture();
    const json = JSON.stringify(m);
    if (json === last) return;
    last = json;
    give(m);
  }
  function soon() { timer ||= setTimeout(show, TOGETHER_MS); }

  // ---- what is asked

  async function group(name) {
    READS[name](facts, await read(name, quietly));
    soon();
  }
  const again = (name) => group(name).catch(() => {});

  async function repositories() {
    if (looking) { looking.more = true; return looking.done; }
    const job = { more: false };
    looking = job;
    job.done = (async () => {
      do {
        job.more = false;
        const all = await Promise.all(rootsOf(facts).map(async (root) => {
          try { const st = repositoryOf(await read('repositories', { view: 'status', query: { path: root }, ...quietly })); return [st.repo_root, st]; } catch (_) { return facts.repositories.has(root) ? [root, facts.repositories.get(root)] : null; }
        }));
        facts.repositories = new Map(all.filter(Boolean));
        soon();
      } while (job.more);
    })().finally(() => { looking = null; });
    return job.done;
  }

  /** The folders of the parked sessions that are no longer there. */
  function folders() {
    for (const s of facts.sessions.values()) {
      const dir = s.state === 'parked' ? pathOf(s.folder, facts.home) : '';
      if (!dir || checked.has(dir)) continue;
      checked.set(dir, true);
      read('files', { view: 'stat', query: { path: dir }, ...quietly }).then(() => {}, (err) => { if (err.data && err.data.error === 'not_found') { facts.gone.add(dir); soon(); } else checked.delete(dir); });
    }
  }

  async function sessions() {
    const all = new Map();
    for (let page = ''; page !== null;) {
      const o = await call('GET', `/box/v1/sessions${page ? `?page=${encodeURIComponent(page)}` : ''}`, undefined, quietly);
      for (const s of o.sessions) all.set(s.id, s);
      page = o.next;
    }
    for (const [id, s] of facts.sessions) if (all.has(id) && all.get(id).revision < s.revision) all.set(id, s); // an event came first
    facts.sessions = all;
    folders();
  }

  // ---- what is told

  function session(s) {
    const was = facts.sessions.get(s.id);
    if (was && was.revision >= s.revision) return;
    if (s.state === 'closed') facts.sessions.delete(s.id); else facts.sessions.set(s.id, s);
    if (was && was.state === 'parked' && s.state !== 'parked') { const dir = pathOf(s.folder, facts.home); checked.delete(dir); facts.gone.delete(dir); }
    folders();
    soon();
  }

  function event({ type, session_id: about, data }) {
    if (data.session) session(data.session);
    if (type === 'show.asked') give(data.what === 'url' ? { type: 'open_url', url: data.target } : { type: 'open_file', path: data.target });
    if (type.startsWith('worktree.')) { if (about) give({ type: 'merge', event: { type, data } }); again('worktrees'); }
    if (type === 'group.changed') {
      if (READS[data.group]) again(data.group);
      if (data.group === 'clients') keeper.heard();
      if (data.group === 'addons') again('agents');
    }
    if (/^(job|worktree)\.|^session\.(turn_ended|closed)$/.test(type) || (type === 'group.changed' && ['repositories', 'worktrees'].includes(data.group))) repositories();
  }

  function take(m) {
    give({ type: 'beat' });
    if (m.op === 'screens') {
      if (m.whole) facts.screens.clear();
      for (const tab of m.gone) facts.screens.delete(tab);
      const roots = rootsOf(facts).length;
      for (const s of m.screens) facts.screens.set(s.tab, s);
      facts.front = m.front;
      if (now) now.has.screens = true;
      if (rootsOf(facts).length !== roots) repositories();
      soon();
    } else if (m.op === 'events') for (const e of m.events) event(e);
    else if (m.op === 'reset') { now.say({ op: 'listen', id: 'events', channel: 'events', after: null, types: null }); begin().catch(() => {}); } else if (m.op === 'refused' && m.id === 'screens') setTimeout(() => { if (now) now.say({ op: 'listen', id: 'screens', channel: 'screens' }); }, 1000);
  }

  /** All that is not told by itself, once a connection is there. */
  async function begin() {
    const mine = now;
    again('worktrees'); // git can be slow, or fail: what is open does not wait for what was left behind
    await Promise.all([
      sessions(), group('settings'), group('agents'), read('folders', quietly).then((o) => { facts.home = o.home; }), keeper.load(),
    ]);
    if (now !== mine) return;
    mine.has.sessions = true;
    folders();
    show();
    repositories();
  }

  let lookedAt = 0;
  setInterval(() => {
    if (!now || now.readyState !== 1 || !seen() || Date.now() - lookedAt < (idleFor() < 120000 ? LOOK_MS : LOOK_IDLE_MS)) return;
    lookedAt = Date.now();
    again('worktrees');
    repositories();
    if (facts.agents && facts.agents.agents.some((a) => a.coming)) again('agents'); // one being installed: nobody tells how far it is
  }, 5000).unref?.();

  function open({ background = false } = {}) {
    const ws = socket('/box/v1/listen', background);
    const c = {
      onopen: null, onclose: null, onmessage: null, has: { sessions: false, screens: false },
      get readyState() { return ws.readyState; },
      say(o) { if (ws.readyState === 1) ws.send(JSON.stringify(o)); },
      /** Whether the box answers: something comes back at once ('beat'). */
      ping() { c.say({ op: 'unlisten', id: 'ping' }); },
      /** A person has the page before them, or no longer; `quiet`: the page says it again by itself. */
      here(on, quiet = false) { c.say({ op: 'here', id: 'here', state: on ? 'foreground' : 'background', what: 'client', quiet }); bots.watch(on); },
      close() { ws.onopen = ws.onclose = ws.onmessage = null; ws.close(); if (now === c) now = null; },
    };
    now = c;
    last = '';
    bots.start();
    ws.onopen = () => {
      c.say({ op: 'listen', id: 'events', channel: 'events', after: null, types: null });
      c.say({ op: 'listen', id: 'screens', channel: 'screens' });
      if (c.onopen) c.onopen();
      bots.retry();
      begin().catch(() => { if (now === c) ws.close(); }); // the core fell again: this connection has nothing to give
    };
    ws.onmessage = (e) => { if (now === c) take(JSON.parse(e.data)); };
    ws.onclose = () => { if (now === c) now = null; if (c.onclose) c.onclose(); };
    return c;
  }

  bots.changed = soon;
  bots.live = (o) => give({ type: 'live', ...o });

  return {
    open, bots, facts,
    /** A move of the person in the order of the list: true once the box has it. */
    patchLayout: (p) => keeper.patch(p),
    layout: () => keeper.layout.get(),
    /** What was answered to something the person did is here before its event. */
    knows(s) { session(s); show(); },
    /** The turns of the bot that are being written, for a page that comes in the middle. */
    begun: () => bots.begun(),
    /** While its tab closes, a worktree does not show as left behind. */
    async closing(path, does) { facts.closing.add(path); try { return await does(); } finally { await group('worktrees').catch(() => {}); facts.closing.delete(path); show(); } },
    stop() { bots.close(); if (now) now.close(); clearTimeout(timer); },
  };
}

let feed = null;
/** The page's own. */
export const theFeed = () => (feed ||= createFeed());
