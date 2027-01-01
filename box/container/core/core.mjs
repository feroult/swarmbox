// The core of the box: what box-v1 can ask, done with the Chat engine and the terminals (docs/core.md). It knows no agent and no bot by name.
import { execFile } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { Agents } from '../api/agents.mjs';
import { Asked } from './asked.mjs';
import { Chats } from './chats.mjs';
import { readJson, writeJson } from '../api/files.mjs';
import { hashOf, idOf, messageOf, newId, uuidOf } from '../api/ids.mjs';
import { groupsOf } from './groups/index.mjs';
import { hands } from './groups/programs.mjs';
import { Jobs, bornAt } from './jobs.mjs';
import { Files } from './files.mjs';
import { Front } from './front.mjs';
import { Kept } from './kept.mjs';
import { Journal, machine } from '../api/journal.mjs';
import { Once } from '../api/once.mjs';
import { Refusal, badRequest, notFound, unavailable, unsupported } from '../api/refusal.mjs';
import { Requests } from '../api/requests.mjs';
import { jsonOf, run as runProgram } from '../api/run.mjs';
import { Screens } from './screens.mjs';
import { Sessions } from './sessions.mjs';
import { Settings } from './settings.mjs';
import { agentOf, askId, itemOf, parkedView } from './shape.mjs';
import { joinPicture } from './picture.mjs';
import { partsOf, projectsOf, repoOf } from './repos.mjs';
import { pathOf, time } from '../api/words.mjs';
import { Tabs } from './tabs.mjs';
import { titleOf } from './titles.mjs';
import { Rooms } from './terminals/rooms.mjs';
import { Wire } from './terminals/wire.mjs';
import { Traces, originOf } from './traces.mjs';
import { Talks } from './talk.mjs';

const VERSION = '1.0';
const PAGE = 200;
const AGENTS_MS = 5000;

function titled(given) {
  const title = given && titleOf(given);
  if (given && !title) throw badRequest('nothing of this title can be read');
  return title;
}

export const stateDirOf = (env) => path.join(env.XDG_STATE_HOME && env.XDG_STATE_HOME.startsWith('/') ? env.XDG_STATE_HOME : path.join(env.HOME || '/', '.local', 'state'), 'swarmbox', 'core');

