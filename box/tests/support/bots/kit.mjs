// The bots service for its tests: the real modules of container/bots over what the engine of goals leaves on disk and says on its control socket,
// written here by hand (test_bots_service.py runs the real one). Everything the service says goes through the schemas of the contract.
import { randomBytes } from 'node:crypto';
import net from 'node:net';
import { createServer } from '../../../container/bots/api.mjs';
import { createBots } from '../../../container/bots/bots.mjs';
import { checker } from '../../../container/api/schema.mjs';
import { ask, blockOf, clientOf, contractOf, fs, path, validOf } from '../api/kit.mjs';

export { AUTHOR, ask, assert, fs, lives, path, sameSchemas, sleep, tempDir, until } from '../api/kit.mjs';
export const CONTRACT = contractOf('bots-v1');
export const BOTS = blockOf('bots');
export const valid = validOf(CONTRACT);
export const say = (text, more = {}) => ask({ text, spoken: false, command: null, ...more });

const SHAPES = [[/^GET \/v1$/, 'hello'], [/^GET \/v1\/events/, 'event-page'], [/^(GET|POST) \/v1\/contexts(\?|$)/, 'context'], [/^GET \/v1\/bots\/[^/]+$/, 'view'], [/^GET .*\/memory\//, 'note'], [/^GET .*\/repositories\/check/, 'repository-check'], [/^GET .*\/repositories/, 'repository-text']];
export const client = (sock, bot = 'sysop') => {
  const c = clientOf(sock, { valid, shapes: SHAPES });
  const at = `/v1/bots/${bot}`;
  return { ...c, view: () => c.get(at), to: (where, body) => c.post(`${at}/${where}`, body), refused: (where, body) => c.bad('POST', `${at}/${where}`, body), says: (text, more) => c.post(`${at}/threads/default/messages`, say(text, more)) };
};

/** A view as a client keeps it: folded from what it was told. */
export function fold(list) {
  let v = null;
  for (const h of list) {
    if (h.op === 'view') v = structuredClone(h.view);
    for (const { cursor, part, id, value } of h.op === 'changes' ? h.changes : []) {
      v.cursor = cursor;
      if (part === 'bot') v.bot = value;
      else if (id === 'all') v.blocks[part] = value;
      else { const l = v[`${part}s`]; const at = l.findIndex((x) => x.id === id); if (value === null) l.splice(at, 1); else if (at < 0) l.push(value); else l[at] = value; }
    }
  }
  return v;
}

const S = () => Date.now() / 1000;

/** An engine of goals on disk. It does what it is asked on its socket (`E.asked`), or refuses with `E.refuses`; what it does next the test says. */
export async function engine(dir, service = 'sysop') {
  const [run, state] = [path.join(dir, 'run', service), path.join(dir, 'state', 'swarmbox', service)];
  const record = path.join(dir, 'home', '.local', 'share', 'swarmbox', 'addons', service, 'current', '.swarmbox-env');
  for (const d of [run, path.join(state, 'goals'), path.dirname(record)]) fs.mkdirSync(d, { recursive: true });
  fs.writeFileSync(record, '');
  const write = (file, o) => { fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(`${file}~`, typeof o === 'string' ? o : JSON.stringify(o)); fs.renameSync(`${file}~`, file); };
  const add = (file, o) => { fs.mkdirSync(path.dirname(file), { recursive: true }); fs.appendFileSync(file, `${JSON.stringify(o)}\n`); };
  const E = {
    dir, run, state, record, asked: [], refuses: null, goals: new Map(), slots: {}, made: 0,
    env: { PATH: '/usr/bin:/bin', SWARMBOX_TEST_IMAGE_STATE: path.join(dir, 'opt'), HOME: path.join(dir, 'home'), SB_RUN_DIR: path.join(dir, 'run'), XDG_STATE_HOME: path.join(dir, 'state') },
    write: (name, o) => write(path.join(state, name), o),
    add: (name, o) => add(path.join(state, name), o),
    ran: (name, o) => write(path.join(run, name), o),
    status(more = {}) { E.ran('status.json', { pid: process.pid, stopped: false, sessions: E.slots, login: { via: 'saved', connect: true, oauth: true, saved: 1700000000 }, ...more }); },
    /** A goal as state.json has it. `current`: it is the one that runs in its thread. */
    goal(more = {}, current = false) {
      const id = more.id || `g${(E.made += 1)}`;
      const g = { id, source: 'web', client_id: null, session: 'default', text: 'do it', state: 'queued', created: S(), started: null, ended: null, say: [], texts: [], calls: [], summary: '', error: '', error_code: '', quiet: false, automation: null, ...E.goals.get(id), ...more };
      E.goals.set(id, g);
      E.write(`goals/${id}/state.json`, g);
      if (current) { E.slots[g.session] = { current: id, queue: [], busy: true }; E.status(); }
      return g;
    },
    begin: (id, more = {}) => E.goal({ id, state: 'running', started: S(), ...more }, true),
    end(id, more = {}) {
      const g = E.goal({ id, state: 'done', ended: S(), summary: 'done it', ...more });
      E.slots[g.session] = { current: null, queue: [], busy: false };
      E.status();
      return g;
    },
    asks: (id, more = {}) => E.write(`goals/${id}/pending_action.json`, { id: `p${(E.made += 1)}`, goal: id, tab: 't1', kind: 'run', text: 'rm -r x', risk: 'high', reasons: ['it deletes'], mode: 'allow', deadline: S() + 60, ...more }),
    live: (id, ...events) => { for (const e of events) add(path.join(state, 'goals', id, 'events.jsonl'), { seq: (E.seq = (E.seq || 0) + 1), t: S(), ...e }); },
    close: () => new Promise((ok) => { door.close(ok); }),
  };
  const door = net.createServer((s) => {
    s.on('error', () => {});
    let got = '';
    s.on('data', (d) => {
      got += d;
      if (!got.endsWith('\n')) return;
      const q = JSON.parse(got);
      const was = q.op === 'goal' && q.again && [...E.goals.values()].find((g) => g.client_id === q.client_id);
      let o = E.refuses || { ok: true };
      if (!was) E.asked.push(q);
      if (was) o = { ok: true, goal: was.id };
      else if (q.op === 'goal' && o.ok) o = { ok: true, goal: E.goal({ text: q.text, source: q.source, session: q.session, client_id: q.client_id }).id };
      else if (E.does) o = { ok: true, ...E.does(q) };
      s.end(`${JSON.stringify(o)}\n`);
    });
  });
  await new Promise((ok) => { door.listen(path.join(run, 'control.sock'), ok); });
  E.status();
  return E;
}

/** The service on a socket: { bots, api, stop, kill }. `E`: its engine, whose folder is its world: its state survives it. */
export async function serve(t, E, { env = {}, listening, ...options } = {}) {
  const lines = [];
  const log = (l) => lines.push(l);
  fs.mkdirSync(E.env.HOME, { recursive: true });
  const bots = createBots({ env: { ...E.env, ...env }, log, lookMs: 100000, ...options });
  const server = createServer(bots, { check: checker(path.join(BOTS, 'contract')), log, listening: { togetherMs: 0, ...listening } });
  const sock = path.join(E.dir, `b-${randomBytes(3).toString('hex')}.sock`);
  const open = new Set();
  server.on('connection', (s) => { open.add(s); s.on('close', () => open.delete(s)); });
  await new Promise((ok) => { server.listen(sock, ok); });
  bots.start();
  let up = true;
  const end = (f) => () => { if (!up) return; up = false; for (const s of open) s.destroy(); server.close(); f(); bots.stop(); };
  const stop = end(() => {});
  const kill = end(() => { bots.journal.close = () => {}; }); // nothing said, nothing saved: its folder may be gone by now
  t.after(kill);
  const listen = async () => { const ws = await api.listen(); t.after(() => ws.close()); return ws; };
  const api = client(sock);
  return { bots, api, sock, lines, listen, stop, kill };
}

export async function world(t, make, dir, options) {
  const E = await engine(dir);
  t.after(E.close);
  if (make) await make(E);
  return { E, ...await serve(t, E, options) };
}

/** A bot of the engine of goals under another name. */
export const definition = (id, name, more = {}) => ({ id, name, about: '', engine: 'goals', service: id, blocks: ['conversation'], ...more });
