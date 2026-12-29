// The one command of the box as a person, a script and an agent use it, with the Web Studio off (command.sh runs it in the box). It asks nothing but `swarmbox`.
//   node command.mjs AGENT [only]
import { execFileSync, spawn, spawnSync } from 'node:child_process';
import { assert, fs, path, sleep, until } from '../support/core/kit.mjs';

const [, , agent, only = ''] = process.argv;
const { HOME } = process.env;
const shop = path.join(HOME, 'lab', 'shop');
const call = (args, input = '') => { const r = spawnSync('swarmbox', args, { encoding: 'utf8', input, timeout: 300000, cwd: shop }); return { code: r.status, out: r.stdout.trim(), err: r.stderr.trim() }; };
/** It must work: what it printed. */
const say = (...args) => { const r = call(args); assert.equal(r.code, 0, `swarmbox ${args.join(' ')}: ${r.code} ${r.err} ${r.out}`); return r.out; };
const json = (...args) => JSON.parse(say(...args, '--json'));
const git = (cwd, ...a) => execFileSync('git', ['-C', cwd, '-c', 'user.name=T', '-c', 'user.email=t@example.com', ...a], { encoding: 'utf8' }).trim();
fs.mkdirSync(shop, { recursive: true });
execFileSync('git', ['init', '-q', '-b', 'main', shop]);
fs.writeFileSync(path.join(HOME, '.gitconfig'), '[user]\nname = T\nemail = t@example.com\n');
fs.writeFileSync(path.join(shop, 'price.txt'), 'apple 3\n');
git(shop, 'add', '-A');
git(shop, 'commit', '-qm', 'first');

let failed = 0;
async function step(name, f) {
  if (only && !name.includes(only)) return;
  const t = Date.now();
  try { const note = await f(); console.log('PASS', name, note ? `(${note})` : '', `${Date.now() - t} ms`); } catch (err) { failed += 1; console.log('FAIL', name, String(err.message).slice(0, 900), `${Date.now() - t} ms`); }
}

await step('the Web Studio is off, and every group answers', async () => {
  assert.equal(spawnSync('pgrep', ['-f', 'herdr-web/server.mjs']).status, 1, 'no Web Studio');
  const groups = [...say('help').matchAll(/^ {2}([a-z0-9]+) {2,}/gm)].map((m) => m[1]);
  assert.ok(groups.length > 22, groups.join(' '));
  const read = groups.filter((g) => !['open', 'model', 't3', 'voice', 'container'].includes(g)); // of an addon that is not installed, or of the nested Podman this box has not
  const wrong = read.map((g) => [g, call([g, '--json'])]).filter(([g, r]) => { if (g === 'event') r.out = r.out.split('\n').pop(); try { JSON.parse(r.out); } catch (_) { return true; } return r.code !== 0 && g !== 'doctor'; });
  assert.deepEqual(wrong.map(([g, r]) => `${g}: ${r.code} ${r.out.slice(0, 200)} ${r.err}`), []);
  for (const g of ['model', 'container']) { const r = call([g, '--json']); assert.ok(r.code === 0 || JSON.parse(r.out).error.code, `${g}: ${r.out}`); }
  return `${groups.length} groups`;
});

