// The sysop's activity on the mobile API (contracts/m-v1 1.14, capability sysop.activity; 04-contracts §4.11): what it did by itself
// (GET /sysop/events), its schedules and triggers (GET /sysop/automations, POST /sysop/automations/{id}: pause, resume, cancel, and
// restore within 10 minutes of a cancel, 1.17) and
// the notes it keeps (GET /sysop/notes, DELETE /sysop/notes/{name}). The same files and commands as the Studio's Events tab
// (sysop-store.mjs readSystemEvents, readAutomations, readNotes; routes-system.mjs runSysopAutomation, runSysopNoteRemove), reshaped
// for a phone. Reads need the scope read; writes are signed with the scope goal and audited first. Cancelling an automation and
// deleting a note are permanent: without `confirm: true` they are refused (400 confirm_required), so no client can skip the
// person's confirm. Only mobile-commands.mjs calls this, after routes-mobile.mjs's gates.
import { AuthError } from './mobile-auth.mjs';
import { isoTime } from './mobile-dto.mjs';
import {
  AUTOMATION_ID_RE,
  NOTE_NAME_RE,
  runSysopAutomation,
  runSysopNoteRemove,
} from './routes-system.mjs';
import { SYSOP_STATE_DIR, readAutomations, readNotes, readSystemEvents } from './sysop-store.mjs';

const EVENT_KINDS = new Set(['autoname', 'autocontext', 'notify', 'automation']);
const EVENTS_MAX = 200;
const AUTOMATIONS_MAX = 50;
const NOTES_MAX = 100;
const AGENT_ID = /^t[0-9a-z]+$/;
const LEVELS = { info: 'ok', ok: 'ok', warn: 'warn', urgent: 'urgent' };

const cut = (v, max) => (typeof v === 'string' && v.trim() ? [...v].slice(0, max).join('') : null);
const when = (ms) => (Number.isFinite(ms) && ms > 0 ? isoTime(Math.round(ms)) : null);
const agentOf = (tab) => (typeof tab === 'string' && AGENT_ID.test(tab) ? tab : null);

/** The repository of each agent the box shows now (its terminal's repo), for the events that name only a tab (a rename). */
function agentRepos(ctx) {
  const out = new Map();
  try {
    for (const t of ctx.hub.buildSnapshot().terminals || []) {
      const name = t && t.repo && typeof t.repo.name === 'string' ? t.repo.name : '';
      if (t && typeof t.address === 'string' && name) out.set(t.address, name);
    }
  } catch (_) {}
  return out;
}

/** A row of readSystemEvents as the contract's sysop_event (sysop-event-list.schema.json); null for one it cannot carry. */
export function mobileSysopEvent(row, repos = new Map()) {
  if (!(row.ts > 0)) return null;
  const kind = EVENT_KINDS.has(row.kind) ? row.kind : 'other';
  const agentId = agentOf(row.tab);
  // the text says what changed in words the app does not translate: the new name, the sysop's message, the automation
  let text = row.text;
  if (kind === 'autoname') text = row.old_title && row.new_title ? `${row.old_title} → ${row.new_title}` : row.new_title || row.text;
  return {
    id: [...row.id].slice(0, 128).join('') || `ev-${Math.round(row.ts)}`,
    kind,
    ts: isoTime(Math.round(row.ts)),
    text: [...String(text || '')].slice(0, 1000).join(''),
    agent_id: agentId,
    repo: cut(row.repo, 200) || (agentId && repos.get(agentId)) || null,
    phase: cut(row.phase, 40),
    level: kind === 'notify' ? LEVELS[row.level] || 'ok' : null,
    automation_id: AUTOMATION_ID_RE.test(row.auto) ? row.auto : null,
    error: cut(row.error, 500),
    took_ms: Number.isFinite(row.took) && row.took >= 0 ? Math.round(row.took * 1000) : null,
  };
}

/** GET /sysop/events: as the Studio's Events tab shows them (no session records; a digest's `started` folds into its end). */
export function sysopEvents(rows, { repo = '', since = null, repos = new Map() } = {}) {
  const ended = new Set(rows.filter((r) => r.kind === 'autocontext' && (r.phase === 'made' || r.phase === 'failed'))
    .map((r) => `${r.key}|${r.commit}`));
  const shown = rows
    .filter((r) => !(r.kind === 'autocontext' && (r.phase === 'session' || (r.phase === 'started' && ended.has(`${r.key}|${r.commit}`)))))
    .map((r) => mobileSysopEvent(r, repos))
    .filter((e) => e && (!repo || e.repo === repo) && (since === null || Date.parse(e.ts) > since))
    .sort((a, b) => Date.parse(a.ts) - Date.parse(b.ts));
  return { events: shown.slice(-EVENTS_MAX), truncated: shown.length > EVENTS_MAX };
}

/** A row of readAutomations as the contract's automation (automation-list.schema.json). */
// the app's actions (contracts/m-v1 automation-action-request); restore (1.17) is the Studio's Undo of a cancel
const MOBILE_AUTOMATION_ACTIONS = ['pause', 'resume', 'cancel', 'restore'];
const PAUSED_BY = new Set(['user', 'sysop', 'phone', 'brain']);
const count = (n) => (Number.isInteger(n) && n >= 1 ? n : 0);

