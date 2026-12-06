// Screenshots of the web app, driven through headless Chromium over CDP (no node_modules: Node's global WebSocket).
//
//   node scripts/shots.mjs <base-url> <steps.json|walk> <outDir>
//   node scripts/shots.mjs --lint <steps.json>...     (checks step files without playing them: exit 1 on a finding)
//
// Usually run through scripts/shots.sh, which builds and serves the app and passes <base-url>. Chromium runs on a
// throw-away profile and is stopped by its PID at the end. Exit 1 when a step fails (the rest are skipped).
//
// A steps file is a JSON array of steps. When the first step is not a `nav`, the page opens at `?demo` first.
//   ["nav","?demo#/agents/t1"]  open a URL, relative to the served app (the theme and textScale set below are added)
//   ["back"]                    history.back()
//   ["clear"]                   forgets what the app kept in the browser (storage of the served origin); the next
//                               `nav` starts it fresh
//   ["theme","latte"]           Latte (or "mocha"; "light" or "dark" in any family) from now on: reloads with ?theme=
//   ["family","nord"]           a theme family (catppuccin, purple-glow, tokyo-night, nord, rose-pine; null for the
//                               box's) from now on: reloads the page with ?family=
//   ["textScale",2]             text at 2× from now on: reloads the page with ?textScale= (1 for the platform's)
//   ["platform","ios"]          iOS (or "android", or null for the browser's) from now on: reloads with ?platform=, so
//                               the app's adaptive pieces (dialogs, sheets, page transitions, scroll) take that look
//                               Each of these reloads the page's URL, and a screen opened by a tap is often not in it (the
//                               router's push): set them first, or `nav` to a deep link after them.
//   ["size",w,h,dpr?]           the viewport in CSS pixels (a 2× phone screen; dpr 3 for a 3× one, as the store's
//                               iPhone sizes)
//   ["shot","name"]             <outDir>/<name>.png
//   ["series","name",n,ms]      n shots ms apart (<name>-01.png …), timed from the first, not from each write: an
//                               animation or a pulse over n×ms
//   ["click","label",nth?]      a tap on the element whose semantics label contains "label" (case ignored; the
//                               shortest match first, nth picks another; "=label" matches the whole label only;
//                               "#home.inbox" the element whose Semantics identifier is home.inbox, which no change of
//                               words moves: prefer it)
//   ["hold","label",nth?]       a long press (900 ms) on it
//   ["expect","label"]          fails unless such a label (or "#identifier") is on screen within 4 s
//   ["screen","lens"]           fails unless the screen whose root is ScreenAnchor('lens') (identifier screen.lens) is
//                               on screen within 4 s: the walk's anchor for "this screen opened"
//   ["dismiss","inbox-sheet"]   closes that sheet (a ScreenAnchor) with a tap on the scrim at the top of the screen, and
//                               taps again until its anchor is gone; fails after three tries (a key, as Escape, would
//                               switch the app to its keyboard focus highlight)
//   ["route","/usage/agents"]   fails unless the router's location is that within 4 s (window.swarmboxRoute, which
//                               the web build keeps; a push, which leaves the URL alone, included); the query is
//                               compared only when the expected route has one
//   ["tap",x,y,"why"]           a tap at CSS pixels. Coordinates hit whatever is there (a head instead of a chevron):
//                               every step at coordinates (tap, doubletap, press, down) ends with a word that says why
//                               no anchor does (a scrim, a drag's start, a span of text), or the lint refuses the file
//   ["doubletap",x,y,"why"]           two quick finger taps there (a double tap: zoom a picture)
//   ["swipe",x1,y1,x2,y2,"hold"?]  a finger drag from one point to the other over 400 ms; with "hold" it stays down
//                               there (to take a gesture in progress, such as an edge-swipe back) until ["release"]
//   ["press",x,y,ms?,"why"]         a touch held still at CSS pixels for ms (900): a long press, where `hold` (the mouse)
//                               does not reach a row that screen readers can tap
//   ["down",x,y,"why"]          a finger down at CSS pixels, and kept down (a touch, not the mouse)
//   ["move",x,y]                that finger slides to x,y, in small steps (a scrub)
//   ["release"]                 lifts the finger a down or a swipe with "hold" left down; a shot before it catches the
//                               gesture in progress
//   ["type","text"]             text into the focused field
//   ["key","Enter"]             a key (Enter, Escape, Tab, Backspace, ArrowUp/Down/Left/Right, a letter, a digit,
//                               `,` `/` `[`), or a chord of it: "Meta+n", "Control+,", "Shift+Tab" (a hardware keyboard)
//   ["labels"]                  prints the semantics labels (to find what to click)
//   ["wait",ms]                 a pause
//   ["eval","js"]               prints the value of a JavaScript expression
//
// `walk` is the built-in tour: scripts/shots/walk.json in Mocha and Latte, on a 390×844 phone and a 1024×768 tablet,
// one theme as iOS and the other as Android (phone: Mocha iOS, Latte Android; tablet: the other way round); each shot
// is named <phone|tablet>-<mocha|latte>-<ios|android>-<name>. SB_SHOTS_SIZES=844x390,1366x1024 walks those sizes
// instead, each shot named <WxH>-<mocha|latte>-<ios|android>-<name>. A failed step names its screen: the next shot.
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const here = path.dirname(new URL(import.meta.url).pathname);
const readSteps = (file) => {
  const steps = JSON.parse(fs.readFileSync(file, 'utf8'));
  if (!Array.isArray(steps) || !steps.every(Array.isArray)) throw new Error(`${file}: not a JSON array of steps`);
  return steps;
};