await step('a terminal of the box has one command, whoever opened it', async () => {
  const { id } = json('session', 'open', '--in', shop, '--title', 'Shell');
  say('session', 'send', id, 'compgen -c swarmbox | sort -u | tr "\\n" "#"; command -v xdg-open');
  await until(() => /^swarmbox#\/usr\/local\/bin\/xdg-open/m.test(say('session', 'screen', id)), 'the names in the terminal', 15000);
  say('session', 'rename', id, 'Counter');
  assert.equal(json('session', 'list').find((s) => s.id === id).title, 'Counter');
  say('session', 'send', id, 'read -p "How many? " n; echo "got-$n"');
  await until(() => /How many/.test(say('session', 'screen', id)), 'the question');
  say('session', 'keys', id, '4', '{Enter}');
  await until(() => /^got-4/m.test(say('session', 'screen', id)), 'what the keys gave');
  say('session', 'close', id);
  await until(() => !json('session', 'list').some((s) => s.id === id), 'the session to go');
});

await step(`a ${agent} in a worktree of its own: prompted, waited for, committed, merged and cleaned, by the command alone`, async () => {
  const s = json('session', 'open', '--agent', agent, '--in', shop, '--worktree', '--chat', '--message', 'Append the line "pear 5" to price.txt. Do not commit. Then say done.');
  const got = say('session', 'wait', s.id, '--max', '240');
  const tree = path.join(HOME, json('session', 'show', s.id).folder.path);
  assert.notEqual(tree, shop, 'a folder of its own');
  assert.match(fs.readFileSync(path.join(tree, 'price.txt'), 'utf8'), /pear 5/, got);
  assert.match(say('worktree', 'diff', tree), /nothing is committed/);
  say('session', 'send', s.id, '--wait', 'Which fruit costs 5? Answer with its name alone.');
  assert.match(say('session', 'history', s.id), /pear/i);
  say('worktree', 'commit', tree);
  await until(() => /^\+pear 5/m.test(say('worktree', 'diff', tree)), 'the commit of the agent', 120000);
  say('worktree', 'merge', tree);
  assert.match(fs.readFileSync(path.join(shop, 'price.txt'), 'utf8'), /pear 5/);
  say('worktree', 'remove', tree); // with its agent
  assert.ok(!fs.existsSync(tree));
  await until(() => !json('session', 'list').some((x) => x.id === s.id), 'its agent to leave');
});

await step(`a ${agent} works the box with the command, as its notes say`, async () => {
  const s = json('session', 'open', '--agent', agent, '--in', shop, '--chat', '--message', 'Run `swarmbox session open --title "Made by the agent"` and then `swarmbox power hold 5m tests`, both in your shell, and say done.');
  say('session', 'wait', s.id, '--max', '240');
  assert.ok(json('session', 'list').some((x) => x.title === 'Made by the agent'), say('session', 'history', s.id).slice(-600));
  assert.match(say('power'), /tests/);
  say('power', 'release', '--all');
  const made = json('session', 'list').find((x) => x.title === 'Made by the agent');
  say('session', 'close', made.id);
  say('session', 'close', s.id);
});

await step('the box is administered by it: a setting, an MCP server, a preview, the browser, its key, a job', async () => {
  say('setting', 'set', 'worktrees.when', 'auto');
  assert.match(say('setting', 'get', 'worktrees.when'), /auto/);
  say('setting', 'unset', 'worktrees.when');
  const server = path.join(HOME, 'echo.py');
  fs.writeFileSync(server, 'import json,sys\nfor l in sys.stdin:\n    m=json.loads(l)\n    if "id" not in m: continue\n    r={"protocolVersion":"2025-06-18","capabilities":{"tools":{}},"serverInfo":{"name":"echo","version":"1"}} if m["method"]=="initialize" else {"tools":[{"name":"echo","inputSchema":{"type":"object"}}]}\n    print(json.dumps({"jsonrpc":"2.0","id":m["id"],"result":r}),flush=True)\n');
  say('mcp', 'add', 'echo', '--command', 'python3', '--arg', server);
  assert.match(say('mcp', 'test', 'echo'), /echo/);
  say('mcp', 'remove', 'echo');
  const web = spawn('python3', ['-m', 'http.server', '4100', '--bind', '127.0.0.1', '-d', shop], { stdio: 'ignore' });
  await sleep(500);
  assert.match(say('preview', 'share', '4100', '--name', 'fruit').split('\n')[0], /^http:\/\/fruit\./);
  say('preview', 'stop', '4100');
  web.kill();
  say('browser', 'start');
  await until(() => json('browser').running, 'the browser');
  say('browser', 'stop');
  assert.match(say('box', 'key'), /^ssh-ed25519 /);
  const clean = json('storage', 'clean', 'safe');
  assert.equal(clean.state || clean.job?.state, 'done', JSON.stringify(clean));
  assert.ok(json('job', 'list').some((j) => /storage/.test(j.kind)));
});

await step('it says what is wrong the same way everywhere, by its exit code too', async () => {
  assert.deepEqual([call(['session', 'show', 'nobody']).code, call(['session', 'dance']).code, call(['dance']).code], [1, 2, 2]);
  const r = call(['worktree', 'diff', '/nowhere', '--json']);
  assert.deepEqual([r.code, typeof JSON.parse(r.out).error.code], [1, 'string']);
});

process.exit(failed ? 1 : 0);
