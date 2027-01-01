// T3 Code itself: its commands, and its server as a child of the bridge. T3 is used as it comes; only its settings are ours, written the first time.
import { execFile, spawn } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { readJson, writeJson } from '../api/files.mjs';
import { Server } from './server.mjs';
import { keepWork, workOf } from './rescue.mjs';
import { optionsOf, picked, picksOf } from './shape.mjs';

const CALL_MS = 60000;
const WELCOME_MS = 15000;
const HOLD_MS = 10000;   // a server that lasted this long did start
const AGAIN_MS = 1000;
const AGAIN_MAX_MS = 60000;
const TOLD_MS = 50;       // T3 tells of a project right after it has it
const TOLD_TRIES = 20;
export const PROVIDER = 'swarmbox';
const mergeBase = (branch) => `branch.${branch}.t3-merge-base`; // what T3 compares a branch with
// T3's own ways to run agents. Off in a new T3: an agent T3 runs by itself is in no list of the box
const OTHERS = ['codex', 'claudeAgent', 'cursor', 'grok', 'opencode', 'antigravity', 'githubCopilot', 'kiro', 'muse', 'pi', 'fx'];

// How T3 does as the box does: nothing is settled by a clock, and a worktree begins where the repository is, with a branch named as those of the box.
// What T3 has an agent write for it, the name of that branch too, the bridge writes (writes.mjs)
export const WAYS = { textGenerationModelSelection: { instanceId: PROVIDER, model: 'default' }, sidebarAutoSettleAfterDays: null, sidebarAutoSettleOnMerge: false, newWorktreesStartFromOrigin: false, branchNamePrefix: 'sb' };

/** Settings of T3 with the box as an agent of it. What the person chose stays. `given`: the WAYS T3 had already: it does not write down a choice that is
 * its own default, so one that is missing may be one. */
export function settingsWith(had, { socketPath, stdio, agents = '', worktrees = null, given = [] }) {
  const instances = { ...((had || {}).providerInstances || {}) };
  if (!had) for (const id of OTHERS) instances[id] = { driver: id, enabled: false };
  instances[PROVIDER] = { displayName: 'SwarmBox', enabled: true, ...instances[PROVIDER], driver: 'acpRegistry', config: { source: 'local', commandPath: process.execPath, commandArgs: [stdio, socketPath, agents] } }; // another list of agents is another agent for T3, which then asks again
  // T3 makes its worktrees where the box has its own, which takes them as its own
  const place = worktrees && !(had || {}).worktreesDirectory ? { worktreesDirectory: worktrees } : {};
  const ways = Object.fromEntries(Object.entries(WAYS).filter(([k]) => !given.includes(k)));
  return { ...ways, ...(had || { enableProviderUpdateChecks: false, continueThreadsAfterServerUpdate: true }), ...place, providerInstances: instances };
}

export class T3 {
  /** `bin`: the program. `dir`: where T3 and the bridge keep their things. */
  constructor({ bin, dir, socketPath, port, env, log = () => {}, git = 'git' }) {
    Object.assign(this, { bin, dir, port, log, git, socketPath, child: null, stopped: false, delay: AGAIN_MS / 2, projects: new Set() });
    this.home = path.join(dir, 'home');
    this.desks = path.join(dir, 'bots');
    this.env = { ...env, T3CODE_HOME: this.home, T3CODE_TELEMETRY_ENABLED: 'false', T3CODE_DISABLE_AUTO_UPDATE: '1', SWARMBOX_T3_ITSELF: '1' };
    this.server = new Server({ port, login: async () => (await this.run(['auth', 'session', 'issue', '--ttl', '1h', '--label', 'SwarmBox', '--token-only'])).trim().split('\n').at(-1).trim() });
  }

  // ---- its commands

  run(args, input = '', ms = CALL_MS) {
    return new Promise((resolve, reject) => {
      const p = execFile(this.bin, args, { env: this.env, cwd: this.dir, timeout: ms, maxBuffer: 16 << 20 }, (err, out, wrong) => {
        if (err) reject(Object.assign(new Error((wrong || err.message).trim().split('\n').at(-1).slice(0, 300)), { all: wrong })); else resolve(out);
      });
      p.stdin.on('error', () => {});
      p.stdin.end(input);
    });
  }

  /** False when T3 has no such thread any more. `person`: somebody wrote it. T3's command marks what it brings as said by an agent, so that goes by its API. */
  async send(thread, words, { person = false, pictures = [] } = {}) {
    try {
      const messageId = randomUUID();
      if (person) await this.server.dispatch('message.dispatch', { threadId: thread, messageId, text: words, attachments: await this.attach(thread, messageId, pictures), dispatchMode: { type: 'queue_after_active' }, createdBy: 'user', creationSource: 'web' });
      else await this.run(['thread', 'send', thread, '-'], words);
      return true;
    } catch (err) {
      if (/not found|no such|does not exist|(was|is) deleted|unknown thread|no orchestration projection exists/i.test(err.all || err.message)) return false;
      throw err;
    }
  }

