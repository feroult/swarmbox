// The repositories the core finds (container/core/repos.mjs), on a tree of folders with git's files and no git run, and what the box writes to an agent
// (container/core/prompts.mjs).
import { test } from 'node:test';
import { assert, fs, path, tempDir } from '../support/core/kit.mjs';
import { CATALOG, prompts } from '../../container/core/prompts.mjs';
import { foldersIn, partsOf, projectsOf, repoOf } from '../../container/core/repos.mjs';

function tree(t) {
  let home;
  t.after(() => fs.chmodSync(`${home}/locked`, 0o700)); // before its folder goes
  const top = fs.realpathSync(tempDir(t));
  home = path.join(top, 'home');
  const write = (file, text = '') => { fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, text); };
  const repo = (dir, branch = 'main') => write(path.join(dir, '.git', 'HEAD'), `ref: refs/heads/${branch}\n`);
  repo(`${home}/alpha`);
  repo(`${home}/alpha/sub`); // a repository inside of one
  write(`${home}/alpha/mobile/.envrc`);
  write(`${home}/alpha/mobile/devenv.nix`, '# recipe: flutter\n{ }\n');
  repo(`${home}/group/beta`, 'feat');
  repo(`${home}/group/deep/gamma`); // too deep
  repo(`${home}/.hidden/h`);
  repo(`${home}/node_modules/n`);
  const own = `${home}/alpha/.git/worktrees/wt`;
  write(`${own}/HEAD`, 'ref: refs/heads/sb/wt\n');
  write(`${own}/commondir`, '../..\n');
  write(`${home}/wt/.git`, `gitdir: ${own}\n`);
  fs.mkdirSync(`${home}/wt/src`);
  fs.symlinkSync(home, `${home}/loop`);
  fs.symlinkSync(`${home}/self`, `${home}/self`);
  fs.mkdirSync(`${home}/locked`);
  fs.chmodSync(`${home}/locked`, 0);
  repo(`${top}/other/zeta`);
  fs.mkdirSync(`${top}/other/plain`);
  return { top, home };
}

test('the repositories are those near the home folder and those in use anywhere, each once, under its own path', (t) => {
  const { top, home } = tree(t);
  const found = projectsOf({ home, folders: [`${top}/other/zeta`, `${home}/wt/src`, `${top}/other/plain`] });
  assert.deepEqual(found.map((r) => [r.path, r.name, r.branch]), [[`${home}/alpha`, 'alpha', 'main'], [`${home}/group/beta`, 'beta', 'feat'], [`${top}/other/zeta`, 'zeta', 'main']]);
  assert.deepEqual(found[0].parts, [{ name: 'mobile', path: `${home}/alpha/mobile`, summary: 'flutter' }]);
  assert.deepEqual(partsOf(`${home}/group/beta`), []);
});

test('a worktree is of its main checkout, from any folder in it', (t) => {
  const { top, home } = tree(t);
  assert.deepEqual(repoOf(`${home}/wt/src`), { root: `${home}/alpha`, top: `${home}/wt`, name: 'alpha', branch: 'sb/wt', worktree: true });
  assert.deepEqual([repoOf(`${top}/other/plain`), repoOf('relative'), repoOf(null)], [null, null, null]);
});

test('what is in a folder: links are followed, what is hidden is left out, and one that cannot be read is said', (t) => {
  const { home } = tree(t);
  const o = foldersIn(home);
  assert.deepEqual([o.path, o.parent, o.truncated], [home, path.dirname(home), false]);
  assert.deepEqual(o.folders.map((f) => [f.name, f.repository, f.worktree]), [['alpha', true, false], ['group', false, false], ['locked', false, false], ['loop', false, false], ['wt', true, true]]);
  if (process.getuid() !== 0) assert.equal(foldersIn(`${home}/locked`), null);
  assert.equal(foldersIn(`${home}/nowhere`), null);
});

const chosen = (values) => ({ get: (k) => ({ 'language.agents': 'auto', 'language.people': 'auto', 'language.seen': 'none', ...values }[k]) });
const all = (p) => ({
  commit: p.commit(false), here: p.commit(true), resolve: p.resolve('develop'),
  push: p.verify({ base: 'develop', push: true, cmd: 'npm test', merged: { branches: ['sb/wt-1'] } }),
  check: p.verify({ base: 'main', push: false, cmd: '', merged: { branches: ['a', 'b'], commits: ['c1'], files: Array.from({ length: 10 }, (_, i) => `f${i}`) } }),
  hook: p.fixPush({ branch: 'main', reason: 'tests failed', hook: '.githooks/pre-push' }), fix: p.fixPush({ branch: 'main', reason: 'rejected', hook: '' }),
});

