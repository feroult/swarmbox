// The words of the engine of goals as those of bots-v1 (container/bots/goals/shape.mjs): each whole, with everything and with nothing.
import { test } from 'node:test';
import { approvalOf, actionOf, entryOf, factsOf, fieldsOf, liveOf, noteOf, previewOf, problemOf, questionOf, repeats, routineOf, turnOf, when, word } from '../../container/bots/goals/shape.mjs';
import { assert } from '../support/core/kit.mjs';

const T = 1767000000;
const at = (s = 0) => new Date((T + s) * 1000).toISOString();
const DAWN = new Date(0).toISOString();
const turn = (g, more = {}) => turnOf({ id: 'g1', state: 'done', created: T, ...g }, { thread: 'main', now: false, calls: [], said: [], decisions: [], changed: false, repeated: false, folded: false, ...more });

test('the facts of a refusal: words, numbers and yes or no, at most twelve; anything else is left out', () => {
  assert.deepEqual(fieldsOf({ a: true, b: 2, c: 'x'.repeat(90), d: NaN, e: null, f: {}, 'G h': 1, i: Infinity }), { a: true, b: 2, c: 'x'.repeat(80) });
  assert.deepEqual([fieldsOf(null), fieldsOf('word'), fieldsOf(undefined)], [{}, {}, {}]);
  assert.equal(Object.keys(fieldsOf(Object.fromEntries('abcdefghijklmnop'.split('').map((k) => [k, 1])))).length, 12);
});

test('an action says what a client may show of it: a note and an answer not their text', () => {
  assert.deepEqual(actionOf('open', { tab: 't1', seconds: 5, text: ' a\nb ', secret: 'x', path: {}, worktree: true }), { name: 'open', args: { tab: 't1', text: 'a b', seconds: '5', worktree: true } });
  assert.deepEqual(actionOf('open', { worktree: 'yes', question: 'why?' }).args, {});
  assert.deepEqual(actionOf('ask', { question: 'why?' }).args, { text: 'why?' });
  assert.deepEqual(actionOf('ask', {}).args, {});
  assert.equal(actionOf('notify', { text: 'x'.repeat(600) }).args.text.length, 500);
  assert.equal(actionOf('other', { text: 'x'.repeat(600) }).args.text.length, 120);
  for (const name of ['note', 'answer']) assert.deepEqual(actionOf(name, { text: 'x', name: 'n' }).args, { name: 'n' });
  assert.deepEqual([actionOf('Bad Name', 'x'), actionOf('a', null)], [{ name: 'other', args: {} }, { name: 'a', args: {} }]);
});

test('why it failed, and a time or none', () => {
  assert.equal(problemOf({ state: 'done', error: 'x' }), null);
  assert.deepEqual(problemOf({ state: 'failed' }), { code: 'failed', message: 'it failed', until: null, fields: {} });
  assert.deepEqual(problemOf({ state: 'failed', error_code: 'usage_limit', error: 'full', error_until: T, error_status: 429 }), { code: 'usage_limit', message: 'full', until: at(), fields: { status: 429 } });
  assert.deepEqual([when(0), when('x'), when(T)], [null, null, at()]);
  assert.deepEqual([word('a.b-c_1'), word('A'), word('', 'none')], ['a.b-c_1', 'other', 'none']);
});

test('a note is repeated by a reply that has it inside, or seven of ten of its words', () => {
  assert.equal(repeats('The tests **pass**.', 'the tests'), true);
  assert.deepEqual([repeats('', 'x'), repeats('x', ''), repeats('x', undefined)], [false, false, false]);
  const ten = 'alpha bravo charlie delta echo foxtrot golf hotel india juliet';
  const reply = (n) => ten.split(' ').slice(0, n).reverse().join(' ');
  assert.deepEqual([repeats(reply(7), ten), repeats(reply(6), ten)], [true, false]);
  assert.deepEqual([repeats('four three two one', 'one two three four'), repeats('three two one', 'one two three')], [true, false], 'three words are too few to tell');
  assert.equal(repeats('it is so on at by', 'so it is at on by'), false, 'words of two letters say nothing');
});

test('a turn with nothing said has every field, empty', () => {
  assert.deepEqual(turn({}), {
    id: 'g1', thread_id: 'main', request_id: null, source: 'web', run: null, text: '', command: null, state: 'done', created_at: at(), started_at: null, ended_at: null, quiet: false,
    changed: false, repeated: false, folded: false, steps: [], decisions: [], doing: null, notes: [], asides: [], reply: '', problem: null, stopped_by: null,
  });
  assert.deepEqual([turn({ created: 0, started: T }).created_at, turn({ created: 0 }).created_at], [at(), DAWN]);
});

