// Runs the scripts of web/tests/fast/*.py one after the other in one Node process (_node_runner.py), each as in a process of its own: a start of Node
// costs more than most of them. What makes up for the process, and what each needs (test_node_host.py has a test of every one):
//   the end     a script ends when nothing is left to happen, not when its top level does; or at process.exit, or at the first error nobody catches, in it or
//               in what it left running. process.exitCode, the listeners of `exit` and `beforeExit`, and a top-level await that never settles count.
//   the state   every module is loaded again, but for the words and the PURE ones, which keep none; the globals, what a script changed on the
//               built-in objects, the environment, the folder, the listeners and the timers are put back.
import fs from 'node:fs';
import module, { createRequire } from 'node:module';
import path from 'node:path';
import readline from 'node:readline';
import { fileURLToPath, pathToFileURL } from 'node:url';

const realStdoutWrite = process.stdout.write.bind(process.stdout);
const realExit = process.exit.bind(process);
const { stdout, stderr } = process;

const realSetTimeout = globalThis.setTimeout;
const realClearTimeout = globalThis.clearTimeout;
const realSetInterval = globalThis.setInterval;
const realClearInterval = globalThis.clearInterval;
const realSetImmediate = globalThis.setImmediate;
const realClearImmediate = globalThis.clearImmediate;
const baseDateNow = Date.now;

// Cache Intl.DateTimeFormat instances for repeated toLocaleTimeString/toLocaleDateString calls
// (bit-identical output, avoids thousands of ICU formatter allocations in feed/now render tests).
const _dtfCache = new Map();
const _dtfKey = (kind, loc, opts) => `${kind}|${loc || ''}|${opts ? JSON.stringify(opts) : ''}`;
const _origToLocaleTime = Date.prototype.toLocaleTimeString;
const _origToLocaleDate = Date.prototype.toLocaleDateString;
Date.prototype.toLocaleTimeString = function toLocaleTimeString(loc, opts) {
  if (!opts || typeof opts !== 'object') return _origToLocaleTime.call(this, loc, opts);
  const k = _dtfKey('t', loc, opts);
  let f = _dtfCache.get(k);
  if (!f) { f = new Intl.DateTimeFormat(loc, opts); _dtfCache.set(k, f); }
  return f.format(this);
};
Date.prototype.toLocaleDateString = function toLocaleDateString(loc, opts) {
  if (!opts || typeof opts !== 'object') return _origToLocaleDate.call(this, loc, opts);
  const k = _dtfKey('d', loc, opts);
  let f = _dtfCache.get(k);
  if (!f) { f = new Intl.DateTimeFormat(loc, opts); _dtfCache.set(k, f); }
  return f.format(this);
};

const activeTimeouts = new Map();      // each with what it would do
const activeIntervals = new Set();
const activeImmediates = new Set();

function trackedSetTimeout(fn, ms, ...args) {
  let id;
  id = realSetTimeout(() => {
    activeTimeouts.delete(id);
    if (typeof fn === 'function') fn(...args);
  }, ms);
  activeTimeouts.set(id, () => fn(...args));
  return id;
}
function trackedClearTimeout(id) {
  activeTimeouts.delete(id);
  return realClearTimeout(id);
}
function trackedSetInterval(fn, ms, ...args) {
  const id = realSetInterval(() => {
    if (typeof fn === 'function') fn(...args);
  }, ms);
  activeIntervals.add(id);
  return id;
}
function trackedClearInterval(id) {
  activeIntervals.delete(id);
  return realClearInterval(id);
}
function trackedSetImmediate(fn, ...args) {
  let id;
  id = realSetImmediate(() => {
    activeImmediates.delete(id);
    if (typeof fn === 'function') fn(...args);
  });
  activeImmediates.add(id);
  return id;
}
function trackedClearImmediate(id) {
  activeImmediates.delete(id);
  return realClearImmediate(id);
}

function clearTrackedTimers() {
  for (const id of activeTimeouts.keys()) realClearTimeout(id);
  activeTimeouts.clear();
  for (const id of activeIntervals) realClearInterval(id);
  activeIntervals.clear();
  for (const id of activeImmediates) realClearImmediate(id);
  activeImmediates.clear();
}

globalThis.setTimeout = trackedSetTimeout;
globalThis.clearTimeout = trackedClearTimeout;
globalThis.setInterval = trackedSetInterval;
globalThis.clearInterval = trackedClearInterval;
globalThis.setImmediate = trackedSetImmediate;
globalThis.clearImmediate = trackedClearImmediate;

