// T3 Code for the tests of its bridge: it takes the commands the bridge gives (`thread start`, `send`, `settle`) and prompts its agent as the real one
// does, one process of stdio.mjs for a thread. tests/e2e/t3.sh runs the same steps with the real one.
import { spawn } from 'node:child_process';
import net from 'node:net';
import { Bridge } from '../../../container/t3/bridge.mjs';
import { BotsSide } from '../../../container/t3/bots.mjs';
import { BoxSide } from '../../../container/t3/box.mjs';
import { Peer } from '../../../container/t3/acp.mjs';
import { PICKS, picksOf } from '../../../container/t3/shape.mjs';
import { assert, blockOf, path, sleep, until } from '../api/kit.mjs';

export { ask, assert, fs, path, sleep, tempDir, until } from '../api/kit.mjs';
const STDIO = path.join(blockOf('t3'), 'stdio.mjs');

class Thread {
  constructor(t3, id, { model = null, cwd, title = '', access = 'full-access', plan = false, ...picks } = {}) { Object.assign(this, { t3, id, model, ...picksOf(picks), access, plan, cwd, home: cwd, title, settled: false, turns: [], queue: [], session: null, sessions: 0, waits: new Map(), n: 0 }); }

  get turn() { return this.turns.at(-1); }
  get reply() { return texts(this.turn); }

  /** Its agent, started when it is needed. */
  async agent() {
    if (this.proc) return this.proc;
    const p = this.t3.direct ? this.line() : spawn(process.execPath, [STDIO, this.t3.sock], { env: { PATH: process.env.PATH, T3CODE_THREAD_ID: this.id }, stdio: ['pipe', 'pipe', 'inherit'] });
    this.proc = p;
    let rest = '';
    p.stdout.on('data', (d) => { const lines = (rest + d).split('\n'); rest = lines.pop(); for (const l of lines) this.hear(JSON.parse(l)); });
    p.stdin.on('error', () => {});
    p.on('close', () => { if (this.proc !== p) return; this.proc = null; if (this.turn && !this.turn.over) { this.turn.over = 'lost'; } });
    const { protocolVersion } = await this.call('initialize', { protocolVersion: 2 });
    assert.equal(protocolVersion, 2);
    await this.join();
    return p;
  }

  /** What stdio.mjs does, with no process: for the tests that begin many threads. */
  line() {
    const s = net.connect(this.t3.sock);
    s.on('error', () => {}).write(`${JSON.stringify({ box: { thread: this.id } })}\n`);
    return { stdin: s, stdout: s, on: (_, f) => s.on('close', f) };
  }

  async join() {
    const r = this.session ? await this.call('session/resume', { sessionId: this.session, cwd: this.cwd }) : await this.call('session/new', { cwd: this.cwd, mcpServers: [] });
    if (r.sessionId) { this.session = r.sessionId; this.sessions += 1; }
    this.options = r.configOptions;
    if (this.model && this.options.length && this.options[0].options.length > 1) this.options = (await this.call('session/set_config_option', { sessionId: this.session, configId: 'model', value: this.model })).configOptions;
    for (const [k, { id: configId }] of Object.entries(PICKS)) if (configId && this[k]) this.options = (await this.call('session/set_config_option', { sessionId: this.session, configId, value: this[k] })).configOptions;
  }

  call(method, params) {
    this.n += 1;
    const { n } = this;
    this.proc.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id: n, method, params })}\n`);
    return new Promise((ok, no) => { this.waits.set(n, { ok, no }); });
  }

  hear(m) {
    if (!m.method) { const w = this.waits.get(m.id); this.waits.delete(m.id); if (m.error) w.no(new Error(m.error.message)); else w.ok(m.result); return; }
    const t = this.turn;
    if (m.method === 'elicitation/create') { t.form = { id: m.id, ...m.params, fields: m.params.requestedSchema.properties }; t.forms.push(t.form); return; }
    const u = m.params.update;
    if (u.sessionUpdate === 'usage_update') this.usage = u;
    if (u.sessionUpdate === 'available_commands_update') { this.t3.commands = u.availableCommands; return; } // it may come with the answer that names the session
    assert.equal(m.params.sessionId, this.session);
    if (!t || t.over) { this.stray = u; return; }
    t.updates.push(u);
    if (u.sessionUpdate !== 'state_update') { const key = u.messageId || u.toolCallId || (u.plan && u.plan.planId); if (key && u.sessionUpdate !== 'user_message') t.rows.set(key, { ...t.rows.get(key), ...u }); return; }
    t.state = u.state;
    if (u.state === 'idle') { t.over = u.stopReason; t.form = null; this.next(); }
  }

  /** What a person writes, or what the command `thread send` brings. During a turn it waits; `steer`: a person's, which ends the turn first. */
  async say(text, { steer = false, images = [] } = {}) {
    const given = { text, images };
    if (this.settled) this.t3.rests(this.id, false); // as the real one, whoever writes
    this.queue.push(given);
    if (this.turn && !this.turn.over) { if (steer) await this.call('session/cancel', { sessionId: this.session }); } else this.next();
    return until(() => this.turns.find((t) => t.given === given), `the turn of ${text}`);
  }

  async next() {
    if (this.busy || !this.queue.length || (this.turn && !this.turn.over)) return;
    this.busy = true;
    const given = this.queue.shift();
    try {
      await this.agent();
      this.turns.push({ given, text: given.text, updates: [], rows: new Map(), forms: [], form: null, over: null });
      await this.call('session/prompt', { sessionId: this.session, prompt: [{ type: 'text', text: this.t3.wrap(this.before(given.text)) }, ...given.images] });
    } finally { this.busy = false; }
    this.next(); // it was over before its answer came
  }

  before(text) { const had = this.handoff; this.handoff = null; return had ? `Context handoff (full_thread_summary):\nThread: x.\n\n${had}\n\nUser message:\n${text}` : text; }

  answer(content) {
    const { form } = this.turn;
    this.turn.form = null;
    this.proc.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id: form.id, result: content === null ? { action: 'cancel' } : { action: 'accept', content } })}\n`);
  }

  async clear() { this.session = null; if (this.proc) await this.join(); }
  /** A person goes back to an earlier message: another session, whose first message brings what was said until then. */
  async rewind(kept) { await this.clear(); this.handoff = kept.map(([who, text]) => `[Historical ${who}; ${who}_message; thread=x; item=y]\n${text}`).join('\n\n'); }
  async stop() { this.turn.over = 'stopped'; await this.call('session/close', { sessionId: this.session }); }
  /** An agent at rest is let go, with all it was given read: what was on its way to one that is killed is in no turn. */
  leave() { const p = this.proc; if (p) p.stdin.end(); return until(() => !this.proc, 'the end of its agent'); }
  over(t = this.turn) { return until(() => t.over && t, `the end of ${t.text}`); }
}