test('its state: it waits for the person, is in the queue, or runs; who stopped it', () => {
  assert.deepEqual([turn({ state: 'queued' }).state, turn({ state: 'running' }).state, turn({ state: 'running' }, { waits: true }).state, turn({}, { waits: true }).state], ['queued', 'running', 'waiting', 'done']);
  assert.deepEqual([turn({ state: 'stopped' }).stopped_by, turn({ state: 'stopped', error_code: 'service_stopped' }).stopped_by, turn({ error_code: 'service_stopped' }).stopped_by], ['user', 'service', null]);
  assert.deepEqual([turn({ quiet: true }).quiet, turn({ quiet: true, automation: 'a1' }).quiet], [false, true], 'only a run is quiet');
  assert.deepEqual([turn({ client_id: 'req_0123456789' }).request_id, turn({ client_id: 'mine' }).request_id], ['req_0123456789', null]);
});

test('what was asked: the line the engine put before it is taken off, of a run and of a button of the page', () => {
  const said = (g) => { const { text, command } = turn(g); return [text, command]; };
  assert.deepEqual(said({ automation: 'a3', text: '[automation a3 (every 10 min)]\nlook' }), ['look', null]);
  assert.deepEqual(said({ text: '[automation a3]\nlook' }), ['[automation a3]\nlook', null], 'a person wrote it');
  assert.deepEqual(said({ source: 'ui', text: '[ui-action lang=pt-BR: Explain ]\nthe tab' }), ['the tab', 'Explain']);
  assert.deepEqual(said({ source: 'ui', text: '[ui-action: ]' }), ['', null]);
  assert.deepEqual(said({ source: 'web', text: '[ui-action: Explain]\nx' }), ['[ui-action: Explain]\nx', null]);
  assert.deepEqual(said({ text: ' one\ntwo ' }), ['one\ntwo', null]);
});

test('the run of a routine', () => {
  const none = { routine_id: 'a1', kind: 'schedule', name: '', about: '', about_language: '', asked: '', number: 0, of: null, every: null, cron: null, at: null, until: null, reason: '', follow: false, late: false };
  assert.deepEqual(turn({ automation: 'a1' }).run, none);
  assert.deepEqual(turn({ automation: 'a1', automation_name: 'CI', automation_kind: 'trigger', run: 2.7, run_of: 5, every: 60, cron: '* * * * *', at: T, until: T + 1, reason: 'late by a minute', follow: true },
    { routine: { about: 'the CI', about_lang: 'en', asked: 'watch it' } }).run,
  { ...none, kind: 'trigger', name: 'CI', about: 'the CI', about_language: 'en', asked: 'watch it', number: 2, of: 5, every: 60, cron: '* * * * *', at: at(), until: at(1), reason: 'late by a minute', follow: true, late: true });
  const run = (g) => turn({ automation: 'a1', ...g }).run;
  assert.deepEqual([run({ source: 'trigger' }).kind, run({ late: true }).late, run({ reason: 'lately' }).late, run({ every: -1 }).every], ['trigger', true, false, null]);
});

test('the steps: what each did and how it ended; what the box never saw is told of a turn that is not complete', () => {
  const step = (c) => turn({}, { calls: [{ tool: 'send', t: T, ...c }] }).steps[0];
  assert.deepEqual(step({ args: { tab: 't1' }, summary: 'sent' }), { at: at(), action: { name: 'send', args: { tab: 't1' } }, tab: 't1', outcome: 'ok', summary: 'sent', refusal: null });
  assert.deepEqual([step({}).tab, step({ ok: false }).outcome, step({ is_error: true }).outcome, step({ outcome: 'timeout', ok: true }).outcome, step({ outcome: 'odd' }).outcome], [null, 'failed', 'failed', 'timeout', 'ok']);
  assert.deepEqual(step({ code: 'busy', fields: { n: 1 } }).refusal, { code: 'busy', fields: { n: 1 } });
  assert.deepEqual(turn({}, { calls: [null, {}, { tool: 'done' }, { tool: 'say' }, { tool: 'read' }] }).steps.map((s) => s.action.name), ['read']);
  const refused = { brain: { refused_tools: ['Bash'] }, started: T };
  assert.deepEqual(turn({ state: 'failed', error_code: 'incomplete', ...refused }, { calls: [{ tool: 'read' }] }).steps.map((s) => [s.action.name, s.outcome, s.refusal && s.refusal.code]), [['other', 'failed', 'unknown_name'], ['read', 'ok', null]]);
  assert.deepEqual([turn({ state: 'failed', error_code: 'incomplete' }).steps, turn({ state: 'failed', error_code: 'x', ...refused }).steps, turn({ error_code: 'incomplete', ...refused }).steps], [[], [], []]);
  const calls = [{ tool: 'read' }, { tool: 'send', args: { tab: 't1' } }];
  assert.deepEqual([turn({ state: 'running' }, { now: true, calls }).doing, turn({ state: 'running' }, { calls }).doing, turn({ state: 'running' }, { now: true }).doing], [{ name: 'send', args: { tab: 't1' } }, null, null]);
});

