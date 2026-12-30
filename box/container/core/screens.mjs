// The sessions as they are on the screen (box-v1, `screen`), for the lists of every client: each terminal as swarmbox-tabs tells it and each chat as its
// engine does, in one shape. Nothing of it is kept on disk, and nothing is worked out while nobody looks.
//
// Who follows (api/listen.mjs) holds the number of what it was told last and is given what changed since, or all of it when that is no longer known.
import fs from 'node:fs';
import path from 'node:path';
import { Replies } from './replies.mjs';
import { repoOf } from './repos.mjs';
import { start, text, time } from '../api/words.mjs';

const TOGETHER_MS = 30;
const TICK_MS = 1000;                 // for what no neighbour tells: a branch, an answer in a transcript, a shell that loads its programs
const GONE = 200;                     // how many that are gone are remembered
const LOADING_MAX_MS = 10 * 60000;    // an older mark is of a shell that died
const STATES = new Set(['idle', 'working', 'blocked', 'done', 'error']);
const CHAT = { needs: 'blocked', login: 'blocked', working: 'working', error: 'error' };
const isChat = (address) => /^c\d+$/.test(address);
const line = (v, n) => start(text(v).replace(/[\u0000-\u001f\u007f\s]+/g, ' ').trim(), n);

/** What a terminal says of itself (OSC 7501), or null. */
/** The clock that swarmbox-tabs dates its lists with. */
const mono = () => Number(process.hrtime.bigint() / 1000000n);

function statusOf(st, since) {
  if (!st) return null;
  const state = String(st.state || '').split(':', 1)[0];
  return {
    state: STATES.has(state) ? state : 'idle', ...(since ? { since: time(since) } : {}), ...(st.msg ? { msg: text(st.msg) } : {}), ...(st.kind ? { kind: text(st.kind) } : {}),
    ...(st.app ? { app: text(st.app) } : {}), ...(Number.isInteger(st.progress) ? { progress: st.progress } : {}), ...(st.background > 0 ? { background: st.background } : {}),
  };
}

function chatStatus(c) {
  const ask = c.asks[0];
  const state = CHAT[c.status] || (c.prompt ? 'done' : 'idle');
  const question = ask && ask.kind === 'question';
  const msg = ask ? (question ? (ask.questions[0] || {}).text : ask.title) : c.status === 'error' ? c.error : '';
  return {
    state, since: time(c.since || c.last_ms || c.created), ...(line(msg, 200) ? { msg: line(msg, 200) } : {}), app: c.agent,
    ...(ask ? { kind: question ? 'question' : 'permission' } : c.status === 'login' ? { kind: 'auth' } : {}), ...(c.tasks > 0 && state !== 'working' ? { background: c.tasks } : {}),
  };
}

export class Screens {
  /** `author(message id)`: who wrote a message of a chat, or null. `asked`: asked.mjs. `registry`: api/agents.mjs. `away()`: whether nobody
   * follows the terminals now; `ask()`: a list of them, asked for. */
  constructor({ sessions, registry, asked, author, home, run, env, away = () => false, ask = null, now = Date.now, tickMs = TICK_MS, log = () => {} }) {
    Object.assign(this, { sessions, registry, asked, author, home, run, away, ask, now, tickMs, log, id: Math.random().toString(36).slice(2, 10), n: 0, shown: new Map(), gone: [], readers: new Set(), rows: [], frontFile: '', writing: [], front: { tab: null, by: null }, frontAt: 0, looking: null });
    this.replies = new Replies({ env, home, run, now, agentOf: (id) => registry.said.agents.find((a) => a.id === id) || null });
  }

  // ---- what its neighbours say

