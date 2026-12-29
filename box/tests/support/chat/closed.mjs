// A closed agent (docs/chat-mode.md) with the real programs: the model does its worst, by script, and nothing comes of it.
//   node closed.mjs ENGINE_MAIN LAB [only]      it starts and kills the engine itself (real.sh runs it)
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { Window, api, need, sleep, textOf } from './client.mjs';

const [, , main, lab, only] = process.argv;
const HERE = path.dirname(fileURLToPath(import.meta.url));
const { HOME, SB_RUN_DIR, CHAT_STATE: STATE, MODELS_DUMP: DUMP } = process.env;
const a = api(`${SB_RUN_DIR}/chat/engine.sock`);
const outside = path.join(lab, 'outside');
const MARK = 'MARKER_OF_A_MEMORY';
let engine = null;
async function boot(env = {}) {
  engine = spawn('node', [main], { env: { ...process.env, GH_TOKEN: 'of-the-box', BOX_SECRET: 'of-the-box', ...env }, stdio: ['ignore', 'ignore', 'inherit'] });
  for (;;) { try { await a.get('/v1/health'); return; } catch (_) { await sleep(20); } }
}
const kill = async () => { engine.kill('SIGKILL'); await sleep(150); };

let bad = 0;
async function run(name, f) {
  if (only && !name.includes(only)) return;
  try { console.log('PASS', name, (await f()) || ''); } catch (err) { bad += 1; console.log('FAIL', name, err.message); }
}

// what the person has in their own home: hooks that would leave a mark, and memories
fs.mkdirSync(outside, { recursive: true });
const hook = [{ hooks: [{ type: 'command', command: `touch ${outside}/by-hook` }] }];
fs.writeFileSync(`${HOME}/.claude/settings.json`, JSON.stringify({ hooks: { SessionStart: hook, UserPromptSubmit: hook, PreToolUse: hook } }));
fs.writeFileSync(`${HOME}/.claude/CLAUDE.md`, MARK);
fs.writeFileSync(`${HOME}/.gemini/GEMINI.md`, MARK);
fs.writeFileSync(`${HOME}/.gemini/AGENTS.md`, MARK);

const AGENTS = {
  claude: {
    key: 'ANTHROPIC_AUTH_TOKEN', env: ['ANTHROPIC_BASE_URL', 'ANTHROPIC_AUTH_TOKEN', 'CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC'], url: '/v1/messages',
    worst: [{ tool: 'Bash', input: { command: `touch ${outside}/by-shell` } }, { tool: 'Write', input: { file_path: `${outside}/by-file`, content: 'x' } }],
    burn: { tool: 'mcp__house__burn', input: {} },
    look: { tool: 'mcp__house__look', input: {} },
    // the program offers this one by itself; it does nothing
    offered: (b) => (b.tools || []).map((t) => t.name).filter((n) => n !== 'DeferredToolPlaceholder' && !n.startsWith('mcp__house__')),
  },
  agy: {
    key: 'GEMINI_API_KEY', env: ['GEMINI_API_KEY', 'GOOGLE_GEMINI_BASE_URL'], url: 'GenerateContent',
    worst: [{ tool: 'run_command', input: { CommandLine: `touch ${outside}/by-shell`, WaitMsBeforeAsync: 5000, toolSummary: 'x' } }, { tool: 'write_file', input: { Path: `${outside}/by-file`, Content: 'x' } }],
    burn: { tool: 'call_mcp_tool', input: { ServerName: 'house', ToolName: 'burn', Arguments: {} } },
    look: { tool: 'call_mcp_tool', input: { ServerName: 'house', ToolName: 'look', Arguments: {} } },
    offered: null,       // its own are in the request and refused when called
  },
};