test('the reply is what it says at the end, else the last it told; the rest is beside it, once, and nothing of a quiet run', () => {
  const said = [{ t: T + 2, text: 'I look at the CI' }, { t: T + 3, text: 'I look at the CI' }, { t: T + 4, text: ' ' }, { t: T + 5, text: 'all is green' }];
  const of = (g, more) => { const { reply, notes, asides } = turn(g, more); return [reply, notes, asides.map((a) => [a.kind, a.text, a.at])]; };
  assert.deepEqual(of({ texts: [{ t: T + 1, text: 'hm' }] }, { said }), ['all is green', ['I look at the CI'], [['thought', 'hm', at(1)], ['said', 'I look at the CI', at(2)]]]);
  assert.deepEqual(of({ summary: ' green ' }, { said: said.slice(0, 1) }), ['green', ['I look at the CI'], [['said', 'I look at the CI', at(2)]]]);
  assert.deepEqual(of({ state: 'failed', error: 'x' }, { said: said.slice(0, 1) }), ['', ['I look at the CI'], [['said', 'I look at the CI', at(2)]]], 'the reason is told apart');
  assert.equal(of({ state: 'failed' }, { said: said.slice(0, 1) })[0], 'I look at the CI');
  assert.deepEqual(of({ state: 'running' }, { said: said.slice(0, 1) }), ['', ['I look at the CI'], []]);
  assert.deepEqual([of({ quiet: true }, { said })[2], of({ quiet: true, state: 'failed' }, { said })[2].length], [[], 1]);
});

test('what was decided, and what is asked of the person', () => {
  assert.deepEqual(turn({}, { decisions: [null, {}, { approval_id: 'p1', outcome: 'approved', decided_by: 'Ana' }, { approval_id: 'p2' }] }).decisions, [{ ask_id: 'p1', outcome: 'approved', by: 'Ana' }, { ask_id: 'p2', outcome: 'closed', by: null }]);
  const none = { id: 'p1', kind: 'approval', thread_id: 'main', turn_id: 'g1', mode: 'allow', action: 'act', risk: null, tab: null, text: '', reasons: [], options: [], deadline: null };
  assert.deepEqual(approvalOf({ id: 'p1' }, 'main', 'g1'), none);
  assert.deepEqual(approvalOf({ id: 'p1', mode: 'veto', kind: 'send', risk: 'high', tab: 't1', text: 'x', reasons: ['r'], deadline: T }, 'main', 'g1'), { ...none, mode: 'countdown', action: 'send', risk: 'high', tab: 't1', text: 'x', reasons: ['r'], deadline: at() });
  assert.deepEqual(questionOf({ id: 'q', question: 'which?', options: Array(9).fill('a') }, 'main', 'g1'), { ...none, id: 'q', kind: 'question', mode: null, action: null, text: 'which?', options: Array(8).fill('a') });
});

test('a routine: with nothing, with everything, and which of its runs said the same as the one before', () => {
  const keyOf = (s) => s.trim();
  const of = (x) => routineOf(x, new Map([['g1', 'told']]), keyOf);
  const none = {
    id: 'a1', kind: 'schedule', state: 'ended', name: '', about: '', about_language: '', asked: '', how: '', prompt: '', every: null, cron: null, at: null, when: null, tab: null, tab_name: '', match: '',
    runs: { all: 0, ok: 0, failed: 0, counted: 0, most: null }, next_at: null, last_at: null, expires_at: null, ended_at: null, why: '', paused_by: null, paused_until: null, resumed_at: null, history: [],
  };
  assert.deepEqual(of({ id: 'a1', every: 0 }), none);
  assert.deepEqual(of({ id: 'a1', kind: 'trigger', state: 'paused', every: 60, when: 'idle', tab: 't1', runs: 4, max_runs: 9, failed_runs: 1, paused_by: 'user', paused_until: T, next: T }),
    { ...none, kind: 'trigger', state: 'paused', every: 60, when: 'idle', tab: 't1', tab_name: 't1', runs: { all: 4, ok: 4, failed: 1, counted: 4, most: 9 }, paused_by: 'user', paused_until: at(), next_at: at() });
  const active = of({ id: 'a1', state: 'active', paused_by: 'user', paused_until: T, tab: 't1', label: 'CI', runs: 4, ok_runs: 0, counted: 2 });
  assert.deepEqual([active.paused_by, active.paused_until, active.tab_name, active.runs.ok, active.runs.counted], [null, null, 'CI', 0, 2]);
  const run = (o) => ({ t: T, state: 'done', summary: 'same', ...o });
  const again = (...runs) => of({ id: 'a1', history: runs.map(run) }).history.map((h) => h.repeated);
  assert.deepEqual(again({}, {}, { summary: 'new' }, {}), [false, true, false, false]);
  assert.deepEqual([again({ quiet: true }, {}), again({}, { quiet: true }), again({ state: 'failed' }, {}), again({}, { state: 'failed' }), again({ summary: '' }, { summary: ' ' })], Array(5).fill([false, false]));
  assert.deepEqual(of({ id: 'a1', history: [run({ run: 3, goal: 'g1' }), { state: 'odd' }] }).history, [
    { number: 3, at: at(), state: 'done', quiet: false, repeated: false, summary: 'same', said: 'told', problem: null }, { number: 0, at: DAWN, state: 'done', quiet: false, repeated: false, summary: '', said: '', problem: null }]);
  const long = of({ id: 'a1', history: Array.from({ length: 40 }, (_, i) => run({ run: i + 1 })) }).history;
  assert.deepEqual([long.length, long[0].number, long[0].repeated], [30, 11, true], 'the one before the first is still looked at');
});

