// What the engine of goals left on disk, as bots-v1 tells it: which runs of a routine say something new, which stand for many, and what each file of the
// record becomes. The rules are pure (container/bots/goals/runs.mjs); the reader works over a folder made here.
// Run with: node --test tests/fast/test_bots_record.mjs
import test from 'node:test';
import { Files } from '../../container/bots/goals/files.mjs';
import { compare, fold, lastRows, sayKey } from '../../container/bots/goals/runs.mjs';
import { reader, texts } from '../../container/bots/goals/state.mjs';
import { assert, fs, path, tempDir } from '../support/bots/kit.mjs';

let made = 0;
const run = (summary, more = {}) => ({ id: `r${(made += 1)}`, source: 'schedule', automation: 'a1', state: 'done', quiet: false, summary, ...more });
const person = (more = {}) => ({ id: `p${(made += 1)}`, source: 'web', automation: null, state: 'done', summary: 'yes', ...more });
const ids = (set) => [...set];

test('two replies are the same when only their times, counts, case and last mark are not', () => {
  assert.equal(sayKey('All **3** tests passed at 10:42.'), sayKey('all 17 tests passed at 9:05 pm'));
  assert.notEqual(sayKey('3 tests passed'), sayKey('3 tests failed'));
  assert.equal(sayKey(null), '');
});

test('a run repeats the one before it, or says something else than ever; a quiet one says nothing, and a failure begins again', () => {
  const [a, b, c, quiet, d] = [run('ok 1'), run('ok 2'), run('disk full'), run('', { quiet: true }), run('disk full')];
  let r = compare([a, b, c, quiet, d]);
  assert.deepEqual([ids(r.repeated), ids(r.changed)], [[b.id, d.id], [c.id]]);

  const [e, failed, f] = [run('ok'), run('', { state: 'failed' }), run('ok')];
  r = compare([e, failed, f]);
  assert.deepEqual([ids(r.repeated), ids(r.changed)], [[], []], 'after a failure the same words are news again, and nothing else than before');

  const [silent, first] = [run('', { quiet: true }), run('found one')];
  assert.deepEqual(ids(compare([silent, first]).changed), [first.id], 'the first words after quiet runs only');
  const [mute, after] = [run(''), run('x')];
  assert.deepEqual(ids(compare([mute, after]).changed), [], 'a run with no words is not a quiet one');
});

test('only runs of one routine are compared: not those of another, of a person, or that still go', () => {
  const list = [run('ok'), run('ok', { automation: 'a2' }), person({ summary: 'ok' }), run('ok', { state: 'running' }), run('ok', { source: 'web' }), run('ok', { source: 'trigger', automation: 'a3' })];
  assert.deepEqual(ids(compare(list).repeated), []);
});

test('plain runs in a row are their first and their last, which says how many it stands for', () => {
  const row = [1, 2, 3, 4].map((n) => run('', { quiet: true, run: n }));
  let out = fold(row, new Set());
  assert.deepEqual(out.map((x) => [x.g.run, x.folded]), [[1, 0], [4, 2]]);
  // the engine deletes the ones between, so their numbers count, and without numbers what was dropped here
  out = fold([row[0], run('', { quiet: true, run: 40 })], new Set());
  assert.deepEqual(out.map((x) => x.folded), [0, 38]);
  out = fold([0, 0, 0].map(() => run('', { quiet: true })), new Set());
  assert.deepEqual(out.map((x) => x.folded), [0, 1]);
});

test('a run with something of its own is never folded away', () => {
  const quiet = (more) => run('', { quiet: true, ...more });
  const kept = (middle, decided) => fold([quiet(), quiet(), middle, quiet()], new Set(), decided).some((x) => x.g === middle);
  for (const [why, more] of [
    ['it told the person', { calls: [{ tool: 'notify', ok: true }] }], ['it asked', { calls: [{ tool: 'ask' }] }], ['a call failed', { calls: [{ tool: 'run', ok: false }] }],
    ['a call was an error', { calls: [{ tool: 'run', is_error: true }] }], ['a call ended badly', { calls: [{ tool: 'run', outcome: 'failed' }] }],
    ['it did not end well', { state: 'failed', error: 'x' }], ['it went wrong with nothing to say', { error: 'x', summary: '' }],
  ]) assert.ok(kept(quiet(more)), why);
  assert.ok(!kept(quiet({ calls: [null, { tool: 'run', ok: true }, { tool: 'run', outcome: 'timeout', ok: false }] })), 'a wait that ran out is no failure');
  const asked = quiet();
  assert.ok(kept(asked, (id) => id === asked.id), 'a person decided in it');
});

