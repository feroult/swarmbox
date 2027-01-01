// What the bridge uses of T3 Code that T3 did not make for others, on the real program with an agent of ours: no box, no model, no login (t3_api.sh). To be
// run before another VERSION in container/addons/t3/addon.conf.
import { execFileSync } from 'node:child_process';
import { randomBytes, randomUUID } from 'node:crypto';
import net from 'node:net';
import readline from 'node:readline';
import { DatabaseSync } from 'node:sqlite';
import { fileURLToPath } from 'node:url';
import { LEAVES_MS } from '../../container/t3/acp.mjs';
import { said as spoken } from '../../container/t3/said.mjs';
import { images, picked, pickOptions } from '../../container/t3/shape.mjs';
import { checkpointsOf } from '../../container/t3/rescue.mjs';
import { T3, WAYS } from '../../container/t3/t3.mjs';
import { written } from '../../container/t3/writes.mjs';
import { assert, fs, path, sleep, until } from '../support/api/kit.mjs';

const ME = fileURLToPath(import.meta.url);
if (process.argv[3] === 'agent') { await agent(process.argv[2]); } else await main(process.argv[2]);

/** The agent T3 starts: it says where it works, and takes a while when it is asked to. */
async function agent(log) {
  const out = (o) => process.stdout.write(`${JSON.stringify({ jsonrpc: '2.0', ...o })}\n`);
  const cwd = new Map();
  let n = 0;
  let model = 'one';
  const picks = {};
  readline.createInterface({ input: process.stdin }).on('line', (l) => {
    const { id, method, params: p = {} } = JSON.parse(l);
    if (!method) return;
    fs.appendFileSync(log, `${JSON.stringify([process.env.T3CODE_THREAD_ID || null, method, p.cwd || null, Date.now(), ...(method === 'session/prompt' ? [p.prompt] : [])])}\n`);
    const up = (update) => out({ method: 'session/update', params: { sessionId: p.sessionId, update } });
    if (method === 'session/set_config_option') { const [k, v] = picked(p.configId, p.value) || []; if (k) picks[k] = v; else model = p.value; }
    const options = { configOptions: [{ configId: 'model', name: 'Agent', category: 'model', type: 'select', currentValue: model, options: [{ value: 'one', name: 'One' }, { value: 'two', name: 'Two' }] }, ...pickOptions(model === 'one' ? { runs: [{ id: 'default', name: 'Small' }, { id: 'big', name: 'Big' }], efforts: ['low', 'high'] } : { efforts: ['max'] })] };
    let result = {};
    if (method === 'initialize') result = { protocolVersion: 2, info: { name: 'probe', title: 'Probe', version: '1' }, capabilities: { session: { prompt: { image: {} } } } };
    if (method === 'session/new') { const sessionId = `s-${process.pid}-${(n += 1)}`; cwd.set(sessionId, p.cwd); result = { sessionId, ...options }; }
    if (method === 'session/resume') { cwd.set(p.sessionId, p.cwd); result = options; }
    if (method === 'session/set_config_option') result = options;
    if (method === 'session/list') result = { sessions: [] };
    if (id !== undefined) out({ id, result });
    if (method === 'session/new') out({ method: 'session/update', params: { sessionId: result.sessionId, update: { sessionUpdate: 'available_commands_update', availableCommands: [{ name: 'compact', description: 'Shorten it' }] } } });
    if (method !== 'session/prompt') return;
    const own = process.env.T3CODE_THREAD_ID ? null : written(p.prompt.map((b) => b.text || '').join('\n'));
    const slow = p.prompt.some((b) => /slowly/.test(b.text || ''));
    setImmediate(() => { up({ sessionUpdate: 'user_message', messageId: `u-${Date.now()}`, content: p.prompt }); up({ sessionUpdate: 'state_update', state: 'running' }); });
    setTimeout(() => {
      up({ sessionUpdate: 'agent_message', messageId: `m-${Date.now()}`, content: [{ type: 'text', text: own || `${Object.values(picks).some(Boolean) ? `With ${picks.runs} ${picks.effort} ` : ''}I work in ${cwd.get(p.sessionId)}` }] });
      up({ sessionUpdate: 'state_update', state: 'idle', stopReason: 'end_turn' });
      up({ sessionUpdate: 'usage_update', used: 21400, size: 200000, cost: { amount: 0.12, currency: 'USD' } }); // also between two turns
    }, slow ? 4000 : 50);
  });
}

