// T3 Code itself: its commands, and its server as a child of the bridge. T3 is used as it comes; only its settings are ours, written the first time.
import { execFile, spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { readJson, writeJson } from '../api/files.mjs';

const CALL_MS = 60000;
const HOLD_MS = 10000;   // a server that lasted this long did start
const AGAIN_MS = 1000;
const AGAIN_MAX_MS = 60000;
export const PROVIDER = 'swarmbox';
// T3's own ways to run agents. Off in a new T3: an agent T3 runs by itself is in no list of the box
const OTHERS = ['codex', 'claudeAgent', 'cursor', 'grok', 'opencode', 'antigravity', 'githubCopilot', 'kiro', 'muse', 'pi', 'fx'];

/** Settings of T3 with the box as an agent of it. What the person chose stays. */
export function settingsWith(had, { socketPath, stdio, agents = '' }) {
  const instances = { ...((had || {}).providerInstances || {}) };
  if (!had) for (const id of OTHERS) instances[id] = { driver: id, enabled: false };
  instances[PROVIDER] = { displayName: 'SwarmBox', enabled: true, ...instances[PROVIDER], driver: 'acpRegistry', config: { source: 'local', commandPath: process.execPath, commandArgs: [stdio, socketPath, agents] } }; // another list of agents is another agent for T3, which then asks again
  return { ...(had || { enableProviderUpdateChecks: false, continueThreadsAfterServerUpdate: true }), providerInstances: instances };
}

export class T3 {
  /** `bin`: the program. `dir`: where T3 and the bridge keep their things. */
  constructor({ bin, dir, socketPath, port, env, log = () => {}, git = 'git' }) {
    Object.assign(this, { bin, dir, port, log, git, socketPath, child: null, stopped: false, delay: AGAIN_MS / 2, projects: new Set() });
    this.home = path.join(dir, 'home');
    this.desks = path.join(dir, 'bots');
    this.env = { ...env, T3CODE_HOME: this.home, T3CODE_TELEMETRY_ENABLED: 'false', T3CODE_DISABLE_AUTO_UPDATE: '1', SWARMBOX_T3_ITSELF: '1' };
  }

  // ---- its commands

  run(args, input = '') {
    return new Promise((resolve, reject) => {
      const p = execFile(this.bin, args, { env: this.env, cwd: this.dir, timeout: CALL_MS, maxBuffer: 16 << 20 }, (err, out, wrong) => {
        if (err) reject(Object.assign(new Error((wrong || err.message).trim().split('\n').at(-1).slice(0, 300)), { all: wrong })); else resolve(out);
      });
      p.stdin.on('error', () => {});
      p.stdin.end(input);
    });
  }

  /** False when T3 has no such thread any more. */
  async send(thread, words) {
    try { await this.run(['thread', 'send', thread, '-'], words); return true; } catch (err) {
      if (/not found|no such|does not exist|was deleted|unknown thread/i.test(err.all || err.message)) return false;
      throw err;
    }
  }

  async settle(thread) { await this.run(['thread', 'settle', thread]); }

  /** A thread in the project of `folder`, or in that of `owner` when it is about no folder. Gives its id. */
  async start({ folder, owner, model, title, words }) {
    const dir = folder ? await this.top(folder) : path.join(this.desks, owner.replace(/[/\\\0]/g, ' ').trim() || 'box');
    if (!folder) fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
    if (!this.projects.has(dir)) { await this.run(['project', 'add', dir]).catch((err) => { if (!/already/i.test(err.all || '')) throw err; }); this.projects.add(dir); }
    const out = await this.run(['thread', 'start', dir, '-', '--provider', PROVIDER, '--model', model, '--local', ...(title ? ['--title', title.slice(0, 120)] : [])], words)
      .catch((err) => { this.projects.delete(dir); throw err; }); // a project added while T3 was starting may be lost: the next try adds it again
    return out.trim().split('\n').at(-1).trim();
  }

  /** The repository a folder belongs to, so that a worktree is with its repository. */
  top(folder) {
    return new Promise((ok) => {
      execFile(this.git, ['-C', folder, 'rev-parse', '--path-format=absolute', '--git-common-dir'], { timeout: 5000 }, (err, out) => {
        const dir = err ? '' : out.trim();
        ok(path.basename(dir) === '.git' ? path.dirname(dir) : folder);
      });
    });
  }

  /** The folder a thread of T3 is about; null: that of a bot, which is about none. */
  folderOf(cwd) { return !cwd || `${cwd}/`.startsWith(`${this.desks}/`) ? null : cwd; }

  // ---- its server

  /** `agents`: which ones there are, in any words. T3 follows this file while it runs. */
  configure(agents) {
    const file = path.join(this.home, 'userdata', 'settings.json');
    fs.mkdirSync(path.dirname(file), { recursive: true, mode: 0o700 });
    writeJson(file, settingsWith(fs.existsSync(file) ? readJson(file) || {} : null, { agents, socketPath: this.socketPath, stdio: path.join(path.dirname(fileURLToPath(import.meta.url)), 'stdio.mjs') }));
  }

  /** One that a bridge that was killed left behind. */
  clear() {
    const pid = Number(readJson(path.join(this.dir, 'server.json'))?.pid);
    if (!pid) return;
    try { if (fs.readFileSync(`/proc/${pid}/environ`, 'utf8').split('\0').includes(`T3CODE_HOME=${this.home}`)) process.kill(pid, 'SIGKILL'); } catch (_) {}
  }

  serve() {
    if (this.stopped) return;
    const began = Date.now();
    // it prints a pairing link, which is a password: what it says goes nowhere
    const child = spawn(this.bin, ['serve', '--host', '127.0.0.1', '--port', String(this.port)], { env: this.env, cwd: this.dir, stdio: 'ignore' });
    this.child = child;
    if (child.pid) writeJson(path.join(this.dir, 'server.json'), { pid: child.pid });
    let over = false;
    const ended = (why) => {
      if (over) return;
      over = true;
      this.child = null;
      if (this.stopped) return;
      this.delay = Date.now() - began > HOLD_MS ? AGAIN_MS : Math.min(this.delay * 2, AGAIN_MAX_MS);
      this.log(`T3 Code ended (${why}): again in ${this.delay / 1000} s`);
      this.timer = setTimeout(() => this.serve(), this.delay);
    };
    child.on('error', (err) => ended(err.message));
    child.on('exit', (code, signal) => ended(signal || code));
  }

  /** Over when it left. */
  stop() {
    this.stopped = true;
    clearTimeout(this.timer);
    const { child } = this;
    if (!child) return null;
    return new Promise((ok) => {
      const kill = setTimeout(() => child.kill('SIGKILL'), 4000);
      child.on('exit', () => { clearTimeout(kill); ok(); });
      child.kill('SIGTERM');
    });
  }
}
