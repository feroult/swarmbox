// Settings > System > Box (docs/warden-design.md): restart, reset, rebuild or release the box from inside it, through the host's
// warden. Every action is `swarmbox-box <verb>` run as a job (jobs.mjs): the command talks to the warden, and the page follows the job,
// then waits for the box to come back (the gateway's `instance` changes when the Web Studio has restarted with the box).
//
//   GET  /api/box[?fresh=1]   `swarmbox-box status --json` (--cached unless fresh: polling must not wake the host for nothing), plus
//                             the gateway's instance and the running job of the box
//   POST /api/box/restart|reset|release|rebuild   a job; rebuild takes {"from": PATH} (optional: swarmbox-box's default, ORIGIN's checkout or ~/swarmbox) and
//                             {"noCache": true}
// The Origin check of every POST is the dispatcher's (http-routes.mjs).

import crypto from 'node:crypto';
import { runCommand } from './hc-client.mjs';
import { readBody, sendJson } from './http-utils.mjs';
import { runningJob, sendJob, startJob } from './jobs.mjs';

export const BOX_BIN = process.env.SWARMBOX_TEST_BOX_BIN || 'swarmbox-box';
export const BOX_JOB = 'box';
const INSTANCE = crypto.randomUUID();
const STATUS_MS = 40000;
const VERB_MS = 10 * 60000;
const REBUILD_MS = 120 * 60000;
const VERBS = new Set(['restart', 'reset', 'release', 'rebuild']);

function tail(r) {
  return String(r.stderr || r.stdout || '').trim().split('\n').filter(Boolean).slice(-6).join('\n');
}

// startBoxJob(verb, args): `swarmbox-box ARGS` as the job of the box (the Studio's Settings > System > Box and the mobile API's
// POST /box/restart): it starts at once and answers before the warden acts, so the page or the app sees the drop and comes back.
export function startBoxJob(verb, args = [verb]) {
  return startJob(BOX_JOB, verb, async (progress) => {
    const r = await runCommand(BOX_BIN, args, null, verb === 'rebuild' ? REBUILD_MS : VERB_MS, progress);
    // 0: done, or the box is going down for the switch; 3 no warden; 4 busy
    const error = r.ok ? null : ({ 3: 'box_no_warden', 4: 'box_busy' }[r.code] || `box_${verb}_failed`);
    return { ok: r.ok, error, message: tail(r) || (r.ok ? `${verb}: done` : `swarmbox-box ${verb} failed`), result: { verb, instance: INSTANCE } };
  });
}

export async function handleBoxRoutes(req, res, url, pathname) {
  if (pathname === '/api/box' && req.method === 'GET') {
    const fresh = url.searchParams.get('fresh') === '1';
    const r = await runCommand(BOX_BIN, ['status', '--json', ...(fresh ? [] : ['--cached'])], null, STATUS_MS);
    let data = null;
    try { data = JSON.parse(r.stdout); } catch (_) { data = null; }
    if (!data) {
      sendJson(res, 502, { error: 'box_status_failed', message: tail(r) || 'swarmbox-box status failed', instance: INSTANCE });
      return true;
    }
    sendJson(res, 200, { ...data, instance: INSTANCE, job: runningJob(BOX_JOB) });
    return true;
  }
  const m = pathname.match(/^\/api\/box\/([a-z]+)$/);
  if (m && req.method === 'POST') {
    const verb = m[1];
    if (!VERBS.has(verb)) {
      sendJson(res, 404, { error: 'unknown_box_action', message: `no box action ${verb}` });
      return true;
    }
    const body = await readBody(req);
    const args = [verb];
    if (verb === 'rebuild') {
      const from = typeof body.from === 'string' ? body.from.trim() : '';
      if (from && (from.length > 1024 || /[\0\r\n]/.test(from) || from.startsWith('-'))) {
        sendJson(res, 400, { error: 'bad_box_path', message: 'give the path of a SwarmBox checkout in the box' });
        return true;
      }
      if (from) args.push('--from', from);
      if (body.noCache === true) args.push('--no-cache');
    }
    sendJob(res, sendJson, startBoxJob(verb, args));
    return true;
  }
  return false;
}
