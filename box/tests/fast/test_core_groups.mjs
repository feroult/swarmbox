// The administration of the box over its API (container/core/groups): what each group reads, which program does each action and with what, and what is
// refused before any program runs. The programs are stand-ins; the real ones have tests of their own.
import http from 'node:http';
import { describe, test } from 'node:test';
import { agentsBody, ask, assert, fakeTabs, fs, opening, path, programs, serve, tempDir } from '../support/core/kit.mjs';

const say = (o) => `echo '${JSON.stringify(o)}'`;
async function world(t, bodies, { env = {}, make = () => {} } = {}) {
  const dir = tempDir(t);
  const home = path.join(dir, 'home');
  fs.mkdirSync(home, { recursive: true });
  const p = programs(dir, bodies);
  make({ dir, home, p });
  const tabs = fakeTabs();
  const { api, core } = await serve(t, dir, { env: { ...p.env, ...env }, tabs });
  return { api, core, p, dir, home, tabs };
}
/** Each [action, target, args] is refused with that code, and nothing runs. */
async function refused(w, group, program, list) {
  const before = w.p.calls(program).length;
  for (const [code, ...what] of list) assert.equal((await w.api.refuses(group, ...what)).code, code, JSON.stringify(what));
  assert.equal(w.p.calls(program).length, before);
}