export function mobileAutomation(a) {
  return {
    id: a.id,
    kind: a.kind,
    state: a.state,
    description: cut(a.desc, 240) || cut(a.prompt, 240) || a.id,
    prompt: [...a.prompt].slice(0, 600).join(''),
    runs: Number.isInteger(a.runs) && a.runs >= 0 ? a.runs : 0,
    next_at: a.state === 'active' ? when(a.next) : null,
    last_at: when(a.last),
    expires_at: when(a.expires),
    ended_at: a.state === 'ended' ? when(a.ended) : null,
    agent_id: agentOf(a.tab),
    why: cut(a.why, 240),
    // 1.17: its name, what it does in the box language, who paused it, its run limit and its failed runs; each absent when it has none
    ...(cut(a.name, 80) ? { name: cut(a.name, 80) } : {}),
    ...(cut(a.about, 160) ? { about: cut(a.about, 160) } : {}),
    ...(a.state === 'paused' && PAUSED_BY.has(a.paused_by) ? { paused_by: a.paused_by } : {}),
    ...(count(a.max_runs) ? { max_runs: count(a.max_runs) } : {}),
    ...(count(a.failed_runs) ? { failed_runs: count(a.failed_runs) } : {}),
  };
}

/** The sysop's activity routes; false for a path that is not one. */
export async function handleMobileActivity(req, url, method, pathname, { m, ctx, send, envelope, helpers }) {
  const { signed, auditOrFail, ack, jsonObject, only } = helpers;
  const dir = SYSOP_STATE_DIR;
  const changed = () => {
    try {
      ctx.hub.broadcast(ctx.hub.buildSnapshot({ type: 'sysop' }));
    } catch (_) {}
  };

  if (method === 'GET' && pathname === '/sysop/events') {
    m.auth.authenticate(req, 'read');
    const repo = url.searchParams.get('repo') || '';
    const rawSince = url.searchParams.get('since');
    const since = rawSince ? Date.parse(rawSince) : null;
    if (rawSince && !(/Z$/.test(rawSince) && Number.isFinite(since))) throw new AuthError(400, 'bad_request', 'since is an RFC 3339 UTC time');
    if (repo.length > 200) throw new AuthError(400, 'bad_request', 'repo is a repository\'s name');
    const rows = readSystemEvents(dir, EVENTS_MAX * 2);
    return send(200, { ...envelope(), ...sysopEvents(rows, { repo, since, repos: agentRepos(ctx) }) });
  }

  if (method === 'GET' && pathname === '/sysop/automations') {
    m.auth.authenticate(req, 'read');
    return send(200, { ...envelope(), automations: readAutomations(dir).slice(0, AUTOMATIONS_MAX).map(mobileAutomation) });
  }

  if (method === 'GET' && pathname === '/sysop/notes') {
    m.auth.authenticate(req, 'read');
    const notes = readNotes(dir).slice(0, NOTES_MAX).map((n) => ({
      name: n.name,
      preview: [...n.preview].slice(0, 240).join(''),
      updated_at: isoTime(Math.round(n.at)),
    }));
    return send(200, { ...envelope(), notes });
  }

  const auto = /^\/sysop\/automations\/([^/]+)$/.exec(pathname);
  if (method === 'POST' && auto) {
    const { who, raw } = await signed('goal');
    const body = jsonObject(raw);
    if (!only(body, ['action', 'confirm']) || !MOBILE_AUTOMATION_ACTIONS.includes(body.action)) {
      throw new AuthError(400, 'bad_body', 'an automation action is {action: pause|resume|cancel|restore, confirm: true (cancel)}');
    }
    if (body.action === 'cancel' && body.confirm !== true) {
      throw new AuthError(400, 'confirm_required', 'cancelling an automation is permanent: confirm: true is required');
    }
    const id = auto[1];
    // a cancelled automation is no longer listed: whether it can still be restored is the sysop's to say (409 after 10 minutes)
    if (!AUTOMATION_ID_RE.test(id) || (body.action !== 'restore' && !readAutomations(dir).some((a) => a.id === id && a.state !== 'ended'))) {
      throw new AuthError(404, 'no_such_automation', 'no such automation');
    }
    auditOrFail('mobile.sysop.automation', { device_id: who.deviceId, id, action: body.action });
    const r = await runSysopAutomation(id, body.action, 'phone');
    changed();
    if (!r.ok) throw new AuthError(409, 'automation_failed', String(r.stderr || r.stdout || 'it could not be changed').trim().slice(0, 300));
    return ack();
  }

  const note = /^\/sysop\/notes\/([^/]+)$/.exec(pathname);
  if (method === 'DELETE' && note) {
    const { who, raw } = await signed('goal');
    const body = jsonObject(raw);
    if (!only(body, ['confirm'])) {
      throw new AuthError(400, 'bad_body', 'a note delete is {confirm: true}');
    }
    if (body.confirm !== true) throw new AuthError(400, 'confirm_required', 'deleting a note is permanent: confirm: true is required');
    const name = note[1];
    if (!NOTE_NAME_RE.test(name) || !readNotes(dir).some((n) => n.name === name)) throw new AuthError(404, 'no_such_note', 'no such note');
    auditOrFail('mobile.sysop.note.delete', { device_id: who.deviceId, name });
    const r = await runSysopNoteRemove(name);
    changed();
    if (!r.ok) throw new AuthError(409, 'note_failed', String(r.stderr || r.stdout || 'the note was not removed').trim().slice(0, 300));
    return ack();
  }

  return false;
}
