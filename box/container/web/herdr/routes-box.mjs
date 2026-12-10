// Settings > System > Box (docs/warden-design.md): restart, reset, rebuild or release the box from inside it, through the host's
// warden. Every action is `swarmbox-box <verb>` run as a job (jobs.mjs): the command talks to the warden, and the page follows the job,
// then waits for the box to come back (the gateway's `instance` changes when the Web Studio has restarted with the box).
//
//   GET  /api/box[?fresh=1]   `swarmbox-box status --json` (--cached unless fresh: polling must not wake the host for nothing), plus
//                             the gateway's instance and the running job of the box
//   POST /api/box/restart|reset|release|update|rebuild   a job; rebuild takes {"from": PATH} (optional: swarmbox-box's default, ORIGIN's checkout or
//                             ~/swarmbox) and {"noCache": true}
//   GET  /api/box/update      is a newer release out: the last check (`swarmbox-box check --json --cached`, never the network) and
//                             the prefs; what the Studio's chrome reads at load and every hour, to say so outside Settings
//   POST /api/box/check       ask the registry now (`check --json --force`): the same answer
//   POST /api/box/update-prefs   {"auto": bool} (check by itself every 6 h, the default) and/or {"skip": "X.Y.Z" | null} (that
//                             release is not news any more, on every device; the next one is): the same answer
// The Origin check of every POST is the dispatcher's (http-routes.mjs). The prefs are $XDG_CONFIG_HOME/swarmbox/update-prefs.json;
// the check itself, its cache and the registry are swarmbox-box's (docs/warden-design.md, "Knowing there is a newer release").

import crypto from 'node:crypto';
import path from 'node:path';
import { runCommand, SB_CONFIG_DIR } from './hc-client.mjs';
import { readBody, sendJson } from './http-utils.mjs';
import { runningJob, sendJob, startJob } from './jobs.mjs';
import { readForWrite, readStateJson, writeJsonAtomic } from './state-file.mjs';

export const BOX_BIN = process.env.SWARMBOX_TEST_BOX_BIN || 'swarmbox-box';
export const BOX_JOB = 'box';
const INSTANCE = crypto.randomUUID();
const STATUS_MS = 40000;
const CHECK_MS = 60000;
const VERB_MS = 10 * 60000;
const UPDATE_MS = 40 * 60000;   // a pull of 2 GB on a slow line, then the switch
const REBUILD_MS = 120 * 60000;
const VERBS = new Set(['restart', 'reset', 'release', 'update', 'rebuild']);
const VERSION_RE = /^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$/;
export const UPDATE_PREFS_FILE = path.join(SB_CONFIG_DIR, 'update-prefs.json');

function tail(r) {
  return String(r.stderr || r.stdout || '').trim().split('\n').filter(Boolean).slice(-6).join('\n');
}

// startBoxJob(verb, args): `swarmbox-box ARGS` as the job of the box (the Studio's Settings > System > Box and the mobile API's
// POST /box/restart): it starts at once and answers before the warden acts, so the page or the app sees the drop and comes back.
export function startBoxJob(verb, args = [verb]) {
  return startJob(BOX_JOB, verb, async (progress) => {
    const r = await runCommand(BOX_BIN, args, null, { rebuild: REBUILD_MS, update: UPDATE_MS }[verb] || VERB_MS, progress);
    // 0: done, or the box is going down for the switch; 3 no warden; 4 busy
    const error = r.ok ? null : ({ 3: 'box_no_warden', 4: 'box_busy' }[r.code] || `box_${verb}_failed`);
    // `swarmbox-box: unchanged: …` (its last line): the warden ended without recreating the box, so the page waits for no switch
    const unchanged = r.ok && /^swarmbox-box: unchanged: /m.test(String(r.stderr || ''));
    return { ok: r.ok, error, message: tail(r) || (r.ok ? `${verb}: done` : `swarmbox-box ${verb} failed`), result: { verb, instance: INSTANCE, unchanged } };
  });
}

