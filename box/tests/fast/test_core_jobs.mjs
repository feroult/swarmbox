// The long works of the box (container/core/jobs.mjs) over its API: one at a time in each lane, what they say, stopping them, and what a fall of the
// core leaves of them.
import test from 'node:test';
import { assert, ask, fakeTabs, fs, path, programs, serve, tempDir, until } from '../support/core/kit.mjs';
import { spawn } from 'node:child_process';
import { KEEP, Jobs, bornAt, reader } from '../../container/core/jobs.mjs';

const SLOW = `echo $$ > "$0.pid"; echo "swarmbox-disk: half way" >&2; trap 'echo "swarmbox-disk: cut" >&2; exit 1' TERM; while [ ! -f "$0.go" ]; do sleep 0.02; done; echo "swarmbox-disk: freed 2 GB" >&2`;
const world = (t, bodies) => { const dir = tempDir(t); return { dir, p: programs(dir, { 'swarmbox-disk': SLOW, ...bodies }) }; };
const box = (t, { dir, p }, more) => serve(t, dir, { env: p.env, tabs: fakeTabs(), ...more });
const alive = (pid) => { try { process.kill(pid, 0); return !/\)\s+Z\s/.test(fs.readFileSync(`/proc/${pid}/stat`, 'utf8')); } catch (_) { return false; } };

test('a job tells what it does while it runs, and what it did', async (t) => {
  const w = world(t);
  const { api } = await box(t, w);
  const events = await api.listen();
  events.events();
  const { job } = await api.does('storage', 'clean', 'caches');
  assert.deepEqual([job.kind, job.target, job.state, job.stoppable, job.by.client], ['storage.clean', 'caches', 'running', false, 'cli']);
  await until(async () => (await api.get(`/v1/jobs/${job.id}`)).progress === 'swarmbox-disk: half way');
  assert.deepEqual((await api.get('/v1/jobs')).jobs.map((j) => j.id), [job.id]);
  fs.writeFileSync(`${w.p.file('swarmbox-disk')}.go`, '');
  const end = await until(async () => { const j = await api.get(`/v1/jobs/${job.id}`); return j.state !== 'running' && j; });
  assert.deepEqual([end.state, end.message, end.problem], ['done', 'freed 2 GB', null]);
  await until(() => events.told.some((e) => e.type === 'job.ended'));
  assert.deepEqual(events.told.filter((e) => e.type.startsWith('job.')).map((e) => [e.type, e.data, e.request_id]), [
    ['job.started', { job: job.id, kind: 'storage.clean', target: 'caches' }, job.request_id],
    ['job.ended', { job: job.id, kind: 'storage.clean', target: 'caches', outcome: 'done' }, job.request_id]]);
  events.close();
});

test('two that write to the same place do not run together, and the refusal says which one runs', async (t) => {
  const w = world(t);
  const { api } = await box(t, w);
  const { job } = await api.does('storage', 'clean', 'caches');
  const no = await api.refuses('storage', 'clean', 'nix');
  assert.deepEqual([no.code, no.fields, no.retryable], ['job_busy', { job: job.id }, true]);
  fs.writeFileSync(`${w.p.file('swarmbox-disk')}.go`, '');
  await until(async () => (await api.get(`/v1/jobs/${job.id}`)).state === 'done');
  assert.equal((await api.work('storage', 'clean', 'nix')).state, 'done');
});

test('the same request asked again gives the same job, and runs nothing twice', async (t) => {
  const w = world(t);
  fs.writeFileSync(`${w.p.file('swarmbox-disk')}.go`, '');
  const { api } = await box(t, w);
  const body = ask({ action: 'clean', target: 'nix', args: {} });
  const [a, b] = [await api.post('/v1/storage/actions', body), await api.post('/v1/storage/actions', body)];
  assert.deepEqual([a.job.id, b.repeated], [b.job.id, true]);
  await until(async () => (await api.get(`/v1/jobs/${a.job.id}`)).state === 'done');
  assert.deepEqual(w.p.calls('swarmbox-disk'), ['clean nix']);
});

test('a job that may be stopped ends as stopped; another refuses; one that is over stays as it is', async (t) => {
  const w = world(t, { 'swarmbox-models': `case "$1" in status) echo '{"model": "a", "models": [{"name": "a"}]}';; tune) echo 'swarmbox-models: @tune {"phase": "measure"}' >&2; exec "$(dirname "$0")/swarmbox-disk";; esac` });
  fs.writeFileSync(w.p.file('swarmbox-addon'), `#!/bin/sh\necho "${w.p.file('swarmbox-models')}"\n`, { mode: 0o755 });
  const { api } = await box(t, w);
  const { job } = await api.does('models', 'tune', 'a');
  assert.equal(job.stoppable, true);
  await until(async () => (await api.get(`/v1/jobs/${job.id}`)).detail?.phase === 'measure');
  await api.post(`/v1/jobs/${job.id}/actions`, ask({ action: 'stop' }));
  const end = await until(async () => { const j = await api.get(`/v1/jobs/${job.id}`); return j.state !== 'running' && j; });
  assert.deepEqual([end.state, end.problem, end.stoppable], ['stopped', null, false]);
  assert.equal((await api.post(`/v1/jobs/${job.id}/actions`, ask({ action: 'stop' }))).job.state, 'stopped');
  const disk = (await api.does('storage', 'clean', 'caches')).job;
  assert.equal((await api.bad('POST', `/v1/jobs/${disk.id}/actions`, ask({ action: 'stop' }))).code, 'unsupported');
  assert.equal((await api.bad('GET', '/v1/jobs/job_01KDM4T9Q3')).code, 'not_found');
});

