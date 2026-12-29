// What breaks a product, with the real agents and the scripted models: the engine killed in a turn or with a request open, one request
// answered twice, many agents at once, a long conversation, an agent nobody signed in to.
//   node endurance.mjs ENGINE_MAIN LAB [only]      it starts and kills the engine itself (real.sh runs it)
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import { Window, api, need, sleep, textOf } from './client.mjs';

const [, , main, lab, only] = process.argv;
const sock = `${process.env.SB_RUN_DIR}/chat/engine.sock`;
const STATE = process.env.CHAT_STATE;
const a = api(sock);
let engine = null;
async function boot(env = {}) {
  const t = Date.now();
  engine = spawn('node', [main], { env: { ...process.env, ...env }, stdio: ['ignore', 'ignore', 'inherit'] });
  for (;;) { try { await a.get('/v1/health'); return Date.now() - t; } catch (_) { await sleep(20); } }
}
const kill = async () => { engine.kill('SIGKILL'); await sleep(150); };
const open = async (id) => new Window(a, id).open();
const about = new Map();
const fresh = async (agent, o = {}) => open((await a.post('/v1/chats', { agent, cwd: lab, mode: (about.get(agent) || {}).ask || 'default', ...o })).id);
const starts = (id) => fs.readFileSync(`${STATE}/${id}/log.jsonl`, 'utf8').split('\n').filter((l) => l.includes('"d":"start"')).map((l) => JSON.parse(l).v);

// what the process and its children keep in memory, in MB
function memory(pid) {
  let kb = 0;
  const walk = (p) => {
    try { kb += Number(fs.readFileSync(`/proc/${p}/smaps_rollup`, 'utf8').match(/Pss:\s+(\d+)/)[1]); } catch (_) {}
    try { fs.readFileSync(`/proc/${p}/task/${p}/children`, 'utf8').trim().split(' ').filter(Boolean).forEach(walk); } catch (_) {}
  };
  walk(pid);
  return Math.round(kb / 1024);
}

let bad = 0;
let done = 0;
async function run(name, f) {
  if (only && !name.includes(only)) return;
  try { console.log('PASS', name, (await f()) || ''); done += 1; } catch (err) { bad += 1; console.log('FAIL', name, err.message); }
}