  /** Every list of the terminals; `front`: the tab a program of the box put before the person; `at`: when the look began (mono). */
  sawTabs({ at, tabs, front = null }) {
    this.rows = tabs.filter((r) => r.kind !== 'chat');
    // Two words of the core can come between two looks: what a later one was written over before this look, it cannot have seen
    const over = this.writing.findLastIndex((w) => w.done < at);
    if (over > 0) this.writing.splice(0, over);
    if (front !== this.frontFile) { // said again it is no news: a page may have put another one there meanwhile
      this.frontFile = front;
      const own = this.writing.findIndex((w) => w.tab === front);
      if (own >= 0) this.writing.splice(0, own + 1); // it may come after a newer one
      else {
        this.writing = this.writing.filter((w) => !(w.done < at));
        if (front !== this.front.tab) this.putFront(front, null);
      }
    }
    this.soon();
  }

  putFront(tab, by) {
    this.front = { tab: tab || null, by };
    this.n += 1;
    this.frontAt = this.n;
    this.soon();
  }

  /** The core tells the programs of the box who is in front: call what it gives with whether that was written. */
  writes(tab) {
    const w = { tab, done: Infinity };
    this.writing.push(w);
    return (written) => { if (written) w.done = mono(); else this.writing = this.writing.filter((x) => x !== w); };
  }

  soon() {
    if (!this.readers.size) return;
    this.timer ??= setTimeout(() => { this.timer = null; this.look().catch((err) => this.log(`${err.stack || err}`)); }, TOGETHER_MS);
  }

  // ---- what they are

  chats() {
    return [...this.sessions.byId.values()].filter((r) => isChat(r.address) && r.told && r.told.place !== 'terminal' && r.told.listed !== false && r.session.state !== 'parked')
      .sort((a, b) => Number(a.address.slice(1)) - Number(b.address.slice(1)));
  }

  sessionOf(row) {
    const r = (row.chat && this.sessions.byAddress.get(row.chat)) || this.sessions.byAddress.get(`${row.tab}@${row.created_ms || 0}`);
    return r ? r.session.id : null;
  }

  ofTerminal(row, index, { replies, loading }) {
    const session = this.sessionOf(row);
    const messages = session ? this.asked.list(session) : [];
    const last = messages.at(-1);
    return {
      session, tab: row.tab, kind: 'terminal', label: `${index}:${row.name}`, index, name: row.name, dir: row.dir, cmd: text(row.cmd), active: false,
      title: row.title || null, title_source: row.title_source || null, past_titles: row.past_titles || [], screen_title: text(row.screen_title), agent: (!row.bare && row.agent) || null,
      status: statusOf(row.status, row.since_ms), runs: Boolean(row.runs), worktree: row.worktree || null, repository: this.repository(row.dir), loading: loading.get(row.tab) || null,
      asked: last ? { text: last.text, at: time(last.at), by: last.by, count: messages.length, item_id: null } : null, replied: replies.get(row.tab) || null,
      size: row.size && row.size[0] > 0 && row.size[1] > 0 ? { cols: row.size[0], rows: row.size[1] } : null, opened_at: time(row.created_ms),
    };
  }

  ofChat(r, index) {
    const c = r.told;
    const labels = c.labels || {};
    const status = chatStatus(c);
    const by = c.prompt && this.author(c.prompt.id);
    const wt = labels['swarmbox.worktree'];
    return {
      session: r.session.id, tab: c.id, kind: 'chat', label: `${index}:${c.id}`, index, name: c.id, dir: this.short(c.cwd), cmd: c.agent, active: false,
      title: c.title || null, title_source: ['user', 'auto'].includes(labels['swarmbox.title_source']) ? labels['swarmbox.title_source'] : null, past_titles: [], screen_title: '', agent: c.agent,
      status, runs: false, worktree: wt ? { path: wt, branch: text(labels['swarmbox.branch']), base: text(labels['swarmbox.base']), repo: text(labels['swarmbox.repo']) } : null,
      repository: this.repository(c.cwd), loading: null,
      asked: c.prompt ? { text: c.prompt.text, at: time(c.prompt.at), by: by && by.actor ? 'program' : 'person', count: c.prompt.n, item_id: c.prompt.id } : null,
      replied: status.state === 'done' && c.last ? { text: c.last, at: time(c.last_ms) } : null, size: null, opened_at: time(c.created),
    };
  }

  short(dir) { return dir === this.home ? '~' : dir.startsWith(`${this.home}/`) ? `~${dir.slice(this.home.length)}` : dir; }