// ---- The lint: what a steps file may say, checked before anything plays (shots.sh, check.sh and `--lint`).
const knownSteps = new Set([
  'nav', 'back', 'clear', 'theme', 'family', 'textScale', 'platform', 'size', 'shot', 'series', 'click', 'hold',
  'expect', 'screen', 'dismiss', 'route', 'tap', 'doubletap', 'swipe', 'press', 'down', 'move', 'release', 'type',
  'key', 'labels', 'wait', 'eval',
]);
// A step at coordinates, and where its reason goes: after x, y (and press's optional ms).
const atCoordinates = { tap: 3, doubletap: 3, down: 3, press: 3 };
const reasonOf = (s) => {
  const tail = s.slice(atCoordinates[s[0]]);
  if (s[0] === 'press' && typeof tail[0] === 'number') tail.shift();
  return typeof tail[0] === 'string' && tail[0].trim() ? tail[0] : null;
};

/** What is wrong with [steps] (from [file]), one line each: an unknown step, a coordinate without a reason, a bad series. */
function lint(steps, file) {
  const findings = [];
  for (const [i, s] of steps.entries()) {
    const at = `${file}: step ${i + 1} ${JSON.stringify(s)}`;
    const [op] = s;
    if (!knownSteps.has(op)) findings.push(`${at}: unknown step`);
    else if (op in atCoordinates && !reasonOf(s)) {
      findings.push(
        `${at}: a ${op} at coordinates hits whatever is drawn there; use an anchor (["click","#id"]), or say why ` +
          `none fits as its last item (["${op}",x,y,"scrim"])`,
      );
    } else if (op === 'series' && !(typeof s[1] === 'string' && s[1] && s[2] >= 2 && s[3] > 0)) {
      findings.push(`${at}: series is ["series","name",n,ms], with n of 2 or more`);
    }
  }
  return findings;
}

