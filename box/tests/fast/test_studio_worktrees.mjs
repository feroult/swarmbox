// How the pages of the Studio draw the last job of a repository (container/studio/app/repo-job.js).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { jobOf, shownCheckJob, shownPushJob } from '../../container/studio/app/repo-job.js';

const job = (kind, state, more = {}) => ({ job: { id: 'job_1', kind: `repositories.${kind}`, state, ran_ms: 5000, detail: { head: 'abc1234', output: 'said' }, problem: null, result: null, ...more } });

test('a push is shown while it says something of the branch as it is', () => {
  const refused = (rs) => shownPushJob({ ...job('push', 'failed', { problem: { code: 'push_failed', message: 'refused' } }), ...rs })?.state || null;
  assert.equal(refused({ head: 'abc1234def', upstream: 'origin/main', ahead_origin: 1 }), 'push_failed');
  assert.equal(refused({ head: 'abc1234def', upstream: 'origin/main', ahead_origin: 0 }), null); // a push from a terminal landed
  assert.equal(refused({ head: 'abc1234def', upstream: '', ahead_origin: 0 }), 'push_failed');
  assert.equal(refused({ head: 'def5678', upstream: 'origin/main', ahead_origin: 2 }), null);
  const done = job('push', 'done', { result: { commits: 2, head: 'abc1234', up_to_date: false }, detail: { hook: 'pre-push', hook_ms: 3000, checked: true } });
  assert.deepEqual([shownPushJob({ ...done, head: 'abc1234' }).commits, shownPushJob({ ...done, head: 'abc1234' }).verified, shownPushJob({ ...done, head: 'abc1234', ahead_origin: 1 })], [2, true, null]);
  assert.equal(shownPushJob(job('push', 'running')).elapsed_ms, 5000);
});

test('a check says how it ended, also when only the push after it failed, until the branch moves', () => {
  const state = (s, more, head = 'abc1234') => shownCheckJob({ ...job('verify', s, more), head })?.state || null;
  assert.deepEqual([state('running'), state('done', { result: { pushed: false } }), state('done', { result: { pushed: true } })], ['running', 'passed', 'pushed']);
  assert.equal(state('failed', { problem: { code: 'checks_failed', message: '' } }), 'failed');
  const kept = job('verify', 'failed', { problem: { code: 'push_failed', message: 'no way' } });
  assert.deepEqual([jobOf(kept).state, jobOf(kept).error], ['passed', 'no way']);
  assert.equal(state('done', { result: { pushed: false } }, 'def5678'), null);
  assert.deepEqual([jobOf(job('commit', 'done')), jobOf({ job: null }), jobOf(null), shownPushJob(job('verify', 'running')), shownCheckJob(job('push', 'running'))], [null, null, null, null, null]);
});