export const texts = (t) => [...t.rows.values()].filter((r) => r.sessionUpdate === 'agent_message').map((r) => r.content.map((c) => c.text).join('')).join('\n');
export const tools = (t) => [...t.rows.values()].filter((r) => r.toolCallId);

/** T3's commands, as t3.mjs has them. */
export class FakeT3 {
  constructor(dir) { Object.assign(this, { dir, threads: new Map(), sent: [], persons: [], down: false, n: 0 }); }

  wrap(text) { return `<t3_code_instructions>Be nice.</t3_code_instructions>\n<user_request>\n${text}\n</user_request>`; }
  thread(more) { const t = new Thread(this, `th-${(this.n += 1)}`, more); this.threads.set(t.id, t); if (this.told) this.told(this.view(t)); return t; }
  up() { if (this.down) throw new Error('T3 Code is not running'); }

  async start({ folder, owner, model, title, words, person, at = null, pictures = [] }) {
    this.up();
    if (pictures.length) (this.pictures ||= []).push([words, pictures]);
    const t = this.thread({ model, cwd: at ? at.folder : folder || path.join(this.dir, 'bots', owner), title });
    if (at) Object.assign(t, { place: at, born: at, home: folder });
    this.sent.push([t.id, words]);
    if (person) this.persons.push(words);
    t.say(words);
    await sleep(this.slow || 0); // T3 prompts before its command says the thread
    return t.id;
  }

  async send(id, words, { person = false, pictures = [] } = {}) {
    this.up();
    if (pictures.length) (this.pictures ||= []).push([words, pictures]);
    if (this.held) await this.held; // a command takes a while
    const t = this.threads.get(id);
    if (!t) return false;
    if (t.left) throw new Error(`Thread ${id} is archived and cannot receive messages.`);
    this.sent.push([id, words]);
    if (person) this.persons.push(words);
    if (t.turn && t.turn.form && !t.turn.over) t.answer({ [Object.keys(t.turn.form.fields)[0]]: words }); else t.say(words);
    return true;
  }

  /** As the real one, it refuses during a turn, lets its agent go and comes back in the other folder. */
  async place(id, at) {
    this.up();
    const t = this.threads.get(id);
    if (t.turn && !t.turn.over) throw new Error('it has a turn');
    if (this.refusesPlaces) throw new Error('no such command');
    const there = (at ? at.folder : t.home) === t.cwd;
    t.place = at;
    t.cwd = at ? at.folder : t.home;
    this.seq = (this.seq || 0) + 1;
    const { seq } = this;
    this.told(this.view(t));
    if (t.proc && !there) {
      t.busy = true;
      await t.leave();
      t.busy = false;
      t.next();
    }
    return seq;
  }

  async rename(id, title) { this.up(); this.threads.get(id).title = title; this.seq = (this.seq || 0) + 1; return this.seq; }
  /** A person names a thread on the page of T3, or T3 itself does (`naming`). */
  names(id, title, { naming = false, sequence = this.seq = (this.seq || 0) + 1 } = {}) { this.threads.get(id).title = title; this.told({ ...this.view(this.threads.get(id)), naming, sequence }); }

  async choose(id, model, picks, way) { this.up(); (this.chosen ||= []).push([id, model, picks]); Object.assign(this.threads.get(id), way); return this.picks(id, model, picks); }
  /** A person chooses for a thread on the page of T3. */
  picks(id, model, picks) { const t = this.threads.get(id); const all = { model, ...picksOf(picks), mode: null }; Object.assign(t, all); this.seq = (this.seq || 0) + 1; this.told({ ...this.view(t), chosen: all }); return this.seq; }

