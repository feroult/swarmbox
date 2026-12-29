// A request that changes something is done once, whoever asks again and whenever the block fell (requests.mjs keeps what was asked).
import { hashOf } from './ids.mjs';
import { Refusal, refusalOf } from './refusal.mjs';

export class Once {
  constructor(requests, { now = Date.now, crash = () => {} } = {}) { Object.assign(this, { requests, now, crash, running: new Map() }); }

  /**
   * `what`: anything that says which request it is, beside its name. `begin(was)`: what to keep with it before it is done; `was` is what was kept
   * when it had begun and the block fell. `run(kept, again)` does it and gives the answer to keep.
   */
  async do(request, what, begin, run) {
    const { requests } = this;
    const hash = hashOf(what);
    const was = requests.get(request.id);
    if (was && was.hash !== hash) throw new Refusal('request_reused', 'this name was given to another request');
    if (was && was.done) return { ...was.done, repeated: true };
    if (this.running.has(request.id)) return { ...await this.running.get(request.id), repeated: true };
    const more = begin(was || null);
    const kept = was || requests.begin({ id: request.id, hash, by: request.author, at: this.now(), ...more });
    this.crash('begun');
    const doing = (async () => {
      try {
        const done = { request_id: request.id, repeated: false, ...await run(kept, Boolean(was)) };
        requests.end(request.id, done);
        this.crash('ended');
        return done;
      } catch (err) {
        const refusal = refusalOf(err);
        requests.drop(request.id);
        throw refusal;
      }
    })();
    this.running.set(request.id, doing);
    try { return await doing; } finally { this.running.delete(request.id); }
  }
}