test('a person between two runs, or a run of another kind, begins a new row; another routine does not', () => {
  const q = (more) => run('', { quiet: true, ...more });
  assert.equal(fold([q(), q(), person(), q(), q()], new Set()).length, 5);
  assert.equal(fold([q(), q({ automation: 'a2' }), q(), q({ automation: 'a2' }), q(), q({ automation: 'a2' })], new Set()).length, 4);
  const [a, b, c] = [run('same'), run('same'), run('same')];
  assert.deepEqual(fold([a, b, c], new Set([b.id, c.id])).map((x) => x.g), [a, b, c], 'the first that repeats begins the row');
  assert.equal(fold([a, b, c, q()], new Set([b.id, c.id])).length, 4, 'quiet runs and repeated ones are two rows');
});

test('the last turns are counted as they are read: the runs of a routine between two turns of a person are one', () => {
  const rows = (...gs) => gs.map((g) => ({ g }));
  const sizes = (list, o) => lastRows(list, o).length;
  const hour = Array.from({ length: 10 }, () => run('x'));
  assert.equal(sizes(rows(person(), person(), ...hour), { most: 2 }), 11, 'ten runs and one turn');
  assert.equal(sizes(rows(run('x'), person(), run('x')), { most: 2 }), 2);
  assert.equal(sizes(rows(run('x'), run('x', { state: 'stopped' }), run('x')), { most: 2 }), 2, 'one that was stopped stands alone');
  const failed = run('x', { state: 'failed' });
  assert.equal(sizes(rows(run('x'), failed, run('x')), { most: 2 }), 2, 'and one that failed');
  assert.equal(sizes(rows(run('x'), failed, run('x')), { most: 2, hostError: () => true }), 3, 'but not for a reason of the box');
  assert.equal(sizes(rows(...Array.from({ length: 9 }, () => person())), { turns: 4 }), 4);
  assert.equal(sizes([]), 0);
});

// ---- the reader

const NOW = Date.parse('2026-12-01T12:00:00Z');
const S = NOW / 1000;
const off = { read: () => ({ items: [{ id: 'autocontext', value: true }] }) };

function record(t, files, { on = true, now = NOW } = {}) {
  const dir = tempDir(t, 'sbrec-');
  const [run_, state, home] = ['run', 'state', 'home'].map((n) => path.join(dir, n));
  for (const d of [run_, state, home]) fs.mkdirSync(d);
  const all = { ...(on ? { 'run/status.json': { pid: process.pid, stopped: false, sessions: {}, ...files.status } } : {}), ...files };
  delete all.status;
  for (const [name, o] of Object.entries(all)) {
    const file = path.join(dir, name.startsWith('run/') ? name : `state/${name}`);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, typeof o === 'string' ? o : Array.isArray(o) ? o.map((x) => `${JSON.stringify(x)}\n`).join('') : JSON.stringify(o));
  }
  const kept = new Files();
  return { dir, state, home, files: kept, read: reader({ run: run_, state, home, files: kept, settings: off, installed: () => files.installed !== false, now: () => now }) };
}
const goal = (id, more = {}) => ({ [`goals/${id}/state.json`]: { id, source: 'web', session: 'default', text: 'do it', state: 'done', created: S - 60, started: S - 59, ended: S - 50, summary: 'did it', ...more } });

