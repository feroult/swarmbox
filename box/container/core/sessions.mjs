// The open sessions of the box, from what the Chat engine and the terminals tell, and the events of each change.
//
// One thing at a time: every change goes through `queue`, so the events of a session have an order and nothing is told twice. What a neighbour
// says is only a sign that something changed. What is true is asked again inside the queue, so an old word that comes late does no harm.
//
// An event is written with what the core must find again (`own`: the address, the last fact, an open turn). So the state on disk is a snapshot
// and the journal after it, and a crash between two writes repeats nothing.
import path from 'node:path';
import { readJson, writeJson } from '../api/files.mjs';
import { eventsOf, shows, tabFacts } from './facts.mjs';
import { SESSION, messageOf, newId } from '../api/ids.mjs';
import { askId, chatView, parkedView, tabView } from './shape.mjs';
import { labelsFor } from './kept.mjs';
import { time } from '../api/words.mjs';

const BOX = { id: 'box', kind: 'box' };
const SENT_MS = 15000; // a turn of a terminal that begins this soon after a message was typed is that message's

export class Sessions {
  constructor({ dir, journal, requests, chats, tabs, home, boxRun = '', now = Date.now, log = () => {} }) {
    Object.assign(this, { file: path.join(dir, 'sessions.json'), journal, requests, chats, tabs, home, boxRun, now, log, byId: new Map(), byAddress: new Map(), queue: Promise.resolve(), waiting: new Map(), tabsAt: 0, coming: new Map(), after: () => {}, shown: () => {} });
    this.load();
    journal.beforeTrim = () => this.save();
    requests.open = (id) => this.byId.has(id);
  }

  // ---- on disk

  load() {
    const was = readJson(this.file) || {};
    this.since = was.since || this.now();
    this.run = was.run; // of the box, when the terminals were last seen
    for (const r of was.sessions || []) this.keep({ ...r });
    // what was written after that snapshot
    const from = was.journal === this.journal.id ? was.n : 0;
    for (const { n, event, own } of this.journal.entries) {
      if (n <= from || !event.session_id || !own) continue;
      const old = this.byId.get(event.session_id);
      if (old) this.forget(old);
      if (event.type !== 'session.closed') this.keep({ ...own, session: event.data.session });
    }
    this.save();
  }

  save() {
    const sessions = [...this.byId.values()].map(({ address, fact, open, spot, due, session }) => ({ address, fact, open, spot, due, session }));
    writeJson(this.file, { since: this.since, run: this.run, journal: this.journal.id, n: this.journal.head, sessions });
  }

  keep(r) {
    // written before a session said what it is parked for: it is not known, and nobody is told that it was settled
    if (r.session.parked_for === undefined) r.session = { ...r.session, parked_for: r.session.state === 'parked' ? 'interrupted' : null };
    this.byId.set(r.session.id, r); this.byAddress.set(r.address, r);
  }
  forget(r) { this.byId.delete(r.session.id); if (this.byAddress.get(r.address) === r) this.byAddress.delete(r.address); }

  // ---- what the API reads

  get(id) { return this.byId.get(id); }
  list() { return [...this.byId.values()].map((r) => r.session).sort((a, b) => (a.created_at < b.created_at ? -1 : a.created_at > b.created_at ? 1 : a.id < b.id ? -1 : 1)); }

  /** The session when it is there. */
  async appears(id, ms = 60000) {
    if (this.byId.has(id)) return this.byId.get(id);
    return new Promise((resolve) => {
      const timer = setTimeout(() => { this.waiting.delete(id); resolve(null); }, ms);
      this.waiting.set(id, (r) => { clearTimeout(timer); this.waiting.delete(id); resolve(r); });
    });
  }

  // ---- the queue

  then(job) {
    const p = this.queue.then(job);
    this.queue = p.catch((err) => { if (!err.away) this.log(`${err.stack || err}`); });
    return p;
  }

