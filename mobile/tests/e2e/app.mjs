// What a person does with the app, on a box with real agents (app.sh runs this). Everything is done on the screen; the box is only looked at.
//   node app.mjs DIST CONTAINER HOME PORT [WAV] [only]
import { execFileSync } from 'node:child_process';
import { assert, fs, path, until } from '../../../box/tests/support/api/kit.mjs';
import { Phone } from './phone.mjs';
import { serve } from './serve.mjs';

const [, , DIST, BOX, HOME, port, wav = '', only = ''] = process.argv;
const SHOTS = process.env.E2E_SHOTS || path.join(DIST, 'shots');
const LONG = 150000;
const inBox = (...a) => execFileSync('podman', ['exec', '-w', '/home/agent', BOX, 'sh', '-c', 'export PATH=$PATH:/usr/local/lib/swarmbox/bin; exec "$@"', 'sh', ...a], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
const site = await serve(path.join(DIST, 'web'), Number(port));
const p = await Phone.open(site.url, { dir: path.join(DIST, 'browser'), flags: ['--lang=en-US', '--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream', ...(wav ? [`--use-file-for-fake-audio-capture=${wav}`] : [])] });

const RUN = String(Date.now() % 100000); // a box may have seen this before
const SERVER = 20000 + (Number(RUN) % 9000);
let failed = 0;
let shots = 0;
async function step(name, f) {
  if (only && !name.includes(only) && !name.startsWith('it pairs')) return;
  const t = Date.now();
  try { await f(); console.log('PASS', name, `${Date.now() - t} ms`); } catch (err) { failed += 1; console.log('FAIL', name, String(err.stack).slice(0, 900), `${Date.now() - t} ms\n--- the screen:\n`, (await p.text().catch(() => '')).slice(-900)); }
  shots += 1;
  await p.shot(path.join(SHOTS, `${String(shots).padStart(2, '0')}-${name.split(/[ :,]/).slice(0, 4).join('-')}.png`)).catch(() => {});
}
const home = async () => { await p.go(`${site.url}/`); await p.sees(/Agents/); };
const tab = async (name) => { await home(); await until(() => p.eval(`(() => { const b = [...document.querySelectorAll('[role=tab], button, a')].find((x) => x.textContent.replace(/\\d+$/, '') === ${JSON.stringify(name)}); if (b) b.click(); return Boolean(b); })()`), `the tab ${name}`); };
/** Chooses in a sheet: the row, then what it offers. */
const pick = async (row, choice) => { await p.tap(row); await p.tap(choice); };
const begin = async ({ folder = 'lab', mode, own = false, text }) => {
  await home();
  await p.tap('New agent');
  await p.fill('What should it do?', text);
  await pick('Agent', 'Claude Code').catch(() => p.tap('✓ Claude Code'));
  await p.tap('Where');
  if (await until(async () => (await p.has(folder) ? 1 : await p.has('Look for a folder') && 2), 'the folders') === 2) { for (const f of ['Look for a folder', folder, 'Use this folder']) await p.tap(f); } else await p.tap(folder);
  await pick('Mode', mode);
  if (own) await p.tap('In a branch of its own');
  await p.tap('Start');
};

const repo = path.join(HOME, 'lab', 'shop');
if (!fs.existsSync(repo)) {
  fs.mkdirSync(repo, { recursive: true });
  const git = (...a) => execFileSync('git', ['-C', repo, '-c', 'user.name=t', '-c', 'user.email=t@t', ...a], { stdio: 'ignore' });
  git('init', '-q', '-b', 'main');
  fs.writeFileSync(path.join(repo, 'fruit.txt'), 'apple\n');
  git('add', '.');
  git('commit', '-qm', 'first');
  inBox('git', 'config', '--global', 'user.name', 'Test');
  inBox('git', 'config', '--global', 'user.email', 'test@example.com');
}
await until(async () => { const r = await fetch(`http://127.0.0.1:${port}/device/gateway/v1`); return r.ok && (await r.json()).box; }, 'the gateway', 60000);

await step('it pairs with the address alone, and says so when it is none', async () => {
  await p.sees(/wherever you are/);
  await p.fill('Address of your box', 'not an address');
  await p.tap('Connect');
  await p.sees(/That is not an address/);
  await p.fill('Address of your box', site.url);
  await p.tap('Connect');
  await p.sees(/Terminal|No agent is open|At rest/);
  assert.match(inBox('swarmbox', 'device'), /Phone/);
});

await step('an agent is opened with a sentence, asks before it writes, is allowed, and answers', async () => {
  fs.rmSync(path.join(HOME, 'lab', 'from-app.txt'), { force: true });
  await begin({ mode: 'Asks before it acts', text: 'Create the file from-app.txt with the one word kiwi in it. Then say only the word mango.' });
  await p.sees(/Asks to/, LONG);
  await p.shot(path.join(SHOTS, 'ask.png'));
  assert.ok(!fs.existsSync(path.join(HOME, 'lab', 'from-app.txt')), 'it wrote before it was allowed');
  await p.tap('Allow');
  await until(async () => { if (await p.has('Allow')) await p.tap('Allow', 2000).catch(() => {}); return /^mango\.?$/im.test(await p.text()); }, 'its answer', LONG);
  assert.match(fs.readFileSync(path.join(HOME, 'lab', 'from-app.txt'), 'utf8'), /kiwi/);
});

await step('the line falls while it is written to: it says so, sends again, and the message is there once', async () => {
  await until(async () => !(await p.has('Stop')), 'the agent at rest', LONG);
  inBox('pkill', '-KILL', '-f', 'gateway/main.mjs'); // of this test's own box
  await p.fill('Message', 'Say only the word papaya.');
  await p.tap('Send');
  await until(async () => /papaya/i.test((await p.text()).replaceAll('Say only the word papaya.', '')), 'the answer', LONG);
  await p.go(`${site.url}${await p.eval('location.pathname')}`); // the app again
  const t = await p.sees(/Say only the word papaya\./);
  assert.equal(t.split('Say only the word papaya.').length - 1, 1 + (/^Say only the word papaya/m.test(t.split('\n')[0]) ? 1 : 0), t);
});

await step('an agent in a branch of its own: what it did is read, committed and merged', async () => {
  await begin({ folder: 'shop', own: true, mode: 'Asks nothing', text: `Write the file one-${RUN}.txt in this folder with one line that says from the phone. Do not commit. Do nothing else. Then say only the word written.` });
  await p.sees(/^written\.?$/im, LONG);
  await p.tap('More');
  await until(() => p.eval(`(() => { const b = [...document.querySelectorAll('[role=button]')].find((x) => x.checkVisibility() && x.textContent.startsWith('sb/')); if (b) b.click(); return Boolean(b); })()`), 'its branch in the menu');
  await p.sees(/1 not committed/, 30000);
  await p.shot(path.join(SHOTS, 'branch.png'));
  await p.tap('Ask to commit');
  await p.sees(/1 commit to merge/, LONG);
  await p.tap(`one-${RUN}.txt`);
  await p.sees(/\+from the phone/);
  await p.shot(path.join(SHOTS, 'diff.png'));
  await p.eval('history.back()');
  await p.tap('Merge into main');
  await p.tap('Confirm', 4000).catch(() => {}); // when the box asks for the person
  await until(() => fs.existsSync(path.join(repo, `one-${RUN}.txt`)), 'the merge', LONG);
});

await step('a terminal: a line is typed and its answer is read', async () => {
  await home();
  await p.tap('New agent');
  await pick('Agent', 'Terminal');
  await p.tap('Start');
  await p.fill('Type a command', 'echo from-the-$((40 + 2))');
  await p.tap('Send');
  await p.sees(/from-the-42/);
  await p.tap('More');
  await p.tap('Close');
  await p.tap('Close');
  await p.sees(/New agent|Agents/);
});

await step('a bot answers, asks before it acts, and is allowed', async () => {
  if (!/idle|working/.test(inBox('swarmbox-addon', 'list'))) inBox('swarmbox-addon', 'install', 'sysop');
  await until(async () => (await p.go(`${site.url}/bot/block?id=sysop&block=settings`), p.sees(/What it may do alone/, 8000).catch(() => null)), 'the bot', 90000);
  await p.tap('What it may do alone');
  await p.tap('Asks for everything').catch(() => p.tap('✓ Asks for everything'));
  await p.tap('Confirm', 4000).catch(() => {});
  await p.sees(/Asks for everything/);
  await p.go(`${site.url}/bot/sysop`);
  fs.rmSync(path.join(HOME, 'lab', 'by-app'), { force: true });
  inBox('swarmbox-tabs', 'open', '--cwd', '/home/agent/lab', '--name', `errand-${RUN}`);
  await p.fill('Ask Sysop', `In the tab named errand-${RUN}, run exactly this command: touch /home/agent/lab/by-app`);
  await p.tap('Send');
  await p.sees(/Wants to/, LONG);
  await p.shot(path.join(SHOTS, 'wish.png'));
  await until(async () => { if (await p.has('Allow')) { await p.tap('Allow', 2000).catch(() => {}); await p.tap('Confirm', 2000).catch(() => {}); } return fs.existsSync(path.join(HOME, 'lab', 'by-app')); }, 'the command to run', LONG);
  await until(async () => { if (await p.has('Allow')) { await p.tap('Allow', 2000).catch(() => {}); await p.tap('Confirm', 2000).catch(() => {}); } return !(await p.has('Stop')); }, 'the end of its turn', LONG);
});

if (wav) {
  await step('what is said comes to the field before it goes anywhere', async () => {
    await p.go(`${site.url}/bot/sysop`);
    await p.tap('Speak');
    await p.sees(/Done/);
    await new Promise((ok) => { setTimeout(ok, 11500); }); // the length of what is said
    await p.tap('Listening…');
    const said = await until(() => p.eval(`(document.querySelector('textarea') || {}).value`), 'the words', 60000);
    assert.match(said, /country/i);
  });
}

await step('the box: a server is shared with a confirmation, the box is kept awake, a setting is changed', async () => {
  execFileSync('podman', ['exec', '-d', '-w', '/home/agent/lab/shop', BOX, 'python3', '-m', 'http.server', String(SERVER), '--bind', '127.0.0.1']);
  await p.go(`${site.url}/box/previews`);
  await p.sees(new RegExp(`Port ${SERVER}`));
  await until(() => p.eval(`(() => { const b = [...document.querySelectorAll('[role=button]')].find((x) => x.textContent.includes('Port ${SERVER}')); if (b) b.click(); return Boolean(b); })()`), 'the server');
  await p.tap('Share');
  await p.tap('Confirm');
  await p.sees(/Shared/);
  assert.match(inBox('swarmbox', 'preview', 'list'), new RegExp(SERVER));
  await p.go(`${site.url}/box/power`);
  await p.tap('Keep awake for 2 hours');
  await p.tap('Confirm', 4000).catch(() => {});
  await p.sees(/Let it sleep/);
  assert.match(inBox('swarmbox', 'power', '--json'), /"id": ?"phone"/);
  await p.tap('Let it sleep');
  await p.tap('Confirm');
  await until(() => p.has('Keep awake for 2 hours'), 'that it may sleep');
  assert.doesNotMatch(inBox('swarmbox', 'power', '--json'), /"id": ?"phone"/);
  await p.go(`${site.url}/box/settings`);
  await p.tap('Days a closed chat is kept');
  await p.fill('Days a closed chat is kept', '12');
  await p.tap('Save');
  await p.tap('Confirm', 4000).catch(() => {});
  await until(() => p.where('Days a closed chat is kept, 12'), 'the new value');
});

await step('every other page of the box opens', async () => {
  for (const [at, what] of [['jobs', /Nothing is under way|Done/], ['logins', /Claude Code/], ['addons', /Installed/], ['usage', /tokens/], ['storage', /free of/], ['about', /Version/], ['phone', /What this phone may do/]]) { await p.go(`${site.url}/box/${at}`); await p.sees(what); }
  await tab('Bots');
  await p.sees(/Routines/);
});

await step('unpaired in the box, it says so and is let in again', async () => {
  await home();
  const id = JSON.parse(await p.eval(`localStorage.getItem(Object.keys(localStorage).find((k) => k.startsWith('box.')))`)).device;
  inBox('swarmbox', 'device', 'revoke', id, '--yes');
  await p.sees(/no longer paired/);
  await p.tap('This phone is no longer paired with the box.');
  await p.sees(/wherever you are/);
  await p.fill('Address of your box', site.url);
  await p.tap('Connect');
  await p.sees(/At rest|Working|Need you/);
});

assert.deepEqual(p.errors, [], 'errors of the app');
console.log(failed ? `${failed} FAILED` : 'ALL PASS');
p.close();
site.stop();
await new Promise((ok) => { p.proc.exitCode === null && !p.proc.signalCode ? p.proc.once('exit', ok) : ok(); });
process.exit(failed ? 1 : 0);