test('every language has every prompt, with the same places to fill', () => {
  const holes = (s) => [...s.matchAll(/\{(\w+)\}/g)].map((m) => m[1]).sort();
  for (const [locale, table] of Object.entries(CATALOG)) {
    assert.deepEqual(Object.keys(table).sort(), Object.keys(CATALOG['en-US']).sort(), locale);
    for (const [k, text] of Object.entries(table)) assert.deepEqual([...new Set(holes(text))], [...new Set(holes(CATALOG['en-US'][k]))], `${locale} ${k}`);
  }
});

test('a prompt says who sent it, what was merged, and in which language to answer; it names nothing of SwarmBox', () => {
  for (const [values, tail] of [[{}, CATALOG['en-US'].reply_unknown], [{ 'language.seen': 'pt-BR' }, CATALOG['pt-BR'].reply], [{ 'language.people': 'en-US', 'language.seen': 'pt-BR' }, CATALOG['en-US'].reply], [{ 'language.agents': 'pt-BR', 'language.people': 'en-US' }, CATALOG['pt-BR'].reply]]) {
    for (const [k, text] of Object.entries(all(prompts(chosen(values))))) {
      assert.ok(text.startsWith('[UI action] ') && text.endsWith(tail), `${k}: ${text}`);
      assert.doesNotMatch(text, /\{\w+\}|swarmbox/i, k);
    }
  }
  const p = all(prompts(chosen({})));
  assert.match(p.push, /Merged branch sb\/wt-1 into develop\. .*`npm test`.*push develop to origin/);
  assert.match(p.check, /Merged branches a, b into main\. Commits: c1\. Changed files: f0, .*f7 \(\+2 more\)\. .*Do not push yet/);
  assert.match(p.hook, /pre-push hook \(\.githooks\/pre-push\): "tests failed"/);
  assert.match(p.resolve, /git merge develop/);
});

test('a repository in use only by a worktree has the branch of its main checkout, and one whose main checkout is gone is none', (t) => {
  const { top, home } = tree(t);
  const write = (file, text) => { fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, text); };
  const far = `${top}/far/main`;
  write(`${far}/.git/HEAD`, 'ref: refs/heads/trunk\n');
  write(`${far}/.git/worktrees/w/HEAD`, 'ref: refs/heads/side\n');
  write(`${top}/far/w/.git`, `gitdir: ${far}/.git/worktrees/w\n`);
  write(`${top}/far/orphan/.git`, `gitdir: ${top}/nowhere/.git/worktrees/orphan\n`);
  const found = projectsOf({ home: `${home}/group`, folders: [`${top}/far/w`, `${top}/far/w`, `${top}/far/orphan`] });
  assert.deepEqual(found.map((r) => [r.path, r.branch]), [[`${home}/group/beta`, 'feat'], [`${home}/group/deep/gamma`, 'main'], [far, 'trunk']]);
  write(`${far}/.git/HEAD`, 'c0ffee\n');
  const later = Date.now() + 60000;
  assert.deepEqual([repoOf(far).branch, repoOf(far, later).branch], ['trunk', ''], 'read again after a while; on no branch it has no name');
});

test('a part brings its programs only with both of its files, as near as two folders down', (t) => {
  const dir = tempDir(t);
  const part = (rel, ...files) => { fs.mkdirSync(path.join(dir, rel), { recursive: true }); for (const f of files) fs.writeFileSync(path.join(dir, rel, f), ''); };
  part('b/api', '.envrc', 'devenv.nix');
  part('app', '.envrc', 'devenv.nix');
  part('app/inner', '.envrc', 'devenv.nix'); // of the part above it
  part('direnv', '.envrc');
  part('nix', 'devenv.nix');
  part('b/too/deep', '.envrc', 'devenv.nix');
  assert.deepEqual(partsOf(dir).map((p) => [p.name, p.summary]), [['app', 'stack'], ['b/api', 'stack']]);
});

test('a prompt says how many more there are only when there are', () => {
  const { verify } = prompts(chosen({}));
  const shown = (n) => verify({ base: 'main', merged: { branches: ['a'], commits: Array.from({ length: n }, (_, i) => `c${i};`), files: [] } });
  for (let n = 1; n < 12; n += 1) {
    const [, more = 0] = /\(\+(\d+) more\)/.exec(shown(n)) || [];
    assert.equal((shown(n).match(/c\d+;/g) || []).length + Number(more), n);
    assert.doesNotMatch(shown(n), /\+0/);
  }
  assert.doesNotMatch(shown(0), /Commits|Changed files/);
});