async function main(bin) {
  const dir = fs.mkdtempSync('/tmp/swarmbox-test-t3.');
  const [repo, wt, log, worktrees] = ['repo', 'wt', 'asked', 'worktrees'].map((x) => path.join(dir, x));
  const env = { PATH: process.env.PATH, HOME: dir, LANG: 'C.UTF-8', GIT_AUTHOR_NAME: 't', GIT_AUTHOR_EMAIL: 't@t', GIT_COMMITTER_NAME: 't', GIT_COMMITTER_EMAIL: 't@t' };
  const git = (...a) => execFileSync('git', a, { env, encoding: 'utf8' }).trim();
  git('init', '-q', '-b', 'main', repo);
  git('-C', repo, 'commit', '-q', '--allow-empty', '-m', 'one');
  git('-C', repo, 'branch', 'develop');
  git('-C', repo, 'worktree', 'add', '-q', '-b', 'sb/wt-1', wt);
  const port = await new Promise((ok) => { const s = net.createServer().listen(0, '127.0.0.1', () => { const { port: p } = s.address(); s.close(() => ok(p)); }); });
  const t3 = new T3({ bin, dir: path.join(dir, 't3'), socketPath: 'x', port, env, log: (l) => console.log('LOG', l) });
  t3.configure('x', worktrees);
  const home = path.join(dir, 'mine');
  fs.mkdirSync(home);
  const file = path.join(t3.home, 'userdata', 'settings.json');
  const settings = JSON.parse(fs.readFileSync(file, 'utf8'));
  settings.providerInstances.swarmbox.config.commandArgs = [ME, log, 'agent'];
  fs.writeFileSync(file, JSON.stringify(settings));
  let failed = 0;
  const step = async (name, f) => { const at = Date.now(); try { await f(); console.log('PASS', name, `${Date.now() - at} ms`); } catch (err) { failed += 1; console.log('FAIL', name, String(err.stack).slice(0, 900)); } };
  const threads = new Map();
  const firsts = new Map(); // when each was told first
  const start = (words, title, person) => until(() => t3.start({ folder: repo, owner: '', model: 'one', title, words, person }).catch(() => null), 'a thread', 30000);
  const show = async (id) => JSON.parse(await t3.run(['thread', 'show', id, '--json']));
  const said = (id, what) => until(async () => { const s = await show(id); return s.thread.activeRunId === null && what.test(s.messages.at(-1)?.text || '') && s; }, `${what}`, 20000);
  const heard = (x, what) => fs.readFileSync(log, 'utf8').trim().split('\n').map((l) => JSON.parse(l)).filter(([thread, m]) => thread === x && m === what);
  const branches = () => git('-C', repo, 'branch', '--format=%(refname:short)').split('\n');
  const placed = (id, at) => until(() => t3.place(id, at).then(() => true, () => false), 'the folder', 15000);
  try {
    const at = Date.now();
    await t3.welcome(home);
    console.log('its first project took', Date.now() - at, 'ms');
    t3.serve();
    t3.follow((x) => { const had = threads.get(x.id); if (!firsts.has(x.id)) firsts.set(x.id, Date.now()); threads.set(x.id, { ...x, heard: Date.now(), since: had && JSON.stringify(had.way) === JSON.stringify(x.way) ? had.since : Date.now() }); });
    await until(() => threads.size || t3.server.ws, 'T3', 30000);
    await step('a new T3 has the home folder to begin in', () => until(() => t3.server.projects.has(home), 'the project'));
    const id = await start('slowly', 'First');
    await step('a folder is refused during a turn, which goes on to its end', async () => {
      await until(() => fs.existsSync(log) && fs.readFileSync(log, 'utf8').includes(`"${id}","session/prompt"`), 'the turn');
      await sleep(300);
      await assert.rejects(t3.place(id, { folder: wt, branch: 'sb/wt-1', base: 'develop' }));
      await said(id, new RegExp(`I work in ${repo}$`));
    });
    await step('between two turns the thread moves to the worktree, and the same session goes on there', async () => {
      await placed(id, { folder: wt, branch: 'sb/wt-1', base: 'develop' });
      assert.equal(await t3.send(id, 'and now'), true);
      await said(id, new RegExp(`I work in ${wt}$`));
      const mine = fs.readFileSync(log, 'utf8').trim().split('\n').map((l) => JSON.parse(l)).filter(([thread]) => thread === id);
      assert.deepEqual(mine.filter(([, m]) => /new|resume/.test(m)).map((x) => x.slice(0, 3)), [[id, 'session/new', repo], [id, 'session/resume', wt]]);
    });
    await step('a name is told both ways, with numbers that grow', async () => {
      const n = await t3.rename(id, 'Second');
      const x = await until(() => threads.get(id)?.title === 'Second' && threads.get(id), 'the name');
      assert.ok(x.sequence >= n, `${x.sequence} ${n}`);
    });
    await step('another agent chosen is told, and the one it had is put back, also during a turn', async () => {
      const pick = (model) => t3.server.dispatch('thread.model-selection.set', { threadId: id, modelSelection: { instanceId: 'swarmbox', model } });
      const is = (model) => until(() => threads.get(id)?.chosen.model === model, `the agent ${model}`);
      await pick('two');
      await is('two');
      await t3.choose(id, 'one');
      await is('one');
      await t3.send(id, 'slowly');
      await until(() => fs.readFileSync(log, 'utf8').trim().split('\n').filter((l) => l.includes(`"${id}","session/prompt"`)).length === 3, 'the turn');
      await pick('two');
      await is('two');
      await t3.choose(id, 'one');
      await is('one');
      await said(id, /I work in /);
    });
    await step('T3 has the model and the effort of each agent apart, and those of a thread reach the agent and are of no other thread', async () => {
      const kept = path.join(t3.home, 'caches');
      const levels = () => { const f = fs.readdirSync(kept).find((x) => x.startsWith('acp-model-options')); return Object.fromEntries(Object.entries(JSON.parse(fs.readFileSync(path.join(kept, f), 'utf8')).models).map(([k, all]) => [k, all.map((o) => [o.id, o.currentValue, ...o.options.map((x) => x.id)])])); };
      await t3.choose(id, 'one', { runs: 'default', effort: 'high' });
      await until(() => threads.get(id).chosen.effort === 'high', 'the effort');
      assert.deepEqual(threads.get(id).chosen, { model: 'one', runs: 'default', mode: null, effort: 'high' });
      await t3.send(id, 'think');
      await said(id, /^With default high I work/);
      assert.deepEqual(levels(), { one: [['agent_model', 'unset', 'unset', 'default', 'big'], ['effort', 'default', 'default', 'low', 'high']], two: [['effort', 'default', 'default', 'max']] });
      await t3.choose(id, 'one', null);
      await until(() => threads.get(id).chosen.effort === null, 'no effort');
    });
    await step('T3 has how full the memory of a thread is and what it costs, and the commands of the agents', async () => {
      const usage = () => { const db = new DatabaseSync(path.join(t3.home, 'userdata', 'statev2.sqlite'), { readOnly: true }); try { return db.prepare('SELECT payload_json AS p FROM orchestration_v2_projection_provider_threads WHERE thread_id = ?').all(id).map(({ p }) => JSON.parse(p).contextUsage).find(Boolean); } finally { db.close(); } };
      assert.deepEqual(await until(usage, 'the context'), { usedTokens: 21400, maxTokens: 200000, cost: { amount: 0.12, currency: 'USD' } });
      const { providers } = await t3.server.ask('server.getConfig', 'its agents', {});
      assert.deepEqual(providers.find((p) => p.instanceId === 'swarmbox').slashCommands, [{ name: 'compact', description: 'Shorten it' }]);
    });
    await step('Permissions and Plan are told before the message that comes with them, a new thread too, and the bridge sets both', async () => {
      const way = (x, access, plan) => until(() => { const w = threads.get(x)?.way; return w && w.access === access && w.plan === plan && threads.get(x); }, `${access} ${plan}`);
      const { threadId } = await t3.server.ask('orchestration.launchThread', 'a new thread', {
        commandId: randomUUID(), creationSource: 'web', projectId: t3.server.projects.get(repo), title: 'Asks', modelSelection: { instanceId: 'swarmbox', model: 'one', options: [{ id: 'plan', value: 'on' }] }, runtimeMode: 'approval-required', interactionMode: 'default',
        workspaceStrategy: { type: 'root' }, initialMessage: { messageId: randomUUID(), text: 'hello', attachments: [] },
      });
      const first = await way(threadId, 'approval-required', true);
      await said(threadId, /I work in/);
      const gaps = [heard(threadId, 'session/prompt')[0][3] - firsts.get(threadId)];
      assert.ok(first);
      const n = await t3.choose(threadId, 'one', null, { access: 'auto', plan: false });
      assert.ok((await way(threadId, 'auto', false)).sequence >= n);
      for (const access of ['approval-required', 'full-access']) {
        const had = heard(threadId, 'session/prompt').length;
        t3.server.dispatch('thread.runtime-mode.set', { threadId, runtimeMode: access });
        await t3.send(threadId, `as ${access}`, { person: true });
        const x = await way(threadId, access, false);
        const prompt = await until(() => heard(threadId, 'session/prompt')[had], 'the message');
        gaps.push(prompt[3] - x.since);
        await said(threadId, /I work in/);
      }
      console.log('told before the message, ms:', gaps.join(' '));
      assert.ok(gaps.every((ms) => ms >= 0), String(gaps));
    });
    await step('a picture of the box is in the message, whose words the bridge knows again, in a new thread too', async () => {
      const pictures = [{ mime: 'image/png', data: 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==' }];
      const large = [{ mime: 'image/png', data: Buffer.concat([Buffer.from(pictures[0].data, 'base64'), randomBytes(3 << 20)]).toString('base64') }];
      const it = await t3.start({ folder: repo, owner: '', model: 'one', title: 'Drawn', words: 'look at this', person: true, pictures });
      await said(it, /I work in/);
      assert.equal(await t3.send(it, 'and this', { person: true, pictures: large }), true);
      const prompts = await until(() => { const l = heard(it, 'session/prompt').map((x) => x[4]); return l.length === 2 && l; }, 'both');
      assert.deepEqual(prompts.map((p) => spoken(p)), ['look at this', 'and this']);
      assert.ok(images(prompts[0])[0].data === pictures[0].data && images(prompts[1])[0].data === large[0].data, 'the same bytes');
      await said(it, /I work in/);
    });
    await step('back at an earlier message, the next one brings what was said before it', async () => {
      const it = await t3.start({ folder: repo, owner: '', model: 'one', title: 'Back', words: 'the first', person: true });
      await said(it, /I work in/);
      await t3.send(it, 'the second', { person: true });
      await until(() => heard(it, 'session/prompt').length === 2, 'the second');
      await said(it, /I work in/);
      const db = new DatabaseSync(path.join(t3.home, 'userdata', 'statev2.sqlite'), { readOnly: true });
      const points = () => db.prepare('SELECT payload_json AS p FROM orchestration_v2_projection_checkpoints WHERE thread_id = ?').all(it).map(({ p }) => JSON.parse(p));
      const point = await until(() => points().length === 3 && points().find((p) => p.ordinalWithinScope === 1), 'the points');
      db.close();
      await t3.server.dispatch('checkpoint.rollback', { threadId: it, scopeId: point.scopeId, checkpointId: point.id, restoreFiles: false });
      await sleep(1000);
      await t3.send(it, 'another second', { person: true });
      const [, , third] = await until(() => { const l = heard(it, 'session/prompt').map((x) => x[4]); return l.length === 3 && l; }, 'the third');
      assert.equal(spoken(third), 'another second');
      assert.match(spoken(third, 'before'), /^another second\n\n\[what was said before, in this conversation\]\nPerson: the first\n\nAgent: I work in [^\n]*$/);
      assert.equal(heard(it, 'session/new').length, 2);
    });
    await step('the branch of a worktree T3 makes is named after the message, before the agent begins; what nobody committed in it is on that branch once T3 removed it', async () => {
      const { threadId } = await t3.server.ask('orchestration.launchThread', 'a new thread', {
        commandId: randomUUID(), creationSource: 'web', projectId: t3.server.projects.get(repo), title: 'Named', modelSelection: { instanceId: 'swarmbox', model: 'one' }, runtimeMode: 'full-access', interactionMode: 'default',
        workspaceStrategy: { type: 'worktree', baseRef: 'develop' }, initialMessage: { messageId: randomUUID(), text: 'Arruma a página de login', attachments: [] },
      });
      const { folder } = await until(() => threads.get(threadId)?.folder && threads.get(threadId), 'the worktree', 20000);
      await said(threadId, /I work in/);
      const branch = 'sb/arruma-a-pagina-de-login';
      assert.deepEqual([git('-C', folder, 'branch', '--show-current'), await t3.made(folder), JSON.stringify(await show(threadId)).includes('Could not rename')], [branch, { base: 'develop' }, false]);
      fs.writeFileSync(path.join(folder, 'work.txt'), 'not committed\n');
      const kept = t3.rescue(threadId, { folder, branch });
      await t3.server.dispatch('thread.delete', { threadId });
      await t3.server.ask('vcs.removeWorktree', 'the worktree', { cwd: repo, path: folder, force: true });
      assert.ok(await kept);
      assert.deepEqual([fs.existsSync(folder), git('-C', repo, 'show', `${branch}:work.txt`), branches().includes(branch)], [false, 'not committed', true]);
      git('-C', repo, 'branch', '-D', branch);
    });
    await step('what T3 kept of the last turn is found by the name of its thread', async () => {
      const refs = git('-C', repo, 'for-each-ref', '--format=%(refname)', checkpointsOf(id)).split('\n');
      assert.ok(refs.some((r) => /\/ordinal\/1$/.test(r)), String(refs));
    });
    await step('a thread goes back to its project', async () => { await placed(id, null); await t3.send(id, 'back'); await said(id, new RegExp(`I work in ${repo}$`)); });
    await step('out of the list and back in it is told, by whoever did it, and an archived thread takes no message', async () => {
      const n = await t3.archive(id);
      const x = await until(() => threads.get(id).left && threads.get(id), 'the archive');
      assert.deepEqual([x.left, x.sequence >= n], ['archived', true]);
      for (const person of [false, true]) await assert.rejects(t3.send(id, 'hello', { person }), /is archived/);
      await assert.rejects(t3.archive(id), /already archived/);
      const back = await t3.unarchive(id);
      assert.ok((await until(() => !threads.get(id).left && threads.get(id), 'the thread back')).sequence >= back);
      await t3.send(id, 'once more');
      await said(id, /I work in /);
    });
    await step('settled is told with numbers that grow, refused during a turn, and a message takes it back', async () => {
      const is = (v) => until(() => threads.get(id)?.settled === v && threads.get(id), `settled ${v}`);
      const n = await t3.settle(id);
      assert.ok((await is(true)).sequence >= n);
      await t3.unsettle(id);
      await is(false);
      await t3.unsettle(id); // it was back already
      for (const person of [false, true]) {
        await t3.settle(id);
        await is(true);
        await t3.send(id, person ? 'quick' : 'slowly', { person });
        await is(false);
        if (!person) await until(() => t3.settle(id).then(() => false, (err) => /still running/.test(err.message)), 'the refusal');
        await said(id, /I work in /);
      }
    });
    await step('an archived thread leaves its worktree, and is back in its project', async () => {
      await placed(id, { folder: wt, branch: 'sb/wt-1', base: 'develop' });
      await t3.archive(id);
      await t3.place(id, null);
      await t3.unarchive(id);
      await t3.send(id, 'where');
      await said(id, new RegExp(`I work in ${repo}$`));
    });
    await step('a thread is born in a worktree that is there, and goes on in its project once its folder is gone', async () => {
      const it = await t3.start({ folder: wt, owner: '', model: 'one', title: 'Born', words: 'hello', person: true, at: { folder: wt, branch: 'sb/wt-1', base: 'develop' } });
      await said(it, new RegExp(`I work in ${wt}$`));
      assert.equal((await until(() => threads.get(it), 'the thread')).folder, wt);
      git('-C', repo, 'worktree', 'remove', '--force', wt);
      await t3.place(it, null);
      await until(() => threads.get(it).folder === null, 'its project');
      await t3.send(it, 'and now', { person: true });
      await said(it, new RegExp(`I work in ${repo}$`));
      git('-C', repo, 'worktree', 'add', '-q', wt, 'sb/wt-1');
    });
    await step('a script of the project runs in a worktree T3 makes, which is where the box has its own, and the agent begins once it is over', async () => {
      const file = path.join(dir, 'script');
      const command = `sleep 1; printf '%s\\n' "$PWD" "$T3CODE_PROJECT_ROOT" "$T3CODE_WORKTREE_PATH" > ${file}`;
      const project = t3.server.projects.get(repo);
      const scripts = [{ id: 'setup', name: 'Setup', command, icon: 'configure', runOnWorktreeCreate: true, async: false }];
      await t3.server.ask('projects.mutate', 'a script', { type: 'project.update', commandId: randomUUID(), projectId: project, scripts });
      const { threadId } = await t3.server.ask('orchestration.launchThread', 'a new thread', {
        commandId: randomUUID(), creationSource: 'web', projectId: project, title: 'Scripted', modelSelection: { instanceId: 'swarmbox', model: 'one' }, runtimeMode: 'full-access', interactionMode: 'default',
        workspaceStrategy: { type: 'worktree', baseRef: 'develop' }, initialMessage: { messageId: randomUUID(), text: 'hello', attachments: [] },
      });
      const { folder } = await until(() => threads.get(threadId)?.folder && threads.get(threadId), 'the worktree', 20000);
      await said(threadId, new RegExp(`I work in ${folder}$`));
      assert.ok(folder.startsWith(`${worktrees}/`), folder);
      assert.deepEqual(fs.readFileSync(file, 'utf8').trim().split('\n'), [folder, repo, folder]);
      const began = fs.readFileSync(log, 'utf8').trim().split('\n').map((l) => JSON.parse(l)).find(([x, m]) => x === threadId && m === 'session/prompt')[3];
      console.log('the agent began', Math.round(began - fs.statSync(file).mtimeMs), 'ms after the script');
      assert.ok(began >= fs.statSync(file).mtimeMs);
      assert.deepEqual(await t3.made(folder), { base: 'develop' });
    });
    await step('T3 begins with the ways of the box, and a choice of the person that T3 does not write down stays', async () => {
      const now = async () => { const o = await t3.server.ask('server.getSettings', 'its settings', {}); return Object.fromEntries(Object.keys(WAYS).map((k) => [k, o[k]])); };
      assert.deepEqual(await now(), WAYS);
      await t3.server.ask('server.updateSettings', 'a setting', { patch: { sidebarAutoSettleAfterDays: 7 } });
      const command = JSON.parse(fs.readFileSync(file, 'utf8')).providerInstances.swarmbox.config.commandArgs;
      t3.configure('y', worktrees);
      const o = JSON.parse(fs.readFileSync(file, 'utf8'));
      o.providerInstances.swarmbox.config.commandArgs = command;
      fs.writeFileSync(file, JSON.stringify(o));
      await sleep(500);
      assert.deepEqual(await now(), { ...WAYS, sidebarAutoSettleAfterDays: 7 });
    });
    await step('archived or deleted during a turn, its agent hears a stop, and the reason comes within the time the bridge waits for it', async () => {
      const heard = (x) => fs.readFileSync(log, 'utf8').trim().split('\n').map((l) => JSON.parse(l)).filter(([thread]) => thread === x);
      const left = { 'thread.archive': 'archived', 'thread.delete': 'deleted' };
      const ids = [];
      for (const type of Object.keys(left)) ids.push([type, await start('slowly', type)]);
      await Promise.all(ids.map(async ([type, it]) => {
        await until(() => heard(it).some(([, m]) => m === 'session/prompt'), 'the turn');
        await t3.server.dispatch(type, { threadId: it });
        const closed = await until(() => heard(it).find(([, m]) => m === 'session/close'), 'the stop');
        const x = await until(() => threads.get(it).left && threads.get(it), left[type]);
        console.log(type, 'told', x.heard - closed[3], 'ms after the stop');
        assert.ok(x.heard - closed[3] < LEAVES_MS / 2);
        await sleep(1500);
        assert.equal(threads.get(it).left, left[type], 'nothing says it is back');
      }));
    });
    await step('what a person wrote in the box is of a person in T3, the first message too; the rest is of an agent', async () => {
      const of = (x) => { const db = new DatabaseSync(path.join(t3.home, 'userdata', 'statev2.sqlite'), { readOnly: true }); try { return db.prepare("SELECT payload_json AS p FROM orchestration_v2_projection_messages WHERE thread_id = ? AND role = 'user' ORDER BY created_at").all(x).map(({ p }) => { const m = JSON.parse(p); return [m.text, m.createdBy]; }); } finally { db.close(); } };
      const mine = await start('hello', 'Mine', true);
      await said(mine, new RegExp(`I work in ${repo}$`));
      assert.equal(await t3.send(mine, 'and more', { person: true }), true);
      await said(mine, /I work in /);
      await until(async () => (await show(mine)).messages.filter((m) => m.role === 'user').length === 2, 'both');
      await t3.send(mine, 'a program', {});
      await until(() => of(mine).length === 3, 'the three');
      assert.deepEqual(of(mine), [['hello', 'user'], ['and more', 'user'], ['a program', 'agent']]);
      await said(mine, /I work in /);
      await t3.server.dispatch('thread.delete', { threadId: mine });
      assert.deepEqual([await t3.send(mine, 'x', { person: true }), await t3.send('nobody', 'x', { person: true })], [false, false]);
    });
    await step('a worktree of T3 is in the folder of the box, and says the branch it is from', async () => {
      const other = (await t3.run(['thread', 'start', repo, 'hello', '--provider', 'swarmbox', '--model', 'one', '--worktree', 'develop', '--title', 'Third'])).trim().split('\n').at(-1).trim();
      const s = await said(other, /I work in /);
      const folder = s.messages.at(-1).text.replace('I work in ', '');
      assert.equal(path.dirname(folder), path.join(worktrees, 'repo'));
      assert.deepEqual(await t3.made(folder), { base: 'develop' });
    });
  } finally {
    await t3.stop();
    await sleep(200);
    fs.rmSync(dir, { recursive: true, force: true });
  }
  process.exit(failed ? 1 : 0);
}
