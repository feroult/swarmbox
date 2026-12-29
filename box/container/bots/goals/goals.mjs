// A bot whose turns are goals of the engine in addons/sysop: what it is doing is read from its files, what changes something is asked on its
// control socket. The only code that knows that engine.
import fs from 'node:fs';
import path from 'node:path';
import { Refusal, badRequest, notFound, unavailable } from '../../api/refusal.mjs';
import { pathOf, placeOf } from '../../api/words.mjs';
import { ask } from './control.mjs';
import { Files } from './files.mjs';
import { Live } from './live.mjs';
import { Settings } from './settings.mjs';
import { factsOf, noteOf, when, word } from './shape.mjs';
import { reader, texts, watched } from './state.mjs';

const LOOK_MS = 2000;      // for what a watch of a folder does not tell: a deadline that passed, a process that died
const SOON_MS = 30;
const WATCHING_S = 30;     // for how long the engine is told that somebody watches
const SOURCES = { studio: 'web' };

// Whether the addon that runs it is installed: its record, in the user's folder or in the image. (Its command is always on PATH: a shim that installs it
// on first use.)
const roots = (env, home) => [path.join((env.XDG_DATA_HOME || '').startsWith('/') ? env.XDG_DATA_HOME : path.join(home, '.local', 'share'), 'swarmbox', 'addons'), env.SWARMBOX_TEST_IMAGE_STATE || '/opt/swarmbox/addons'];
const isInstalled = (addon, env, home) => roots(env, home).some((d) => fs.existsSync(path.join(d, addon, 'current', '.swarmbox-env')));