  start() {
    this.chats.follow((o) => this.heard(o));
    this.tabs.follow((o) => this.then(() => this.sawTabs(o)));
  }

  heard(o) {
    if (o.op === 'gone') { this.then(() => { const r = this.byAddress.get(o.id); if (r) this.close(r); }); return; }
    if (o.op === 'chat') { this.then(() => this.look(o.chat)); return; }
    if (o.op !== 'chats') return;
    this.then(async () => {
      for (const c of o.chats) await this.look(c);
      const there = new Set(o.chats.map((c) => c.id));
      for (const r of [...this.byAddress.values()]) if (/^c\d+$/.test(r.address) && !there.has(r.address)) await this.touchChat(r.address);
    });
  }

  // ---- a chat

  /** A summary that says nothing new costs nothing: they come with every piece of an answer. */
  async look(chat) {
    const r = this.byAddress.get(chat.id);
    if (r && r.fact === chat.fact && r.told && shows(r.session, chatView(chat, r.session, this.seen(r)))) { r.told = chat; this.shown(); return; }
    await this.touchChat(chat.id);
  }

  seen(r) { return { home: this.home, row: r && r.row, stuck: r && r.stuck }; }

  async touchChat(address) {
    let r = this.byAddress.get(address);
    let got;
    try { got = await this.chats.get(`chats/${address}/facts?after=${(r && r.fact) || ''}`, { timeout: 10000 }); } catch (err) {
      if (err.code === 'no_such_chat') { if (r) this.close(r); return; }
      throw err;
    }
    const { chat } = got;
    if (!r) {
      const claimed = this.labelled((chat.labels || {})['swarmbox.session']);
      if (claimed && claimed.r) { // a terminal that goes on as a chat
        r = claimed.r;
        this.byAddress.delete(r.address);
        Object.assign(r, { address, fact: '', open: {}, row: null });
        this.byAddress.set(address, r);
      } else r = this.made(address, claimed && claimed.id, chat.created);
      if (chat.created < this.since || r.back) { r.fact = chat.fact; got.facts = []; } // from before the core, or open again: only what it is now
    }
    r.told = chat;
    const view = chatView(chat, r.session, this.seen(r));
    this.tell(r, view, [...got.facts, ...(chat.place === 'terminal' ? this.factsOfTab(r, view) : [])]);
    r.fact = chat.fact || r.fact;
    this.shown();
    if (!(chat.labels || {})['swarmbox.session'] && !r.named) { // made past the core: it says its session from now on
      r.named = true;
      this.chats.post(`chats/${address}/labels`, { labels: { 'swarmbox.session': r.session.id } }).catch((err) => { r.named = false; this.log(`${address} has no name of its session: ${err.message}`); });
    }
  }

  factsOfTab(r, view) { return tabFacts(r.session, view, r.open, this.now(), view.waits_for || ''); }

  /** The session a label names: { r } when it is open, { id } when the name is free. */
  labelled(id) { return SESSION.test(id || '') ? { id, r: this.byId.get(id) || null } : null; }

  made(address, id, created) {
    const name = id || newId('ses');
    const asked = this.coming.get(name) || {};
    const { event } = (id && this.journal.entries.findLast((e) => e.event.session_id === id && e.event.type === 'session.closed')) || {};
    if (event || asked.back) { // it was closed: the same session goes on
      const { revision = 0, created_at: at, opened_by: by = null } = event ? event.data.session : {};
      return { address, fact: '', open: {}, session: null, id: name, back: true, revision, created: at ? Date.parse(at) : created || this.now(), opened_by: by, asked: asked.request || null };
    }
    return { address, fact: '', open: {}, session: null, id: name, created: created || this.now(), opened_by: asked.by || null, asked: asked.request || null };
  }

  // ---- the terminals

  move(r, address) {
    if (this.byAddress.get(r.address) === r) this.byAddress.delete(r.address);
    r.address = address;
    this.byAddress.set(address, r);
  }