export function createCore({ env = { ...process.env }, stateDir = stateDirOf(env), runDir = env.SB_RUN_DIR || '/tmp/swarmbox', now = Date.now, log = () => {}, journal: limits, lingerMs, awayMs, chats, tabs, crash = () => {}, boxRun = hashOf([machine(), bornAt(1)]), power, firstShell = true, wire, check = () => '', terminals = {} } = {}) {
  const home = env.HOME || '/';
  const settings = new Settings({ env });
  const registry = new Agents({ env, log });
  fs.mkdirSync(stateDir, { recursive: true, mode: 0o700 });
  const journal = new Journal(stateDir, limits);
  const requests = new Requests(stateDir);
  chats ??= new Chats({ runDir, log });
  tabs ??= new Tabs({ env, log });
  const sessions = new Sessions({ dir: stateDir, journal, requests, chats, tabs, home, boxRun, now, log });
  const kept = new Kept({ sessions, tabs, settings, home, firstShell, log });
  sessions.after = (o) => kept.after(o);
  const messages = new Asked({ dir: stateDir, now, log });
  const screens = new Screens({
    sessions, registry, asked: messages, author: (id) => (requests.author(messageOf(id)) || {}).by || null, home, run: runDir, env, now, log,
    away: () => tabs.here === false, ask: () => tabs.now().catch(() => { throw unavailable('the terminals do not answer'); }),
  });
  sessions.shown = (o) => (o ? screens.sawTabs(o) : screens.soon());
  const traces = new Traces({ dir: path.join(stateDir, 'traces'), now });
  const files = new Files({ home, run: runDir, now });
  const watching = new Set(); // the sockets of the clients that have the box before a person
  const front = new Front({ tabs, screens });
  const rooms = new Rooms({
    wire: wire || new Wire({ env, log }), check, now, trace: (event, fields) => traces.write('terminal', event, fields),
    about(tab) { const row = screens.rows.find((x) => x.tab === tab); return row && { app: (row.status || {}).app, term: (registry.said.agents.find((a) => a.id === row.agent) || {}).term }; },
    front: (tab, client) => front.put(tab, client).catch((err) => log(`${tab} was not put in front: ${err.message}`)),
    asked: (session, text) => { if (messages.add(session, text, 'person')) screens.soon(); },
    ended: (session) => { const r = sessions.get(session); return r && (isChat(r) || r.moving) ? 'chat' : 'ended'; }, ...terminals,
  });
  const talks = new Talks({ chats, lingerMs, awayMs });
  const requested = new Once(requests, { now, crash });

  // ---- the administration

  const told = (e) => journal.add({ session_id: null, at: time(now()), ...e });
  const jobs = new Jobs({ dir: stateDir, told, boxRun, now, log });
  const liveFolders = () => sessions.list().filter((s) => s.agent && s.listed).map((s) => pathOf(s.folder, { home }));
  const repos = {
    /** The checkouts the box made (git knows each), and what a removed one left behind. */
    async checkouts() {
      const o = jsonOf(await runProgram('swarmbox-worktree', ['scan'], { env, ms: 30000 })) || {};
      const { worktrees = [], orphans = [] } = o;
      const roots = projectsOf({ home, folders: liveFolders() }).flatMap((p) => p.parts);
      return { worktrees, orphans, folders: [...new Set([...roots, ...[...worktrees, ...orphans].flatMap(partsOf)].map((p) => p.path))] };
    },
  };
  /** The agents of the open sessions, for a group that asks one of them for something. */
  const people = {
    /** A session and the address of what it shows, by its name or by that address; null when nothing of it runs. */
    screen(target) { const r = sessions.get(target) || [...sessions.byId.values()].find((x) => x.address === target || tabOf(x) === target); return r && !isParked(r) ? { session: r.session.id, tab: tabOf(r) || r.address } : null; },
    sessions: () => sessions.list().filter((s) => s.listed),
    list: () => [...sessions.byId.values()].filter((r) => r.session.agent).map((r) => ({
      session: r.session.id, tab: isChat(r) ? r.address : tabOf(r) || null, title: r.session.title, agent: r.session.agent, state: r.session.state, parked_for: r.session.parked_for, stuck: Boolean(r.session.stuck_since), tasks: (isChat(r) ? r.told && r.told.tasks : r.row && (r.row.status || {}).background) || 0, changed_at: r.session.changed_at, path: pathOf(r.session.folder, { home }),
    })),
    /** Once for a request, whatever falls: its name comes from that request's. */
    say: (session, text, request, about) => once({ name: 'message', session, body: { request: { ...request, id: idOf('req', `${request.id} ${session} ${about}`) }, content: { text, images: [] }, when: 'now' } }),
    close: (session, request) => once({ name: 'action', session, body: { request: { ...request, id: idOf('req', `${request.id} ${session} close`) }, action: 'close', message_id: null } }),
    /** The last messages of a person in a session, oldest first. */
    async asked(session) {
      const r = need(session);
      const list = isChat(r) ? (await chats.get(`chats/${r.address}/prompts`)).prompts.map((p) => ({ ...p, by: ((requests.author(messageOf(p.id)) || {}).by || {}).actor ? 'program' : 'person' })) : messages.list(session);
      return list.map((m) => ({ text: m.text, at: time(m.at), by: m.by, item_id: m.id || null }));
    },
    /** Allows or denies what its agent asks: a chat by its option, a terminal by the keys its agent names. */
    async decide(session, decision, press) {
      const r = need(session);
      const tab = tabOf(r);
      const no = () => new Refusal('no_answer_keys', 'this agent does not say how it is answered: answer it where it asks', 409);
      if (tab) {
        const { answer } = (await registry.named(r.session.agent)) || {};
        if (!answer || !answer[decision].length) throw no();
        await press(tab, answer[decision].map((k) => (k.length === 1 ? k : `{${k[0].toUpperCase()}${k.slice(1)}}`)).join(''));
        return;
      }
      const ask = ((r.told || {}).asks || [])[0];
      const option = ask && ask.kind !== 'question' && ask.options.find((o) => o.role === decision);
      if (!option) throw no();
      await chats.post(`chats/${r.address}/answer`, { ask: ask.id, option: option.id });
    },
    /** Whether the agents can be seen now: the terminals, and the engine while it has a chat. */
    seen: () => tabs.here !== false && (chats.here !== false || ![...sessions.byId.values()].some(isChat)),
    /** Once the sessions are those of now. */
    known: async () => { const o = await tabs.now().catch(() => null); await sessions.then(() => o && sessions.sawTabs(o)); },
  };
  const soon = new Map();
  /** A group is to be read again: told once for what changes together. */
  function changed(group) {
    if (soon.has(group)) return;
    soon.set(group, setTimeout(() => { soon.delete(group); told({ type: 'group.changed', request_id: null, data: { group } }); }, 50));
  }
  const begun = (name, asked, o, request, job = newId('job')) => jobs.begin({ lane: name, target: asked.target || '', kind: `${name}.${asked.action}`, ...o, id: job, request });
  /** What an action begins besides: an action of another group, or a work of its own. */
  const beginFor = (request) => async (name, asked) => {
    const o = asked.work ? asked : await groups.act(name, asked, { request, begin: beginFor(request) });
    return o && o.work ? { job: begun(name, asked, o, request), result: null } : { job: null, result: o || null };
  };
  const groups = groupsOf(hands({ env, settings, home, stateDir, boxRun, repos, liveFolders, people, tabs, screens, front, traces, files, watching: () => watching.size, registry, agentNames: async () => (await agents()).names, agentsSaid: async () => (await agents()).list, told, changed, beginFor, now, log, crash, jobs: () => jobs.list(), power }));
  journal.watchers.add((e) => {
    groups.heard(e);
    const [group] = e.type === 'job.ended' ? e.data.kind.split('.') : [];
    if (group && groups.has(group)) changed(group);
  });

  /** Every action of a group, and what is asked of a job. */
  function act({ group, id, body }) {
    const { request } = body;
    return requested.do(request, [group, id, { ...body, request: null }], () => ({ job: newId('job') }), async (kept, again) => {
      if (group === 'jobs') return { job: jobs.stop(id), result: null };
      const had = jobs.byId.get(kept.job);
      if (had) return { job: had.view, result: null }; // begun before the core fell
      const o = await groups.act(group, body, { request, again, begin: beginFor(request) });
      if (o && o.work) return { job: begun(group, body, o, request, kept.job), result: null };
      told({ type: 'group.changed', request_id: request.id, data: { group } });
      return { job: null, result: o || null };
    });
  }

  const boxFile = path.join(stateDir, 'box.json');
  let box = readJson(boxFile);
  if (!box || !box.id) { box = { id: newId('box') }; writeJson(boxFile, box); }

  const need = (id) => { const r = sessions.get(id); if (!r) throw notFound('session'); return r; };
  const isChat = (r) => /^c\d+$/.test(r.address);
  const isParked = (r) => r.session.state === 'parked';
  const tabOf = (r) => (isChat(r) ? r.told && r.told.place === 'terminal' && r.told.tab : isParked(r) ? null : r.address.split('@')[0]);
  const ctxOf = (r) => ({ home, folder: pathOf(r.session.folder, { home }), sent: (m) => requests.author(m) });

  // ---- the agents

  let known = null;
  async function agents() {
    if (known && now() - known.at < AGENTS_MS) return known;
    const [list, chat] = await Promise.all([registry.list(), chats.get('agents', { timeout: 15000 }).then((o) => o.agents, () => null)]);
    const of = new Map((chat || []).map((a) => [a.id, a]));
    known = { at: chat ? now() : 0, names: list.flatMap((a) => [a.id, a.cmd, ...a.aliases]), chat: of, list: list.map((a) => agentOf(a, of.get(a.id))) };
    return known;
  }

  /** The engine says which views each agent has. */
  chats.came = () => { known = null; changed('agents'); };

  // ---- what changes something

  const label = (session) => ({ 'swarmbox.session': session });

  const ofWorktree = (w) => ({ 'swarmbox.worktree': w.path, 'swarmbox.branch': w.branch, 'swarmbox.base': w.base, 'swarmbox.repo': w.repo_root });
  function onWorktrees(args) {
    return new Promise((resolve, reject) => {
      execFile(env.SWARMBOX_CORE_WORKTREE_CMD || 'swarmbox-worktree', args, { env, timeout: 60000, maxBuffer: 1 << 24 }, (err, out) => {
        let o = null;
        try { o = JSON.parse(out); } catch (_) {}
        if (o && !o.err && !err) resolve(o); else reject(new Refusal(o && o.err === 'not_a_repo' ? 'bad_request' : 'worktree_failed', (o && o.msg) || (err && err.message) || 'the worktree was not made', o ? 409 : 500));
      });
    });
  }
  /** A new one: the session begins in the same folder of it. */
  async function worktree(folder, base) {
    const w = await onWorktrees(['create', folder, ...(base ? ['--base', base] : [])]);
    return { path: w.start_path || w.path, labels: ofWorktree(w), undo: () => onWorktrees(['remove', w.path]).catch(() => {}) };
  }
  /** One that is there, when the session is opened in it: of the box or not. */
  async function standing(folder) {
    const repo = repoOf(folder);
    if (!repo || !repo.worktree) return null;
    const w = await onWorktrees(['inspect', folder]).catch(() => null);
    return w && w.is_worktree && w.branch && w.base ? { path: folder, labels: ofWorktree({ ...w, path: w.worktree_path }), undo: () => {} } : null;
  }

  const making = new Map();
  /** The worktree a session comes back to was cleaned, or somebody removed it: it is made again. `w`: { path, branch, base, repo }. */
  function placeBack(folder, w) {
    if (!w || !w.path || !w.branch || !w.repo || !`${folder}/`.startsWith(`${w.path}/`) || fs.existsSync(folder)) return null;
    if (!making.has(w.path)) making.set(w.path, onWorktrees(['restore', w.path, '--repo', w.repo, '--branch', w.branch, ...(w.base ? ['--base', w.base] : [])]).then(() => changed('worktrees')).finally(() => making.delete(w.path)));
    return making.get(w.path).catch((err) => { throw new Refusal('folder_gone', `its folder is gone, and its worktree is not made again: ${err.message}`, 409); });
  }
  const labelled = (labels = {}) => Object.fromEntries(['worktree', 'branch', 'base', 'repo'].map((k) => [k === 'worktree' ? 'path' : k, labels[`swarmbox.${k}`]]));
  kept.placeBack = placeBack;
  /** The same for a chat that is there: its agent starts with the next message. */
  const chatBack = (r) => placeBack(pathOf(r.session.folder, { home }), labelled((r.told || {}).labels));

  const parked = () => new Refusal('parked', 'it is parked: resume it first', 409);
  const atWork = () => new Refusal('busy', 'it is at work, or waits for an answer: it is parked once that is over', 409);
  /** Somebody writes in a parked session: it is at work again, whoever that is. */
  async function wake(r) {
    await does.action(r, { action: 'resume' }, {});
    if (!isChat(r)) throw new Refusal('busy', 'it was parked and is starting: send the message when it is idle', 409, true);
  }
  /** A session that was closed, at work again: a chat whose conversation the engine still keeps. */
  async function reopened(session, request) {
    sessions.coming.set(session, { back: true, request: request.id });
    const ask = () => chats.post('chats/reopen', { label: 'swarmbox.session', value: session });
    try {
      const { id } = await ask().catch(async (err) => { if (err.code !== 'folder_gone' || !err.labels) throw err; const w = labelled(err.labels); await placeBack(w.path, w); return ask(); });
      await sessions.then(() => sessions.touchChat(id));
      return need(session).session;
    } catch (err) { if (err.code === 'no_such_chat') throw notFound('session'); throw err; } finally { sessions.coming.delete(session); }
  }
  const does = {
    async open(_, body, asked) {
      const { agent, view, mode, model, effort, message, owner = null, listed = true, profile = null } = body;
      const title = titled(body.title);
      if (body.folder.root === 'session' && !profile) throw badRequest('a new session has no folder yet: give one of home or box');
      let r = sessions.get(asked.session);
      if (!r && asked.again && view === 'chat') { // it may have been made before the core fell
        const { chats: all } = await chats.get('chats?all=1');
        const c = all.find((x) => (x.labels || {})['swarmbox.session'] === asked.session);
        if (c) { await sessions.then(() => sessions.touchChat(c.id)); r = sessions.get(asked.session); }
      } else if (!r && asked.again) { const o = await tabs.now(); await sessions.then(() => sessions.sawTabs(o)); r = sessions.get(asked.session); }
      if (r) return { session: r.session, message: message && view === 'chat' ? asked.about : null };

      let folder = profile ? home : pathOf(body.folder, { home }); // a closed agent gets one of its own
      if (!fs.statSync(folder, { throwIfNoEntry: false })?.isDirectory()) throw badRequest(`not a folder: ${folder}`);
      const { chat, list } = await agents();
      if (agent && !list.some((a) => a.id === agent)) throw badRequest(`no agent ${agent}`);
      if (view === 'chat' && !chat.has(agent)) { if (!chats.here) throw unavailable('the chat engine is away'); throw unsupported(`${agent} has no chat`); }
      if (profile && !(chat.get(agent).can || {}).closed) throw unsupported(`${agent} cannot be closed`);
      if (view === 'terminal' && (owner || !listed)) throw unsupported('a session of a service is a chat');
      if (view === 'chat' && !body.keep) throw unsupported('a chat is always kept');
      if (view === 'chat' && body.resume) throw unsupported('a chat does not go on with the conversation of a terminal: open the terminal, then to_chat');
      if (view === 'terminal' && (model || effort)) throw unsupported('the model and the effort of a terminal are chosen in it');
      if (view === 'terminal' && message && (agent || message.images.length)) throw unsupported('open the terminal, then send the message when the agent is idle');
      const role = mode && (((chat.get(agent) || {}).modes || []).find((m) => m.id === mode) || {}).role;
      if (view === 'terminal' && mode && role !== 'ask' && role !== 'bypass') throw unsupported('a terminal opens in the mode that asks or in the one that never does');
      if (role === 'ask' && view === 'terminal' && body.resume) throw unsupported('an agent that goes on opens in the mode of the box');
      const w = body.worktree ? await worktree(folder, body.worktree.base) : await standing(folder);
      if (w) folder = w.path;
      const labels = { ...label(asked.session), ...(w ? w.labels : {}), ...(body.keep ? {} : { 'swarmbox.keep': 'off' }) };
      sessions.coming.set(asked.session, { by: body.request.author, request: body.request.id });
      try {
        if (view === 'chat') {
          const made = chats.post('chats', {
            agent, cwd: folder, labels, context: body.context, ...(owner ? { owner } : {}), ...(listed ? {} : { listed }), ...(profile ? { profile } : {}), ...(mode ? { mode } : {}), ...(model ? { model } : {}), ...(effort ? { effort } : {}), ...(title ? { title, title_source: 'user' } : {}),
            ...(message ? { text: message.text, images: message.images, message_id: uuidOf(asked.about) } : {}),
          });
          // answered as soon as the session is there: the engine answers when the first message was taken
          r = await Promise.race([sessions.appears(asked.session), made.then(async (o) => { await sessions.then(() => sessions.touchChat(o.id)); return sessions.get(asked.session); })]);
        } else {
          await tabs.run(['open', '--cwd', folder, ...(agent ? ['--agent', agent] : []), ...(role === 'ask' ? ['--ask'] : []), ...(body.resume ? ['--resume'] : []), ...(body.context ? [] : ['--no-context']), ...(title ? ['--title', title] : []),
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
      if (!profile) groups.note(pathOf(body.folder, { home }));
      return { session: r.session, message: message && view === 'chat' ? asked.about : null };
    },

    async message(r, { content, when, request }, asked) {
      const tab = tabOf(r);
      if (!tab) {
        await chatBack(r);
        await chats.post(`chats/${r.address}/prompt`, { text: content.text, images: content.images, id: uuidOf(asked.about), when });
        return { message: asked.about };
      }
      if (content.images.length) throw unsupported('a terminal takes no pictures');
      if (r.session.state === 'starting') throw new Refusal('busy', 'it is still starting: send the message when it is idle', 409, true);
      const busy = r.session.state === 'working' || r.session.state === 'waiting';
      if (when === 'idle' && busy) throw unsupported('a terminal cannot keep a message for the end of the turn: send it after session.turn_ended');
      r.sent = { message: asked.about, request: request.id, at: now() };
      if (r.left) throw new Refusal('no_agent_here', 'the agent of this session ended, and a shell is there now: it would run the text', 409); // written for the agent
      const { verified } = await tabs.run(['send', tab, '--run', '-', '--slash', ...(r.session.agent ? ['--agent'] : []), ...(when === 'now' ? ['--queue'] : [])], content.text)
        .catch((err) => { if (err.code === 'timeout' || err.code === 'not_submitted') return { verified: false }; throw err; });
      if (r.session.agent) { messages.add(r.session.id, content.text, request.author.actor ? 'program' : 'person'); screens.soon(); }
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

    async settings(r, { title: given, title_by: by, mode, model, effort, kept: keep, profile }) {
      const title = titled(given);
      const tab = tabOf(r);
      if (profile && !isChat(r)) throw unsupported('a terminal has no profile');
      const source = by === 'program' ? 'auto' : 'user';
      const named = isChat(r) ? ((r.told || {}).labels || {})['swarmbox.title_source'] : (r.spot || {}).source;
      if (title && source === 'auto' && named === 'user') throw new Refusal('named_by_a_person', 'a person gave this session its name', 409);
      if (isParked(r) && (mode || model || effort)) throw parked();
      if (isParked(r) && !isChat(r)) {
        await sessions.then(() => {
          r.spot = { ...r.spot, ...(keep === undefined ? {} : { keep }), ...(title ? { source } : {}) };
          sessions.tell(r, { ...parkedView(r.session), ...(title ? { title } : {}), ...(keep === undefined ? {} : { kept: keep }) }, []);
        });
        return {};
      }
      if (keep === false && isChat(r)) throw unsupported('a chat is always kept');
      if (keep !== undefined && !isChat(r)) await tabs.run(['label', tab, `swarmbox.keep=${keep ? '' : 'off'}`]);
      if (tab && (mode || model || effort)) throw unsupported('the mode, the model and the effort of a terminal are chosen in it');
      if (title && tab) await tabs.run(['rename', tab, title, '--source', source]);
      if (title && isChat(r)) await chats.post(`chats/${r.address}/labels`, { labels: { 'swarmbox.title': title, 'swarmbox.title_source': source } });
      for (const [k, v] of Object.entries({ profile, mode, model, effort })) if (v) await chats.post(`chats/${r.address}/${k}`, { [k]: v });
      return {};
    },

    async action(r, { action, message_id: message, task_id: task, request }, asked) {
      const tab = tabOf(r);
      const away = async (yes) => { await chats.post(`chats/${r.address}/labels`, { labels: { 'swarmbox.parked': yes ? '1' : '' } }); await sessions.then(() => sessions.touchChat(r.address)); };
      if (isParked(r) && isChat(r) && action === 'resume') { await chatBack(r); await away(false); return {}; }
      if (isParked(r) && !(isChat(r) && action === 'close')) {
        if (action === 'close') await sessions.then(() => sessions.close(r));
        else if (action === 'resume') await kept.bring(r);
        else if (action === 'park') await sessions.then(() => { r.due = false; sessions.tell(r, parkedView(r.session, 'settled'), []); });
        else if (action === 'to_chat' || action === 'to_terminal' || action === 'unqueue' || action === 'stop_task') throw parked();
        return {};
      }
      switch (action) {
        case 'resume': return {};
        case 'park':
          if (isChat(r)) { // nothing of it runs while it is idle: it only leaves the list of those at work
            if (r.session.state === 'working' || r.session.state === 'waiting' || r.session.state === 'starting') throw atWork();
            if (tab) await chats.post(`chats/${r.address}/chat`);
            await away(true);
            return {};
          }
          if (r.session.agent && (r.session.state === 'working' || r.session.state === 'waiting')) throw atWork();
          await sessions.then(() => { r.leaving = tab; sessions.park(r); }); // said first: a terminal that is gone would be a session that is closed
          await tabs.run(['close', tab]).catch((err) => { if (err.code !== 'no_such_tab') { r.leaving = null; throw err; } });
          return {};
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
        case 'stop_task':
          if (tab || !((await agents()).chat.get(r.session.agent) || { can: {} }).can.tasks) throw unsupported('what this one left running is stopped where it runs');
          await chats.post(`chats/${r.address}/task`, { task });
          return {};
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
      if (body.action === 'resume') return { session: await reopened(session, request), message: null };
      throw notFound('session');
    }
    if (r) r.doing = request.id;
    try {
      if (r && isParked(r) && name === 'answer') throw parked();
      if (r && isParked(r) && name === 'message') await wake(r);
      const o = await does[name](r, body, asked);
      crash('done');
      if (r && !isParked(r)) await sessions.settle(r);
      return { session: (r || o).session, message: o.message || null };
    } finally { if (r && r.doing === request.id) r.doing = null; }
  }

  /** Every request that changes something comes by here. */
  function once(what) {
    const { name, body } = what;
    const { request } = body;
    return requested.do(request, [name, what.session, { ...body, request: null }], (was) => {
      const r = name === 'open' ? null : sessions.get(what.session) || ((was && was.was) || body.action === 'resume' ? null : need(what.session));
      // a message typed in a terminal leaves no trace that can be asked for: whether it arrived before the fall is not known
      if (was && name === 'message' && r && tabOf(r)) throw new Refusal('outcome_unknown', 'the box fell while it typed this message: look at the session before sending it again');
      if (was) return null;
      const session = what.session || newId('ses');
      const about = name === 'message' || (name === 'open' && body.message) ? idOf('msg', `${session} ${request.id}`) : name === 'answer' ? `${session} ${body.ask_id}` : null;
      return { session, about, ...(body.action === 'close' ? { was: r.session } : {}) };
    }, async (kept, again) => {
      const o = await run(what, { ...kept, again });
      return { session: o.session, message_id: o.message };
    });
  }

  return {
    journal, sessions, screens, front, traces, works: jobs, requests, once,

    async hello() {
      return {
        api: 'box-v1', version: VERSION, draft: true, box: { id: box.id, name: env.SWARMBOX_NAME || 'swarmbox' },
        capabilities: { events: 1, sessions: 1, conversations: 1, jobs: 1, ...Object.fromEntries(groups.names.map((g) => [g, 1])) }, journal: { head: journal.cursor(), oldest: journal.cursor(journal.oldest) },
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

    /** The terminal of a session, for a client that shows it. */
    terminal(id, asks, req) {
      return Object.assign((ws) => {
        const r = sessions.get(id);
        const tab = r && tabOf(r);
        if (tab) { registry.all(); rooms.open(ws, { session: id, tab, asks, origin: originOf(req) }); return; }
        ws.send(JSON.stringify({ type: 'closed', reason: r && isChat(r) ? 'chat' : 'ended' }));
        ws.close();
      }, { bytes: true });
    },

    group: async (name, view, query) => ({ group: name, view: view || null, state: await groups.read(name, view, query) }),
    hasGroup: (name) => groups.has(name),
    jobs: () => ({ jobs: jobs.list(), cursor: journal.cursor() }),
    job: (id) => jobs.get(id),
    act,
    here(client, m) {
      if (m && m.what !== 'preview' && m.state === 'foreground') watching.add(client); else if (!m || m.what !== 'preview') watching.delete(client);
      groups.here(client, m);
    },
    picture: ({ failed, ...o }) => joinPicture({
      ...o, failed: () => failed(unavailable('the browser of the box does not answer')),
      browser: async () => { const s = await groups.read('browser'); return s.running ? s : groups.act('browser', { action: 'start', target: null, args: {} }, {}); }, // somebody looks
    }),
    raw: (root, words, how) => files.bytes(path.join(root === 'home' ? home : '/', ...words), how),

    start() { jobs.start(); groups.start(); sessions.start(); },
    stop() {
      groups.stop();
      for (const t of soon.values()) clearTimeout(t);
      jobs.close();
      chats.stop();
      const gone = tabs.stop();
      rooms.stop();
      talks.stop();
      screens.stop();
      messages.stop();
      sessions.stop();
      journal.close();
      return gone;
    },
  };
}