test('a thread shows what was asked in it for twelve hours, since a person began again, and what runs now however old', (t) => {
  const { read } = record(t, {
    ...goal('old', { created: S - 13 * 3600, ended: S - 13 * 3600 }), ...goal('before', { created: S - 5000, ended: S - 4900 }), ...goal('new'), ...goal('other', { session: 'work' }), ...goal('lost', { session: '../x' }),
    ...goal('long', { created: S - 20 * 3600, started: S - 20 * 3600, ended: null, state: 'running', session: 'work' }),
    'conversation.json': { since: S - 1000 },
    'sessions.json': { items: [{ id: 'work', name: 'Work', scope: 'all', archived: false }, { id: 'work', name: 'twice' }, { id: 'Bad Id' }, { id: 'gone', name: '', scope: 'repo:/x', autonomy: 'auto', archived: true }, null] },
    status: { sessions: { work: { current: 'long' } } },
  });
  const v = read();
  assert.deepEqual(v.threads.map((x) => [x.id, x.name, x.scope, x.autonomy, x.archived]), [['default', 'default', null, null, false], ['work', 'Work', null, null, false], ['gone', 'gone', 'repo:/x', 'auto', true]]);
  assert.deepEqual(v.threads[0].turns, ['lost', 'new'], 'one of a thread that has no name we know is in the first');
  assert.deepEqual(v.threads[1].turns, ['long', 'other']);
  assert.deepEqual([v.threads[0].state, v.threads[1].state, v.state], ['idle', 'working', 'working']);
  assert.deepEqual([v.threads[1].turn_id, v.threads[0].turn_id, v.threads[2].turn_id], ['long', 'new', null]);
  assert.deepEqual(v.running.map((r) => [r.thread, r.turn]), [['work', 'long']]);
});

test('goals are in the order they were asked, by their names when at the same time, and what is no goal is left out', (t) => {
  const { read } = record(t, { ...goal('b', { created: S - 5 }), ...goal('a', { created: S - 5 }), ...goal('c', { created: 0, started: S - 9 }), 'goals/.tmp/state.json': { id: 'x' }, 'goals/broken/state.json': '{', 'goals/empty/x': '' });
  assert.deepEqual(read().threads[0].turns, ['c', 'a', 'b']);
});

test('what waits for a person: an approval until it is decided, a question until its time is over', (t) => {
  const of = (more) => record(t, { ...goal('g', { state: 'running', ended: null }), status: { sessions: { default: { current: 'g' } } }, ...more }).read();
  const [p, q] = [{ 'goals/g/pending_action.json': { id: 'p1', kind: 'run', text: 'rm x', deadline: S + 9 } }, { 'goals/g/pending_question.json': { id: 'q1', question: 'which?', deadline: S + 9 } }];
  assert.deepEqual(of({ ...p, ...q }).asks.map((a) => a.id), ['p1', 'q1']);
  assert.equal(of(p).threads[0].state, 'waiting');
  assert.deepEqual(of({ ...p, 'goals/g/decision.json': { id: 'p1', decision: 'approve' } }).asks, []);
  assert.equal(of({ ...p, 'goals/g/decision.json': { id: 'p0', decision: 'approve' } }).asks.length, 1, 'the decision of another');
  assert.deepEqual(of({ 'goals/g/pending_question.json': { id: 'q1', question: 'which?', deadline: S - 1 } }).asks, []);
  assert.equal(of(goal('g', { state: 'waiting_approval', ended: null })).threads[0].state, 'waiting', 'the engine says so before the file is there');
  assert.deepEqual(of({ ...p, ...goal('g') }).asks, [], 'a goal that ended waits for nobody');
  assert.deepEqual(of({ 'goals/g/decision.json': { id: 'p1', decision: 'approve' } }).facts.decided('g'), [{ approval_id: 'p1', outcome: 'allowed' }]);
  assert.deepEqual(of({ 'goals/g/decision.json': { id: 'p1', decision: 'veto' }, 'goals/g/approvals.jsonl': [{ approval_id: 'p0', outcome: 'allowed' }] }).facts.decided('g').map((d) => d.outcome), ['allowed', 'cancelled']);
});

test('a queue is told with its runs, without what has no name', (t) => {
  const { read } = record(t, { status: { sessions: { default: { queue: [{ id: 'g1', text: 'later', queued: S }, { id: '../x' }, null, { id: 'g2', source: 'schedule', automation_name: 'Hourly', run: 3 }] } } } });
  const [d] = read().threads;
  assert.equal(d.state, 'queued');
  assert.deepEqual(d.queue.map((q) => [q.turn_id, q.source, q.run]), [['g1', 'web', null], ['g2', 'schedule', { name: 'Hourly', number: 3 }]]);
});

test('one that is off says why, and is off in every thread', (t) => {
  const why = (files, on = false) => { const v = record(t, files, { on }).read(); return [v.state, v.threads[0].state, v.problem && v.problem.code]; };
  assert.deepEqual(why({ installed: false }), ['off', 'off', 'not_installed']);
  assert.deepEqual(why({ 'run/crashloop': 'x' }), ['off', 'off', 'crashed']);
  assert.deepEqual(why({ 'run/watch.pid': String(process.pid) }), ['off', 'off', 'restarting']);
  assert.deepEqual(why({}), ['off', 'off', 'stopped']);
  assert.deepEqual(why({ status: { stopped: true } }, true), ['off', 'off', 'stopped']);
  assert.deepEqual(why({ status: { pid: 0 } }, true), ['off', 'off', 'stopped']);
  assert.deepEqual(why({}, true), ['idle', 'idle', null]);
});