export function createGoals({ definition, env, stateDir, runDir, now = Date.now, log = () => {}, lookMs = LOOK_MS }) {
  const home = env.HOME || '/';
  const dirs = { run: path.join(runDir, definition.service), state: path.join(stateDir, definition.service) };
  const files = new Files();
  const settings = new Settings(path.join(dirs.state, 'config.json'), env);
  const read = reader({ ...dirs, home, files, settings, now, installed: () => isInstalled(definition.service, env, home) });
  const text = texts({ ...dirs, files });
  const live = new Live();
  const watches = new Map();
  let changed = () => {};
  let last = null;
  let timer = null;
  let soon = null;
  let presence = null;

  const tell = (request) => ask(path.join(dirs.run, 'control.sock'), request);

  function look() {
    clearTimeout(soon);
    soon = null;
    try { last = read(); } catch (err) { log(`${definition.id}: ${err.stack || err}`); return; }
    files.forget();
    const want = new Set(watched(dirs, last.running));
    for (const [d, w] of watches) if (!want.has(d)) { w.close(); watches.delete(d); }
    for (const d of want) {
      if (watches.has(d)) continue;
      try {
        const w = fs.watch(d, { persistent: false }, (_, name) => {
          if (name === 'events.jsonl' && d.startsWith(path.join(dirs.state, 'goals'))) live.look(last.running);
          else if (name !== 'alive.json' && name !== 'serve.log') soon ??= setTimeout(look, SOON_MS);
        });
        w.on('error', () => { w.close(); if (watches.get(d) === w) watches.delete(d); });
        watches.set(d, w);
      } catch (_) { /* it is not there yet: the next look finds it */ }
    }
    live.look(last.running);
    changed();
  }

  // The engine writes what only a person reads (a line about each tab) while one watches
  function watching() {
    const file = path.join(dirs.run, 'watching.json');
    clearInterval(presence);
    presence = null;
    if (!live.readers.size) { fs.rmSync(file, { force: true }); return; }
    const say = () => {
      try { fs.mkdirSync(dirs.run, { recursive: true, mode: 0o700 }); fs.writeFileSync(`${file}.tmp`, `${JSON.stringify({ until: Math.floor(now() / 1000) + WATCHING_S })}\n`); fs.renameSync(`${file}.tmp`, file); } catch (err) { log(`${file}: ${err.message}`); }
    };
    say();
    presence = setInterval(say, (WATCHING_S * 1000) / 2);
    presence.unref();
  }
  live.onReaders = watching;

  const threadOf = (id) => { const t = last.threads.find((x) => x.id === id); if (!t) throw notFound('thread'); return t; };
  const scope = (v) => (v === null ? 'all' : v);

  /** Each gives { thread, turn } of what it did, or nothing. `kept`: { again, at } of a request that may have been done before a fall. */
  const does = {
    async message(thread, { text: words, spoken, command, request }, kept) {
      if (threadOf(thread).archived) throw new Refusal('archived', 'this thread is archived', 409);
      const { client } = request.author;
      const source = command ? 'ui' : spoken ? 'voice' : SOURCES[client] || client;
      const label = command ? `[ui-action${command.language ? ` lang=${command.language}` : ''}: ${command.label.replace(/[\]\n]/g, ' ')}]\n` : '';
      const { goal } = await tell({ op: 'goal', text: label + words, source, session: thread, client_id: request.id, again: kept.again });
      return { thread, turn: goal };
    },
    async open(_, { name, scope: about, autonomy }, kept) {
      const was = kept.again && last.threads.find((t) => t.name === name && Date.parse(t.created_at) >= kept.at - 1000);
      return { thread: was ? was.id : (await tell({ op: 'session_new', name, scope: scope(about), autonomy })).session, turn: null };
    },
    async thread(id, { name, scope: about, autonomy }) {
      threadOf(id);
      await tell({ op: 'session_set', session: id, ...(name ? { name } : {}), ...(about === undefined ? {} : { scope: scope(about) }), ...(autonomy === undefined ? {} : { autonomy }) });
      return { thread: id, turn: null };
    },
    async action(id, { action, turn_id: turn = null }) {
      threadOf(id);
      if (action === 'stop' || action === 'stop_all') await tell({ op: 'stop', session: id, goal: turn, all: action === 'stop_all' });
      else if (action === 'clear') await tell({ op: 'session_clear', session: id });
      else await tell({ op: 'session_archive', session: id, archived: action === 'archive' });
      return { thread: id, turn };
    },
    async answer(_, { ask_id: id, decision, text: words, request }, kept) {
      const a = last.asks.find((x) => x.id === id);
      if (!a) { if (kept.again) return {}; throw new Refusal('already_answered', 'nothing waits for this answer'); }
      if ((a.kind === 'approval') !== Boolean(decision)) throw badRequest(a.kind === 'approval' ? 'an approval takes a decision' : 'a question takes a text');
      const by = SOURCES[request.author.client] || request.author.client;
      if (decision) await tell({ op: 'decide', id, session: a.thread_id, allow: decision === 'allow', by }); else await tell({ op: 'answer', id, session: a.thread_id, text: words, by });
      return { thread: a.thread_id, turn: a.turn_id };
    },
    async routine(id, { action }) {
      if (!last.blocks.routines.some((x) => x.id === id)) throw notFound('routine');
      await tell({ op: 'automation', id, action });
    },
    async note(name) {
      if (text.note(name) === null) throw notFound('note');
      await tell({ op: 'note_remove', name });
    },
    async settings(_, { revision, values }, kept) {
      const have = new Map(settings.read().items.map((i) => [i.id, i]));
      const done = kept.again && Object.entries(values).every(([k, v]) => have.has(k) && (v === null ? have.get(k).from !== 'box' : have.get(k).value === v));
      if (!done) settings.change(revision, values, now());
    },
    async login(_, { action, code }) { await tell({ op: 'connect', action, code }); },
    async repository(id, { tab }) {
      const top = text.top(id);
      if (!top) throw notFound('repository');
      await tell({ op: 'context_write', dir: top, tab });
    },
    async summary(tab) { await tell({ op: 'summarize', tab }); },
  };

  const contextOf = (o) => ({ state: o.state, file: o.file ? placeOf(o.file, { home }) : null, repository: String(o.repository || ''), reason: o.reason ? word(o.reason) : null });

  return {
    live,
    look,
    contexts: {
      ask: async ({ agent, tab, folder }) => contextOf(await tell({ op: 'context_ask', agent, tab, dir: pathOf(folder, { home }) })),
      now: async (commit) => contextOf(await tell({ op: 'context_now', commit })),
      began: ({ agent, tab, folder, commit, given, outcome }) => tell({ op: 'context_began', agent, tab, dir: pathOf(folder, { home }), commit, given, outcome }),
    },
    get now() { return last; },
    start(f) { changed = f; look(); timer = setInterval(look, lookMs); timer.unref(); },
    stop() {
      clearInterval(timer);
      clearTimeout(soon);
      live.onReaders = null;
      if (presence) { clearInterval(presence); fs.rmSync(path.join(dirs.run, 'watching.json'), { force: true }); }
      for (const w of watches.values()) w.close();
    },
    async do(name, id, body, kept) { try { return (await does[name](id, body, kept)) || {}; } finally { look(); } },   // also after a refusal: what it knew was old
    note(name) {
      const body = text.note(name);
      if (body === null) throw notFound('note');
      return { ...noteOf(name, body, files.changed(path.join(dirs.state, 'notes', `${name}.md`))), text: body };
    },
    repositoryText({ id, tab }) {
      const o = text.repository(tab ? 'sessions' : 'repos', tab || id);
      if (!o) throw notFound('text');
      return { kind: tab ? 'session' : 'repository', meta: factsOf(o.meta, home), text: o.text };
    },
    async repositoryCheck(place) {
      const dir = pathOf(place, { home });
      if (!fs.existsSync(dir)) throw badRequest('no such folder');
      if (!last || last.state === 'off') throw unavailable('it is not running now');
      const o = await tell({ op: 'context_check', dir });
      return { need: o.need ? word(o.need) : null, waits: o.wait === true, changed_files: o.changes ?? null, written_at: when(o.at) };
    },
  };
}
