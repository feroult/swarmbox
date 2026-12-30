// The chat engine in a temporary world with the fake agent (fake_agent.mjs) as an addon called `demo`, for the fast tests.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createApi } from '../../../container/chat/api.mjs';
import { createEngine } from '../../../container/chat/engine.mjs';
import { Window, api, need, sleep, textOf, toolOf } from './client.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
export const FAKE_AGENT = path.join(HERE, 'fake_agent.mjs');
const T = process.env.WORLD;
const CONF = `SCHEMA=1
NAME=demo
DESCRIPTION="A demo agent"
COMMANDS="demo"
VERSION=1.2.3
`;
const ADAPTER = `import fs from 'node:fs';
export default ({ acp, env }) => Object.assign(acp({
  can: { tasks: true },
  bypass: 'default',
  processMode: { id: 'free', name: 'Free', role: 'bypass' },
  command: (S) => ({ args: S.info.mode === 'free' ? ['--free'] : [] }),
  terminal: (S) => ({ yolo: S.info.mode === 'free', args: S.info.nativeId ? ['--resume', S.info.nativeId] : [] }),
  past: () => fs.readdirSync(env.FAKE_AGENT_DIR).filter((f) => f.endsWith('.json')).map((f) => ({ id: f.slice(0, -5), title: '', at: fs.statSync(env.FAKE_AGENT_DIR + '/' + f).mtimeMs })),
  authMethod: () => null,
  commands: {
    clock: async (S, args) => { await new Promise((r) => setTimeout(r, Number(args) || 0).unref()); return 'It is **noon**.\\n\\n| City | Hour |\\n|---|---:|\\n| Rio | 12 |'; },
    'clock wind': async () => 'Wound.',
    broken: async () => { throw new Error('no clock here'); },
    pass: async () => null,
    settle: async (S, args, { ask }) => JSON.stringify(await ask({ w: 'session/set_model#x', v: { jsonrpc: '2.0', id: 'session/set_model#x', method: 'session/set_model', params: { sessionId: S.info.nativeId, modelId: 'm2' } } })),
  },
  closed: (S, { profile, home, write }, resume) => {
    if (profile.env.REFUSE) throw new Error('it cannot be closed today');
    write('rules.md', profile.instructions);
    return { args: ['--closed'], env: { FAKE_AGENT_DIR: home.config } };
  },
  kept: (S) => fs.existsSync(env.FAKE_AGENT_DIR + '/' + S.info.nativeId + '.json'),
}), { stopTask: (S, id) => { fs.appendFileSync(env.FAKE_AGENT_DIR + '/stopped.txt', id + '\\n'); return []; } });
`;

export function world(extra = {}, dir = T) {
  const env = { ...process.env, HOME: `${dir}/home`, SB_RUN_DIR: `${dir}/run`, XDG_STATE_HOME: `${dir}/state`, XDG_DATA_HOME: `${dir}/data`, XDG_CONFIG_HOME: `${dir}/config`,
    SWARMBOX_TEST_IMAGE_ADDONS: `${dir}/addons`, SWARMBOX_TEST_USER_ADDONS: `${dir}/none`, SWARMBOX_TEST_IMAGE_STATE: `${dir}/opt`, FAKE_AGENT_DIR: `${dir}/agent`,
    SWARMBOX_AGENTS_CMD: path.join(HERE, '..', '..', '..', 'container', 'scripts', 'swarmbox-agents.py'), ...extra };
  const addon = `${dir}/addons/demo`;
  if (!fs.existsSync(addon)) {
    for (const d of [`${addon}/agent`, `${dir}/home`, `${dir}/run`, `${dir}/agent`, `${dir}/work`, `${dir}/opt/demo/current`]) fs.mkdirSync(d, { recursive: true });
    fs.writeFileSync(`${dir}/opt/demo/current/.swarmbox-env`, '');
    fs.writeFileSync(`${addon}/addon.conf`, CONF);
    fs.writeFileSync(`${addon}/agent/agent.conf`, `SCHEMA=1\nID=demo\nLABEL="Demo"\nCMD=${path.join(HERE, 'fake_agent.mjs')}\n`);
    fs.writeFileSync(`${addon}/agent/chat.mjs`, ADAPTER);
  }
  return env;
}

