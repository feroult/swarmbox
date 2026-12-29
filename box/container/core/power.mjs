// May the box sleep, and when must it run again (docs/power.md; contracts/power-v1 for the machine that runs it, the group `power` of box-v1 for everybody
// else). What keeps it awake is known here or said here; nobody else decides. Times are ms, by the clock of the wall: another clock stands still in a sleep.
import path from 'node:path';
import { readJson, writeJson } from '../api/files.mjs';
import { newId } from '../api/ids.mjs';
import { Refusal, badRequest } from '../api/refusal.mjs';
import { time } from '../api/words.mjs';
import { SOON_MS, heardOf, phaseOf, waitsOfAgent } from './waits.mjs';

const MINUTE = 60000;
const DAY = 86400000;
const VERSION = '1.2';           // of power-v1
const KINDS = ['agent', 'human', 'job', 'wait', 'hold'];
const LOOK_MS = 5000;            // how often the box looks at its clocks, and whether a time has come
const SLEPT_MS = 5000;           // one clock ahead of the other by more than this: it slept
const LEAP_MS = MINUTE;          // and the wall ahead of what a look takes: the machine was frozen in a way its clocks do not show
const LATE_MS = 60 * MINUTE;     // a message that could not be said for this long after its time is dropped
const KEEP = 200;                // the last answers the machine got
const RECHECK_S = 60;
const HERE_MS = 5 * MINUTE;      // after this without a hand on it, a screen left on is not a person
const TOLERANCE_S = 60;
const CPU_MS = [5000, 15 * MINUTE]; // a mark of the processor younger or older than this says nothing
const MODES = {
  conservative: { grace: 10, human: 30, foreground: 60, traffic: 30, awake: Infinity },
  balanced: { grace: 2, human: 10, foreground: 30, traffic: 10, awake: 30 },
  aggressive: { grace: 1, human: 5, foreground: 10, traffic: 5, awake: 0 },
};
const NAME = /^[A-Za-z0-9_.:-]{1,64}$/;
const stamp = (t) => `${new Date(t).toISOString().slice(0, 19)}Z`;
const words = (v, max) => String(v ?? '').replace(/[\p{C}\s]+/gu, ' ').trim().slice(0, max);

export class Power {
  /**
   * `machine`: machine.mjs. `agents()`: [{ session, tab, title, state, stuck, tasks }]; `known()`: false while the terminals or the chats cannot be seen;
   * `works()`: what the box itself does now; `say(session, text, request)`; `told(event)`.
   */
  constructor({ env, dir, run = '', machine, agents, known, works, say, told, changed = () => {}, now = Date.now, log = () => {}, lookMs = LOOK_MS, wait = (ms) => new Promise((ok) => { setTimeout(ok, ms); }) }) {
    Object.assign(this, { env, run, machine, agents, known, works, say, told, changed, now, log, lookMs, wait, file: path.join(dir, 'power.json'), here: new Map(), saying: new Set(), held: new Map(), queue: Promise.resolve() });
    const was = readJson(this.file) || {};
    const same = was.run === run; // else the box itself started again: what an agent waited on is gone with its program
    this.asked = new Map((was.asked || []).filter((a) => same || a.kind !== 'wait').map((a) => [a.id, a]));
    this.heard = (same && was.heard) || {};     // session -> { own: the agent's name of it, pid, born, monitors, crons }
    this.guessed = (same && was.guessed) || {}; // session -> since when it says that it waits on tasks of its own
    this.lastSleep = was.last_sleep || null;
    this.answers = was.answers || [];
    Object.assign(this, { quiet: null, cpu: null, usedAt: null, visitedAt: null, suspending: null, slept: machine.slept(), looked: now() });
  }

  save() { writeJson(this.file, { run: this.run, asked: [...this.asked.values()], heard: this.heard, guessed: this.guessed, last_sleep: this.lastSleep, answers: this.answers }); }

  // ---- the limits