const args = process.argv.slice(2);
if (args[0] === '--lint') {
  const files = args.slice(1);
  if (!files.length) {
    console.error('usage: node scripts/shots.mjs --lint <steps.json>...');
    process.exit(2);
  }
  let findings = [];
  for (const file of files) {
    try {
      const rel = path.relative(process.cwd(), file);
      findings = findings.concat(lint(readSteps(file), rel && !rel.startsWith('..') ? rel : file));
    } catch (e) {
      findings.push(`${file}: ${e.message}`);
    }
  }
  for (const f of findings) console.error(`shots lint: ${f}`);
  if (!findings.length) console.log(`shots lint: ${files.length} file(s) clean`);
  process.exit(findings.length ? 1 : 0);
}
const [base, stepsArg, outDir] = args;
if (!base || !stepsArg || !outDir) {
  console.error('usage: node scripts/shots.mjs <base-url> <steps.json|walk> <outDir>');
  process.exit(2);
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
class StepError extends Error {}

// ---- Chromium, on its own profile, with the DevTools port it picks itself.
const profile = fs.mkdtempSync(path.join(process.env.TMPDIR || os.tmpdir(), 'swarmbox-shots-'));
const chromium = process.env.SB_CHROMIUM || 'chromium';
const browser = spawn(
  chromium,
  [
    '--headless=new',
    '--no-sandbox',
    '--disable-gpu',
    '--no-first-run',
    '--no-default-browser-check',
    '--hide-scrollbars',
    '--remote-debugging-address=127.0.0.1',
    '--remote-debugging-port=0',
    `--user-data-dir=${profile}`,
    'about:blank',
  ],
  { stdio: 'ignore' },
);
let browserExited = false;
browser.on('exit', () => (browserExited = true));
browser.on('error', (e) => {
  browserExited = true;
  console.error(`shots: cannot start ${chromium}: ${e.message}`);
});

let ws;
async function cleanup() {
  try {
    ws?.close();
  } catch {}
  if (!browserExited && browser.pid) {
    browser.kill('SIGTERM');
    for (let i = 0; i < 50 && !browserExited; i++) await sleep(100);
    if (!browserExited) browser.kill('SIGKILL');
    for (let i = 0; i < 20 && !browserExited; i++) await sleep(100);
  }
  fs.rmSync(profile, { recursive: true, force: true });
}
for (const sig of ['SIGINT', 'SIGTERM']) {
  process.on(sig, async () => {
    await cleanup();
    process.exit(130);
  });
}

async function connect() {
  const portFile = path.join(profile, 'DevToolsActivePort');
  let port;
  for (let i = 0; i < 150 && !port; i++) {
    if (browserExited) throw new Error(`${chromium} exited before it listened`);
    try {
      port = fs.readFileSync(portFile, 'utf8').split('\n')[0].trim();
    } catch {}
    if (!port) await sleep(100);
  }
  if (!port) throw new Error(`${chromium} did not open its DevTools port`);
  let target;
  for (let i = 0; i < 50 && !target; i++) {
    try {
      target = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === 'page');
    } catch {}
    if (!target) await sleep(100);
  }
  if (!target) throw new Error('no page target in Chromium');
  ws = new WebSocket(target.webSocketDebuggerUrl);
  await new Promise((resolve, reject) => {
    ws.addEventListener('open', resolve);
    ws.addEventListener('error', () => reject(new Error('cannot reach Chromium over CDP')));
  });
}

// ---- CDP plumbing.
let nextId = 0;
const pending = new Map();
const listeners = new Map();
function onMessage(e) {
  const m = JSON.parse(e.data);
  if (m.id && pending.has(m.id)) {
    pending.get(m.id)(m);
    pending.delete(m.id);
  } else if (m.method) {
    for (const f of listeners.get(m.method) ?? []) f(m.params);
  }
}
const send = (method, params = {}) =>
  new Promise((resolve, reject) => {
    const id = ++nextId;
    pending.set(id, (m) => (m.error ? reject(new Error(`${method}: ${m.error.message}`)) : resolve(m.result)));
    ws.send(JSON.stringify({ id, method, params }));
  });
const once = (method, timeout) =>
  new Promise((resolve) => {
    const list = listeners.get(method) ?? [];
    const f = (p) => {
      clearTimeout(timer);
      listeners.set(method, (listeners.get(method) ?? []).filter((g) => g !== f));
      resolve(p);
    };
    const timer = setTimeout(() => f(null), timeout);
    listeners.set(method, [...list, f]);
  });
async function evaluate(expression) {
  const r = await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
  if (r.exceptionDetails) throw new StepError(`eval: ${r.exceptionDetails.exception?.description ?? r.exceptionDetails.text}`);
  return r.result?.value;
}

// ---- The page.
let width = 390;
let height = 844;
let scale = 2;
const params = {}; // theme, family, textScale, platform: added to every URL opened
const metrics = () =>
  send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: scale, mobile: width < 900 });

