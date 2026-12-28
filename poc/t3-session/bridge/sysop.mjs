#!/usr/bin/env node
// The Sysop in T3 Code: the second bridge (PoC). One T3 thread per Sysop session. It starts, configures and logs in nothing: it talks to the
// Sysop the box already runs, with its own command (`goal`, `stop`, `approve`, `veto`, `answer`), and reads the files it already writes.
//
//   Sysop -> T3   a goal typed anywhere else (the Studio, voice, the phone, a schedule) goes to T3 with `t3 thread send`; T3 then prompts this
//                 process, which knows the text and answers with the goal's events.jsonl as it grows.
//   T3 -> Sysop   any other prompt is a goal of that session. No screen is read.
//
// Environment: SYSOP_SOCK, SYSOP_BRIDGE_STATE, SYSOP_BRIDGE_LOG, BRIDGE_HISTORY (earlier goals a new thread gets, 10), T3_BIN, T3CODE_HOME.
import { execFile } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import net from 'node:net';
import os from 'node:os';
import readline from 'node:readline';

const HOME = os.homedir();
const env = process.env;
const SOCK = env.SYSOP_SOCK || `${HOME}/poc/sysop.sock`;
const STATE = env.SYSOP_BRIDGE_STATE || `${HOME}/poc/sysop-bridge-state.json`;
const LOG = env.SYSOP_BRIDGE_LOG || `${HOME}/poc/sysop-bridge.log`;
const HISTORY = Number(env.BRIDGE_HISTORY || 10);
const T3 = env.T3_BIN || `${HOME}/poc/t3/node_modules/.bin/t3`;
const DIR = `${env.SB_STATE_DIR || `${env.XDG_STATE_HOME || `${HOME}/.local/state`}/swarmbox`}/sysop`;
const DESK = `${HOME}/poc/Sysop`; // an empty folder: the T3 project of the sessions that have no folder of their own
const PROVIDER = 'sysop';
const MODEL = 'sysop';
const AUTO = ['schedule', 'trigger'];
const OVER = ['done', 'failed', 'stopped'];

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const log = (what, o = {}) => fs.appendFileSync(LOG, `${new Date().toISOString()} ${what} ${JSON.stringify(o)}\n`, { mode: 0o600 });
const norm = (s) => String(s || '').replace(/\s+/g, ' ').trim();
const text = (t) => ({ type: 'text', text: t });
const json = (s) => { try { return JSON.parse(s); } catch { return null; } };
const read = (f) => { try { return json(fs.readFileSync(f, 'utf8')); } catch { return null; } };

function run(bin, args, { input, timeout = 60000 } = {}) {
  return new Promise((resolve) => {
    const p = execFile(bin, args, { timeout, maxBuffer: 16 << 20 }, (err, out, errOut) => resolve({ ok: !err, code: err?.code || 0, out, err: errOut || err?.message || '' }));
    p.stdin.on('error', () => {});
    p.stdin.end(input || '');
  });
}
const t3 = (args, input) => run(T3, args, { input });
let bin = '';
async function sysop(args, input) {
  bin ||= (await run('swarmbox-addon', ['where', 'sysop', 'swarmbox-sysop'])).out.trim();
  return bin ? run(bin, args, { input }) : { ok: false, out: '', err: 'the Sysop is not installed in this box' };
}

// sessions: Sysop session -> { thread, session, since: when the last goal T3 has was created }
const memory = read(STATE) || { sessions: {} };
const save = () => { fs.writeFileSync(`${STATE}.tmp`, JSON.stringify(memory, null, 1), { mode: 0o600 }); fs.renameSync(`${STATE}.tmp`, STATE); };
const byAcp = new Map(Object.entries(memory.sessions).filter(([, m]) => m.session).map(([id, m]) => [m.session, id]));
const cwds = new Map();
const waiting = []; // goals sent to T3 whose session/prompt has not come back
const mine = new Set(); // client ids of the goals T3 sent
const goals = new Map(); // id -> Goal
const rooms = new Map(); // Sysop session -> Room