  limits(mode = 'balanced', minSleepS = null) {
    const m = MODES[mode];
    if (!m) throw badRequest('mode is conservative, balanced or aggressive');
    if (minSleepS !== null && !(minSleepS >= 60 && minSleepS <= 86400)) throw badRequest('min_sleep_s is from 60 to 86400');
    const of = (name, ms, least = 0) => { const v = Number(this.env[`SWARMBOX_POWER_${name}_S`] || NaN); return Number.isFinite(v) && v * 1000 >= least ? v * 1000 : ms; };
    const cores = Number(this.env.SWARMBOX_POWER_CPU_BUSY || NaN);
    return {
      graceMs: of('GRACE', m.grace * MINUTE), humanMs: of('HUMAN_IDLE', m.human * MINUTE), foregroundMs: of('FOREGROUND_IDLE', m.foreground * MINUTE),
      trafficMs: of('TRAFFIC_IDLE', m.traffic * MINUTE), cores: cores >= 0 ? cores : 0.25, explain: this.env.SWARMBOX_POWER_EXPLAIN === '1',
      waitAwakeMs: of('WAIT_AWAKE', m.awake * MINUTE), waitWakeMs: of('WAIT_WAKE', minSleepS ? minSleepS * 1000 : 15 * MINUTE, MINUTE), waitWindowMs: of('WAIT_WINDOW', 2 * MINUTE), waitMaxMs: of('WAIT_MAX', 360 * MINUTE),
    };
  }

  // ---- what is asked

  /** `for_s` as ms. */
  static span(v, most, name = 'for_s') {
    if (!(Number.isFinite(v) && v >= 1 && v * 1000 <= most)) throw badRequest(`${name} is a number of seconds, from 1 to ${most / 1000}`);
    return v * 1000;
  }

  put(kind, name, given, request) {
    if (name && !NAME.test(name)) throw badRequest('a name has letters, digits, and _ . : -');
    const id = name || `${kind}_${newId('x').slice(-8).toLowerCase()}`;
    const by = request.author.client;
    const a = { id, kind, by, made: this.now(), ...given };
    this.asked.set(id, a);
    this.save();
    return this.view(a);
  }

  hold(name, { for_s: s, why = '' }, request) { return this.put('hold', name, { why: words(why, 120), until: this.now() + Power.span(s, 7 * DAY) }, request); }

  who(session) {
    const a = this.agents().find((x) => x.session === session || (x.tab && x.tab === session));
    if (!a) throw new Refusal('no_agent_here', 'no agent of the box has this session', 404);
    return a.session;
  }

  wake(name, { at = null, in_s: s = null, session = null, text = null }, request) {
    if ((at === null) === (s === null)) throw badRequest('give at or in_s');
    if ((session === null) !== (text === null)) throw badRequest('a session and its text go together');
    const t = at === null ? this.now() + Power.span(s, 30 * DAY, 'in_s') : Date.parse(at);
    if (!(t > this.now() - LATE_MS && t <= this.now() + 30 * DAY)) throw badRequest('at is a time within 30 days');
    if (text !== null && (!words(text, 1) || String(text).length > 2000)) throw badRequest('text is what to say, at most 2000 characters');
    return this.put('wake', name, { at: t, ...(session === null ? {} : { session: this.who(session), text: words(text, 2000), request: { id: newId('req'), author: request.author } }) }, request);
  }

  waitOn(name, { for_s: s = 7200, every_s: every = null, pid = null, session = null, why = '' }, request) {
    if (!words(why, 1)) throw badRequest('why says what is waited on');
    const born = pid === null ? null : this.machine.born(pid);
    if (pid !== null && !(Number.isInteger(pid) && born)) throw badRequest('pid is no process of the box');
    const who = this.agents().find((a) => session && (a.session === session || a.tab === session)); // a shell without an agent may wait too
    return this.put('wait', name, {
      why: words(why, 120), until: this.now() + Power.span(s, 7 * DAY), every: every === null ? null : Power.span(every, DAY, 'every_s'), pid, born, ...(who ? { session: who.session } : {}),
    }, request);
  }

