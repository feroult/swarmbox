// The sessions of the box (box-v1) as conversations for T3 Code. See talks.mjs for what a conversation has.
import { EventEmitter } from 'node:events';
import fs from 'node:fs';
import { Client } from '../api/client.mjs';
import { pathOf } from '../api/words.mjs';
import { COMMANDS, outcome, runCommand } from './commands.mjs';
import { picksOf, updatesOf } from './shape.mjs';

const FOLLOWED = 80;       // conversations followed at once; the API gives 100 to one client
const AGENTS_MS = 30000;   // the agents are asked again when somebody may miss one, at most this often
const PLACES = new Set(['worktrees', 'storage']); // groups whose work makes and removes folders
const PROGRAMS = new Set(['sysop', 'bots']); // clients that write by themselves
const PICK_MS = 5000;      // a model, a mode or an effort asked for that the agent did not take by then was not taken
const BEGINS_MS = 3000;    // a message the agent took and no turn came of: a command it answers by itself

const FIELD = { runs: 'model', mode: 'mode', effort: 'effort' }; // in the words of box-v1

/** One session. Its conversation is kept as the API tells it. */
export class Session {
  constructor(side, row) { Object.assign(this, { side, row, key: `session:${row.id}`, conv: null, cursor: null, began: null, wants: {} }); }

  get title() { return this.row.title; }
  get folder() { return pathOf(this.row.folder, { home: this.side.home }); }
  get model() { return this.row.agent; }
  get gone() { return this.row.state === 'closed'; }
  /** The worktree it works in: { folder, branch, base }; null also while that one is cleaned away: the box makes it again when somebody writes. */
  get place() { const w = this.row.worktree; return w && fs.existsSync(this.folder) ? { folder: this.folder, branch: w.branch, base: w.base } : null; }
  get away() { return this.row.view === 'terminal'; }
  /** Put away with its conversation: nobody writes in it before `wake`. */
  get asleep() { return this.row.state === 'parked'; }
  /** Put away by somebody, and not only by a box that started again. */
  get settled() { return this.asleep && this.row.parked_for !== 'interrupted'; }
  /** It has nothing to do and nobody to wait for. */
  get rests() { const c = this.conv; return ['idle', 'failed', 'login_needed'].includes(this.row.state) && !(c && (c.live.turn || c.asks.length || c.queue.length)); }
  /** The model it runs, its mode, and how much it thinks; null for what is not known, or is in no list of its agent. */
  get picks() {
    const { model = null, mode = null, effort = null, models = [] } = (this.conv && this.conv.live) || {};
    return picksOf({ runs: models.some((m) => m.id === model) ? model : null, mode: this.takes('mode').includes(mode) ? mode : null, effort, ...this.wants });
  }

  /** Its modes: { id, name, role }. */
  get modes() { return this.side.modesOf(this.row.agent); }

  /** What one of them takes now; none when that is not known. */
  takes(what) {
    const { models = [], efforts = [] } = (this.conv && this.conv.live) || {};
    if (what === 'runs') return models.map((m) => m.id);
    if (what === 'mode') return this.modes.map((m) => m.id);
    const next = this.wants.runs && models.find((m) => m.id === this.wants.runs); // the agent did not say yet what goes with it
    return next ? next.efforts : efforts;
  }

  /** What it costs so far and how full its memory is, as T3 takes it; null when the agent does not say. */
  get usage() {
    const { context, cost_usd: cost } = (this.conv && this.conv.live) || {};
    return context ? { used: context.used, size: context.size, ...(typeof cost === 'number' ? { cost: { amount: cost, currency: 'USD' } } : {}) } : null;
  }

  /** What it left running in the background. */
  get tasks() { return ((this.conv && this.conv.live.tasks) || []).map((x) => x.name).filter(Boolean); }
  /** Nobody wrote in it, as far as can be seen from here: of a terminal nothing is. One that T3 opened has its thread. */
  get bare() {
    if (this.row.opened_by && this.row.opened_by.client === this.side.name) return false;
    return this.away || Boolean(this.conv && !this.conv.live.turn && !this.conv.queue.length && !this.conv.items.some((i) => i.type === 'user'));
  }