function withParams(url) {
  const u = new URL(url, base);
  for (const [k, v] of Object.entries(params)) {
    if (v == null) u.searchParams.delete(k);
    else u.searchParams.set(k, String(v));
  }
  // `?demo` is a flag: keep it bare rather than `demo=`.
  return u.href.replace(/([?&]demo)=(?=&|#|$)/, '$1');
}

// Flutter has drawn its first frames: its view is in the page and its semantics placeholder (or tree) is there.
async function flutterReady() {
  for (let i = 0; i < 150; i++) {
    const ready = await evaluate(
      `!!document.querySelector('flutter-view, flt-glass-pane') && !!document.querySelector('flt-semantics-placeholder, flt-semantics-host')`,
    ).catch(() => false);
    if (ready) return sleep(1500);
    await sleep(100);
  }
  throw new StepError('the app did not start within 15 s');
}

async function open(url) {
  const href = withParams(url);
  const loaded = once('Page.loadEventFired', 30000);
  const r = await send('Page.navigate', { url: href });
  if (r.errorText) throw new StepError(`cannot open ${href}: ${r.errorText}`);
  if (!r.loaderId) return sleep(900); // the same document (only the hash changed): the router follows it
  await loaded;
  await flutterReady();
}

// What the app keeps (summaries, the chosen theme, a pairing) would leak from one run of steps into the next.
const clearStorage = () => send('Storage.clearDataForOrigin', { origin: new URL(base).origin, storageTypes: 'all' });

async function reloadWithParams() {
  await open(await evaluate('location.href'));
}

// Flutter's semantics tree, which the steps find labels in, exists only once its placeholder is clicked.
async function semantics() {
  const clicked = await evaluate(
    `(()=>{const p=document.querySelector('flt-semantics-placeholder'); if(p){p.click(); return true} return false})()`,
  );
  if (clicked) await sleep(500);
}

async function find(label, nth = 0) {
  await semantics();
  return evaluate(`(()=>{
    const q = ${JSON.stringify(String(label).toLowerCase())};
    const exact = q.startsWith('=');
    const anchor = q.startsWith('#');
    const text = (e) => (e.getAttribute('aria-label') || '') + ' ' + (e.textContent || '');
    const hits = (e) => anchor
      ? (e.getAttribute('flt-semantics-identifier') || '').toLowerCase() === q.slice(1)
      : exact
      ? [e.getAttribute('aria-label') || '', e.textContent || ''].some((t) => t.trim().toLowerCase() === q.slice(1))
      : text(e).toLowerCase().includes(q);
    const els = [...document.querySelectorAll('flt-semantics')]
      .filter(hits)
      .map((e) => [e, e.getBoundingClientRect()])
      .filter(([, r]) => r.width > 0 && r.height > 0);
    els.sort(([x], [y]) => (x.textContent || '').length - (y.textContent || '').length);
    const hit = els[${Number(nth) || 0}];
    if (!hit) return null;
    const r = hit[1];
    return [r.x + r.width / 2, r.y + r.height / 2];
  })()`);
}

// A label can take a moment to appear (an animation, a fetch): look for up to 4 s.
async function findOrFail(label, nth) {
  for (let i = 0; i < 20; i++) {
    const pos = await find(label, nth);
    if (pos) return pos;
    await sleep(200);
  }
  const what = String(label).startsWith('#') ? `with the identifier ${String(label).slice(1)}` : `labelled "${label}"`;
  throw new StepError(`no element ${what}${nth ? ` (#${nth})` : ''} on screen`);
}

// The router's location, as the app keeps it in window.swarmboxRoute (lib/router/route_probe.dart), for up to 4 s.
async function expectRoute(route) {
  const want = String(route);
  const same = (at) => (want.includes('?') ? at === want : at.split('?')[0] === want);
  let at;
  for (let i = 0; i < 20; i++) {
    at = await evaluate('window.swarmboxRoute ?? null');
    if (typeof at === 'string' && same(at)) return;
    await sleep(200);
  }
  throw new StepError(at == null ? 'the app does not say its route (window.swarmboxRoute)' : `the route is ${at}, not ${want}`);
}

const mouse = (type, x, y) => send('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 });
async function tap(x, y) {
  await mouse('mousePressed', x, y);
  await mouse('mouseReleased', x, y);
  // Long enough for a push or a sheet to finish opening (Cupertino's 500 ms is the longest).
  await sleep(900);
}

// A finger: touch events, so the app sees a touch (its slop, its drags), not a mouse.
let finger = null;
const touch = (type, points) => send('Input.dispatchTouchEvent', { type, touchPoints: points });
async function down(x, y) {
  finger = { x, y };
  await touch('touchStart', [{ x, y }]);
  await sleep(150);
}
async function move(x, y) {
  if (!finger) throw new StepError('move: no finger down (a down step first)');
  const steps = 10;
  for (let i = 1; i <= steps; i++) {
    const p = { x: finger.x + ((x - finger.x) * i) / steps, y: finger.y + ((y - finger.y) * i) / steps };
    await touch('touchMove', [p]);
    await sleep(16);
  }
  finger = { x, y };
  await sleep(300);
}
async function release() {
  finger = null;
  await touch('touchEnd', []);
  await sleep(500);
}

const keyCodes = { Enter: 13, Escape: 27, Tab: 9, Backspace: 8, ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40 };
const modifierBits = { Alt: 1, Control: 2, Meta: 4, Shift: 8 };
const modifierCodes = { Alt: ['AltLeft', 18], Control: ['ControlLeft', 17], Meta: ['MetaLeft', 91], Shift: ['ShiftLeft', 16] };
const punctuation = { ',': ['Comma', 188], '/': ['Slash', 191], '[': ['BracketLeft', 219], '.': ['Period', 190] };

/** A key step's spelling ("Meta+n", "Escape", "a") as CDP's key, code, virtual key code and modifiers. */
function keyChord(spec) {
  const parts = String(spec).split('+');
  const key = parts.pop() || '+';
  const mods = parts.filter((m) => m in modifierBits);
  const modifiers = mods.reduce((bits, m) => bits | modifierBits[m], 0);
  if (key in keyCodes) return { key, code: key, vk: keyCodes[key], mods, modifiers };
  if (/^[a-z]$/i.test(key)) return { key, code: `Key${key.toUpperCase()}`, vk: key.toUpperCase().charCodeAt(0), mods, modifiers, text: key };
  if (/^[0-9]$/.test(key)) return { key, code: `Digit${key}`, vk: key.charCodeAt(0), mods, modifiers, text: key };
  const [code, vk] = punctuation[key] ?? [key, 0];
  return { key, code, vk, mods, modifiers, text: key.length === 1 ? key : undefined };
}

async function labels() {
  await semantics();
  return evaluate(`[...document.querySelectorAll('flt-semantics')]
    .map((e) => (e.getAttribute('role') || '') + ':' + (e.getAttribute('aria-label') || e.textContent || '').slice(0, 70))
    .filter((x) => x.length > 1)
    .filter((v, i, a) => a.indexOf(v) === i)
    .join('\\n')`);
}

let shots = 0;
async function shoot(name, note) {
  const file = path.join(outDir, `${name}.png`);
  const r = await send('Page.captureScreenshot', { format: 'png' });
  fs.writeFileSync(file, Buffer.from(r.data, 'base64'));
  shots++;
  console.log(`shot ${file}${note ? ` (${note})` : ''}`);
}
let held = null; // where a swipe with "hold" left the finger
async function step(s, prefix) {
  const [op, a, b] = s;
  switch (op) {
    case 'nav':
      return open(a);
    case 'clear':
      return clearStorage();
    case 'back':
      await evaluate('history.back()');
      return sleep(1200);
    case 'theme':
      if (!['latte', 'mocha', 'light', 'dark'].includes(a)) {
        throw new StepError(`theme: "latte", "mocha", "light" or "dark", not ${JSON.stringify(a)}`);
      }
      params.theme = a;
      return reloadWithParams();
    case 'family':
      if (a !== null && !['catppuccin', 'purple-glow', 'tokyo-night', 'nord', 'rose-pine'].includes(a)) {
        throw new StepError(`family: one of the five families or null, not ${JSON.stringify(a)}`);
      }
      params.family = a;
      return reloadWithParams();
    case 'textScale':
      if (!(Number(a) > 0)) throw new StepError(`textScale: a positive number, not ${JSON.stringify(a)}`);
      params.textScale = Number(a) === 1 ? null : Number(a);
      return reloadWithParams();
    case 'platform':
      if (a !== 'ios' && a !== 'android' && a !== null) throw new StepError(`platform: "ios", "android" or null, not ${JSON.stringify(a)}`);
      params.platform = a;
      return reloadWithParams();
    case 'swipe': {
      const [x1, y1, x2, y2, hold] = s.slice(1);
      if (![x1, y1, x2, y2].every((v) => typeof v === 'number')) throw new StepError('swipe: [x1, y1, x2, y2, "hold"?]');
      // The pointer first goes there unpressed: without it, a press just after a semantics tap sometimes never reaches
      // the app (the drag does not start).
      await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: x1, y: y1 });
      await sleep(150);
      await mouse('mousePressed', x1, y1);
      await sleep(50);
      for (let i = 1; i <= 20; i++) {
        held = [x1 + ((x2 - x1) * i) / 20, y1 + ((y2 - y1) * i) / 20];
        await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: held[0], y: held[1], button: 'left', buttons: 1 });
        await sleep(20);
      }
      if (hold === 'hold') return sleep(300);
      await mouse('mouseReleased', x2, y2);
      held = null;
      return sleep(1200);
    }
    case 'release':
      if (finger) return release();
      if (!held) throw new StepError('release: no finger is down (a down, or a swipe with "hold", first)');
      await mouse('mouseReleased', held[0], held[1]);
      held = null;
      return sleep(1200);
    case 'press': {
      // A finger (a touch, not the mouse) held still on x, y: a long press where the semantics tree takes the mouse's.
      const [x, y] = s.slice(1);
      const ms = typeof s[3] === 'number' ? s[3] : 900;
      const at = [{ x, y }];
      await send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: at });
      await sleep(ms);
      await send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
      return sleep(1200);
    }
    case 'size':
      if (!(a > 0 && b > 0)) throw new StepError('size: [w, h, dpr?] in CSS pixels');
      width = a;
      height = b;
      scale = s[3] > 0 ? s[3] : 2;
      await metrics();
      return sleep(800);
    case 'shot':
      return shoot(`${prefix}${a}`);
    case 'series': {
      // On a clock from the first shot, so a slow capture does not stretch the series.
      const [n, ms] = [Number(b), Number(s[3])];
      const start = Date.now();
      for (let i = 0; i < n; i++) {
        await sleep(start + i * ms - Date.now());
        await shoot(`${prefix}${a}-${String(i + 1).padStart(2, '0')}`, `at ${((Date.now() - start) / 1000).toFixed(1)} s`);
      }
      return;
    }
    case 'click':
    case 'hold': {
      const [x, y] = await findOrFail(a, b);
      if (op === 'click') return tap(x, y);
      await mouse('mousePressed', x, y);
      await sleep(900);
      await mouse('mouseReleased', x, y);
      return sleep(1200);
    }
    case 'expect':
      await findOrFail(a);
      return;
    case 'screen':
      if (typeof a !== 'string' || !a) throw new StepError('screen: the name of a ScreenAnchor, as "lens"');
      await findOrFail(`#screen.${a}`);
      return;
    case 'dismiss': {
      if (typeof a !== 'string' || !a) throw new StepError('dismiss: the name of a sheet\'s ScreenAnchor, as "inbox-sheet"');
      for (let i = 0; i < 3; i++) {
        if (!(await find(`#screen.${a}`))) return;
        await tap(width / 2, 12);
        for (let j = 0; j < 10 && (await find(`#screen.${a}`)); j++) await sleep(200);
      }
      if (await find(`#screen.${a}`)) throw new StepError(`the sheet ${a} is still open after three taps on its scrim`);
      return;
    }
    case 'route':
      if (typeof a !== 'string' || !a.startsWith('/')) throw new StepError('route: a path, as "/sysop"');
      return expectRoute(a);
    case 'tap':
      return tap(a, b);
    case 'doubletap':
      // A finger, twice: the semantics tree takes a mouse click for a single tap action.
      for (let i = 0; i < 2; i++) {
        await touch('touchStart', [{ x: Number(a), y: Number(b) }]);
        await touch('touchEnd', []);
        await sleep(60);
      }
      return sleep(900);
    case 'down':
      return down(Number(a), Number(b));
    case 'move':
      return move(Number(a), Number(b));
    case 'type':
      await send('Input.insertText', { text: String(a) });
      return sleep(300);
    case 'key': {
      const k = keyChord(a);
      const modKey = (type, m) => {
        const [code, vk] = modifierCodes[m];
        return send('Input.dispatchKeyEvent', { type, key: m, code, windowsVirtualKeyCode: vk, nativeVirtualKeyCode: vk, modifiers: k.modifiers });
      };
      for (const m of k.mods) await modKey('rawKeyDown', m);
      // A character types only without a command modifier (Shift is fine): Meta+n is a shortcut, not an "n".
      const text = k.modifiers & ~modifierBits.Shift ? undefined : k.text;
      for (const type of ['keyDown', 'keyUp']) {
        await send('Input.dispatchKeyEvent', {
          type, key: k.key, code: k.code, windowsVirtualKeyCode: k.vk, nativeVirtualKeyCode: k.vk, modifiers: k.modifiers,
          ...(type === 'keyDown' ? { text } : {}),
        });
      }
      for (const m of [...k.mods].reverse()) await modKey('keyUp', m);
      return sleep(500);
    }
    case 'labels':
      return console.log(await labels());
    case 'wait':
      return sleep(Number(a) || 0);
    case 'eval':
      return console.log(await evaluate(String(a)));
    default:
      throw new StepError(`unknown step ${JSON.stringify(op)}`);
  }
}

