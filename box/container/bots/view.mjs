// What a client sees of one bot, in parts, each change of a part with a number. For the channel `bot` (api/listen.mjs).
import { randomBytes } from 'node:crypto';

const KEEP = 1000;

export class View {
  constructor(bot) { Object.assign(this, { bot, id: randomBytes(5).toString('hex'), n: 0, parts: new Map(), changes: [], readers: new Set(), ended: false }); }

  cursor(n = this.n) { return `${this.id}:${n}`; }

  /** `parts`: [[part, id, value]], all of them. Gives whether something changed. */
  set(parts) {
    const now = new Map(parts.map(([part, id, value]) => [`${part} ${id}`, { part, id, value, key: JSON.stringify(value) }]));
    const add = (part, id, value) => { this.n += 1; this.changes.push({ n: this.n, change: { cursor: this.cursor(), part, id, value } }); };
    const before = this.n;
    // a turn is there before the thread that names it, and goes after it
    for (const [k, p] of [...now].sort(([, a], [, b]) => (b.part === 'turn') - (a.part === 'turn'))) if ((this.parts.get(k) || {}).key !== p.key) add(p.part, p.id, p.value);
    for (const [k, p] of this.parts) if (!now.has(k)) add(p.part, p.id, null);
    this.parts = now;
    if (this.changes.length > KEEP * 1.2) this.changes = this.changes.slice(-KEEP);
    if (this.n === before) return false;
    for (const f of this.readers) f();
    return true;
  }

  whole() {
    const of = (part) => [...this.parts.values()].filter((p) => p.part === part).map((p) => p.value);
    const blocks = Object.fromEntries([...this.parts.values()].filter((p) => p.id === 'all').map((p) => [p.part, p.value]));
    return { bot: of('bot')[0], threads: of('thread'), turns: of('turn'), blocks, cursor: this.cursor() };
  }

  numberOf(cursor) { const [id, n] = cursor.split(':'); return id === this.id ? Number(n) : null; }

  since(n) {
    const first = this.changes.length ? this.changes[0].n : this.n + 1;
    if (n === null || n > this.n || n < first - 1) return { n: this.n, view: this.whole() };
    const some = this.changes.slice(n + 1 - first, n + 201 - first);
    return { n: some.length ? some.at(-1).n : n, changes: some.map((c) => c.change) };
  }

  read(f) { this.readers.add(f); return () => this.readers.delete(f); }
}