class Goal {
  constructor(id, s) { this.id = id; this.s = s; this.dir = `${DIR}/goals/${id}`; this.events = []; this.at = 0; this.rest = ''; this.sent = 0; this.pos = Buffer.alloc(0); }

  get over() { return OVER.includes(this.s.state); }

  poll() {
    if (!this.over || !this.read) this.s = read(`${this.dir}/state.json`) || this.s;
    let fd;
    try { fd = fs.openSync(`${this.dir}/events.jsonl`, 'r'); } catch { this.read = this.over; return; }
    const size = fs.fstatSync(fd).size;
    if (size > this.at) {
      const b = Buffer.alloc(size - this.at);
      fs.readSync(fd, b, 0, b.length, this.at);
      this.at = size;
      const all = Buffer.concat([this.pos, b]);
      const end = all.lastIndexOf(10) + 1;
      this.pos = all.subarray(end);
      for (const ln of all.subarray(0, end).toString('utf8').split('\n')) { const e = json(ln.replace(/^\0+/, '')); if (e) this.events.push(e); }
    }
    fs.closeSync(fd);
    this.read = this.over;
  }

  // The brain's own output (Claude Code's stream-json), for what the events leave out: whole tool results and the thinking. Another brain
  // (Antigravity) writes another format: nothing here matches it, and the events alone are shown.
  raw() {
    const out = [];
    let b;
    try { b = fs.readFileSync(`${this.dir}/stream.jsonl`); } catch { return out; }
    const end = b.lastIndexOf(10) + 1;
    const from = this.rawAt || 0;
    if (end <= from) return out;
    this.rawAt = end;
    for (const ln of b.subarray(from, end).toString('utf8').split('\n')) {
      if (!/^\{"type":"(user|assistant)"/.test(ln)) continue;
      const m = json(ln)?.message;
      for (const [i, c] of (Array.isArray(m?.content) ? m.content : []).entries()) {
        if (c.type === 'tool_use') (this.fns ||= new Map()).set(c.id, c.name.replace('mcp__sysop__', ''));
        if (c.type === 'thinking' && c.thinking) out.push({ thought: c.thinking, id: `${m.id}-${i}` });
        if (c.type === 'tool_result') out.push({ result: typeof c.content === 'string' ? c.content : (c.content || []).map((x) => x.text || '').join('\n'), id: c.tool_use_id, fn: this.fns?.get(c.tool_use_id), bad: !!c.is_error });
      }
    }
    return out;
  }

  // what T3 is told the message was
  get words() {
    if (AUTO.includes(this.s.source)) return `${this.s.source === 'trigger' ? 'Trigger' : 'Schedule'}: ${this.s.automation_name || this.s.automation || 'automation'}`;
    if (this.s.source === 'ui') return `Studio button: ${norm(this.s.text.replace(/^\[ui-action[^\]]*\]/, '')).slice(0, 80)}`;
    return this.s.text;
  }

  // a timer run with nothing to say stays out, so a schedule does not fill the thread
  get ready() { return !AUTO.includes(this.s.source) || this.s.state === 'waiting_approval' || !!this.question || (this.over && !this.s.quiet); }

  get question() { return AUTO.includes(this.s.source) && !this.over && fs.existsSync(`${this.dir}/pending_question.json`); }
}

class Room {
  constructor(id) { this.id = id; this.queue = []; this.busy = false; this.turn = null; }

  get mem() { return (memory.sessions[this.id] ||= {}); }

