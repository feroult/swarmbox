#!/usr/bin/env node
// SwarmBox tabs in T3 Code: the bridge (PoC). One process beside the tabs; no `claude` is started or resumed here.
//
//   terminal -> T3   A prompt found in a tab's transcript is sent to T3 with T3's own command (`t3 thread start`, `t3 thread send`). T3 then
//                    opens a turn and prompts "the agent", which is this process: it knows the text, does not type it, and answers with what
//                    the transcript says, as it grows.
//   T3 -> terminal   Any other prompt is typed into the tab (`hc send`, or `swarmbox-tabs send` over a draft), and answered from the transcript the same way.
//
// T3 reaches it by ACP v2 through acp-stdio.mjs and a socket. Environment: BRIDGE_SOCK, BRIDGE_STATE, BRIDGE_LOG, BRIDGE_HISTORY (how many
// earlier prompts a new thread gets, 20), BRIDGE_PROVIDER (swarmbox), T3_BIN, T3CODE_HOME.
import { execFile } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import readline from 'node:readline';
import { Transcript, norm } from './transcript.mjs';
import { dialog, draft, tailOf, writing } from './screen.mjs';

const HOME = os.homedir();
const env = process.env;
const SOCK = env.BRIDGE_SOCK || `${HOME}/poc/bridge.sock`;
const STATE = env.BRIDGE_STATE || `${HOME}/poc/bridge-state.json`;
const LOG = env.BRIDGE_LOG || `${HOME}/poc/bridge.log`;
const HISTORY = Number(env.BRIDGE_HISTORY || 20);
const PROVIDER = env.BRIDGE_PROVIDER || 'swarmbox';
const T3 = env.T3_BIN || `${HOME}/poc/t3/node_modules/.bin/t3`;
const RUN = env.SB_RUN_DIR || '/tmp/swarmbox';
const MODEL = 'terminal';

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const log = (what, o = {}) => fs.appendFileSync(LOG, `${new Date().toISOString()} ${what} ${JSON.stringify(o)}\n`, { mode: 0o600 });
const text = (t) => ({ type: 'text', text: t });
const short = (s, n = 60) => (norm(s).length > n ? `${norm(s).slice(0, n - 1)}…` : norm(s));
const real = (d) => (d.startsWith('~') ? HOME + d.slice(1) : d);

function run(bin, args, { input, timeout = 30000, cwd } = {}) {
  return new Promise((resolve) => {
    const p = execFile(bin, args, { timeout, cwd, maxBuffer: 16 << 20 }, (err, out, errOut) => resolve({ ok: !err, out, err: errOut || err?.message || '' }));
    if (input !== undefined) p.stdin.end(input);
  });
}
const json = (s) => { try { return JSON.parse(s); } catch { return null; } };
const tabsCmd = async (args, input) => json((await run('swarmbox-tabs', args, { input })).out);
const t3 = (args, input) => run(T3, args, { input, timeout: 60000 });
// `hc keys`, not `swarmbox-tabs send --input`: hc takes a key typed by the latter for a person's unfinished draft, and `hc send` then waits
const KEYS = { '{Esc}': 'esc', '{Enter}': 'enter', '{C-s}': 'ctrl+s' };
const press = (addr, key) => run('hc', ['keys', addr, KEYS[key] || key], { timeout: 8000 });
const screenOf = async (addr) => (await tabsCmd(['screen', addr, '--lines', '70']))?.text || '';

// ------------------------------------------------------------------------------------------------------------------- what is remembered
// threads: tab -> { thread, session, sent: the last exchange T3 has }. A tab address is never used again, so it is the key.
const memory = json(fs.existsSync(STATE) ? fs.readFileSync(STATE, 'utf8') : '') || { threads: {} };
const save = () => { fs.writeFileSync(`${STATE}.tmp`, JSON.stringify(memory, null, 1), { mode: 0o600 }); fs.renameSync(`${STATE}.tmp`, STATE); };