// The built-in objects that a script may change in place, as they are now: putting a global back does not undo Math.random = ...
const BUILT_IN = [Object, Function, Array, String, Number, Boolean, Promise, Map, Set, RegExp, Error, Date, URL, Headers, Response, Request, EventTarget, Event].flatMap((c) => [c, c.prototype])
  .concat([globalThis, Math, JSON, Reflect, Intl, console, performance, crypto, navigator, stdout, stderr])
  .map((o) => [o, Object.getOwnPropertyDescriptors(o)]);
const PROCESS = ['exit', 'argv', 'platform', 'cwd', 'hrtime', 'nextTick', 'memoryUsage', 'uptime', 'emitWarning'].map((k) => [k, Object.getOwnPropertyDescriptor(process, k)]);
const baseEnv = { ...process.env };
const baseCwd = process.cwd();
const required = createRequire(import.meta.url).cache;
const baseRequired = new Set(Object.keys(required));

const scripts = new Map();
const sourceCache = new Map();
const WEB = new URL('../../', import.meta.url).href;
let currentRunId = 0;
let currentCwd = process.cwd();

// Loaded once for all the scripts: modules that import nothing and keep nothing (test_node_host.py looks), and the words.
const PURE = new Set(['app/bot-view.js', 'app/box-rows.js', 'app/disclosure.js', 'app/previews-here.js', 'app/sidebar-order.js', 'app/palette-match.js', 'app/chat-model.js',
  'viewer/highlight-langs.js'].map((f) => WEB + f));
const isShared = (url) => PURE.has(url) || url.startsWith(`${WEB}app/i18n/`);

