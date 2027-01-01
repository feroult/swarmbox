// T3 Code as one more window on the box. T3 believes it runs an agent of its own; the agent is this bridge, and behind it are the sessions of the
// box and the threads of its bots, whichever client they came from.
//
//   box -> T3   what somebody wrote elsewhere goes to T3 as a message of the thread (t3.mjs). T3 then prompts its agent, which knows the words,
//               says them to nobody, and answers with the conversation as it grows.
//   T3 -> box   any other prompt is a message of that conversation, or begins one.
//
// Settled in T3 and parked in the box are one thing, whoever does it; a message brings both back. A thread that a person archives or deletes in T3 parks
// its session once it rests, and never closes it, for T3 is only one window on it. A session closed in the box is archived in T3, and who takes its thread
// out of the archive and writes goes on with the same conversation, while the box keeps it.
//
// A room is one conversation and its T3 thread. What T3 has is remembered by the names of the messages, so nothing is said twice.
import { EventEmitter } from 'node:events';
import fs from 'node:fs';
import { readJson, writeJson } from '../api/files.mjs';
import { commandIn } from './commands.mjs';
import { said } from './said.mjs';
import { fits, formsOf, FREE, images, modeFor, nameOfWay, PICKS, picked, pickOptions, picksOf, wayOf } from './shape.mjs';
import { written } from './writes.mjs';

const TOGETHER_MS = 80;     // what comes this close goes to T3 at once
const STEER_MS = 4000;      // after a steer its message comes
const RETRY_MS = 3000;      // T3 is down or not ready
const ARRIVES_MS = 20000;
const BUSY_MS = 20000;
const REST_MS = 15000;     // T3 asks for the rest of an answer by itself after it fell; not when it was the bridge that did
const OPENED_MS = 3000;    // a session with no message for this long has its thread without one
const GONE_MS = 5000;      // a worktree goes after the last of its agents
const LOOK_MS = 3000;      // between two looks at whether the folders of the threads are there
const TITLE = 120;          // of a session
const PLACES = 20;         // tries to tell T3 where a thread is, or that it is over
const OVER_DAYS = 90;      // the thread of a closed session is known this long: more than the box keeps its conversation
const STRAYS = 5;          // times a thread is put back: T3 may have its own idea of a folder's name
const KNOWN = 50;           // names kept for a room
const TOLD_MS = 3000;      // T3 tells how a new thread is before its first message comes
const REST = 'Here is the rest of that answer.';
const OPENED = 'Opened in SwarmBox';
const OWN = new Set(['clear']); // T3 has one of its own
const GOES_ON = /^Continue where you left off/; // T3 after a restart in the middle of a turn

const placeOf = (talk) => JSON.stringify(talk.place || null);
const same = (a, b) => Object.keys(PICKS).every((k) => (a[k] || null) === (b[k] || null));
const flat = (s) => String(s || '').replace(/\s+/g, ' ').trim();
const sleep = (ms) => new Promise((r) => { setTimeout(r, ms); });

// a choice typed as words is that choice
const chosen = (field, v) => { const o = typeof v === 'string' && (field.oneOf || []).find((x) => flat(x.title).toLowerCase() === flat(v).toLowerCase()); return o ? o.const : v; };

class Room {
  constructor(bridge, talk, mem) { Object.assign(this, { bridge, talk, mem, again: new Set(mem.open), sent: new Map(), forms: new Map(), news: new EventEmitter(), pushing: false, formOpen: 0 }); this.news.setMaxListeners(0); }

  /** The exchanges whose answer T3 does not have to the end. */
  get open() { return this.mem.open || []; }
  set open(ids) { if (ids.length || this.open.length) { this.mem.open = ids; this.bridge.save(); } }

  /** T3 has the words of this exchange. */
  has(x) { return x.mine || this.mem.known.includes(x.id) || x.at < this.mem.at; }
  knows(x) { this.mem.known = [...this.mem.known, x.id].slice(-KNOWN); this.mem.at = Math.max(this.mem.at, x.at); this.bridge.save(); }

  /** Something new, or `ms` went by. */
  wait(ms) { return new Promise((ok) => { const over = () => { clearTimeout(timer); this.news.off('news', over); ok(); }; const timer = setTimeout(over, ms); this.news.once('news', over); }); }
}

export class Bridge {
  /** `t3`: its commands (t3.mjs). `sides`: where conversations come from. `file`: what is remembered. */
  constructor({ sides, t3, file, log = () => {}, times = {} }) {
    const memory = readJson(file) || {};
    Object.assign(this, { sides, t3, file, log, times: { together: TOGETHER_MS, steer: STEER_MS, retry: RETRY_MS, arrives: ARRIVES_MS, busy: BUSY_MS, rest: REST_MS, opened: OPENED_MS, gone: GONE_MS, look: LOOK_MS, told: TOLD_MS, ...times }, rooms: new Map(), ways: new Map(), news: new EventEmitter().setMaxListeners(0), peers: new Set(), waiting: [], starts: Promise.resolve(), stopped: false, lost: new Set(), replaced: new Set() });
    this.memory = { rooms: memory.rooms || {}, mine: memory.mine || [], blank: memory.blank || [], known: memory.known || Object.fromEntries(Object.entries(memory.efforts || {}).map(([agent, efforts]) => [agent, { efforts }])) };
    for (const mem of Object.values(this.memory.rooms)) if ('effort' in mem) { mem.picks = picksOf(mem); delete mem.effort; }
    for (const [key, mem] of Object.entries(this.memory.rooms)) if (mem.over && Date.now() - mem.over > OVER_DAYS * 86400000) delete this.memory.rooms[key];
    for (const s of sides) { s.on('change', (talk) => this.changed(talk)); s.on('all', (keys) => this.missed(s, keys)); s.on('places', () => this.moved()); s.on('commands', () => this.tellCommands()); }
    this.looks = setInterval(() => this.look(), this.times.look);
    this.looks.unref();
  }

  save() { writeJson(this.file, this.memory); }

  roomOf(talk) {
    let r = this.rooms.get(talk.key);
    if (!r) {
      const mem = (this.memory.rooms[talk.key] ||= { thread: null, session: null, at: 0, known: [] });
      r = new Room(this, talk, mem);
      this.rooms.set(talk.key, r);
      if (mem.over) { // it was closed, and is open again: T3 has all there was
        delete mem.over;
        mem.at = Date.now();
        r.seen = true;
        this.unshelve(r).catch((err) => this.log(`${talk.key}: its thread is not back: ${err.message}`));
      }
      if (r.open.length) this.later(r);
    }
    r.talk = talk;
    return r;
  }

