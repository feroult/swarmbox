// A person deletes a thread in T3 Code, and says yes when T3 asks about its worktree too: T3 removes the folder by git itself, with the work nobody
// committed, and says nothing of that work. The session is still in the box, and goes on from its branch. So what was not committed goes to that branch
// as a commit, once the folder is gone. The files are read at once, for the folder goes a moment after the thread; where that is too late there is what
// T3 itself kept of the last turn.
import { execFile } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const GIT_MS = 30000;
const GOES_MS = 30000;
const LOOK_MS = 200;
const CHECKPOINTS = 'refs/t3/orchestration-v2/checkpoints';
const MESSAGE = 'Uncommitted work, kept when its worktree was deleted in T3 Code';

const git = (folder, args, { env = {}, bin = 'git' } = {}) => new Promise((ok) => {
  execFile(bin, ['-C', folder, ...args], { env: { ...process.env, ...env }, timeout: GIT_MS, maxBuffer: 1 << 24 }, (err, out) => ok(err ? null : out.trim()));
});

/** Where T3 keeps what the folder of a thread was after each turn. */
export const checkpointsOf = (thread) => `${CHECKPOINTS}/${Buffer.from(createHash('sha256').update(`checkpoint-scope:thread:${encodeURIComponent(thread)}:name:root`).digest('hex').slice(0, 32)).toString('base64').replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_')}`;

/** All that is in the folder now, as a tree of git; its own index stays as it is. null when it is not all there. */
async function treeOf(folder, own) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'swarmbox-t3-'));
  try {
    const index = path.join(dir, 'index');
    try { fs.copyFileSync(path.join(own, 'index'), index); } catch (_) {}
    const env = { GIT_INDEX_FILE: index };
    const before = String(fs.readdirSync(folder));
    const tree = await git(folder, ['add', '-A'], { env }) === null ? null : await git(folder, ['write-tree'], { env });
    return String(fs.readdirSync(folder)) === before ? tree : null;
  } catch (_) { return null; } finally { fs.rmSync(dir, { recursive: true, force: true }); }
}

/** The work of a worktree that may go now: { common, branch, tip, tree }; null when there is none that its branch lacks. `repo`: its repository. */
export async function workOf(folder, { repo, branch, thread }) {
  const common = await git(repo, ['rev-parse', '--path-format=absolute', '--git-common-dir']);
  const tip = common && await git(repo, ['rev-parse', '--verify', '--quiet', `refs/heads/${branch}`]);
  if (!tip) return null;
  const last = (await git(repo, ['for-each-ref', '--sort=-version:refname', '--count=1', '--format=%(objectname)', checkpointsOf(thread)])) || null;
  const own = await git(folder, ['rev-parse', '--absolute-git-dir']);
  let tree = own && own !== common ? await treeOf(folder, own) : null;
  // a file T3 had and the folder has not may have gone with the folder: then what T3 had is the better one
  if (last && (!tree || await git(repo, ['diff', '--name-only', '--diff-filter=D', last, tree]))) tree = await git(repo, ['rev-parse', `${last}^{tree}`]);
  return tree && tree !== await git(repo, ['rev-parse', `${tip}^{tree}`]) ? { common, branch, tip, tree } : null;
}

/** Once the folder is gone its work is a commit of its branch, unless that went on or went too. Gives the commit; null when nothing was to be kept. */
export async function keepWork(folder, { common, branch, tip, tree }, { goes = GOES_MS, look = LOOK_MS } = {}) {
  for (const end = Date.now() + goes; fs.existsSync(folder);) { if (Date.now() > end) return null; await new Promise((ok) => { setTimeout(ok, look); }); }
  const who = await git(common, ['var', 'GIT_COMMITTER_IDENT']) ? [] : ['-c', 'user.name=SwarmBox', '-c', 'user.email=swarmbox@localhost'];
  const commit = await git(common, [...who, 'commit-tree', tree, '-p', tip, '-m', MESSAGE]);
  return commit && await git(common, ['update-ref', `refs/heads/${branch}`, commit, tip]) !== null ? commit : null;
}