await boot();
for (const x of (await a.get('/v1/agents')).agents) about.set(x.id, x);
const agents = [...about.keys()];
for (const agent of agents) {
  await run(`${agent}: the engine killed in the middle of an answer`, async () => {
    const { id } = await fresh(agent);
    let c = await open(id);
    await c.say('story kill');
    await c.until((x) => /Step 1/.test(textOf(x.items)));
    await kill();
    await sleep(400);
    const ms = await boot();
    c = await open(id);
    await c.until((x) => !x.info.turn);
    need(/four steps/.test(textOf(c.items)) && c.items.filter((i) => i.type === 'text').length === 1 && !c.items.some((i) => i.level === 'error'), c.items);
    need(starts(id).length === 1, 'the agent was started again');
    await c.say('recall');
    need(/story kill/.test(textOf(await c.done())), 'no memory');
    await c.call('close');
    return `back in ${ms} ms, nothing lost`;
  });
  await run(`${agent}: the engine killed with a request open`, async () => {
    let c = await fresh(agent);
    await c.say('run echo kept > kept.txt && cat kept.txt');
    await c.asked();
    await kill();
    await boot();
    c = await open(c.id);
    const q = await c.asked();
    await c.answer(q, { option: q.options.find((o) => o.role === 'allow').id });
    c.mark = 0;
    need(/kept/.test(JSON.stringify((await c.done()).find((i) => i.type === 'tool').output)), 'not run');
    await c.call('close');
  });
  await run(`${agent}: two answers to one request`, async () => {
    const c = await fresh(agent);
    await c.say('run echo once > once.txt && cat once.txt');
    const q = await c.asked();
    const option = q.options.find((o) => o.role === 'allow').id;
    const r = await Promise.allSettled([0, 1].map(() => c.answer(q, { option })));
    need(r.filter((x) => x.status === 'fulfilled').length === 1 && r.find((x) => x.reason).reason.code === 'answered', r);
    const l = await c.done();
    need(l.filter((i) => i.type === 'tool').length === 1 && !l.some((i) => i.level === 'error'), l);
    await c.call('close');
  });
  await run(`${agent}: six at once`, async () => {
    const t = Date.now();
    const all = await Promise.all(Array.from({ length: 6 }, () => fresh(agent)));
    await Promise.all(all.map(async (c, i) => {
      await c.say(`number ${i}`);
      need(textOf(await c.done(25000)).includes(`number ${i}`), 'another answer');
    }));
    const ms = Date.now() - t;
    const mb = all.map((c) => memory(starts(c.id).at(-1).pid));
    await Promise.all(all.map((c) => c.call('close')));
    return `all answered in ${ms} ms; memory each ${Math.min(...mb)} to ${Math.max(...mb)} MB`;
  });
}
await run('a conversation of 3000 items', async () => {
  let c = await fresh(agents[0]);
  await c.say('hello');
  await c.done();
  await c.call('sleep');
  await kill();
  const file = `${STATE}/${c.id}/log.jsonl`;
  const lines = fs.readFileSync(file, 'utf8').trim().split('\n').map((l) => JSON.parse(l));
  const from = lines.findIndex((l) => l.d === 'want');
  const to = lines.findLastIndex((l) => l.d === 'o') + 1;
  const turn = lines.slice(from, to).map((l) => JSON.stringify(l));
  const out = lines.slice(0, from).map((l) => JSON.stringify(l));
  for (let k = 0; k < 1500; k += 1) for (const l of turn) out.push(l.replaceAll(/"(uuid|id|w|message_id)":"([^"]+)"/g, `"$1":"$2-${k}"`));
  out.push(...lines.slice(to).map((l) => JSON.stringify(l)));
  fs.writeFileSync(file, `${out.join('\n')}\n`);
  const size = fs.statSync(file).size;
  const ms = await boot();
  const t = Date.now();
  c = await open(c.id);
  const first = Date.now() - t;
  need(c.before + c.items.length >= 3000 && c.items.length === 200, `${c.before} + ${c.items.length}`);
  const page = await a.get(`/v1/chats/${c.id}/items?before=${encodeURIComponent(c.items[0].id)}`);
  need(page.items.length === 200 && page.before === c.before - 200, page.before);
  await c.say('and now?');
  need(/and now/.test(textOf(await c.done())), 'dead');
  await c.call('sleep');
  const after = fs.statSync(file).size;
  await c.call('close');
  return `${(size / 1e6).toFixed(1)} MB read in ${ms} ms, a window has it in ${first} ms, ${(after / 1e6).toFixed(1)} MB after its sleep`;
});
await run('a folder that is not there', async () => {
  const e = await fresh(agents[0], { cwd: '/nope' }).catch((x) => x);
  need(e.status === 400 && e.code === 'no_folder', e.message);
});
await run('nobody else on the computer can order', async () => {
  need((fs.statSync(sock).mode & 0o777) === 0o600 && (fs.statSync(`${process.env.SB_RUN_DIR}/chat`).mode & 0o777) === 0o700, 'open to others');
});
await kill();
const home = `${process.env.TMPDIR}/nobody`;
fs.mkdirSync(`${home}/w`, { recursive: true });
fs.mkdirSync(`${home}/.codex`, { recursive: true });
fs.mkdirSync(`${home}/.local/share/swarmbox`, { recursive: true });
fs.mkdirSync(`${home}/.config`, { recursive: true });
fs.mkdirSync(`${home}/.cache`, { recursive: true });
fs.cpSync(`${process.env.HOME}/.claude/mcp-servers.json`, `${home}/.claude/mcp-servers.json`);
fs.cpSync(`${process.env.HOME}/.claude/swarmbox-settings.json`, `${home}/.claude/swarmbox-settings.json`);
fs.symlinkSync(`${process.env.HOME}/.local/bin`, `${home}/.local/bin`);
if (fs.existsSync(`${process.env.HOME}/.local/share/swarmbox/addons`)) {
  fs.symlinkSync(`${process.env.HOME}/.local/share/swarmbox/addons`, `${home}/.local/share/swarmbox/addons`);
}
await boot({
  HOME: home, XDG_CONFIG_HOME: `${home}/.config`, XDG_DATA_HOME: `${home}/.local/share`, XDG_CACHE_HOME: `${home}/.cache`,
  GEMINI_API_KEY: '', GOOGLE_GEMINI_BASE_URL: '', ANTHROPIC_AUTH_TOKEN: '', ANTHROPIC_BASE_URL: '',
  OPENAI_API_KEY: '', CODEX_HOME: `${home}/.codex`,
  COPILOT_HOME: `${home}/.copilot`, COPILOT_OFFLINE: '', COPILOT_PROVIDER_TYPE: '', COPILOT_PROVIDER_BASE_URL: '', COPILOT_PROVIDER_API_KEY: '', COPILOT_MODEL: '',
  COPILOT_GITHUB_TOKEN: '', GH_TOKEN: '', GITHUB_TOKEN: '',
  GROK_HOME: `${home}/.grok`, XAI_API_KEY: '', OPENCODE_CONFIG: '',
});
for (const agent of agents) {
  await run(`${agent}: nobody signed in`, async () => {
    if (agent === 'opencode') return 'skipped (free built-in model)';
    const c = await fresh(agent, { cwd: `${home}/w` });
    await c.call('prompt', { text: 'hello' }).catch(() => {});
    await c.until((x) => x.info.login || x.info.error, 15000, 'word of it');
    const st = (await a.get(`/v1/chats/${c.id}`)).status;
    const said = (c.items.findLast((i) => i.level === 'error') || {}).text || c.info.error;
    need(st === 'login', `another status: ${st} (${said})`);
    await c.call('close');
    return JSON.stringify(said);
  });
}
await kill();
console.log(`endurance: ${done} passed, ${bad} failed`);
process.exit(bad ? 1 : 0);
