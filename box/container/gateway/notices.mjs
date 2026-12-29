// Telling the person's telephone that the box needs them, or has something for them, while they are not before it (docs/gateway.md). A notice passes through
// the servers of others: it says that something is there, never what.
//
// What needs an answer is told once it has waited a little with nobody at the box, and is kept until then: who leaves a question open is told when they
// have left. What is only news (long work that ended, something a bot says) is told if nobody is there when it comes, or not at all.
import path from 'node:path';
import { readJson, writeJson } from '../api/files.mjs';
import { httpRequest } from '../api/http.mjs';
import { Refusal } from '../api/refusal.mjs';

export const EXPO = 'https://exp.host/--/api/v2/push/send';
const GRACE_MS = 15000;     // a question somebody answers at once is no news
const LONG_MS = 120000;     // work shorter than this is not news when it ends
const LATE_MS = 3600000;    // news that could not be sent for this long is not sent
const TOLD = 200;
const SAVE_MS = 30000;       // a cursor alone is written this often: what is heard again after a fall changes nothing
const STATES = new Set(['waiting', 'login_needed', 'failed']);
export const EVENTS = { box: ['session.opened', 'session.changed', 'session.turn_started', 'session.turn_ended', 'session.waiting', 'session.answered', 'session.stuck', 'session.closed', 'worktree.merge_failed'], bots: ['bot.waiting', 'bot.answered', 'bot.said'] };

const WORDS = {
  en: { needs: ['The box needs you', (n) => `${n} things need you`], ended: ['Work ended', (n) => `${n} works ended`], said: ['A bot has something for you', (n) => `${n} messages from your bots`], several: (n) => `${n} notices`, try: 'Notices work on this device' },
  pt: { needs: ['A box precisa de você', (n) => `${n} coisas precisam de você`], ended: ['Um trabalho terminou', (n) => `${n} trabalhos terminaram`], said: ['Um bot tem algo para você', (n) => `${n} mensagens dos seus bots`], several: (n) => `${n} avisos`, try: 'Os avisos funcionam neste aparelho' },
};
export const wordsOf = (language) => WORDS[String(language).slice(0, 2)] || WORDS.en;

export class Notices {
  /** `here()`: whether a person has the box before them; `box()`: { id }; `url`: the service of the telephones. */
  constructor({ dir, devices, box, here, url = EXPO, graceMs = GRACE_MS, lookMs = 5000, now = Date.now, log = () => {} }) {
    Object.assign(this, { file: path.join(dir, 'notices.json'), devices, box, here, url, graceMs, lookMs, now, log, timer: null, saved: '', savedAt: 0 });
    const was = readJson(this.file) || {};
    this.cursors = was.cursors || {};                 // block -> the last event that was dealt with
    this.began = new Map(was.began || []);            // session -> when what it works on began
    this.waiting = new Map(was.waiting || []);        // what is there -> { about, at, data, to }: `to`, the devices still to be told
    this.going = new Set();                           // of `waiting`, what is being sent now
    this.told = new Set(was.told || []);              // what needs an answer and was told, until it is answered
  }

  save() {
    const rest = { began: [...this.began], waiting: [...this.waiting], told: [...this.told].slice(-TOLD) };
    const text = JSON.stringify(rest);
    if (text === this.saved && this.now() - this.savedAt < SAVE_MS) return;
    Object.assign(this, { saved: text, savedAt: this.now() });
    writeJson(this.file, { cursors: this.cursors, ...rest });
  }

  /** `at`: when it happened, for news: old news is none. */
  add(key, about, data, at = null) {
    if (at && this.now() - Date.parse(at) > LATE_MS) return;
    if (this.waiting.has(key) || (about === 'needs' && this.told.has(key))) return;
    this.waiting.set(key, { about, at: this.now(), data, to: null });
    this.soon();
  }
  gone(key) { this.waiting.delete(key); this.told.delete(key); }

  /** What a session is, whatever told it: a list, or an event. */
  session(s) {
    const key = `session ${s.id}`;
    if (s.listed && (STATES.has(s.state) || s.stuck_since)) this.add(key, 'needs', { session_id: s.id }); else this.gone(key);
    if (s.state !== 'working' && s.state !== 'waiting') this.began.delete(s.id);
  }

  event(e) {
    const s = e.data.session;
    if (e.type === 'session.turn_started') { this.began.set(s.id, Date.parse(e.at)); this.waiting.delete(`ended ${s.id}`); }
    if (e.type === 'session.turn_ended') {
      const began = this.began.get(s.id);
      if (began && s.listed && e.data.outcome !== 'stopped' && Date.parse(e.at) - began >= LONG_MS) this.add(`ended ${s.id}`, 'ended', { session_id: s.id }, e.at);
      this.began.delete(s.id);
    }
    if (e.type === 'session.waiting') this.gone(`session ${s.id}`); // another question than the one that was told
    if (s) this.session(s);
    if (e.type === 'session.closed') this.waiting.delete(`ended ${s.id}`);
    if (e.type === 'worktree.merge_failed') this.add(`merge ${e.cursor}`, 'ended', { session_id: e.session_id }, e.at);
    if (e.type === 'bot.waiting') this.add(`bot ${e.bot_id} ${e.data.ask.id}`, 'needs', { bot_id: e.bot_id });
    if (e.type === 'bot.answered') this.gone(`bot ${e.bot_id} ${e.data.ask_id}`);
    if (e.type === 'bot.said') this.add(`said ${e.cursor}`, 'said', { bot_id: e.bot_id }, e.at);
  }

