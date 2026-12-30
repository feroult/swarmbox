// The long works of the box (contracts/box-v1, "Jobs"), as a page follows them: installing an addon, building a stack. A job runs on in the box whatever
// the page does. followJob reads it until it ends and hands each read to onUpdate; it pauses while the tab is hidden and reads again as soon as it
// shows, and a read that fails (the network, a tunnel that blinks) is tried again.

import { api } from './box-api.js';
import { t } from './i18n.js';

export { startJob } from './box-api.js';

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

/** What a job does: 'addons.install' is ['addons', 'install']. */
export const kindOf = (job) => String((job && job.kind) || '').split('.');
/** Why it failed, as errorText takes it. */
export const problemOf = (job) => ({ error: (job.problem && job.problem.code) || '', message: (job.problem && job.problem.message) || job.message || '' });
/** The last line it said, without the name of the program that said it. */
export const lineOf = (job) => String((job && job.progress) || '').replace(/^swarmbox-[a-z]+: /, '');

export const readJob = (id, options) => api('GET', `/box/v1/jobs/${encodeURIComponent(id)}`, undefined, options);

const lost = (job, code, message) => ({ ...job, state: 'failed', problem: { code, message } });

/** The job as it ended: done, failed or stopped. */
export async function followJob(job, onUpdate = () => {}) {
  let last = job;
  let misses = 0;
  while (last.state === 'running') {
    await sleep(POLL_MS);
    await whenVisible();
    try {
      const now = await readJob(job.id, { background: true }); // a timer's read (background.js): a host's 503 is a miss too
      misses = 0;
      const changed = now.state !== last.state || now.progress !== last.progress || JSON.stringify(now.detail) !== JSON.stringify(last.detail);
      last = now;
      if (changed) onUpdate(last);
    } catch (err) {
      if (err.status === 404) return lost(last, 'job_lost', err.message);
      misses += 1;
      if (misses >= MAX_MISSES) return lost(last, 'network', t('settings.network_error'));
    }
  }
  return last;
}

/** Asks the box to stop a job that can be (a tuning). */
export const stopJob = (id) => api('POST', `/box/v1/jobs/${encodeURIComponent(id)}/actions`, { action: 'stop' }, { lane: `job ${id}` });

/** What still runs in the box: Settings opened again, or the page loaded again during an install. */
export async function runningJobs() {
  try { return (await api('GET', '/box/v1/jobs')).jobs.filter((j) => j.state === 'running'); } catch (_) { return []; }
}
