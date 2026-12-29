// The agents of the box, as the blocks in Node know them: what the program swarmbox-agents says, which alone reads the declarations (docs/addons.md).
import { jsonOf, run } from './run.mjs';

const FRESH_MS = 5000;
const NONE = { default: '', shell_names: [], agents: [] };

export class Agents {
  constructor({ env = process.env, bin = env.SWARMBOX_AGENTS_CMD || 'swarmbox-agents', freshMs = FRESH_MS, now = Date.now, log = () => {} } = {}) {
    Object.assign(this, { env, bin, freshMs, now, log, said: NONE, at: -Infinity, asking: null });
  }

  /** { default, shell_names, agents } as they are, at most `freshMs` old. While the program gives nothing, what it said last. */
  async all() {
    if (this.now() - this.at < this.freshMs) return this.said;
    this.asking ??= run(this.bin, ['registry'], { env: this.env, keep: 8 << 20 }).then((r) => {
      const o = r.ok && jsonOf(r);
      if (o) Object.assign(this, { said: o, at: this.now() }); else this.log(`the agents of the box cannot be read: ${r.err || `exit ${r.code}`}`);
      this.asking = null;
      return this.said;
    });
    return this.asking;
  }

  async list({ installed = false } = {}) { return (await this.all()).agents.filter((a) => a.installed || !installed); }

  /** The agent of an id, a command or another of its names (of a path, its last part), or null. */
  async named(name) {
    const n = String(name || '').trim().split('/').pop().toLowerCase().replace(/^-+/, '');
    const { agents } = await this.all();
    return (n && (agents.find((a) => a.id === n) || agents.find((a) => a.aliases.includes(n)))) || null;
  }
}