  release(name) {
    if (name && !this.asked.has(name)) throw new Refusal('not_found', 'nothing asked has this name', 404);
    const gone = name ? [name] : [...this.asked.keys()];
    for (const id of gone) { this.asked.delete(id); this.held.delete(id); }
    this.save();
    return { released: gone };
  }

  /** What the hooks of an agent say (waits.mjs, heardOf). `own`: the agent's own name of its conversation; another one in the same place takes its place. */
  hears(session, { own = '', end = false, pid = null, ...e }) {
    const id = this.who(session);
    if (end) { if (this.heard[id] && this.heard[id].own === own) delete this.heard[id]; } else {
      const was = this.heard[id] && this.heard[id].own === own ? this.heard[id] : { own, pid, born: pid && this.machine.born(pid), monitors: {}, crons: {} };
      this.heard[id] = { ...was, ...heardOf(was, e, this.now()) };
    }
    this.save();
    return null;
  }

  // ---- a person who is there

  /** `m`: { state, what, quiet } (box-v1, `here`) of the client on this socket; null: it is gone. */
  presence(client, m) {
    if (!m) { this.here.delete(client); return; }
    const there = m.state === 'foreground';
    if (m.what === 'preview') { if (there && !m.quiet) this.visitedAt = this.now(); return; }
    this.here.set(client, there);
    if (there && !m.quiet) this.usedAt = this.now();
  }

  // ---- the clocks

  /** It slept, or was frozen: what it knew of its own quiet is of before, and who has a deadline must know. */
  notice() {
    const now = this.now();
    const slept = this.machine.slept();
    const by = slept !== null && this.slept !== null && slept - this.slept > SLEPT_MS;
    const from = this.looked;
    const leapt = this.timer && now - from > this.lookMs + LEAP_MS;
    this.slept = slept;
    this.looked = now;
    if (by || leapt) this.resumed(from);
    return by || leapt;
  }

  resumed(from = null) {
    Object.assign(this, { quiet: null, cpu: null, suspending: null });
    if (from === null) return;
    this.lastSleep = { from, to: this.now() };
    this.save();
    this.told({ type: 'box.resumed', request_id: null, data: { slept_from: time(from) } });
    this.changed();
  }

  // ---- what keeps it awake

  prune() {
    const now = this.now();
    const people = new Set(this.agents().map((a) => a.session));
    const sure = this.known();
    const gone = [];
    for (const a of this.asked.values()) {
      const over = a.kind === 'wake' ? now - a.at > (a.text ? LATE_MS : 3 * MINUTE) : a.until <= now || (a.pid && this.machine.born(a.pid) !== a.born);
      if (over || (sure && a.session && !people.has(a.session))) gone.push(a);
    }
    for (const a of gone) { this.asked.delete(a.id); this.held.delete(a.id); if (a.text) this.log(`the message ${a.id} was not said: ${people.has(a.session) ? 'its session was never free' : 'its session is over'}`); }
    let less = gone.length > 0;
    for (const [id, h] of Object.entries(this.heard)) if ((sure && !people.has(id)) || (h.pid && this.machine.born(h.pid) !== h.born)) { delete this.heard[id]; less = true; }
    if (less) { this.save(); this.changed(); }
  }

  waits() {
    const now = this.now();
    const out = [];
    for (const a of this.asked.values()) {
      if (a.kind === 'wait') out.push({ id: a.id, source: 'asked', session: a.session || null, what: `${a.by}: ${a.why}`, began: a.made, end: a.until, every: a.every });
      if (a.kind === 'wake' && !a.text) out.push({ id: a.id, source: 'asked', session: null, what: `${a.by}: something at a time`, at: a.at });
    }
    const agents = this.agents();
    const titled = new Map(agents.map((a) => [a.session, a.title]));
    for (const [session, h] of Object.entries(this.heard)) for (const w of waitsOfAgent(h, now)) out.push({ ...w, session, what: `${titled.get(session) || 'an agent'} ${w.what}` });
    const seen = {};
    for (const a of agents) {
      if (!a.tasks || a.state === 'working') continue;
      seen[a.session] = this.guessed[a.session] || now;
      out.push({ source: 'guessed', session: a.session, what: `${a.title} waits on ${a.tasks} task${a.tasks === 1 ? '' : 's'} of its own`, began: seen[a.session], end: Infinity, every: null });
    }
    if (this.known() && JSON.stringify(seen) !== JSON.stringify(this.guessed)) { this.guessed = seen; this.save(); }
    return out;
  }

