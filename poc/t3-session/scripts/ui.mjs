// Drives one headless Chromium over CDP, for the evidence of the report. The browser stays up between calls (UI_PORT, profile in UI_DIR).
//   ui.mjs start | stop | pages
//   ui.mjs open NAME URL [WxH]     a page of its own, known as NAME afterwards       (URL from the environment UI_URL when it is "-")
//   ui.mjs shot NAME FILE          ui.mjs text NAME        ui.mjs eval NAME JS        ui.mjs click NAME X Y        ui.mjs type NAME TEXT
//   ui.mjs key NAME KEY            Enter, Escape, ...
import { spawn } from 'node:child_process';
import { createRequire } from 'node:module';
import fs from 'node:fs';

const WebSocket = createRequire('/usr/local/share/swarmbox/herdr-web/package.json')('ws');
const DIR = process.env.UI_DIR || '/tmp/t3poc-ui';
const PORT = Number(process.env.UI_PORT || 9444);
const [cmd, name, ...rest] = process.argv.slice(2);
const api = async (p, o) => (await fetch(`http://127.0.0.1:${PORT}${p}`, o)).json();
const namesFile = `${DIR}/names.json`;
const names = () => { try { return JSON.parse(fs.readFileSync(namesFile, 'utf8')); } catch { return {}; } };

export async function attach(n) {
  const t = (await api('/json')).find((x) => x.id === names()[n]?.id);
  if (!t) throw new Error(`no page ${n}`);
  const ws = new WebSocket(t.webSocketDebuggerUrl);
  await new Promise((r, j) => { ws.on('open', r); ws.on('error', j); });
  let id = 0;
  const wait = new Map();
  ws.on('message', (d) => { const m = JSON.parse(d); if (wait.has(m.id)) { const { r, j } = wait.get(m.id); wait.delete(m.id); m.error ? j(new Error(m.error.message)) : r(m.result); } });
  const send = (method, params = {}) => new Promise((r, j) => { id += 1; wait.set(id, { r, j }); ws.send(JSON.stringify({ id, method, params })); });
  const size = names()[n].size;
  await send('Emulation.setDeviceMetricsOverride', { width: size[0], height: size[1], deviceScaleFactor: size[0] < 600 ? 2 : 1, mobile: size[0] < 600 });
  const evaluate = async (expression) => {
    const r = await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
    if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text);
    return r.result.value;
  };
  return { send, evaluate, close: () => ws.close(), shot: async (f) => fs.writeFileSync(f, Buffer.from((await send('Page.captureScreenshot', { format: 'png' })).data, 'base64')) };
}

async function main() {
  fs.mkdirSync(DIR, { recursive: true });
  if (cmd === 'start') {
    const p = spawn('chromium', ['--headless=new', '--no-sandbox', '--disable-gpu', '--hide-scrollbars', `--remote-debugging-port=${PORT}`, `--user-data-dir=${DIR}/profile`, '--window-size=1280,860', 'about:blank'], { detached: true, stdio: 'ignore' });
    fs.writeFileSync(`${DIR}/pid`, String(p.pid)); p.unref();
    for (let i = 0; i < 50; i += 1) { try { await api('/json/version'); return console.log('up'); } catch { await new Promise((r) => setTimeout(r, 200)); } }
    throw new Error('chromium did not start');
  }
  if (cmd === 'stop') return process.kill(Number(fs.readFileSync(`${DIR}/pid`, 'utf8')));
  if (cmd === 'open') {
    const url = rest[0] === '-' ? process.env.UI_URL : rest[0];
    const t = await api(`/json/new?${encodeURIComponent(url)}`, { method: 'PUT' });
    const size = (rest[1] || '1280x860').split('x').map(Number);
    fs.writeFileSync(namesFile, JSON.stringify({ ...names(), [name]: { id: t.id, size } }));
    return undefined;
  }
  const p = await attach(name);
  if (cmd === 'shot') await p.shot(rest[0]);
  if (cmd === 'text') console.log(await p.evaluate('document.body.innerText'));
  if (cmd === 'eval') console.log(JSON.stringify(await p.evaluate(rest[0]), null, 1));
  if (cmd === 'click') for (const type of ['mouseMoved', 'mousePressed', 'mouseReleased']) await p.send('Input.dispatchMouseEvent', { type, x: Number(rest[0]), y: Number(rest[1]), button: 'left', clickCount: 1 });
  if (cmd === 'type') await p.send('Input.insertText', { text: rest[0] });
  if (cmd === 'key') for (const type of ['keyDown', 'keyUp']) await p.send('Input.dispatchKeyEvent', { type, key: rest[0], code: rest[0], windowsVirtualKeyCode: { Enter: 13, Escape: 27, Tab: 9 }[rest[0]], ...(type === 'keyDown' && rest[0] === 'Enter' ? { text: '\r' } : {}) });
  p.close();
}
if (import.meta.url === `file://${process.argv[1]}`) main().then(() => process.exit(0), (e) => { console.error(e.message); process.exit(1); });