  /** What was said, in order: { id, at, words, person, mine, ready, over, stop, updates }. */
  exchanges() {
    const c = this.conv;
    if (!c) return [];
    const out = [];
    for (const i of c.items) {
      if (i.parent) continue;
      if (i.type === 'user') out.push({ id: i.message_id || i.id, at: Date.parse(i.at), words: i.text || '(a picture)', ...(i.images && i.images.length ? { pictures: () => this.pictures(i.images) } : {}), person: !(i.by && (i.by.actor || PROGRAMS.has(i.by.client))), mine: Boolean(i.by && i.by.client === this.side.name), ready: true, items: [] });
      else if (out.length) out.at(-1).items.push(i);
    }
    const last = out.at(-1);
    for (const x of out) {
      if (x !== last) x.over = true;
      else if (c.live.turn || c.asks.length) x.over = false;
      else x.over = this.began === x.id || this.overdue(x.id);
      const cut = x.items.some((i) => i.type === 'notice' && i.code === 'stopped') || (x === last && this.stopped === x.id);
      x.stop = cut ? 'cancelled' : 'end_turn';
      x.updates = () => x.items.flatMap((i) => updatesOf(i, { home: this.side.home, folder: this.folder }));
    }
    return out;
  }

  /** Those of a message: [{ mime, data }], data in base64. One that is not there any more is left out. */
  async pictures(list) {
    const all = await Promise.all(list.map(({ id, mime }) => this.side.api.get(`/v1/sessions/${this.row.id}/images/${id}`, { raw: true }).then((b) => ({ mime, data: b.toString('base64') }), (err) => { this.side.log(`a picture: ${err.message}`); return null; })));
    return all.filter(Boolean);
  }

  // no turn came of it for a while
  overdue(id) {
    if (!this.since || this.since.id !== id) { this.since = { id, at: Date.now() }; setTimeout(() => this.side.emit('change', this), BEGINS_MS + 10).unref(); }
    return Date.now() - this.since.at > BEGINS_MS;
  }

  // its turn begins with the message or right after it, and may be over before anybody looks
  turns() { const u = this.conv.items.findLast((i) => i.type === 'user' && !i.parent); if (u) this.began = u.message_id || u.id; }

  /** The exchange a message became: null while it waits its turn, undefined when it left no trace. */
  named(name) {
    const all = this.exchanges();
    const x = all.find((e) => e.id === name);
    if (x) return x;
    if (!this.conv || this.conv.queue.some((q) => q.message_id === name)) return null;
    const since = this.asked && this.asked.get(name);
    return since && Date.now() - since < BEGINS_MS ? null : undefined;
  }

  /** The message the box wrote to the agent because of `f`, by its name; null when none came. */
  async askedBy(f) {
    this.side.follow(this);
    const names = () => (this.conv ? [...this.exchanges().filter((x) => x.mine).map((x) => x.id), ...this.conv.queue.map((q) => q.message_id)] : []);
    const had = new Set(names());
    await f();
    for (const end = Date.now() + BEGINS_MS; Date.now() < end && !this.gone;) {
      const name = names().find((n) => !had.has(n));
      if (name) return name;
      await new Promise((ok) => { setTimeout(ok, 50); });
    }
    return null;
  }

  asks() { return this.conv && !this.away ? this.conv.asks : []; }

  async say(text, images) {
    this.side.follow(this);
    const { message_id: id } = await this.side.api.ask(`/v1/sessions/${this.row.id}/messages`, { content: { text, images }, when: 'now' });
    this.sent(id);
    return id;
  }

  sent(id) { (this.asked ||= new Map()).set(id, Date.now()); setTimeout(() => this.side.emit('change', this), BEGINS_MS + 10).unref(); }

  /** `by`: person, or program when T3 found it by itself. */
  async rename(title, by) {
    await this.side.api.ask(`/v1/sessions/${this.row.id}`, { title, title_by: by }, { method: 'PATCH' });
    this.row = { ...this.row, title };
  }

  async pick(what, value) {
    await this.side.api.ask(`/v1/sessions/${this.row.id}`, { [FIELD[what]]: value }, { method: 'PATCH' });
    delete this.wants[what];
    if (this.conv && this.conv.live[FIELD[what]] === value) return; // it said so already
    this.wants[what] = value; // until it does
    const timer = setTimeout(() => { if (this.wanting[what] !== timer) return; delete this.wants[what]; this.side.emit('change', this); }, PICK_MS);
    timer.unref();
    (this.wanting ||= {})[what] = timer;
  }