  repository(dir) {
    const repo = repoOf(text(dir).replace(/^~(?=\/|$)/, this.home));
    return repo && { root: repo.root, name: repo.name, branch: repo.branch, worktree: repo.worktree };
  }

  /** The shells that load the programs of a project, by the marks bashrc.sh leaves: a line `project <tab> epoch seconds` in a file with the tab's name. */
  loading() {
    const dir = path.join(this.run, 'stack-loading');
    const out = new Map();
    let names = [];
    try { names = fs.readdirSync(dir); } catch (_) {}
    for (const tab of names) {
      let said = '';
      try { said = fs.readFileSync(path.join(dir, tab), 'utf8'); } catch (_) {}
      const [project, since] = said.split('\n', 1)[0].split('\t');
      const at = Number(since) * 1000;
      if (project && at && this.now() - at < LOADING_MAX_MS) out.set(tab, { project: line(project, 120), since: time(at) });
    }
    return out;
  }

  /** Works out what they are now, and tells who follows when that is something new. */
  look() {
    this.looking ??= this.see().finally(() => { this.looking = null; });
    return this.looking;
  }

  async see() {
    const agents = new Set(this.rows.map((r) => r.agent).filter(Boolean));
    if ([...agents].some((id) => !this.registry.said.agents.some((a) => a.id === id))) await this.registry.all();
    const quiet = this.rows.filter((r) => r.agent && ['idle', 'done'].includes((statusOf(r.status) || {}).state));
    const more = { replies: this.replies.last(quiet, this.rows.filter((r) => r.agent)), loading: this.loading() };
    const all = [...this.rows.map((r, i) => this.ofTerminal(r, i + 1, more)), ...this.chats().map((r, i) => this.ofChat(r, this.rows.length + i + 1))];
    for (const s of all) s.active = s.tab === this.front.tab;
    const n = this.n + 1;
    let news = false;
    const there = new Set(all.map((s) => s.tab));
    for (const tab of [...this.shown.keys()]) if (!there.has(tab)) { this.shown.delete(tab); this.gone.push({ n, tab }); news = true; }
    if (this.gone.length > GONE) this.forgot = this.gone.splice(0, this.gone.length - GONE).at(-1).n;
    for (const s of all) {
      const json = JSON.stringify(s);
      const had = this.shown.get(s.tab);
      if (!had || had.json !== json) { this.shown.set(s.tab, { n, json, screen: s }); news = true; }
    }
    if (news) this.n = n;
    if (this.n !== this.told) { this.told = this.n; for (const f of this.readers) f(); }
  }

  screens() { return [...this.shown.values()].map((x) => x.screen).sort((a, b) => a.index - b.index); }

  /** Where the links of the last answers in a terminal go. */
  links(tab) { const row = this.rows.find((r) => r.tab === tab); return row && row.agent ? this.replies.links(row, this.rows.filter((r) => r.agent)) : []; }

  /** All of it, as it is now. */
  async whole() {
    if (this.away()) this.sawTabs(await this.ask());
    await this.look();
    return { screens: this.screens(), front: this.front };
  }

  // ---- for who follows (api/listen.mjs)

  numberOf() { return null; }

  since(n) {
    if (n === null || n < (this.forgot || 0)) return { n: this.n, whole: true, screens: this.screens(), gone: [], front: this.front };
    if (n >= this.n) return { n, none: true };
    const there = new Set(this.shown.keys());
    return {
      n: this.n, whole: false, screens: [...this.shown.values()].filter((x) => x.n > n).map((x) => x.screen), front: this.front,
      gone: [...new Set(this.gone.filter((g) => g.n > n && !there.has(g.tab)).map((g) => g.tab))],
    };
  }

  read(f) {
    this.readers.add(f);
    this.tick ??= setInterval(() => this.soon(), this.tickMs);
    return () => { this.readers.delete(f); if (!this.readers.size) { clearInterval(this.tick); this.tick = null; } };
  }

  stop() { clearTimeout(this.timer); clearInterval(this.tick); this.readers.clear(); }
}
