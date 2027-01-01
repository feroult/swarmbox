// The API of T3 Code's own server, for what its commands do not do. It is T3's, not made for others, and changes with its versions: nothing else
// knows it, and what it refuses is only not done (tests/e2e/t3_api.sh tries it on the real one).
import { randomUUID } from 'node:crypto';
import { httpRequest } from '../api/http.mjs';
import { connect } from '../api/ws.mjs';
import { plans } from './shape.mjs';

const PROTOCOL = 2;
const ANSWER_MS = 10000;
const AGAIN_MS = 3000;

export class Server {
  /** `login()`: a token of T3 for this API. */
  constructor({ port, login, againMs = AGAIN_MS }) { Object.assign(this, { port, login, againMs, token: null, closed: false, projects: new Map() }); }

  http(where, more) { return httpRequest(`http://127.0.0.1:${this.port}${where}`, { timeoutMs: ANSWER_MS, ...more }); }

  async ticket(again = true) {
    if (!this.token) {
      await this.http('/', { method: 'HEAD' }); // a command given while T3 starts may be lost
      this.token = await this.login();
    }
    const r = await this.http('/api/auth/websocket-ticket', { method: 'POST', headers: { authorization: `Bearer ${this.token}` }, body: '' });
    if (r.ok) return r.json().ticket;
    this.token = null; // it lasts an hour, and not over a T3 that began anew
    if (again && (r.status === 401 || r.status === 403)) return this.ticket(false);
    throw new Error(`T3 Code gives no way in (${r.status})`);
  }

  /** A connection with one request on it; `on(message)` for each thing T3 answers. */
  async open(tag, payload, on) {
    const ws = await connect({ host: '127.0.0.1', port: this.port }, `/ws?wsTicket=${encodeURIComponent(await this.ticket())}&orchestrationProtocol=${PROTOCOL}`);
    ws.on('message', (text) => { for (const m of [JSON.parse(text)].flat()) on(m, ws); });
    ws.send(JSON.stringify({ _tag: 'Request', id: '1', tag, payload, headers: [] }));
    return ws;
  }

  /** `told({ id, title, naming, model, way, settled, folder, sequence })`: each thread as it is, and again when it changes; `told({ id, left, sequence })` when it is 'archived' or
   * 'deleted', and the first form again when it comes back from the archive. `naming`: T3 is finding a title by itself. `model`: { instanceId, model }. `way`: its Permissions and its Plan (shape.mjs). `folder`: the worktree
   * it is in; null: its project. */
  async follow(told) {
    const on = (m, ws) => {
      if (m._tag === 'Exit') ws.close();
      if (m._tag !== 'Chunk') return;
      ws.send(JSON.stringify({ _tag: 'Ack', requestId: m.requestId }));
      for (const v of m.values) {
        if (v.kind === 'thread.removed') { told({ id: v.threadId, left: v.deleted ? 'deleted' : 'archived', sequence: v.sequence }); continue; }
        const projects = v.kind === 'snapshot' ? v.snapshot.projects || [] : v.project ? [v.project] : [];
        for (const x of projects) this.projects.set(x.workspaceRoot, x.id);
        if (v.kind === 'project.removed') for (const [dir, id] of this.projects) if (id === v.projectId) this.projects.delete(dir);
        const [threads, sequence] = v.kind === 'snapshot' ? [v.snapshot.threads || [], v.snapshot.snapshotSequence] : [v.thread ? [v.thread] : [], v.sequence];
        for (const x of threads) told({ id: x.id, title: x.title, naming: Boolean(x.titleRegeneration), model: x.modelSelection, way: { access: x.runtimeMode, plan: plans((x.modelSelection || {}).options) }, settled: x.settledOverride === 'settled', folder: x.worktreePath || null, sequence });
      }
    };
    while (!this.closed) {
      try {
        const ws = await this.open('orchestration.subscribeShell', {}, on);
        this.ws = ws;
        if (this.closed) ws.close();
        await new Promise((over) => { ws.on('close', over); });
      } catch (_) {} // T3 is down or starting
      if (!this.closed) await new Promise((ok) => { setTimeout(ok, this.againMs).unref(); });
    }
  }

  close() { this.closed = true; if (this.ws) this.ws.close(); }

  /** One command of T3's orchestration. */
  dispatch(type, fields) { return this.ask('orchestration.dispatchCommand', type, { type, commandId: randomUUID(), ...fields }); }

  /** One request, on a connection of its own: they are few. `what`: its name in what is said of it. */
  async ask(tag, what, payload) {
    let ws;
    let timer;
    try {
      return await new Promise((ok, no) => {
        timer = setTimeout(() => no(new Error(`T3 Code did not answer ${what}`)), ANSWER_MS);
        this.open(tag, payload, (m) => {
          if (m._tag !== 'Exit') return;
          if (m.exit._tag === 'Success') ok(m.exit.value); else no(new Error(((((m.exit.cause || [])[0] || {}).error || {}).message || `T3 Code refused ${what}`).slice(0, 300)));
        }).then((x) => { ws = x; ws.on('close', () => no(new Error('T3 Code closed the connection'))); }, no);
      });
    } finally { clearTimeout(timer); if (ws) ws.close(); }
  }
}