  roomIn(thread) { return thread ? [...this.rooms.values()].find((r) => r.mem.thread === thread) : null; }
  talkFree(key) { return !(this.memory.rooms[key] || {}).thread; }

  changed(talk) {
    if (this.replaced.has(talk.key)) return; // its thread went on with another
    if (talk.gone && (this.rooms.get(talk.key) || {}).talk !== talk) return; // a late word of one that is over: its conversation may be open again, as another
    const r = this.roomOf(talk);
    if (talk.gone) { this.over(r); return; }
    r.news.emit('news');
    this.shelve(r);
    this.place(r);
    this.name(r);
    this.keep(r);
    this.meter(r);
    if (!r.seen) {
      const all = talk.exchanges().filter((x) => x.ready || x.over);
      if (all.length) r.seen = true; else if (!this.bare(r)) return;
      // the first time a conversation is seen, T3 gets its last message: the thread is there and goes on; what was before stays in the box
      if (!r.mem.known.length && !r.mem.at && all.length > 1) { r.mem.at = all.at(-1).at; r.before = all.length - 1; this.save(); }
    }
    if (!r.pushing && (r.due || this.next(r))) { r.pushing = true; this.push(r).catch((err) => this.log(`to T3: ${err.stack}`)).finally(() => { r.pushing = false; if (this.stopped) return; if (r.due || this.next(r)) this.changed(talk); else { this.shelve(r); this.place(r); this.name(r); this.keep(r); } }); }
  }

  /** One that nobody wrote in, or that is open as a terminal: whether its thread is to begin now. It waits a moment, for the message it may be opened with. */
  bare(r) {
    if (!r.talk.bare || r.mem.thread || r.mem.out || r.talk.asleep) return false;
    if (!r.opens) { r.opens = setTimeout(() => { r.opening = true; if (!this.stopped) this.changed(r.talk); }, this.times.opened); r.opens.unref(); }
    return r.opening;
  }

  // an answer was cut in T3, and nobody asked for what is left of it
  later(r) {
    clearTimeout(r.rest);
    r.rest = setTimeout(() => { if (!this.stopped && r.open.length && !(r.peer && r.peer.live.size)) { r.due = true; this.changed(r.talk); } }, this.times.rest);
    r.rest.unref();
  }

  /** T3 has the thread in the checkout its conversation works in, so that its branch and its changes are those. It takes that between two turns only. */
  async place(r) {
    const key = placeOf(r.talk);
    if (r.placing || r.mem.out || !r.mem.thread || key === (r.mem.place || 'null') || key === r.unplaced) return;
    r.placing = true;
    let last;
    for (let n = 0; n < PLACES && !this.stopped && !r.talk.gone && !r.mem.out && r.mem.thread && key === placeOf(r.talk);) {
      if (r.pushing || (r.peer && r.peer.live.size)) { await r.wait(this.times.retry); continue; }
      try { r.placed = await this.t3.place(r.mem.thread, r.talk.place || null); r.mem.place = key; this.save(); last = null; break; } catch (err) { last = err; n += 1; }
      await sleep(this.times.retry);
    }
    r.placing = false;
    if (last && !this.stopped && !r.talk.gone && key === placeOf(r.talk)) { r.unplaced = key; this.log(`${r.talk.key}: T3 does not take its folder: ${last.message}`); } else if (!this.stopped && !r.talk.gone) { this.strays(r); this.place(r); }
  }

  /** Folders came or went: a thread in one that is gone takes no message in T3, so it waits in its project. */
  moved() {
    for (const r of this.rooms.values()) this.place(r);
    for (const [key, mem] of Object.entries(this.memory.rooms)) if (mem.over && !this.rooms.has(key)) this.leave(mem, 0);
  }

