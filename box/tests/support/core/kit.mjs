// The core for its tests: the real modules of container/core with the neighbours a test chooses. Everything the core says goes through the
// schemas of the contract: an answer that is not box-v1 fails the test that got it.
import { randomBytes } from 'node:crypto';
import os from 'node:os';
import { createServer } from '../../../container/core/api.mjs';
import { createCore } from '../../../container/core/core.mjs';
import { checker } from '../../../container/api/schema.mjs';
import { ask, assert, blockOf, clientOf, contractOf, fs, path, until, validOf } from '../api/kit.mjs';

export { AUTHOR, ask, lives, sleep, tempDir, until, sameSchemas } from '../api/kit.mjs';
export const CONTRACT = contractOf('box-v1');
export const CORE = blockOf('core');
export const valid = validOf(CONTRACT);

export const opening = (more = {}) => ask({ agent: 'demo', view: 'chat', folder: { root: 'home', path: '' }, worktree: null, mode: null, model: null, title: null, resume: null, context: true, keep: true, message: null, ...more });
export const say = (text, more = {}) => ask({ content: { text, images: [] }, when: 'now', ...more });
export const answering = (askId, option, more = {}) => ask({ ask_id: askId, option, answers: null, note: null, ...more });
export const doing = (action, more = {}) => ask({ action, ...more });

const SHAPES = [[/^POST \/v1\/sessions/, 'done'], [/^GET \/v1$/, 'hello'], [/^GET \/v1\/sessions(\?|$)/, 'session-list'], [/^GET \/v1\/sessions\/[^/?]+$/, 'session'], [/\/conversation(\?|$)/, 'conversation'], [/\/changes\?/, 'change-page'], [/^GET \/v1\/events/, 'event-page'],
  [/^GET \/v1\/jobs$/, 'job-list'], [/^GET \/v1\/jobs\/[^/]+$/, 'job'], [/^GET \/v1\/[a-z][a-z0-9]+(\/[a-z]+)?(\?|$)/, 'group-state'], [/^POST \/v1\/[a-z][a-z0-9]+(\/[^/]+)?\/actions$/, 'group-done']];

export function client(socketPath) {
  const c = clientOf(socketPath, { valid, shapes: SHAPES });
  const { good } = c;
  return {
    ...c,
    session: (id) => good('GET', `/v1/sessions/${id}`),
    act: (id, what, body) => good('POST', `/v1/sessions/${id}/${what}`, body),
    group: async (where) => (await good('GET', `/v1/${where}`)).state,
    wrong: (where) => c.bad('GET', `/v1/${where}`),
    does: (group, action, target = null, args = {}) => good('POST', `/v1/${group}/actions`, ask({ action, target, args })),
    refuses: (group, action, target = null, args = {}) => c.bad('POST', `/v1/${group}/actions`, ask({ action, target, args })),
    /** The job of an action, as it ended. */
    async work(group, action, target, args) {
      const { job } = await this.does(group, action, target, args);
      assert.ok(job, `${group} ${action} began no job`);
      return this.ended(job.id);
    },
    ended: (id) => until(async () => { const j = await good('GET', `/v1/jobs/${id}`); return j.state !== 'running' && j; }, `the end of ${id}`),
  };
}

/** A conversation as a client keeps it: folded from what it was told. */
export function fold(list) {
  let c = null;
  for (const h of list) {
    if (h.op === 'conversation') { c = structuredClone(h.conversation); c.n = Number(c.cursor.split(':')[1]); }
    if (h.op !== 'changes') continue;
    for (const x of h.changes) {
      assert.equal(x.n, c.n + 1, 'a gap in the conversation');
      c.n = x.n;
      const at = c.items.findIndex((i) => i.id === (x.item ? x.item.id : x.item_id));
      switch (x.op) {
        case 'item': if (at < 0) c.items.push(x.item); else c.items[at] = x.item; break;
        case 'item_gone': c.items.splice(at, 1); break;
        case 'append': c.items[at][x.field] += x.text; break;
        case 'ask': c.asks.push(x.ask); break;
        case 'ask_gone': c.asks = c.asks.filter((a) => a.id !== x.ask_id); break;
        case 'queued': c.queue.push(x.queued); break;
        case 'unqueued': c.queue = c.queue.filter((q) => q.message_id !== x.message_id); break;
        case 'live': c.live = x.live; break;
        case 'cleared': c.items = []; break;
        default: assert.fail(x.op);
      }
    }
  }
  return c;
}

/** What the program swarmbox-agents does in a box that has these agents. */
export function agentsBody(list = [{ id: 'demo', label: 'Demo', installed: true }]) {
  const whole = { default: list[0].id, shell_names: ['bash', 'sh'], agents: list.map((a) => ({ cmd: a.id, aliases: [], ...a })) };
  return `cat <<'END'\n${JSON.stringify(whole)}\nEND\n`;
}
/** That program, as a file. */
export function agentsIn(dir, list) {
  const file = path.join(dir, 'agents');
  fs.writeFileSync(file, `#!/bin/sh\n${agentsBody(list)}`, { mode: 0o755 });
  return file;
}

