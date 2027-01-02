// The engine of the Chat (docs/chat-mode.md): the conversations of the box whose agents run in program mode. It keeps the rules:
//   - one process per conversation: a conversation is in one chat, or in one tab, never in two places
//   - the state is a fold of the log, and what is owed to the agent follows from the state, never from "I already sent it"
//   - a person's message is written down before it is sent, and is sent once
//   - one answer per request
//   - a command the adapter answers itself waits for no turn, and the agent never hears of it
// It knows no agent by name: what differs is in the adapter of each addon (agent/chat.mjs).
import { spawn } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import fs from 'node:fs';
import net from 'node:net';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { Agents } from '../api/agents.mjs';
import { writeJson } from '../api/files.mjs';
import { outside } from '../api/run.mjs';
import { acp } from './acp.mjs';
import { closedLaunch, homeOf } from './closed.mjs';
import { hunks } from './diff.mjs';
import { launchOf } from './launch.mjs';
import { lineReader, parseJson } from './lines.mjs';
import { MAX_OUTPUT, Session } from './session.mjs';
import { createTabs } from './tabs.mjs';
import { usageText } from './usage.mjs';

const HOLDER = path.join(path.dirname(fileURLToPath(import.meta.url)), 'holder.mjs');
const DAY = 86400000;
const START_MS = 15000;
const WAKE_MS = 1500;                  // how long a message waits to know that the agent woke
const TRIM_BYTES = Number(process.env.SWARMBOX_TEST_CHAT_TRIM_BYTES || 256 * 1024); // a log is trimmed when it grew by this much since the last time
const FORCE_STOP_MS = Number(process.env.SWARMBOX_TEST_CHAT_FORCE_MS || 3000); // a second Stop this long after the first ends the process
const ASIDE_MS = 20000;                // a command of the adapter with no answer by then has failed
export const DEFAULT_KEEP_DAYS = 30;
export const DEFAULT_SLEEP_MIN = 30;

export class ChatError extends Error {
  constructor(code, message, status = 409, more = {}) {
    super(message);
    Object.assign(this, { code, status, more });
  }
}

const number = (raw, def) => {
  const s = String(raw ?? '').trim();
  const v = Number(s);
  return s !== '' && Number.isFinite(v) && v >= 0 ? v : def;
};
// The process that holds an agent: it outlives this one.
function startHolder(dir, env) {
  const child = spawn(process.execPath, [HOLDER, dir], { detached: true, stdio: 'ignore', env });
  child.unref();
  return child;
}
const sizeOf = (f) => { try { return fs.statSync(f).size; } catch (_) { return 0; } };

