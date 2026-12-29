// The core of the box: what box-v1 can ask, done with the Chat engine and the terminals (docs/core.md). It knows no agent and no bot by name.
import { execFile } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { Chats } from './chats.mjs';
import { readJson, writeJson } from './files.mjs';
import { hashOf, idOf, newId, uuidOf } from './ids.mjs';
import { Journal } from './journal.mjs';
import { Refusal, badRequest, notFound, refusalOf, unavailable, unsupported } from './refusal.mjs';
import { Requests } from './requests.mjs';
import { Sessions } from './sessions.mjs';
import { agentOf, askId, itemOf, pathOf } from './shape.mjs';
import { Tabs } from './tabs.mjs';
import { Talks } from './talk.mjs';

const VERSION = '1.0';
const PAGE = 200;
const AGENTS_MS = 5000;

export const stateDirOf = (env) => path.join(env.XDG_STATE_HOME && env.XDG_STATE_HOME.startsWith('/') ? env.XDG_STATE_HOME : path.join(env.HOME || '/', '.local', 'state'), 'swarmbox', 'core');

export function createCore({ env = process.env, stateDir = stateDirOf(env), runDir = env.SB_RUN_DIR || '/tmp/swarmbox', now = Date.now, log = () => {}, journal: limits, lingerMs, chats, tabs, crash = () => {} } = {}) {
  const home = env.HOME || '/';
  fs.mkdirSync(stateDir, { recursive: true, mode: 0o700 });
  const journal = new Journal(stateDir, limits);
  const requests = new Requests(stateDir);
  chats ??= new Chats({ runDir, log });
  tabs ??= new Tabs({ env, log });
  const sessions = new Sessions({ dir: stateDir, journal, requests, chats, tabs, home, now, log });
  const talks = new Talks({ chats, lingerMs });
  const running = new Map(); // a request that is being done -> its answer to come

  const boxFile = path.join(stateDir, 'box.json');
  let box = readJson(boxFile);
  if (!box || !box.id) { box = { id: newId('box') }; writeJson(boxFile, box); }

  const need = (id) => { const r = sessions.get(id); if (!r) throw notFound('session'); return r; };
  const isChat = (r) => /^c\d+$/.test(r.address);
  const tabOf = (r) => (isChat(r) ? r.told && r.told.place === 'terminal' && r.told.tab : r.address.split('@')[0]);
  const ctxOf = (r) => ({ home, folder: pathOf(r.session.folder, { home }), author: (m) => (requests.author(m) || {}).by || null });

  // ---- the agents

  let known = null;
  async function agents() {
    if (known && now() - known.at < AGENTS_MS) return known;
    const bin = env.SWARMBOX_CORE_AGENTS_CMD || 'swarmbox-agents';
    const [list, chat] = await Promise.all([
      new Promise((resolve) => { execFile(bin, ['list', '--json'], { env, timeout: 10000, maxBuffer: 1 << 24 }, (err, out) => { try { resolve(JSON.parse(out)); } catch (_) { log(`the list of agents cannot be read: ${err && err.message}`); resolve([]); } }); }),
      chats.get('agents', { timeout: 15000 }).then((o) => o.agents, () => []),
    ]);
    const of = new Map(chat.map((a) => [a.id, a]));
    known = { at: now(), chat: of, list: list.map((a) => agentOf(a, of.get(a.id))) };
    return known;
  }

  // ---- what changes something

  const label = (session) => ({ 'swarmbox.session': session });

  async function worktree(folder, base) {
    const run = (args) => new Promise((resolve, reject) => {
      execFile(env.SWARMBOX_CORE_WORKTREE_CMD || 'swarmbox-worktree', args, { env, timeout: 60000, maxBuffer: 1 << 24 }, (err, out) => {
        let o = null;
        try { o = JSON.parse(out); } catch (_) {}
        if (o && !o.err && !err) resolve(o); else reject(new Refusal(o && o.err === 'not_a_repo' ? 'bad_request' : 'worktree_failed', (o && o.msg) || (err && err.message) || 'the worktree was not made', o ? 409 : 500));
      });
    });
    const w = await run(['create', folder, ...(base ? ['--base', base] : [])]);
    return { path: w.path, labels: { 'swarmbox.worktree': w.path, 'swarmbox.branch': w.branch, 'swarmbox.base': w.base, 'swarmbox.repo': w.repo_root }, undo: () => run(['remove', w.path]).catch(() => {}) };
  }

  const does = {
    async open(_, body, asked) {
      const { agent, view, mode, model, title, message } = body;
      if (body.folder.root === 'session') throw badRequest('a new session has no folder yet: give one of home or box');
      let r = sessions.get(asked.session);
      if (!r && asked.again && view === 'chat') { // it may have been made before the core fell
        const { chats: all } = await chats.get('chats');
        const c = all.find((x) => (x.labels || {})['swarmbox.session'] === asked.session);
        if (c) { await sessions.then(() => sessions.touchChat(c.id)); r = sessions.get(asked.session); }
      } else if (!r && asked.again) { const o = await tabs.now(); await sessions.then(() => sessions.sawTabs(o)); r = sessions.get(asked.session); }
      if (r) return { session: r.session, message: message && view === 'chat' ? asked.about : null };

      let folder = pathOf(body.folder, { home });
      if (!fs.statSync(folder, { throwIfNoEntry: false })?.isDirectory()) throw badRequest(`not a folder: ${folder}`);
      const { chat, list } = await agents();
      if (agent && !list.some((a) => a.id === agent)) throw badRequest(`no agent ${agent}`);
      if (view === 'chat' && !chat.has(agent)) { if (!chats.here) throw unavailable('the chat engine is away'); throw unsupported(`${agent} has no chat`); }
      if (view === 'terminal' && model) throw unsupported('the model of a terminal is chosen in it');
      if (view === 'terminal' && message && (agent || message.images.length)) throw unsupported('open the terminal, then send the message when the agent is idle');
      const role = mode && (((chat.get(agent) || {}).modes || []).find((m) => m.id === mode) || {}).role;
      if (view === 'terminal' && mode && role !== 'ask' && role !== 'bypass') throw unsupported('a terminal opens in the mode that asks or in the one that never does');
      const w = body.worktree ? await worktree(folder, body.worktree.base) : null;
      if (w) folder = w.path;
      const labels = { ...label(asked.session), ...(w ? w.labels : {}) };
      sessions.coming.set(asked.session, { by: body.request.author, request: body.request.id });
      try {
        if (view === 'chat') {
          const made = chats.post('chats', {
            agent, cwd: folder, labels, ...(mode ? { mode } : {}), ...(model ? { model } : {}), ...(title ? { title, title_source: 'user' } : {}),
            ...(message ? { text: message.text, images: message.images, message_id: uuidOf(asked.about) } : {}),
          });
          // answered as soon as the session is there: the engine answers when the first message was taken
          r = await Promise.race([sessions.appears(asked.session), made.then(async (o) => { await sessions.then(() => sessions.touchChat(o.id)); return sessions.get(asked.session); })]);
        } else {
          await tabs.run(['open', '--cwd', folder, ...(agent ? ['--agent', agent] : []), ...(role === 'ask' ? ['--ask'] : []), ...(title ? ['--title', title] : []),
            ...Object.entries(labels).flatMap(([k, v]) => ['--label', `${k}=${v}`])]);
          const o = await tabs.now();
          await sessions.then(() => sessions.sawTabs(o));
          r = sessions.get(asked.session);
          if (r && message) await tabs.run(['send', tabOf(r), '--run', '-'], message.text);
        }
        if (!r) throw new Refusal('not_opened', 'the session was opened and is gone', 502);
      } catch (err) {
        if (w && !sessions.get(asked.session)) await w.undo();
        throw err;
      } finally { sessions.coming.delete(asked.session); }
      return { session: r.session, message: message && view === 'chat' ? asked.about : null };
    },

    async message(r, { content, when, request }, asked) {
      const tab = tabOf(r);
      if (!tab) {
        await chats.post(`chats/${r.address}/prompt`, { text: content.text, images: content.images, id: uuidOf(asked.about), when });
        return { message: asked.about };
      }
      if (content.images.length) throw unsupported('a terminal takes no pictures');
      if (r.session.state === 'starting') throw new Refusal('busy', 'it is still starting: send the message when it is idle', 409, true);
      const busy = r.session.state === 'working' || r.session.state === 'waiting';
      if (when === 'idle' && busy) throw unsupported('a terminal cannot keep a message for the end of the turn: send it after session.turn_ended');
      r.sent = { message: asked.about, request: request.id, at: now() };
      const { verified } = await tabs.run(['send', tab, '--run', '-', '--slash', ...(when === 'now' ? ['--queue'] : [])], content.text)
        .catch((err) => { if (err.code === 'timeout' || err.code === 'not_submitted') return { verified: false }; throw err; });
      if (verified === false) throw new Refusal('outcome_unknown', 'it was typed, but the agent did not begin: look at the terminal before sending it again');
      return { message: asked.about };
    },

    async answer(r, { ask_id: id, option, answers, note }, asked) {
      if (tabOf(r)) throw unsupported('answer the dialog in the terminal');
      const find = () => ((r.told || {}).asks || []).find((x) => askId(x) === id);
      if (!find()) await sessions.then(() => sessions.touchChat(r.address)); // who follows the conversation may know it before the list does
      const a = find();
      if (!a) { if (asked.again) return {}; throw new Refusal('already_answered', 'nothing waits for this answer'); }
      const chosen = answers && Object.fromEntries(Object.entries(answers).map(([q, given]) => {
        const options = ((a.questions || []).find((x) => x.id === q) || {}).options || [];
        return [q, given.map((g) => (options.find((o) => o.label === g) || { id: g }).id)];
      }));
      if (answers) for (const q of Object.keys(answers)) if (!(a.questions || []).some((x) => x.id === q)) throw badRequest(`no question ${q}`);
      await chats.post(`chats/${r.address}/answer`, { ask: a.id, ...(option ? { option } : { answers: chosen }), ...(note ? { text: note } : {}) });
      return {};
    },

    async settings(r, { title, mode, model, effort }) {
      const tab = tabOf(r);
      if (tab && (mode || model || effort)) throw unsupported('the mode, the model and the effort of a terminal are chosen in it');
      if (title && tab) await tabs.run(['rename', tab, title]);
      if (title && isChat(r)) await chats.post(`chats/${r.address}/labels`, { labels: { 'swarmbox.title': title, 'swarmbox.title_source': 'user' } });
      for (const [k, v] of Object.entries({ mode, model, effort })) if (v) await chats.post(`chats/${r.address}/${k}`, { [k]: v });
      return {};
    },

    async action(r, { action, message_id: message, request }, asked) {
      const tab = tabOf(r);
      switch (action) {
        case 'stop':
          if (r.session.state !== 'working' && r.session.state !== 'waiting' && r.session.agent) return {};
          r.stopping = request.id;
          if (tab) await tabs.run(['send', tab, '--input', r.session.agent ? '{Esc}' : '{C-c}']); else await chats.post(`chats/${r.address}/stop`);
          return {};
        case 'close':
          r.closing = true; // what ends with it is no news of its own
          try { if (isChat(r)) await chats.post(`chats/${r.address}/close`); else await tabs.run(['close', tab]); } catch (err) { r.closing = false; throw err; }
          return {};
        case 'to_terminal':
          if (!tab) await chats.post(`chats/${r.address}/terminal`);
          return {};
        case 'to_chat': {
          if (isChat(r)) { if (tab) await chats.post(`chats/${r.address}/chat`); return {}; }
          if (!r.session.agent) throw unsupported('a shell has no chat');
          r.moving = true; // its terminal closes before the chat is there
          try {
            const { id } = await chats.post('chats/adopt', { tab, argv: (r.row || {}).argv || [], created: (r.row || {}).created_ms, labels: label(r.session.id) });
            await sessions.then(() => sessions.touchChat(id));
          } finally { r.moving = false; }
          return {};
        }
        default: {
          if (tab) throw unsupported('a terminal keeps no messages');
          const uuid = uuidOf(message);
          if (!uuid) throw notFound('message');
          try { await chats.post(`chats/${r.address}/unwant`, { id: uuid }); } catch (err) { if (!asked.again) throw err; }
          return { message };
        }
      }
    },
  };

  async function run({ name, session, body }, asked) {
    const { request } = body;
    const r = name === 'open' ? null : sessions.get(session);
    if (name !== 'open' && !r) {
      if (asked.again && body.action === 'close' && asked.was) return { session: asked.was, message: null };
      throw notFound('session');
    }
    if (r) r.doing = request.id;
    try {
      const o = await does[name](r, body, asked);
      crash('done');
      if (r) await sessions.settle(r);
      return { session: (r || o).session, message: o.message || null };
    } finally { if (r && r.doing === request.id) r.doing = null; }
  }

  /** Every request that changes something comes by here: once, whoever asks again. */
  async function once(what) {
    const { request } = what.body;
    const hash = hashOf([what.name, what.session, { ...what.body, request: null }]);
    const was = requests.get(request.id);
    if (was && was.hash !== hash) throw new Refusal('request_reused', 'this name was given to another request');
    if (was && was.done) return { ...was.done, repeated: true };
    if (running.has(request.id)) return { ...await running.get(request.id), repeated: true };
    const { name, body } = what;
    const r = name === 'open' ? null : sessions.get(what.session) || (was && was.was ? null : need(what.session));
    // a message typed in a terminal leaves no trace that can be asked for: whether it arrived before the fall is not known
    if (was && name === 'message' && r && tabOf(r)) throw new Refusal('outcome_unknown', 'the box fell while it typed this message: look at the session before sending it again');
    const session = was ? was.session : what.session || newId('ses');
    const about = name === 'message' || (name === 'open' && body.message) ? idOf('msg', `${session} ${request.id}`) : name === 'answer' ? `${session} ${body.ask_id}` : null;
    if (!was) requests.begin({ id: request.id, hash, session, by: request.author, about, at: now(), ...(body.action === 'close' ? { was: r.session } : {}) });
    crash('begun');
    const doing = (async () => {
      try {
        const o = await run(what, { ...(was || requests.get(request.id)), session, about, again: Boolean(was) });
        const done = { request_id: request.id, repeated: false, session: o.session, message_id: o.message };
        requests.end(request.id, done);
        crash('ended');
        return done;
      } catch (err) {
        const refusal = refusalOf(err);
        requests.drop(request.id);
        throw refusal;
      }
    })();
    running.set(request.id, doing);
    try { return await doing; } finally { running.delete(request.id); }
  }

  return {
    journal, sessions, requests, once,

    async hello() {
      return {
        api: 'box-v1', version: VERSION, draft: true, box: { id: box.id, name: env.SWARMBOX_NAME || 'swarmbox' },
        capabilities: { events: 1, sessions: 1, conversations: 1 }, journal: { head: journal.cursor(), oldest: journal.cursor(journal.oldest) },
        agents: (await agents()).list, now: new Date(now()).toISOString(),
      };
    },
    // A page names the last session before it and the cursor of the first page.
    list(page) {
      const all = sessions.list();
      let from = 0;
      let cursor = journal.cursor();
      if (page) {
        const [at, id, c] = page.split('~');
        if (!c || !/^[a-z0-9]{1,16}:\d+$/.test(c)) throw badRequest('this page is not known');
        cursor = c;
        from = all.findIndex((s) => s.created_at > at || (s.created_at === at && s.id > id));
        if (from < 0) from = all.length;
      }
      const some = all.slice(from, from + PAGE);
      const last = some.at(-1);
      return { sessions: some, cursor, next: from + PAGE < all.length ? `${last.created_at}~${last.id}~${cursor}` : null };
    },
    session: (id) => need(id).session,
    events(after, limit) {
      if (after !== null && !/^[a-z0-9]{1,16}:(0|[1-9][0-9]*)$/.test(after)) throw badRequest('after is not a cursor');
      const p = after === null ? { n: journal.head } : journal.place(after);
      if (p.reset) return { events: [], cursor: journal.cursor(), more: false, reset: p.reset };
      const some = journal.after(p.n, limit);
      const n = some.length ? some.at(-1).n : p.n;
      return { events: some.map((e) => e.event), cursor: journal.cursor(n), more: n < journal.head, reset: null };
    },
    async talk(id) {
      const r = need(id);
      if (!isChat(r)) throw unsupported('a terminal has no conversation here');
      return talks.of(id, r.address, ctxOf(r));
    },
    async conversation(id, before) {
      const t = await this.talk(id);
      const r = need(id);
      await t.reach(await chats.get(`chats/${r.address}/facts?after=${r.fact || ''}`, { timeout: 10000 }));
      const whole = t.whole();
      if (before === null) return whole;
      const page = await chats.get(`chats/${r.address}/items?before=${encodeURIComponent(before)}`);
      return { ...whole, items: page.items.map((i) => itemOf(i, ctxOf(r))).filter(Boolean), older: page.before };
    },
    async image(id, image) {
      const r = need(id);
      if (!isChat(r) || !/^[0-9a-f]{16,64}$/.test(image)) throw notFound('picture');
      const o = await chats.get(`chats/${r.address}/images/${image}`);
      if (!/^image\/(png|jpeg|gif|webp)$/.test(o.type || '')) throw notFound('picture');
      return o;
    },

    start() { sessions.start(); },
    stop() {
      chats.stop();
      const gone = tabs.stop();
      talks.stop();
      sessions.stop();
      journal.close();
      return gone;
    },
  };
}
