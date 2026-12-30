// One T3 Code on the line: the agent's side of ACP v2 (JSON-RPC, a line each way). T3 starts one process of stdio.mjs for a thread, which joins
// its pipe to the bridge and says first which thread it is. What a conversation is, is not known here (bridge.mjs).
import { randomUUID } from 'node:crypto';
import readline from 'node:readline';

export const LEAVES_MS = 400; // T3 going down closes its sessions too, and drops the connection at once; for a thread put away it says so by then

export class Peer {
  /** `on`: prompt(peer, sid, blocks), stop(peer, sid), steer(peer, sid), left(peer), options(peer), opened(peer, sid, new). */
  constructor(sock, on, log = () => {}) {
    Object.assign(this, { sock, on, log, thread: null, closed: false, n: 0, asked: new Map(), live: new Map(), cwd: new Map(), stopping: null });
    readline.createInterface({ input: sock }).on('line', (text) => { let m; try { m = JSON.parse(text); } catch (_) { return; } this.line(m).catch((err) => log(`T3: ${err.stack}`)); });
    sock.on('error', () => {});
    sock.on('close', () => { this.closed = true; this.live.clear(); on.left(this); });
  }

  write(m) { if (!this.closed) this.sock.write(`${JSON.stringify({ jsonrpc: '2.0', ...m })}\n`); }
  up(sid, update) { this.write({ method: 'session/update', params: { sessionId: sid, update } }); }
  say(sid, text) { this.up(sid, { sessionUpdate: 'agent_message', messageId: randomUUID(), content: [{ type: 'text', text }] }); }
  state(sid, state, more = {}) { this.up(sid, { sessionUpdate: 'state_update', state, ...more }); }

  /** The turn of a session: its mark says whether it is still that one. */
  begin(sid) { const mark = {}; this.live.set(sid, mark); this.state(sid, 'running'); return mark; }
  during(sid, mark) { return !this.closed && this.live.get(sid) === mark; }
  end(sid, stopReason = 'end_turn') { this.live.delete(sid); this.state(sid, 'idle', { stopReason }); }

  /** What T3 answers; {} when it left. */
  ask(method, params) {
    this.n += 1;
    const id = `box-${this.n}`;
    const answer = new Promise((ok) => { this.asked.set(id, ok); });
    this.write({ id, method, params });
    return answer;
  }

  async line(m) {
    if (m.box) { this.thread = m.box.thread || null; return; }
    if (!m.method) { const f = this.asked.get(m.id); this.asked.delete(m.id); if (f) f(m.result || {}); return; }
    const f = this[m.method];
    const p = m.params || {};
    if (m.id === undefined) { if (f) await f.call(this, p); return; }
    if (typeof f !== 'function' || !m.method.match(/^(initialize$|session\/)/)) { this.write({ id: m.id, error: { code: -32601, message: `Method not found: ${m.method}` } }); return; }
    try { this.write({ id: m.id, result: await f.call(this, p) }); } catch (err) { this.write({ id: m.id, error: { code: -32603, message: err.message } }); }
  }

  initialize() { return { protocolVersion: 2, info: { name: 'swarmbox', title: 'SwarmBox', version: '1' }, capabilities: { session: { prompt: { image: {} } } } }; }
  'session/new'(p) { const sid = `swarmbox-${randomUUID()}`; this.cwd.set(sid, p.cwd); this.on.opened(this, sid, true); return { sessionId: sid, ...this.on.options(this, sid) }; }
  'session/resume'(p) { this.cwd.set(p.sessionId, p.cwd); this.on.opened(this, p.sessionId, false); return this.on.options(this, p.sessionId); }
  'session/list'() { return { sessions: [] }; }
  'session/set_config_option'(p) { return this.on.options(this, p.sessionId, p); }

  'session/prompt'(p) {
    if (this.stopping) this.stopping(); // T3 did not leave: it stopped, and here is what comes next
    setImmediate(() => { // after the answer that says it was taken
      this.up(p.sessionId, { sessionUpdate: 'user_message', messageId: randomUUID(), content: p.prompt });
      this.on.prompt(this, p.sessionId, p.prompt);
    });
    return {};
  }

  // Stop is a session closed with its turn open. The same call lets go of a session at rest.
  'session/close'(p) {
    if (!this.live.has(p.sessionId)) return {};
    this.live.delete(p.sessionId);
    const timer = setTimeout(() => this.stopping(), LEAVES_MS);
    this.stopping = () => { clearTimeout(timer); this.stopping = null; if (!this.closed) this.on.stop(this, p.sessionId); };
    return {};
  }

  // Not a stop: somebody wrote during the turn, and T3 holds the message until the turn is over
  'session/cancel'(p) { this.on.steer(this, p.sessionId); return {}; }
}
