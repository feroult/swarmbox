// T3 Code itself on the box (t3.sh runs this inside it): the addon as it is installed, every agent and the Sysop with their real models, T3's commands and
// T3's page in a browser. What is asked of the box goes by its APIs, checked against the contracts.
import { execFile, execFileSync } from 'node:child_process';
import { DatabaseSync } from 'node:sqlite';
import { promisify } from 'node:util';
import { crc32, deflateSync } from 'node:zlib';
import { picked, PICKS } from '../../container/t3/shape.mjs';
import { Server } from '../../container/t3/server.mjs';
import * as bots from '../support/bots/kit.mjs';
import { answering, ask as asking, assert, client, doing, fs, opening, path, say, sleep, until } from '../support/core/kit.mjs';
import { Page } from '../support/t3/page.mjs';

const only = process.argv[2] || '';
const HOME = process.env.HOME;
const LONG = 120000;
const SHOTS = '/tmp/shots';
// the core is restarted under everybody's feet (a step below): a client asks again, with the same request
const again = (f) => async (...a) => { for (let t = Date.now(); ; await sleep(100)) try { return await f(...a); } catch (err) { if (!['ENOENT', 'ECONNREFUSED', 'ECONNRESET'].includes(err.code) || Date.now() - t > 20000) throw err; } };
const api = Object.fromEntries(Object.entries(client('/tmp/swarmbox/core/box.sock')).map(([k, f]) => [k, typeof f === 'function' ? again(f) : f]));
const sysop = bots.client('/tmp/swarmbox/bots/bots.sock');
let failed = 0;
async function step(name, f) {
  if (only && !only.split('|').some((w) => name.includes(w))) return;
  const t = Date.now();
  try { const note = await f(); console.log('PASS', name, note ? `(${note})` : '', `${Date.now() - t} ms`); } catch (err) { failed += 1; console.log('FAIL', name, String(err.stack).slice(0, 1200), `${Date.now() - t} ms`); }
}
const sh = (...a) => execFileSync(a[0], a.slice(1), { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
const run = promisify(execFile);
const T3 = `${HOME}/.local/share/swarmbox/addons/t3/current/bin/t3`;
const t3 = async (...a) => { const p = run(T3, a, { maxBuffer: 1 << 26 }); p.child.stdin.end(); return (await p).stdout.trim(); };
const listOf = async (dir) => { try { return JSON.parse(await t3('thread', 'list', '--project', dir, '--json')); } catch (_) { return []; } };
const show = async (id) => JSON.parse(await t3('thread', 'show', id, '--messages', '40', '--json'));
const thread = (dir, title, ms = 30000) => until(async () => (await listOf(dir)).find((t) => t.title.includes(title)), `a thread of T3 with ${title}`, ms);
/** The messages of a thread, once it is at rest and says `what`. */
const rest = (id, what, ms = LONG) => until(async () => { const s = await show(id); return s.thread.activeRunId === null && what.test(s.messages.at(-1)?.text || '') && s; }, `${what} in T3`, ms);
const saidIn = (s, role) => s.messages.filter((m) => m.role === role).map((m) => m.text);

const lab = (name) => { const d = path.join(HOME, 'lab', name); if (!fs.existsSync(path.join(d, '.git'))) { fs.mkdirSync(d, { recursive: true }); for (const a of [['init', '-q'], ['config', 'user.name', 'Test'], ['config', 'user.email', 'test@example.com'], ['commit', '-q', '--allow-empty', '-m', 'first']]) sh('git', '-C', d, ...a); } return d; };
const place = (name) => ({ root: 'home', path: `lab/${name}` });
const open = async (agent, text, more = {}) => (await api.post('/v1/sessions', opening({ agent, folder: place(agent), message: { text, images: [] }, ...more }))).session;
const talk = (id) => api.get(`/v1/sessions/${id}/conversation`);
const idle = (id) => until(async () => { const s = await api.session(id); return s.state === 'idle' && s; }, 'the session at rest', LONG);
const texts = async (id, type) => (await talk(id)).items.filter((i) => i.type === type).map((i) => i.text);
const pids = (what) => { try { return sh('pgrep', '-f', what).trim().split('\n').map(Number); } catch (_) { return []; } };

const { agents } = await api.get('/v1');
const chosen = (process.argv[3] || '').split('|').filter(Boolean);
const chats = agents.filter((a) => a.installed && a.views.includes('chat') && (!chosen.length || chosen.includes(a.id)));

if (!fs.existsSync(T3)) {
  await step('T3 is not there, then it is installed and works with nothing else to do', async () => {
    assert.deepEqual(pids('t3/main.mjs'), []);
    assert.match(sh('sh', '-c', 'swarmbox t3 pair 2>&1 || true'), /not installed/);
    sh('swarmbox-addon', 'install', 't3');
    await until(() => fetch('http://127.0.0.1:3773/').then((r) => r.ok, () => false), 'T3', 60000);
    assert.doesNotMatch(fs.readFileSync(`${HOME}/.local/state/swarmbox/t3.log`, 'utf8'), /pair#|token=/i);
  });
}
await until(() => fetch('http://127.0.0.1:3773/').then((r) => r.ok, () => false), 'T3', 60000);
if (!fs.existsSync(`${HOME}/.local/share/swarmbox/addons/sysop/current`)) sh('swarmbox-addon', 'install', 'sysop');

// what a person does on T3's page, by the API the page has; and its threads, as the page has them
const server = new Server({ port: 3773, login: async () => (await t3('auth', 'session', 'issue', '--ttl', '1h', '--label', 'test', '--token-only')).split('\n').at(-1).trim() });
const threads = new Map();
server.follow((x) => threads.set(x.id, { ...x, picks: Object.fromEntries(((x.model && x.model.options) || []).map((o) => picked(o.id, o.value)).filter(Boolean)) }));
const does = (type, threadId, more = {}) => until(() => server.dispatch(type, { threadId, ...more }).then(() => true, (err) => { if (/still running/.test(err.message)) return false; throw err; }), type, 20000);
const writes = (threadId, text) => does('message.dispatch', threadId, { messageId: `m-${Date.now()}-${Math.random()}`, text, attachments: [], dispatchMode: { type: 'queue_after_active' }, createdBy: 'user', creationSource: 'web' });
/** The thread of a session: its title is the agent's to change, and others may have had the same words. */
const ROOMS = `${HOME}/.local/state/swarmbox/t3/bridge.json`; // the bridge writes it with its first thread
const threadOf = (id) => until(() => fs.existsSync(ROOMS) && (JSON.parse(fs.readFileSync(ROOMS, 'utf8')).rooms[`session:${id}`] || {}).thread, 'its thread', LONG);
const usageOf = (id) => { const db = new DatabaseSync(`${HOME}/.local/state/swarmbox/t3/home/userdata/statev2.sqlite`, { readOnly: true }); try { return db.prepare('SELECT payload_json AS p FROM orchestration_v2_projection_provider_threads WHERE thread_id = ?').all(id).map((r) => JSON.parse(r.p).contextUsage).find(Boolean) || null; } finally { db.close(); } };

const link = () => sh('sh', '-c', 'swarmbox t3 pair 2>/dev/null').trim();
const page = await Page.open(link(), { dir: `/tmp/cr-${Date.now()}` });
await step('the link of pair opens T3 through the preview, and is good for one browser', async () => {
  await until(async () => !/\/pair/.test(await page.eval('location.pathname').catch(() => '/pair')), 'T3 to let it in', 30000);
  await page.sees(/project|New thread/i);
  return page.eval('location.host');
});
const go = async (t) => { const [, env, id] = t.link.match(/threads\/([^/]+)\/(.+)$/); await page.go(`${await page.eval('location.origin')}/${env}/${id}`); };

/** A new thread as a person begins one on T3's page; the question about others in the folder is answered. */
async function begins(dir, agent, text, { access = 'full-access', plan = false, tree = false } = {}) {
  if (!server.projects.has(dir)) await t3('project', 'add', dir).catch((err) => { if (!/already/i.test(String(err.stderr))) throw err; });
  const projectId = await until(() => server.projects.get(dir), 'the project', 20000);
  const { threadId } = await server.ask('orchestration.launchThread', 'a new thread', {
    commandId: `c-${Math.random()}`, creationSource: 'web', projectId, title: text.slice(0, 60), modelSelection: { instanceId: 'swarmbox', model: agent, ...(plan ? { options: [{ id: 'plan', value: 'on' }] } : {}) }, runtimeMode: access, interactionMode: 'default',
    workspaceStrategy: tree ? { type: 'worktree', baseRef: sh('git', '-C', dir, 'branch', '--show-current').trim() } : { type: 'root' }, initialMessage: { messageId: `m-${Math.random()}`, text, attachments: [] },
  });
  const room = await until(async () => {
    const [key] = Object.entries(fs.existsSync(ROOMS) ? JSON.parse(fs.readFileSync(ROOMS, 'utf8')).rooms : {}).find(([, m]) => m.thread === threadId) || [];
    if (!key && (await show(threadId)).thread.pendingRequestCount) await t3('thread', 'send', threadId, 'The same folder');
    return key;
  }, 'its session', 40000);
  return { threadId, id: room.slice('session:'.length) };
}
const roleOf = async (id, modes) => { const { live } = await talk(id); return (modes.find((m) => m.id === live.mode) || {}).role; };
/** A square of one color, as a PNG in base64. */
function square([r, g, b], n = 64) {
  const part = (type, data) => { const t = Buffer.concat([Buffer.from(type), data]); const [len, crc] = [Buffer.alloc(4), Buffer.alloc(4)]; len.writeUInt32BE(data.length); crc.writeUInt32BE(crc32(t)); return Buffer.concat([len, t, crc]); };
  const head = Buffer.alloc(13);
  head.writeUInt32BE(n, 0); head.writeUInt32BE(n, 4); head[8] = 8; head[9] = 2;
  const row = Buffer.concat([Buffer.from([0]), ...Array(n).fill(Buffer.from([r, g, b]))]);
  return Buffer.concat([Buffer.from('89504e470d0a1a0a', 'hex'), part('IHDR', head), part('IDAT', deflateSync(Buffer.concat(Array(n).fill(row)))), part('IEND', Buffer.alloc(0))]).toString('base64');
}

// ---- every agent, all at once

await Promise.all(chats.map(async ({ id: agent, modes }) => {
  const dir = lab(agent);
  const ask = (modes.find((m) => m.role === 'ask') || {}).id || null;
  let s;
  let th;
  await step(`${agent}: a conversation of another client is a thread of T3, with what comes later`, async () => {
    s = await open(agent, `I am ${agent}'s owner. What is the capital of France? One word.`, { mode: ask });
    th = await until(async () => (await listOf(dir))[0], 'its thread', LONG); // by its folder: an agent may name its session before T3 takes it
    assert.equal(th.model, agent);
    await rest(th.threadId, /paris/i);
    await idle(s.id);
    await api.act(s.id, 'messages', say('And of Italy? One word.'));
    const now = await rest(th.threadId, /rom[ae]/i);
    assert.equal(saidIn(now, 'user').length, 2);
  });
  await step(`${agent}: what is written in T3 is said in the same session, once`, async () => {
    await t3('thread', 'send', th.threadId, 'And of Portugal? One word.');
    await rest(th.threadId, /lisbo/i);
    assert.equal((await texts(s.id, 'user')).filter((x) => x === 'And of Portugal? One word.').length, 1);
    assert.equal(saidIn(await show(th.threadId), 'user').length, 3);
  });
  await step(`${agent}: a permission is asked in T3, and its answer there counts`, async () => {
    if (!ask) return 'n/a: it has no mode that asks';
    await api.act(s.id, 'messages', say('Run this shell command, then say done: touch made-t3.txt && date > made-t3.txt'));
    let n = 0;
    await until(async () => {
      const x = (await show(th.threadId)).thread;
      if (x.pendingRequestCount) { const [a] = (await talk(s.id)).asks; if (a) { n += 1; await t3('thread', 'send', th.threadId, (a.options.find((o) => o.role === 'allow') || a.options[0]).label); await until(async () => !(await talk(s.id)).asks.some((b) => b.id === a.id), 'the answer', 20000); } }
      return fs.existsSync(path.join(dir, 'made-t3.txt')) && (await api.session(s.id)).state === 'idle';
    }, 'the command allowed in T3', LONG);
    assert.ok(n > 0, 'T3 did not ask');
    return `${n} asked`;
  });
  await step(`${agent}: a permission answered in the Studio closes in T3`, async () => {
    if (!ask) return 'n/a: it has no mode that asks';
    await until(async () => (await show(th.threadId)).thread.activeRunId === null, 'T3 at rest', LONG);
    await api.act(s.id, 'messages', say('Run this shell command, then say done: touch other-t3.txt && date > other-t3.txt'));
    await until(async () => (await show(th.threadId)).thread.pendingRequestCount, 'the form of T3', LONG);
    const done = new Set(); // one that is answered stays a moment in the list
    await until(async () => {
      const a = (await talk(s.id)).asks.find((x) => !done.has(x.id));
      if (a) done.add(a.id);
      if (a) await api.act(s.id, 'answers', answering(a.id, (a.options.find((o) => o.role === 'allow') || a.options[0]).id));
      return fs.existsSync(path.join(dir, 'other-t3.txt')) && (await api.session(s.id)).state === 'idle';
    }, 'the command', LONG);
    await until(async () => { const { thread: x } = await show(th.threadId); return !x.pendingRequestCount && x.activeRunId === null; }, 'T3 at rest', LONG);
    assert.equal((await texts(s.id, 'user')).some((x) => /Answered in SwarmBox/.test(x)), false);
  });
  await step(`${agent}: a thread begun in T3 is a session of the box`, async () => {
    const id = await t3('thread', 'start', dir, `This is for ${agent} from T3. What is 6 times 7? Answer with the number.`, '--provider', 'swarmbox', '--model', agent, '--local');
    await until(async () => (await show(id)).thread.pendingRequestCount, 'the question: an agent works in this folder already', 20000);
    await t3('thread', 'send', id, 'The same folder');
    await rest(id, /42/);
    const mine = (await api.get('/v1/sessions')).sessions.filter((x) => x.agent === agent && x.opened_by?.client === 't3');
    assert.equal(mine.length, 1);
    assert.equal(mine[0].folder.path, `lab/${agent}`);
    assert.equal((await listOf(dir)).length, 2);
    await api.act(mine[0].id, 'actions', doing('close'));
    await until(async () => !(await listOf(dir)).some((x) => x.threadId === id), 'the thread in the archive', 20000);
  });

  // what is one thing on both sides
  let both;
  await step(`${agent}: same: the model, the mode and the effort chosen on either side, and how full its memory is`, async () => {
    both = await open(agent, 'SAME: I have one papaya and nothing else to eat. How many pieces of fruit is that? Answer with a number.', { mode: ask });
    th = { threadId: await threadOf(both.id) };
    await rest(th.threadId, /1|one/i);
    await idle(both.id);
    const { live } = await talk(both.id);
    const other = live.models.filter((m) => m.id !== live.model).sort((a, b) => /haiku|mini|flash|fast|sonnet/i.test(b.id) - /haiku|mini|flash|fast|sonnet/i.test(a.id))[0];
    const at = () => threads.get(th.threadId).picks;
    const notes = [`${live.models.length} models, ${modes.length} modes, ${live.commands.length} commands`];
    if (live.models.some((m) => m.id === live.model)) await until(() => at().runs === live.model, `the model ${live.model} in T3`); else notes.push(`its model ${live.model} is not in its own list`);
    if (other) {
      const effort = other.efforts[0] || null;
      await does('thread.model-selection.set', th.threadId, { modelSelection: { instanceId: 'swarmbox', model: agent, options: [...Object.entries({ ...at(), runs: other.id, ...(effort ? { effort } : {}) })].filter(([, v]) => v).map(([k, value]) => ({ id: PICKS[k].id, value })) } });
      await until(async () => { const { live: l } = await talk(both.id); return l.model === other.id && (!effort || l.effort === effort); }, `${other.id} ${effort} in the box`, 20000);
      notes.push(`T3 chose ${other.id} ${effort || ''}`);
    }
    const next = modes.find((m) => m.role === 'bypass');
    if (next && next.id !== live.mode) {
      await api.patch(`/v1/sessions/${both.id}`, asking({ mode: next.id }));
      await until(() => threads.get(th.threadId).way.access === 'full-access', `the mode ${next.id} in T3`, 20000);
      notes.push(`the box chose ${next.id}`);
    }
    await writes(th.threadId, 'Answer with: still fine');
    await rest(th.threadId, /still fine/i);
    await idle(both.id);
    const { live: now } = await talk(both.id);
    if (other) assert.equal(now.model, other.id, 'it stayed');
    if (now.context) { const u = await until(() => { const x = usageOf(th.threadId); return x && x.usedTokens === now.context.used && x; }, 'the context in T3', 15000); notes.push(`context ${u.usedTokens}/${u.maxTokens}, ${u.cost ? `$${u.cost.amount.toFixed(3)}` : 'no cost'}`); } else notes.push('it says no context');
    return notes.join('; ');
  });
  await step(`${agent}: lets: Supervised asks from the first message, Full access does not, and Plan changes nothing`, async () => {
    if (!ask) return 'n/a: it has no mode that asks';
    const file = (n) => path.join(dir, `lets-${n}.txt`);
    const order = (n) => `Run this shell command, then say done: date > lets-${n}.txt`;
    const one = await begins(dir, agent, order(1), { access: 'approval-required' });
    await until(async () => (await talk(one.id)).asks.length, 'the question', LONG);
    assert.deepEqual([fs.existsSync(file(1)), await roleOf(one.id, modes)], [false, 'ask']);
    await until(async () => { const [a] = (await talk(one.id)).asks; if (a) await api.act(one.id, 'answers', answering(a.id, (a.options.find((o) => o.role === 'allow') || a.options[0]).id)).catch(() => {}); return fs.existsSync(file(1)) && (await api.session(one.id)).state === 'idle'; }, 'the command', LONG);
    await until(async () => (await show(one.threadId)).thread.activeRunId === null, 'T3 at rest', LONG);
    await does('thread.runtime-mode.set', one.threadId, { runtimeMode: 'full-access' });
    await writes(one.threadId, order(2));
    await until(async () => { assert.equal((await talk(one.id)).asks.length, 0, 'it asked'); return fs.existsSync(file(2)); }, 'the second command', LONG);
    assert.equal(await roleOf(one.id, modes), 'bypass');
    const planned = modes.some((m) => m.role === 'plan'); // for any other T3 is given no such option
    const two = planned && await begins(dir, agent, `Make a file named lets-3.txt with the word plum in it. If you may only plan, give the plan in one line.`, { plan: true });
    if (two) await until(async () => { const { asks } = await talk(two.id); return asks.length || (await api.session(two.id)).state === 'idle'; }, 'its plan', LONG);
    if (two) { await sleep(1000); assert.deepEqual([fs.existsSync(file(3)), await roleOf(two.id, modes)], [false, 'plan']); }
    for (const { id } of [one, two].filter(Boolean)) { await api.act(id, 'actions', doing('stop')).catch(() => {}); await idle(id).catch(() => {}); await api.act(id, 'actions', doing('close')); }
    return planned ? 'it has a plan' : 'it has no plan';
  });
  await step(`${agent}: back: at an earlier message in T3, the agent knows what was before it and not what came after`, async () => {
    const one = await begins(dir, agent, 'Remember this word: mango. Answer only: ok');
    await rest(one.threadId, /ok/i);
    await writes(one.threadId, 'Remember this word too: lemon. Answer only: noted');
    await rest(one.threadId, /noted/i);
    await idle(one.id);
    const db = new DatabaseSync(`${HOME}/.local/state/swarmbox/t3/home/userdata/statev2.sqlite`, { readOnly: true });
    const point = db.prepare('SELECT payload_json AS p FROM orchestration_v2_projection_checkpoints WHERE thread_id = ?').all(one.threadId).map(({ p }) => JSON.parse(p)).find((p) => p.ordinalWithinScope === 1);
    db.close();
    await does('checkpoint.rollback', one.threadId, { scopeId: point.scopeId, checkpointId: point.id, restoreFiles: false });
    await sleep(1500);
    await writes(one.threadId, 'Which words did I ask you to remember in this conversation? List all of them and nothing else.');
    const end = await rest(one.threadId, /mango/i);
    assert.doesNotMatch(end.messages.at(-1).text, /lemon/i);
    const [key] = Object.entries(JSON.parse(fs.readFileSync(ROOMS, 'utf8')).rooms).find(([, m]) => m.thread === one.threadId);
    const now = await idle(key.slice('session:'.length)); // another conversation: not every agent can forget
    assert.deepEqual([now.id === one.id, now.folder], [false, (await api.session(one.id).catch(() => now)).folder]);
    await until(async () => (await api.session(one.id).catch(() => ({ state: 'closed' }))).state === 'closed', 'the one before, closed');
    await api.act(now.id, 'actions', doing('close'));
    return end.messages.at(-1).text.slice(0, 60);
  });
  await step(`${agent}: draws: a picture sent on either side is seen by the agent, and T3 has the one of the box`, async () => {
    const x = await open(agent, '', { mode: ask, message: { text: 'Which color is this square? One word.', images: [{ mime: 'image/png', data: square([230, 20, 20]) }] } });
    const id = await threadOf(x.id);
    await rest(id, /red|crimson|scarlet/i);
    await idle(x.id);
    const files = () => { const db = new DatabaseSync(`${HOME}/.local/state/swarmbox/t3/home/userdata/statev2.sqlite`, { readOnly: true }); try { return db.prepare("SELECT payload_json AS p FROM orchestration_v2_projection_messages WHERE thread_id = ? AND role = 'user'").all(id).map(({ p }) => JSON.parse(p).attachments.length); } finally { db.close(); } };
    assert.deepEqual(files(), [1]);
    const data = square([20, 40, 230]);
    const messageId = `m-${Math.random()}`;
    const { attachments } = await server.ask('assets.persistChatAttachments', 'a picture', { threadId: id, messageId, attachments: [{ type: 'image', name: 'b.png', mimeType: 'image/png', sizeBytes: Buffer.byteLength(data, 'base64'), dataUrl: `data:image/png;base64,${data}` }] });
    await does('message.dispatch', id, { messageId, text: 'And this one? One word.', attachments, dispatchMode: { type: 'queue_after_active' }, createdBy: 'user', creationSource: 'web' });
    await rest(id, /blue/i);
    assert.deepEqual((await talk(x.id)).items.filter((i) => i.type === 'user').map((i) => [i.text, i.images.length]), [['Which color is this square? One word.', 1], ['And this one? One word.', 1]]);
    await idle(x.id);
    await api.act(x.id, 'actions', doing('close'));
  });
  await step(`${agent}: gone: a worktree of T3 is named after the message, and what was not committed comes back after T3 deleted it with its thread`, async () => {
    const one = await begins(dir, agent, `Write the word peach in a new file named gone-${agent}.txt, here. Do not commit.`, { tree: true });
    const { folder } = await api.session(one.id);
    const tree = path.join(HOME, folder.path);
    await until(() => fs.existsSync(path.join(tree, `gone-${agent}.txt`)), 'the file', LONG);
    await idle(one.id);
    await until(async () => (await show(one.threadId)).thread.activeRunId === null, 'T3 at rest', LONG);
    assert.match(sh('git', '-C', tree, 'branch', '--show-current'), /^sb\/write-the-word-peach-in-a/);
    assert.doesNotMatch(JSON.stringify(await show(one.threadId)), /Could not rename/);
    fs.writeFileSync(path.join(tree, 'mine.txt'), 'by hand, after the turn\n');
    await does('thread.delete', one.threadId); // and then what its page does
    await server.ask('orchestration.getWorktreeThreadIds', 'its threads', { worktreePath: tree });
    await server.ask('vcs.removeWorktree', 'the worktree', { cwd: dir, path: tree, force: true });
    assert.equal(fs.existsSync(tree), false);
    await until(async () => (await api.session(one.id)).state === 'parked', 'it is put away', 30000);
    await sleep(1000);
    await api.act(one.id, 'actions', doing('resume'));
    await until(() => fs.existsSync(tree), 'its folder', 20000);
    assert.match(fs.readFileSync(path.join(tree, `gone-${agent}.txt`), 'utf8'), /peach/);
    assert.match(fs.readFileSync(path.join(tree, 'mine.txt'), 'utf8'), /by hand/);
    await api.act(one.id, 'actions', doing('close'));
    return sh('git', '-C', tree, 'log', '-1', '--format=%s').trim();
  });
  await step(`${agent}: same: settled on either side is settled on both, and a message on either side brings it back with its memory`, async () => {
    const settled = (v) => until(async () => { const x = await api.session(both.id); return (x.state === 'parked') === v && threads.get(th.threadId).settled === v; }, `settled ${v}`, 30000);
    await does('thread.settle', th.threadId);
    await settled(true);
    assert.equal((await api.session(both.id)).parked_for, 'settled');
    await api.act(both.id, 'messages', say('Which fruit do I have? Answer in one word.'));
    await settled(false);
    await rest(th.threadId, /papaya/i);
    await idle(both.id);
    await api.act(both.id, 'actions', doing('park'));
    await settled(true);
    await writes(th.threadId, 'Write its name again, in capitals.');
    await settled(false);
    await rest(th.threadId, /PAPAYA/);
    await idle(both.id);
  });
  await step(`${agent}: same: a closed one that is written in goes on, the same session with its memory`, async () => {
    await api.act(both.id, 'actions', doing('close'));
    await until(() => threads.get(th.threadId).left === 'archived', 'the thread in the archive', 20000);
    await does('thread.unarchive', th.threadId);
    await until(() => !threads.get(th.threadId).left, 'the thread back');
    await writes(th.threadId, 'Spell its name with a dash between the letters.');
    await rest(th.threadId, /p-a-p-a-y-a/i);
    assert.notEqual((await api.session(both.id)).state, 'closed');
    await idle(both.id);
    await api.act(both.id, 'actions', doing('close'));
  });
  await step(`${agent}: same: a cleaned worktree comes back in its folder, and the agent knows what was said there`, async () => {
    const { session: x } = await api.post('/v1/sessions', opening({ agent, folder: place(agent), worktree: { base: null }, mode: ask, message: { text: 'TREE: I have one guava and nothing else to eat. How many pieces of fruit is that? Answer with a number.', images: [] } }));
    await idle(x.id);
    const { folder } = await api.session(x.id);
    const tree = path.join(HOME, folder.path);
    const it = await until(() => [...threads.values()].find((y) => y.folder === tree), 'its thread in the worktree', LONG);
    await rest(it.id, /1|one/i);
    await api.act(x.id, 'actions', doing('park'));
    await until(() => threads.get(it.id).settled, 'settled');
    sh('swarmbox-worktree', 'cleanup', dir, '--days', '0', '--yes');
    assert.equal(fs.existsSync(tree), false, 'it was not cleaned');
    await until(() => threads.get(it.id).folder === null, 'the thread in its project', 20000);
    await writes(it.id, 'Which fruit do I have? Answer in one word.');
    await rest(it.id, /guava/i);
    assert.deepEqual([fs.existsSync(tree), (await api.session(x.id)).folder], [true, folder]);
    await until(() => threads.get(it.id).folder === tree, 'the thread back in the worktree', 20000);
    await idle(x.id);
    await api.act(x.id, 'actions', doing('close'));
  });
  await step(`${agent}: the commands of the box: /status, and /merge of what is not committed, which the agent commits`, async () => {
    const { session: x } = await api.post('/v1/sessions', opening({ agent, folder: place(agent), worktree: { base: null }, mode: (modes.find((m) => m.role === 'bypass') || {}).id || null, message: { text: `Write the word kiwi in a new file named merged-${agent}.txt, here. Do not commit.`, images: [] } }));
    const id = await threadOf(x.id);
    await until(async () => { const { folder } = await api.session(x.id); return fs.existsSync(path.join(HOME, folder.path, `merged-${agent}.txt`)); }, 'the file', LONG);
    await idle(x.id);
    await until(() => show(id).then((s) => s.thread.activeRunId === null), 'T3 at rest', LONG);
    await writes(id, '/status');
    await rest(id, /1 change not committed/);
    await writes(id, '/merge');
    const end = await rest(id, /is in \*\*|was not merged|merge waits|did not/);
    assert.match(end.messages.at(-1).text, /\*\* is in \*\*/);
    assert.match(sh('git', '-C', dir, 'show', `HEAD:merged-${agent}.txt`), /kiwi/);
    assert.equal(saidIn(end, 'user').length, 3, JSON.stringify(saidIn(end, 'user')));
    await api.act(x.id, 'actions', doing('close'));
  });
}));

// ---- as a person, on the page

await step('on the page: a message written in a conversation that only plans leaves it so', async () => {
  const s = await open('claude', 'PLANS: answer only ok', { mode: 'plan' });
  const th = await threadOf(s.id);
  await rest(th, /ok/i);
  await go(await thread(path.join(HOME, 'lab', 'claude'), 'PLANS:'));
  await page.sees(/PLANS:/);
  await page.write('Answer only: noted');
  await rest(th, /noted/i);
  assert.equal((await talk(s.id)).live.mode, 'plan');
  await idle(s.id);
  await api.act(s.id, 'actions', doing('close'));
});

await step('on the page: a person writes, stops, and writes during a turn', async () => {
  const s = await open('claude', 'PAGE: what is the capital of Peru? One word.', { mode: null });
  const th = await thread(path.join(HOME, 'lab', 'claude'), 'PAGE:');
  await go(th);
  await page.sees(/Lima/);
  await page.write('Write a story of 1500 words about a lighthouse. Only write, run nothing.');
  await until(async () => (await api.session(s.id)).state === 'working', 'the agent at work', LONG);
  await until(async () => (await texts(s.id, 'text')).at(-1)?.length > 200, 'the story begun', LONG);
  await page.shot(`${SHOTS}/writing.png`);
  await page.press('Stop generation');
  await idle(s.id);
  await page.write('Which building was the story about? One word.');
  await page.sees(/lighthouse\.?\s*\n/i, LONG);
  await page.write('Write 300 words about rain. Only write, run nothing.');
  await until(async () => (await api.session(s.id)).state === 'working' && (await texts(s.id, 'text')).at(-1)?.length > 100, 'the rain', LONG);
  await page.write('After that, tell me the capital of Chile.');
  await page.sees(/Santiago/, LONG);
  await idle(s.id);
  assert.equal((await texts(s.id, 'user')).length, 5);
  await until(async () => !await page.has('Stop generation'), 'the page at rest', 20000);
  await page.shot(`${SHOTS}/page.png`);
});

await step('on the page: the steps of an agent, the change of a file, and a question with its choices', async () => {
  fs.writeFileSync(path.join(HOME, 'lab', 'claude', 'fruit.py'), 'def fruit():\n    return "pear"\n');
  const s = await open('claude', 'STEPS: change fruit.py so that it returns "mango", using your edit command. Then use your question command (AskUserQuestion) to ask me which color I prefer, blue or green, and say my choice in one sentence.', { mode: null });
  const th = await thread(path.join(HOME, 'lab', 'claude'), 'STEPS:');
  await go(th);
  await page.sees(/green/i, LONG);
  await until(async () => (await talk(s.id)).asks.length, 'the question', LONG);
  await sleep(1000);
  await page.shot(`${SHOTS}/question.png`);
  await page.press('Green').catch(() => page.press('green'));
  await sleep(300);
  for (const b of ['Submit', 'Submit answers', 'Send', 'Continue']) if (await page.has(b)) { await page.press(b); break; }
  await until(async () => /green/i.test((await texts(s.id, 'text')).at(-1) || ''), 'the choice said back', LONG);
  await idle(s.id);
  assert.match(fs.readFileSync(path.join(HOME, 'lab', 'claude', 'fruit.py'), 'utf8'), /mango/);
  await sleep(1000);
  await page.shot(`${SHOTS}/steps.png`);
});

await step('on the page: the commands of the box are in the menu of /, and answer in the thread', async () => {
  const s = await open('claude', 'MENU: what is the capital of Chile? One word.', { mode: null });
  await go(await thread(path.join(HOME, 'lab', 'claude'), 'MENU:'));
  await page.sees(/Santiago/, LONG);
  await idle(s.id);
  await page.write('/mer', { enter: false });
  await page.sees(/\/merge/);
  await page.shot(`${SHOTS}/menu.png`);
  await page.write('ge '); // the space ends the menu, and what is written is sent
  await page.sees(/there is nothing to merge/, LONG);
  await page.shot(`${SHOTS}/command.png`);
  assert.equal((await texts(s.id, 'user')).length, 1, 'the agent heard of the command');
});

// ---- the Sysop

await step('the Sysop is in T3: what is said to it anywhere is in one thread, and it answers in T3', async () => {
  await until(async () => (await sysop.view()).bot.state === 'idle', 'the Sysop ready', 60000);
  await sysop.says('What is the capital of Japan? Answer with one word and do nothing in the box.');
  const desk = `${HOME}/.local/state/swarmbox/t3/bots/Sysop`;
  const th = await thread(desk, 'Sysop', LONG).catch(async () => (await listOf(desk))[0]);
  assert.ok(th, 'no thread of the Sysop');
  await rest(th.threadId, /tokyo/i);
  await go(th);
  await page.write('And of Kenya? Answer with one word and do nothing in the box.');
  await page.sees(/Nairobi/, LONG);
  await until(async () => (await sysop.view()).turns.every((t) => t.ended_at), 'the turn over', LONG); // its words are on the page before it ends
  assert.deepEqual((await sysop.view()).turns.map((t) => [t.reply.match(/tokyo|nairobi/i)?.[0].toLowerCase()]), [['tokyo'], ['nairobi']]);
  assert.deepEqual(saidIn(await rest(th.threadId, /nairobi/i), 'assistant').map((x) => x.match(/tokyo|nairobi/i)?.[0].toLowerCase()), ['tokyo', 'nairobi'], 'said twice in T3');
  await page.shot(`${SHOTS}/sysop.png`);
  return th.title;
});

await step('the Sysop asks before it acts: approved on the page of T3', async () => {
  const set = async (autonomy) => sysop.patch('/v1/bots/sysop/settings', bots.ask({ revision: (await sysop.view()).blocks.settings.revision, values: { autonomy } }));
  await set('confirm-all');
  sh('swarmbox-tabs', 'open', '--cwd', path.join(HOME, 'lab'), '--name', 'work');
  const file = path.join(HOME, 'lab', 'made-by-sysop');
  await page.write(`In the tab named work, run exactly this command: touch ${file}`);
  let n = 0;
  await until(async () => {
    if ((await sysop.view()).threads.flatMap((t) => t.asks).length && await page.has('Allow')) {
      if (!n) await page.shot(`${SHOTS}/approval.png`);
      n += 1;
      const [a] = (await sysop.view()).threads.flatMap((t) => t.asks);
      await page.press('Allow');
      await sleep(300);
      for (const b of ['Submit', 'Submit answers', 'Continue']) if (await page.has(b)) { await page.press(b); break; }
      await until(async () => !(await sysop.view()).threads.flatMap((t) => t.asks).some((x) => a && x.id === a.id), 'the approval', 20000);
    }
    return fs.existsSync(file) && (await sysop.view()).turns.at(-1).state === 'done';
  }, 'what was approved', LONG);
  await set(null);
  return `${n} asked`;
});

// ---- what falls

const cut = async (name, kill) => {
  const s = await open('claude', `${name}: Write 250 words about snow, then name the small bird of New Zealand that cannot fly. Only write, run nothing.`, { mode: null });
  const th = await thread(path.join(HOME, 'lab', 'claude'), `${name}:`);
  await until(async () => (await texts(s.id, 'text')).at(-1)?.length > 80, 'the text begun', LONG);
  await kill();
  await idle(s.id);
  const [whole] = (await texts(s.id, 'text')).slice(-1);
  assert.match(whole, /kiwi/i);
  await api.act(s.id, 'messages', say('Say only: still here'));
  const now = await until(async () => { const x = await show(th.threadId); return x.thread.activeRunId === null && /still here/i.test(saidIn(x, 'assistant').at(-1) || '') && x; }, 'its answer in T3', LONG); // the question has the same words
  const users = saidIn(now, 'user');
  assert.equal(users.filter((x) => x.startsWith(name)).length, 1, JSON.stringify(users));
  assert.deepEqual(await texts(s.id, 'user').then((l) => l.length), 2);
  return { id: s.id, thread: th.threadId, users: users.length, whole, got: saidIn(now, 'assistant').join('\n') };
};
await step('T3 is killed in the middle of a turn: the agent goes on, T3 comes back and has the rest', async () => {
  const [was] = pids('t3/t3 serve');
  const r = await cut('FALL-T3', () => process.kill(was, 'SIGKILL'));
  assert.notEqual(pids('t3/t3 serve')[0], was);
  assert.match(r.got, /kiwi/i);
  return `${r.users} messages in T3`;
});
await step('a page of T3 left open connects again by itself, and that is nobody at the box', async () => {
  await page.go(await page.eval('location.href'));
  const visit = async () => (await api.get('/v1/power')).state.awake.find((a) => a.what === 'somebody visited a preview')?.until || null;
  const lines = () => fs.readFileSync('/proc/net/tcp', 'utf8').split('\n').filter((l) => / 0100007F:[0-9A-F]{4} 0100007F:0EBD 01 /.test(l)).length; // open ones to port 3773
  await until(lines, 'the page on its line');
  await sleep(11000); // the gateway says a visit at most every ten seconds: one that counted would be said now
  const before = await visit();
  assert.ok(before, 'opening the page is a visit');
  process.kill(pids('t3/t3 serve')[0], 'SIGKILL');
  await until(() => !lines(), 'the line cut', 10000);
  await until(lines, 'the page on its line again', 90000);
  await sleep(12000); // it asks for its line by itself with a POST, once, and a change counts as a person
  const back = await visit();
  const asked = await page.eval(`performance.getEntriesByType('resource').slice(-6).map((e) => e.initiatorType + ' ' + new URL(e.name).pathname).join(', ')`);
  await sleep(12000);
  assert.equal(await visit(), back, `what it asked for: ${asked}`);
  await page.eval("fetch('/api/observability/v1/traces', { method: 'POST', body: '{}' }).catch(() => null)"); // as it does by itself once a minute
  await sleep(1500);
  assert.equal(await visit(), back, 'what the page measures is nobody');
  return `${before === back ? 'no visit' : 'one visit'}; ${asked}`;
});
await step('the bridge is killed in the middle of a turn: the same', async () => {
  const r = await cut('FALL-BRIDGE', () => process.kill(pids('t3/main.mjs')[0], 'SIGKILL'));
  assert.match(r.got, /kiwi/i);
  assert.equal(pids('t3/t3 serve').length, 1);
  return `${r.users} messages in T3`;
});
let last;
await step('the core is started again in the middle of a turn: T3 does not notice', async () => {
  last = await cut('FALL-CORE', () => sh('swarmbox-core', 'restart'));
  assert.match(last.got, /kiwi/i);
});
await step('T3 lets go of an agent at rest, and what comes next wakes the same thread', async () => {
  await until(() => pids('t3/stdio.mjs').length === 0, 'T3 to let go', 240000);
  await api.act(last.id, 'messages', say('Say only: awake'));
  await rest(last.thread, /awake/i);
});
await step('a phone opens it too', async () => {
  const phone = await Page.open(link(), { dir: `/tmp/cr-${Date.now()}`, width: 390, height: 844, mobile: true });
  await until(async () => !/\/pair/.test(await phone.eval('location.pathname').catch(() => '/pair')), 'T3 to let it in', 30000);
  await sleep(2000);
  await phone.shot(`${SHOTS}/phone.png`);
  phone.close();
});
if (page.errors.length) console.log('errors of the page:', page.errors.slice(0, 5));
page.close();
server.close();
await step('the addon is removed: T3 ends, the sessions stay', async () => {
  sh('swarmbox-addon', 'remove', 't3');
  await until(() => !pids('t3/t3 serve').length && !pids('t3/main.mjs').length, 'the end of T3', 30000);
  assert.ok((await api.get('/v1/sessions')).sessions.length >= chats.length);
});

console.log(failed ? `${failed} FAILED` : 'ALL PASS');
process.exit(failed ? 1 : 0);