  /** Pictures ([{ mime, data }]) of a message, as T3 has them once it has the files. What it does not take is left out: the words go all the same. */
  async attach(threadId, messageId, pictures) {
    if (!pictures.length) return [];
    const attachments = pictures.map(({ mime, data }, n) => ({ type: 'image', name: `picture-${n + 1}.${mime.split('/')[1]}`, mimeType: mime, sizeBytes: Buffer.byteLength(data, 'base64'), dataUrl: `data:${mime};base64,${data}` }));
    try { return (await this.server.ask('assets.persistChatAttachments', 'a picture', { threadId, messageId, attachments })).attachments; } catch (err) { this.log(`a picture is only in the box: ${err.message}`); return []; }
  }

  /** Done for now, or not any more. T3 refuses the first during a turn. Gives the number of the change, as `rename`. */
  async settle(thread) { return (await this.server.dispatch('thread.settle', { threadId: thread })).sequence; }
  async unsettle(thread) { return (await this.server.dispatch('thread.unsettle', { threadId: thread, reason: 'user' })).sequence; }

  /** Out of the list of T3, or back in it. Gives the number of the change, as `rename`. */
  async archive(thread) { return (await this.server.dispatch('thread.archive', { threadId: thread })).sequence; }
  async unarchive(thread) { return (await this.server.dispatch('thread.unarchive', { threadId: thread })).sequence; }

  /** A thread in the project of `folder`, or in that of `owner` when it is about no folder. Gives its id. `person`: as of `send`. `at`: the worktree it is born in, as of `place`;
   * T3's command knows none that is there, so the thread a program begins is placed after its first turn. */
  async start({ folder, owner, model, title, words, person = false, at = null, pictures = [] }) {
    const dir = folder ? await this.top(folder) : path.join(this.desks, owner.replace(/[/\\\0]/g, ' ').trim() || 'box');
    if (!folder) fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
    if (!this.projects.has(dir)) { await this.run(['project', 'add', dir]).catch((err) => { if (!/already/i.test(err.all || '')) throw err; }); this.projects.add(dir); }
    const project = person && await this.projectOf(dir);
    const begin = project ? this.launch(project, { model, title: (title || words).trim().split('\n')[0].slice(0, 120), words, pictures, at: at && await this.at(at) }) : this.run(['thread', 'start', dir, '-', '--provider', PROVIDER, '--model', model, '--local', ...(title ? ['--title', title.slice(0, 120)] : [])], words);
    return (await begin.catch((err) => { this.projects.delete(dir); throw err; })).trim().split('\n').at(-1).trim(); // a project added while T3 was starting may be lost: the next try adds it again
  }

  /** T3's name for the project of a folder, once it told it; undefined when it does not. */
  async projectOf(dir) {
    for (let n = 0; n < TOLD_TRIES && !this.server.projects.has(dir); n += 1) await new Promise((ok) => { setTimeout(ok, TOLD_MS); });
    return this.server.projects.get(dir);
  }

  async launch(projectId, { model, title, words, at, pictures }) {
    const [mine, messageId] = [`thread:${randomUUID()}`, randomUUID()];
    const { threadId } = await this.server.ask('orchestration.launchThread', 'a new thread', {
      commandId: randomUUID(), creationSource: 'web', threadId: mine, projectId, title, modelSelection: { instanceId: PROVIDER, model }, runtimeMode: 'full-access', interactionMode: 'default',
      workspaceStrategy: at ? { type: 'existing_worktree', ...at } : { type: 'root' }, initialMessage: { messageId, text: words, attachments: await this.attach(mine, messageId, pictures) },
    });
    return threadId;
  }

  /** The repository a folder belongs to, so that a worktree is with its repository. */
  async top(folder) {
    const dir = await this.ask(folder, 'rev-parse', '--path-format=absolute', '--git-common-dir');
    return path.basename(dir) === '.git' ? path.dirname(dir) : folder;
  }

  /** What git says of a folder; '' when it says nothing. */
  ask(folder, ...args) { return new Promise((ok) => { execFile(this.git, ['-C', folder, ...args], { timeout: 5000 }, (err, out) => ok(err ? '' : out.trim())); }); }

  // ---- where a thread is

  /** { folder, branch, base } in T3's words, and T3 knows what to compare the branch with. */
  async at({ folder, branch, base }) {
    if (base && !await this.ask(folder, 'config', '--get', mergeBase(branch))) await this.ask(folder, 'config', mergeBase(branch), base);
    return { branch, worktreePath: await this.ask(folder, 'rev-parse', '--show-toplevel') || folder };
  }