test('a login: where it comes from, and the attempt to make one while it matters', (t) => {
  const of = (login, files = {}) => record(t, { status: { login, updated: S - 100 }, ...files }).read().blocks.login;
  assert.equal(record(t, {}).read().blocks.login, null);
  assert.deepEqual([of({ via: 'env', connect: true }).via, of({ via: 'agent' }).via, of({}).via, of({ via: 'saved', saved: S - 9 }).via], ['host', 'agent', 'none', 'none'], 'saved, and the file is not there');
  const saved = of({ via: 'none', oauth: true }, { 'login.json': {} });
  assert.deepEqual([saved.via, saved.account], ['saved', true], 'made just now, before the engine says it');
  assert.equal(of({ via: 'saved', saved: S - 9 }, { 'login.json': {} }).saved_at, new Date(NOW - 9000).toISOString());
  const attempt = (o) => of({ connect: true }, { 'run/connect.json': { id: 'c1', updated: S - 60, ...o } }).attempt;
  assert.deepEqual([attempt({ state: 'waiting', pid: process.pid, url: 'https://x.dev/a' })].map((a) => [a.state, a.url, a.problem]), [['waiting', 'https://x.dev/a', null]]);
  assert.equal(attempt({ state: 'waiting', url: 'http://x.dev' }).url, null, 'an address that is not https is not shown');
  assert.deepEqual([attempt({ state: 'waiting', pid: 2 ** 30 })].map((a) => [a.state, a.problem]), [['failed', 'failed']], 'who made it is gone');
  assert.equal(attempt({ state: 'failed', error: 'expired' }).problem, 'expired');
  assert.equal(attempt({ state: 'waiting', updated: S - 7200, pid: process.pid }).state, 'waiting', 'it still goes, however long');
  assert.equal(attempt({ state: 'done', updated: S - 7200 }), null, 'over, and long ago');
  assert.equal(attempt({ state: 'waiting', id: '' }), null);
});

test('what is known of the repositories: how the text of each one is, by the last thing that was done about it', (t) => {
  const K = (n) => String(n).repeat(16);
  const call = (n, phase, ago, more = {}) => ({ id: `e${n}${phase}`, ts: S - ago, kind: 'autocontext', key: K(n), phase, repo: `r${n}`, ...more });
  const { read } = record(t, {
    'system_events.jsonl': [
      call(1, 'started', 50), call(1, 'made', 40), call(2, 'started', 30), call(3, 'started', 1000), call(4, 'failed', 20, { reason: 'no_model', retry_min: 5, error: 'none' }), call(5, 'failed', 900), call(6, 'started', 5, { top: '/w/six' }),
      { ...call(7, 'made', 1), key: 'nope' }, { ...call(8, 'made', 1), kind: 'notify' }, call(9, 'session', 1),
    ],
    ...Object.fromEntries([1, 2, 3, 4, 5].map((n) => [`digests/repos/${K(n)}.json`, { repo: `r${n}`, top: `/w/${n}`, at: S - 100 * n, base: 'abc' }])),
    [`digests/repos/${K(5)}.json`]: { repo: 'r5', top: 'relative', at: S - 1 }, 'digests/repos/x.json': {}, [`digests/repos/${K(1)}.md`]: 'text',
    'digests/sessions/t4.json': { agent: 'claude', cwd: '/w/1', key: K(1), context: 'x', changes: 2.7, waiting: true, reason: 'writing', at: S - 3 }, 'digests/sessions/t5.json': { key: 'no', off: true, reason: 'r' }, 'digests/sessions/bad name.json': {},
  });
  const { items, sessions, on } = read().blocks.repositories;
  assert.equal(on, true);
  assert.deepEqual(Object.fromEntries(items.map((r) => [r.name, r.state])), { r1: 'ready', r2: 'writing', r3: 'stuck', r4: 'failed', r5: 'ready', r6: 'writing' }, 'one written after its failure is ready');
  assert.deepEqual(items.map((r) => r.name).slice(0, 3), ['r5', 'r6', 'r4'], 'the newest first');
  const [five, six, four] = items;
  assert.deepEqual([five.folder, six.folder.path, six.written_at, four.last_call.retry_minutes, four.last_call.reason], [null, 'w/six', null, 5, 'no_model']);
  assert.deepEqual(sessions.map((s) => [s.tab, s.agent, s.repository_id, s.given, s.changed_files, s.outcome, s.reason]), [['t4', 'claude', K(1), true, 2, 'waiting', 'writing'], ['t5', '', null, false, 0, 'off', '']]);
});

