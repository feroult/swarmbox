// The page of the Studio on the real core of the box (app/feed.js, app/box-tabs.js, app/box-files.js): what a person does with tabs and files, and what the
// picture shows when it is over. Real git and the real swarmbox-worktree; the terminals are in memory. One page, and the tests go one after the other.
import { execFileSync } from 'node:child_process';
import { after, before, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { agentsIn, assert, fakeTabs, fs, path, programs, serve, tempDir, until } from '../../../box/tests/support/core/kit.mjs';
import { joinPage } from '../../../box/tests/support/page_net.mjs';

const PROGRAM = fileURLToPath(new URL('../../../box/container/scripts/swarmbox-worktree.py', import.meta.url));
// The program, started from what Python keeps of it compiled. How the repository is, which no test here looks at, is asked of it once: the page asks at each change.
const START = 'import sys, importlib.machinery as m; p = sys.argv[1]; sys.argv = sys.argv[1:]; sys.path[0] = p.rsplit("/", 1)[0]; '
  + 'exec(m.SourceFileLoader("__main__", p).get_code("__main__"), {"__name__": "__main__", "__file__": p})';
const WORKTREE = `real() { python3 -S -c '${START}' ${PROGRAM} "$@"; }
case "$1" in repo-status|fetch) ;; *) real "$@"; exit;; esac
[ -s "$0.$1" ] || { real "$@" > "$0.$$" && mv "$0.$$" "$0.$1"; }
cat "$0.$1"`;
const WHO = { GIT_AUTHOR_NAME: 't', GIT_AUTHOR_EMAIL: 't@t', GIT_COMMITTER_NAME: 't', GIT_COMMITTER_EMAIL: 't@t', GIT_CONFIG_GLOBAL: '/dev/null', GIT_CONFIG_NOSYSTEM: '1' };
const sockets = {};
const net = joinPage(sockets);
// What the page and the core put together before they tell it (15 to 50 ms) goes almost at once.
const _setTimeout = globalThis.setTimeout;
globalThis.setTimeout = (fn, ms, ...a) => _setTimeout(fn, ms >= 15 && ms <= 50 ? 1 : ms, ...a);
const APP = '../../app';
const T = await import(`${APP}/box-tabs.js`);
const F = await import(`${APP}/box-files.js`);
const { theFeed } = await import(`${APP}/feed.js`);
const { state, setAgentRegistry } = await import(`${APP}/state.js`);

globalThis.document = { visibilityState: 'visible' };
let w;
let shop;
let now = null;
const ends = [];
const row = (address) => now.terminals.find((r) => r.address === address);

before(async () => {
  const t = { after: (f) => ends.unshift(f) };
  const dir = fs.realpathSync(tempDir(t));
  shop = path.join(dir, 'home', 'shop');
  fs.mkdirSync(shop, { recursive: true });
  const git = (...a) => execFileSync('git', ['-C', shop, ...a], { env: { ...process.env, ...WHO }, stdio: 'ignore' });
  git('init', '-q', '-b', 'main');
  fs.writeFileSync(path.join(shop, 'a.txt'), 'one\ntwo\n');
  git('add', '.');
  git('commit', '-qm', 'first');
  const p = programs(dir, { 'swarmbox-worktree': WORKTREE });
  const tabs = fakeTabs();
  const env = { ...WHO, ...p.env, SWARMBOX_AGENTS_CMD: agentsIn(dir), SB_DATA_DIR: path.join(dir, 'data'), XDG_CONFIG_HOME: path.join(dir, 'home', '.config') };
  w = { ...(await serve(t, dir, { env, tabs })), tabs };
  sockets.box = w.sock;
  const c = theFeed().open();
  c.onmessage = (m) => {
    if (m.type !== 'picture') return;
    now = m;
    Object.assign(state, { terminals: m.terminals, parked: m.parked, serverHomeDir: m.home });
    setAgentRegistry(m.registry);
  };
  await until(() => now, 'the first picture');
});
after(() => { theFeed().stop(); net.close(); for (const f of ends) f(); });

test('a shell opens, takes a name and closes, and the list has it when each is over', async () => {
  const { address } = await T.openTab({ kind: 'shell', cwd: shop });
  w.tabs.change();
  await until(() => row(address), 'its row');
  assert.deepEqual([row(address).cwd, row(address).agent], [shop, '']);
  await T.renameTab(address, 'the shop');
  w.tabs.change();
  await until(() => row(address).labels['swarmbox.title'] === 'the shop', 'its name');
  await T.closeTab(address);
  w.tabs.change();
  await until(() => !row(address), 'its end');
  await T.closeTab(address); // it is gone already, which is what was asked
  await assert.rejects(T.renameTab(address, 'x'), (err) => err.data.error === 'no_such_tab');
});

test('where an agent works already the person chooses, and a worktree of its own goes with its last tab', async () => {
  const first = await T.openTab({ kind: 'agent', cwd: shop });
  w.tabs.change();
  await until(() => row(first.address), 'the first one');
  const asked = await T.openTab({ kind: 'agent', cwd: shop });
  assert.deepEqual([asked.agent, asked.collision.here.length, asked.address], ['demo', 1, undefined]);
  const own = await T.openTab({ kind: 'agent', cwd: shop, where: 'new' });
  w.tabs.change();
  await until(() => row(own.address), 'the one apart');
  const dir = row(own.address).labels['swarmbox.worktree'];
  assert.deepEqual([own.worktree.branch, dir !== shop && fs.existsSync(dir)], [row(own.address).labels['swarmbox.branch'], true]);
  await T.closeTab(own.address);
  w.tabs.change();
  assert.deepEqual([fs.existsSync(dir), now.worktrees], [false, []]);
  const same = await T.openTab({ kind: 'agent', cwd: shop, where: 'same' });
  assert.equal(same.worktree, null);
  for (const a of [first.address, same.address]) await T.closeTab(a);
  w.tabs.change();
});

test('a parked session leaves the tabs and goes on where it was', async () => {
  const { address, session } = await T.openTab({ kind: 'agent', cwd: shop });
  w.tabs.change();
  await T.parkTab(address);
  w.tabs.change(); // herdr-core tells that the terminal ended
  await until(() => now.parked.length === 1 && !row(address), 'it is parked');
  assert.deepEqual([now.parked[0].id, now.parked[0].cwd], [session.id, shop]);
  const back = await T.resumeParked(session.id);
  w.tabs.change();
  await until(() => row(back.address) && !now.parked.length, 'it is back');
  assert.equal(row(back.address).session, session.id);
  await T.closeTab(back.address);
  w.tabs.change();
});

test('a path is found as it is written, and what is not to be shown says why', async () => {
  fs.mkdirSync(path.join(w.home, '.ssh'), { recursive: true });
  fs.writeFileSync(path.join(w.home, '.ssh', 'id'), 'KEY');
  const at = await F.statFile('a.txt:2', { cwd: '/nowhere', fallbackDir: shop });
  assert.deepEqual([at.path, at.line, at.displayPath, at.category, at.dir], [path.join(shop, 'a.txt'), 2, '~/shop/a.txt', 'code', shop]);
  assert.equal((await F.statFile(`file://${shop}/a.txt#L1-L2`)).endLine, 2);
  for (const [p, code] of [['~/.ssh/id', 'secret'], ['/etc/passwd', 'outside'], ['~/none', 'not_found']]) await assert.rejects(F.statFile(p), (err) => err.data.error === code, p);
  assert.deepEqual((await F.listFolder(shop)).items.map((i) => i.name), ['.git', 'a.txt']);
  assert.equal((await F.readText('~/shop/a.txt')).content, 'one\ntwo\n');
  assert.equal(F.pathOfRaw(F.rawUrl('/home/me/a b#1.txt')), '/home/me/a b#1.txt');
  assert.deepEqual((await F.findFiles(shop, 'a.t')).map((f) => f.path || f), ['a.txt']);
});