  async push() {
    for (;;) {
      const i = this.queue.findIndex((g) => g.ready);
      if (i < 0) return;
      const g = this.queue[i];
      // T3 queues a message for a busy thread, but takes it as the ANSWER when a form is open: wait for the form to go
      while (this.turn?.goal.form && !this.turn.goal.form.answered) await sleep(200);
      const w = { room: this, goal: g };
      const came = new Promise((r) => { w.arrived = r; });
      waiting.push(w);
      const t0 = Date.now();
      let r = null;
      if (this.mem.thread) r = await t3(['thread', 'send', this.mem.thread, '-'], g.words);
      if (!r?.ok) {
        const info = (json((await sysop(['sessions', 'list', '--json'])).out) || []).find((x) => x.id === this.id) || {};
        const own = info.scope?.startsWith('/') && fs.existsSync(info.scope);
        const dir = own ? info.scope : DESK;
        await t3(['project', 'add', dir, ...(own ? [] : ['--title', 'Sysop'])]);
        r = await t3(['thread', 'start', dir, '-', '--provider', PROVIDER, '--model', MODEL, '--local', '--title', this.id === 'default' ? 'Sysop' : `Sysop: ${info.name || this.id}`], g.words);
        const id = r.ok ? r.out.trim().split('\n').pop() : '';
        if (id) { this.mem.thread = id; delete this.mem.session; }
      }
      const ok = r.ok && await Promise.race([came.then(() => true), sleep(20000).then(() => false)]);
      log('to-t3', { room: this.id, goal: g.id, ok, ms: Date.now() - t0, seen: Date.now() - Math.round(g.s.created * 1000), err: r.ok ? '' : r.err.slice(0, 300) });
      // sent but not back: T3 holds it behind a long turn. Forgetting it here would make it a second goal when it comes
      if (!r.ok) { const j = waiting.indexOf(w); if (j >= 0) waiting.splice(j, 1); }
      if (!r.ok && (this.tries = (this.tries || 0) + 1) < 20) { await sleep(3000); continue; } // T3 is down or not ready
      this.tries = 0;
      this.queue.splice(this.queue.indexOf(g), 1);
      this.mem.since = Math.max(this.mem.since || 0, g.s.created);
      save();
    }
  }
}
const roomOf = (id) => { if (!rooms.has(id)) rooms.set(id, new Room(id)); return rooms.get(id); };

// ------------------------------------------------------------------------------------------------------------------------ a goal as ACP
const KINDS = { run: 'execute', input: 'execute' }; // the rest is 'other': T3 words a 'read' as "Read 1 file", and a tab is not a file
const QUIET = ['say', 'done', 'answer', 'ask']; // shown as words or as a form, not as a tool row

function title(fn, a = {}) {
  const tab = a.tab ? ` in ${a.tab}` : '';
  if (fn === 'run' || fn === 'input') { const what = a.command || a.text; return what ? `${fn === 'run' ? 'Run' : 'Type'}${tab}: ${what}` : fn; }
  if (fn === 'read_tab' || fn === 'read_agent_activity') return `Read tab ${a.tab || '(active)'}`;
  if (fn === 'box_state') return 'Look at the box';
  if (fn === 'wait') return a.until ? `Wait for "${a.until}"${tab}` : `Wait ${a.seconds || 2} s`;
  return [fn, a.action, a.name || a.target || a.path || a.tab].filter(Boolean).join(' ');
}

class Agent {
  constructor(sock) {
    this.sock = sock;
    this.n = 0;
    this.asked = new Map();
    this.live = new Map(); // ACP session -> the mark of its open turn
    readline.createInterface({ input: sock }).on('line', (ln) => this.line(json(ln)));
    sock.on('error', () => {});
    sock.on('close', () => { this.closed = true; for (const r of rooms.values()) if (r.turn?.agent === this) r.turn = null; log('acp-closed'); });
  }

  write(m) { if (!this.closed) this.sock.write(`${JSON.stringify({ jsonrpc: '2.0', ...m })}\n`); }

  up(sessionId, update) { this.write({ method: 'session/update', params: { sessionId, update } }); }

  say(sid, t, id = crypto.randomUUID()) { this.up(sid, { sessionUpdate: 'agent_message', messageId: id, content: [text(t)] }); }

  idle(sid, stopReason = 'end_turn') { this.live.delete(sid); this.up(sid, { sessionUpdate: 'state_update', state: 'idle', stopReason }); }

  ask(method, params) {
    this.n += 1;
    const id = `sy${this.n}`;
    const answer = new Promise((r) => this.asked.set(id, r));
    this.write({ id, method, params });
    return answer;
  }