test('notes, summaries and routines: what has the shape they have, and routines for a day after their end', (t) => {
  const { read } = record(t, {
    'notes/house.md': '- one\n\n* two\n', 'notes/Bad.md': 'x', 'notes/x.txt': 'x',
    'summaries.json': { schema: 1, tabs: { t1: { text: 'works', at: '2026-12-01T11:00:00Z' }, t2: { text: '', at: '2026-12-01T11:00:00Z' }, t3: { text: 'x', at: 'yesterday' } } },
    'automations.json': { items: [{ id: 'a10', state: 'active' }, { id: 'a2', state: 'active' }, { id: 'a3', state: 'paused' }, { id: 'a4', state: 'ended', ended: S - 60 }, { id: 'a5', state: 'ended', ended: S - 90000 }, { id: 'A?', state: 'active' }, { id: 'a6', state: 'ended', ended: S - 30 }] },
  });
  const b = read().blocks;
  assert.deepEqual(b.memory.map((n) => [n.name, n.preview]), [['house', 'one / two']]);
  assert.deepEqual(Object.entries(b.summaries).map(([k, v]) => [k, v.text, v.attention]), [['t1', 'works', 'none']]);
  assert.deepEqual(b.routines.map((r) => r.id), ['a2', 'a10', 'a3', 'a6', 'a4']);
  assert.deepEqual(record(t, { 'summaries.json': { schema: 2, tabs: { t1: { text: 'x', at: '2026-12-01T11:00:00Z' } } } }).read().blocks.summaries, {});
});

test('the history is of twelve hours, without what an agent read as it began; what it told a person is told with its turn', (t) => {
  const v = record(t, {
    ...goal('g', { source: 'schedule', automation: 'a1', automation_name: 'Hourly', run: 4 }),
    'system_events.jsonl': [{ id: 'e0', ts: S - 50000, kind: 'restart' }, { id: 'e1', ts: S - 9, kind: 'autocontext', phase: 'session' }, { id: 'e2', ts: S - 8, kind: 'notify', text: 'look\nhere', goal: 'g', level: 'warn' }, { id: 'e3', ts: S - 7, kind: 'notify', text: 'x', code: 'sound' }, { id: 'e4', ts: S - 6, kind: 'notify', text: ' ' }, { id: 'e5', ts: S - 5, kind: 'notify', text: 'y', level: 'loud' }, { id: 'e6' }],
  }).read();
  assert.deepEqual(v.blocks.history.map((e) => e.id), ['e2', 'e3', 'e4', 'e5']);
  assert.deepEqual(v.blocks.history[0].data.run, { name: 'Hourly', number: 4, ended_at: new Date(NOW - 50000).toISOString() });
  assert.deepEqual(v.facts.said.map((s) => [s.id, s.text, s.level, s.turn && s.turn.id]), [['e2', 'look here', 'warn', 'g'], ['e5', 'y', 'info', null]]);
});

test('a text is read whole by its name, and the folder of a repository only while it is there', (t) => {
  const key = 'a'.repeat(16);
  const w = record(t, { 'notes/n.md': 'all of it', [`digests/repos/${key}.json`]: { repo: 'r' }, [`digests/repos/${key}.md`]: 'about r', 'system_events.jsonl': [{ ts: 1, kind: 'autocontext', key, top: '/gone' }] });
  const T = texts({ state: w.state, files: w.files });
  assert.deepEqual([T.note('n'), T.note('none'), T.repository('repos', key).text, T.repository('repos', 'b'), T.top(key)], ['all of it', null, 'about r', null, '']);
  fs.appendFileSync(path.join(w.state, 'system_events.jsonl'), `${JSON.stringify({ ts: 2, kind: 'autocontext', key, top: w.home })}\n`);
  assert.equal(T.top(key), w.home, 'the last place it was seen at');
});
