// What was asked of the box, by name: the same name asked again gets the first answer and does nothing twice. A request is written down before
// it is done, so that one cut by a crash is known when it comes again. Who asked is also who wrote a message and who answered an agent.
import path from 'node:path';
import { Lines } from './files.mjs';

export const LIMIT = 5000;

export class Requests {
  constructor(dir, { limit = LIMIT } = {}) {
    this.limit = limit;
    this.lines = new Lines(path.join(dir, 'requests.jsonl'));
    this.byId = new Map();
    this.authors = new Map();
    for (const l of this.lines.read()) this.fold(l);
  }

  fold(l) {
    if (l.about) this.wrote(l);
    if (l.spent) return; // only who wrote it is left
    if (l.hash) { this.byId.set(l.id, l); return; }
    const r = this.byId.get(l.id);
    if (!r) return;
    if (l.done) { r.done = l.done; return; }
    this.byId.delete(l.id);
    if (!r.about || (this.authors.get(r.about) || {}).request !== r.id) return;
    this.authors.delete(r.about);
    for (const o of this.byId.values()) if (o.about === r.about) this.wrote(o);
  }

  /** Two may answer the same ask: the first one did, unless it was refused. */
  wrote({ about, by, id, session }) { if (!this.authors.has(about)) this.authors.set(about, { by, request: id, session }); }

  get(id) { return this.byId.get(id); }

  /** `about`: the message or the ask it is about, for `author`. */
  begin(r) {
    this.lines.add(r);
    this.fold(r);
    if (this.byId.size > this.limit * 1.2) this.trim();
    return r;
  }

  end(id, done) { const l = { id, done }; this.lines.add(l); this.fold(l); }

  /** It was refused: the same request may be asked again. */
  drop(id) { const l = { id }; this.lines.add(l); this.fold(l); }

  author(about) { return this.authors.get(about) || null; }

  trim() {
    const kept = [...this.byId.values()].slice(-this.limit);
    const names = new Set(kept.map((r) => r.about));
    // who wrote the messages of the sessions that are still open is kept, without the answer
    const old = [...this.authors].filter(([about, a]) => !names.has(about) && this.open && this.open(a.session))
      .map(([about, a]) => ({ id: a.request, about, by: a.by, session: a.session, spent: true }));
    this.lines.replace([...old, ...kept]);
    this.byId = new Map();
    this.authors = new Map();
    for (const l of [...old, ...kept]) this.fold(l);
  }
}