  /** A command in a terminal removes a worktree and tells nobody: the folders themselves say it. One that is over is tried once. */
  look() {
    for (const r of this.rooms.values()) this.place(r);
    for (const [key, mem] of Object.entries(this.memory.rooms)) {
      if (!mem.over || this.rooms.has(key) || this.lost.has(key) || !/^\{/.test(mem.place || '') || fs.existsSync(JSON.parse(mem.place).folder)) continue;
      this.lost.add(key);
      this.leave(mem, 0);
    }
  }

  /** A person moved a thread to another folder in T3. Its agent stays where it works, so the thread is put back: `r.at.folder` is where T3 has it, null in its project. */
  strays(r) {
    const { talk, mem } = r;
    const { folder, sequence } = r.at || {};
    if (folder === undefined || talk.gone || mem.out || !mem.thread || !talk.folder || r.placing || (talk.place && mem.place === undefined) || sequence < (r.placed || 0)) return;
    const there = folder ? `${talk.folder}/`.startsWith(`${folder}/`) : !talk.place;
    if (there || (r.strayed || 0) >= STRAYS) return;
    r.strayed = (r.strayed || 0) + 1;
    mem.place = 'elsewhere';
    this.log(`${talk.key}: put back where it works`);
    this.place(r);
  }

  /** What T3 says of a thread (server.mjs). */
  named({ id, title, naming, chosen: choice, way = null, settled = false, folder, sequence, left = null }) {
    const r = this.roomIn(id);
    if (left === 'deleted') this.ways.delete(id); else if (way && !(r && sequence < (r.choices || 0))) { this.ways.set(id, way); this.news.emit('way'); }
    if (!r && left === 'deleted') { const mem = Object.values(this.memory.rooms).find((m) => m.thread === id && /^\{/.test(m.place || '')); if (mem) this.rescue(id, JSON.parse(mem.place)); }
    if (!r) return;
    if (sequence > (r.shelved || 0)) this.putAway(r, left); // not what the bridge did itself
    if (left) return;
    if (sequence >= ((r.at || {}).sequence || 0)) { r.at = { folder, sequence }; this.strays(r); }
    if (sequence >= (r.settles || 0)) { r.settled = settled; this.shelve(r); }
    if (choice && sequence >= (r.choices || 0)) { Object.assign(r, { chosen: choice, chosenAt: sequence }); this.keep(r); }
    if (sequence < (r.titled || 0)) return; // from before the name it was given last
    if (title !== r.theirs) r.by = r.naming || naming ? 'program' : 'person';
    Object.assign(r, { theirs: title, naming });
    this.name(r);
  }

  // ---- out of the way

  /** What a person did with its thread in T3: 'archived', 'deleted', or null when it is in the list. `mem.out`: why it is not; `mem.park`: its session is still to be parked. */
  putAway(r, how) {
    const { mem } = r;
    if (how ? mem.out === how : !mem.out) return;
    const { place } = r.talk;
    if (how === 'deleted' && place) this.rescue(mem.thread, place);
    Object.assign(mem, { out: how, park: Boolean(how && r.talk.park && !r.talk.asleep) });
    if (how === 'deleted') Object.assign(mem, { thread: null, session: null, place: null, title: null, picks: null });
    if (how === 'deleted') { Object.assign(r, { theirs: null, chosen: null, open: [] }); r.sent.clear(); }
    if (!how) mem.settled = Boolean(r.talk.settled); // as the box has it: what T3 says now is what the person wants
    if (!how && r.open.length) r.due = true; // what is left of the answer it was put away in
    this.save();
    this.log(`${r.talk.key}: ${how || 'back'} in T3`);
    r.news.emit('news');
    if (how) this.shelve(r); else this.changed(r.talk);
  }

  /** The worktree of a deleted thread may go with it, with what nobody committed there. */
  rescue(thread, place) { this.t3.rescue(thread, place).then((commit) => { if (commit) this.log(`what was not committed in ${place.folder} is on ${place.branch}`); }, (err) => this.log(`what was not committed in ${place.folder}: ${err.message}`)); }

  /** What is put away on one side is so on the other, when the agent rests. */
  shelve(r) {
    const { talk, mem } = r;
    if (r.shelving || talk.gone || this.stopped) return;
    if (mem.park && talk.asleep) { mem.park = false; this.save(); }
    let act = null;
    if (mem.park) { if (talk.rests && !r.pushing) act = async () => { await talk.park(); mem.park = false; }; } else if (mem.out === 'parked') act = () => this.unshelve(r); // by a bridge that archived what was parked
    else act = this.settling(r);
    if (!act) return;
    r.shelving = Promise.resolve().then(act).then(() => true, (err) => { // T3 may tell of it before it answers
      if (r.unshelved !== err.message) { r.unshelved = err.message; this.log(`${talk.key}: not put away, or not back: ${err.message}`); }
      r.tried = (r.tried || 0) + 1;
      if (r.tried < PLACES) setTimeout(() => this.shelve(r), this.times.retry).unref(); // T3 may not know yet that the turn is over; later, with the next change
      return false;
    }).then((done) => { r.shelving = null; this.save(); if (done) r.tried = 0; if (done && !this.stopped) this.changed(r.talk); });
  }

  /** Settled in T3 is settled in the box. `mem.settled` is what both had, and when both changed, that of the box stays. */
  settling(r) {
    const { talk, mem } = r;
    if (talk.settled === undefined || mem.out || !mem.thread) return null;
    const had = Boolean(mem.settled);
    const ours = talk.settled;
    const theirs = r.settled ?? had;
    const both = (v) => { mem.settled = v; this.save(); };
    if (ours !== had) {
      if (theirs === ours) { both(ours); return null; }
      if (ours && (r.pushing || (r.peer && r.peer.live.size))) return null; // T3 settles nothing that has a turn
      return async () => { const n = await (ours ? this.t3.settle(mem.thread) : this.t3.unsettle(mem.thread)); Object.assign(r, { settled: ours, settles: n }); both(ours); };
    }
    if (theirs === had) return null;
    if (!theirs) return async () => { await talk.wake(); both(false); };
    return talk.rests && !r.pushing ? async () => { await talk.park(); both(true); } : null;
  }

  /** Back in the list of T3: somebody writes in it. */
  async unshelve(r) {
    const { mem } = r;
    if (mem.thread) { try { r.shelved = await this.t3.unarchive(mem.thread); } catch (err) { if (!/not archived/i.test(err.message)) throw err; } }
    Object.assign(mem, { out: null, park: false, settled: !r.talk.settled }); // T3 is told how it is in the box
    this.save();
  }

  /** The agent T3 shows for a thread, and its picks: the model, the mode, the effort. The agent stays the one it began with: T3 cannot lock its list, so another
   * is put back. A pick is one for both sides, as the name: `mem.picks` is what both had, and when both changed one, that of the box stays. The mode is T3's
   * Permissions and Plan: `mem.ways` says that T3 was told it once. */
  keep(r) {
    const act = !r.keeping && !r.mem.out && r.mem.thread && !r.talk.gone && !this.stopped && this.choice(r);
    if (!act) return;
    r.keeping = act().then(() => true, (err) => {
      if (r.unkept !== err.message) { r.unkept = err.message; this.log(`${r.talk.key}: a choice was not taken: ${err.message}`); }
      return false; // tried with the next change
    }).then((again) => { r.keeping = null; if (again) this.keep(r); });
  }

  choice(r) {
    const { talk, mem, chosen } = r;
    const had = picksOf(mem.picks);
    const ours = picksOf(talk.picks);
    const theirs = chosen && chosen.model === talk.model ? picksOf(chosen) : null; // null: nothing said, or of another agent
    const modes = talk.modes || [];
    const of = (id) => modes.find((m) => m.id === id);
    const way = this.ways.get(mem.thread);
    if (theirs) {
      const old = !mem.ways && way && way.access === FREE && !way.plan; // from when its mode was not told to T3: it says nothing
      if (!had.mode && !mem.ways && way && !old) had.mode = ours.mode; // but another one was chosen by a person
      const mode = had.mode && way && !old ? modeFor(modes, way, had.mode) : null; // until the box says its mode there is none to change
      theirs.mode = mode ? mode.id : had.mode;
      if (mode) this.fell(r, mode, way);
    }
    const shown = (picks) => theirs && same({ ...theirs, mode: null }, { ...picks, mode: null }) && (!of(picks.mode) || fits(of(picks.mode), way));
    const show = async (picks) => {
      const now = wayOf(of(picks.mode));
      const n = await this.t3.choose(thread, talk.model, picks, { plan: Boolean((now || way || {}).plan), ...(now && now.access && !(way && way.access === now.access) ? { access: now.access } : {}) });
      if (mem.thread !== thread) return;
      if (now) { this.ways.set(thread, { ...way, ...now }); mem.ways = true; }
      r.choices = n;
      if ((r.chosenAt || 0) <= n) r.chosen = { model: talk.model, ...picks };
    };
    const { thread } = mem;
    const both = (now) => { if (mem.thread !== thread) return; mem.picks = { ...had, ...now }; this.save(); }; // it may be another by then
    const moved = Object.fromEntries(Object.entries(ours).filter(([k, v]) => v && v !== had[k]));
    if (Object.keys(moved).length) return async () => { const now = { ...(theirs || had), ...moved }; if (!shown(now)) await show(now); both(moved); };
    if (!chosen) return null;
    if (!theirs) return () => show(had);
    const k = Object.keys(PICKS).find((x) => theirs[x] !== had[x]); // the model first: it says which efforts there are
    if (!k) return shown(had) ? null : () => show(had);
    if (talk.asleep) return null; // one that is put away takes it when it wakes
    const back = () => show({ ...theirs, [k]: had[k] });
    // an agent does not go back to a choice of its own, and not every model takes each effort
    const takes = theirs[k] && talk.pick && !talk.away ? talk.takes(k) : null;
    if (!takes || (takes.length && !takes.includes(theirs[k]))) return back;
    return async () => {
      try { await talk.pick(k, theirs[k]); if (k === 'mode') mem.ways = true; both({ [k]: theirs[k] }); } catch (err) {
        if (err.code === 'busy') throw err; // when its turn is over
        this.log(`${talk.key}: its ${PICKS[k].name.toLowerCase()}: ${err.message}`);
        await back();
      }
    };
  }

  /** Not every agent has every way of T3: the person hears once which one it has instead. */
  fell(r, mode, way) {
    const wanted = fits(mode, way) ? null : nameOfWay(way);
    if (wanted && wanted !== r.wanted) r.fell = `${this.nameOf(r.talk.model)} has no “${wanted}” in SwarmBox: it works in “${mode.name}”.`;
    r.wanted = wanted;
  }

  /** How full the memory of the agent is, and what it costs so far: T3 draws it beside the message box. */
  meter(r) {
    const { usage } = r.talk;
    const { peer } = r;
    if (!usage || !peer || peer.closed || peer.sid !== r.mem.session) return;
    const now = `${peer.sid} ${JSON.stringify(usage)}`;
    if (r.metered !== now) { r.metered = now; peer.up(peer.sid, { sessionUpdate: 'usage_update', ...usage }); }
  }

  /** A name given on one side is that of the other. Both have `mem.title`; when both changed, that of the box stays. */
  async name(r) {
    const { talk, mem } = r;
    if (r.renaming || mem.out || !talk.rename || !mem.thread || talk.gone || !talk.title) return;
    const ours = talk.title;
    const theirs = (r.theirs || '').trim().slice(0, TITLE);
    const out = ours !== mem.title;
    if (!out && (!theirs || theirs === mem.title)) return;
    r.renaming = true;
    let again = true;
    try {
      if (out) { if (ours !== theirs) r.titled = await this.t3.rename(mem.thread, ours); r.theirs = ours; mem.title = ours; } else { await talk.rename(theirs, r.by || 'person'); mem.title = theirs; }
      this.save();
    } catch (err) {
      if (err.code === 'named_by_a_person') r.theirs = null; else again = false; // the name of a person stays; anything else is tried with the next change
      if (r.unnamed !== err.message) { r.unnamed = err.message; this.log(`${talk.key}: a name was not taken: ${err.message}`); }
    }
    r.renaming = false;
    if (again && !this.stopped) this.name(r);
  }

  /** Its worktree may go with it: who writes in the thread later is in the checkout of the project. */
  leave(mem, ms = this.times.gone) {
    const at = mem.thread && /^\{/.test(mem.place || '') && JSON.parse(mem.place);
    if (!at) return;
    setTimeout(() => {
      if (this.stopped || fs.existsSync(at.folder)) return;
      this.t3.place(mem.thread, null).then(() => { mem.place = 'null'; this.save(); }, (err) => this.log(`a thread whose worktree is gone: ${err.message}`));
    }, ms).unref();
  }

  over(r) {
    clearTimeout(r.opens);
    r.news.emit('news');
    if (r.mem.place === 'elsewhere') r.mem.place = placeOf(r.talk); // closed before T3 was told: the folder is known for when it goes
    this.rooms.delete(r.talk.key);
    this.ended(r.talk.key, Boolean(r.talk.side && r.talk.side.reopen));
  }

  /** Its conversation is closed: T3 archives the thread. `kept`: the pair is remembered, for who writes in it later. */
  ended(key, kept) {
    const mem = this.memory.rooms[key];
    if (kept && mem.thread) Object.assign(mem, { over: Date.now(), open: [], park: false }); else delete this.memory.rooms[key];
    this.save();
    this.leave(mem);
    this.putOff(key, mem);
  }

  async putOff(key, mem) {
    const mine = () => !this.stopped && mem.thread && !mem.out && !this.rooms.has(key);
    for (let n = 0; n < PLACES && mine(); n += 1) {
      try { await this.t3.archive(mem.thread); } catch (err) {
        if (!/already archived|not found|deleted|no such/i.test(err.message)) { if (!n) this.log(`${key}: closed, and not archived yet: ${err.message}`); await sleep(this.times.retry); continue; }
      }
      if (this.rooms.has(key)) return; // open again meanwhile: who opened it brings its thread back
      mem.out = 'archived';
      this.save();
    }
  }

  /** The conversations a side has are these: others were closed while nobody looked. */
  missed(side, keys) {
    for (const [key, mem] of Object.entries(this.memory.rooms)) {
      if (!side.owns(key) || keys.has(key) || this.rooms.has(key)) continue;
      if (!mem.over) this.ended(key, true); else this.putOff(key, mem);
    }
  }

  /** A person writes in a thread whose conversation is over: it is open again, or the thread is told why not and a new one begins. */
  async reopened(peer, sid) {
    const [key, mem] = Object.entries(this.memory.rooms).find(([, m]) => m.over && m.thread === peer.thread) || [];
    let why = '';
    if (key) {
      try { for (const s of this.sides) if (s.reopen && s.owns(key)) return this.roomOf(await s.reopen(key)); } catch (err) {
        if (err.retryable) throw err;
        if (err.code !== 'not_found') why = ` (${err.message})`;
      }
      if (this.memory.rooms[key] === mem) { delete this.memory.rooms[key]; this.save(); }
    }
    peer.say(sid, `_The conversation this thread had is over in SwarmBox and cannot go on${why}. A new agent begins here: it does not know what was said before._`);
    return null;
  }

  next(r) {
    if (r.talk.asleep && r.mem.out) { r.due = false; return null; } // it is told when it is awake
    const all = r.talk.exchanges();
    const x = all.find((e) => e.ready && !r.has(e));
    if (x) return x; // what is new brings the rest with it
    if (r.opening && r.talk.bare && !r.mem.thread) return { words: OPENED, opening: true };
    if (!r.due) return null;
    r.due = false;
    if (r.mem.out) return null; // what is left of an answer brings nothing back
    const cut = all.findLast((e) => r.open.includes(e.id));
    return cut && r.mem.thread ? { ...cut, words: REST, rest: true, person: false } : null;
  }

  // ---- to T3

  async push(r) {
    for (let x = this.next(r); x && !this.stopped && !r.talk.gone; x = this.next(r)) {
      while (r.formOpen && !this.stopped) await r.wait(500); // T3 takes a message as the answer of an open form
      const w = { room: r, x, words: x.words };
      const came = new Promise((ok) => { w.arrived = ok; });
      this.waiting.push(w);
      const drop = () => { const i = this.waiting.indexOf(w); if (i >= 0) this.waiting.splice(i, 1); };
      try {
        if (r.mem.out) await this.unshelve(r);
        const pictures = x.person && x.pictures ? await x.pictures() : [];
        if (r.mem.thread && !await this.t3.send(r.mem.thread, x.words, { person: Boolean(x.person), pictures })) r.mem.thread = null; // T3 has it no more: a new one
        Object.assign(r, { settled: false }); // a message brings a thread back, also one that was settled
        r.mem.settled = false;
        if (!r.mem.thread) await this.begin(r, { ...x, pictures }, came);
        if (!x.rest && !x.opening) r.knows(x);
        this.log(`${r.talk.key}: given to T3`);
      } catch (err) {
        drop();
        if (/is archived/i.test(err.message) && !r.mem.out) { r.mem.out = 'archived'; continue; } // it was before anybody told
        if (x.rest) r.due = true;
        if (this.said !== err.message) { this.said = err.message; this.log(`T3 does not take a message: ${err.message}`); }
        await sleep(this.times.retry);
      }
    }
  }

  // A thread is known only by its words until T3 says its name: one begins at a time
  begin(r, x, came) {
    const mine = this.starts.then(async () => {
      r.mem.thread = await this.t3.start({ folder: r.talk.folder, owner: r.talk.name || '', model: r.talk.model, title: r.talk.title || (x.opening ? this.nameOf(r.talk.model) : ''), words: x.words, person: Boolean(x.person), at: r.talk.place || null, pictures: x.pictures });
      Object.assign(r.mem, { session: null, ways: true, picks: null }); // what is chosen is that of the box, whatever T3 began it with
      r.chosen = null;
      if (r.talk.place) r.mem.place = 'elsewhere'; // it may be born there, which is not said: it is told, also when the worktree goes meanwhile
      this.save();
      let timer;
      await Promise.race([came, new Promise((ok) => { timer = setTimeout(ok, this.times.arrives); })]);
      clearTimeout(timer);
    });
    this.starts = mine.catch(() => {});
    return mine;
  }

  // ---- from T3 (acp.mjs)

  models() { return this.sides.flatMap((s) => s.models()); }
  nameOf(model) { return (this.models().find((m) => m.id === model) || { name: model }).name; }

  // T3 takes this list as that of the whole provider, from whatever thread it came: it is always whole
  options(peer, sid, chosen) {
    const r = this.roomIn(peer.thread);
    const all = this.models();
    const pick = chosen && picked(chosen.configId, chosen.value);
    if (pick) {
      const [k, value] = pick;
      peer.picks = { ...peer.picks, [k]: value };
      if (r && value) { r.chosen = { ...picksOf(r.chosen || r.mem.picks), model: r.talk.model, [k]: value }; this.keep(r); }
    }
    if (chosen && chosen.configId === 'model' && all.some((m) => m.id === chosen.value)) {
      if (peer.model !== chosen.value) peer.picks = {};
      peer.model = chosen.value;
      if (r) r.other = chosen.value === r.talk.model ? null : chosen.value;
    }
    const now = (r && r.talk.model) || peer.model || (all[0] || {}).id;
    return { configOptions: all.length ? [{ configId: 'model', name: 'Agent', category: 'model', type: 'select', currentValue: now, options: all.map((m) => ({ value: m.id, name: m.name })) }, ...pickOptions(all.find((m) => m.id === now) || {})] : [] };
  }

  opened(peer, sid, fresh) { for (const s of this.sides) if (s.again) s.again(); this.peers.add(peer); peer.sid = sid; peer.fresh = fresh ? sid : null; setImmediate(() => this.tellCommands([peer])); }

  /** What can be written after a /, of the box and of every agent: T3 has one list for all of them. What only some have says whose it is. */
  tellCommands(peers = this.peers) {
    const agents = this.models().length;
    const all = new Map();
    for (const s of this.sides) for (const c of s.commands ? s.commands() : []) if (!OWN.has(c.name)) all.set(c.name, [...(all.get(c.name) || []), c]);
    const ours = this.sides.flatMap((s) => (s.own ? s.own() : [])).map((c) => ({ name: all.has(c.name) ? `box-${c.name}` : c.name, description: `SwarmBox: ${c.about}` }));
    if (!all.size && !ours.length) return;
    const availableCommands = [...ours, ...[...all].map(([name, of]) => ({ name, description: [of.length < agents && of.map((c) => this.nameOf(c.agent)).join(', '), of[0].about].filter(Boolean).join(': ') }))];
    for (const p of peers) p.up(p.sid, { sessionUpdate: 'available_commands_update', availableCommands });
  }

  /** The agents are others now: T3 hears it from any thread. False when it has none open. */
  tellModels() {
    for (const p of this.peers) p.up(p.sid, { sessionUpdate: 'config_option_update', ...this.options(p, p.sid) });
    return this.peers.size > 0;
  }

  left(peer) { this.peers.delete(peer); for (const r of this.rooms.values()) if (r.peer === peer) { r.peer = null; r.formOpen = 0; r.forms.clear(); r.news.emit('news'); if (r.open.length) this.later(r); } }

  prompt(peer, sid, blocks) {
    const mark = peer.begin(sid);
    if (!peer.thread) { // T3 itself asks
      const text = written(blocks.filter((b) => b.type === 'text').map((b) => b.text).join('\n'));
      if (text) peer.say(sid, text);
      peer.end(sid, text ? 'end_turn' : 'refusal');
      return;
    }
    const r = this.roomIn(peer.thread);
    this.turn(peer, sid, mark, said(blocks), said(blocks, r ? 'before' : 'another'), images(blocks)).catch((err) => {
      this.log(`a turn of T3: ${err.code || err.stack}`);
      if (!peer.during(sid, mark)) return;
      peer.say(sid, `_SwarmBox did not take it: ${err.message}_`);
      peer.end(sid, 'refusal');
    }).finally(() => { const room = this.roomIn(peer.thread); if (room && !this.stopped) { this.shelve(room); this.place(room); this.name(room); this.keep(room); } });
  }

  /** `whole`: the words, with what was said before them when the conversation does not know it. */
  async turn(peer, sid, mark, words, whole, pictures) {
    let r = this.roomIn(peer.thread);
    const i = this.waiting.findIndex((w) => flat(w.words) === flat(words) && (r ? w.room === r : !w.room.mem.thread));
    let target = null;
    let name = null;
    let title = null;
    let opening = false;
    const ours = i < 0 && !pictures.length && this.ours(words, r ? r.talk.model : peer.model || (this.models()[0] || {}).id);
    const blank = (ours || this.memory.blank.includes(peer.thread)) && !Object.values(this.memory.rooms).some((m) => m.over && m.thread === peer.thread); // only the box was spoken to
    if (i < 0 && !r && peer.thread && peer.fresh !== sid && !blank) r = await this.reopened(peer, sid);
    if (ours) { await this.command(peer, sid, mark, r, ours); return; }
    if (i >= 0) {
      const [w] = this.waiting.splice(i, 1);
      r = w.room;
      target = w.x.id;
      opening = w.x.opening;
      w.arrived();
    } else if (r && GOES_ON.test(words) && this.last(r)) target = this.last(r).id;
    else if (!r) {
      const model = peer.model || (this.models()[0] || {}).id;
      const side = this.sides.find((s) => s.models().some((m) => m.id === model));
      if (!side) throw new Error('no agent of the box is ready');
      const folder = this.t3.folderOf(peer.cwd.get(sid));
      const made = folder && await this.t3.made(folder);
      if (made && made.newer) {
        const base = await this.base(peer, sid, mark, made);
        if (!base) { if (peer.during(sid, mark)) { peer.say(sid, '_Not sent._'); peer.end(sid); } return; }
        if (base !== made.base) Object.assign(made, { base, onto: base });
        delete made.newer;
        delete made.by;
      }
      const picks = picksOf(peer.picks);
      const mode = await this.modeIn(peer, model);
      if (mode) picks.mode = mode.id;
      const o = await side.open({ model, picks, folder, made, text: whole, images: pictures, free: (key) => this.talkFree(key), crowd: (agents) => this.crowd(peer, sid, mark, agents) });
      if (!o) { if (peer.during(sid, mark)) { peer.say(sid, '_Not sent._'); peer.end(sid); } return; }
      r = this.roomOf(o.talk);
      r.seen = true;
      r.mem.at = r.mem.at || Math.max(0, ...o.talk.exchanges().map((x) => x.at)); // what it had before T3 came
      name = o.name;
      if (whole !== words) title = flat(words).slice(0, TITLE);
      Object.assign(r.mem, { picks, ways: true });
      if (mode) this.fell(r, mode, this.ways.get(peer.thread));
      if (peer.thread) r.mem.thread = peer.thread;
      if (made && made.onto) await this.t3.based(folder, made.base);
      if (o.talk.folder === folder) r.mem.place = placeOf(o.talk); // T3 has it there already
    } else if (r.other) { // sent before the choice was put back: nobody gets what was meant for another
      const [mine, other] = [r.talk.model, r.other].map((m) => this.nameOf(m));
      Object.assign(r, { chosen: { model: r.other }, other: null });
      peer.say(sid, `_Not sent: this conversation is with ${mine}. To talk to ${other}, begin a new thread. To go on with ${mine}, send it again._`);
      peer.end(sid);
      return;
    } else {
      if (r.talk.asleep) await r.talk.wake();
      const again = Boolean(peer.fresh === sid && r.mem.session); // the same thread, another session: T3's own /clear, or the person went back to an earlier message and what was before it stays
      if (again && !r.talk.afresh) await r.talk.clear();
      await r.stopping;
      this.keep(r);
      while (r.keeping) await r.keeping; // what was chosen with this message is for it
      for (const end = Date.now() + this.times.busy; !name;) {
        if (r.talk.asleep) await r.talk.wake();
        if (r.talk.away && !await this.back(peer, sid, mark, r)) return;
        try { name = again && r.talk.afresh ? await this.afresh(r, whole, pictures) : await r.talk.say(again ? whole : words, pictures); } catch (err) {
          if (err.code !== 'busy' || Date.now() > end) throw err;
          await r.wait(300); // it is on its way to a terminal or back
        }
      }
    }
    if (title && r.talk.rename) await r.talk.rename(title, 'program').catch((err) => this.log(`${r.talk.key}: its name: ${err.message}`)); // not after all that was said before
    peer.fresh = null;
    r.other = null;
    r.mem.session = sid;
    r.peer = peer;
    this.save();
    if (opening) {
      peer.say(sid, r.talk.away ? `_${this.nameOf(r.talk.model)} is open in a terminal of SwarmBox. Write here to bring it to the Chat: you are asked first._` : '_Nothing was said in it yet. Write here to begin._');
      peer.end(sid);
      return;
    }
    if (r.before) { peer.say(sid, `_What was said before (${r.before}) is in SwarmBox._`); r.before = 0; }
    if (r.talk.note) { peer.say(sid, `_${r.talk.note}_`); r.talk.note = null; }
    if (r.fell) { peer.say(sid, `_${r.fell}_`); r.fell = null; }
    clearTimeout(r.steered);
    clearTimeout(r.rest);
    r.turn = { sid, target, name };
    this.meter(r);
    await this.show(peer, sid, mark, r, target, name);
  }

  /** The thread goes on with another conversation, which begins with these words. The one it had is closed. */
  async afresh(r, text, images) {
    const old = r.talk;
    const { talk, name } = await old.afresh(text, images);
    clearTimeout((this.rooms.get(talk.key) || {}).opens);
    this.replaced.add(old.key);
    this.rooms.delete(old.key);
    delete this.memory.rooms[old.key];
    r.sent.clear();
    Object.assign(r, { talk, before: 0, seen: true });
    Object.assign(r.mem, { known: [], at: 0, open: [] });
    this.rooms.set(talk.key, r);
    this.memory.rooms[talk.key] = r.mem;
    this.save();
    old.close().catch((err) => this.log(`${old.key}: its thread went on with another, and it is not closed: ${err.message}`)).finally(() => this.replaced.delete(old.key));
    return name;
  }

  /** The mode a new conversation begins in, as its thread has it in T3; undefined for that of the box, which is what T3 begins with. */
  async modeIn(peer, model) {
    const { modes = [] } = this.models().find((m) => m.id === model) || {};
    if (!modes.length || !peer.thread) return undefined;
    for (const end = Date.now() + this.times.told; !this.ways.has(peer.thread) && Date.now() < end;) await new Promise((ok) => { const over = () => { clearTimeout(timer); this.news.off('way', over); ok(); }; const timer = setTimeout(over, 100); this.news.once('way', over); });
    if (!this.ways.has(peer.thread)) { this.log('T3 does not say what a new thread may do: it asks'); this.ways.set(peer.thread, wayOf({ role: 'ask' })); }
    const way = this.ways.get(peer.thread);
    return way.access === FREE && !way.plan ? undefined : modeFor(modes, way);
  }

  /** A command of the box in these words: one that the agent has too is the agent's. */
  ours(words, agent) {
    const c = commandIn(words);
    const side = c && this.sides.find((s) => s.run);
    return side && (c.own || !side.commands().some((x) => x.agent === agent && x.name === c.name)) ? { ...c, side } : null;
  }

  /** The box does it, and no agent hears of it unless it is the one that works: then its turn is this one. */
  async command(peer, sid, mark, r, { side, ...command }) {
    if (r) clearTimeout(r.steered); else if (peer.thread && !this.memory.blank.includes(peer.thread)) { this.memory.blank = [...this.memory.blank, peer.thread].slice(-KNOWN); this.save(); }
    const o = await side.run(command, r && r.talk);
    const over = (text) => { if (peer.during(sid, mark)) { peer.say(sid, text); peer.end(sid); } if (r && r.open.length) this.later(r); };
    if (o.say) { over(o.say); return; }
    if (r.talk.away) { over('Its agent is open in a terminal of SwarmBox: ask it there, or write here to bring it back first.'); return; }
    let name;
    try { if (r.talk.asleep) await r.talk.wake(); name = await r.talk.askedBy(o.asks); } catch (err) { over(`SwarmBox did not do it: ${err.message}`); return; }
    if (!name) { over('The agent did not take it.'); return; }
    r.peer = peer;
    clearTimeout(r.rest);
    r.turn = { sid, target: null, name };
    await this.show(peer, sid, mark, r, null, name, o.after);
  }

  /** The person chooses one of `options` ({ words: what it gives }); null when they gave up. */
  async choose(peer, sid, mark, title, options) {
    peer.state(sid, 'requires_action');
    const [form] = formsOf({ kind: 'question', title, options: Object.keys(options) });
    const a = await peer.ask('elicitation/create', { sessionId: sid, ...form.params });
    if (!peer.during(sid, mark)) return null;
    peer.state(sid, 'running');
    return a.action === 'accept' ? options[(a.content || {}).choice] || null : null;
  }

  // Others work in the folder a new conversation is for: the person says whether it gets a worktree
  crowd(peer, sid, mark, agents) {
    const who = [...new Set(agents.map((a) => this.nameOf(a.agent)))].join(', ');
    return this.choose(peer, sid, mark, `${who} works in this folder already. Where does the new agent work?`, { 'Its own worktree': 'own', 'The same folder': 'same' });
  }

  // T3 offers the main branch of a repository first, and the work may be on another
  base(peer, sid, mark, { base, newer, by }) {
    return this.choose(peer, sid, mark, `This worktree begins at ${base}, and the repository is on ${newer}, with ${by} commit${by === 1 ? '' : 's'} that ${base} does not have. Where does the agent begin?`, { [`At ${newer}`]: newer, [`At ${base}`]: base });
  }

  last(r) { return r.talk.exchanges().filter((x) => r.has(x)).at(-1); }

  // It is open as a terminal: the person is asked before it comes back
  async back(peer, sid, mark, r) {
    peer.state(sid, 'requires_action');
    const [form] = formsOf({ kind: 'question', title: 'This conversation is open in a terminal of SwarmBox. To go on here it has to leave it.', options: ['Bring it here', 'Leave it there'] });
    const a = await peer.ask('elicitation/create', { sessionId: sid, ...form.params });
    if (!peer.during(sid, mark)) return false;
    peer.state(sid, 'running');
    if (a.action === 'accept' && (a.content || {}).choice === 'Bring it here') {
      await r.talk.back();
      if (!r.seen) { r.seen = true; r.mem.at = Date.now(); } // what was said in the terminal stays in the box
      return true;
    }
    peer.say(sid, '_Not sent: it stays in the terminal._');
    peer.end(sid);
    return false;
  }

  /** The conversation as it grows, until what T3 asked for is over: the exchange `target`, or the one the message `name` becomes. `after()`: what is said
   * then, before the turn of T3 ends. */
  async show(peer, sid, mark, r, target, name, after = async () => '') {
    const { talk } = r;
    let id = target;
    if (id && !r.open.includes(id)) r.open = [...r.open, id];
    if (talk.watch) talk.watch(1);
    try {
      for (;;) {
        if (!peer.during(sid, mark)) return;
        if (talk.gone) { peer.say(sid, '_It was closed in SwarmBox._'); break; }
        const all = talk.exchanges();
        if (!id) {
          const x = talk.named(name);
          if (x) { id = x.id; r.turn.target = id; r.open = [...r.open, id]; r.mem.known = [...r.mem.known, id].slice(-KNOWN); this.save(); } else if (x === undefined) break; // it answered nothing, as a command does
        }
        let left = false;
        for (const o of [...r.open]) {
          const x = all.find((e) => e.id === o);
          if (x) this.give(peer, sid, mark, r, x);
          if (x) left ||= !x.over; else if (o !== id) { r.open = r.open.filter((i) => i !== o); r.sent.delete(o); } // the end of an answer may come after the message that followed it
        }
        this.asks(peer, sid, mark, r);
        const x = id && all.find((e) => e.id === id);
        if (id && !x) break; // the conversation was cleared
        if (x && x.over && !left) { r.open = []; r.sent.clear(); await this.closed(r); if (peer.during(sid, mark)) { this.leftRunning(peer, sid, r); const last = await after(); if (!peer.during(sid, mark)) return; if (last) peer.say(sid, last); peer.end(sid, x.stop); } return; }
        await r.wait(1000);
        await sleep(this.times.together);
      }
      r.open = [];
      peer.end(sid);
    } finally { if (talk.watch) talk.watch(-1); }
  }

  /** What the agent left in the background is said once, at the end of the turn. */
  leftRunning(peer, sid, r) {
    const now = (r.talk.tasks || []).join(', ');
    if (now && now !== r.tasks) peer.say(sid, `_Still running in the background: ${now}._`);
    r.tasks = now;
  }

  give(peer, sid, mark, r, x) {
    if (!r.sent.has(x.id)) r.sent.set(x.id, new Map());
    const sent = r.sent.get(x.id);
    for (const { key, update: now } of x.updates()) {
      // another bridge began this answer, and how much of it T3 has is not known: it is given whole, as something new
      const update = !r.again.has(x.id) ? now : now.toolCallId ? { ...now, toolCallId: `${now.toolCallId}-again` } : now.messageId ? { ...now, messageId: `${now.messageId}-again` } : now;
      const had = sent.get(key) || { turn: mark, before: '', text: '' };
      const whole = JSON.stringify(update);
      if (had.whole === whole) continue;
      const told = update.sessionUpdate.startsWith('agent_') ? update.content[0].text : null;
      if (had.turn !== mark) Object.assign(had, { turn: mark, before: had.text, n: (had.n || 0) + 1 }); // begun in a turn of T3 that is over: here goes what is left of it
      sent.set(key, Object.assign(had, { whole, text: told }));
      if (told === null || !had.before || !told.startsWith(had.before)) { peer.up(sid, update); continue; }
      const rest = told.slice(had.before.length);
      if (rest.trim()) peer.up(sid, { ...update, messageId: `${update.messageId}-${had.n}`, content: [{ type: 'text', text: rest }] });
    }
  }

  // ---- what waits for a person

  asks(peer, sid, mark, r) {
    const now = r.talk.asks();
    for (const a of now) if (!r.forms.has(a.id)) { const f = { ask: a, answered: false }; r.forms.set(a.id, f); this.form(peer, sid, mark, r, f).catch((err) => this.log(`a form: ${err.message}`)); }
    for (const [id, f] of r.forms) if (!now.some((a) => a.id === id)) { r.forms.delete(id); this.elsewhere(r, f); }
  }

  async form(peer, sid, mark, r, f) {
    const given = {};
    let ok = true;
    for (const { id, params } of formsOf(f.ask)) {
      if (f.answered) return;
      peer.state(sid, 'requires_action');
      r.formOpen += 1;
      f.shown = true;
      const a = await peer.ask('elicitation/create', { sessionId: sid, ...params });
      f.shown = false;
      r.formOpen = Math.max(0, r.formOpen - 1);
      r.news.emit('news');
      if (f.answered || !peer.during(sid, mark)) return;
      ok = a.action === 'accept' && (a.content || {})[id] !== undefined;
      if (!ok) break;
      given[id] = chosen(params.requestedSchema.properties[id], a.content[id]);
    }
    f.answered = true;
    peer.state(sid, 'running');
    try { await r.talk.answer(f.ask, ok ? given : null); } catch (err) {
      if (!peer.during(sid, mark)) return;
      peer.say(sid, err.code === 'already_answered' ? '_It was answered already._' : `_The answer was not taken: ${err.message}_`);
      if (err.code !== 'already_answered') r.forms.delete(f.ask.id); // it still waits: ask again
    }
  }

  // Answered from another client. ACP cannot take a form back, so T3's own command answers it.
  elsewhere(r, f) {
    if (f.answered) return;
    f.answered = true;
    if (!f.shown || !r.mem.thread) return;
    r.closing = this.t3.send(r.mem.thread, 'Answered in SwarmBox').catch((err) => this.log(`a form answered elsewhere: ${err.message}`)).then(() => { if (r.peer && r.turn) r.peer.state(r.turn.sid, 'running'); });
  }

  closed(r) { for (const [id, f] of r.forms) { r.forms.delete(id); this.elsewhere(r, f); } return r.closing; }

  // ---- stop and steer

  stop(peer, sid) {
    const r = this.roomIn(peer.thread);
    peer.live.delete(sid);
    if (!r) return;
    r.forms.clear();
    if (r.mem.out) return; // archived, not stopped: the agent ends its turn (`shelve`), and T3 gets the rest of the answer when the thread is back
    r.open = []; // what is left of it is shown to nobody
    r.sent.clear();
    const x = r.turn && r.talk.exchanges().find((e) => e.id === r.turn.target) || this.last(r);
    r.stopping = r.talk.stop(x).catch((err) => this.log(`stop: ${err.message}`));
  }

  // The turn is over for T3 only: what is left of it goes on in the next one, whose message comes now
  steer(peer, sid) {
    const r = this.roomIn(peer.thread);
    if (!peer.live.has(sid)) return;
    peer.end(sid, 'cancelled');
    if (!r) return;
    for (const f of r.forms.values()) f.answered = true;
    r.forms.clear();
    r.formOpen = 0;
    r.steered = setTimeout(() => { if (!peer.closed) this.stop(peer, sid); }, this.times.steer);
    r.steered.unref();
  }

  close() { this.stopped = true; clearInterval(this.looks); for (const r of this.rooms.values()) r.news.emit('news'); }
}
