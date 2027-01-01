// What a person asked of the list of agents shows before the box did it, and the box has the last word (web/app/soon.js).
// Run with: node --test tests/fast/test_soon.mjs
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

globalThis.document = { getElementById: () => null, querySelector: () => null, querySelectorAll: () => [] };
const { state, actions } = await import('../../app/state.js');
const { tabTitleParts } = await import('../../app/icons.js');
const { asking, cameFrom, comingShown, leaves, opens, shownOf } = await import('../../app/soon.js');

const ROOT = '/w/shop';
const row = (address, more = {}) => ({ address, session: `ses_${address}`, name: address, agent: 'claude', cwd: ROOT, labels: {}, repo: { root: ROOT, name: 'shop', is_worktree: false }, ...more });
const later = () => { const o = {}; o.done = new Promise((ok, no) => Object.assign(o, { ok, no })); return o; };
const box = (...rows) => { const { terminals, opened } = shownOf(rows); state.terminals = terminals; if (opened) actions.connectPty(opened); };
const shown = () => state.terminals.map((t) => t.address);

state.agentReg.byName.set('claude', 'claude');
actions.connectPty = (a) => { state.activeId = a; };
actions.leaveStage = () => { state.activeId = null; };
beforeEach(() => { state.coming = []; box(row('t1'), row('t2'), row('t3')); state.visualOrder = ['t1', 't2', 't3']; state.activeId = 't2'; });

test('a closed agent is gone at once, its neighbour has the stage, and a refusal brings it back', async () => {
  const asked = later();
  const closing = leaves('t2', () => asked.done);
  assert.deepEqual([shown(), state.activeId], [['t1', 't3'], 't3']);
  box(row('t1'), row('t2'), row('t3')); // the box still lists it
  assert.deepEqual(shown(), ['t1', 't3']);
  asked.no(new Error('refused'));
  await assert.rejects(closing, /refused/);
  assert.deepEqual(shown(), ['t1', 't2', 't3']);
});

test('an agent being opened has its row and the stage, which its session takes as the box lists it', async () => {
  const asked = later();
  const opening = opens((begun) => { begun({ agent: 'claude', cwd: `${ROOT}/`, apart: false }); return asked.done; });
  const coming = comingShown();
  assert.deepEqual([state.coming.length, coming.repo.root, state.activeId], [1, ROOT, null]);
  box(row('t1'), row('t2'), row('t3'), row('t4', { cwd: '/w/other' }));
  assert.equal(comingShown(), coming, 'a session of another folder is not it');
  box(row('t1'), row('t2'), row('t3'), row('t5'));
  assert.deepEqual([state.coming.length, state.activeId, cameFrom('t5')], [0, 't5', coming.address]);
  asked.ok({ address: 't5' });
  await opening;
  assert.equal(state.activeId, 't5');
});

test('who went to another tab meanwhile stays there, and one that does not open gives the stage back', async () => {
  const slow = later();
  const opening = opens((begun) => { begun({ agent: 'claude', cwd: ROOT, apart: true }); return slow.done; });
  actions.connectPty('t1');
  box(row('t1'), row('t2'), row('t3'), row('t6', { cwd: '/w/.wt/a', labels: { 'swarmbox.worktree': '/w/.wt/a' }, repo: { root: ROOT, name: 'shop', is_worktree: true } }));
  slow.ok({ address: 't6' });
  await opening;
  assert.deepEqual([state.activeId, state.coming.length], ['t1', 0]);
  await assert.rejects(opens((begun) => { begun({ agent: 'claude', cwd: ROOT, apart: true }); return Promise.reject(new Error('no')); }), /no/);
  assert.deepEqual([state.activeId, state.coming.length], ['t1', 0]);
});

test('the row stays until the list has its session, and a chat in a worktree still to be made has no name yet', async () => {
  const asked = later();
  const opening = opens((begun) => { begun({ agent: 'claude', cwd: ROOT, apart: true, view: 'chat' }); return asked.done; });
  const coming = comingShown();
  assert.equal(coming.unnamed, true);
  asked.ok({ address: 'c9' });
  await opening;
  assert.equal(comingShown(), coming, 'the box has it, the list not yet');
  box(row('t1'), row('t2'), row('t3'), row('c9', { cwd: '/w/.wt/b' }));
  assert.deepEqual([state.coming.length, state.activeId, cameFrom('c9')], [0, 'c9', coming.address]);
  const same = opens((begun) => { begun({ agent: 'claude', cwd: ROOT, apart: false, view: 'chat' }); return Promise.resolve({ address: 't1' }); });
  assert.deepEqual([state.coming[0].unnamed, tabTitleParts(state.coming[0]).title], [false, 'shop'], 'one in the folder reads as it will');
  await same;
});

test('a row says that its worktree is looked at, until the answer', async () => {
  const asked = later();
  const looking = asking('t1', () => asked.done);
  assert.deepEqual([...state.leavingSoon], ['t1']);
  asked.ok({ dirty: true });
  assert.deepEqual(await looking, { dirty: true });
  assert.equal(state.leavingSoon.size, 0);
});
