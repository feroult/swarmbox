// T3 Connect: T3's own tunnel and accounts, by which T3 Code on another machine reaches this one (docs/t3.md). `swarmbox-t3 connect start|status|off` answers at once,
// with { state, sign_in, account, message } as the view `connect` of the group `pages` has it.
//
// The sign-in takes minutes and nobody waits for it: `start` leaves this file running by itself (`run`), which drives `t3 connect link --headless` as a person at a
// terminal would, and keeps how far it is in <state>/t3/connect.json. It outlives the core and T3, which it starts again in the end: T3 makes the link when it starts.
import { execFile, spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { readJson, writeJson } from '../api/files.mjs';

const ME = fileURLToPath(import.meta.url);
const LINK_MS = 3 * 60000; // how long T3 may take to make the link before it is said that it does not
const EXPIRES_MIN = 10;
const LATE_MS = 5000; // our clock of the code began a little after T3's
const pause = (ms) => new Promise((ok) => { setTimeout(ok, ms); });
const plain = (s) => s.replace(/\x1b\[[0-9;?]*[A-Za-z]/g, '').replace(/\r/g, '\n');
const as = (state, more = {}) => ({ state, sign_in: null, account: null, message: null, ...more });

/** Where the person says yes, once T3 has said all of it. */
export function signInOf(text, now = Date.now()) {
  const m = /Sign in to T3 Connect[^\n]*\n\s*(https:\/\/\S+)\s*\n\s*Code:\s*(\S+)[ \t]*\n/.exec(text);
  if (!m) return null;
  const min = Number(/Expires in ([\d.]+) min/.exec(text)?.[1]) || EXPIRES_MIN;
  return { url: m[1], code: m[2], expires_at: new Date(now + min * 60000).toISOString().replace(/\.\d+Z$/, 'Z') };
}

/** Why T3 gave up: the error of its log, or else its last words that are no step of the way. */
export const whyOf = (...texts) => texts.map((text) => [...text.matchAll(/\bERROR \(#\d+\): (?:\w+: )?(.+)/g)].at(-1)?.[1].replace(/ \{$/, '') || text.split('\n').map((l) => l.trim().replace(/^(?:✗|✖|×|Error:|ERROR:?)\s*/, ''))
  .filter((l) => /\w/.test(l) && !/^(?:\[|\{|at |timestamp=|https:|Code:|Sign in to|Waiting for|Relay client|T3 Connect$|The T3 relay client|✓)|\(y\/N\)/.test(l)).at(-1)).find(Boolean)?.slice(0, 300) || 'T3 Code gave no reason';

/** What `t3 connect status --json` says, in our words. `kept`: what the last sign-in left. */
export function stateOf(s, kept, now = Date.now()) {
  const account = kept?.account || null;
  if (s.revoked) return as('off', { message: 'this box was taken out of T3 Connect in the T3 account' });
  if (!s.desired) return as('off', { message: kept?.message || null });
  if (!s.linked) return now - (kept?.at || 0) < LINK_MS ? as('starting', { account }) : as('unreachable', { account, message: 'T3 Code has not made the link: start it again, or turn this off and on' });
  const r = s.reachability;
  if (r?.status === 'unreachable') return as('unreachable', { account, message: [r.reason, r.hint].filter(Boolean).join(' ') || r.cause || null });
  return as(r?.status === 'reachable' ? 'on' : 'starting', { account });
}

export function connection({ env, bin }) {
  const file = path.join(env.SB_STATE_DIR, 't3', 'connect.json');
  const its = { ...env, T3CODE_HOME: path.join(env.SB_STATE_DIR, 't3', 'home'), SWARMBOX_T3_ITSELF: '1' };
  const keep = (o) => { fs.mkdirSync(path.dirname(file), { recursive: true, mode: 0o700 }); writeJson(file, { at: Date.now(), ...o }); };
  const words = (args, ms) => new Promise((ok, no) => {
    execFile(bin, ['connect', ...args], { encoding: 'utf8', timeout: ms, env: its }, (err, out, said) => (err ? no(new Error(whyOf(plain(said), plain(out)))) : ok(out)));
  });
  /** The run under way: its state, or null. Its number may be another program's by now. */
  function under() {
    const o = readJson(file);
    if (!o?.pid) return null;
    try { const argv = fs.readFileSync(`/proc/${o.pid}/cmdline`, 'utf8').split('\0'); return argv.includes(ME) && argv.includes('run') ? o : null; } catch (_) { return null; }
  }

  async function status() {
    const o = under();
    if (o) return as(o.state, { sign_in: o.sign_in || null });
    const kept = readJson(file);
    if (kept?.pid) kept.message = 'the sign-in was cut before its end';
    return stateOf(JSON.parse(await words(['status', '--json'], 30000)), kept);
  }

  return {
    status,
    async start() {
      if (under() || (await status()).state === 'on') return status();
      const p = spawn(process.execPath, [ME, 'run'], { env: { ...env, SWARMBOX_T3_PROGRAM: bin }, detached: true, stdio: 'ignore', cwd: '/' });
      let over = false;
      p.on('exit', () => { over = true; }).on('error', () => { over = true; });
      p.unref();
      while (!over && readJson(file)?.pid !== p.pid) await pause(20);
      if (over && !readJson(file)) throw new Error('the sign-in did not begin');
      return status();
    },
    /** One under way is given up, and what was before stays; else T3 forgets the account and takes the box out of it. */
    async off() {
      const o = under();
      if (o) {
        process.kill(o.pid, 'SIGTERM');
        for (let i = 0; i < 100 && under(); i += 1) await pause(50);
        if (under()) process.kill(o.pid, 'SIGKILL');
      } else await words(['logout'], 45000);
      fs.rmSync(file, { force: true });
      return status();
    },
    run() {
      const { pid } = process;
      keep({ state: 'preparing', pid });
      const p = spawn(bin, ['connect', 'link', '--headless'], { env: its, stdio: ['pipe', 'pipe', 'pipe'] });
      let out = '';
      let err = '';
      let asked = false;
      let shown = null;
      p.stdin.on('error', () => {});
      p.stdout.setEncoding('utf8').on('data', (d) => {
        out += plain(d);
        if (!asked && /\(y\/N\)/.test(out)) { asked = true; p.stdin.write('y'); } // the program of its tunnel, which T3 downloads and checks
        const sign_in = !shown && signInOf(out);
        if (sign_in) { shown = sign_in; keep({ state: 'signing_in', sign_in, pid }); }
      });
      p.stderr.setEncoding('utf8').on('data', (d) => { err = (err + plain(d)).slice(-20000); });
      const end = (o) => { keep(o); process.exit(0); };
      p.on('error', (e) => end({ message: e.message }));
      p.on('close', (code) => {
        const late = shown && Date.now() > Date.parse(shown.expires_at) - LATE_MS;
        if (code !== 0) return end({ message: late ? 'the code expired before anybody said yes' : whyOf(err, out) });
        keep({ state: 'preparing', account: /Authorized as (.+)/.exec(out)?.[1].trim().slice(0, 200) || null, pid });
        execFile('swarmbox-t3', ['restart'], { env }, () => end({ account: readJson(file)?.account || null })); // T3 that does not run makes the link when it does
        return null;
      });
      process.on('SIGTERM', () => { p.removeAllListeners('close'); p.kill('SIGTERM'); process.exit(0); });
    },
  };
}

if (process.argv[1] === ME) {
  if (process.argv[2] !== 'run') { process.stderr.write('swarmbox-t3 connect starts this\n'); process.exit(2); }
  connection({ env: process.env, bin: process.env.SWARMBOX_T3_PROGRAM }).run();
}