const tabs = new Map(); // address -> Tab
const waiting = []; // prompts sent to T3 whose session/prompt has not come back: { tab, ex, arrived }

class Tab {
  constructor(row) { this.addr = row.tab; this.typed = []; this.busy = false; this.row = row; this.tr = null; this.old = []; }

  get title() { return this.row.title || (this.row.name && !/^t\d+$/.test(this.row.name) ? this.row.name : 'Claude Code'); }

  get mem() { return (memory.threads[this.addr] ||= {}); }

  get state() { return this.row.status?.state || ''; }

  follow() {
    const b = json(fs.existsSync(`${RUN}/tabs/${this.addr}.session.json`) ? fs.readFileSync(`${RUN}/tabs/${this.addr}.session.json`, 'utf8') : '');
    const f = b?.transcript_path;
    if (!f || this.tr?.file === f || !fs.existsSync(f)) return;
    const first = !this.tr;
    this.tr = new Transcript(f); // /clear and /resume in the terminal change the file: the thread goes on with the new one
    this.tr.poll();
    const xs = this.tr.exchanges;
    const at = xs.findIndex((x) => x.id === this.mem.sent);
    let from = at >= 0 ? at + 1 : 0;
    if (first && at < 0) from = Math.max(0, xs.length - HISTORY);
    xs.forEach((x, i) => { x.given = i < from; x.old = first && !!x.done; });
    this.skipped = first && at < 0 ? from : 0;
    log('follow', { tab: this.addr, prompts: xs.length, from });
  }