test('when the core falls, what ran is stopped and told as interrupted', async (t) => {
  const w = world(t);
  const one = await box(t, w);
  const { job } = await one.api.does('storage', 'clean', 'caches');
  const pid = Number(await until(() => { try { return fs.readFileSync(`${w.p.file('swarmbox-disk')}.pid`, 'utf8').trim(); } catch (_) { return ''; } }));
  await until(() => /"pid":\d/.test(fs.readFileSync(path.join(w.dir, 'state', 'swarmbox', 'core', 'jobs.json'), 'utf8')));
  one.kill();
  const two = await box(t, w);
  const end = await two.api.get(`/v1/jobs/${job.id}`);
  assert.deepEqual([end.state, end.problem.code], ['failed', 'interrupted']);
  await until(() => !alive(pid));
  assert.ok((await two.api.get('/v1/events?after=' + (await two.api.get('/v1')).journal.oldest)).events.some((e) => e.type === 'job.ended' && e.data.outcome === 'failed'));
});

test('a core that is asked to end leaves no program behind, but the one that restarts the box', async (t) => {
  const w = world(t, { 'swarmbox-box': 'echo $$ > "$0.pid"; while [ -d "${0%/*}" ]; do sleep 0.02; done' });
  const one = await box(t, w);
  const { job } = await one.api.does('storage', 'clean', 'caches');
  await one.api.does('box', 'restart');
  const pidOf = (name) => until(() => { try { return Number(fs.readFileSync(`${w.p.file(name)}.pid`, 'utf8')); } catch (_) { return 0; } }, `the pid of ${name}`);
  const [disk, down] = [await pidOf('swarmbox-disk'), await pidOf('swarmbox-box')];
  one.stop();
  await until(() => !alive(disk));
  assert.ok(alive(down));
  process.kill(down, 'SIGKILL');
  assert.equal((await (await box(t, w)).api.get(`/v1/jobs/${job.id}`)).problem.code, 'interrupted');
});

test('what restarts the box is done when the box is back, and interrupted when only the core fell', async (t) => {
  for (const [run, state] of [['another', 'done'], [null, 'failed']]) {
    const w = world(t, { 'swarmbox-box': 'while :; do sleep 0.02; done' });
    const one = await box(t, w);
    const { job } = await one.api.does('box', 'restart');
    const file = path.join(w.dir, 'state', 'swarmbox', 'core', 'jobs.json');
    await until(() => /"pid":\d/.test(fs.readFileSync(file, 'utf8')) && w.p.calls('swarmbox-box').length);
    one.kill();
    const kept = JSON.parse(fs.readFileSync(file, 'utf8'));
    try { process.kill(kept.jobs[0].pid, 'SIGKILL'); } catch (_) {}
    if (run) fs.writeFileSync(file, JSON.stringify({ ...kept, run }));
    assert.equal((await (await box(t, w)).api.get(`/v1/jobs/${job.id}`)).state, state);
  }
});

test('the lines of a program: the last whole one, without colours, and its details apart', () => {
  const lines = [];
  const details = [];
  const take = reader({ line: (l) => lines.push(l), detail: (o) => details.push(o) });
  take('one\ntwo');
  take(' and a half\r\x1b[32m40%\x1b[0m\r');
  take('x: @tune {"n": 1}\n@tune {broken}\n\n');
  take('y'.repeat(500) + '\n');
  take('done\nal');
  take('most\n');
  assert.deepEqual(lines, ['one', '40%', 'y'.repeat(400), 'done', 'almost']);
  assert.deepEqual(details, [{ n: 1 }]);
});

test('after a fall only the program of the job is stopped, not another one that has its number now', async (t) => {
  const dir = tempDir(t);
  const p = spawn('sleep', ['60']);
  t.after(() => p.kill('SIGKILL'));
  const born = await until(() => bornAt(p.pid));
  const view = (id) => ({ id, kind: 'k', target: '', state: 'running', started_at: '2026-01-01T00:00:00.000Z', ended_at: null });
  const after = (its) => {
    fs.writeFileSync(path.join(dir, 'jobs.json'), JSON.stringify({ run: 'a', jobs: [{ view: view('j'), lane: 'l', pid: p.pid, born: its }] }));
    const jobs = new Jobs({ dir, told() {}, boxRun: 'a' });
    jobs.start();
    return jobs.get('j').problem.code;
  };
  assert.deepEqual([after('1'), after(null), alive(p.pid), p.killed], ['interrupted', 'interrupted', true, false]);
  await new Promise((ok) => { setImmediate(ok); });
  assert.equal(p.signalCode, null);
  after(born);
  await until(() => p.signalCode === 'SIGTERM');
});

test('the list has what runs first, then the newest; of those that ended only the last ones are kept', async (t) => {
  const clock = { now: 1e12 };
  const jobs = new Jobs({ dir: tempDir(t), told() {}, now: () => (clock.now += 1000) });
  const begin = (id, work) => jobs.begin({ id, lane: id, kind: 'k', request: { id: 'r', author: null }, work });
  let end;
  begin('runs', () => new Promise((ok) => { end = ok; }));
  for (let i = 0; i < KEEP + 2; i += 1) { begin(`j${i}`, async () => ({ message: 'ok' })); await jobs.byId.get(`j${i}`).over; }
  const ids = jobs.list().map((j) => j.id);
  assert.deepEqual([ids.length, ids.slice(0, 3), ids.at(-1)], [KEEP + 1, ['runs', `j${KEEP + 1}`, `j${KEEP}`], 'j2']);
  end({});
  await jobs.byId.get('runs').over;
  assert.equal(jobs.list().at(-1).id, 'runs', 'it began first and ended last');
});