  async line(m) {
    if (!m) return;
    log('acp', { method: m.method || 'answer', id: m.id });
    if (!m.method) { this.asked.get(m.id)?.(m.result || {}); this.asked.delete(m.id); return; }
    const h = this[m.method];
    if (m.id === undefined) { if (h) await h.call(this, m.params || {}); return; }
    if (!h) { this.write({ id: m.id, error: { code: -32601, message: `Method not found: ${m.method}` } }); return; }
    try { this.write({ id: m.id, result: await h.call(this, m.params || {}) }); } catch (e) { this.write({ id: m.id, error: { code: -32603, message: e.message } }); }
  }

  initialize() { return { protocolVersion: 2, info: { name: 'swarmbox-sysop', title: 'SwarmBox Sysop', version: '0.0.1' }, capabilities: { session: { prompt: {} } } }; }

  // the agent behind the Sysop, as T3 names a model: "Claude Code (sonnet)"
  options() {
    const b = read('/tmp/swarmbox/sysop/status.json')?.settings || {};
    const name = /antigravity|agy/.test(b.brain) ? 'Antigravity' : 'Claude Code';
    return { configOptions: [{ configId: 'model', name: 'Model', category: 'model', type: 'select', currentValue: MODEL, options: [{ value: MODEL, name: b.model && b.model !== 'auto' ? `${name} (${b.model})` : name }] }] };
  }

  'session/new'(p) { const sessionId = `sysop-${crypto.randomUUID()}`; cwds.set(sessionId, p.cwd); return { sessionId, ...this.options() }; }

  'session/resume'(p) { cwds.set(p.sessionId, p.cwd); return this.options(); }

  'session/list'() { return { sessions: [] }; }

  'session/set_config_option'() { return this.options(); }

  // as in bridge.mjs: close with a turn open is Stop (unless T3 is leaving), cancel is a steer whose message comes next
  async 'session/close'(p) {
    const room = rooms.get(byAcp.get(p.sessionId));
    if (this.live.has(p.sessionId)) setTimeout(() => (this.closed ? log('t3-left') : this.stop(p.sessionId, room?.turn?.goal)), 400);
    return {};
  }

  async 'session/cancel'(p) {
    const sid = p.sessionId;
    const room = rooms.get(byAcp.get(sid));
    const g = room?.turn?.goal;
    if (!this.live.has(sid) || !g) return {};
    log('steer', { room: room.id, goal: g.id });
    this.idle(sid, 'cancelled');
    room.rest = g;
    setTimeout(() => { if (room.rest === g && !this.closed) { room.rest = null; this.stop(sid, g); } }, 4000); // no message came
    return {};
  }

  async stop(sid, g) {
    this.live.delete(sid);
    if (!g) return;
    const r = await sysop(['stop', g.id]);
    log('stop', { goal: g.id, ok: r.ok, err: r.err.slice(0, 200) });
  }

  'session/prompt'(p) {
    let said = p.prompt.filter((b) => b.type === 'text').map((b) => b.text).join('\n');
    said = (said.match(/<user_request>\n([\s\S]*)\n<\/user_request>/)?.[1] || said).replace(/^\[T3 Code: [^\n]*\]\n\n/, '');
    const other = p.prompt.some((b) => b.type !== 'text');
    setTimeout(() => this.turn(p, said, other).catch((e) => { log('turn-failed', { e: String(e.stack) }); this.say(p.sessionId, `The bridge failed: ${e.message}`); this.idle(p.sessionId); }), 5);
    return {};
  }