module.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier.startsWith('swarmbox-run:')) {
      const id = specifier.slice('swarmbox-run:'.length);
      return {
        url: pathToFileURL(path.join(currentCwd, `__swarmbox_run_${id}.mjs`)).href,
        shortCircuit: true,
      };
    }
    const res = nextResolve(specifier, context);
    if (currentRunId > 0 && !(context.conditions && context.conditions.includes('require'))
      && res.url.startsWith('file://') && !res.url.includes('run=') && !res.url.includes('__swarmbox_run_') && !isShared(res.url)) {
      const sep = res.url.includes('?') ? '&' : '?';
      return { ...res, url: `${res.url}${sep}run=${currentRunId}` };
    }
    return res;
  },
  load(url, context, nextLoad) {
    if (scripts.has(url)) {
      const source = scripts.get(url);
      scripts.delete(url);
      return { format: 'module', source, shortCircuit: true };
    }
    const q = url.indexOf('?run=');
    if (q !== -1 && url.startsWith('file://')) {
      const bare = url.slice(0, q);
      let source = sourceCache.get(bare);
      if (source === undefined) {
        source = fs.readFileSync(fileURLToPath(bare), 'utf8');
        if (bare.startsWith(WEB)) sourceCache.set(bare, source);      // a file that a test wrote may be another one next time
      }
      return { format: 'module', source, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

/** All that a script left for later (a toast to hide, a tick) is done now, once: an error in it is told, and nobody waits for its time. */
process.hurry = () => {
  for (const [id, later] of [...activeTimeouts]) if (activeTimeouts.has(id) && id.hasRef()) { trackedClearTimeout(id); later(); }
};

class ExitSignal {}      // what process.exit throws, to go no further

function putBack(o, base) {
  for (const k of Reflect.ownKeys(o)) if (!(k in base)) delete o[k];
  for (const k of Reflect.ownKeys(base)) {
    const cur = Object.getOwnPropertyDescriptor(o, k);
    const was = base[k];
    if (cur && cur.value === was.value && cur.get === was.get && cur.set === was.set) continue;
    if (!cur || cur.configurable) Object.defineProperty(o, k, was);
    else if (cur.writable) o[k] = was.value;
  }
}

function setEnv(env) {
  for (const k of Object.keys(process.env)) if (!(k in env)) delete process.env[k];
  for (const [k, v] of Object.entries(env)) if (process.env[k] !== v) process.env[k] = v;
}

const listenersNow = () => new Map(process.eventNames().map((ev) => [ev, process.rawListeners(ev)]));

function putListenersBack(was) {
  for (const [ev, fns] of listenersNow()) {
    const left = [...(was.get(ev) || [])];
    for (const fn of fns) {
      const i = left.indexOf(fn);
      if (i < 0) process.removeListener(ev, fn); else left.splice(i, 1);
    }
  }
}

// What keeps a process alive, by its kind (a timer that was let go of with unref() is not in it).
const alive = () => process.getActiveResourcesInfo().reduce((n, kind) => n.set(kind, (n.get(kind) || 0) + 1), new Map());
const turn = () => new Promise((done) => { realSetImmediate(done); });
const pause = (ms) => new Promise((done) => { realSetTimeout(done, ms); });

async function runOne(req) {
  const out = [];
  const err = [];
  const listeners = listenersNow();
  const before = alive();
  let code = null;         // of its end, once it ended
  let leaving = false;
  let silent = false;

  currentRunId += 1;
  currentCwd = req.cwd || baseCwd;
  process.chdir(currentCwd);
  scripts.set(pathToFileURL(path.join(currentCwd, `__swarmbox_run_${currentRunId}.mjs`)).href, req.script);
  process.argv = ['node', ...(req.argv || [])];
  setEnv(req.env || baseEnv);

  const said = (e) => err.push(`${(e && e.stack) || String(e)}\n`);
  // The end, as Node does it: the listeners of `exit` may say more and change the code. Nothing that comes after it counts.
  const leave = (status, error) => {
    if (leaving) return;
    leaving = true;
    if (error !== undefined) said(error);
    process.exitCode = status;
    for (const fn of process.rawListeners('exit').filter((f) => !(listeners.get('exit') || []).includes(f))) {
      try {
        fn.call(process, process.exitCode);
      } catch (e) {
        if (!(e instanceof ExitSignal)) { said(e); process.exitCode = 1; }
      }
    }
    code = Number(process.exitCode) || 0;
    process.exitCode = undefined;
    silent = true;
  };
  const uncaught = (e) => {
    if (e instanceof ExitSignal || leaving || process.listenerCount('uncaughtException') > 1) return;
    leave(1, e === undefined ? 'undefined' : e);
  };
  process.on('uncaughtException', uncaught);      // a rejection nobody catches comes here too
  process.exit = (status = process.exitCode) => {
    if (leaving) { if (!silent) process.exitCode = status; } else leave(Number(status) || 0);
    throw new ExitSignal();
  };

  const writeTo = (buf) => (chunk, encOrCb, cb) => {
    if (!silent) buf.push(typeof chunk === 'string' ? chunk : Buffer.from(chunk).toString('utf8'));
    const fn = typeof encOrCb === 'function' ? encOrCb : cb;
    if (typeof fn === 'function') fn();
    return true;
  };
  stdout.write = writeTo(out);
  stderr.write = writeTo(err);

  let loaded = false;
  import(`swarmbox-run:${currentRunId}`).then(() => { loaded = true; }, (e) => { if (!(e instanceof ExitSignal)) leave(1, e); });
  const busy = () => [...alive()].some(([kind, n]) => n > (before.get(kind) || 0));
  let looks = 0;           // how often in a row nothing was left to happen
  while (!leaving) {
    await turn();          // what was rejected and not caught is told between two turns
    if (leaving) break;
    looks = busy() ? 0 : looks + 1;
    if (!looks || (!loaded && looks > 1)) await pause(1);
    if (leaving || !looks) continue;
    if (!loaded) {
      if (looks > 50) leave(13, 'Warning: Detected unsettled top-level await');
    } else if (looks > 1) {
      if (process.listenerCount('beforeExit')) process.emit('beforeExit', process.exitCode || 0);
      if (!leaving && !busy()) leave(process.exitCode || 0);
    }
  }

  clearTrackedTimers();
  await turn();            // what was on its way ends here, unheard
  clearTrackedTimers();
  scripts.clear();
  for (const [o, was] of BUILT_IN) putBack(o, was);
  for (const [k, was] of PROCESS) Object.defineProperty(process, k, was);
  putListenersBack(listeners);
  process.chdir(baseCwd);
  process.exitCode = undefined;
  for (const k of Object.keys(required)) if (!baseRequired.has(k)) delete required[k];
  return { id: req.id, ok: code === 0, code, stdout: out.join(''), stderr: err.join('') };
}

const rl = readline.createInterface({ input: process.stdin, crlfDelay: Infinity });
for await (const line of rl) {
  if (!line.trim()) continue;
  const req = JSON.parse(line);
  const res = await runOne(req);
  realStdoutWrite(JSON.stringify(res) + '\n');
}
realExit(0);
