// Long actions of Settings (an addon install, a stack setup or build) as jobs. The POST that starts one answers at once (202, the job);
// the command runs on, apart from any HTTP request, and the page reads GET /api/jobs/<id> every few seconds until it ends. A request
// that waits minutes for its answer is cut on the way (the voice front ends a silent request after 120 s, a Cloudflare tunnel after
// 100 s) and the page only saw "Failed to fetch", while the install went on.
//
// A job: { id, key, action, target (what it acts on, such as a project's path; '' for the box), state: running | ok | failed, progress (the last complete line the command wrote to stderr), message,
// error (a code of errors.js when it failed), result (what the route adds when it ends), started, ended (epoch ms) }. One job per key
// runs at a time (startJob gives the running one back instead). Jobs live in this process only: finished ones are kept KEEP_MS (at
// most MAX_DONE), so a page that comes back still sees how its job ended; after a restart of the Web Studio the page gets a 404.

import crypto from 'node:crypto';

const KEEP_MS = 30 * 60000;
const MAX_DONE = 40;
const PROGRESS_MAX = 240;
// eslint-disable-next-line no-control-regex
const ANSI_RE = /\x1b\[[0-9;?]*[ -/]*[@-~]|\x1b\][^\x07]*\x07/g;

const jobs = new Map();

// progressTracker(): a function that takes the stderr of a command piece by piece and gives its last complete line ('' while there
// is none): lines end with \n, or with \r for a progress bar redrawn in place; colour codes are dropped.
export function progressTracker() {
  let pending = '';
  let last = '';
  return (chunk) => {
    pending += String(chunk);
    const cut = Math.max(pending.lastIndexOf('\n'), pending.lastIndexOf('\r'));
    if (cut >= 0) {
      const lines = pending.slice(0, cut).replace(ANSI_RE, '').split(/[\r\n]+/).map((l) => l.trim()).filter(Boolean);
      if (lines.length) last = lines[lines.length - 1].slice(0, PROGRESS_MAX);
      pending = pending.slice(cut + 1);
    }
    if (pending.length > 8192) pending = pending.slice(-8192);
    return last;
  };
}

function view(j) {
  const { id, key, action, target, state, progress, message, error, result, started, ended } = j;
  return { id, key, action, target, state, progress, message, error, result, started, ended };
}

function prune(now = Date.now()) {
  const done = [...jobs.values()].filter((j) => j.state !== 'running').sort((a, b) => a.ended - b.ended);
  for (const [i, j] of done.entries()) {
    if (now - j.ended > KEEP_MS || done.length - i > MAX_DONE) jobs.delete(j.id);
  }
}

export function runningJob(key) {
  for (const j of jobs.values()) if (j.key === key && j.state === 'running') return view(j);
  return null;
}

// startJob(key, action, run, target): run(progress) is an async function; progress(chunk) takes the command's stderr as it comes. It resolves
// to { ok, message, error, result }; a throw ends the job as failed. Gives { job, started }: started is false when a job of the key
// runs already (that job is given back and run is not called).
export function startJob(key, action, run, target = '') {
  const busy = runningJob(key);
  if (busy) return { job: busy, started: false };
  prune();
  const j = {
    id: crypto.randomUUID(), key, action, target, state: 'running', progress: '', message: '', error: null, result: null, started: Date.now(), ended: null,
  };
  jobs.set(j.id, j);
  const track = progressTracker();
  const progress = (chunk) => { const line = track(chunk); if (line) j.progress = line; };
  Promise.resolve()
    .then(() => run(progress))
    .then((out) => {
      j.state = out && out.ok ? 'ok' : 'failed';
      j.message = String((out && out.message) || '');
      j.error = (out && out.error) || (j.state === 'failed' ? 'job_failed' : null);
      j.result = (out && out.result) ?? null;
    }, (e) => {
      j.state = 'failed';
      j.error = 'job_failed';
      j.message = String((e && e.message) || e);
    })
    .finally(() => { j.ended = Date.now(); });
  return { job: view(j), started: true };
}

export function getJob(id) {
  const j = jobs.get(String(id));
  return j ? view(j) : null;
}

// listJobs(): the jobs this process knows, the running ones first (a page that opens Settings again picks up what still runs)
export function listJobs() {
  prune();
  return [...jobs.values()].sort((a, b) => (b.state === 'running') - (a.state === 'running') || b.started - a.started).map(view);
}

// sendJob(res, sendJson, { job, started }): 202 with the job it started, or 409 job_busy with the one that runs already
export function sendJob(res, sendJson, { job, started }) {
  if (started) sendJson(res, 202, { ok: true, job });
  else sendJson(res, 409, { error: 'job_busy', message: `${job.action} is running already`, job });
}
