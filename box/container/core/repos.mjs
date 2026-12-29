// The repositories of the box: whose folder a folder is, the parts of one that bring their own programs, and which there are. It reads git's
// files, never runs git: a page asks for this at every step.
import fs from 'node:fs';
import path from 'node:path';

const SKIP = new Set(['node_modules', '.git', 'venv', '.venv', 'dist', 'build', 'target', '__pycache__']);
const DEEP = 2; // folders under the home folder, and parts under a repository
const KNOWN_MS = 2000;
const read = (file) => { try { return fs.readFileSync(file, 'utf8').trim(); } catch (_) { return ''; } };
const is = (file, what) => { try { return fs.statSync(file)[what](); } catch (_) { return false; } };
export const real = (p) => { try { return fs.realpathSync(p); } catch (_) { return String(p || '').replace(/\/+$/, '') || '/'; } };
const branchOf = (dir) => /^ref: refs\/heads\/(.+)$/.exec(read(path.join(dir, 'HEAD')))?.[1] || '';
const byName = (a, b) => a.name.localeCompare(b.name, undefined, { sensitivity: 'base' });

/** The folders of a folder worth looking into. */
function* below(dir) {
  let entries = [];
  try { entries = fs.readdirSync(dir, { withFileTypes: true }); } catch (_) {}
  for (const e of entries) {
    if (e.name.startsWith('.') || SKIP.has(e.name)) continue;
    const full = path.join(dir, e.name);
    if (e.isDirectory() || (e.isSymbolicLink() && is(full, 'isDirectory'))) yield full;
  }
}

function look(cwd) {
  for (let dir = cwd; ; dir = path.dirname(dir)) {
    const git = path.join(dir, '.git');
    if (is(git, 'isDirectory')) return { root: dir, top: dir, name: path.basename(dir) || dir, branch: branchOf(git), worktree: false };
    const to = is(git, 'isFile') && /^gitdir:\s*(.+)$/im.exec(read(git));
    if (to) {
      const own = path.resolve(dir, to[1].trim());
      const shared = read(path.join(own, 'commondir'));
      const common = shared ? path.resolve(own, shared) : own.replace(/\/worktrees\/[^/]+$/, '');
      const root = path.basename(common) === '.git' ? path.dirname(common) : common;
      return { root, top: dir, name: path.basename(root) || root, branch: branchOf(own), worktree: true };
    }
    if (dir === path.dirname(dir)) return null;
  }
}

const known = new Map();
/** { root: the main checkout, top: the one `cwd` is in, name, branch, worktree }, or null outside of git. */
export function repoOf(cwd, now = Date.now()) {
  if (typeof cwd !== 'string' || !cwd.startsWith('/')) return null;
  const had = known.get(cwd);
  if (had && now - had.at < KNOWN_MS) return had.repo;
  if (known.size > 500) known.clear();
  const repo = look(path.resolve(cwd));
  known.set(cwd, { at: now, repo });
  return repo;
}

/** The parts of a checkout with programs of their own: an .envrc beside a devenv.nix. */
export function partsOf(root) {
  const out = [];
  const walk = (dir, depth) => {
    for (const full of below(dir)) {
      if (is(path.join(full, '.envrc'), 'isFile') && is(path.join(full, 'devenv.nix'), 'isFile')) {
        out.push({ name: path.relative(root, full), path: full, summary: /^#\s*recipe:\s*(.+)/.exec(read(path.join(full, 'devenv.nix')))?.[1].trim().slice(0, 80) || 'stack' });
      } else if (depth < DEEP) walk(full, depth + 1);
    }
  };
  walk(root, 1);
  return out.sort((a, b) => a.name.localeCompare(b.name));
}

/** The repositories of the box: under the home folder, and those of `folders` (where sessions are, what is pinned) wherever they are. */
export function projectsOf({ home, folders = [] }) {
  const found = new Map();
  const add = (dir) => {
    const repo = repoOf(dir);
    if (!repo || found.has(real(repo.root)) || !is(repo.root, 'isDirectory')) return;
    found.set(real(repo.root), { path: repo.root, name: repo.name, branch: repo.worktree ? repoOf(repo.root)?.branch || '' : repo.branch, parts: partsOf(repo.root) });
  };
  const walk = (dir, depth) => { for (const full of below(dir)) { if (is(path.join(full, '.git'), 'isDirectory')) add(full); else if (depth < DEEP) walk(full, depth + 1); } };
  walk(home, 1);
  for (const f of folders) add(f);
  return [...found.values()].sort(byName);
}

/** One folder, for whoever chooses where an agent starts. A folder inside a repository is a plain folder: only its top is the repository. */
export function folderOf(dir) {
  const repo = fs.existsSync(path.join(dir, '.git')) ? repoOf(dir) : null;
  return { path: dir, name: path.basename(dir) || dir, repository: Boolean(repo), worktree: Boolean(repo && repo.worktree), branch: repo ? repo.branch : '', parts: repo ? partsOf(dir) : [] };
}

const MOST = 400;
/** What is in a folder, or null when it cannot be read. */
export function foldersIn(dir) {
  const at = path.resolve(dir);
  try { fs.accessSync(at, fs.constants.R_OK | fs.constants.X_OK); if (!is(at, 'isDirectory')) return null; } catch (_) { return null; }
  const all = [...below(at)];
  return { path: at, parent: at === '/' ? null : path.dirname(at), folders: all.slice(0, MOST).map(folderOf).sort(byName), truncated: all.length > MOST };
}