  async act(action) { return this.side.api.ask(`/v1/sessions/${this.row.id}/actions`, { action }); }
  async park() { this.side.row((await this.act('park')).session); }
  /** Asked by T3's page and by the message that comes with it: once. */
  wake() { this.waking ||= this.act('resume').then((o) => this.side.row(o.session)).finally(() => { this.waking = null; }); return this.waking; }
  async stop(x) { this.stopped = x && x.id; await this.act('stop'); }
  /** Another conversation in the place of this one: the same agent, folder, name and choices, and nothing of what was said. Not every agent has a /clear, and
   * the one before can be opened again. { talk, name }, as `open` of its side; who asks closes this one. */
  async afresh(text, images) { return this.side.open({ model: this.model, picks: this.picks, folder: this.folder, title: this.title, text, images }); }
  async close() { await this.act('close'); }
  async back() { await this.act('to_chat'); this.side.follow(this); }

  async answer(ask, given) {
    const body = { ask_id: ask.id, option: null, answers: null, note: null };
    if (ask.kind === 'question') {
      if (given) body.answers = Object.fromEntries(Object.entries(given).map(([q, a]) => [q, [].concat(a)])); else body.option = 'deny';
    } else {
      const o = given && ask.options.find((x) => x.id === given.choice);
      const no = ask.options.find((x) => x.role === 'deny' || x.role === 'keep_planning');
      if (o) body.option = o.id;
      else { body.option = no ? no.id : 'cancel'; if (given && given.choice) body.note = given.choice; } // own words instead of a choice: it does not go on, and hears why
    }
    await this.side.api.ask(`/v1/sessions/${this.row.id}/answers`, body);
  }

  take(m) {
    this.told(m);
    for (const [what, value] of Object.entries(this.wants)) if (this.conv.live[FIELD[what]] === value) delete this.wants[what];
    this.side.learn(this);
  }

  told(m) {
    if (m.op === 'conversation') {
      this.conv = m.conversation;
      if (this.conv.live.turn || (this.conv.items.at(-1) || {}).type !== 'user') this.turns(); // it was answered before anybody looked
      this.cursor = m.conversation.cursor;
    } else for (const c of m.changes) this.change(c);
  }

  change(c) {
    const v = this.conv;
    this.cursor = `${this.cursor.split(':')[0]}:${c.n}`;
    const at = v.items.findIndex((i) => i.id === (c.item ? c.item.id : c.item_id));
    if (c.op === 'item') { if (at < 0) v.items.push(c.item); else v.items[at] = c.item; if (v.live.turn) this.turns(); }
    else if (c.op === 'item_gone') v.items.splice(at, 1);
    else if (c.op === 'append') v.items[at][c.field] = (v.items[at][c.field] || '') + c.text;
    else if (c.op === 'ask') v.asks.push(c.ask);
    else if (c.op === 'ask_gone') v.asks = v.asks.filter((a) => a.id !== c.ask_id);
    else if (c.op === 'queued') v.queue.push(c.queued);
    else if (c.op === 'unqueued') v.queue = v.queue.filter((q) => q.message_id !== c.message_id);
    else if (c.op === 'live') { v.live = c.live; if (c.live.turn) this.turns(); }
    else if (c.op === 'cleared') v.items = [];
  }
}

/** Emits change(talk) for what is new in one, models() when what can be started changed, and commands() when what can be written after a / did. */
export class BoxSide extends EventEmitter {
  constructor({ socketPath, name, home, studio = 'http://localhost:7681', log = () => {}, retryMs }) {
    super();
    Object.assign(this, { name, home, studio, log, talks: new Map(), followed: new Map(), agents: [], worktrees: null, known: {} });
    this.api = new Client({ socketPath, name, retryMs });
  }

  start() {
    return this.api.listen({
      up: () => { this.load().catch((err) => { this.log(`sessions: ${err.message}`); if (this.api.ws) this.api.ws.socket.destroy(); }); },
      told: (m) => this.told(m),
    });
  }

  stop() { this.api.close(); }