  /** The branch of this worktree is compared with another one from now on. */
  async based(folder, base) { await this.ask(folder, 'config', mergeBase(await this.ask(folder, 'branch', '--show-current')), base); }

  /** The thread is about this checkout from now on: { folder, branch, base }, or null for the one of its project. T3 refuses it during a turn. Gives
   * the number of the change, as `rename`. */
  async place(thread, at) { return (await this.server.dispatch('thread.metadata.update', { threadId: thread, ...(at ? await this.at(at) : { branch: null, worktreePath: null }) })).sequence; }

  /** Gives the number of the change: what T3 tells with a lower one is from before. */
  async rename(thread, title) { return (await this.server.dispatch('thread.metadata.update', { threadId: thread, title })).sequence; }
  /** The agent its page shows for a thread, and what is chosen beside it (`picksOf`), with its `way`: { access, plan }, the access only when it is to change. Gives the number of
   * the last change, as `rename`. */
  async choose(thread, model, picks, { access, plan } = {}) {
    const options = optionsOf(picks, plan);
    const modelSelection = { instanceId: PROVIDER, model, ...(options.length ? { options } : {}) };
    let { sequence } = await this.server.dispatch('thread.model-selection.set', { threadId: thread, modelSelection });
    if (access) ({ sequence } = await this.server.dispatch('thread.runtime-mode.set', { threadId: thread, runtimeMode: access }));
    return sequence;
  }

  /** As the server tells them. `chosen`: { model } of a thread with its picks, as its page has them; null when it is with no agent of the box. */
  follow(told) {
    return this.server.follow(({ model: m, ...x }) => {
      if (x.left) { told(x); return; }
      const picks = Object.fromEntries(((m && m.options) || []).map((o) => picked(o.id, o.value)).filter(Boolean));
      told({ ...x, chosen: m && m.instanceId === PROVIDER ? { model: m.model, ...picksOf(picks) } : null });
    });
  }

  /** Of a worktree T3 made for a new thread, the branch it was made from: { base }; with `newer`, the branch the repository is on, when that has commits
   * (`by`) the base lacks. null for any other folder. */
  async made(folder) {
    const [own, common] = (await this.ask(folder, 'rev-parse', '--path-format=absolute', '--git-dir', '--git-common-dir')).split('\n');
    if (!own || own === common) return null;
    const branch = await this.ask(folder, 'branch', '--show-current');
    const base = branch && await this.ask(folder, 'config', '--get', `branch.${branch}.t3-merge-base`);
    if (!base) return null;
    const local = base.replace(/^origin\//, ''); // a merge goes to a branch of this repository
    const from = await this.ask(folder, 'rev-parse', '--verify', '--quiet', `refs/heads/${local}`) ? local : base;
    const on = path.basename(common) === '.git' ? await this.ask(path.dirname(common), 'branch', '--show-current') : '';
    const by = on && on !== from ? Number(await this.ask(folder, 'rev-list', '--count', `${from}..refs/heads/${on}`)) : 0;
    return { base: from, ...(by > 0 ? { newer: on, by } : {}) };
  }

  /** A thread was deleted, and its worktree ({ folder, branch }) may go with it: what nobody committed there is kept. */
  async rescue(thread, { folder, branch }) {
    const common = await this.ask(folder, 'rev-parse', '--path-format=absolute', '--git-common-dir');
    const work = common && await workOf(folder, { repo: common, branch, thread });
    return work ? keepWork(folder, work) : null;
  }

  /** The folder a thread of T3 is about; null: that of a bot, which is about none. */
  folderOf(cwd) { return !cwd || `${cwd}/`.startsWith(`${this.desks}/`) ? null : cwd; }

  // ---- its server

  /** `agents`: which ones there are, in any words. T3 follows this file while it runs. */
  configure(agents, worktrees = null) {
    const file = path.join(this.home, 'userdata', 'settings.json');
    fs.mkdirSync(path.dirname(file), { recursive: true, mode: 0o700 });
    this.fresh ||= !fs.existsSync(file);
    const told = path.join(this.dir, 'given.json');
    writeJson(file, settingsWith(fs.existsSync(file) ? readJson(file) || {} : null, { given: readJson(told) || [], agents, worktrees, socketPath: this.socketPath, stdio: path.join(path.dirname(fileURLToPath(import.meta.url)), 'stdio.mjs') }));
    writeJson(told, Object.keys(WAYS));
  }

  /** A new T3 has a project to begin in, the home folder. With none it opens on a page that offers to set up agents of its own, which would be in no list of the box. */
  async welcome(home) { if (this.fresh) await this.run(['project', 'add', home, '--title', 'Home'], '', WELCOME_MS).catch((err) => this.log(`T3 has no project yet: ${err.message}`)); }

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
    this.server.close();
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
