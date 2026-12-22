// The long actions of Settings as jobs of the Web Studio (server: jobs.mjs). The POST that starts one answers at once with the job
// (202), or with the one of the same kind that runs already (409 job_busy); followJob reads GET /api/jobs/<id> until it ends, and
// hands each read to onUpdate (its `progress` is the last line the command wrote). It pauses while the tab is hidden and reads again
// as soon as it shows. A read that fails (the network, a tunnel that blinks) is tried again: the job runs on in the box whatever the
// page does.

import { boxFetch } from './box-call.js';
import { t } from './i18n.js';
import { backgroundFetch } from './background.js';

const POLL_MS = 1500;
const MAX_MISSES = 80;   // about two minutes without an answer

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
// resolves at once when the page shows, else on the visibilitychange that shows it again: a hidden tab does not poll
const whenVisible = () => new Promise((resolve) => {
  if (typeof document === 'undefined' || document.visibilityState !== 'hidden') { resolve(); return; }
  const onChange = () => {
    if (document.visibilityState === 'hidden') return;
    document.removeEventListener('visibilitychange', onChange);
    resolve();
  };
  document.addEventListener('visibilitychange', onChange);
});

// startJob(url, body): { job } when it runs (started now, or busy: one ran already), else { error: the answer's JSON, status }
export async function startJob(url, body = {}) {
  const r = await boxFetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  const data = await r.json().catch(() => ({}));
  if ((r.status === 202 || r.status === 409) && data.job) return { job: data.job, busy: r.status === 409 };
  return { error: data, status: r.status };
}

// followJob(job, onUpdate): the job as it ended ({ state: 'ok' | 'failed', ... })
export async function followJob(job, onUpdate = () => {}) {
  let last = job;
  let misses = 0;
  while (last.state === 'running') {
    await sleep(POLL_MS);
    await whenVisible();
    try {
      // a timer's read: a background request (background.js); a failure (a host's 503 too) is a miss, tried again
      const r = await backgroundFetch(`/api/jobs/${encodeURIComponent(job.id)}`, { cache: 'no-store' });
      const data = await r.json().catch(() => ({}));
      if (r.status === 404) return { ...last, state: 'failed', error: 'job_lost', message: data.message || '' };
      if (!r.ok) throw new Error(`HTTP ${r.status}`);
      misses = 0;
      // a change is a new state, phase or progress (a tune's progress is its `detail`): not merely a detail that exists
      const changed = data.state !== last.state || data.phase !== last.phase || data.progress !== last.progress
        || JSON.stringify(data.detail ?? null) !== JSON.stringify(last.detail ?? null);
      last = data;
      if (changed) onUpdate(last);
    } catch (_) {
      misses += 1;
      if (misses >= MAX_MISSES) return { ...last, state: 'failed', error: '', message: t('settings.network_error') };
    }
  }
  return last;
}

// cancelJob(id): asks the box to stop a job that can be (a tuning); the job as it is then, or throws with a sentence
export async function cancelJob(id) {
  const r = await boxFetch(`/api/jobs/${encodeURIComponent(id)}/cancel`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' });
  const data = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(data.message || `HTTP ${r.status}`);
  return data;
}

// runningJobs(): the jobs that still run in the box (Settings opened again, or the page reloaded during an install)
export async function runningJobs() {
  try {
    const r = await boxFetch('/api/jobs', { cache: 'no-store' });
    const data = await r.json();
    return Array.isArray(data.jobs) ? data.jobs.filter((j) => j.state === 'running') : [];
  } catch (_) {
    return [];
  }
}
