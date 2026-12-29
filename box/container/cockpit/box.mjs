// The box as the cockpit sees it, through the API every client has (box-v1, docs/core.md): the terminals as they change, which one is in front, what a program
// asks to open, the settings, and what is typed and drawn in one terminal.
import { EventEmitter } from 'node:events';
import path from 'node:path';
import { Client } from '../api/client.mjs';
import { connect } from '../api/ws.mjs';

const NAME = 'cockpit';
const HISTORY = 2000;
export const runDir = (env = process.env) => env.SB_RUN_DIR || env.SWARMBOX_TEST_RUN_DIR || '/tmp/swarmbox';

/** Events: terminals(list), front({ tab, by }), settings(values), url(address), file(path), down, up. */
export class Box extends EventEmitter {
  constructor({ env = process.env, socketPath = path.join(runDir(env), 'core', 'box.sock'), ...times } = {}) {
    super();
    this.client = new Client({ socketPath, name: NAME, patienceMs: 3000, ...times });
    Object.assign(this, { socketPath, up: false, screens: new Map(), front: { tab: null, by: null }, seen: false });
  }

  /** Done when the terminals are here. It goes on asking while the box does not answer. */
  start() { return new Promise((ok) => { this.once('terminals', ok); this.client.listen({ up: () => this.listens(), told: (m) => this.told(m), down: () => this.lost() }); }); }

  listens() {
    this.client.say({ op: 'here', id: 'here', state: 'foreground', what: 'client', quiet: this.seen });
    this.client.say({ op: 'listen', id: 'events', channel: 'events', after: null, types: ['show.asked', 'group.changed'] });
    this.client.say({ op: 'listen', id: 'screens', channel: 'screens' });
    this.settings();
  }

  lost() { this.up = false; this.emit('down'); }

  told(m) {
    if (m.op === 'reset') { this.client.say({ op: 'listen', id: m.id, channel: 'events', after: null, types: ['show.asked', 'group.changed'] }); this.settings(); return; }
    if (m.op === 'events') {
      for (const { type, data } of m.events) {
        if (type === 'show.asked') this.emit(data.what, data.target);
        else if (data.group === 'settings') this.settings();
      }
      return;
    }
    if (m.op !== 'screens') return;
    if (m.whole) this.screens.clear();
    for (const tab of m.gone) this.screens.delete(tab);
    for (const s of m.screens) this.screens.set(s.tab, s);
    if (!this.up) { this.up = true; this.seen = true; this.emit('up'); }
    const moved = m.front.tab !== this.front.tab;
    this.front = m.front;
    this.emit('terminals', this.terminals());
    if (moved) this.emit('front', m.front);
  }

  /** What runs in a terminal, in the order of the box. A chat is drawn by the pages. */
  terminals() { return [...this.screens.values()].filter((s) => s.kind === 'terminal' && s.session).sort((a, b) => a.index - b.index); }

  settings() {
    return this.client.get('/v1/settings').then(({ state }) => { this.emit('settings', Object.fromEntries(state.items.map((i) => [i.id, i.value]))); }, () => {});
  }

  /** The last one wins, as with one hand on one switch. */
  async choose(values) {
    for (let left = 3; ; left -= 1) {
      const { state: { revision } } = await this.client.get('/v1/settings');
      try { return await this.act('settings', 'set', null, { revision, values }); } catch (err) { if (err.code !== 'changed_meanwhile' || !left) throw err; }
    }
  }

  act(group, action, target = null, args = {}) { return this.client.ask(`/v1/${group}/actions`, { action, target, args }); }

  /** A shell, or (`agent`) the agent of the box: its session. */
  async open(agent = false) {
    const id = agent ? (await this.client.get('/v1/agents')).state.default : null;
    const { session } = await this.client.ask('/v1/sessions', {
      agent: id, view: 'terminal', folder: { root: 'home', path: '' }, worktree: null, mode: null, model: null, title: null, resume: null, context: Boolean(id), keep: true, message: null,
    });
    return session;
  }

  close(session) { return this.client.ask(`/v1/sessions/${session}/actions`, { action: 'close' }); }

  focus(session) { return this.act('screens', 'focus', session, { by: NAME }); }

  /** `decision`: allow | deny, to an agent that asks in its own terminal. */
  answer(session, decision) { return this.act('screens', 'answer', session, { decision }); }

  /** A terminal, drawn here with this size: `data(bytes)`, `size(cols, rows)` when it takes one, `over()` when it is gone. It gives { write, resize, close }. */
  async attach(session, cols, rows, { data, size, over }) {
    const asks = new URLSearchParams({ cols, rows, history: HISTORY, client: `${NAME}-${process.pid}`, view: NAME, mode: 'active' });
    const ws = await connect(this.socketPath, `/v1/sessions/${session}/terminal?${asks}`, { bytes: true });
    ws.on('message', (m) => {
      if (typeof m !== 'string') { data(m); return; }
      const o = JSON.parse(m);
      if (o.type === 'hydrated' || o.type === 'resized') size(o.cols, o.rows);
    });
    ws.on('close', over);
    return {
      write: (what) => ws.send(Buffer.from(what)),
      resize: (c, r) => ws.send(JSON.stringify({ type: 'resize', cols: c, rows: r, claim: true, view: NAME })),
      close() { ws.off('close', over); ws.close(); },
    };
  }

  end() { this.client.close(); }
}
