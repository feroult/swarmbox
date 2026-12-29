// A telephone outside the box (gateway.sh runs this on its own side of the port). What the owner does is done by the command of the box.
//   node gateway.mjs CONTAINER HOME PORT [WAV] [only]
import { execFile, execFileSync, spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { ask, assert, contractOf, fs, path, sleep, validOf } from '../support/api/kit.mjs';
import { answering, opening, say } from '../support/core/kit.mjs';

const [, , BOX, HOME, port, wav = '', only = ''] = process.argv;
const base = `http://127.0.0.1:${port}`;
const PHONE = fileURLToPath(new URL('../support/gateway/phone.mjs', import.meta.url));
const key = path.join(HOME, 'phone.json');
const NOTICES = path.join(HOME, 'notices.jsonl');
const LONG = 120000;
const valid = { gateway: validOf(contractOf('gateway-v1')), voice: validOf(contractOf('voice-v1')) };
const inBox = (...a) => execFileSync('podman', ['exec', '-w', '/home/agent', BOX, 'sh', '-c', 'export PATH=$PATH:/usr/local/lib/swarmbox/bin; exec "$@"', 'sh', ...a], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
const kill = (what) => { try { inBox('pkill', '-KILL', '-f', what); } catch (_) {} }; // of this test's own box
const phone = (...a) => new Promise((ok, no) => { execFile('node', [PHONE, key, base, ...a], { maxBuffer: 1 << 26 }, (err, text, why) => { try { ok(JSON.parse(text)); } catch (_) { no(new Error(why || String(err))); } }); });
const call = (method, where, body, ...more) => phone('call', method, where, ...(body ? [JSON.stringify(body)] : []), ...more);
const good = async (...a) => { const r = await call(...a); assert.equal(r.status, 200, `${a[0]} ${a[1]}: ${r.status} ${JSON.stringify(r.body).slice(0, 400)}`); return r.body; };
const no = async (code, ...a) => { const r = await call(...a); assert.equal(r.body.error?.code, code, `${a[0]} ${a[1]}: ${r.status} ${JSON.stringify(r.body).slice(0, 400)}`); };
async function until(test, what, ms = LONG) {
  for (const end = Date.now() + ms; ; await sleep(300)) {
    let v = null; let why = '';
    try { v = await test(); } catch (err) { why = err.message; }
    if (v) return v;
    if (Date.now() > end) assert.fail(`waited ${ms} ms for ${what} ${why}`);
  }
}
/** What the box tells the telephone, as it comes. */
function listen(where = '/box/v1/listen') {
  const p = spawn('node', [PHONE, key, base, 'listen', where, '100000'], { stdio: ['ignore', 'pipe', 'inherit'] });
  const heard = { text: '', stop: () => p.kill() };
  p.stdout.on('data', (d) => { heard.text += d; });
  return heard;
}
const device = (...a) => inBox('swarmbox', 'device', ...a);
const session = (id) => good('GET', `/box/v1/sessions/${id}`);
const idle = (id) => until(async () => (await session(id)).state === 'idle', 'the session at rest');
const open = async (more) => (await good('POST', '/box/v1/sessions', opening({ folder: { root: 'home', path: 'lab' }, ...more }))).session.id;
const last = async (id) => (await good('GET', `/box/v1/sessions/${id}/conversation`)).items.at(-1).text || '';
const told = () => (fs.existsSync(NOTICES) ? fs.readFileSync(NOTICES, 'utf8').trim().split('\n').map((l) => JSON.parse(l)).flat() : []);

let failed = 0;
async function step(name, f) {
  if (only && !name.includes(only)) return;
  const t = Date.now();
  try { const note = await f(); console.log('PASS', name, note ? `(${note})` : '', `${Date.now() - t} ms`); } catch (err) { failed += 1; console.log('FAIL', name, String(err.stack).slice(0, 1200), `${Date.now() - t} ms`); }
}

await until(async () => (await fetch(`${base}/device/gateway/v1`)).ok, 'the gateway');
await until(async () => (await (await fetch(`${base}/device/gateway/v1`)).json()).box, 'the name of the box');
await step('who did not pair sees that a box is here and nothing of it', async () => {
  const hello = valid.gateway('hello', await (await fetch(`${base}/device/gateway/v1`)).json());
  assert.equal(hello.you.as, 'nobody');
  for (const where of ['/device/box/v1/sessions', '/device/bots/v1', '/device/gateway/v1/devices', '/device/voice/v1']) {
    const r = await fetch(base + where);
    assert.equal(r.status, 401, where);
    valid.gateway('error', await r.json());
  }
});

valid.gateway('paired', (await phone('pair', 'Pocket')).body);
let chat;
await step('a paired telephone works with Claude Code: it opens, asks, hears it end, reads the answer', async () => {
  assert.equal(valid.gateway('hello', await good('GET', '/gateway/v1')).you.as, 'device');
  const heard = listen();
  await until(() => heard.text.includes('listening'), 'its line');
  chat = await open({ agent: 'claude', message: { text: 'Say only the word pineapple.', images: [] } });
  await until(() => heard.text.includes('session.turn_ended'), 'the end of the turn');
  heard.stop();
  assert.match(await last(chat), /pineapple/i);
  const author = heard.text.split('\n').filter((l) => l.includes('session.opened'))[0];
  assert.match(author, /"client":"app"/, 'who opened it is the telephone');
});

await step('what a telephone may do is said in the box, and counts at once', async () => {
  device('deny', 'Pocket', 'talk');
  await no('forbidden', 'POST', `/box/v1/sessions/${chat}/messages`, say('hi'));
  device('allow', 'Pocket', 'talk');
  await good('POST', `/box/v1/sessions/${chat}/messages`, say('Say only the word mango.'));
  await until(async () => /mango/i.test(await last(chat)), 'the answer');
  await idle(chat);
  device('deny', 'Pocket', 'terminals');
  await no('forbidden', 'POST', '/box/v1/sessions', opening({ agent: null, view: 'terminal' }));
  device('allow', 'Pocket', 'terminals');
});

await step('what changes the box asks the person first', async () => {
  const share = ask({ action: 'share', target: '4300', args: { name: 'fromphone' } });
  await no('confirmation_needed', 'POST', '/box/v1/previews/actions', share);
  assert.doesNotMatch(inBox('swarmbox', 'preview', 'list'), /fromphone/);
  await good('POST', '/box/v1/previews/actions', share, '--confirmed');
  assert.match(inBox('swarmbox', 'preview', 'list'), /fromphone/);
});

await step('a shell from the telephone', async () => {
  const id = await open({ agent: null, view: 'terminal' });
  await good('POST', `/box/v1/sessions/${id}/messages`, say('echo from-the-$((40 + 2))'));
  await until(async () => (await good('GET', `/box/v1/screens/text?session=${id}`)).state.text.includes('from-the-42'), 'what the shell said', 20000);
  await good('POST', `/box/v1/sessions/${id}/actions`, ask({ action: 'close' }));
});

if (wav) {
  await step('speech in, text out', async () => {
    await until(async () => (await call('GET', '/voice/v1')).status === 200, 'the voice', 60000);
    valid.voice('hello', await good('GET', '/voice/v1'));
    const r = await phone('call', 'POST', '/voice/v1/transcriptions', `@${wav}`);
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.match(valid.voice('transcription', r.body).text, /country/i);
    return r.body.text;
  });
}

await step('the Sysop asks before it acts, and the telephone lets it', async () => {
  inBox('swarmbox-addon', 'install', 'sysop');
  const view = () => good('GET', '/bots/v1/bots/sysop');
  await until(async () => (await view()).bot.state === 'idle', 'the bot', 60000);
  const { revision } = (await view()).blocks.settings;
  await no('confirmation_needed', 'PATCH', '/bots/v1/bots/sysop/settings', ask({ revision, values: { autonomy: 'confirm-all' } }));
  await good('PATCH', '/bots/v1/bots/sysop/settings', ask({ revision, values: { autonomy: 'confirm-all' } }), '--confirmed');
  inBox('swarmbox-tabs', 'open', '--cwd', '/home/agent/lab', '--name', 'work');
  const { turn_id: turn } = await good('POST', '/bots/v1/bots/sysop/threads/default/messages', ask({ text: 'In the tab named work, run exactly this command: touch /home/agent/lab/by-phone', spoken: true, command: null }));
  device('deny', 'Pocket', 'approve');
  let refused = false;
  await until(async () => {
    const v = await view();
    const a = v.threads.flatMap((t) => t.asks).find((x) => x.turn_id === turn);
    if (a && !refused) { await no('forbidden', 'POST', '/bots/v1/bots/sysop/answers', ask({ ask_id: a.id, decision: 'allow' })); refused = true; device('allow', 'Pocket', 'approve'); }
    if (a) await call('POST', '/bots/v1/bots/sysop/answers', ask({ ask_id: a.id, decision: 'allow' }), '--confirmed');
    return ['done', 'failed', 'stopped'].includes((v.turns.find((t) => t.id === turn) || {}).state);
  }, 'the end of its turn');
  assert.ok(refused, 'it never asked');
  assert.ok(fs.existsSync(path.join(HOME, 'lab', 'by-phone')));
});

await step('the gateway falls: the telephone is let in again with nothing to do, and hears of it', async () => {
  const heard = listen();
  await until(() => heard.text.includes('listening'), 'its line');
  kill('gateway/main.mjs');
  await until(() => heard.text.includes('closed'), 'the line cut', 10000);
  await until(async () => (await call('GET', '/box/v1/sessions')).status === 200, 'the gateway back', 20000);
  assert.match(device(), /Pocket/);
});

await step('the Web Studio falls: its page says so and comes back, and the telephone does not notice', async () => {
  const page = async () => { const r = await fetch(`${base}/`, { headers: { accept: 'text/html' } }); return { status: r.status, text: await r.text() }; };
  await until(async () => (await page()).status === 200, 'the Studio');
  kill('herdr-web/server.mjs');
  const seen = new Set();
  await until(async () => {
    const p = await page();
    assert.equal((await call('GET', '/box/v1/sessions')).status, 200, 'the core through the port');
    if (p.status === 503) assert.match(p.text, /starting/);
    seen.add(p.status);
    return seen.has(503) && p.status === 200;
  }, 'the Studio away, and back', 30000);
});

await step('a question while nobody is at the box is told once, without its words, and the telephone answers it', async () => {
  fs.writeFileSync(path.join(HOME, 'expo.mjs'), `import http from 'node:http'; import fs from 'node:fs';
http.createServer((q, s) => { let t = ''; q.on('data', (d) => { t += d; }); q.on('end', () => { fs.appendFileSync('/home/agent/notices.jsonl', JSON.stringify([JSON.parse(t)].flat()) + '\\n'); s.end(JSON.stringify({ data: [{ status: 'ok', id: '1' }] })); }); }).listen(9099, '127.0.0.1');`);
  execFileSync('podman', ['exec', '-d', BOX, 'node', '/home/agent/expo.mjs']);
  const me = JSON.parse(fs.readFileSync(key, 'utf8')).id;
  await good('PATCH', `/gateway/v1/devices/${me}`, ask({ notices: { service: 'expo', token: 'ExponentPushToken[test]', about: ['needs', 'ended', 'said'], language: 'pt-BR' } }));
  await good('POST', `/gateway/v1/devices/${me}/actions`, ask({ action: 'try_notice' }));
  await until(() => told().length === 1, 'the notice that was tried', 10000);
  // the terminals typed in at the start say that somebody is here for five minutes
  await until(async () => !(await good('GET', '/box/v1/power')).state.here, 'nobody at the box', 330000);
  const { agents } = await good('GET', '/box/v1');
  const mode = agents.find((a) => a.id === 'claude').modes.find((m) => m.role === 'ask').id;
  const id = await open({ agent: 'claude', mode, message: { text: 'Create the file secret-plan.txt with the word ok in it.', images: [] } });
  const q = await until(async () => (await good('GET', `/box/v1/sessions/${id}/conversation`)).asks[0], 'its question');
  await until(() => told().length === 2, 'the notice', 20000);
  await sleep(4000); // nothing to wait for: that it is not told twice
  assert.equal(told().length, 2);
  const text = JSON.stringify(told()[1]);
  assert.match(text, /precisa de você/);
  assert.ok(text.includes(id), 'which session');
  assert.doesNotMatch(text, /secret-plan|Write|Create/);
  await good('POST', `/box/v1/sessions/${id}/answers`, answering(q.id, (q.options.find((o) => o.role === 'allow') || q.options[0]).id));
  await idle(id);
  assert.ok(fs.existsSync(path.join(HOME, 'lab', 'secret-plan.txt')));
});

await step('the whole box restarts: the telephone is still paired and goes on with its conversation', async () => {
  for (const a of [['stop', '-t', '10'], ['start']]) execFileSync('podman', [...a, BOX], { stdio: 'ignore' }); // `restart` finds its own port still taken
  await until(async () => (await call('GET', '/box/v1/sessions')).status === 200, 'the box', 60000);
  await until(async () => (await session(chat)).state === 'idle', 'its session', 60000);
  await good('POST', `/box/v1/sessions/${chat}/messages`, say('Which fruit did I ask for first? One word.'));
  await until(async () => /pineapple/i.test(await last(chat)), 'what it remembers');
});

await step('revoked, it is out at once, with what it had open', async () => {
  const heard = listen();
  await until(() => heard.text.includes('listening'), 'its line');
  device('revoke', 'Pocket', '--yes');
  await until(() => heard.text.includes('closed'), 'the line cut', 10000);
  await no('unpaired', 'GET', '/box/v1/sessions');
});

console.log(failed ? `${failed} FAILED` : 'ALL PASS');
process.exit(failed ? 1 : 0);