// Tabs of the box, as the engine uses them
export function fakeTabs() {
  const t = { rows: [], opened: [], closed: [], sessions: {}, records: {}, held: {} };
  return Object.assign(t, {
    list: async () => t.rows,
    find: async (tab) => t.rows.find((r) => r.tab === tab) || null,
    sessionOf: (tab) => t.sessions[tab] || '',
    recordOf: (tab) => t.records[tab] || '',
    holding: async (id) => t.held[id] || '',
    open: async (o) => { t.opened.push(o); const tab = `t${t.opened.length}`; t.rows.push({ tab }); return tab; },
    close: async (tab) => { t.closed.push(tab); t.rows = t.rows.filter((r) => r.tab !== tab); },
  });
}

let live = null;
let sockSeq = 0;
export async function boot(options = {}) {
  const dir = options.dir || T;
  const env = world(options.env, dir);
  const engine = createEngine({ log: () => {}, summaryMs: 1, terminalMs: 30, launch: async (a) => ({ cmd: a.cmd, yolo: [], mcp: [], context: [], env: {} }), ...options, env });
  await engine.start();
  const sock = options.sock || `${dir}/run/e${Date.now()}-${sockSeq += 1}.sock`;
  const server = createApi(engine);
  fs.rmSync(sock, { force: true }); // of an engine that was killed
  await new Promise((ok) => { server.listen(sock, ok); });
  live = { engine, server, dir };
  const a = api(sock);
  const crash = () => { engine.stop(); server.closeAllConnections(); server.close(); };
  return {
    dir,
    engine,
    a,
    open: (id) => new Window(a, id).open(),
    fresh: async (o = {}) => {
      const c = await new Window(a, (await a.post('/v1/chats', { agent: 'demo', cwd: `${dir}/work`, mode: 'default', ...o })).id).open();
      if (!o.sleepy) await c.until((x) => x.info.models.length, 8000, 'the agent');
      return c;
    },
    // what a crash of the engine leaves: its sockets closed, nothing said
    crash,
    end: async () => {
      const holders = [...engine.chats.keys()].flatMap((id) => { try { return logOf(id, dir).filter((l) => l.d === 'start').map((l) => l.v.holder); } catch (_) { return []; } }).filter(Boolean);
      for (const id of [...engine.chats.keys()]) await engine.call(id, 'close').catch(() => {});
      for (const end = Date.now() + 5000; Date.now() < end && holders.some((pid) => { try { process.kill(pid, 0); return true; } catch (_) { return false; } });) await sleep(5);
      crash();
    },
  };
}
export const heard = (dir = T) => { try { return fs.readFileSync(`${dir}/agent/heard.txt`, 'utf8').trim().split('\n'); } catch (_) { return []; } };
export const logOf = (id, dir = T) => fs.readFileSync(`${dir}/state/swarmbox/chat/${id}/log.jsonl`, 'utf8').trim().split('\n').map((l) => JSON.parse(l));
export const hold = (dir = T) => fs.writeFileSync(`${dir}/agent/hold`, '');
export const release = (dir = T) => fs.rmSync(`${dir}/agent/hold`, { force: true });
export async function finish(code = 0) {
  if (live) {
    const { engine, dir } = live;
    const holders = [...engine.chats.keys()].flatMap((id) => { try { return logOf(id, dir).filter((l) => l.d === 'start').map((l) => l.v.holder); } catch (_) { return []; } }).filter(Boolean);
    for (const id of [...engine.chats.keys()]) await engine.call(id, 'close').catch(() => {});
    for (const end = Date.now() + 5000; Date.now() < end && holders.some((pid) => { try { process.kill(pid, 0); return true; } catch (_) { return false; } });) await sleep(5);
  }
  process.exit(code);
}
export { T, fs, need, sleep, textOf, toolOf };