  async turn(p, said, other) {
    const sid = p.sessionId;
    const mark = {};
    this.live.set(sid, mark);
    this.up(sid, { sessionUpdate: 'user_message', messageId: crypto.randomUUID(), content: p.prompt });
    this.up(sid, { sessionUpdate: 'state_update', state: 'running' });
    const i = waiting.findIndex((w) => norm(w.goal.words) === norm(said) && (!byAcp.has(sid) || byAcp.get(sid) === w.room.id));
    let room;
    let g;
    if (i >= 0) { // the Sysop's own goal, come back
      const [w] = waiting.splice(i, 1);
      ({ room, goal: g } = w);
      byAcp.set(sid, room.id);
      room.mem.session = sid;
      save();
      w.arrived();
    } else {
      room = byAcp.has(sid) ? roomOf(byAcp.get(sid)) : await this.place(sid);
      if (said.startsWith('Continue where you left off. Your last turn was cut short') && room.last) g = room.last; // T3 is back from a restart
      else {
        if (other) this.say(sid, '_The Sysop takes text only: the attachment was not sent._');
        const cid = `t3-${crypto.randomUUID()}`;
        mine.add(cid);
        const t0 = Date.now();
        // source web: a person typed it, so it steers a running goal, as the same words typed in the Studio do
        const r = await sysop(['goal', '--source', 'web', '--client-id', cid, '--session', room.id, '-'], said);
        const id = r.out.trim();
        log('goal', { room: room.id, goal: id, ok: r.ok, ms: Date.now() - t0, err: r.err.slice(0, 200) });
        if (!r.ok) { this.say(sid, `Not sent to the Sysop: ${r.err.trim().replace(/^swarmbox-sysop: /, '')}`); return this.idle(sid, 'refusal'); }
        for (let k = 0; k < 100 && !goals.has(id); k += 1) await sleep(50);
        g = goals.get(id);
        if (!g) { this.say(sid, 'The Sysop took the message and there is no trace of it.'); return this.idle(sid); }
        room.mem.since = Math.max(room.mem.since || 0, g.s.created);
        save();
      }
    }
    const old = room.rest;
    room.rest = null;
    if (old && old !== g) { // a message given to a goal that runs: that goal's work goes on in this turn
      if (!await this.show(sid, room, old, mark, () => ['running', 'waiting_approval'].includes(g.s.state))) return undefined;
      for (let k = 0; k < 30 && !g.over && g.s.state === 'queued'; k += 1) await sleep(50);
      if (g.s.note?.startsWith('steered into')) { room.turn = null; return this.idle(sid); }
    }
    if (!await this.show(sid, room, g, mark)) return undefined;
    room.turn = null;
    return this.idle(sid, g.s.state === 'stopped' ? 'cancelled' : 'end_turn');
  }

  // Which Sysop session a thread started in T3 is for. T3's /clear: the same one, its conversation cleared. The first thread in the Sysop
  // project: the default session. Any other: a new session, with the project's folder as its scope.
  async place(sid) {
    const cwd = cwds.get(sid) || DESK;
    const list = json((await t3(['thread', 'list', '--project', cwd, '--json'])).out) || [];
    // only a running thread, and not one whose turn this process is showing: a wrong pick here would clear another conversation
    const shown = new Set([...rooms.values()].filter((r) => r.turn && !r.turn.goal.over).map((r) => r.mem.thread));
    const thread = list.filter((y) => y.providerInstanceId === PROVIDER && !shown.has(y.threadId) && !['completed', 'failed', 'interrupted', 'cancelled', 'idle'].includes(y.status)).sort((a, b) => b.updatedAt.localeCompare(a.updatedAt))[0];
    const known = Object.entries(memory.sessions).find(([, m]) => m.thread && m.thread === thread?.threadId)?.[0];
    let id = known;
    if (known) await sysop(['sessions', 'clear', known]);
    else if (cwd === DESK && !memory.sessions.default?.thread) id = 'default';
    else id = (await sysop(['sessions', 'new', norm(thread?.title || 'T3').slice(0, 40), ...(cwd === DESK ? [] : ['--scope', cwd])])).out.trim();
    if (!id) throw new Error('could not open a Sysop session');
    log('place', { id, cleared: !!known });
    byAcp.set(sid, id);
    const room = roomOf(id);
    room.mem.session = sid;
    if (thread) room.mem.thread = thread.threadId;
    save();
    return room;
  }

