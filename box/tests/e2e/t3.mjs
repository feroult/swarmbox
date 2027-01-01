// T3 Code itself on the box (t3.sh runs this inside it): the addon as it is installed, every agent and the Sysop with their real models, T3's commands and
// T3's page in a browser. What is asked of the box goes by its APIs, checked against the contracts.
import { execFile, execFileSync } from 'node:child_process';
import { promisify } from 'node:util';
import * as bots from '../support/bots/kit.mjs';
import { answering, assert, client, doing, fs, opening, path, say, sleep, until } from '../support/core/kit.mjs';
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
  if (only && !name.includes(only)) return;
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

const lab = (name) => { const d = path.join(HOME, 'lab', name); if (!fs.existsSync(path.join(d, '.git'))) { fs.mkdirSync(d, { recursive: true }); for (const a of [['init', '-q'], ['-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-q', '--allow-empty', '-m', 'first']]) sh('git', '-C', d, ...a); } return d; };
const place = (name) => ({ root: 'home', path: `lab/${name}` });
const open = async (agent, text, more = {}) => (await api.post('/v1/sessions', opening({ agent, folder: place(agent), message: { text, images: [] }, ...more }))).session;
const talk = (id) => api.get(`/v1/sessions/${id}/conversation`);
const idle = (id) => until(async () => { const s = await api.session(id); return s.state === 'idle' && s; }, 'the session at rest', LONG);
const texts = async (id, type) => (await talk(id)).items.filter((i) => i.type === type).map((i) => i.text);
const pids = (what) => { try { return sh('pgrep', '-f', what).trim().split('\n').map(Number); } catch (_) { return []; } };

const { agents } = await api.get('/v1');
const chats = agents.filter((a) => a.installed && a.views.includes('chat'));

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

const link = () => sh('sh', '-c', 'swarmbox t3 pair 2>/dev/null').trim();
const page = await Page.open(link(), { dir: `/tmp/cr-${Date.now()}` });
await step('the link of pair opens T3 through the preview, and is good for one browser', async () => {
  await until(async () => !/\/pair/.test(await page.eval('location.pathname').catch(() => '/pair')), 'T3 to let it in', 30000);
  await page.sees(/project|New thread/i);
  return page.eval('location.host');
});
const go = async (t) => { const [, env, id] = t.link.match(/threads\/([^/]+)\/(.+)$/); await page.go(`${await page.eval('location.origin')}/${env}/${id}`); };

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
    await until(async () => {
      const [a] = (await talk(s.id)).asks;
      if (a) await api.act(s.id, 'answers', answering(a.id, (a.options.find((o) => o.role === 'allow') || a.options[0]).id));
      return fs.existsSync(path.join(dir, 'other-t3.txt')) && (await api.session(s.id)).state === 'idle';
    }, 'the command', LONG);
    await until(async () => { const { thread: x } = await show(th.threadId); return !x.pendingRequestCount && x.activeRunId === null; }, 'T3 at rest', LONG);
    assert.equal((await texts(s.id, 'user')).some((x) => /Answered in SwarmBox/.test(x)), false);
  });
  await step(`${agent}: a thread begun in T3 is a session of the box`, async () => {
    const id = await t3('thread', 'start', dir, `This is for ${agent} from T3. What is 6 times 7? Answer with the number.`, '--provider', 'swarmbox', '--model', agent, '--local');
    await rest(id, /42/);
    const mine = (await api.get('/v1/sessions')).sessions.filter((x) => x.agent === agent && x.opened_by?.client === 't3');
    assert.equal(mine.length, 1);
    assert.equal(mine[0].folder.path, `lab/${agent}`);
    assert.equal((await listOf(dir)).length, 2);
    await api.act(mine[0].id, 'actions', doing('close'));
    await until(async () => !(await listOf(dir)).some((x) => x.threadId === id), 'the thread in the archive', 20000);
  });
}));

// ---- as a person, on the page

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
  const now = await rest(th.threadId, /still here/i);
  const users = saidIn(now, 'user');
  assert.equal(users.filter((x) => x.startsWith(name)).length, 1, JSON.stringify(users));
  assert.deepEqual(await texts(s.id, 'user').then((l) => l.length), 2);
  return { users: users.length, whole, got: saidIn(now, 'assistant').join('\n') };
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
  return `${before === back ? 'no visit' : 'one visit'}; ${asked}`;
});
await step('the bridge is killed in the middle of a turn: the same', async () => {
  const r = await cut('FALL-BRIDGE', () => process.kill(pids('t3/main.mjs')[0], 'SIGKILL'));
  assert.match(r.got, /kiwi/i);
  assert.equal(pids('t3/t3 serve').length, 1);
  return `${r.users} messages in T3`;
});
await step('the core is started again in the middle of a turn: T3 does not notice', async () => {
  const r = await cut('FALL-CORE', () => sh('swarmbox-core', 'restart'));
  assert.match(r.got, /kiwi/i);
});
await step('T3 lets go of an agent at rest, and what comes next wakes the same thread', async () => {
  const s = (await api.get('/v1/sessions')).sessions.find((x) => /^FALL-CORE/.test(x.title));
  const th = await thread(path.join(HOME, 'lab', 'claude'), 'FALL-CORE:');
  await until(() => pids('t3/stdio.mjs').length === 0, 'T3 to let go', 240000);
  await api.act(s.id, 'messages', say('Say only: awake'));
  await rest(th.threadId, /awake/i);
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
await step('the addon is removed: T3 ends, the sessions stay', async () => {
  sh('swarmbox-addon', 'remove', 't3');
  await until(() => !pids('t3/t3 serve').length && !pids('t3/main.mjs').length, 'the end of T3', 30000);
  assert.ok((await api.get('/v1/sessions')).sessions.length >= chats.length);
});

console.log(failed ? `${failed} FAILED` : 'ALL PASS');
process.exit(failed ? 1 : 0);
