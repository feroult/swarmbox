// The administration of the box by box-v1 only, with the real programs (box_admin.sh runs it in the box, twice: the box restarts in between).
//   node box_admin.mjs before | after [only]
import { execFileSync } from 'node:child_process';
import { assert, client, doing, fs, path, sleep, until } from '../support/core/kit.mjs';

const [, , part, only = ''] = process.argv;
const { HOME } = process.env;
const again = (f) => async (...a) => { for (let t = Date.now(); ; await sleep(100)) try { return await f(...a); } catch (err) { if (!['ENOENT', 'ECONNREFUSED', 'ECONNRESET'].includes(err.code) || Date.now() - t > 20000) throw err; } };
const api = Object.fromEntries(Object.entries(client('/tmp/swarmbox/core/box.sock')).map(([k, f]) => [k, typeof f === 'function' ? again(f) : f]));
const sh = (...a) => execFileSync(a[0], a.slice(1), { encoding: 'utf8', timeout: 60000 }).trim();
const state = async (group, view = '') => (await api.get(`/v1/${group}${view ? `/${view}` : ''}`)).state;
const act = (group, action, target = null, args = {}) => api.post(`/v1/${group}/actions`, { ...doing(action), target, args });
const refused = (code, p) => assert.rejects(p, (err) => String(err.message).includes(code) || assert.fail(err.message));
const job = (id) => api.get(`/v1/jobs/${id}`);
const over = (id, ms = 300000) => until(async () => { const j = await job(id); return j.state !== 'running' && j; }, 'the end of the job', ms);
const set = async (values) => act('settings', 'set', null, { revision: (await state('settings')).revision, values });
const value = async (id) => (await state('settings')).items.find((s) => s.id === id);
const alive = (text) => { try { return sh('pgrep', '-f', text).split('\n').length; } catch (_) { return 0; } };
let failed = 0;
async function step(name, f) {
  if (only && !name.includes(only)) return;
  const t = Date.now();
  try { const note = await f(); console.log('PASS', name, note ? `(${note})` : '', `${Date.now() - t} ms`); } catch (err) { failed += 1; console.log('FAIL', name, String(err.message).slice(0, 700), `${Date.now() - t} ms`); }
}