// The screen a step belongs to, for a failure: the name of the next shot (the one the step leads to).
const screenOf = (steps, i) => steps.slice(i).find(([op]) => op === 'shot')?.[1];

async function play(steps, prefix = '') {
  if (steps[0]?.[0] !== 'nav') await open('?demo');
  for (const [i, s] of steps.entries()) {
    try {
      await step(s, prefix);
    } catch (e) {
      const screen = screenOf(steps, i);
      const where = [prefix.replace(/-$/, ''), screen && `screen ${screen}`].filter(Boolean).join(', ');
      throw new StepError(`step ${i + 1} ${JSON.stringify(s)}${where ? ` (${where})` : ''}: ${e.message}`);
    }
  }
}

// The walk's viewports: a phone and a tablet, or the list in SB_SHOTS_SIZES (`844x390,1366x1024`, each named by its
// size).
function walkSizes() {
  const list = process.env.SB_SHOTS_SIZES;
  if (!list) {
    return [
      ['phone', 390, 844],
      ['tablet', 1024, 768],
    ];
  }
  return list.split(',').map((size) => {
    const m = /^(\d+)x(\d+)$/.exec(size.trim());
    if (!m) throw new Error(`SB_SHOTS_SIZES: ${size} is not WxH`);
    return [m[0], Number(m[1]), Number(m[2])];
  });
}

