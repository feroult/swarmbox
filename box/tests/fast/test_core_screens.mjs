// What a session shows and the keyboard, for who does not look (container/core/groups/screens.mjs), the box in one look (overview.mjs), and who named a
// session. The terminals are in memory.
import test from 'node:test';
import { ask, assert, fakeTabs, opening, path, programs, serve, tempDir } from '../support/core/kit.mjs';

async function world(t, bodies = {}) {
  const dir = tempDir(t);
  const p = programs(dir, bodies);
  const tabs = fakeTabs();
  const s = await serve(t, dir, { tabs, env: p.env });
  const { session } = await s.api.post('/v1/sessions', opening({ agent: null, view: 'terminal' }));
  tabs.ran.length = 0;
  return { ...s, tabs, p, dir, id: session.id, tab: tabs.rows[0].tab };
}
/** What the terminals answer to a command. */
const answers = (tabs, given) => { const { run } = tabs; tabs.run = async (args, stdin) => (given[args[0]] ? (tabs.ran.push([...args, ...(stdin ? [stdin] : [])]), given[args[0]](args, stdin)) : run(args, stdin)); };

test('the screens: a row for each in the shape of the contract, and the text of one with as many lines as asked', async (t) => {
  const w = await world(t);
  answers(w.tabs, { screen: () => ({ tab: w.tab, pane: w.tab, text: '$ ok', cursor: [0, 4] }) });
  const { screens } = await w.api.group('screens');
  assert.deepEqual(screens.map((r) => [r.session, r.tab, r.kind, r.label, r.size]), [[w.id, w.tab, 'terminal', '1:n1', { cols: 80, rows: 24 }]]);
  assert.deepEqual(await w.api.group(`screens/text?session=${w.id}&lines=40`), { session: w.id, text: '$ ok', cursor: [0, 4] });
  assert.equal((await w.api.group(`screens/text?session=${w.tab}`)).text, '$ ok');
  assert.deepEqual(w.tabs.ran, [['screen', w.tab, '--lines', '40'], ['screen', w.tab]]);
  assert.equal((await w.api.wrong(`screens/text?session=${w.id}&lines=0`)).code, 'bad_request');
  assert.equal((await w.api.wrong('screens/text?session=t99')).code, 'not_found');
  w.tabs.here = false; // nobody follows them for a moment: they are asked for
  w.tabs.row({});
  assert.equal((await w.api.group('screens')).screens.length, 2);
  w.tabs.now = async () => { throw new Error('gone'); };
  assert.equal((await w.api.wrong('screens')).code, 'unavailable');
});

test('keys are typed as they are and once, a session comes to the front, and the secrets leave any text', async (t) => {
  const w = await world(t);
  answers(w.tabs, { redact: (_, text) => ({ text: text.trim().replace('sk-1', '[secret]') }), focus: () => ({ ok: true }) });
  const typed = ask({ action: 'keys', target: w.id, args: { text: '{C-c}ls{Enter}' } });
  await w.api.post('/v1/screens/actions', typed);
  assert.equal((await w.api.post('/v1/screens/actions', typed)).repeated, true);
  await w.api.does('screens', 'focus', w.tab);
  assert.deepEqual(w.tabs.ran, [['send', w.tab, '--input', '-', '{C-c}ls{Enter}\n'], ['focus', w.tab]]);
  assert.deepEqual((await w.api.does('screens', 'redact', null, { text: 'key sk-1' })).result, { text: 'key [secret]' });
  for (const [action, target, args] of [['keys', w.id, {}], ['keys', w.id, { text: '' }], ['redact', null, {}]]) assert.equal((await w.api.refuses('screens', action, target, args)).code, 'bad_request');
  assert.equal((await w.api.refuses('screens', 'keys', 't99', { text: 'x' })).code, 'not_found');
});

test('what the terminals refuse is said in the words of the contract', async (t) => {
  const w = await world(t);
  for (const [theirs, ours] of [[{ code: 'no_such_tab' }, 'not_found'], [{ code: 'busy_tab' }, 'busy'], [{ code: 'timeout' }, 'timeout'], [{ code: 'backend_error' }, 'backend_error'], [{ away: true }, 'unavailable']]) {
    answers(w.tabs, { send: () => { throw Object.assign(new Error('no'), theirs); } });
    assert.equal((await w.api.refuses('screens', 'keys', w.id, { text: 'x' })).code, ours);
  }
});

test('the title a program found does not take the place of the one a person gave', async (t) => {
  const w = await world(t);
  const call = (more) => ask(more);
  await w.api.patch(`/v1/sessions/${w.id}`, call({ title: 'Fixing the till', title_by: 'program' }));
  await w.api.patch(`/v1/sessions/${w.id}`, call({ title: 'Mine' }));
  assert.deepEqual(w.tabs.ran.filter((r) => r[0] === 'rename'), [['rename', w.tab, 'Fixing the till', '--source', 'auto'], ['rename', w.tab, 'Mine', '--source', 'user']]);
  w.tabs.rows[0].title_source = 'user';
  w.tabs.change();
  assert.equal((await w.api.bad('PATCH', `/v1/sessions/${w.id}`, call({ title: 'Other', title_by: 'program' }))).code, 'named_by_a_person');
  await w.api.act(w.id, 'actions', { ...call({ action: 'park' }) }).catch(() => {});
  assert.equal((await w.api.session(w.id)).title, 'Mine');
});

test('the box in one look is put together from what the core knows, and asks nothing of it', async (t) => {
  const w = await world(t, { 'swarmbox-state': 'cat > "$0.$2"; [ $2 = system ] && echo "{\\"health\\": {\\"ready\\": \\"ok\\"}, \\"addons\\": [], \\"containers\\": []}" || echo "{\\"folders\\": []}"', 'swarmbox-worktree': `echo '[{"path": "/w/a"}]'` });
  assert.deepEqual(await w.api.group('overview'), { folders: [] });
  const given = JSON.parse((await import('node:fs')).readFileSync(path.join(`${w.p.file('swarmbox-state')}.workspace`), 'utf8'));
  assert.deepEqual([given.tabs[0].tab, given.sessions[0].id, given.worktrees], [w.tab, w.id, [{ path: '/w/a' }]]);
  await w.api.group('overview/system');
  assert.deepEqual(w.p.calls('swarmbox-state'), ['--section workspace', '--section system']);
});