  /** The cores used since the last look, or in one second when that one says nothing. */
  async cores() {
    let mark = this.cpu;
    let used = this.machine.used();
    if (used === null) return 0;
    const age = mark && this.now() - mark.at;
    if (!mark || age < CPU_MS[0] || age > CPU_MS[1] || used < mark.used) {
      mark = { at: this.now(), used };
      await this.wait(1000);
      used = this.machine.used();
    }
    this.cpu = { at: this.now(), used };
    return Math.max(0, (used - mark.used) / Math.max(1, this.now() - mark.at));
  }

  /** Everything the box knows, one at a time: the marks of the quiet and of the processor are read and written together. */
  look(mode, minSleepS) {
    const p = this.queue.then(() => this.judge(this.limits(mode, minSleepS)));
    this.queue = p.catch(() => {});
    return p;
  }

  async judge(limits) {
    this.notice();
    const cores = await this.cores();
    this.prune();
    const now = this.now();
    const awake = [];
    const block = (kind, what, until = null, session = null) => awake.push({ kind, what, session_id: session, until: until === null || until === Infinity ? null : time(until) });
    const next = [];
    if (!this.known()) block('agent', 'the agents cannot be seen');
    for (const a of this.agents()) if (a.state === 'working' && !a.stuck) block('agent', `${a.title} works`, null, a.session);
    const typed = this.machine.typed();
    const recent = (at, ms, what) => { if (at !== null && now - at < ms) block('human', what, at + ms); };
    recent(typed, limits.humanMs, 'somebody typed in a terminal');
    if ([...this.here.values()].includes(true)) recent(this.usedAt, limits.foregroundMs, 'somebody has the box before them');
    const here = ([...this.here.values()].includes(true) && this.usedAt !== null && now - this.usedAt < HERE_MS) || (typed !== null && now - typed < HERE_MS);
    recent(this.visitedAt, limits.trafficMs, 'somebody visited a preview');
    for (const w of this.works()) block('job', w);
    if (cores > limits.cores) block('job', `the box uses ${cores.toFixed(2)} cores`);
    for (const a of this.asked.values()) {
      if (a.kind === 'hold') block('hold', `${a.by}: ${a.why || 'asked for it'}`, a.until);
      if (a.kind === 'wake' && a.text) {
        const what = `${a.by}: a message to an agent`;
        if (a.at > now) next.push({ at: a.at, what });
        if (a.at - now <= SOON_MS) block('hold', what, null, a.session);
      }
    }
    let guess = false;
    for (const w of this.waits()) {
      const { keeps, next: at } = phaseOf(w, now, limits);
      if (keeps !== null) block('wait', w.what, keeps, w.session);
      if (at !== null) next.push({ at, what: w.what });
      guess ||= w.source === 'guessed' && now < w.began + limits.waitMaxMs;
    }
    if (awake.length) this.quiet = null; else if (this.quiet === null || this.quiet > now) this.quiet = now;
    const left = this.quiet === null ? null : limits.graceMs - (now - this.quiet);
    return {
      now, awake, here, limits, guess, quiet: this.quiet, may: left !== null && left <= 0, recheckS: left === null || left <= 0 ? RECHECK_S : Math.min(RECHECK_S, Math.max(1, Math.ceil(left / 1000))),
      next: next.sort((a, b) => a.at - b.at)[0] || null,
    };
  }

  // ---- the answers