let status = 0;
try {
  fs.mkdirSync(outDir, { recursive: true });
  const walk = stepsArg === 'walk';
  const file = walk ? path.join(here, 'shots', 'walk.json') : stepsArg;
  const steps = readSteps(file);
  const findings = lint(steps, path.basename(file));
  if (findings.length) throw new StepError(`the steps do not pass the lint:\n  ${findings.join('\n  ')}`);
  await connect();
  ws.addEventListener('message', onMessage);
  await send('Page.enable');
  await send('Runtime.enable');
  listeners.set('Runtime.exceptionThrown', [
    (p) => console.error(`page: uncaught ${p.exceptionDetails?.exception?.description ?? p.exceptionDetails?.text}`),
  ]);
  // The app's own errors (a layout overflow, a failed build) go to the console: show each once, not as a failure.
  const seen = new Set();
  listeners.set('Runtime.consoleAPICalled', [
    (p) => {
      if (p.type !== 'error') return;
      const text = p.args.map((a) => a.value ?? a.description ?? '').join(' ').slice(0, 400);
      if (seen.has(text)) return;
      seen.add(text);
      console.error(`page: ${text}`);
    },
  ]);
  await send('Emulation.setTouchEmulationEnabled', { enabled: true });
  await metrics();
  if (!walk) await play(steps);
  else {
    // Each size in Mocha and in Latte, one of them as iOS and the other as Android (in turn from one size to the
    // next), so both platforms' looks are walked on every size without walking everything four times.
    for (const [n, [device, w, h]] of walkSizes().entries()) {
      for (const [t, theme] of ['mocha', 'latte'].entries()) {
        const platform = (n + t) % 2 === 0 ? 'ios' : 'android';
        width = w;
        height = h;
        await metrics();
        params.theme = theme;
        params.platform = platform;
        await clearStorage();
        await play(steps, `${device}-${theme}-${platform}-`);
      }
    }
  }
  console.log(`shots: ${shots} screenshot(s) in ${outDir}`);
} catch (e) {
  console.error(`shots: ${e instanceof StepError ? '' : 'error: '}${e.message}`);
  status = 1;
} finally {
  await cleanup();
}
process.exit(status);