  models() { return this.agents.filter((a) => a.installed && a.views.includes('chat')).map((a) => { const { runs = [], efforts = [] } = this.known[a.id] || {}; return { id: a.id, name: a.name, runs, modes: this.modesOf(a.id), efforts }; }); }
  modesOf(agent) { return ((this.agents.find((a) => a.id === agent) || {}).modes || []).map((m) => ({ id: m.id, name: m.name, role: m.role })); }

  /** An agent says what it takes only in a conversation: it is kept for those that begin (`known`, which who made this side remembers). Of each conversation
   * only what is new in it counts: two that differ would take turns otherwise. */
  learn(t) {
    const { efforts = [], models = [], commands = [] } = t.conv.live;
    const says = {
      efforts: [...new Set([efforts, ...models.map((m) => m.efforts || [])].sort((a, b) => b.length - a.length).flat())],
      runs: models.map((m) => ({ id: m.id, name: m.name })),
      commands: commands.map((c) => ({ name: c.name, about: c.about || '' })),
    };
    const had = (this.known[t.row.agent] ||= {});
    const last = t.says || {};
    const news = Object.keys(says).filter((k) => says[k].length && JSON.stringify(says[k]) !== JSON.stringify(last[k]));
    t.says = says;
    const changed = news.filter((k) => JSON.stringify(says[k]) !== JSON.stringify(had[k]));
    for (const k of changed) had[k] = says[k];
    if (changed.length) this.emit('learned');
    if (changed.some((k) => k !== 'commands')) this.emit('models');
    if (news.includes('commands')) this.emit('commands');
  }

  /** What can be written after a / in a conversation, of each agent: [{ agent, name, about }]. A repository may have its own, so those of all that are open. */
  commands() {
    const out = new Map();
    const put = (agent, all = []) => { for (const c of all) if (!out.has(`${agent} ${c.name}`)) out.set(`${agent} ${c.name}`, { agent, ...c }); };
    for (const t of this.talks.values()) if (t.says) put(t.row.agent, t.says.commands);
    for (const a of this.models()) put(a.id, (this.known[a.id] || {}).commands);
    return [...out.values()];
  }

  /** Those of the box itself. */
  own() { return Object.entries(COMMANDS).map(([name, c]) => ({ name, about: c.about })); }

  async look() {
    this.looked = Date.now();
    const hello = await this.api.get('/v1');
    this.worktrees ||= (await this.view('worktrees/place')).root || null;
    this.agents = hello.agents;
    this.emit('models');
    return hello;
  }

  /** An agent may have been installed: nothing tells it. */
  again() { if (Date.now() - this.looked > AGENTS_MS) this.look().catch((err) => this.log(`agents: ${err.message}`)); }

  async load() {
    const hello = await this.look();
    this.api.say({ op: 'listen', id: 'events', channel: 'events', after: hello.journal.head, types: null });
    const rows = [];
    for (let page = ''; page !== null;) { const l = await this.api.get(`/v1/sessions${page && `?page=${page}`}`); rows.push(...l.sessions); page = l.next; }
    for (const [id, t] of this.talks) if (!rows.some((r) => r.id === id)) this.row({ ...t.row, state: 'closed' });
    const again = [...this.followed.values()];
    this.followed.clear();
    for (const r of rows.sort((a, b) => a.changed_at.localeCompare(b.changed_at))) this.row(r);
    for (const t of again) if (!t.gone) this.follow(t);
    this.emit('all', new Set(this.talks.keys().map((id) => `session:${id}`)));
  }

  told(m) {
    if (m.id === 'events') {
      if (m.op === 'reset') { this.load().catch((err) => this.log(`sessions: ${err.message}`)); return; }
      for (const e of m.events || []) {
        if (e.data && e.data.session) this.row(e.data.session);
        if (/^worktree\.merge/.test(e.type)) this.ended(this.talks.get(e.session_id), e);
        if (e.type === 'group.changed' && PLACES.has(e.data.group)) this.emit('places');
      }
      return;
    }
    const t = this.followed.get(m.id);
    if (!t) return;
    if (m.op === 'refused' || m.op === 'reset') { this.followed.delete(m.id); if (m.error && m.error.retryable) setTimeout(() => this.follow(t), 1000).unref(); return; }
    if (m.op === 'conversation' || m.op === 'changes') { t.take(m); this.emit('change', t); }
  }