  /** Its program is over, or about to be, and the session stays. `due`: the box stopped under it, and it is to come back by itself. */
  park(r, due = false) {
    const { state } = r.session;
    this.move(r, `parked ${r.session.id}`);
    Object.assign(r, { row: null, due });
    if (state !== 'parked') { const view = parkedView(r.session, due ? 'interrupted' : 'settled'); this.tell(r, view, tabFacts(r.session, view, r.open, this.now())); }
  }

  /**
   * `passed`: the states the agents went through since the last list, in order; only who follows the terminals has them. A list taken by the way
   * (`Tabs.now`) says what there is, and leaves the state of a known one to them: told by both, a turn would begin twice.
   */
  async sawTabs({ at, tabs, passed = null, front = null }) {
    if (at < this.tabsAt && !passed) return; // taken before one that is already here
    const old = at < this.tabsAt;
    if (!old) this.tabsAt = at;
    const first = !old && this.run !== this.boxRun; // the box started: what ran in the terminals is over
    const leave = [];
    const names = [];
    const there = new Set();
    const inTab = new Map();
    const stuck = new Map();
    const steps = (r, row) => {
      const known = r.row && r.row.tab === row.tab;
      if (!passed) return [known ? { ...row, status: r.row.status || row.status } : row];
      const by = passed.filter((p) => p.tab === row.tab).map((p) => ({ ...row, status: p.status }));
      return old ? by : [...by, row];
    };
    for (const is of tabs) {
      // an agent typed into a shell and ended leaves what a restart of the box leaves: a shell with its label
      const left = Boolean(is.left || (is.bare && is.agent && !is.empty && !first));
      const row = left ? { ...is, left, agent: undefined, status: undefined } : is;
      if (row.kind === 'chat') { if (row.stuck) stuck.set(row.tab, row.stuck); continue; }
      if (row.chat && !this.byAddress.has(row.chat) && row.empty) continue; // its engine brings it back as a chat
      if (row.chat && this.byAddress.has(row.chat)) { inTab.set(row.chat, row); continue; } // the terminal of a chat is that chat
      const address = `${row.tab}@${row.created_ms || 0}`;
      there.add(address);
      let r = this.byAddress.get(address);
      if (!r) {
        if (old) continue;
        const claimed = this.labelled(row.session);
        const known = claimed && claimed.r;
        if (known && known.session.state === 'parked') {
          if (known.leaving === row.tab) continue;
          if (row.empty) { leave.push(row.tab); continue; }
          this.move(known, address);
          known.due = false;
          r = known;
        } else r = this.made(address, claimed && !known ? claimed.id : null, row.created_ms);
      }
      const over = row.empty || (first && row.bare);
      if (over && (row.agent || row.keep === false)) {
        if (!r.session) this.tell(r, tabView(row, { home: this.home }), []);
        leave.push(row.tab);
        r.leaving = row.tab;
        if (row.keep === false) this.close(r); else this.park(r, true);
        continue;
      }
      r.spot = { worktree: row.worktree, context: row.context, source: row.title_source, past: row.past_titles, keep: row.keep };
      for (const now of steps(r, row)) {
        r.row = now;
        const view = tabView(now, { home: this.home });
        this.tell(r, view, this.factsOfTab(r, view));
      }
      if (!old && left && !r.left && !row.chat && !r.closing) { names.push([row.tab, { 'swarmbox.agent': '' }]); r.named = ''; } // a restart of the box brings back a shell, not the agent
      if (!old) r.left = left || Boolean(r.left && !row.agent); // until an agent runs there again
      if (!old && !row.chat && !r.closing && r.named !== (row.agent || '') && (!row.session || row.typed)) {
        r.named = row.agent || '';
        names.push([row.tab, labelsFor(row, r.session.id, { home: this.home })]);
      }
    }
    for (const r of [...this.byAddress.values()]) {
      if (/^c\d+$/.test(r.address)) {
        const row = inTab.get(r.address) || null;
        const now = stuck.get(r.address) || (row && row.stuck) || null;
        for (const step of row ? steps(r, row) : old ? [] : [null]) {
          const changed = JSON.stringify([r.row || null, r.stuck || null]) !== JSON.stringify([step, now]);
          Object.assign(r, { row: step, stuck: now });
          if (!changed || !r.told) continue;
          const view = chatView(r.told, r.session, this.seen(r));
          this.tell(r, view, r.told.place === 'terminal' ? this.factsOfTab(r, view) : []);
        }
      } else if (r.session.state === 'parked') { if (first && !r.session.kept) this.close(r); } else if (!old && !there.has(r.address) && !r.moving) {
        if (first && r.session.kept) this.park(r, true); else this.close(r);
      }
    }
    if (old) return;
    this.shown({ at, tabs, front });
    this.run = this.boxRun;
    for (const [tab, labels] of names) this.tabs.run(['label', tab, ...Object.entries(labels).map(([k, v]) => `${k}=${v}`)]).catch((err) => this.log(`${tab} has no name of its session: ${err.message}`));
    if (first) this.save();
    if (first || leave.length || !this.looked) this.after({ leave, first });
    this.looked = true;
  }

