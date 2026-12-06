// Long actions of Settings (an addon install, a stack setup or build) as jobs. The POST that starts one answers at once (202, the job);
// the command runs on, apart from any HTTP request, and the page reads GET /api/jobs/<id> every few seconds until it ends. A request
// that waits minutes for its answer is cut on the way (the voice front ends a silent request after 120 s, a Cloudflare tunnel after
// 100 s) and the page only saw "Failed to fetch", while the install went on.
//
// A job: { id, key, action, target (what it acts on, such as a project's path; '' for the box), state: running | ok | failed, progress (the last complete line the command wrote to stderr), detail (the
// last `@KIND {json}` line it wrote, parsed: the state of `swarmbox-models tune` for its table), cancellable, message,
// error (a code of errors.js when it failed), result (what the route adds when it ends), started, ended (epoch ms) }. One job per key
// runs at a time (startJob gives the running one back instead). Jobs live in this process only: finished ones are kept KEEP_MS (at
// most MAX_DONE), so a page that comes back still sees how its job ended; after a restart of the Web Studio the page gets a 404.

import crypto from 'node:crypto';

const KEEP_MS = 30 * 60000;
const MAX_DONE = 40;
const PROGRESS_MAX = 240;
// the end of what the command wrote (its stderr, colour codes dropped), for the mobile API's job log_tail (jobLogTail)
const LOG_TAIL_MAX = 8192;
// eslint-disable-next-line no-control-regex
const ANSI_RE = /\x1b\[[0-9;?]*[ -/]*[@-~]|\x1b\][^\x07]*\x07/g;

const jobs = new Map();

// progressTracker(): a function that takes the stderr of a command piece by piece and gives its last complete line ('' while there
// is none): lines end with \n, or with \r for a progress bar redrawn in place; colour codes are dropped.
// A line `PROGRAM: @KIND {json}` is not a progress line: it goes to onDetail(parsed) instead.
const DETAIL_RE = /^(?:[\w.-]+: )?@[a-z]+ (\{.*\})$/;

export function progressTracker(onDetail = null) {
  let pending = '';
  let last = '';
  return (chunk) => {
    pending += String(chunk);
    const cut = Math.max(pending.lastIndexOf('\n'), pending.lastIndexOf('\r'));
    if (cut >= 0) {
      const lines = [];
      for (const l of pending.slice(0, cut).replace(ANSI_RE, '').split(/[\r\n]+/).map((x) => x.trim()).filter(Boolean)) {
        const m = l.match(DETAIL_RE);
        if (!m) { lines.push(l); continue; }
        try { if (onDetail) onDetail(JSON.parse(m[1])); } catch (_) { /* a broken detail line is dropped */ }
      }
      if (lines.length) last = lines[lines.length - 1].slice(0, PROGRESS_MAX);
      pending = pending.slice(cut + 1);
    }
    if (pending.length > 65536) pending = pending.slice(-65536);
    return last;
  };
}

function view(j) {
  const { id, key, action, target, state, progress, detail, message, error, result, started, ended } = j;
  return { id, key, action, target, state, progress, detail, cancellable: Boolean(j.controller) && state === 'running', message, error, result, started, ended };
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

// startJob(key, action, run, target, { cancellable }): run(progress, signal) is an async function; progress(chunk) takes the command's
// stderr as it comes; signal (an AbortSignal, when cancellable) aborts when cancelJob is called: run stops its command. It resolves
// to { ok, message, error, result }; a throw ends the job as failed. Gives { job, started }: started is false when a job of the key
// runs already (that job is given back and run is not called).
export function startJob(key, action, run, target = '', { cancellable = false } = {}) {
  const busy = runningJob(key);
  if (busy) return { job: busy, started: false };
  prune();
  const j = {
    id: crypto.randomUUID(), key, action, target, state: 'running', progress: '', log: '', detail: null, message: '', error: null, result: null, started: Date.now(), ended: null,
    controller: cancellable ? new AbortController() : null,
  };
  jobs.set(j.id, j);
  const track = progressTracker((d) => { j.detail = d; });
  const progress = (chunk) => {
    j.log = (j.log + String(chunk).replace(ANSI_RE, '')).slice(-LOG_TAIL_MAX);
    const line = track(chunk);
    if (line) j.progress = line;
  };
  Promise.resolve()
    .then(() => run(progress, j.controller ? j.controller.signal : undefined))
    .then((out) => {
      const cancelled = Boolean(j.controller && j.controller.signal.aborted);
      j.state = out && out.ok && !cancelled ? 'ok' : 'failed';
      j.message = String((out && out.message) || '');
      j.error = cancelled ? 'job_cancelled' : (out && out.error) || (j.state === 'failed' ? 'job_failed' : null);
      j.result = (out && out.result) ?? null;
    }, (e) => {
      j.state = 'failed';
      j.error = 'job_failed';
      j.message = String((e && e.message) || e);
    })
    .finally(() => { j.ended = Date.now(); });
  return { job: view(j), started: true };
}

// cancelJob(id): asks a cancellable running job to stop; gives the job, or null when there is none to cancel
export function cancelJob(id) {
  const j = jobs.get(String(id));
  if (!j || j.state !== 'running' || !j.controller) return null;
  j.controller.abort();
  return view(j);
}

// jobLogTail(id): the last LOG_TAIL_MAX characters the job's command wrote ('' for none or no such job)
export function jobLogTail(id) {
  const j = jobs.get(String(id));
  return j ? j.log : '';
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
