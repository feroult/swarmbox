// The turns being written, word by word (goals/<id>/events.jsonl), for who watches. Nothing is kept once a turn is over and told.
import fs from 'node:fs';
import { liveOf } from './shape.mjs';

const KEEP = 4000;             // pieces of one turn for who comes in the middle
const FIRST = 4 << 20;         // a turn with more than this is read from there on
const grows = (a, b) => a && a.type.endsWith('.delta') && a.type === b.type && a.data.block === b.data.block;

/** Pieces of one text that follow each other become one. */
export function joined(events) {
  const out = [];
  for (const e of events) {
    const last = out.at(-1);
    if (grows(last, e)) out[out.length - 1] = { ...e, data: { ...e.data, text: last.data.text + e.data.text } };
    else out.push(e);
  }
  return out;
}

class Tail {
  constructor(file) { Object.assign(this, { file, at: -1, rest: Buffer.alloc(0), n: 0, events: [] }); }

  /** What was written since the last time. */
  read() {
    const fresh = [];
    let fd;
    try { fd = fs.openSync(this.file, 'r'); } catch (_) { return fresh; }
    try {
      const { size } = fs.fstatSync(fd);
      let skip = false;
      if (this.at < 0) { this.at = Math.max(0, size - FIRST); skip = this.at > 0; }
      while (this.at < size) {
        const part = Buffer.alloc(Math.min(1 << 18, size - this.at));
        const got = fs.readSync(fd, part, 0, part.length, this.at);
        if (!got) break;
        this.at += got;
        const all = Buffer.concat([this.rest, part.subarray(0, got)]);
        const end = all.lastIndexOf(10);
        this.rest = Buffer.from(all.subarray(end + 1));
        for (const l of all.subarray(0, end + 1).toString('utf8').split('\n')) {
          if (skip) { skip = false; continue; } // the first one may be half a line
          if (!l.startsWith('{')) continue;
          let ev = null;
          try { ev = JSON.parse(l); } catch (_) { continue; }
          if (!Number.isInteger(ev.seq) || ev.seq <= this.n || typeof ev.type !== 'string') continue;
          this.n = ev.seq;
          const e = liveOf(ev);
          if (e) fresh.push(e);
        }
      }
    } catch (_) { /* the next look tries again */ } finally { fs.closeSync(fd); }
    if (fresh.length) this.events = joined([...this.events, ...fresh]).slice(-KEEP);
    return fresh;
  }
}

/** For the channel `live` (api/listen.mjs): what a listener has is { n: up to where, whole: the turns it must
 * still get from the beginning, had: how far it got each of them }. */
export class Live {
  constructor() { Object.assign(this, { id: 'live', turns: new Map(), pieces: [], n: 0, readers: new Set(), ended: false }); }

  /** `running`: [{ thread, turn, file }]. Gives whether something came. */
  look(running) {
    let news = false;
    const now = new Map(running.map((r) => [r.turn, r]));
    for (const [turn, r] of now) if (!this.turns.has(turn)) this.turns.set(turn, { ...r, tail: new Tail(r.file) });
    for (const [turn, t] of [...this.turns]) {
      const events = t.tail.read();
      if (events.length) { this.n += 1; this.pieces.push({ n: this.n, thread: t.thread, turn, events }); news = true; }
      if (!now.has(turn)) this.turns.delete(turn); // its last words were read
    }
    if (this.pieces.length > KEEP) this.pieces = this.pieces.slice(-KEEP / 2);
    if (news) for (const f of this.readers) f();
    return news;
  }

  numberOf() { return null; }

  since(at) {
    const first = this.pieces.length ? this.pieces[0].n : this.n + 1;
    if (!at || at.n < first - 1) at = { n: this.n, whole: [...this.turns.keys()], had: {} };
    while (at.whole.length) {
      const [turn, ...whole] = at.whole;
      const t = this.turns.get(turn);
      at = { ...at, whole };
      if (t && t.tail.events.length) return { n: { ...at, had: { ...at.had, [turn]: t.tail.n } }, live: { thread_id: t.thread, turn_id: turn, whole: true, events: t.tail.events } };
    }
    for (;;) {
      const next = this.pieces.slice(at.n + 1 - first);
      if (!next.length) return { n: at, live: null };
      const end = next.findIndex((p) => p.turn !== next[0].turn);
      const mine = end < 0 ? next : next.slice(0, end);
      at = { ...at, n: mine.at(-1).n };
      const events = joined(mine.flatMap((p) => p.events).filter((e) => e.n > (at.had[next[0].turn] || 0))); // what the whole of it said already
      if (events.length) return { n: at, live: { thread_id: next[0].thread, turn_id: next[0].turn, whole: false, events } };
    }
  }

  read(f) { this.readers.add(f); if (this.onReaders) this.onReaders(); return () => { this.readers.delete(f); if (this.onReaders) this.onReaders(); }; }
}
