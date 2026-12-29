// The Web Studio in a headless Chromium inside the box (studio.sh): everything is done by pressing and typing on the page; the API only tells what came of it.
import { execFileSync } from 'node:child_process';
import { assert, client, fs, opening, path, until } from '../support/core/kit.mjs';
import * as bots from '../support/bots/kit.mjs';
import { Page } from '../support/t3/page.mjs';
import { yes } from '../support/yes.mjs';

const [, , agent = 'claude', only = ''] = process.argv;
const LONG = 120000;
const URL = 'http://127.0.0.1:7681/';
const api = client('/tmp/swarmbox/core/box.sock');
const tabs = (...a) => JSON.parse(execFileSync('swarmbox-tabs', a, { encoding: 'utf8' }));
const list = async () => (await api.get('/v1/sessions')).sessions;
let failed = 0;
let page;
async function step(name, f) {
  if (only && !name.includes(only)) return;
  const t = Date.now();
  try { const note = await f(); console.log('PASS', name, note ? `(${note})` : '', `${Date.now() - t} ms`); } catch (err) { failed += 1; console.log('FAIL', name, String(err.stack).slice(0, 900), `${Date.now() - t} ms`); }
  await page?.shot(`/tmp/shots/${name.replace(/[^a-z0-9]+/gi, '-').slice(0, 50)}.png`).catch(() => {});
}
const open = async (o) => {
  const p = await Page.open(URL, { dir: fs.mkdtempSync('/tmp/studio-'), ...o });
  await p.sees(/Skip tour/);
  await p.press('Skip tour');
  return p;
};
const type = async (words) => { await page.call('Input.insertText', { text: words }); await page.key('Enter'); };
/** The session of this name, wherever it is on the page now: pressed on its name. */
async function pick(name) {
  const at = await until(() => page.eval(`(() => { const e = [...document.querySelectorAll('body *')].filter((x) => x.checkVisibility() && !x.childElementCount && x.textContent.trim() === ${JSON.stringify(name)}).at(-1); if (!e) return null; e.scrollIntoView({ block: 'nearest' }); const r = e.getBoundingClientRect(); return [r.x + 5, r.y + r.height / 2]; })()`), `the session ${name}`);
  for (const type of ['mousePressed', 'mouseReleased']) await page.call('Input.dispatchMouseEvent', { type, x: at[0], y: at[1], button: 'left', clickCount: 1 });
}
const PANE = "document.querySelector('.chat-pane:not([hidden])')";
const answers = () => page.eval(`[...(${PANE}?.querySelectorAll('.c-answer') || [])].map((e) => e.innerText).join('\\n')`);
const folder = path.join(process.env.HOME, 'lab', 'page');
fs.mkdirSync(folder, { recursive: true });

page = await open({});
let made;
await step('an agent is opened from the page and asked in its terminal, and its answer is on the page', async () => {
  const before = (await list()).map((s) => s.id);
  await page.press('New agent');
  await until(() => page.eval("document.activeElement?.classList.contains('nag-input')"), 'its search');
  await page.call('Input.insertText', { text: '~/lab/page' });
  await until(() => page.eval("document.querySelector('.nag-list')?.innerText.includes('page')"), 'the folder');
  await page.key('Enter');
  await page.sees(/Open as|Start /);
  if (agent === 'claude') await page.press('Claude Code');
  await page.shot('/tmp/shots/new-agent.png');
  await page.eval("document.querySelector('.nag-cta').focus()");
  await page.key('Enter');
  made = await until(async () => (await list()).find((s) => !before.includes(s.id) && s.agent), 'its session', 20000);
  await until(async () => ['idle', 'waiting'].includes((await api.session(made.id)).state), 'the agent', LONG);
  const { tab } = tabs('watch', '--once').tabs.find((x) => x.session === made.id);
  if ((await api.session(made.id)).state === 'waiting') await yes(tab);
  await until(async () => (await api.session(made.id)).state === 'idle', 'the agent idle', LONG);
  await until(() => page.eval("Boolean(document.activeElement?.closest('.term-pane.active'))"), 'the keyboard in its terminal');
  await type('Write the word banana in capital letters. Only the word.');
  await until(() => tabs('screen', tab).text.includes('BANANA'), 'the answer in the terminal', LONG);
  return made.agent;
});