  // ---- the events

  tell(r, view, facts) {
    if (r.closing) return;
    for (const e of eventsOf(r.session, view, facts)) {
      const at = time(e.at || this.now());
      const s = r.session;
      const session = {
        ...e.session, id: s ? s.id : r.id, revision: (s ? s.revision : r.revision || 0) + 1, environment: BOX, owner: (r.told && r.told.owner) || null, listed: !r.told || r.told.listed !== false,
        opened_by: s ? s.opened_by : r.opened_by, created_at: s ? s.created_at : time(r.created), changed_at: at,
      };
      const cause = this.causeOf(r, e);
      const data = { session, ...e.data, ...(e.type === 'session.answered' ? { by: cause.by || null } : {}) };
      if (e.type === 'session.turn_started' && !data.message) data.message = cause.message || null;
      this.write(r, { type: e.type, at, session_id: session.id, request_id: cause.request || null, data }, (e.fact && e.fact.id) || r.fact);
    }
  }

  causeOf(r, e) {
    switch (e.type) {
      case 'session.opened': return { request: r.asked };
      case 'session.turn_started': {
        const message = messageOf(e.fact.message);
        if (message) return this.requests.author(message) || {};
        const sent = r.sent;
        r.sent = null;
        return sent && this.now() - sent.at < SENT_MS ? sent : {};
      }
      case 'session.answered': return this.requests.author(`${r.session.id} ${askId(e.fact.ask)}`) || {};
      case 'session.turn_ended': { const request = r.stopping; r.stopping = null; return { request }; }
      default: return { request: r.doing };
    }
  }

  write(r, event, fact) {
    const { address, open, spot, due } = r;
    this.journal.add(event, { address, fact, open, spot, due });
    r.fact = fact;
    r.session = event.data.session;
    this.keep(r);
    const waits = this.waiting.get(r.session.id);
    if (waits) waits(r);
  }

  close(r) {
    if (!this.byId.has(r.session.id)) return;
    const at = time(this.now());
    const session = { ...r.session, revision: r.session.revision + 1, state: 'closed', parked_for: null, problem: null, stuck_since: null, waits_for: null, asks: 0, changed_at: at };
    this.journal.add({ type: 'session.closed', at, session_id: session.id, request_id: r.doing || null, data: { session } }, { address: r.address });
    r.session = session;
    this.forget(r);
    this.shown();
  }

  // ---- after the core did something

  /** What the session is now, asked of who holds it. */
  async settle(r) {
    if (/^c\d+$/.test(r.address)) await this.then(() => this.touchChat(r.address));
    if (r.session.view === 'terminal' || !/^c\d+$/.test(r.address)) { const o = await this.tabs.now(); await this.then(() => this.sawTabs(o)); }
    return r.session;
  }

  stop() { this.save(); }
}