/** Terminals without herdr-core: what swarmbox-tabs would say and do, in memory. */
export function fakeTabs() {
  let at = 0;
  const next = () => (at = Math.max(at + 1, Number(process.hrtime.bigint() / 1000000n)));
  let told = () => {};
  const t = {
    rows: [], ran: [], made: 0,
    front: null,
    async now() { return structuredClone({ at: next(), tabs: t.rows, front: t.front }); },
    follow(f) { told = f; t.change(); },
    change(passed = []) { told(structuredClone({ at: next(), tabs: t.rows, front: t.front, passed })); },
    set(tab, status, ...before) { Object.assign(t.rows.find((r) => r.tab === tab), { status }); t.change([...before, status].map((s) => ({ tab, status: s }))); },
    row(more) { t.made += 1; const row = { tab: `t${t.made}`, label: `${t.made}:n${t.made}`, active: t.made === 1, name: `n${t.made}`, dir: '~', cmd: 'bash', created_ms: Date.now(), argv: [], size: [80, 24], screen_title: '', ...more }; t.rows.push(row); return row; },
    async run(args, stdin) {
      t.ran.push([...args, ...(stdin ? [stdin] : [])]);
      if (t.fails) throw t.fails;
      const [cmd, tab] = args;
      const of = (name) => { const i = args.indexOf(name); return i < 0 ? undefined : args[i + 1]; };
      if (cmd === 'open') {
        const labels = Object.fromEntries(args.flatMap((a, i) => (a === '--label' ? [args[i + 1].split(/=(.*)/s).slice(0, 2)] : [])));
        const wt = labels['swarmbox.worktree'];
        const row = t.row({
          dir: of('--cwd'), agent: of('--agent'), title: of('--title') || labels['swarmbox.title'], session: labels['swarmbox.session'], chat: labels['swarmbox.chat'],
          ...(labels['swarmbox.keep'] === 'off' ? { keep: false } : {}), ...(args.includes('--no-context') ? { context: false } : {}),
          ...(wt ? { worktree: { path: wt, branch: labels['swarmbox.branch'], base: labels['swarmbox.base'], repo: labels['swarmbox.repo'] } } : {}),
        });
        return { ok: true, tab: row.tab };
      }
      if (cmd === 'focus') { t.front = tab; t.change(); return { ok: true }; } // a chat too
      const row = t.rows.find((r) => r.tab === tab);
      if (!row) throw Object.assign(new Error(`no tab ${tab}`), { code: 'no_such_tab' });
      if (cmd === 'close') t.rows = t.rows.filter((r) => r !== row);
      if (cmd === 'label') for (const l of args.slice(2)) { const [k, v] = l.split(/=(.*)/s); const f = k.replace('swarmbox.', ''); if (f === 'keep') row.keep = v !== 'off'; else row[f] = v; }
      if (cmd === 'rename') row.title = args[2];
      if (cmd === 'send' && args.includes('--run') && row.status?.state === 'working' && !args.includes('--queue')) throw Object.assign(new Error('busy'), { code: 'busy_tab' });
      return { ok: true };
    },
    stop() { told = () => {}; },
  };
  return t;
}

/**
 * The programs of the box, without the box: each is a script that writes down its arguments (`calls(name)`), then does what `body` says in
 * shell. They come first on the PATH that `env` gives.
 */
export function programs(dir, bodies) {
  const bin = path.join(dir, 'bin');
  fs.mkdirSync(bin, { recursive: true });
  for (const [name, body] of Object.entries(bodies)) {
    fs.writeFileSync(path.join(bin, name), `#!/bin/sh\necho "$*" >> "$0.calls"\n${body}\n`, { mode: 0o755 });
  }
  return {
    env: { PATH: `${bin}:${process.env.PATH}` },
    file: (name) => path.join(bin, name),
    calls: (name) => { try { return fs.readFileSync(path.join(bin, `${name}.calls`), 'utf8').split('\n').filter(Boolean); } catch (_) { return []; } },
  };
}

/** A core on a socket: { core, api, stop, kill }. `dir` is its world: its state survives it. */
export async function serve(t, dir, { env = {}, listening, ...options } = {}) {
  const home = path.join(dir, 'home');
  const run = path.join(dir, 'run');
  for (const d of [home, run]) fs.mkdirSync(d, { recursive: true });
  const all = { PATH: process.env.PATH, HOME: home, SB_RUN_DIR: run, XDG_STATE_HOME: path.join(dir, 'state'), SWARMBOX_IMAGE_ADDONS_DIR: path.join(dir, 'image'), SWARMBOX_TEST_IMAGE_STATE: path.join(dir, 'baked'), ...env, SWARMBOX_NAME: 'swarmbox-test-core' };
  const lines = [];
  const check = checker(path.join(CORE, 'contract'));
  const core = createCore({ env: all, firstShell: false, check, log: (l) => lines.push(l), ...options });
  const server = createServer(core, { check, listening, log: (l) => lines.push(l) });
  const sock = path.join(run, `core-${randomBytes(3).toString('hex')}.sock`);
  const open = new Set(); // the WebSockets too: a process that ends takes them along
  server.on('connection', (s) => { open.add(s); s.on('close', () => open.delete(s)); });
  const cut = () => { for (const s of open) s.destroy(); server.close(); };
  await new Promise((ok) => { server.listen(sock, ok); });
  core.start();
  let up = true;
  const kill = () => { // what a crash leaves: nothing said, nothing saved
    if (!up) return;
    up = false;
    cut();
    core.sessions.stop = () => {};
    core.journal.close = () => {};
    core.works.close = () => { core.works.closed = true; };
    core.stop();
  };
  const stop = () => { if (!up) return; up = false; cut(); core.stop(); };
  t.after(() => { if (up) core.works.close(); kill(); }); // its folder may be gone already
  return { core, api: client(sock), sock, lines, home, kill, stop };
}
export { assert, fs, os, path };