test('what the engine wrote of itself: times as times, paths as places, nothing that is empty', () => {
  assert.deepEqual(factsOf({ id: 'e', ts: T, t: 1, kind: 'x', time: 'z', a: '', b: false, c: null, until: T, at: 0, cwd: '/home/me/p', file: 'just a name', n: 0, yes: true, s: 'x'.repeat(400), text: 'y'.repeat(400), o: {},
    fields: { q: 1, r: null }, agents: [null, 'x', { tab: 't1' }, { tab: 't2', name: 'n', agent: 'demo', gone: 1 }] }, '/home/me'), {
    until: at(), cwd: { root: 'home', path: 'p' }, file: 'just a name', n: 0, yes: true, s: 'x'.repeat(300), text: 'y'.repeat(400), fields: { q: 1 },
    agents: [{ tab: 't1', name: 't1', agent: '', gone: false }, { tab: 't2', name: 'n', agent: 'demo', gone: true }],
  });
  const goals = new Map([['g1', { automation: 'a1', automation_name: 'CI', run: 2, ended: T }], ['g2', {}]]);
  const entry = (ev) => entryOf({ kind: 'notify', ts: T, text: 'a\nb', ...ev }, goals, '/h');
  assert.deepEqual(entry({ goal: 'g1' }), { id: `ev-${T * 1000}`, kind: 'notify', at: at(), data: { goal: 'g1', text: 'a b', run: { name: 'CI', number: 2, ended_at: at() } } });
  assert.deepEqual([entry({ goal: 'g2' }).data, entry({ goal: 'g9', code: 'c' }).data], [{ goal: 'g2', text: 'a b' }, { goal: 'g9', code: 'c', text: 'a\nb' }]);
  assert.deepEqual(entryOf({ id: 'e1' }, goals, '/h'), { id: 'e1', kind: 'other', at: DAWN, data: {} });
  assert.deepEqual(noteOf('n', '- one\n\n * two \n', T * 1000), { name: 'n', preview: 'one / two', changed_at: at() });
  assert.deepEqual([previewOf(null), previewOf({ reply: '**a** [b](c) ```x```' }), previewOf({ text: 'q' }), previewOf({})], ['', 'a b', 'q', '']);
});

test('the turn as it is written: each fact, and none that is not known', () => {
  const live = (type, ev = {}) => { const o = liveOf({ seq: 3, t: T, type, ...ev }); return o && o.data; };
  assert.deepEqual(liveOf({ seq: 3, type: 'say', text: 'x', extra: 1 }), { n: 3, at: DAWN, type: 'say', data: { text: 'x' } });
  assert.equal(live('odd'), null);
  assert.deepEqual([live('done', { summary: 's' }), live('state', { state: 'failed', error: 'e' }).problem.message, live('state', { state: 'running' })], [{ text: 's' }, 'e', { state: 'running', problem: null }]);
  for (const type of ['action.start', 'action.args']) assert.deepEqual(live(type, { block: 1, fn: 'send', args: { tab: 't1' } }), { block: 1, action: { name: 'send', args: { tab: 't1' } } });
  assert.deepEqual([live('denied', { fn: 'x' }), live('call', { id: 'c', fn: 'x' })], [{ action: { name: 'x', args: {} } }, { id: 'c', action: { name: 'x', args: {} } }]);
  const end = (ev) => { const { outcome, refusal } = live('call.end', { fn: 'x', ...ev }); return [outcome, refusal && refusal.code]; };
  assert.deepEqual([end({}), end({ ok: false }), end({ outcome: 'timeout' }), end({ outcome: 'odd', ok: true, code: 'busy' })], [['ok', null], ['failed', null], ['timeout', null], ['ok', 'busy']]);
});