  // shows a goal from where it is to its end; true at its end (or when `until` says so), false when the turn is no longer this one
  async show(sid, room, g, mark, until) {
    room.turn = { goal: g, agent: this };
    room.last = g;
    const words = g.wordsBy ||= new Map(); // message id -> text so far
    let dirty = new Set();
    let flushed = 0;
    const flush = () => { for (const id of dirty) if (words.get(id).trim()) this.say(sid, words.get(id), `${g.id}-${id}`); dirty = new Set(); flushed = Date.now(); };
    const put = (id, t, whole) => { words.set(id, whole ? t : (words.get(id) || '') + t); dirty.add(id); };
    for (;;) {
      if (this.closed || this.live.get(sid) !== mark) { if (g.form) g.form.answered = true; g.form = null; return false; }
      g.poll();
      for (const x of g.raw()) {
        if (x.thought) this.up(sid, { sessionUpdate: 'agent_thought', messageId: `${g.id}-${x.id}`, content: [text(x.thought)] });
        else if (!QUIET.includes(x.fn)) { (g.full ||= new Set()).add(x.id); this.up(sid, { sessionUpdate: 'tool_call_update', toolCallId: `${g.id}-${x.id}`, status: x.bad ? 'failed' : 'completed', content: [{ type: 'content', content: text(x.result.slice(0, 12000)) }] }); }
      }
      while (g.sent < g.events.length) {
        const e = g.events[g.sent];
        g.sent += 1;
        const id = String(e.block ?? e.id ?? '');
        if (e.type === 'text.delta') put(`t${id}`, e.text);
        else if (e.type === 'text') put(`t${id}`, e.text, true);
        else if (e.type === 'say.delta') { put(`s${id}`, e.text); g.saying = `s${id}`; }
        else if (e.type === 'say') { put(g.saying || `say${e.seq}`, e.text, true); g.saying = ''; }
        else if (e.type === 'reply.delta') { put(`d${id}`, e.text); g.replying = `d${id}`; }
        else if (e.type === 'done') { put(g.replying || 'done', e.summary || '', true); g.replied = true; }
        else if (['action.start', 'action.args', 'call'].includes(e.type) && !QUIET.includes(e.fn)) {
          flush();
          this.up(sid, { sessionUpdate: 'tool_call_update', toolCallId: `${g.id}-${id}`, name: e.fn, title: title(e.fn, e.args), kind: KINDS[e.fn] || 'other', status: 'in_progress', ...(e.args ? { rawInput: e.args } : {}) });
        } else if (e.type === 'call.end' && !QUIET.includes(e.fn) && !g.full?.has(id)) {
          this.up(sid, { sessionUpdate: 'tool_call_update', toolCallId: `${g.id}-${id}`, status: e.ok ? 'completed' : 'failed', content: [{ type: 'content', content: text(e.summary || '') }] });
        } else if (e.type === 'approval' || e.type === 'question') {
          flush();
          if (e.state === 'waiting') { if (!g.over) g.form = this.form(sid, room, g, e); } else if (g.form) { await this.settle(sid, room, g.form, e); g.form = null; }
        }
      }
      if (dirty.size && (Date.now() - flushed > 150 || g.over)) flush();
      if (g.over && g.read && g.sent === g.events.length) break;
      if (until?.()) return true;
      await sleep(60);
    }
    if (g.form) { await this.settle(sid, room, g.form, { state: 'stopped' }); g.form = null; }
    if (g.s.state === 'failed') this.say(sid, `**The goal failed.** ${g.s.error || ''}`);
    else if (g.s.state === 'done' && !g.replied && g.s.summary) this.say(sid, g.s.summary);
    log('end', { goal: g.id, state: g.s.state });
    return true;
  }