  // a prompt T3 sent: it was typed by this process, so its appearance in the transcript is not news
  claim(x) {
    // Claude Code turns the path of a picture into "[Image #1]"
    const bare = (s) => norm(s.replace(/\[Image #\d+\]|\[image\]/g, '').replace(/\S*\/poc\/uploads\/\S+/g, ''));
    const i = this.typed.findIndex((t) => bare(t.text) === bare(x.text) || (x.kind === 'command' && norm(t.text).split(' ')[0] === norm(x.text).split(' ')[0]));
    if (i < 0) return false;
    const [t] = this.typed.splice(i, 1);
    x.given = true;
    t.found(x);
    return true;
  }

  tick() {
    if (Object.values(json(fs.existsSync(`${HOME}/poc/shim-tabs.json`) ? fs.readFileSync(`${HOME}/poc/shim-tabs.json`, 'utf8') : '') || {}).includes(this.addr)) return; // claude-shim.mjs has it
    this.follow();
    if (!this.tr) return;
    this.tr.poll();
    for (const x of this.tr.exchanges) if (!x.given) this.claim(x);
    if (!this.busy && this.tr.exchanges.some((x) => !x.given)) { this.busy = true; this.push().catch((e) => log('push-failed', { e: String(e) })).finally(() => { this.busy = false; }); }
  }

  async push() {
    for (;;) {
      const x = this.tr.exchanges.find((e) => !e.given);
      if (!x) return;
      x.given = true;
      const words = (x.kind === 'command' ? `Terminal: ${x.text}` : x.text);
      const w = { tab: this, ex: x, words };
      const came = new Promise((r) => { w.arrived = r; });
      waiting.push(w);
      const t0 = Date.now();
      let r = null;
      if (this.mem.thread) r = await t3(['thread', 'send', this.mem.thread, '-'], words);
      if (!r?.ok) {
        if (r) log('send-failed', { tab: this.addr, err: r.err.slice(0, 300) });
        const dir = await this.project();
        r = await t3(['thread', 'start', dir, '-', '--provider', PROVIDER, '--model', MODEL, '--local', '--title', short(this.title)], words);
        const id = r.ok ? r.out.trim().split('\n').pop() : '';
        if (id) { this.mem.thread = id; this.mem.title = this.title; delete this.mem.session; }
      }
      const ok = r.ok && await Promise.race([came.then(() => true), sleep(20000).then(() => false)]);
      log('to-t3', { tab: this.addr, ok, ms: Date.now() - t0, seen: x.at ? Date.now() - Date.parse(x.at) : null, err: r.ok ? '' : r.err.slice(0, 300) });
      if (!r.ok && (this.tries = (this.tries || 0) + 1) < 20) { waiting.splice(waiting.indexOf(w), 1); x.given = false; await sleep(3000); continue; } // T3 is down or not ready
      this.tries = 0;
      // sent but not back: T3 holds it behind a long turn. Forgetting it here would type it in the terminal a second time when it comes
      if (!r.ok) { const i = waiting.indexOf(w); if (i >= 0) waiting.splice(i, 1); }
      this.mem.sent = x.id;
      save();
    }
  }

  async project() {
    const cwd = real(this.row.dir);
    const top = (await run('git', ['-C', cwd, 'rev-parse', '--show-toplevel'])).out.trim() || cwd;
    await t3(['project', 'add', top]); // says so when it is there already
    return top;
  }
}

// ------------------------------------------------------------------------------------------------------------------ the transcript as ACP
const KINDS = { Read: 'read', Edit: 'edit', MultiEdit: 'edit', Write: 'edit', NotebookEdit: 'edit', Bash: 'execute', Grep: 'search', Glob: 'search', WebFetch: 'fetch', WebSearch: 'fetch', Task: 'think', Agent: 'think' };
const LIMIT = 12000;
const cut = (s) => (s.length > LIMIT ? `${s.slice(0, LIMIT)}\n… (cut: the terminal has the rest)` : s);

function toolTitle(name, i) {
  if (name === 'Bash') return i.command || name;
  if (i.file_path) return `${name} ${i.file_path}`;
  if (i.pattern) return `${name} ${i.pattern}`;
  if (i.url || i.query) return `${name} ${i.url || i.query}`;
  if (i.description) return `${name}: ${i.description}`;
  return name.replace(/^mcp__/, '').replace(/__/g, ' ');
}

// updates(ev, x) -> the ACP v2 session updates of one event of an exchange
function updates(ev, x) {
  if (ev.type === 'text') return [{ sessionUpdate: 'agent_message', messageId: ev.id, content: [text(ev.text)] }];
  if (ev.type === 'thinking') return [{ sessionUpdate: 'agent_thought', messageId: ev.id, content: [text(ev.text)] }];
  if (ev.type === 'tool') {
    if (ev.name === 'TodoWrite') return [];
    return [{ sessionUpdate: 'tool_call_update', toolCallId: ev.id, name: ev.name, title: toolTitle(ev.name, ev.input), kind: KINDS[ev.name] || 'other', status: 'in_progress', rawInput: ev.input, ...(ev.input.file_path ? { locations: [{ path: ev.input.file_path }] } : {}) }];
  }
  if (ev.type === 'result') {
    const call = x.events.find((e) => e.type === 'tool' && e.id === ev.id);
    if (call?.name === 'TodoWrite') return [];
    const content = ev.patch && !ev.error
      ? [{ type: 'diff', changes: [{ operation: ev.patch.op, path: ev.patch.path }], patch: { format: 'git_patch', text: ev.patch.text } }]
      : [{ type: 'content', content: text(cut(ev.text)) }];
    return [{ sessionUpdate: 'tool_call_update', toolCallId: ev.id, status: ev.error ? 'failed' : 'completed', content }];
  }
  return [];
}

// what T3 adds around a person's words
function unwrap(s) {
  let t = s;
  const m = t.match(/<user_request>\n([\s\S]*)\n<\/user_request>/);
  if (m) t = m[1];
  return t.replace(/^\[T3 Code: [^\n]*\]\n\n/, '');
}

const sessions = new Map(Object.entries(memory.threads).filter(([, m]) => m.session).map(([addr, m]) => [m.session, addr]));
const cwds = new Map();

class Agent {
  constructor(sock) {
    this.sock = sock;
    this.n = 0;
    this.asked = new Map();
    this.live = new Map(); // sessions with a turn open -> that turn's own mark
    this.rest = new Map(); // session -> the exchange a steer left half shown
    readline.createInterface({ input: sock }).on('line', (ln) => this.line(json(ln)));
    sock.on('error', () => {});
    sock.on('close', () => { this.closed = true; log('acp-closed'); });
  }

  write(m) { if (!this.closed) this.sock.write(`${JSON.stringify({ jsonrpc: '2.0', ...m })}\n`); }

  up(sessionId, update) { this.write({ method: 'session/update', params: { sessionId, update } }); }

  ask(method, params) {
    this.n += 1;
    const id = `sb${this.n}`;
    const answer = new Promise((r) => this.asked.set(id, r));
    this.write({ id, method, params });
    return { answer, cancel: () => { this.write({ method: '$/cancel_request', params: { requestId: id } }); this.asked.get(id)?.({}); this.asked.delete(id); } };
  }

  async line(m) {
    if (!m) return;
    log('acp', { method: m.method || 'answer', id: m.id, sid: m.params?.sessionId?.slice(-6) });
    if (!m.method) { this.asked.get(m.id)?.(m.result || {}); this.asked.delete(m.id); return; }
    const h = this[m.method];
    if (m.id === undefined) { if (h) await h.call(this, m.params || {}); return; }
    if (!h) { this.write({ id: m.id, error: { code: -32601, message: `Method not found: ${m.method}` } }); return; }
    try { this.write({ id: m.id, result: await h.call(this, m.params || {}) }); } catch (e) { this.write({ id: m.id, error: { code: -32603, message: e.message } }); }
  }

  initialize() { return { protocolVersion: 2, info: { name: 'swarmbox-tabs', title: 'SwarmBox tabs', version: '0.0.1' }, capabilities: { session: { prompt: { image: {} } } } }; }

  options() { return { configOptions: [{ configId: 'model', name: 'Model', category: 'model', type: 'select', currentValue: MODEL, options: [{ value: MODEL, name: 'Terminal (Claude Code)' }] }] }; }

  'session/new'(p) { const sessionId = `swarmbox-${crypto.randomUUID()}`; cwds.set(sessionId, p.cwd); return { sessionId, ...this.options() }; }

  // the tabs of this folder, for T3's Settings > Providers > Native sessions. A tab that has a thread is given by that thread's session.
  'session/list'(p) {
    const list = [...tabs.values()].filter((t) => t.tr && (!p.cwd || `${real(t.row.dir)}/`.startsWith(`${p.cwd}/`)));
    return { sessions: list.map((t) => ({ sessionId: t.mem.session || `tab-${t.addr}`, cwd: p.cwd || real(t.row.dir), title: t.title, updatedAt: new Date(t.tr.grewAt || Date.now()).toISOString() })) };
  }

  'session/resume'(p) {
    if (p.sessionId.startsWith('tab-')) sessions.set(p.sessionId, p.sessionId.slice(4));
    cwds.set(p.sessionId, p.cwd);
    const tab = tabs.get(sessions.get(p.sessionId));
    if (p.replayFrom && tab?.tr) {
      for (const x of tab.tr.exchanges.slice(-200)) {
        this.up(p.sessionId, { sessionUpdate: 'user_message', messageId: `p-${x.id}`, content: [text(x.text)] });
        for (const ev of x.events) for (const u of updates(ev, x)) this.up(p.sessionId, u);
      }
    }
    return this.options();
  }

  'session/set_config_option'() { return this.options(); }

  // T3's Stop on ACP v2 is session/close with the turn open; the release of an idle session is the same call with none. The tab stays.
  // T3 going down says it too, and drops the connection at once (93 ms measured): then the agent works on.
  async 'session/close'(p) {
    if (this.live.has(p.sessionId)) setTimeout(() => (this.closed ? log('t3-left', {}) : this.stop(p.sessionId)), 400);
    return {};
  }

  // On v2 this is not Stop: T3 sends it when the person writes during a turn ("Steer"), and holds the message until the turn has ended.
  // Claude Code has a queue for that, so nothing is interrupted: the turn ends for T3 only, and the next prompt carries on with the rest.
  async 'session/cancel'(p) {
    const sid = p.sessionId;
    const tab = tabs.get(sessions.get(sid));
    if (!this.live.has(sid) || !tab?.now) return this.stop(sid);
    log('steer', { tab: tab.addr });
    const rest = tab.now;
    this.idle(sid, 'cancelled');
    this.rest.set(sid, rest);
    setTimeout(() => { if (this.rest.get(sid) === rest && !this.closed) { this.rest.delete(sid); this.stop(sid); } }, 4000); // no message came
    return {};
  }

  async stop(sid) {
    const tab = tabs.get(sessions.get(sid));
    log('stop', { tab: tab?.addr });
    this.live.delete(sid);
    if (!tab) return;
    tab.stopped = Date.now();
    await press(tab.addr, '{Esc}');
  }

  'session/prompt'(p) {
    const said = unwrap(p.prompt.filter((b) => b.type === 'text').map((b) => b.text).join('\n'));
    const files = p.prompt.filter((b) => b.type === 'image' && b.data).map((b, i) => {
      const f = path.join(HOME, 'poc', 'uploads', `${Date.now()}-${i}.${(b.mimeType || 'image/png').split('/')[1]}`);
      fs.mkdirSync(path.dirname(f), { recursive: true, mode: 0o700 });
      fs.writeFileSync(f, Buffer.from(b.data, 'base64'), { mode: 0o600 });
      return f;
    });
    setTimeout(() => this.turn(p, said, files).catch((e) => { log('turn-failed', { e: String(e.stack) }); this.say(p.sessionId, `The bridge failed: ${e.message}`); this.idle(p.sessionId); }), 5);
    return {};
  }

  say(sid, t) { this.up(sid, { sessionUpdate: 'agent_message', messageId: crypto.randomUUID(), content: [text(t)] }); }

  idle(sid, stopReason = 'end_turn') { this.live.delete(sid); this.up(sid, { sessionUpdate: 'state_update', state: 'idle', stopReason }); }

  async turn(p, said, files) {
    const sid = p.sessionId;
    const mark = {};
    this.live.set(sid, mark);
    this.up(sid, { sessionUpdate: 'user_message', messageId: crypto.randomUUID(), content: p.prompt });
    this.up(sid, { sessionUpdate: 'state_update', state: 'running' });
    const i = waiting.findIndex((w) => norm(w.words) === norm(said) && (!sessions.has(sid) || sessions.get(sid) === w.tab.addr));
    let tab;
    let x;
    if (i >= 0) { // the terminal's own prompt, come back
      const [w] = waiting.splice(i, 1);
      ({ tab, ex: x } = w);
      sessions.set(sid, tab.addr);
      tab.mem.session = sid;
      save();
      w.arrived();
      if (tab.skipped) { this.say(sid, `_${tab.skipped} earlier messages are in the terminal only._`); tab.skipped = 0; }
    } else if (said.startsWith('Continue where you left off. Your last turn was cut short') && tabs.get(sessions.get(sid))?.tr?.last) {
      // T3 came back from a restart and asks for the rest of a turn. The terminal never stopped: here is the rest.
      tab = tabs.get(sessions.get(sid));
      x = tab.tr.last;
      log('rejoin', { tab: tab.addr, from: x.sent || 0, done: x.done });
    } else {
      if (!sessions.has(sid)) {
        const thread = await this.threadOf(cwds.get(sid) || HOME);
        const own = thread && [...tabs.values()].find((y) => y.mem.thread === thread);
        if (own) { // T3's own /clear: the same thread with a new session. The terminal gets its /clear too.
          sessions.set(sid, own.addr);
          own.mem.session = sid;
          log('cleared-in-t3', { tab: own.addr });
          await this.typeInto(own, sid, '/clear');
        } else await this.open(sid, said, thread);
      }
      tab = tabs.get(sessions.get(sid));
      if (!tab) { this.say(sid, 'This tab is closed in SwarmBox. Start a new thread to open another one.'); return this.idle(sid, 'refusal'); }
      const old = this.rest.get(sid);
      this.rest.delete(sid);
      const typed = this.typeInto(tab, sid, [said, ...files].filter(Boolean).join('\n'));
      if (old) await this.follow(sid, tab, old, { mark, upTo: typed });
      x = await typed;
      if (this.live.get(sid) !== mark) return undefined; // steered or stopped while it waited in the terminal's queue
      if (!x) return this.idle(sid);
      tab.mem.sent = x.id;
      save();
    }
    return this.follow(sid, tab, x, { mark });
  }

  // ACP does not say which thread a session is for. T3's own list does: the newest running one of this folder made by hand, or one with a tab.
  async threadOf(cwd) {
    const list = json((await t3(['thread', 'list', '--project', cwd, '--json'])).out) || [];
    const mine = new Set([...tabs.values()].filter((y) => y.tr?.last && !y.tr.last.done).map((y) => y.mem.thread));
    const live = list.filter((y) => y.providerInstanceId === 'swarmbox' && !['completed', 'failed', 'interrupted', 'cancelled', 'idle'].includes(y.status) && !mine.has(y.threadId));
    log('thread-of', { found: live.map((y) => y.status) });
    return live.sort((a, b) => b.updatedAt.localeCompare(a.updatedAt))[0]?.threadId || null;
  }

  // a thread started in T3 with no tab behind it: a new tab, with an agent of its own
  async open(sid, said, thread) {
    const cwd = cwds.get(sid) || HOME;
    const r = await tabsCmd(['open', '--name', short(said, 30), '--cwd', cwd, '--agent', 'claude']);
    if (!r?.tab) throw new Error(`could not open a tab: ${r?.msg || 'no answer'}`);
    sessions.set(sid, r.tab);
    for (let k = 0; k < 60; k += 1) {
      await sleep(500);
      const s = await screenOf(r.tab);
      if (tabs.has(r.tab) && /^─{6}[\s\S]*^❯/m.test(s) && !dialog(s)) break;
    }
    const tab = tabs.get(r.tab);
    if (tab) { tab.mem.session = sid; if (thread) tab.mem.thread = thread; save(); }
    log('opened', { tab: r.tab });
  }

  async typeInto(tab, sid, words) {
    const left = draft(await screenOf(tab.addr));
    if (left) await press(tab.addr, '{C-s}'); // Claude Code's stash: the draft comes back after this message
    let found;
    const seen = new Promise((r) => { found = r; });
    const t = { text: words, found };
    tab.typed.push(t);
    const t0 = Date.now();
    const slash = /^[/!]/.test(words);
    const drop = () => { const i = tab.typed.indexOf(t); if (i >= 0) tab.typed.splice(i, 1); };
    // `send` checks for some seconds that the text left the input box; the transcript often has it before that, and then nobody waits
    let r = null;
    // `hc send` pastes and presses Enter in 0.2 s, but not over what a person typed and did not send (a draft, or the digit that
    // answered a dialog in the Studio): it waits. Then `swarmbox-tabs send`, which hc holds for 3 s from the last key of the person.
    const send = async () => {
      if (!left) {
        const v = await run('hc', ['send', tab.addr, '--', words], { timeout: 1500 });
        if (v.ok) return { ok: true, by: 'hc' };
        if (!tab.typed.includes(t)) return { ok: true, by: 'late' }; // it is in the transcript
        if (/block|dialog/i.test(v.err + v.out)) return { err: 'dialog_open' };
      }
      return { ...await tabsCmd(['send', tab.addr, '--run', '-', '--queue', ...(slash ? ['--slash'] : [])], words), by: 'tabs' };
    };
    const sending = send().then((v) => { r = v || { err: 'no_answer' }; log('typed', { tab: tab.addr, ms: Date.now() - t0, stash: !!left, r }); return null; });
    await Promise.race([seen, sending]);
    // a message sent while the agent works waits in the terminal's own queue, so this can take as long as the turn before it
    for (let k = 0; ; k += 1) {
      if (r?.err) {
        drop();
        this.say(sid, r.err === 'dialog_open' ? 'Not sent: the terminal has a question open. Answer it in SwarmBox Studio first.' : `Not sent to the terminal: ${r.msg || r.err}`);
        return null;
      }
      const x = await Promise.race([seen, sleep(1000).then(() => null)]);
      if (x) { log('typed-seen', { tab: tab.addr, ms: Date.now() - t0 }); return x; }
      if (tab.stopped > t0) { t.dead = true; return null; }
      if (this.closed || tab.gone) return null; // stays in `typed`: it is T3's message even if T3 left
      if (k > 12 && tab.state !== 'working') { drop(); this.say(sid, slash ? 'Done in the terminal.' : 'The terminal took the message and the transcript has no trace of it.'); return null; }
    }
  }

  // one turn of T3: an exchange of the transcript, from where it is to its end
  async follow(sid, tab, x, { mark, upTo } = {}) {
    tab.now = x;
    let came = false;
    upTo?.then(() => { came = true; });
    let sent = x.sent || 0;
    let draftId = '';
    let draftText = '';
    let looked = 0;
    let quiet = 0;
    let form = null;
    let blocked = 0;
    const t0 = Date.now();
    log('turn', { tab: tab.addr, kind: x.kind, old: !!x.old });
    for (;;) {
      if (this.closed || this.live.get(sid) !== mark) { if (form) form.answered = true; return; }
      while (sent < x.events.length) {
        const ev = x.events[sent];
        sent += 1;
        x.sent = sent;
        for (const u of updates(ev, x)) {
          if (draftId && u.sessionUpdate === 'agent_message') { u.messageId = draftId; draftId = ''; draftText = ''; }
          this.up(sid, u);
        }
        if (ev.type === 'text') log('text', { tab: tab.addr, chars: ev.text.length });
      }
      if (came && sent === x.events.length) return;
      if (x.done && sent === x.events.length) {
        quiet ||= Date.now();
        if (x.old || x.done === 'cancelled' || Date.now() - quiet > 300) break;
      } else quiet = 0;
      if (tab.gone) { this.say(sid, '_The tab was closed in SwarmBox._'); return this.idle(sid, 'cancelled'); }
      if (!x.old && !x.done && Date.now() - looked > 350) {
        looked = Date.now();
        const s = await screenOf(tab.addr);
        let d = tab.state !== 'working' || form ? dialog(s) : null;
        // a dialog with no numbered options: the person at least knows, reads it, and has the two keys every dialog takes
        blocked = tab.state === 'blocked' ? blocked + 1 : 0;
        if (!d && blocked > 3) d = { title: 'The terminal is waiting for you', body: tailOf(s), options: [{ key: '{Enter}', label: 'Press Enter' }, { key: '{Esc}', label: 'Press Esc' }] };
        if (d && !form) form = this.form(sid, tab, d, x);
        if (!d && form && !form.answered) { this.settle(tab, form, x); form = null; }
        if (!d && form?.answered) form = null;
        const w = d ? '' : writing(s);
        // words already in the transcript stay on the screen: only new ones are a draft
        const known = x.events.some((e) => e.type === 'text' && norm(e.text.replace(/[*`#_]/g, '')).startsWith(norm(w.replace(/[*`#_]/g, '')).slice(0, 40)));
        if (w && !known && w !== draftText && sent === x.events.length && tab.state === 'working') {
          draftId ||= `draft-${crypto.randomUUID()}`;
          draftText = w;
          this.up(sid, { sessionUpdate: 'agent_message', messageId: draftId, content: [text(w)] });
        }
        // the turn ended without a word in the transcript (Esc before the first answer)
        if (!d && ['idle', 'done'].includes(tab.state) && Date.now() - Math.max(t0, tab.tr.grewAt) > 8000) break;
      }
      await sleep(60);
    }
    if (upTo) return;
    if (form && !form.answered) await this.settle(tab, form, x); // answered in the terminal, and the turn was over before the next look
    log('turn-end', { tab: tab.addr, done: x.done, ms: Date.now() - t0 });
    this.idle(sid, x.done || 'end_turn');
  }

  // The dialog was answered in the terminal. ACP has no way to take a form back, and T3 keeps the turn open while it waits, so the same
  // answer is given to T3's form with T3's own command.
  async settle(tab, f, x) {
    f.answered = true;
    let got;
    for (let k = 0; k < 20 && !got; k += 1) { await sleep(100); got = x.events.slice(f.from).find((e) => e.type === 'result'); }
    const said = got?.text.match(/="([^"]+)"/)?.[1];
    const o = f.options.find((y) => y.label === said) || (got && !got.error ? f.options[0] : f.options.at(-1));
    const r = await t3(['thread', 'send', tab.mem.thread, '-'], o.label);
    log('dialog-in-terminal', { tab: tab.addr, option: o.label, ok: r.ok, err: r.err.slice(0, 200) });
  }

  // a dialog of the terminal as a form of T3. Not a permission request: T3 answers those by itself in Full access.
  form(sid, tab, d, x) {
    const q = [...x.events].reverse().find((e) => e.type === 'tool' && e.name === 'AskUserQuestion');
    const about = (o) => q?.input.questions?.flatMap((y) => y.options).find((y) => o.label.startsWith(y.label))?.description || o.about;
    const oneOf = d.options.map((o) => ({ const: o.key, title: o.label, ...(about(o) ? { description: about(o) } : {}) }));
    log('dialog', { tab: tab.addr, title: d.title, options: d.options.length });
    this.up(sid, { sessionUpdate: 'state_update', state: 'requires_action' });
    const a = this.ask('elicitation/create', { mode: 'form', sessionId: sid, message: [d.title, d.body].filter(Boolean).join('\n'), requestedSchema: { type: 'object', required: ['choice'], properties: { choice: { type: 'string', title: 'Terminal', oneOf } } } });
    const f = { answered: false, options: d.options, cancel: a.cancel, from: x.events.length };
    a.answer.then(async (r) => {
      if (!r.action || f.answered) return;
      f.answered = true;
      const key = r.action === 'accept' ? String(r.content?.choice || '') : '{Esc}';
      log('dialog-answer', { tab: tab.addr, key });
      await press(tab.addr, key);
      this.up(sid, { sessionUpdate: 'state_update', state: 'running' });
    });
    return f;
  }
}

// ------------------------------------------------------------------------------------------------------------------------------- the loop
async function look() {
  const list = await tabsCmd(['list']);
  if (!Array.isArray(list)) return;
  for (const row of list) {
    const agent = row.agent || row.status?.app || row.cmd;
    if (!/claude/i.test(agent || '')) continue;
    if (!tabs.has(row.tab)) { tabs.set(row.tab, new Tab(row)); log('tab', { tab: row.tab, dir: row.dir }); }
    tabs.get(row.tab).row = row;
  }
  for (const [addr, tab] of tabs) {
    if (list.some((r) => r.tab === addr)) continue;
    tab.gone = true;
    tabs.delete(addr);
    log('closed', { tab: addr });
    if (tab.mem.thread) setTimeout(() => t3(['thread', 'settle', tab.mem.thread]), 1500);
  }
}

fs.rmSync(SOCK, { force: true });
process.umask(0o077);
net.createServer((s) => new Agent(s)).listen(SOCK);
(async () => { for (;;) { await look().catch((e) => log('look-failed', { e: String(e) })); await sleep(700); } })();
setInterval(() => { for (const t of tabs.values()) { try { t.tick(); } catch (e) { log('tick-failed', { e: String(e.stack) }); } } }, 100);
log('start', { pid: process.pid });