if (part === 'before') {
  const { capabilities } = await api.get('/v1');
  await step('every group of the box answers', async () => {
    const groups = 'addons logins stacks packages containers storage models mcp browser box settings usage'.split(' ');
    assert.deepEqual(groups.filter((g) => !(g in capabilities)), []);
    const took = await Promise.all(groups.map(async (g) => {
      const t = Date.now();
      // a box inside a box without what a nested Podman needs says why it has none
      await state(g).catch((err) => { if (g !== 'containers' || !/containers_status_failed/.test(err.message)) throw err; });
      return `${g} ${Date.now() - t}`;
    }));
    return took.join(', ');
  });
  await step('a setting reaches the terminals opened after it', async () => {
    await set({ TZ: 'Asia/Tokyo', 'worktrees.when': 'auto' });
    assert.equal((await value('TZ')).from, 'box');
    const open = JSON.parse(sh('swarmbox-tabs', 'open', '--cwd', HOME));
    await sleep(1500);
    sh('swarmbox-tabs', 'send', open.tab, '--input', 'date +zone=%Z{Enter}');
    await until(() => /zone=JST/.test(sh('swarmbox-tabs', 'screen', open.tab)), 'the zone in a terminal', 10000);
    sh('swarmbox-tabs', 'close', open.tab);
  });
  await step('two writers do not undo each other, and what made the box is not changed in it', async () => {
    const { revision } = await state('settings');
    await set({ theme: 'nord' });
    await refused('changed_meanwhile', act('settings', 'set', null, { revision, values: { theme: 'dracula' } }));
    await refused('set_on_the_host', set({ WEB_PORT: 9000 }));
    assert.equal((await value('theme')).value, 'nord');
  });
  await step('auto-approve starts the Chat engine again, and back to the host', async () => {
    const pid = () => sh('pgrep', '-fo', 'chat/main.mjs');
    const was = pid();
    const o = await set({ YOLO: false });
    assert.deepEqual(o.result.failed, []);
    await until(() => { try { return pid() !== was; } catch (_) { return false; } }, 'the engine', 10000);
    await set({ YOLO: null });
    assert.equal((await value('YOLO')).from === 'box', false);
  });
  await step('an MCP server is added, tested, given a secret that is never read, and removed', async () => {
    await act('mcp', 'add', 'here', { config: { command: 'cat', args: [], env: { TOKEN: '${secret:TOKEN}' } }, secrets: { TOKEN: 'SECRET-WORD' } }).catch((err) => { throw new Error(`add: ${err.message}`); });
    assert.doesNotMatch(JSON.stringify(await state('mcp')), /SECRET-WORD/);
    assert.match(JSON.stringify(await state('mcp')), /"here"/);
    await act('mcp', 'remove', 'here');
    assert.doesNotMatch(JSON.stringify(await state('mcp')), /"here"/);
  });
  await step('the registry of MCP servers is searched', async () => `${(await state('mcp', 'registry?q=github')).items.length} found`);
  await step('the browser starts, opens a tab and stops', async () => {
    await act('browser', 'mode', 'shared');
    await act('browser', 'start');
    const { tab } = (await act('browser', 'open_tab', 'about:blank')).result;
    assert.ok((await state('browser')).tabs.some((t) => t.id === tab.id));
    await act('browser', 'close_tab', tab.id);
    await act('browser', 'stop');
    assert.equal((await state('browser')).running, false);
  });
  await step('without a warden the box says so', async () => {
    const { job: j } = await act('box', 'restart');
    const o = await over(j.id, 30000);
    assert.deepEqual([o.state, o.problem.code], ['failed', 'box_no_warden']);
  });
  await step('a job goes on while its asker is gone, one at a time in its lane, and every step of it is told', async () => {
    const c = (await api.get('/v1/events')).cursor;
    const { job: j } = await act('addons', 'install', 'opencode');
    const o = await over(j.id);
    assert.equal(o.state, 'done', JSON.stringify(o.problem));
    const events = await until(async () => { const l = (await api.get(`/v1/events?after=${c}`)).events; return l.some((e) => e.type === 'group.changed' && e.data.group === 'addons') && l; }, 'the group to be told as changed');
    const mine = events.filter((e) => e.type.startsWith('job.') && e.data.job === j.id).map((e) => e.type);
    assert.deepEqual([mine[0], mine.at(-1)], ['job.started', 'job.ended']);
  });
  await step('a job that the core left is told as cut, its program is stopped, and it can be asked again', async () => {
    await act('addons', 'remove', 'grok').then((o) => o.job && over(o.job.id));
    const { job: j } = await act('addons', 'install', 'grok');
    await until(() => alive('swarmbox-addon install grok') > 0, 'the installer', 10000);
    sh('pkill', '-KILL', '-f', 'core/main.mjs'); // of this test's own box
    const o = await over(j.id, 30000);
    assert.deepEqual([o.state, o.problem.code], ['failed', 'interrupted']);
    await until(() => alive('swarmbox-addon install grok') === 0, 'the installer to end', 10000);
    const { job: k } = await act('addons', 'install', 'grok');
    const done = await over(k.id);
    assert.equal(done.state, 'done', JSON.stringify(done.problem));
    assert.ok((await state('addons')).addons.find((a) => a.name === 'grok').installed);
  });
  await step('a job is running when the box goes', async () => {
    await act('addons', 'remove', 'grok').then((o) => o.job && over(o.job.id));
    const { job: j } = await act('addons', 'install', 'grok');
    fs.writeFileSync(path.join(HOME, 'lab', 'job'), j.id);
  });
} else {
  await step('after the box restarted the job is told as cut, and the settings are the ones chosen', async () => {
    const o = await over(fs.readFileSync(path.join(HOME, 'lab', 'job'), 'utf8'), 30000);
    assert.deepEqual([o.state, o.problem && o.problem.code], ['failed', 'interrupted']);
    assert.deepEqual([(await value('TZ')).value, (await value('theme')).value, (await value('worktrees.when')).value], ['Asia/Tokyo', 'nord', 'auto']);
  });
  await step('a login shell and the services have the values', async () => {
    assert.equal(sh('bash', '-lic', 'echo $TZ').split('\n').pop(), 'Asia/Tokyo');
  });
}
console.log(failed ? `${failed} FAILED` : 'ALL PASS');
process.exit(failed ? 1 : 0);