  /** A person changes its Permissions or its Plan on the page of T3. */
  lets(id, way) { const t = this.threads.get(id); Object.assign(t, way); this.seq = (this.seq || 0) + 1; this.told({ ...this.view(t), chosen: { model: t.model, ...picksOf(t), mode: null } }); }

  async archive(id) { this.up(); return this.puts(id, 'archived'); }
  async unarchive(id) { this.up(); if (!this.threads.get(id).left) throw new Error(`Thread ${id} is not archived.`); return this.puts(id, null); }
  /** A person archives a thread on the page of T3, deletes it, or takes it out of the archive (null). Its agent is told to stop first, as by the real one. */
  puts(id, left) {
    const t = this.threads.get(id);
    if (left && t.turn && !t.turn.over) t.stop();
    t.left = left;
    if (left === 'deleted') this.threads.delete(id);
    this.seq = (this.seq || 0) + 1;
    this.told(left ? { id, left, sequence: this.seq } : this.view(t));
    return this.seq;
  }

  /** A person moves a thread to a worktree on the page of T3, or to its project (null). */
  moves(id, folder) {
    const t = this.threads.get(id);
    t.place = folder && { folder };
    this.seq = (this.seq || 0) + 1;
    this.told(this.view(t));
  }
  async based(folder, base) { (this.bases ||= []).push([folder, base]); }
  async made(folder) { return (this.makes || {})[folder] || null; }
  async rescue(id, place) { (this.rescued ||= []).push([id, place.folder]); return null; }
  async settle(id) { this.up(); return this.rests(id, true); }
  async unsettle(id) { this.up(); return this.rests(id, false); }
  /** A person settles a thread on the page of T3, or takes it back. */
  rests(id, settled) {
    const t = this.threads.get(id);
    if (t.left) throw new Error(`Thread ${id} is archived.`);
    if (settled && t.turn && !t.turn.over) throw new Error(`Thread ${id} is still running. Stop it before settling.`);
    t.settled = settled;
    this.seq = (this.seq || 0) + 1;
    this.told(this.view(t));
    return this.seq;
  }
  view(t) { return { id: t.id, title: t.title, naming: false, way: { access: t.access, plan: t.plan }, settled: t.settled, folder: t.place === undefined ? undefined : t.place && t.place.folder, sequence: this.seq || 0 }; }
  folderOf(cwd) { return cwd.startsWith(path.join(this.dir, 'bots')) ? null : cwd; }
  /** The thread of what was said elsewhere. */
  of(words) { return until(() => [...this.threads.values()].find((t) => t.turns.some((x) => x.text === words)), `a thread with ${words}`); }
}

/** The bridge between a core, a bots service (their sockets), or a side of the test, and a fake T3. `again()`: it died and another one is there. */
export async function serve(t, dir, { core, bots, side, home, times, direct = Boolean(side) }) {
  const t3 = new FakeT3(dir);
  t3.direct = direct; // no process for the agent of each thread: test_t3_box.mjs and test_t3_fall.mjs have some with one
  const W = { t3, lines: [] };
  const log = (l) => { W.lines.push(l); if (process.env.T3_LOG) console.log("LOG", l); };
  let n = 0;
  W.start = async () => {
    n += 1;
    t3.sock = path.join(dir, `t3-${n}.sock`);
    const sides = side ? [side] : [];
    if (core) sides.push(new BoxSide({ socketPath: core, name: 't3', home, log, retryMs: 20 }));
    const b = bots ? new BotsSide({ socketPath: bots, name: 't3', log, retryMs: 20 }) : null;
    if (b) sides.push(b);
    W.bridge = new Bridge({ sides, t3, file: path.join(dir, 'bridge.json'), log, times: { together: 5, steer: 400, retry: 30, rest: 300, opened: 60, gone: 20, ...times } });
    t3.told = (x) => W.bridge.named(x);
    if (b) { b.mine = W.bridge.memory.mine; b.on('owns', () => W.bridge.save()); }
    for (const s of sides) if (s.learn) { s.known = W.bridge.memory.known; s.on('learned', () => W.bridge.save()); s.on('models', () => W.bridge.tellModels()); }
    const socks = new Set();
    const server = net.createServer((s) => { socks.add(s); s.on('close', () => socks.delete(s)); new Peer(s, W.bridge, log); }); // eslint-disable-line no-new
    await new Promise((ok) => { server.listen(t3.sock, ok); });
    for (const s of sides) s.start();
    W.stop = () => { W.bridge.close(); for (const s of sides) s.stop(); for (const s of socks) s.destroy(); server.close(); };
    await until(() => sides.every((s) => s.models().length), 'the agents of the box');
  };
  W.again = async (meanwhile) => { W.stop(); if (meanwhile) await meanwhile(); await W.start(); };
  await W.start();
  t.after(async () => { W.stop(); for (const x of t3.threads.values()) if (x.proc) await x.leave(); });
  return W;
}