  form(sid, room, g, e) {
    const at = new Date(e.deadline * 1000).toISOString().slice(11, 19);
    const wait = Math.max(0, Math.round(e.deadline - Date.now() / 1000));
    const q = e.type === 'question';
    const veto = e.mode === 'veto';
    const yes = veto ? 'Send it now' : 'Allow';
    const message = q ? e.text : [`The Sysop wants to ${e.kind === 'input' ? 'type' : 'run'} in ${e.label || e.tab || 'a tab'}:`, e.text, `Risk: ${e.risk}${e.reasons?.length ? ` (${e.reasons.join(', ')})` : ''}.`,
      veto ? `It is sent by itself in ${wait} s (${at} UTC) unless you cancel.` : `Without an answer in ${wait} s it is refused.`].filter(Boolean).join('\n');
    const options = q ? e.options || [] : [yes, 'Cancel'];
    const choice = { type: 'string', title: 'Sysop', ...(options.length ? { oneOf: options.map((o) => ({ const: o, title: o })) } : {}) };
    log('form', { goal: g.id, type: e.type, mode: e.mode });
    this.up(sid, { sessionUpdate: 'state_update', state: 'requires_action' });
    const f = { answered: false, yes, q };
    this.ask('elicitation/create', { mode: 'form', sessionId: sid, message, requestedSchema: { type: 'object', required: ['choice'], properties: { choice } } }).then(async (r) => {
      if (!r.action || f.answered) return;
      f.answered = true;
      const pick = r.action === 'accept' ? String(r.content?.choice || '') : '';
      let v;
      if (q) v = pick ? await sysop(['answer', '--session', room.id, '--', pick]) : await sysop(['stop', g.id]);
      else v = await sysop([pick === yes ? 'approve' : 'veto', '--id', e.approval_id, '--session', room.id, '--by', 't3']);
      log('form-answer', { goal: g.id, ok: v.ok, err: v.err.slice(0, 200) });
      if (!v.ok) this.say(sid, '_Too late: it was already decided._');
      this.up(sid, { sessionUpdate: 'state_update', state: 'running' });
    });
    return f;
  }

  // decided somewhere else (the Studio, the phone, the clock): T3's form is closed with the same answer, by T3's own command
  async settle(sid, room, f, e) {
    if (f.answered) return;
    f.answered = true;
    const word = f.q ? e.answer || 'No answer' : ['approved', 'allowed'].includes(e.state) ? f.yes : 'Cancel';
    const r = await t3(['thread', 'send', room.mem.thread, '-'], word);
    log('form-elsewhere', { state: e.state, ok: r.ok, err: r.err.slice(0, 200) });
    if (['timed_out', 'timeout'].includes(e.state)) this.say(sid, '_No answer in time._');
    this.up(sid, { sessionUpdate: 'state_update', state: 'running' });
  }
}

// ------------------------------------------------------------------------------------------------------------------------------- the loop
let first = true;
function look() {
  let names;
  try { names = fs.readdirSync(`${DIR}/goals`); } catch { return; }
  const fresh = [];
  for (const id of names) {
    if (goals.has(id)) continue;
    const s = read(`${DIR}/goals/${id}/state.json`);
    if (!s?.created) continue;
    const g = new Goal(id, s);
    goals.set(id, g);
    fresh.push(g);
  }
  for (const g of goals.values()) if (!g.over) g.s = read(`${g.dir}/state.json`) || g.s;
  fresh.sort((a, b) => a.s.created - b.s.created);
  const per = new Map();
  for (const g of fresh) {
    if (mine.has(g.s.client_id) || g.s.client_id?.startsWith('t3-')) continue;
    const room = roomOf(g.s.session || 'default');
    if (g.s.created <= (room.mem.since || 0)) continue;
    if (!per.has(room)) per.set(room, []);
    per.get(room).push(g);
  }
  for (const [room, list] of per) room.queue.push(...(first && !room.mem.since ? list.filter((g) => g.ready).slice(-HISTORY) : list));
  first = false;
  for (const room of rooms.values()) if (!room.busy && room.queue.some((g) => g.ready)) { room.busy = true; room.push().catch((e) => log('push-failed', { e: String(e) })).finally(() => { room.busy = false; }); }
}

process.umask(0o077);
fs.rmSync(SOCK, { force: true });
fs.mkdirSync(DESK, { recursive: true });
net.createServer((s) => new Agent(s)).listen(SOCK);
setInterval(() => { try { look(); } catch (e) { log('look-failed', { e: String(e.stack) }); } }, 200);
log('start', { pid: process.pid });
