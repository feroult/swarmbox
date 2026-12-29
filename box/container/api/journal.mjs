// The events of the box, numbered with no gaps, on disk (contracts/box-v1, "Events"). An event is written before anybody is told of it.
//
// The numbers go on after a restart. They begin again, under another name, when the end of the file may be lost: after the machine went down
// without a word, or when the file is damaged. A client then hears `reset` and takes a new snapshot, and never misses an event in silence.
import { randomBytes } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { Lines, readJson, writeJson } from './files.mjs';
import { badRequest } from './refusal.mjs';
import { numberIn } from './words.mjs';

const TOGETHER_MS = 20; // events of one change go in one page
export const LIMIT = 5000; // events kept: some days of a busy box, about 6 MB

/** This start of the machine. */
export const machine = () => { try { return fs.readFileSync('/proc/sys/kernel/random/boot_id', 'utf8').trim(); } catch (_) { return ''; } };

export class Journal {
  constructor(dir, { limit = LIMIT, boot = machine() } = {}) {
    Object.assign(this, { limit, boot, watchers: new Set(), head: 0, entries: [] });
    this.meta = path.join(dir, 'journal.json');
    this.lines = new Lines(path.join(dir, 'events.jsonl'));
    const was = readJson(this.meta);
    const read = this.lines.read();
    const sound = was && /^[a-z0-9]{1,16}$/.test(was.id || '') && this.lines.whole && (was.boot === boot || was.closed)
      && read.every((e, i) => e.n === (i ? read[i - 1].n + 1 : e.n)) && (read.length || !was.head);
    if (sound) {
      this.id = was.id;
      this.entries = read;
      this.head = read.length ? read.at(-1).n : 0;
    } else {
      this.id = randomBytes(5).toString('hex');
      this.lines.replace([]);
    }
    this.fresh = !sound;
    this.mark(false);
  }

  mark(closed) { writeJson(this.meta, { id: this.id, boot: this.boot, closed, head: this.head }); }

  cursor(n = this.head) { return `${this.id}:${n}`; }
  get oldest() { return this.entries.length ? this.entries[0].n - 1 : this.head; }

  /** The number of a cursor, or why it cannot be gone on from. */
  place(cursor) {
    const [id, n] = String(cursor).split(':');
    if (id !== this.id || Number(n) > this.head) return { reset: 'other_journal' };
    return Number(n) < this.oldest ? { reset: 'too_old' } : { n: Number(n) };
  }

  /** `own`: what the core itself must find again beside the event; no client sees it. */
  add(event, own) {
    if (this.entries.length >= this.limit * 1.2) this.trim();
    const n = this.head + 1;
    const entry = { n, event: { cursor: this.cursor(n), ...event }, ...(own ? { own } : {}) };
    this.lines.add(entry);
    this.head = n;
    this.entries.push(entry);
    for (const f of this.watchers) f(entry.event);
    return entry.event;
  }

  trim() {
    if (this.beforeTrim) this.beforeTrim();
    const kept = this.entries.slice(-this.limit);
    this.lines.replace(kept);
    this.entries = kept;
    this.mark(false);
  }

  after(n, limit = 1000) {
    const from = this.entries.length ? Math.max(0, n + 1 - this.entries[0].n) : 0;
    return this.entries.slice(from, from + limit);
  }

  close() { this.lines.sync(); this.mark(true); }
}

/** `event-page`: what came after a cursor; null: nothing yet, only where the journal is. */
export function eventsOf(journal, after, limit) {
  if (after !== null && !/^[a-z0-9]{1,16}:(0|[1-9][0-9]*)$/.test(after)) throw badRequest('after is not a cursor');
  const p = after === null ? { n: journal.head } : journal.place(after);
  if (p.reset) return { events: [], cursor: journal.cursor(), more: false, reset: p.reset };
  const some = journal.after(p.n, limit);
  const n = some.length ? some.at(-1).n : p.n;
  return { events: some.map((e) => e.event), cursor: journal.cursor(n), more: n < journal.head, reset: null };
}

/** The page of `?after=&limit=&wait_s=`: with nothing new it is held until there is something, or for `wait_s`. For who has no WebSocket at hand. */
export async function pageOf(journal, q) {
  const [after, limit] = [q.get('after'), numberIn(q, 'limit', 1000)];
  const page = eventsOf(journal, after, limit);
  if (!q.has('wait_s') || after === null || page.events.length || page.reset) return page;
  const ms = numberIn(q, 'wait_s', 60) * 1000;
  await new Promise((resolve) => {
    const come = () => { clearTimeout(timer); journal.watchers.delete(come); setTimeout(resolve, TOGETHER_MS); };
    const timer = setTimeout(come, ms);
    journal.watchers.add(come);
  });
  return eventsOf(journal, after, limit);
}