describe('groups', { concurrency: 6 }, () => {
test('a box without a program says so, and does not fail', async (t) => {
  const { api } = await world(t, {}, { env: { PATH: '/nowhere' } });
  for (const g of ['stacks', 'packages', 'containers', 'storage', 'models']) assert.deepEqual(await api.group(g), { available: false }, g);
  assert.deepEqual((await api.group('addons')).addons, []);
});

test('what no group has is not found, and an action nobody knows is refused', async (t) => {
  const { api } = await world(t, {});
  for (const where of ['storage/other', 'storage/toString', 'nothing']) assert.equal((await api.bad('GET', `/v1/${where}`)).code, 'not_found');
  assert.equal((await api.refuses('storage', 'constructor')).code, 'bad_request');
  assert.equal((await api.bad('POST', '/v1/storage/actions', { action: 'clean', target: 'nix', args: {} })).code, 'bad_request');
  const { capabilities } = await api.get('/v1');
  assert.deepEqual([capabilities.jobs, capabilities.addons, capabilities.box], [1, 1, 1]);
});

test('storage: how full it is, and freeing one kind', async (t) => {
  const w = await world(t, { 'swarmbox-disk': `case $1 in status) ${say({ disk: { level: 'warn' } })};; *) echo 'swarmbox-disk: nothing here' >&2; [ "$2" != nix ];; esac` });
  assert.deepEqual(await w.api.group('storage'), { available: true, disk: { level: 'warn' } });
  await refused(w, 'storage', 'swarmbox-disk', [['bad_storage_target', 'clean', 'home'], ['bad_storage_target', 'clean']]);
  const bad = await w.api.work('storage', 'clean', 'nix');
  assert.deepEqual([bad.state, bad.problem], ['failed', { code: 'storage_clean_failed', message: 'nothing here' }]);
});

test('a program that gives no JSON is a refusal with its own words', async (t) => {
  const { api } = await world(t, { 'swarmbox-disk': 'echo "swarmbox-disk: statvfs failed" >&2; exit 1' });
  const no = await api.wrong('storage');
  assert.deepEqual([no.code, no.message], ['storage_status_failed', 'statvfs failed']);
});

test('containers: what is there with how its service runs, pruning, removing by name, and the service', async (t) => {
  const w = await world(t, { 'swarmbox-podman': `case "$1 $2" in 'status --json') ${say({ available: true, prune: { stopped: 2 } })};; 'api --json') cat "$0.mode" 2>/dev/null || ${say({ mode: 'on-demand', running: false, supervised: true })};; api*) echo "{\\"mode\\": \\"$2\\", \\"running\\": true, \\"supervised\\": true}" > "$0.mode";; prune*) echo 'freed 1.2 GB' >&2;; *) echo 'swarmbox-podman: container mongo: it is running: stop it first' >&2; exit 1;; esac` });
  assert.deepEqual(await w.api.group('containers'), { available: true, prune: { stopped: 2 }, api: { mode: 'on-demand', running: false, supervised: true } });
  assert.equal((await w.api.does('containers', 'service', 'always')).result.api.mode, 'always');
  assert.equal((await w.api.work('containers', 'prune', 'all')).message, 'freed 1.2 GB');
  const no = await w.api.work('containers', 'remove', 'container', { names: ['mongo'] });
  assert.deepEqual([no.target, no.problem], ['container:mongo', { code: 'containers_remove_failed', message: 'container mongo: it is running: stop it first' }]);
  await refused(w, 'containers', 'swarmbox-podman', [['bad_prune', 'prune', 'everything'], ['bad_api_mode', 'service', 'sometimes'], ['bad_remove', 'remove', 'pod', { names: ['a'] }],
    ['bad_remove', 'remove', 'image', { names: ['--force'] }], ['bad_remove', 'remove', 'image', { names: [] }], ['bad_remove', 'remove', 'image'], ['bad_remove', 'remove', 'image', { names: Array(51).fill('a') }]]);
});

test('packages: the list, a search of words only, and changes by name in the lane of the stacks', async (t) => {
  const w = await world(t, { 'swarmbox-stack': `case "$1 $2" in 'global list') ${say({ packages: [{ attr: 'jq' }] })};; 'global search') ${say({ results: [{ attr: 'google-cloud-sdk' }] })};; 'global refresh') echo 'swarmbox-stack: no network' >&2; exit 1;; *) echo 'swarmbox-stack: done' >&2;; esac` });
  assert.deepEqual((await w.api.group('packages')).packages, [{ attr: 'jq' }]);
  assert.equal((await w.api.group(`packages/search?q=${encodeURIComponent('gcloud  --sdk')}`)).results[0].attr, 'google-cloud-sdk');
  for (const q of ['a;b', '', '$(id)']) assert.equal((await w.api.wrong(`packages/search?q=${encodeURIComponent(q)}`)).code, 'bad_search', q);
  await refused(w, 'packages', 'swarmbox-stack', [['bad_packages', 'add', null, {}], ['bad_packages', 'add', null, { packages: ['rm -rf'] }], ['bad_packages', 'remove', null, { packages: [] }], ['bad_packages', 'refresh', null, { packages: ['jq'] }]]);
  assert.equal((await w.api.work('packages', 'add', null, { packages: ['python3Packages.requests', 'jq'] })).target, 'python3Packages.requests jq');
  assert.equal((await w.api.work('packages', 'update')).state, 'done');
  assert.equal((await w.api.work('packages', 'refresh')).problem.code, 'packages_refresh_failed');
  assert.deepEqual(w.p.calls('swarmbox-stack').slice(1), ['global search --json --limit 12 gcloud sdk', 'global add python3Packages.requests jq', 'global update', 'global refresh']);
});

test('stacks: every folder that may be a project is asked about; one can be read before it is trusted; an orphan is only removed', async (t) => {
  let orphan;
  const w = await world(t, {
    'swarmbox-stack': `case "$1" in status) shift 2; printf '{"state": "ready", "projects": ['; for d in "$@"; do printf '%s{"path": "%s"}' "$s" "$d"; s=,; done; echo ']}';; *) echo 'swarmbox-stack: done' >&2;; esac`,
    'swarmbox-worktree': `case $1 in scan) cat "$0.scan";; *) echo '{"ok": true}';; esac`,
  }, {
    make({ dir, home, p }) {
      orphan = path.join(dir, 'wt', 'shop', 'sb-wt-dead');
      for (const d of [path.join(home, 'shop', 'mobile'), path.join(orphan, 'mobile')]) {
        fs.mkdirSync(d, { recursive: true });
        fs.writeFileSync(path.join(d, '.envrc'), 'use devenv\n');
        fs.writeFileSync(path.join(d, 'devenv.nix'), '{ }\n');
      }
      fs.mkdirSync(path.join(home, 'shop', '.git'));
      fs.writeFileSync(path.join(home, 'shop', '.git', 'HEAD'), 'ref: refs/heads/main\n');
      fs.writeFileSync(`${p.file('swarmbox-worktree')}.scan`, JSON.stringify({ worktrees: [], orphans: [orphan] }));
    },
  });
  const mine = path.join(w.home, 'shop', 'mobile');
  await w.api.post('/v1/sessions', opening({ agent: null, view: 'terminal', folder: { root: 'home', path: 'shop' } }));
  const { projects } = await w.api.group('stacks');
  assert.deepEqual(projects.map((p) => [p.path, p.orphan]), [[mine, null], [`${orphan}/mobile`, orphan]]);
  assert.deepEqual([projects[1].repo, projects[1].worktree, projects[1].part], ['shop', 'sb-wt-dead', 'mobile']);
  assert.equal(projects[0].agent_active, false, 'a shell is no agent');
  const { files } = await w.api.group(`stacks/review?project=${encodeURIComponent(mine)}`);
  assert.deepEqual(files, [{ name: '.envrc', text: 'use devenv\n', truncated: false }, { name: 'devenv.nix', text: '{ }\n', truncated: false }]);
  assert.equal((await w.api.wrong('stacks/review?project=/etc')).code, 'unknown_project');
  assert.equal((await w.api.refuses('stacks', 'trust', '/etc')).code, 'unknown_project');
  assert.equal((await w.api.refuses('stacks', 'trust', `${orphan}/mobile`)).code, 'orphan_project');
  assert.equal((await w.api.refuses('stacks', 'remove_orphan', mine)).code, 'not_an_orphan');
  for (const a of ['trust', 'build', 'upgrade', 'untrust']) assert.equal((await w.api.work('stacks', a, mine)).target, mine);
  await w.api.work('stacks', 'setup');
  await w.api.does('stacks', 'remove_orphan', orphan);
  assert.deepEqual(w.p.calls('swarmbox-stack').filter((c) => !c.startsWith('status')), [`trust ${mine}`, `build ${mine}`, `upgrade ${mine}`, `untrust ${mine}`, 'setup']);
  assert.ok(w.p.calls('swarmbox-worktree').includes(`remove-orphan ${orphan}`));
});

test('stacks: a project whose checkout has an agent at work says so', async (t) => {
  const w = await world(t, {
    'swarmbox-stack': `echo "{\\"projects\\": [{\\"path\\": \\"$HOME/shop/mobile\\", \\"part\\": \\"mobile\\"}, {\\"path\\": \\"$HOME/shopping\\"}]}"`, 'swarmbox-agents': agentsBody(),
  }, { make({ home }) { fs.mkdirSync(path.join(home, 'shop', 'web'), { recursive: true }); } });
  await w.api.post('/v1/sessions', opening({ view: 'terminal', folder: { root: 'home', path: 'shop/web' } }));
  assert.deepEqual((await w.api.group('stacks')).projects.map((p) => p.agent_active), [true, false]);
});

function addon(dir, name, conf, more = {}) {
  fs.mkdirSync(path.join(dir, name), { recursive: true });
  fs.writeFileSync(path.join(dir, name, 'addon.conf'), Object.entries({ NAME: name, ...conf }).map(([k, v]) => `${k}="${v}"\n`).join(''));
  for (const [f, text] of Object.entries(more)) { fs.mkdirSync(path.dirname(path.join(dir, name, f)), { recursive: true }); fs.writeFileSync(path.join(dir, name, f), text); }
}
function install(state, name, version, program) {
  const at = path.join(state, name, version);
  fs.mkdirSync(path.join(at, 'bin'), { recursive: true });
  fs.writeFileSync(path.join(at, '.swarmbox-env'), '');
  if (program) fs.writeFileSync(path.join(at, 'bin', name), `#!/bin/sh\necho x >> "${at}/asked"\necho "2.1.9 ($HOME)"\n`, { mode: 0o755 });
  if (version !== 'self') fs.symlinkSync(version, path.join(state, name, 'current'));
}

test('addons: what is installed, by whom each is updated, and what may be done with it', async (t) => {
  const w = await world(t, { 'swarmbox-addon': `[ "$2" != broken ] || { echo 'one' >&2; echo 'swarmbox-addon: no network' >&2; exit 1; }` }, {
    env: { SWARMBOX_ADDONS_AUTO_UPDATE: '1' },
    make({ dir, home }) {
      const image = path.join(dir, 'image');
      const data = path.join(home, '.local/share/swarmbox/addons');
      addon(image, 'baked', { VERSION: '1.0', COMMANDS: 'baked' });
      addon(image, 'behind', { VERSION: '2.0', COMMANDS: 'behind' }, { 'prepare.sh': '' });
      addon(image, 'broken', { VERSION: 'latest' });
      addon(image, 'floaty', { VERSION: 'latest', COMMANDS: 'floaty', DESCRIPTION: 'of the image' });
      addon(image, 'selfy', { UPDATE: 'self', COMMANDS: 'selfy' });
      addon(path.join(home, '.config/swarmbox/addons'), 'floaty', { VERSION: 'latest', COMMANDS: 'floaty', DESCRIPTION: 'of the user' }, { 'agent/agent.conf': '', 'newest.sh': '' });
      install(path.join(dir, 'baked'), 'baked', '1.0');
      install(data, 'behind', '1.9');
      install(data, 'floaty', 'latest', true);
      install(data, 'selfy', 'self');
      fs.mkdirSync(path.join(dir, 'run'), { recursive: true });
      fs.writeFileSync(path.join(dir, 'run', 'addons.json'), JSON.stringify({ addons: [{ name: 'broken', state: 'installing' }, { name: 'floaty', state: 'failed' }] }));
    },
  });
  const { api } = w;
  const by = Object.fromEntries((await api.group('addons')).addons.map((a) => [a.name, a]));
  const seen = (f) => Object.fromEntries(Object.entries(by).map(([k, a]) => [k, f(a)]));
  assert.deepEqual(seen((a) => [a.version, a.location]), { baked: ['1.0', 'image'], behind: ['1.9', 'workspace'], broken: [null, null], floaty: ['2.1.9', 'workspace'], selfy: ['latest', 'workspace'] });
  assert.deepEqual(seen((a) => [a.update, a.can_update, a.can_remove, a.update_available]), { baked: ['image', false, false, false], behind: ['image', true, true, true], broken: ['latest', false, false, false], floaty: ['latest', true, true, false], selfy: ['self', false, true, false] });
  assert.deepEqual(seen((a) => a.updates_itself), { baked: false, behind: false, broken: false, floaty: true, selfy: true });
  assert.deepEqual([by.floaty.level, by.floaty.description, by.floaty.agent, by.behind.agent, by.behind.prepares], ['user', 'of the user', true, false, true]);
  assert.deepEqual([by.broken.coming, by.floaty.coming], ['installing', null], 'one that is there is not on its way, whatever the start said');
  await api.group('addons');
  assert.equal(fs.readFileSync(path.join(w.home, '.local/share/swarmbox/addons/floaty/latest/asked'), 'utf8'), 'x\n', 'its version is asked once for each file');

  for (const [code, ...what] of [['unknown_addon', 'install', 'other'], ['unknown_addon', 'install'], ['addon_update_refused', 'update', 'baked'], ['addon_update_refused', 'update', 'selfy'], ['addon_remove_refused', 'remove', 'baked']]) assert.equal((await api.refuses('addons', ...what)).code, code);
  for (const what of [['install', 'baked'], ['update', 'behind'], ['update', 'floaty'], ['remove', 'floaty']]) assert.equal((await api.work('addons', ...what)).state, 'done', what);
  assert.deepEqual(w.p.calls('swarmbox-addon'), ['install baked', 'prepare', 'install behind', 'prepare', 'install floaty --force', 'prepare', 'remove floaty']);
  assert.deepEqual((await api.work('addons', 'install', 'broken')).problem, { code: 'addon_install_failed', message: 'one\nno network' });
});

const LOGINS = `case $1 in status) ${say({ agents: [{ id: 'demo', label: 'Demo', addon: 'demo-cli', installed: false, connected: false }], any_connected: false })};; *) cat > "$0.stdin"; [ ! -f "$0.no" ] || { echo 'swarmbox-agent-auth: not waiting' >&2; exit 1; };; esac`;
test('logins: secrets go in by standard input, and every answer is who is in', async (t) => {
  const w = await world(t, { 'swarmbox-agent-auth': LOGINS }, { make({ dir }) { fs.mkdirSync(path.join(dir, 'run'), { recursive: true }); fs.writeFileSync(path.join(dir, 'run', 'addons.json'), JSON.stringify({ addons: [{ name: 'demo-cli', state: 'queued' }] })); } });
  const typed = () => fs.readFileSync(`${w.p.file('swarmbox-agent-auth')}.stdin`, 'utf8');
  assert.equal((await w.api.group('logins')).agents[0].install, 'queued');
  assert.equal((await w.api.does('logins', 'code', 'demo', { code: ' ab#c ' })).result.agents[0].id, 'demo');
  assert.equal(typed(), 'ab#c\n');
  await w.api.does('logins', 'api_key', 'demo', { key: 'sk-secret', variable: 'DEMO_KEY' });
  assert.equal(typed(), 'sk-secret\n');
  await w.api.does('logins', 'endpoint', 'demo', { url: 'http://10.0.0.2:8000/v1', model: 'qwen' });
  assert.equal(typed(), '\n');
  assert.deepEqual(w.p.calls('swarmbox-agent-auth').filter((c) => c !== 'status'), ['code demo', 'apikey demo DEMO_KEY', 'custom demo http://10.0.0.2:8000/v1 qwen']);
  const kept = fs.readdirSync(path.join(w.dir, 'state', 'swarmbox', 'core')).map((f) => fs.readFileSync(path.join(w.dir, 'state', 'swarmbox', 'core', f), 'utf8')).join('');
  assert.ok(!kept.includes('sk-secret') && !kept.includes('ab#c'), 'a secret is in no file of the core');
  await refused(w, 'logins', 'swarmbox-agent-auth', [['bad_agent', 'start', '../x'], ['bad_code', 'code', 'demo', { code: 'a\nb' }], ['bad_code', 'code', 'demo'], ['bad_key', 'api_key', 'demo', { key: '' }], ['bad_env', 'api_key', 'demo', { key: 'k', variable: 'a b' }],
    ['invalid_url', 'endpoint', 'demo', { url: 'file:///etc', model: 'm' }], ['bad_model_name', 'endpoint', 'demo', { url: 'http://a', model: '' }]]);
  fs.writeFileSync(`${w.p.file('swarmbox-agent-auth')}.no`, '');
  assert.equal((await w.api.refuses('logins', 'code', 'demo', { code: 'abc' })).code, 'connect_not_waiting');
  assert.equal((await w.api.refuses('logins', 'start', 'demo')).code, 'connect_failed');
  assert.equal((await w.api.does('logins', 'cancel', 'demo')).job, null, 'nothing to cancel is no failure');
});

test('models: read where the addon is installed, changes checked first, one job at a time', async (t) => {
  const w = await world(t, {
    'swarmbox-models': `case "$1" in status) ${say({ model: 'small', models: [{ name: 'small' }, { name: 'big' }] })};; search|files) ${say({ found: true })};; params) [ "$2" = big ] || [ "$2" = --headroom ] || { echo 'swarmbox-models: unknown model' >&2; exit 1; }; ${say({ plan: 1 })};; use) [ "$3" != nope ] || { echo 'swarmbox-models: no such model' >&2; exit 1; };; stop) echo 'swarmbox-models: not running' >&2; exit 1;; *) echo 'swarmbox-models: ready' >&2;; esac`,
    'swarmbox-addon': `[ "$1" = prepare ] || echo "$(dirname "$0")/swarmbox-models"`,
  });
  const P = 'swarmbox-models';
  assert.equal((await w.api.group('models')).model, 'small');
  assert.deepEqual(await w.api.group('models/search?q=qwen'), { found: true });
  assert.equal((await w.api.wrong('models/files?repository=qwen')).code, 'bad_model_search');
  await refused(w, 'models', P, [['bad_model_ref', 'add', 'a b'], ['bad_model_name', 'add', 'https://x/y.gguf', { name: '../x' }], ['bad_engine_backend', 'engine_update', 'other'], ['bad_engine_version', 'engine_update', 'basalt', { version: '-x' }],
    ['bad_model_params', 'use', null, {}], ['bad_model_params', 'use', null, { model: 'a b' }], ['bad_model_params', 'headroom', null, { mb: -1 }], ['bad_model_params', 'parameters', 'big', { color: 'red' }], ['bad_model_params', 'parameters', 'big', {}]]);
  assert.equal((await w.api.refuses('models', 'fetch', 'other')).code, 'unknown_model');
  assert.equal((await w.api.refuses('models', 'remove', 'small')).code, 'model_in_use');
  assert.equal((await w.api.refuses('models', 'parameters', 'none', { context: 8192 })).code, 'unknown_model');
  assert.equal((await w.api.refuses('models', 'use', null, { model: 'nope' })).code, 'bad_model_params');
  assert.equal((await w.api.refuses('models', 'unload')).code, 'model_unload_failed');
  const from = w.p.calls(P).length;
  assert.equal((await w.api.work('models', 'add', 'https://hf.co/a/b/x.gguf', { name: 'x' })).message, 'ready');
  await w.api.work('models', 'fetch', 'big');
  await w.api.work('models', 'engine_update', 'basalt', { version: 'v2' });
  await w.api.does('models', 'engine_reset', 'llamacpp');
  assert.equal((await w.api.does('models', 'use', null, { model: 'big', device: null })).result.model, 'small');
  await w.api.does('models', 'headroom', null, { mb: null });
  assert.deepEqual((await w.api.does('models', 'parameters', 'big', { context: 8192, kv: null })).result, { plan: 1 });
  await w.api.does('models', 'parameters_reset', 'big');
  assert.deepEqual(w.p.calls(P).slice(from).filter((c) => c !== 'status --json'), ['add --name x -- https://hf.co/a/b/x.gguf', 'fetch big', 'engine update --backend basalt --progress-json --version v2', 'engine reset --backend llamacpp',
    'use --model big --device host', 'params --headroom auto', 'params big --set context=8192 --set kv=auto', 'params big --reset']);
  assert.ok(w.p.calls('swarmbox-addon').includes('prepare'), 'the agents hear of the new model');
});

test('models: without the addon nothing is changed', async (t) => {
  const w = await world(t, { 'swarmbox-addon': 'exit 1' });
  assert.deepEqual(await w.api.group('models'), { available: false });
  assert.equal((await w.api.refuses('models', 'unload')).code, 'models_not_installed');
});

const MCP = `case $1 in add|edit|secret) cat > "$0.stdin";; esac; case $1 in test) ${say({ ok: false, tools: [], message: 'no answer' })}; exit 1;; logout) ${say({ ok: false, error: 'not_found', message: 'no server' })}; exit 1;; enable) ${say({ ok: false, error: 'bad_url', message: 'bad' })}; exit 2;; *) ${say({ ok: true, name: 'notion' })};; esac`;
test('mcp: configs and secrets by standard input, a test that failed is an answer, and the words of the program for the rest', async (t) => {
  const w = await world(t, { 'swarmbox-mcp': MCP });
  const typed = () => fs.readFileSync(`${w.p.file('swarmbox-mcp')}.stdin`, 'utf8');
  assert.equal((await w.api.group('mcp')).ok, true);
  await w.api.does('mcp', 'add', 'notion', { config: { url: 'https://a' }, secrets: { KEY: 'sss' }, replace: true });
  assert.deepEqual(JSON.parse(typed()), { config: { url: 'https://a' }, secrets: { KEY: 'sss' }, replace: true });
  await w.api.does('mcp', 'secret', 'notion', { key: 'KEY', value: 'abc' });
  assert.equal(typed(), 'abc\n');
  await w.api.does('mcp', 'secret', 'notion', { key: 'KEY', value: null });
  assert.deepEqual((await w.api.does('mcp', 'test', 'notion')).result, { ok: false, tools: [], message: 'no answer' });
  assert.deepEqual([(await w.api.refuses('mcp', 'logout', 'notion')).code, (await w.api.refuses('mcp', 'enable', 'notion')).code], ['not_found', 'mcp_bad_url']);
  await w.api.does('mcp', 'login', 'notion', { return_to: 'https://box.example.com/mcp/back' });
  await w.api.does('mcp', 'login_finish', null, { state: 'abcdefgh1', code: '-x', issuer: 'https://i' });
  await w.api.does('mcp', 'login_finish', null, { state: 'abcdefgh1', error: 'access_denied', error_description: 'no' });
  await w.api.group('mcp/probe?url=https%3A%2F%2Fa.example%2Fmcp');
  assert.deepEqual(w.p.calls('swarmbox-mcp').filter((c) => /^(login|probe|secret)/.test(c)), ['secret notion KEY --json', 'secret notion KEY --unset --json', 'login notion --redirect-uri https://box.example.com/mcp/back --json',
    'login-finish --state=abcdefgh1 --code=-x --iss=https://i --json', 'login-finish --state=abcdefgh1 --error=access_denied --error-description=no --json', 'probe --url=https://a.example/mcp --json']);
  await refused(w, 'mcp', 'swarmbox-mcp', [['bad_name', 'add', 'A B', { config: {} }], ['bad_config', 'add', 'a', {}], ['bad_secret', 'secret', 'a', { key: '1x', value: 'v' }], ['bad_secret', 'secret', 'a', { key: 'K', value: 'a\nb' }], ['bad_secret', 'secret', 'a', { key: 'K' }],
    ['bad_origin', 'login', 'a', { return_to: 'javascript:x' }], ['bad_state', 'login_finish', null, { state: 'x' }]]);
  assert.deepEqual([(await w.api.wrong('mcp/registry?q=a')).code, (await w.api.wrong('mcp/probe?url=ftp://a')).code], ['mcp_bad_query', 'mcp_bad_url']);
});

test('mcp: the registry is searched once for the same words, and says when it does not answer', async (t) => {
  let asked = 0;
  const server = http.createServer((req, res) => { asked += 1; const own = req.url.includes('io.github'); res.end(JSON.stringify({ servers: own ? [] : [{ server: { name: 'com.linear/mcp', description: 'Linear', remotes: [{ type: 'streamable-http', url: 'https://mcp.linear.com' }] } }] })); });
  await new Promise((ok) => { server.listen(0, '127.0.0.1', ok); });
  t.after(() => server.close());
  const w = await world(t, {}, { env: { SWARMBOX_MCP_REGISTRY_URL: `http://127.0.0.1:${server.address().port}/` } });
  const found = await w.api.group('mcp/registry?q=linear');
  assert.deepEqual([found.items[0].name, found.items[0].verified, found.items[0].own], ['com.linear/mcp', true, true]);
  await w.api.group('mcp/registry?q=linear');
  assert.equal(asked, 2, 'its two questions, once');
  server.close();
  server.closeAllConnections();
  assert.equal((await w.api.wrong('mcp/registry?q=other')).code, 'mcp_registry_unavailable');
});

test('browser: its state and tabs, starting it to open one, and its settings', async (t) => {
  const did = [];
  const chromium = http.createServer((req, res) => {
    did.push(`${req.method} ${req.url}`);
    if (req.url.startsWith('/json/close/gone')) { res.statusCode = 404; res.end(); return; }
    const tab = { id: 'ABCDEF0123', type: 'page', title: 'Shop', url: 'https://shop.example/', webSocketDebuggerUrl: 'ws://x' };
    res.end(JSON.stringify(req.url === '/json/list' ? [tab, { id: 'WORKER0123', type: 'service_worker' }] : tab));
  });
  await new Promise((ok) => { chromium.listen(0, '127.0.0.1', ok); });
  t.after(() => { chromium.close(); chromium.closeAllConnections(); });
  const w = await world(t, { 'swarmbox-browser': `case $1 in status) if [ -f "$0.up" ]; then up=true; else up=false; fi; echo "{\\"mode\\": \\"shared\\", \\"running\\": $up, \\"idleMinutes\\": 15, \\"port\\": ${chromium.address().port}, \\"journal\\": \\"$0.journal\\"}";; start) : > "$0.up";; stop) rm -f "$0.up";; mode) exit 1;; esac` });
  assert.deepEqual([(await w.api.group('browser')).running, did.length], [false, 0]);
  assert.deepEqual((await w.api.does('browser', 'open_tab', 'https://shop.example')).result, { tab: { id: 'ABCDEF0123', title: 'Shop', url: 'https://shop.example/' } });
  assert.deepEqual(did, [`PUT /json/new?${encodeURIComponent('https://shop.example/')}`]);
  assert.equal((await w.api.group('browser')).tabs.length, 1, 'a worker is no tab');
  await w.api.does('browser', 'close_tab', 'ABCDEF0123');
  assert.equal((await w.api.refuses('browser', 'close_tab', 'gone-0123')).code, 'tab_close_failed');
  await w.api.does('browser', 'settings', null, { idle_minutes: 0, profile: 'kept' });
  assert.equal((await w.api.refuses('browser', 'mode', 'isolated')).code, 'browser_mode_failed');
  fs.writeFileSync(`${w.p.file('swarmbox-browser')}.journal`, '{"at": 1, "tool": "click"}\nbroken\n{"at": 5, "tool": "navigate"}\n');
  assert.deepEqual((await w.api.group('browser/activity?since=1')).steps, [{ at: 5, tool: 'navigate' }]);
  assert.equal((await w.api.does('browser', 'stop')).result.running, false);
  assert.equal((await w.api.refuses('browser', 'close_tab', 'ABCDEF0123')).code, 'browser_not_running');
  assert.deepEqual(w.p.calls('swarmbox-browser').filter((c) => !c.startsWith('status')), ['start', 'set idle-minutes 0', 'set profile kept', 'mode isolated', 'stop']);
  await refused(w, 'browser', 'swarmbox-browser', [['bad_mode', 'mode', 'other'], ['bad_url', 'open_tab', 'file:///etc/passwd'], ['bad_url', 'open_tab', 'nothing'], ['bad_target', 'close_tab', '../x'], ['bad_idle_minutes', 'settings', null, { idle_minutes: 1.5 }], ['bad_profile', 'settings', null, { profile: 'x' }], ['no_setting', 'settings']]);
});

test('box: how it is, its verbs through the warden with the reason of each refusal, and what is said of updates', async (t) => {
  const w = await world(t, { 'swarmbox-box': `case $1 in status) ${say({ version: '5.0.0' })};; check) [ "$3" = --force ] && exit 1; ${say({ latest: '5.1.0', newer: true })};; reset) exit 3;; release) exit 4;; update) echo 'swarmbox-box: unchanged: the newest already' >&2;; *) echo 'swarmbox-box: going down' >&2;; esac` });
  const now = await w.api.group('box');
  assert.deepEqual([now.version, now.updates, now.run.length > 8], ['5.0.0', { auto: true, skip: null }, true]);
  await w.api.group('box?fresh=1');
  assert.equal((await w.api.group('box/updates')).newer, true);
  assert.deepEqual((await w.api.does('box', 'updates', null, { auto: false, skip: '5.1.0' })).result.settings, { auto: false, skip: '5.1.0' });
  assert.deepEqual((await w.api.does('box', 'updates', null, { skip: null })).result.settings, { auto: false, skip: null });
  assert.deepEqual([(await w.api.does('box', 'check')).result.error, (await w.api.group('box')).updates.auto], ['the check failed', false]);
  assert.deepEqual([(await w.api.work('box', 'reset')).problem.code, (await w.api.work('box', 'release')).problem.code], ['box_no_warden', 'box_busy']);
  assert.deepEqual([(await w.api.work('box', 'update')).result, (await w.api.work('box', 'restart')).result], [{ unchanged: true }, { unchanged: false }]);
  await w.api.work('box', 'rebuild', null, { from: '/home/agent/swarmbox', no_cache: true });
  assert.deepEqual(w.p.calls('swarmbox-box').filter((c) => !c.startsWith('check')), ['status --json --cached', 'status --json', 'status --json --cached', 'reset', 'release', 'update', 'restart', 'rebuild --from /home/agent/swarmbox --no-cache']);
  await refused(w, 'box', 'swarmbox-box', [['bad_box_path', 'rebuild', null, { from: '--privileged' }], ['bad_box_path', 'rebuild', null, { from: 'a\nb' }], ['bad_update_prefs', 'updates'], ['bad_update_prefs', 'updates', null, { auto: 'yes' }], ['bad_update_prefs', 'updates', null, { skip: 'newest' }]]);
});

test('box: what it says about itself, with what is not well and its public key only', async (t) => {
  const w = await world(t, {}, { make: ({ dir, home }) => {
    fs.mkdirSync(path.join(home, '.ssh'));
    fs.writeFileSync(path.join(home, '.ssh', 'id_rsa.pub'), 'ssh-rsa AAAA box\n');
    fs.mkdirSync(path.join(dir, 'state', 'swarmbox'), { recursive: true });
    fs.writeFileSync(path.join(dir, 'state', 'swarmbox', 'health'), 'one thing\n\n another \n');
  } });
  const { health, public_key: key } = await w.api.group('box/about');
  assert.deepEqual([health, key], [['one thing', 'another'], 'ssh-rsa AAAA box']);
});

test('usage: what is asked becomes one report, and what makes no sense runs nothing', async (t) => {
  const w = await world(t, { 'swarmbox-usage': `case "$*" in *--worktree*) echo 'swarmbox-usage: broken' >&2; exit 1;; *) ${say({ rows: [1] })};; esac` });
  assert.deepEqual(await w.api.group('usage'), { available: true, rows: [1] });
  await w.api.group('usage?since=7d&by=model&days=7');
  await w.api.group(`usage?since=${encodeURIComponent('2026-12-01T00:00:00-03:00')}`);
  assert.deepEqual(w.p.calls('swarmbox-usage'), ['', ' --since 7d --compare-days 7', ' --since 2026-12-01T00:00:00-03:00'].map((more, i) => `--json --timeline --timeline-by agent --by ${i === 1 ? 'model' : 'worktree'}${more}`));
  for (const q of ['since=yesterday', 'since=2026-13-01T00:00:00Z', 'by=color', 'days=7', 'since=7d&days=0', 'folder=--json', 'folder=a%00b']) assert.equal((await w.api.wrong(`usage?${q}`)).code, 'bad_usage_query', q);
  assert.equal(w.p.calls('swarmbox-usage').length, 3);
  assert.equal((await w.api.wrong('usage?folder=/x')).code, 'usage_failed');
  fs.writeFileSync(w.p.file('swarmbox-usage'), '#!/bin/sh\nprintf \'{"rows": ["%0900000d"]}\' 1\n'); // all time, hour by hour
  assert.equal((await w.api.group('usage?since=30d')).rows[0].length, 900000);
});

test('who listens hears that a group changed, with the request that changed it', async (t) => {
  const w = await world(t, { 'swarmbox-agent-auth': LOGINS });
  const events = await w.api.listen();
  events.events();
  const body = ask({ action: 'start', target: 'demo', args: {} });
  await w.api.post('/v1/logins/actions', body);
  await events.until((h) => h.op === 'events');
  assert.deepEqual(events.told.map((e) => [e.type, e.data, e.request_id]), [['group.changed', { group: 'logins' }, body.request.id]]);
  events.close();
});

test('addons: whether they are whole, and what who writes one asks for, in the words of the program', async (t) => {
  const w = await world(t, { 'swarmbox-addon': `case $1 in doctor) echo 'swarmbox-addon doctor: t3 needs reinstall'; [ "$2" = --fix ];; validate) echo "swarmbox-addon validate: 1 manifest checked, 0 with errors";; use) echo 'swarmbox-addon: 9 is not a version name' >&2; exit 64;; new) echo "made $2";; esac` });
  assert.deepEqual(await w.api.group('addons/check'), { ok: false, text: 't3 needs reinstall' });
  assert.deepEqual(await w.api.group('addons/check?folder=/w/mine'), { ok: true, text: '1 manifest checked, 0 with errors' });
  assert.equal((await w.api.work('addons', 'repair')).state, 'done');
  assert.deepEqual((await w.api.does('addons', 'create', 'mine', { folder: '/w' })).result, { text: 'made mine' });
  assert.deepEqual(await w.api.refuses('addons', 'use', 't3', { version: '9' }).then((e) => [e.code, e.message]), ['bad_request', '9 is not a version name']);
  assert.deepEqual(w.p.calls('swarmbox-addon'), ['doctor', 'validate /w/mine', 'doctor --fix', 'new mine --dir /w', 'use t3 9']);
});

test('stacks: the environment of a project from nothing: what there is, a recipe, and the programs it needs', async (t) => {
  const w = await world(t, { 'swarmbox-stack': `case "$1" in info) ${say({ project: '/p', trusted: false, packages: ['jq'] })};; recipes) printf 'empty      nothing yet\\nnode       Node.js and npm\\n';; add) pwd > "$0.cwd"; echo done >&2;; doctor) ${say({ ok: true, state: 'ready', checks: [] })};; *) echo made >&2;; esac` });
  const at = path.join(w.home, 'shop');
  fs.mkdirSync(at);
  assert.deepEqual(await w.api.group(`stacks/info?folder=${at}`), { path: '/p', trusted: false, packages: ['jq'] });
  assert.deepEqual((await w.api.group('stacks/recipes')).recipes, [{ name: 'empty', about: 'nothing yet' }, { name: 'node', about: 'Node.js and npm' }]);
  assert.equal((await w.api.group('stacks/check')).state, 'ready');
  assert.equal((await w.api.work('stacks', 'init', at, { recipe: 'node' })).message, 'made');
  await w.api.work('stacks', 'add_packages', at, { packages: ['jq', 'gtk+3'], build: false });
  assert.equal(fs.readFileSync(`${w.p.file('swarmbox-stack')}.cwd`, 'utf8').trim(), fs.realpathSync(at));
  await w.api.work('stacks', 'remove_packages', at, { packages: ['jq'] });
  assert.deepEqual(w.p.calls('swarmbox-stack').slice(-3), [`init node ${at}`, 'add jq gtk+3 --no-build', 'remove jq']);
  await refused(w, 'stacks', 'swarmbox-stack', [['bad_request', 'init', '/nowhere/at/all'], ['bad_request', 'init', 'shop'], ['bad_request', 'init', at, { recipe: '--help' }],
    ['bad_request', 'add_packages', at], ['bad_request', 'add_packages', at, { packages: ['--no-build'] }], ['bad_request', 'add_packages', at, { packages: ['a b'] }]]);
});
});