  /** A merge that waited for its agent is over: who asked for it in T3 is told, now or with the next turn. */
  ended(t, e) { if (!t) return; if (t.awaits) t.merge = e; else t.note = outcome(e); }

  row(r) {
    if (!r.agent || !r.listed) return;
    if (!this.agents.some((a) => a.id === r.agent && a.installed)) this.again();
    let t = this.talks.get(r.id);
    if (t && r.revision < t.row.revision) return;
    if (!t) { if (r.state === 'closed') return; t = new Session(this, r); this.talks.set(r.id, t); }
    t.row = r;
    if (t.gone) { this.talks.delete(r.id); this.forget(t); } else if (t.away) this.forget(t); else this.follow(t);
    this.emit('change', t);
  }

  forget(t) { if (this.followed.delete(t.row.id)) this.api.say({ op: 'unlisten', id: t.row.id }); }

  follow(t) {
    if (t.away || t.gone) return;
    const { id } = t.row;
    const was = this.followed.delete(id);
    this.followed.set(id, t); // the last used is the last
    if (was) return;
    this.api.say({ op: 'listen', id, channel: 'conversation', session_id: id, after: t.cursor });
    if (this.followed.size > FOLLOWED) this.forget(this.followed.values().next().value);
  }

  /** What a group of the box says; nothing when it cannot. */
  async view(where) { try { return (await this.api.get(`/v1/${where}`)).state || {}; } catch (err) { this.log(`${where}: ${err.message}`); return {}; } }

  async act(group, action, target, args, options) { return (await this.api.ask(`/v1/${group}/actions`, { action, target, args }, options)).result; }
  /** The same as `view`, for who has to know why not. */
  async read(where, options) { return (await this.api.get(`/v1/${where}`, options)).state; }
  worktree(t) { return this.read(`worktrees/status?worktree=${encodeURIComponent(t.row.worktree.id)}`); }
  repository(t) { return this.read(`repositories/status?path=${encodeURIComponent(t.folder)}`); }
  /** A command of the box, written in the thread of `talk` (commands.mjs). */
  run(command, talk) { return runCommand(command, { side: this, talk }); }

  /** Whether a new agent in this folder gets a worktree: what the box is told to do where another one works. null: the person gave up. */
  async apart(folder, crowd) {
    const { repository, here, when } = await this.view(`repositories/check?path=${encodeURIComponent(folder)}`);
    const agents = repository ? here.filter((p) => p.agent) : [];
    if (!agents.length || when === 'off') return 'same';
    return when === 'auto' ? 'own' : crowd(agents);
  }

  owns(key) { return key.startsWith('session:'); }

  /** One that was closed, with its conversation. */
  async reopen(key) {
    const id = key.slice('session:'.length);
    this.row((await this.api.ask(`/v1/sessions/${id}/actions`, { action: 'resume' })).session);
    return this.talks.get(id);
  }

  /** A new session, with its first message. `made`: the folder is a worktree another program made, from the branch `base`. `crowd(agents)` asks the person
   * whether it works apart from them: 'own', 'same', or null, and then nothing is opened. */
  async open({ model, picks = {}, folder, title = null, text, images, made = null, crowd = null }) {
    let where = 'same';
    if (made && made.onto) await this.act('worktrees', 'adopt', folder, made); // where the person said it begins, or it does not
    else if (made) await this.act('worktrees', 'adopt', folder, made).catch((err) => this.log(`${folder} is not of the box: ${err.message}`));
    else if (folder && crowd) where = await this.apart(folder, crowd);
    if (!where) return null;
    folder ||= this.home;
    const place = `${folder}/`.startsWith(`${this.home}/`) ? { root: 'home', path: folder.slice(this.home.length + 1) } : { root: 'box', path: folder.slice(1) };
    const r = await this.api.ask('/v1/sessions', { agent: model, view: 'chat', folder: place, worktree: where === 'own' ? { base: null } : null, mode: picks.mode || null, model: picks.runs || null, ...(picks.effort ? { effort: picks.effort } : {}), title, resume: null, context: true, keep: true, message: { text, images } });
    this.row(r.session);
    const t = this.talks.get(r.session.id);
    this.follow(t);
    t.sent(r.message_id);
    return { talk: t, name: r.message_id };
  }
}