// The prefs of the update check: { auto, skip }. A damaged file reads as the defaults (and a write refuses it, as state-file.mjs does).
export function readUpdatePrefs() {
  const r = readStateJson(UPDATE_PREFS_FILE, { knownSchema: 1 });
  const d = r.data || {};
  return { auto: d.auto !== false, skip: typeof d.skip === 'string' && VERSION_RE.test(d.skip) ? d.skip : null };
}

function writeUpdatePrefs(change) {
  const d = readForWrite(UPDATE_PREFS_FILE, { knownSchema: 1 });
  writeJsonAtomic(UPDATE_PREFS_FILE, { ...d, schema: 1, ...change });
}

// `swarmbox-box check --json [--cached|--force]`: the check as swarmbox-box reports it, or null when it printed no JSON. Exit 1 with
// JSON is a check that failed: its `error` says why, and it keeps what the last good one found.
async function runCheck(mode) {
  const r = await runCommand(BOX_BIN, ['check', '--json', ...(mode ? [`--${mode}`] : [])], null, CHECK_MS);
  try {
    const data = JSON.parse(r.stdout);
    return data && typeof data === 'object' ? data : null;
  } catch (_) {
    return null;
  }
}

async function updateAnswer(mode) {
  const check = await runCheck(mode);
  return { ...(check || { current: null, latest: null, newer: false, checked: null, error: 'swarmbox-box check failed', notes: [] }), prefs: readUpdatePrefs() };
}

// The gateway asks by itself: a minute after it starts, then every hour, while the prefs say auto; swarmbox-box asks the registry
// only when its last check is 6 hours old (an hour after a failure). Started by the real gateway only (server.mjs): a test's gateway
// never reaches the network.
export function startUpdateChecks({ firstMs = 60000, everyMs = 3600000 } = {}) {
  const tick = () => { if (readUpdatePrefs().auto) runCheck('').catch(() => {}); };
  const first = setTimeout(tick, firstMs);
  const every = setInterval(tick, everyMs);
  first.unref();
  every.unref();
  return () => { clearTimeout(first); clearInterval(every); };
}

export async function handleBoxRoutes(req, res, url, pathname) {
  if (pathname === '/api/box/update' && req.method === 'GET') {
    sendJson(res, 200, await updateAnswer('cached'));
    return true;
  }
  if (pathname === '/api/box/check' && req.method === 'POST') {
    sendJson(res, 200, await updateAnswer('force'));
    return true;
  }
  if (pathname === '/api/box/update-prefs' && req.method === 'POST') {
    const body = await readBody(req);
    const change = {};
    if ('auto' in body) {
      if (typeof body.auto !== 'boolean') { sendJson(res, 400, { error: 'bad_update_prefs', message: 'auto is true or false' }); return true; }
      change.auto = body.auto;
    }
    if ('skip' in body) {
      if (body.skip !== null && !(typeof body.skip === 'string' && VERSION_RE.test(body.skip))) {
        sendJson(res, 400, { error: 'bad_update_prefs', message: 'skip is a version (X.Y.Z) or null' });
        return true;
      }
      change.skip = body.skip;
    }
    if (!Object.keys(change).length) { sendJson(res, 400, { error: 'bad_update_prefs', message: 'give auto or skip' }); return true; }
    writeUpdatePrefs(change);
    sendJson(res, 200, await updateAnswer('cached'));
    return true;
  }
  if (pathname === '/api/box' && req.method === 'GET') {
    const fresh = url.searchParams.get('fresh') === '1';
    const r = await runCommand(BOX_BIN, ['status', '--json', ...(fresh ? [] : ['--cached'])], null, STATUS_MS);
    let data = null;
    try { data = JSON.parse(r.stdout); } catch (_) { data = null; }
    if (!data) {
      sendJson(res, 502, { error: 'box_status_failed', message: tail(r) || 'swarmbox-box status failed', instance: INSTANCE });
      return true;
    }
    sendJson(res, 200, { ...data, instance: INSTANCE, job: runningJob(BOX_JOB), updatePrefs: readUpdatePrefs() });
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