export function createEngine(options = {}) {
  const env = options.env || process.env;
  const home = env.HOME || '/';
  const xdg = env.XDG_STATE_HOME && env.XDG_STATE_HOME.startsWith('/') ? env.XDG_STATE_HOME : path.join(home, '.local', 'state');
  const stateDir = options.stateDir || path.join(xdg, 'swarmbox', 'chat');
  const runDir = options.runDir || path.join(env.SB_RUN_DIR || '/tmp/swarmbox', 'chat');
  const closedDir = path.join(stateDir, 'closed');
  const keepDays = number(env.SWARMBOX_CHAT_KEEP_DAYS, DEFAULT_KEEP_DAYS);
  const sleepMs = number(env.SWARMBOX_CHAT_SLEEP_MINUTES, DEFAULT_SLEEP_MIN) * 60000;
  const launch = options.launch || launchOf;
  const holder = options.holder || startHolder;
  const tabs = options.tabs || createTabs({ env });
  const log = options.log || (() => {});
  const registry = options.registry || new Agents({ env, log });
  const boot = randomUUID().slice(0, 8);
  const chats = new Map();
  const adapters = new Map();
  const watchers = new Set(); // of every chat's summary
  const timers = [];
  let stopped = false;

  // ---- the agents

  async function adapterOf(id) {
    const agent = await registry.named(id);
    if (!agent || !agent.hooks.chat) throw new ChatError('no_chat', `${id || 'this agent'} has no chat`, 400);
    if (!adapters.has(agent.id)) {
      const { default: make } = await import(pathToFileURL(path.join(agent.dir, 'chat.mjs')).href);
      adapters.set(agent.id, make({ acp, hunks, usageText, env, maxOutput: MAX_OUTPUT }));
    }
    return { agent, adapter: adapters.get(agent.id) };
  }

  async function agents() {
    const out = [];
    for (const a of await registry.list({ installed: true })) {
      if (!a.hooks.chat) continue;
      try {
        const { adapter } = await adapterOf(a.id);
        out.push({ id: a.id, label: a.label, modes: adapter.modes, ask: adapter.ask, bypass: adapter.bypass, can: { ...adapter.can, ...(adapter.closed ? { closed: true } : {}) } });
      } catch (err) { log(`the chat adapter of ${a.id} does not load: ${err.message}`); }
    }
    return out;
  }

  // ---- the state on disk

  const fileOf = (S, name) => path.join(stateDir, S.id, name);
  const logOf = (S) => fileOf(S, 'log.jsonl');
  const sockOf = (S) => path.join(runDir, `${S.id}.sock`);
  const saveMeta = (S) => writeJson(fileOf(S, 'meta.json'), S.meta);

  // Addresses are never used twice: a tab list, a prompt history or a layout may still name an old one.
  function nextId() {
    const file = path.join(stateDir, 'next.json');
    let n = 1;
    try { n = JSON.parse(fs.readFileSync(file, 'utf8')).next || 1; } catch (_) {}
    for (const f of fs.readdirSync(stateDir)) if (/^c\d+$/.test(f)) n = Math.max(n, Number(f.slice(1)) + 1);
    writeJson(file, { next: n + 1 });
    return `c${n}`;
  }

  // The agent's process writes nothing while it sleeps: then the engine writes the log itself. With a holder alive only the holder writes.
  async function write(S, d, v) {
    if (S.starting) await S.starting.catch(() => {});
    if (S.sock) {
      const written = await new Promise((resolve) => {
        S.echoes.push({ d, v: JSON.stringify(v), resolve });
        S.sock.write(`${JSON.stringify({ log: [{ d, v }] })}\n`);
      });
      if (written) return; // else the holder ended first: the line is ours to write
    }
    const line = { t: Date.now(), d, v };
    fs.appendFileSync(logOf(S), `${JSON.stringify(line)}\n`, { mode: 0o600 });
    S.offset = sizeOf(logOf(S));
    S.feed(line);
  }

  function readLog(S) {
    let buf;
    try { buf = fs.readFileSync(logOf(S)); } catch (_) { return; }
    const end = buf.lastIndexOf(10) + 1;
    if (end < buf.length) fs.truncateSync(logOf(S), end); // a line cut by a crash: the next one must not continue it
    lineReader((line) => {
      const m = parseJson(line);
      if (!m) return;
      try { S.feed(m); } catch (err) { log(`${S.id}: a line of the log was not understood: ${err.message}`); }
    })(buf.subarray(0, end));
    S.offset = end;
  }

  function trimLog(S) {
    const file = logOf(S);
    if (S.sock || S.starting || !S.adapter.trim || sizeOf(file) - (S.meta.trimmed || 0) < TRIM_BYTES) return;
    const lines = fs.readFileSync(file, 'utf8').split('\n').map(parseJson).filter(Boolean);
    const text = S.adapter.trim(lines).map((l) => `${JSON.stringify(l)}\n`).join('');
    const tmp = `${file}.tmp`;
    fs.writeFileSync(tmp, text, { mode: 0o600 });
    fs.renameSync(tmp, file);
    S.offset = Buffer.byteLength(text);
    S.meta.trimmed = S.offset;
    saveMeta(S);
  }

  const closedOnes = () => { try { return fs.readdirSync(closedDir); } catch (_) { return []; } };

  function sweepClosed() {
    for (const n of closedOnes()) {
      const dir = path.join(closedDir, n);
      let closed = { at: 0 };
      try { closed = JSON.parse(fs.readFileSync(path.join(dir, 'closed.json'), 'utf8')); } catch (_) { closed.at = fs.statSync(dir).mtimeMs; }
      // with 0 days only the logs that are the last copy of a conversation are here: they get the default time
      const days = closed.only_copy ? Math.max(keepDays, DEFAULT_KEEP_DAYS) : keepDays;
      if (Date.now() - closed.at >= days * DAY) fs.rmSync(dir, { recursive: true, force: true });
    }
  }

  // ---- the process

  function attach(S) {
    return new Promise((resolve) => {
      const c = net.connect(sockOf(S));
      let live = false;
      c.on('error', () => resolve(false));
      c.on('connect', () => {
        S.sock = c;
        S.inflight = new Set();
        c.write(`${JSON.stringify({ from: S.offset })}\n`);
      });
      c.on('close', () => {
        if (S.sock !== c) return;
        S.sock = null;
        for (const e of S.echoes.splice(0)) e.resolve(false);
        for (const f of S.onEnd.splice(0)) f();
        for (const x of S.calls.values()) x.reject(new Error('the agent ended before it answered'));
        S.calls.clear();
        // the holder itself was killed: its agent lost its input and ends, and nobody wrote that down
        if (S.info.proc && !stopped) write(S, 'end', { code: null, signal: 'SIGKILL' }).catch(() => {});
        resolve(false);
      });
      c.on('data', lineReader((line, bytes) => {
        const m = parseJson(line);
        if (!m) return;
        if (m.d === 'live') { live = true; pump(S); resolve(true); return; }
        S.offset += bytes;
        try { S.feed(m); } catch (err) { log(`${S.id}: a message was not understood: ${err.message}`); }
        const e = S.echoes.findIndex((x) => x.d === m.d && x.v === JSON.stringify(m.v));
        if (e >= 0) S.echoes.splice(e, 1)[0].resolve(true);
        if (live) pump(S);
      }));
    });
  }

  function send(S, list) {
    if (!S.sock || !list.length) return;
    S.sock.write(`${JSON.stringify({ send: list })}\n`);
  }

  // The person's messages that go now. One that asked for the end of the turn (`after_turn`) waits for it, one at a time; so does every one
  // for an agent that reads nothing in the middle of a turn (`oneByOne`).
  function due(S) {
    if (S.adapter.holds && S.adapter.holds(S)) return [];
    const quiet = !S.info.turn && !S.asks.size;
    const waits = (w) => (w.after_turn ? !quiet : S.adapter.oneByOne && S.info.turn);
    let sent = [...S.wants.values()].some((w) => S.inflight.has(w.id));
    return [...S.wants.values()].filter((w) => {
      if (!S.inflight.has(w.id) && (waits(w) || (sent && (w.after_turn || S.adapter.oneByOne)))) return false;
      sent = true;
      return true;
    });
  }

  // What the state owes the agent now. The holder drops a message it already sent, whichever engine asks; `inflight` only spares the asking.
  function pump(S) {
    if (!S.sock) return;
    const owed = S.adapter.next(S);
    if (S.meta.profile) for (const a of S.asks.values()) owed.push(S.adapter.answer(S, a, { option: ((a.options || []).find((o) => o.role === 'deny') || { id: 'cancel' }).id })); // nobody is there to be asked
    if (S.adapter.ready(S)) for (const w of due(S)) owed.push(S.adapter.prompt(S, w));
    const fresh = owed.filter((m) => !S.inflight.has(m.w));
    for (const m of fresh) S.inflight.add(m.w);
    send(S, fresh);
  }

  async function elsewhere(nativeId, self = null) {
    if (!nativeId) return;
    for (const S of chats.values()) {
      if (S !== self && S.info.nativeId === nativeId) throw new ChatError('in_use', `this conversation is already open in ${S.id}`, 409, { chat: S.id });
    }
    const tab = await tabs.holding(nativeId);
    if (tab && !(self && self.info.tab === tab)) throw new ChatError('in_use_tab', `this conversation is open in the tab ${tab}: close it there first`, 409, { tab });
  }

  async function up(S, { load = false } = {}) {
    if (S.sock) return;
    if (S.starting) { await S.starting; return; }
    if (S.info.place === 'terminal') throw new ChatError('in_terminal', 'this conversation is open in the terminal');
    S.starting = (async () => {
      const { agent } = await adapterOf(S.info.agent);
      if (!fs.existsSync(S.info.cwd)) throw new ChatError('no_folder', `the folder is gone: ${S.info.cwd}`);
      const id = S.info.nativeId;
      await elsewhere(id, S);
      const resume = id ? { id, load: load || Boolean(S.meta.load) } : null;
      let start;
      if (S.meta.profile) start = await closedLaunch(agent, S.adapter, S, resume, { env, dir: path.join(stateDir, S.id) });
      else {
        const given = await launch(agent, { cwd: S.info.cwd, yolo: S.info.mode === S.adapter.bypass, env, chat: S.id, context: S.meta.context !== false });
        const own = await S.adapter.command(S, given, resume);
        start = { cmd: given.cmd, args: own.args, env: { ...given.env, ...own.env }, unset: given.unset || [] };
      }
      const sock = sockOf(S);
      try { fs.unlinkSync(sock); } catch (_) {}
      fs.writeFileSync(fileOf(S, 'start.json'), JSON.stringify({ ...start, cwd: S.info.cwd, resume, sock }), { mode: 0o600 });
      S.offset = sizeOf(logOf(S));
      const run = S.info.run;
      let gone = false;
      holder(path.join(stateDir, S.id), outside(env)).on('exit', () => { gone = true; });
      for (const end = Date.now() + START_MS; Date.now() < end;) {
        await new Promise((r) => setTimeout(r, 15));
        if (fs.existsSync(sock) && await attach(S)) {
          if (S.meta.load) { delete S.meta.load; saveMeta(S); }
          return;
        }
        if (gone) break;
      }
      // it ended before anybody could listen: its log says why
      if (gone) readTail(S);
      if (S.info.run === run || S.info.error) throw new ChatError('no_start', S.info.error || 'the agent did not start', 502);
    })();
    try { await S.starting; } finally { S.starting = null; }
  }

  function readTail(S) {
    const file = logOf(S);
    const size = sizeOf(file);
    if (size <= S.offset) return;
    const fd = fs.openSync(file, 'r');
    const buf = Buffer.alloc(size - S.offset);
    try { fs.readSync(fd, buf, 0, buf.length, S.offset); } finally { fs.closeSync(fd); }
    lineReader((line) => { const m = parseJson(line); if (m) S.feed(m); })(buf);
    S.offset = size;
  }

  async function down(S) {
    if (S.starting) await S.starting.catch(() => {});
    if (S.sock) {
      await new Promise((resolve) => {
        S.onEnd.push(resolve);
        S.sock.write('{"stop":true}\n');
      });
    }
    try { trimLog(S); } catch (err) { log(`${S.id}: the log was not trimmed: ${err.message}`); }
  }

  // Do something to a running agent: wake it, wait until it can listen, send.
  async function act(S, make) {
    await up(S);
    await until(S, () => S.adapter.ready(S) || S.info.login || S.info.error || !S.sock, START_MS);
    if (!S.sock || !S.adapter.ready(S)) throw new ChatError(S.info.login ? 'login' : 'not_ready', S.info.error || 'the agent is not ready');
    send(S, make());
  }

  // One message to the running agent, and its answer: for the commands of an adapter. A turn goes on beside it.
  async function ask(S, m) {
    let answer = null;
    await act(S, () => {
      answer = new Promise((resolve, reject) => { S.calls.set(m.w, { resolve, reject }); });
      return [m];
    });
    return answer;
  }

  // The adapter's own command in what the person wrote: { run, args }, or null when it is a message like any other. The longest name wins.
  function commandIn(S, text) {
    const said = text.trim();
    if (said[0] !== '/') return null;
    const names = Object.keys(S.adapter.commands || {}).sort((a, b) => b.length - a.length);
    const name = names.find((c) => said === `/${c}` || (said.startsWith(`/${c}`) && /\s/.test(said[c.length + 1])));
    return name ? { run: S.adapter.commands[name], args: said.slice(name.length + 1).trim() } : null;
  }

  // `run` gives Markdown, or null: then it goes to the agent as a message.
  async function answerAside(S, { id, text }, { run, args }) {
    let timer = null;
    const late = new Promise((_, reject) => { timer = setTimeout(() => reject(new Error('it did not answer in time')), options.asideMs ?? ASIDE_MS).unref(); });
    let said;
    try {
      const { agent } = await adapterOf(S.info.agent);
      said = await Promise.race([run(S, args, { cmd: agent.cmd, ask: (m) => ask(S, m) }), late]);
      said = said === null ? null : { text: String(said).slice(0, MAX_OUTPUT) };
    } catch (err) { said = { error: err.message }; } finally { clearTimeout(timer); }
    if (!chats.has(S.id) || stopped) return;
    if (said) await write(S, 'answer', { id, ...said });
    else await give(S, { id, text });
  }

  function until(S, test, ms) {
    return new Promise((resolve) => {
      if (test()) { resolve(true); return; }
      const end = Date.now() + ms;
      // looked at by the clock too: an agent that wakes as it slept becomes ready with no change to tell
      const timer = setInterval(() => { if (test()) done(true); else if (Date.now() >= end) done(false); }, 50);
      const look = () => { if (test()) done(true); };
      const done = (v) => { S.subs.delete(look); clearInterval(timer); resolve(v); };
      S.subs.add(look);
    });
  }

  // ---- the conversations

  function add(id, meta, adapter) {
    const S = new Session(id, meta, adapter);
    Object.assign(S, { offset: 0, sock: null, starting: null, inflight: new Set(), echoes: [], onEnd: [], answered: new Set(), used: Date.now(), tail: null });
    chats.set(id, S);
    let due = null;
    S.subs.add(() => {
      S.used = Date.now();
      due ??= setTimeout(() => { due = null; if (chats.has(id)) tell(S); }, options.summaryMs ?? 60);
    });
    return S;
  }
  const tell = (S) => { bind(S); const o = { op: 'chat', chat: S.summary(), listed: S.meta.listed !== false }; for (const f of watchers) f(o); };

  // Which conversation this address shows, where the status line writes it for a tab: what reads an agent's transcript (the Sysop, the
  // stuck detector) finds a chat's the same way.
  const bindingOf = (S) => path.join(env.SB_RUN_DIR || '/tmp/swarmbox', 'tabs', `${S.id}.session.json`);
  function bind(S) {
    const { nativeId, cwd, agent } = S.info;
    const file = (nativeId && S.adapter.record && S.adapter.record(S)) || '';
    const key = `${nativeId}\0${file}`;
    if (!nativeId || S.bound === key || S.meta.profile) return;
    S.bound = key;
    try {
      fs.mkdirSync(path.dirname(bindingOf(S)), { recursive: true, mode: 0o700 });
      writeJson(bindingOf(S), { tab: S.id, session_id: nativeId, transcript_path: file, cwd, agent, updated_at: Math.floor(Date.now() / 1000) });
    } catch (err) { log(`${S.id}: its session was not written down: ${err.message}`); }
  }

  function get(id) {
    const S = chats.get(id);
    if (!S) throw new ChatError('no_such_chat', `no chat ${id}`, 404);
    return S;
  }

  // What the terminal wrote in the agent's own transcript since we last looked.
  async function follow(S) {
    if (!S.tail) return;
    const size = sizeOf(S.tail.file);
    if (size <= S.tail.at) return;
    const buf = Buffer.alloc(size - S.tail.at);
    const fd = fs.openSync(S.tail.file, 'r');
    try { fs.readSync(fd, buf, 0, buf.length, S.tail.at); } finally { fs.closeSync(fd); }
    const end = buf.lastIndexOf(10) + 1;
    S.tail.at += end;
    const lines = [];
    lineReader((line) => { const v = parseJson(line); if (v && S.adapter.wanted(v)) lines.push(v); })(buf.subarray(0, end));
    for (const v of lines) await write(S, 'hist', v);
  }
  const tailOf = (S, at = null) => {
    const file = S.adapter.record ? S.adapter.record(S) : null;
    return file ? { file, at: at === null ? sizeOf(file) : at } : null;
  };

  // A conversation that began in a terminal of the box goes on here. `argv`: the words its program runs with, when the caller knows them; a
  // terminal that asks before it acts gives a chat that asks.
  // The one conversation of `list` (an adapter's past) written since `at` that no chat and no other tab has: '' for none, null for several.
  async function onlySince(list, at) {
    const open = new Set([...chats.values()].map((S) => S.info.nativeId));
    const free = [];
    const since = (t) => (t % 1000 ? t >= at : t >= Math.floor(at / 1000) * 1000); // some agents write whole seconds
    for (const c of list) if (since(c.at) && !open.has(c.id) && !(await tabs.holding(c.id))) free.push(c.id);
    return free.length > 1 ? null : free[0] || '';
  }

  // The conversation a terminal shows. Only some agents name it in the tab; for the others it is the one it was started with, or the only one
  // written in that folder since the terminal is there. When it cannot be told, the terminal is left alone.
  async function shownIn(row, { adapter, agent, cwd, words, created }) {
    const named = tabs.sessionOf(row.tab);
    if (named) return named;
    const list = await adapter.past(cwd, agent.cmd);
    const asked = list.find((c) => words.includes(c.id));
    if (asked) return asked.id;
    const only = await onlySince(list, Number(created) || 0);
    const twin = async () => ((await tabs.list()) || []).some((t) => t.tab !== row.tab && t.agent === row.agent && t.dir === row.dir && !tabs.sessionOf(t.tab));
    const older = !only && list.length && words.some((w) => /^(resume|--(resume|continue|session)\b)/.test(w));
    if (only === null || older || (only && await twin())) throw new ChatError('not_told', `which conversation of ${cwd} is open in ${row.tab} cannot be told`);
    return only;
  }

  const adopting = new Map();
  /** The conversation of a terminal goes on as a chat. Asked again meanwhile, it is the same chat. */
  function adopt(what) {
    const tab = String(what.tab);
    if (!adopting.has(tab)) adopting.set(tab, adopted(what).finally(() => adopting.delete(tab)));
    return adopting.get(tab);
  }

  async function adopted({ tab, argv, created, labels }) {
    const row = await tabs.find(String(tab));
    if (!row) throw new ChatError('no_such_tab', `no tab ${tab}`, 404);
    const { agent, adapter } = await adapterOf(row.agent);
    needsQuietTab(row);
    let cwd = path.resolve(String(row.dir || home).replace(/^~(?=\/|$)/, home));
    try { cwd = fs.realpathSync(cwd); } catch (_) { throw new ChatError('no_folder', `the folder is gone: ${cwd}`, 400); }
    const nativeId = await shownIn(row, { adapter, agent, cwd, words: Array.isArray(argv) ? argv.map(String) : [], created });
    // A terminal nobody wrote in yet has nothing to go on with: the chat starts new. One whose conversation is not where the chat would look
    // for it stays open: an empty chat in its place looks like a conversation that was lost.
    let kept = false;
    if (nativeId && adapter.begun) {
      kept = adapter.begun(adapter.record({ info: { cwd, nativeId } }));
      const said = tabs.recordOf(row.tab);
      if (!kept && said && adapter.begun(said)) throw new ChatError('not_carried', `the conversation ${nativeId} is not one of ${cwd}`);
    } else if (nativeId) kept = (await adapter.past(cwd, agent.cmd)).some((c) => c.id === nativeId);
    const { yolo } = await launch(agent, { cwd, yolo: true, env, chat: '', context: false });
    const auto = yolo.length > 0 && Array.isArray(argv) && yolo.every((w) => argv.includes(w));
    await tabs.close(row.tab);
    return create({ agent: agent.id, cwd, labels, mode: auto ? adapter.bypass : adapter.ask, ...(kept ? { resume: nativeId } : {}), title: row.title && row.title !== path.basename(cwd) ? row.title : '', title_source: row.title_source === 'user' ? 'user' : 'auto' });
  }

  async function create({ owner = null, listed = true, profile = null, agent, cwd, mode, model, effort, resume, title, title_source: source, labels, context, text, images, message_id: messageId }) {
    const { agent: a, adapter } = await adapterOf(agent);
    if (profile && (!adapter.closed || mode || resume)) throw new ChatError('unsupported', `${a.id} cannot be closed${adapter.closed ? ' in a mode or in a conversation of before' : ''}`, 400);
    const dir = path.resolve(String(cwd || home).replace(/^~(?=\/|$)/, home));
    let real = '';
    try { real = fs.realpathSync(dir); } catch (_) {}
    if (!profile && (!real || !fs.statSync(real).isDirectory())) throw new ChatError('no_folder', `not a folder: ${dir}`, 400);
    if (resume) await elsewhere(String(resume));
    const known = adapter.modes.map((m) => m.id);
    const chosen = profile ? null : mode || (env.SWARMBOX_YOLO === '0' ? adapter.ask : adapter.bypass);
    if (mode && known.length > 1 && !known.includes(mode)) throw new ChatError('bad_mode', `unknown mode ${mode}`, 400);
    const id = nextId();
    fs.mkdirSync(path.join(stateDir, id), { recursive: true, mode: 0o700 });
    if (profile) real = homeOf(path.join(stateDir, id)).work;
    const meta = {
      agent: a.id, cwd: real, mode: chosen, model: model || null, created: Date.now(), labels: { ...labels },
      ...(context === false ? { context: false } : {}), ...(owner ? { owner } : {}), ...(listed ? {} : { listed: false }), ...(profile ? { profile } : {}),
    };
    if (title) Object.assign(meta.labels, { 'swarmbox.title': String(title).slice(0, 60), 'swarmbox.title_source': source === 'auto' ? 'auto' : 'user' });
    const S = add(id, meta, adapter);
    if (effort) S.info.effort = effort;
    if (resume) {
      await write(S, 'place', { place: 'chat', nativeId: String(resume) });
      if (adapter.record) {
        S.tail = tailOf(S, 0);
        await follow(S);
        S.tail = null;
      } else meta.load = true; // its history comes from the agent, at the next start
    }
    if (effort) await write(S, 'settings', { effort });
    saveMeta(S);
    tell(S);
    if (text || (images && images.length)) {
      // the chat is there and says why; the page gets the message back
      try { await prompt(S, { text, images, id: messageId }); } catch (err) { return { id, refused: { error: err.code || 'internal', message: err.message } }; }
    } else up(S).catch((err) => failed(S, err));
    return { id };
  }

  function failed(S, err) {
    log(`${S.id}: ${err.message}`);
    if (chats.has(S.id) && !S.info.error) S.patch({ error: err.message });
  }

  // `when`: idle waits for the end of the turn, if_idle is refused while the agent has something to do; else it goes at once.
  async function prompt(S, { text, images = [], id, when }) {
    const clean = String(text || '');
    if (!clean.trim() && !images.length) throw new ChatError('empty', 'nothing to send', 400);
    if (S.info.place === 'terminal') throw new ChatError('in_terminal', 'this conversation is open in the terminal');
    for (const i of images) if (!/^image\/(png|jpeg|gif|webp)$/.test(i.mime) || typeof i.data !== 'string') throw new ChatError('bad_image', 'not a picture', 400);
    // the window may name its message, so that asking again after a lost answer sends nothing twice
    const want = { id: /^[0-9a-f-]{36}$/.test(id || '') ? id : randomUUID(), text: clean, at: Date.now(), ...(images.length ? { images } : {}), ...(when === 'idle' ? { after_turn: true } : {}) };
    if (S.has(want.id) || S.wants.has(want.id)) return { id: want.id, again: true };
    if (when === 'if_idle') {
      needsPause(S);
      if (S.wants.size) throw new ChatError('busy', 'a message waits already');
    }
    if (S.info.error || S.info.login) S.patch({ error: null, login: false });
    if ((S.meta.labels || {})['swarmbox.parked']) { delete S.meta.labels['swarmbox.parked']; saveMeta(S); tell(S); } // whoever writes in it has it at work again
    const own = images.length ? null : commandIn(S, clean);
    if (own) {
      await write(S, 'aside', { id: want.id, text: clean });
      answerAside(S, want, own).catch((err) => log(`${S.id}: ${err.message}`));
      return { id: want.id };
    }
    return give(S, want);
  }

  // A message for the agent: written down, then sent when it can listen.
  async function give(S, want) {
    await write(S, 'want', want);
    if (S.sock && S.adapter.stuck && S.adapter.stuck(S)) await down(S); // it could not start: try it afresh
    const wakes = !S.sock && Boolean(S.info.nativeId);
    try {
      await up(S);
      pump(S);
      // one that cannot start again says so at once, and the message goes back to who wrote it
      if (wakes) await until(S, () => S.adapter.ready(S) || !S.sock || S.info.login || !S.wants.has(want.id), WAKE_MS);
      if (wakes && !S.sock && S.info.error && S.wants.has(want.id)) throw new ChatError('no_start', S.info.error, 502);
    } catch (err) {
      await write(S, 'unwant', { id: want.id });
      if (!S.info.error) S.patch({ error: err.message });
      throw err;
    }
    return { id: want.id };
  }

  const needsPause = (S) => { if (S.info.turn || S.asks.size) throw new ChatError('busy', 'it is working: stop it or wait'); };

  async function settings(S, patch, make) {
    if (S.info.place === 'terminal') throw new ChatError('in_terminal', 'this conversation is open in the terminal');
    if (!S.sock && !S.starting) await write(S, 'settings', patch); // it starts with them the next time
    else await act(S, make);
    for (const k of ['mode', 'model']) if (patch[k]) S.meta[k] = patch[k];
    saveMeta(S);
    return {};
  }

  const calls = {
    prompt,
    async unwant(S, { id }) {
      if (!S.wants.has(id) || S.inflight.has(id)) throw new ChatError('sent', 'it was already sent');
      await write(S, 'unwant', { id });
      return {};
    },
    async stop(S) {
      for (const w of [...S.wants.keys()]) if (!S.inflight.has(w)) await write(S, 'unwant', { id: w, lost: true });
      if (!S.sock || !S.info.turn) return {};
      if (S.info.activity === 'stopping' && Date.now() - S.stopAt > FORCE_STOP_MS) { await down(S); return { forced: true }; }
      if (S.info.activity !== 'stopping') S.stopAt = Date.now();
      send(S, S.adapter.stop(S));
      return {};
    },
    async answer(S, r) {
      const a = S.asks.get(r.ask);
      const once = `${S.info.run}:${r.ask}`; // an agent that starts again counts its requests from zero again
      if (!a || S.answered.has(once)) throw new ChatError('answered', 'it was already answered');
      const choice = r.option;
      if (choice !== undefined && choice !== 'cancel' && !(a.options || []).some((o) => o.id === choice) && !(a.kind === 'question' && choice === 'deny')) {
        throw new ChatError('bad_option', 'not one of the options', 400);
      }
      if (choice === undefined && a.kind !== 'question') throw new ChatError('bad_option', 'choose one of the options', 400);
      if (choice === undefined && !a.questions.every((q) => [].concat((r.answers || {})[q.id] ?? []).join(''))) throw new ChatError('bad_option', 'a question has no answer', 400);
      S.answered.add(once);
      send(S, [S.adapter.answer(S, a, r)]);
      return {};
    },
    model: (S, { model }) => settings(S, { model }, () => S.adapter.setModel(S, model)),
    effort: (S, { effort }) => settings(S, { effort }, () => S.adapter.setEffort(S, effort)),
    // Another profile in place of the one before: its process starts again with the next message.
    async profile(S, { profile }) {
      if (!S.meta.profile) throw new ChatError('unsupported', 'this conversation has no profile', 400);
      if (JSON.stringify(profile) === JSON.stringify(S.meta.profile)) return {};
      needsPause(S);
      S.meta.profile = profile;
      saveMeta(S);
      await down(S);
      return {};
    },
    async mode(S, { mode }) {
      if (S.meta.profile) throw new ChatError('unsupported', 'a closed agent has no modes', 400);
      if (!S.info.modes.some((m) => m.id === mode)) throw new ChatError('bad_mode', `unknown mode ${mode}`, 400);
      if (mode === S.info.mode) return {};
      if ((S.sock || S.starting) && S.adapter.restartFor && S.adapter.restartFor(S, mode)) {
        needsPause(S);
        await down(S);
        await settings(S, { mode });
        await up(S);
        return { restarted: true };
      }
      return settings(S, { mode }, () => S.adapter.setMode(S, mode));
    },
    async task(S, { task }) { if (S.adapter.stopTask) send(S, S.adapter.stopTask(S, task)); return {}; },
    async labels(S, { labels }) {
      for (const [k, v] of Object.entries(labels || {})) {
        if (!/^[a-zA-Z0-9._-]{1,64}$/.test(k)) throw new ChatError('bad_label', `invalid label ${k}`, 400);
        if (v === '' || v === null) delete S.meta.labels[k]; else S.meta.labels[k] = String(v).slice(0, 512);
      }
      saveMeta(S);
      tell(S);
      return { labels: S.meta.labels };
    },
    async sleep(S) { needsPause(S); await down(S); return {}; },
    async terminal(S) {
      if (S.meta.profile) throw new ChatError('unsupported', 'a closed agent has no terminal', 400);
      return moving(S, 'terminal', () => toTerminal(S));
    },
    async chat(S) { return moving(S, 'chat', () => toChat(S, { gone: false })); },
    async close(S) {
      if (S.info.place === 'terminal' && S.info.tab) await tabs.close(S.info.tab).catch(() => {});
      await down(S);
      chats.delete(S.id);
      fs.rmSync(bindingOf(S), { force: true });
      const dir = path.join(stateDir, S.id);
      const onlyCopy = Boolean(S.items.length && !(S.info.nativeId && S.adapter.kept(S)));
      if (!S.meta.profile && (keepDays > 0 || onlyCopy)) { // what a closed one leaves is its service's to keep
        fs.mkdirSync(closedDir, { recursive: true, mode: 0o700 });
        writeJson(path.join(dir, 'closed.json'), { at: Date.now(), native_id: S.info.nativeId, ...(onlyCopy ? { only_copy: true } : {}) });
        fs.renameSync(dir, path.join(closedDir, S.id));
      } else fs.rmSync(dir, { recursive: true, force: true });
      for (const f of watchers) f({ op: 'gone', id: S.id, listed: S.meta.listed !== false });
      for (const f of S.subs) f({ op: 'gone' });
      return { kept: !S.meta.profile && (keepDays > 0 || onlyCopy) };
    },
  };

  // ---- the terminal: the same conversation in the agent's own screen, a tab of the box

  // Asked again for the move it is making, by a core that fell meanwhile or a second press: the same move, and the same answer.
  async function moving(S, to, f) {
    if (S.moving && S.moving.to !== to) throw new ChatError('moving', 'it is already moving');
    S.moving ||= { to, done: f().finally(() => { S.moving = null; }) };
    return S.moving.done;
  }

  async function toTerminal(S) {
    if (S.info.place === 'terminal') return { tab: S.info.tab };
    needsPause(S);
    // an agent that never started has no conversation to open, unless it is there to sign in
    if (!S.info.nativeId && !S.info.login) {
      await up(S);
      await until(S, () => S.info.nativeId || S.info.login || S.adapter.ready(S) || !S.sock, START_MS);
    }
    await down(S);
    const { agent } = await adapterOf(S.info.agent);
    // Some agents write a conversation down at its first message only: before it there is nothing to open there, and the terminal starts new.
    const fresh = Boolean(S.info.nativeId) && !S.items.some((i) => i.type === 'user' && !i.aside) && !S.adapter.kept(S);
    if (fresh) S.info.nativeId = null;
    const own = S.adapter.terminal(S);
    S.tail = tailOf(S);
    const tab = await tabs.open({ agent: agent.id, cwd: S.info.cwd, title: S.title(), args: own.args, yolo: own.yolo, chat: S.id, labels: S.meta.labels });
    await write(S, 'place', { place: 'terminal', tab, ...(fresh ? { nativeId: null } : {}) });
    return { tab };
  }

  async function toChat(S, { gone }) {
    if (S.info.place !== 'terminal') return {};
    const { tab } = S.info;
    if (!gone) needsQuietTab(await tabs.find(tab));
    const known = S.info.nativeId;
    let now = tabs.sessionOf(tab);
    if (!gone) await tabs.close(tab);
    if (!now && !known) now = await onlySince(await S.adapter.past(S.info.cwd, (await adapterOf(S.info.agent)).agent.cmd), S.placed) || '';
    if (now && now !== known) { // a /clear or a /resume there: another conversation
      await write(S, 'wipe', null);
      S.patch({ nativeId: now });
      S.tail = tailOf(S, 0);
    }
    await follow(S);
    S.tail = null;
    await write(S, 'place', { place: 'chat', nativeId: now || known, back: true });
    if (!S.adapter.record && S.info.nativeId) await up(S, { load: true });
    return {};
  }
  function needsQuietTab(row) {
    const state = row && row.status && row.status.state;
    if (state === 'working') throw new ChatError('busy', 'it is working in the terminal: stop it or wait');
    if (state === 'blocked') throw new ChatError('terminal_asks', 'it waits for an answer in the terminal: answer it there first');
  }

  let looking = false;
  async function watchTerminals() {
    const there = [...chats.values()].filter((S) => S.info.place === 'terminal' && !S.moving);
    if (!there.length || looking) return;
    looking = true;
    try {
      for (const S of there) {
        S.tail ??= tailOf(S);
        await follow(S);
      }
      const live = await tabs.list();
      if (!live) return; // the multiplexer does not answer: nothing is known
      for (const S of there) {
        if (S.info.place === 'terminal' && !S.moving && !live.some((t) => t.tab === S.info.tab)) await moving(S, 'chat', () => toChat(S, { gone: true }));
      }
    } catch (err) { log(`the terminals: ${err.message}`); } finally { looking = false; }
  }

  // What the agent's own hooks say it set for later (swarmbox power, docs/power.md): a monitor or a scheduled prompt ends with its process.
  function awaits(S) {
    const dir = path.join(env.SB_RUN_DIR || '/tmp/swarmbox', 'power', 'agents');
    let names = [];
    try { names = fs.readdirSync(dir).filter((f) => f.startsWith(`${S.id}.`)); } catch (_) { return false; }
    return names.some((f) => {
      try {
        const st = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8'));
        return st.session === S.info.nativeId && Object.keys({ ...st.monitors, ...st.crons }).length > 0;
      } catch (_) { return false; }
    });
  }

  function putToSleep() {
    for (const S of chats.values()) {
      if (S.sock && !S.moving && !S.starting && !S.info.turn && !S.asks.size && !S.wants.size && !S.asides.size && !S.info.tasks.length && Date.now() - S.used > sleepMs && !awaits(S)) down(S);
    }
  }

  // ---- the life of the engine

  /** A conversation as its folder has it. */
  async function read(id) {
    const meta = JSON.parse(fs.readFileSync(path.join(stateDir, id, 'meta.json'), 'utf8'));
    const { adapter } = await adapterOf(meta.agent);
    const S = add(id, meta, adapter);
    readLog(S);
    const live = fs.existsSync(sockOf(S)) && await attach(S);
    for (const w of [...S.asides.keys()]) await write(S, 'answer', { id: w, error: 'the box restarted before the answer came' });
    if (!live && S.info.proc) await write(S, 'end', { code: null, signal: 'the box stopped' });
    return S;
  }

  let reopening = Promise.resolve();
  /** A closed conversation is open again as it was, while its folder is kept: the one with this label. Nothing of it runs until somebody writes. */
  function reopen({ label, value }) {
    const has = (meta) => Boolean(value) && (meta.labels || {})[label] === value;
    const job = async () => {
      const open = [...chats.values()].find((S) => has(S.meta));
      if (open) return { id: open.id };
      const metaOf = (id) => { try { return JSON.parse(fs.readFileSync(path.join(closedDir, id, 'meta.json'), 'utf8')); } catch (_) { return {}; } };
      const id = closedOnes().filter((n) => /^c\d+$/.test(n) && has(metaOf(n))).sort((a, b) => b.slice(1) - a.slice(1))[0];
      if (!id) throw new ChatError('no_such_chat', 'no such closed conversation is kept', 404);
      const meta = metaOf(id);
      if (!fs.statSync(meta.cwd, { throwIfNoEntry: false })?.isDirectory()) throw new ChatError('folder_gone', `its folder is gone: ${meta.cwd}`, 409, { labels: meta.labels });
      await adapterOf(meta.agent);
      const was = JSON.parse(fs.readFileSync(path.join(closedDir, id, 'closed.json'), 'utf8'));
      await elsewhere(was.native_id);
      fs.renameSync(path.join(closedDir, id), path.join(stateDir, id));
      fs.rmSync(path.join(stateDir, id, 'closed.json'), { force: true });
      const S = await read(id);
      for (const w of [...S.wants.keys()]) await write(S, 'unwant', { id: w }); // closed before it was given: nobody waits for it now
      delete S.meta.labels['swarmbox.parked'];
      saveMeta(S);
      if (S.info.place === 'terminal') await toChat(S, { gone: true });
      tell(S);
      return { id };
    };
    const done = reopening.then(job);
    reopening = done.catch(() => {});
    return done;
  }

  async function start() {
    for (const d of [stateDir, runDir]) fs.mkdirSync(d, { recursive: true, mode: 0o700 });
    fs.chmodSync(stateDir, 0o700);
    for (const id of fs.readdirSync(stateDir).filter((d) => /^c\d+$/.test(d))) {
      try {
        const S = await read(id);
        if (!S.sock && S.wants.size) up(S).catch((err) => failed(S, err)); // written down, never sent
      } catch (err) { log(`${id} was not read: ${err.message}`); }
    }
    sweepClosed();
    const every = (f, ms) => timers.push(setInterval(f, ms));
    every(watchTerminals, options.terminalMs || 1500);
    every(putToSleep, Math.min(20000, Math.max(200, sleepMs / 4)));
    every(sweepClosed, DAY / 4);
  }

  // The agents go on: the next engine reads their logs.
  function stop() {
    stopped = true;
    for (const t of timers) clearInterval(t);
    for (const S of chats.values()) if (S.sock) S.sock.destroy();
  }

  async function past(agent, cwd) {
    const { agent: a, adapter } = await adapterOf(agent);
    const open = new Set([...chats.values()].map((S) => S.info.nativeId));
    let real = cwd;
    try { real = fs.realpathSync(cwd); } catch (_) {}
    return (await adapter.past(real, a.cmd)).sort((x, y) => y.at - x.at).slice(0, 40).map((c) => ({ ...c, open: open.has(c.id) }));
  }

  return {
    boot, env, stateDir, runDir, chats, agents, get, create, adopt, reopen, past, start, stop,
    call: (id, what, body = {}) => {
      if (!Object.hasOwn(calls, what)) throw new ChatError('no_such_call', `no call ${what}`, 404);
      return calls[what](get(id), body);
    },
    watch(f) { watchers.add(f); return () => watchers.delete(f); },
  };
}