  /** What a block told, up to `cursor`. */
  events(block, list, cursor) {
    for (const e of list) this.event(e);
    this.cursors[block] = cursor;
    this.save();
  }

  /** What is there now, when events were missed: `keys` are all that may be there of this block. */
  only(prefix, keys) { for (const k of [...this.waiting.keys(), ...this.told]) if (k.startsWith(prefix) && !keys.has(k)) this.gone(k); this.save(); }

  soon() { if (!this.timer && !this.closed) { this.timer = setTimeout(() => { this.timer = null; this.look().catch((err) => this.log(err.stack || String(err))); }, this.lookMs); this.timer.unref(); } }

  async look() {
    const due = [...this.waiting].filter(([, w]) => !this.going.has(w) && this.now() - w.at >= this.graceMs);
    if (due.length) {
      let here = true; // while it is not known, nobody is told: it is asked again
      try { here = await this.here(); } catch (_) { this.soon(); return; }
      if (here) for (const [key, w] of due) if (w.about !== 'needs') this.waiting.delete(key);
      const now = here ? [] : due.filter(([key, w]) => this.waiting.get(key) === w && !this.going.has(w)); // another look may have been faster
      for (const [, w] of now) this.going.add(w);
      try { if (now.length) await this.tell(now); } finally { for (const [, w] of now) this.going.delete(w); }
      this.save();
    }
    if (this.waiting.size) this.soon();
  }

  async tell(due) {
    const wants = (d, w) => d.notices && d.permissions.includes('see') && d.notices.about.includes(w.about);
    const each = new Map(); // device -> what it is told
    for (const [, w] of due) w.to ??= [...this.devices.all.values()].filter((d) => wants(d, w)).map((d) => d.id);
    for (const [key, w] of due) for (const id of w.to) { const d = this.devices.all.get(id); if (d && wants(d, w)) each.set(id, [...(each.get(id) || []), [key, w]]); }
    const failed = new Set();
    await Promise.all([...each].map(async ([id, list]) => {
      const d = this.devices.all.get(id);
      const words = wordsOf(d.notices.language);
      const about = new Set(list.map(([, w]) => w.about));
      const [one, many] = about.size === 1 ? words[list[0][1].about] : [null, words.several];
      try { await this.send(d, list.length === 1 ? one : many(list.length), list.length === 1 ? { about: list[0][1].about, ...list[0][1].data } : { about: 'several' }); } catch (err) {
        this.log(`no notice to ${id}: ${err.message}`);
        if (err.retryable) failed.add(id);
      }
    }));
    for (const [key, w] of due) {
      if (this.waiting.get(key) !== w) continue; // over meanwhile
      w.to = w.to.filter((id) => failed.has(id));
      if (w.to.length && this.now() - w.at < LATE_MS) continue;
      this.waiting.delete(key);
      if (w.about === 'needs') this.told.add(key);
    }
  }

  /** One notice to one device; a refusal says why it did not go. */
  async send(d, body, data) {
    if (!d.notices) throw new Refusal('no_notices', 'this device did not ask for notices', 409);
    const message = { to: d.notices.token, title: 'SwarmBox', body, sound: 'default', priority: 'high', data: { box_id: this.box() && this.box().id, ...data } };
    let answer;
    try { answer = await httpRequest(this.url, { method: 'POST', headers: { 'Content-Type': 'application/json', Accept: 'application/json' }, body: JSON.stringify([message]), timeoutMs: 15000 }); } catch (err) { throw new Refusal('notice_failed', `the service of the notices does not answer: ${err.message}`, 502, true); }
    let ticket = null;
    try { ticket = [].concat(answer.json().data)[0]; } catch (_) {}
    if (answer.ok && ticket && ticket.status === 'ok') return;
    if (ticket && ticket.details && ticket.details.error === 'DeviceNotRegistered') {
      this.devices.change(d.id, { notices: null }, d);
      throw new Refusal('notice_failed', 'the telephone does not take notices of the app any more', 502);
    }
    throw new Refusal('notice_failed', `the service of the notices refused it (${(ticket && ticket.message) || answer.status})`.slice(0, 300), 502, answer.status >= 500 || answer.status === 429);
  }

  test(d) { return this.send(d, wordsOf(d.notices && d.notices.language).try, { about: 'try' }); }

  close() { this.closed = true; clearTimeout(this.timer); }
}