  view(a) {
    const wait = a.kind === 'wait' ? phaseOf({ source: 'asked', began: a.made, end: a.until, every: a.every }, this.now(), this.limits()).next : null;
    const at = a.kind === 'wake' ? a.at : wait;
    return { id: a.id, kind: a.kind, what: `${a.by}: ${a.why || (a.text ? 'a message to an agent' : 'something at a time')}`, session_id: a.session || null, at: at === null ? null : time(at), until: a.until ? time(a.until) : null, text: a.text || null };
  }

  /** For a person: everything. */
  async state() {
    const e = await this.look();
    return {
      may_sleep: e.may, here: e.here, quiet_since: e.quiet === null ? null : time(e.quiet), awake: e.awake, asked: [...this.asked.values()].map((a) => this.view(a)),
      next_wake: e.next && { at: time(e.next.at), what: e.next.what }, last_sleep: this.lastSleep && { from: time(this.lastSleep.from), to: time(this.lastSleep.to) },
    };
  }

  /** For the machine that runs the box: the least it needs (power-v1), kept as it was sent. */
  async host(call, mode, minSleepS) {
    const e = await this.look(mode, minSleepS);
    const wake = { next_wake_at: e.next && stamp(Math.floor(e.next.at / MINUTE) * MINUTE), wake_tolerance_s: TOLERANCE_S };
    const kinds = e.limits.explain ? { blockers: KINDS.filter((k) => e.awake.some((a) => a.kind === k)), risk: e.guess ? 'wait' : 'none' } : {};
    if (call === 'state') return this.sent(call, { power_version: VERSION, now: stamp(e.now), suspendable: e.may, recheck_after_s: e.recheckS, ...wake, ...kinds });
    if (e.may) { this.suspending = e.now; this.save(); await this.machine.sync(); }
    return this.sent(call, { power_version: VERSION, verdict: e.may ? 'go' : 'veto', retry_after_s: e.may ? null : e.recheckS, ...wake, ...kinds });
  }

  /** `abort`: it does not sleep after all. `resumed`: it is back, and its clocks may not show it. */
  async ack(call) {
    this.notice();
    if (call === 'abort') this.suspending = null; else this.resumed(this.suspending);
    return this.sent(call, { power_version: VERSION, ok: true });
  }

  sent(call, answer) {
    this.answers = [...this.answers.slice(1 - KEEP), { at: time(this.now()), call, answer }];
    this.save();
    return answer;
  }

  // ---- at its time

  /** What has to be said to an agent now is said, once: a fall in between leaves it unknown whether it was, and then it is not said again. */
  async tick() {
    if (this.notice()) return; // the terminals are still coming back: at the next look
    this.prune();
    const states = new Map(this.agents().map((a) => [a.session, a.state]));
    const due = [...this.asked.values()].filter((a) => a.text && a.at <= this.now() && !this.saying.has(a.id));
    for (const a of due) if (states.get(a.session) !== 'idle') this.waitsFor(a, `its session is ${states.get(a.session) || 'not there yet'}`);
    await Promise.all(due.filter((a) => states.get(a.session) === 'idle').map(async (a) => {
      this.saying.add(a.id);
      try {
        await this.say(a.session, a.text, a.request);
      } catch (err) {
        if (err.code !== 'outcome_unknown' && err.code !== 'not_found') { // busy, or a question is open: at the next look
          this.waitsFor(a, err.message);
          return;
        }
        this.log(`the message ${a.id}: ${err.message}`);
      } finally { this.saying.delete(a.id); }
      this.held.delete(a.id);
      this.asked.delete(a.id);
      this.save();
      this.changed();
    }));
  }

  /** Why a message whose time has come is not said yet: told once for each reason. */
  waitsFor(a, why) {
    if (this.held.get(a.id) === why) return;
    this.held.set(a.id, why);
    this.log(`the message ${a.id} waits: ${why}`);
  }

  start() { this.timer = setInterval(() => { this.tick().catch((err) => this.log(err.stack || String(err))); }, this.lookMs); this.timer.unref(); }
  stop() { clearInterval(this.timer); this.timer = null; }
}