await step('a chat opened elsewhere is on the page, and what is written there is answered there', async () => {
  const { id } = (await api.post('/v1/sessions', opening({ agent, view: 'chat', folder: { root: 'home', path: 'lab/page' }, title: 'From the phone', message: { text: 'My favourite fruit is the pineapple. Say ok.', images: [] } }))).session;
  assert.equal(await page.eval("document.body.innerText.includes('From the phone')"), false, 'the Chat is off on the page until a person turns it on');
  execFileSync('swarmbox', ['setting', 'set', 'chat.enabled', '1'], { stdio: 'pipe' });
  await page.sees(/From the phone/);
  await pick('From the phone');
  await until(() => page.eval(`Boolean(${PANE}?.querySelector('textarea'))`), 'its composer');
  await until(async () => (await api.session(id)).state === 'idle', 'its first answer', LONG);
  await page.eval(`${PANE}.querySelector('textarea').focus()`);
  await type('What is my favourite fruit? One word.');
  await until(async () => /pineapple/i.test(await answers()), 'the answer on the page', LONG);
});

await step('the gateway falls: the page comes back by itself with the same session before it', async () => {
  const pid = () => execFileSync('sh', ['-c', "ps -eo pid=,args= | grep '[g]ateway/main.mjs' | awk '{print $1}'"], { encoding: 'utf8' }).trim();
  const was = pid();
  process.kill(Number(was));
  await until(() => pid() && pid() !== was, 'another gateway', 60000);
  await until(() => page.eval("document.getElementById('conn-card').dataset.state === 'none'"), 'the page connected again', 60000); // one that is back at once is not even told
  assert.match(await answers(), /pineapple/i);
  await page.eval(`${PANE}.querySelector('textarea').focus()`);
  await type('And now that fruit in capital letters. One word.');
  await until(async () => /PINEAPPLE/.test(await answers()), 'the next answer', LONG);
});
await step('no error of a script on the desk', async () => assert.deepEqual(page.errors, []));
page.close();

page = await open({ width: 390, height: 844, mobile: true });
await step('on a telephone: the sessions are in the menu, and a chat is read and answered', async () => {
  await page.press('Open menu');
  await page.sees(/From the phone/);
  await page.shot('/tmp/shots/telephone-menu.png');
  await pick('From the phone');
  await until(async () => /PINEAPPLE/.test(await answers()), 'what was said on the desk');
  await page.eval(`${PANE}.querySelector('textarea').focus()`);
  await page.call('Input.insertText', { text: 'Write the word cherry in capital letters. Only the word.' });
  await page.press('Send');
  await until(async () => /CHERRY/.test(await answers()), 'the answer', LONG);
  assert.equal(await page.eval('document.documentElement.scrollWidth <= innerWidth'), true, 'wider than the telephone');
});
await step('no error of a script on the telephone', async () => assert.deepEqual(page.errors, []));
page.close();

if (fs.existsSync('/tmp/mic.wav')) {
  execFileSync('swarmbox-addon', ['install', 'sysop'], { stdio: 'pipe' });
  const sysop = bots.client('/tmp/swarmbox/bots/bots.sock');
  await until(async () => (await sysop.view()).bot.state === 'idle', 'the Sysop ready', 60000);
  await until(() => fetch(`${URL}voice/v1`).then((r) => r.ok, () => false), 'the voice ready', 60000);
  page = await open({ flags: ['--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream', '--use-file-for-fake-audio-capture=/tmp/mic.wav'] });
  await step('what is said into the microphone of the page is a turn of the Sysop, in the words that were said', async () => {
    const app = (state, ms) => until(() => page.eval(`document.getElementById('app').dataset.voiceState === '${state}'`), `the microphone ${state}`, ms);
    await page.eval("localStorage.setItem('swarmbox-voice-engine', 'box')");
    await until(() => page.eval("(() => { const b = document.getElementById('btn-mic'); return Boolean(b && b.offsetParent && !b.disabled); })()"), 'Speak');
    await page.eval("document.getElementById('btn-mic').click()");
    await app('recording', 15000);
    await new Promise((ok) => { setTimeout(ok, 12000); }); // the recording is 11 s long, and begins again
    await page.eval("document.getElementById('btn-desktop-rec-send').click()");
    const turn = await until(async () => (await sysop.view()).turns.find((x) => /country/i.test(x.text || '')), 'the words as a turn', 60000);
    await until(async () => (await sysop.view()).turns.find((x) => x.id === turn.id).ended_at, 'the answer', LONG);
    assert.deepEqual(page.errors, []);
    return turn.text;
  });
  page.close();
}
console.log(failed ? `${failed} FAILED` : 'ALL PASS');
process.exit(failed ? 1 : 0);
