// Side by side: the Studio page and the T3 page ("studio" and "t3" of ui.mjs), photographed at the same moments, on one sheet.
//   record.mjs OUT.png FROM "TEXT" 0.4,1,2,4,8 ["title"]     FROM is studio or t3: where the text is typed, by a real click and Enter
// Also prints when each word first shows on each side: the transcript is not asked, only the two pages.
import fs from 'node:fs';
import { attach } from './ui.mjs';

const [out, from, words, times, title] = process.argv.slice(2);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const pages = { studio: await attach('studio'), t3: await attach('t3') };
const p = pages[from];
const png = async (x) => (await x.send('Page.captureScreenshot', { format: 'jpeg', quality: 80 })).data;
// AT=x,y: another place to type in than the terminal or T3's composer (the Studio's Sysop panel: 1118,776)
const [x, y] = process.env.AT?.split(',').map(Number) || (from === 'studio' ? [760, 500] : [600, 756]);
for (const type of ['mousePressed', 'mouseReleased']) await p.send('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 });
await sleep(300);
await p.send('Input.insertText', { text: words });
await sleep(400);
const count = `(document.querySelector('main')||document.body).innerText.split(${JSON.stringify(words)}).length`;
const before = await pages.t3.evaluate(count);
for (const type of ['keyDown', 'keyUp']) await p.send('Input.dispatchKeyEvent', { type, key: 'Enter', code: 'Enter', windowsVirtualKeyCode: 13, ...(type === 'keyDown' ? { text: '\r' } : {}) });
const t0 = Date.now();
let seen = null;
const watch = (async () => { while (from === 'studio' && Date.now() - t0 < 6000) { if (await pages.t3.evaluate(count) > before) { seen = Date.now() - t0; return; } await sleep(40); } })();
const rows = [];
for (const t of times.split(',').map(Number)) {
  await sleep(Math.max(0, t0 + t * 1000 - Date.now()));
  const at = Date.now() - t0;
  const [a, b] = await Promise.all([png(pages.studio), png(pages.t3)]);
  rows.push({ at, a, b });
}
await watch;
if (from === 'studio') console.log(`in T3 after ${seen} ms`);
const html = `<body style="margin:0;background:#222;color:#eee;font:600 22px sans-serif;width:1640px"><h2 style="margin:14px">${title || words}</h2>${rows.map((r) => `<div style="margin:10px 14px 2px">Enter + ${(r.at / 1000).toFixed(1)} s</div><div style="display:flex;gap:10px;padding:0 14px"><img width=800 src="data:image/jpeg;base64,${r.a}"><img width=800 src="data:image/jpeg;base64,${r.b}"></div>`).join('')}</body>`;
const s = await attach('sheet');
await s.send('Emulation.setDeviceMetricsOverride', { width: 1640, height: 70 + rows.length * 578, deviceScaleFactor: 1, mobile: false });
await s.evaluate(`document.documentElement.innerHTML = ${JSON.stringify(html)}; Promise.all([...document.images].map((i) => i.decode()))`);
await s.shot(out);
process.exit(0);