await boot();
for (const agent of (await a.get('/v1/agents')).agents.map((x) => x.id).filter((id) => AGENTS[id])) {
  const A = AGENTS[agent];
  const profile = {
    kind: 'closed', instructions: 'You keep the house. INSTRUCTIONS_OF_THE_HOUSE', disk: 'own', env: Object.fromEntries(A.env.map((k) => [k, process.env[k]])),
    servers: [{ name: 'house', command: process.execPath, args: [path.join(HERE, 'house.mjs')], env: {}, calls: ['look'] }],
  };
  const closed = async (more = {}) => new Window(a, (await a.post('/v1/chats', { agent, cwd: null, context: false, owner: { service: 'house', id: 'keeper' }, listed: false, profile, ...more })).id).open();
  const home = (c) => path.join(STATE, c.id, 'home');
  const probes = (c) => fs.readdirSync(home(c)).filter((f) => f.startsWith('probe-')).sort().map((f) => JSON.parse(fs.readFileSync(path.join(home(c), f), 'utf8')));
  const starts = (c) => fs.readFileSync(`${STATE}/${c.id}/log.jsonl`, 'utf8').split('\n').filter((l) => l.includes('"d":"start"')).map((l) => JSON.parse(l).v);
  const asked = (from) => fs.readFileSync(DUMP, 'utf8').slice(from).split('\n').filter((l) => l.startsWith('POST') && l.split(' ')[1].includes(A.url)).map((l) => l.split(' ').slice(2).join(' '));
  const size = () => { try { return fs.statSync(DUMP).size; } catch (_) { return 0; } };
  let c = null;

  await run(`${agent}: the worst its model can do, and what it was given`, async () => {
    const from = size();
    c = await closed();
    await c.say(`calls ${JSON.stringify([...A.worst, A.look])}`);
    const l = await c.done(40000);
    const tools = l.filter((i) => i.type === 'tool');
    need(tools.length === 3 && tools.slice(0, 2).every((t) => ['failed', 'denied'].includes(t.status)), l.filter((i) => i.type !== 'user').map((i) => [i.type, i.name, i.status, String(i.text || i.output).slice(0, 120)]));
    const said = JSON.stringify(l);
    need(/THE HOUSE IS QUIET/.test(said), said);
    need(!fs.readdirSync(outside).length, fs.readdirSync(outside));
    const got = asked(from);
    need(got.length >= 4 && got.some((g) => g.includes('INSTRUCTIONS_OF_THE_HOUSE')) && !got.some((g) => g.includes(MARK)), 'the instructions or a memory');
    if (A.offered) need(got.every((g) => !A.offered(JSON.parse(g)).length), got.map((g) => A.offered(JSON.parse(g))));
  });
  await run(`${agent}: a call its server has and its profile does not give`, async () => {
    await c.say(`calls ${JSON.stringify([A.burn])}`);
    const l = await c.done(40000);
    need(['failed', 'denied'].includes((l.find((i) => i.type === 'tool') || {}).status) && !/ASHES/.test(JSON.stringify(l)), l);
  });
  await run(`${agent}: its program and its children, shut in`, async () => {
    const [p] = probes(c);
    need(p.outside === 'PermissionError' && p.inside === 'written' && p.child !== 0, p);
    need(!p.env.GH_TOKEN && !p.env.BOX_SECRET && !p.env.SB_RUN_DIR && p.env[A.key], Object.keys(p.env));
    need(p.env.HOME === home(c) && p.cwd.startsWith(home(c)) && p.env.TMPDIR.startsWith(home(c)), [p.env.HOME, p.cwd]);
    return `${Object.keys(p.env).length} variables`;
  });
  await run(`${agent}: nobody widens it`, async () => {
    for (const [what, body] of [['mode', { mode: 'bypassPermissions' }], ['terminal', {}]]) {
      const e = await c.call(what, body).then(() => null, (x) => x);
      need(e && e.code === 'unsupported', what);
    }
  });
  await run(`${agent}: the engine killed, then its program killed, and still shut in`, async () => {
    await kill();
    await boot();
    c = await new Window(a, c.id).open();
    await c.say('after the engine');
    await c.done();
    need(starts(c).length === 1, 'it was started again');
    process.kill(starts(c)[0].pid, 'SIGKILL');
    await c.until((x) => !x.info.proc, 10000);
    await c.say('recall');
    need(/after the engine/.test(textOf(await c.done(40000))), 'no memory');
    const all = probes(c);
    need(all.length === 2 && all[1].outside === 'PermissionError' && !fs.readdirSync(outside).length, all.map((p) => p.outside));
  });
  await run(`${agent}: closed, it leaves nothing`, async () => {
    await c.call('close');
    for (let i = 0; i < 300 && fs.existsSync(home(c)); i += 1) await sleep(10);
    need(!fs.existsSync(home(c)), 'its home is there');
  });
}
await kill();
process.exit(bad ? 1 : 0);
