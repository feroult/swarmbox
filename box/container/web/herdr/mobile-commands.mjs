// The mobile API's commands and the Lens's screen (contracts/README.md; box/docs/sysop-design.md, "Tab summaries"):
// a goal, stop, an approval, an answer, a summary asked for, a recording, a send straight to a tab, each with the device's
// token for its scope AND a signature over the command itself (X-SB-Signature, mobile-auth.mjs verifyCommand). They run
// what the Studio's own routes run (routes-system.mjs: swarmbox-sysop goal|stop|approve|veto|answer), the voice service's
// /voice/audio (what the voice front forwards for the Studio) and swarmbox-tabs send|screen; what follows comes back
// through the journal. Only routes-mobile.mjs calls this, after its own gates (mobile on, no browser, plain paths).
import { createHash } from 'node:crypto';
import http from 'node:http';

import {
  HOME,
  SYSOP_BIN,
  cleanSessionTitle,
  normalizeAgentName,
  readSentinel,
  requireAudit,
  runCommand,
  startNewConversation,
  writeActiveTab,
  writeSysopConfig,
} from './hc-client.mjs';
import { SECURITY_HEADERS } from './http-utils.mjs';
import { AuthError } from './mobile-auth.mjs';
import { isClientId, mobileSnapshot } from './mobile-dto.mjs';
import { handleMobileBoxSettings } from './mobile-box-settings.mjs';
import { handleMobileManage } from './mobile-manage.mjs';
import { handleMobileActivity } from './mobile-activity.mjs';
import { handleMobileAdmin } from './mobile-admin.mjs';
import { sysopConfigPatch } from './mobile-sysop.mjs';
import { handleMobileContext } from './mobile-context.mjs';
import { handleMobileRepo } from './mobile-repos.mjs';
import { handleMobileWorktree } from './mobile-worktrees.mjs';
import { NewFolderError, makeNewFolder } from './new-folder.mjs';
import { runSysopAnswer, runSysopGoal } from './routes-system.mjs';
import {
  closeTabSession,
  createTabSession,
  interruptTabSession,
  renameTabSession,
  wakePinSession,
} from './routes-tabs.mjs';
import { mergeWorktreeByPath } from './routes-worktrees.mjs';

export const TABS_BIN = process.env.SWARMBOX_TEST_TABS_BIN || 'swarmbox-tabs';
export const COMMAND_BODY_LIMIT = 8 * 1024;
export const VOICE_BODY_LIMIT = 2 * 1024 * 1024;
export const VOICE_TIMEOUT_MS = 180_000; // a recording may wait for Whisper, as behind the voice front
const AUDIO_TYPES = new Set(['audio/wav', 'audio/x-wav', 'audio/wave']);
const VOICE_STATES = new Set(['sent', 'nothing_heard', 'no_listener', 'busy', 'bus_down']);
const AGENT_ID = /^t[0-9a-z]+$/;
const PIN_ID = /^p_[0-9a-f]{6}$/;
const DIALOG_ID_RE = /^[A-Za-z0-9._:-]{1,128}$/;
const OPTION_ID_RE = /^[A-Za-z0-9._:-]{1,128}$/;
const SCREEN_LINES_MAX = 200;
const SCREEN_LINE_CHARS = 2000;

/** The voice service's address: the loopback port the voice front starts it on (swarmbox-web.sh, front.py). */
export function voiceAddress(env = process.env) {
  const port = Number(env.SWARMBOX_TEST_VOICE_PORT || 17682);
  return { host: '127.0.0.1', port: Number.isInteger(port) && port > 0 && port < 65536 ? port : 17682 };
}

/** The raw body, at most `limit` bytes (413 too_large beyond). */
export function readRaw(req, limit) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    let done = false;
    req.on('data', (c) => {
      if (done) return;
      size += c.length;
      if (size > limit) {
        done = true;
        req.resume();
        reject(new AuthError(413, 'too_large', 'the body is too large'));
      } else chunks.push(c);
    });
    req.on('end', () => {
      if (done) return;
      done = true;
      resolve(Buffer.concat(chunks));
    });
    req.on('error', () => {
      if (done) return;
      done = true;
      reject(new AuthError(400, 'bad_body', 'the body did not arrive'));
    });
  });
}

/** A JSON object from raw bytes; an empty body is {}. */
function jsonObject(raw) {
  if (raw.length === 0) return {};
  let body;
  try {
    body = JSON.parse(raw.toString('utf8'));
  } catch (_) {
    throw new AuthError(400, 'bad_body', 'the body is not JSON');
  }
  if (!body || typeof body !== 'object' || Array.isArray(body)) throw new AuthError(400, 'bad_body', 'the body is not a JSON object');
  return body;
}

const only = (body, keys) => Object.keys(body).every((k) => keys.includes(k));
const codePoints = (s) => [...s].length;
const text = (v, max) => typeof v === 'string' && v.trim() !== '' && codePoints(v) <= max;

/** A failed `swarmbox-sysop` call as the contract's error (its exit codes: cli.py EXIT). */
function sysopError(r, fallback) {
  const message = (r.stderr || r.stdout || '').split('\n').filter(Boolean).pop() || fallback.message;
  if (r.code === 127) return new AuthError(503, 'sysop_down', 'the sysop is not installed', { retryable: true });
  if (r.code === 3) return new AuthError(503, 'sysop_down', 'the sysop is not running', { retryable: true });
  if (r.code === 4) return new AuthError(503, 'bus_down', 'the bus of the box is not answering', { retryable: true });
  if (r.code === 7) return new AuthError(423, 'sysop_busy_queue_full', 'the sysop is busy: try again in a moment', { retryable: true });
  if (r.code === 8 || /\bapproval_expired\b/.test(message)) return new AuthError(409, 'approval_expired', 'that action is no longer waiting');
  if (r.code === 5) return new AuthError(422, 'too_large', message);
  if (r.code === 124) return new AuthError(503, 'sysop_down', 'the sysop did not answer in time', { retryable: true });
  return new AuthError(fallback.status, fallback.code, message, { retryable: Boolean(fallback.retryable) });
}

// swarmbox-tabs' refusals (its docstring: exit codes and error words) as the contract's: its codes pass through.
const TABS_ERRORS = {
  no_such_tab: [404, 'no_such_agent'],
  ambiguous_tab: [404, 'no_such_agent'],
  dialog_open: [409, 'dialog_open'],
  busy_tab: [409, 'busy_tab'],
  not_submitted: [409, 'not_submitted'],
  slash_refused: [422, 'slash_refused'],
  bad_body: [400, 'bad_body'],
  usage: [400, 'bad_body'],
  no_backend: [503, 'no_session', true],
  no_session: [503, 'no_session', true],
  timeout: [503, 'timeout', true],
};

/** A swarmbox-tabs call: its JSON answer, or the contract's error. */
async function tabs(args, stdin = null) {
  const r = await runCommand(TABS_BIN, args, stdin, 30_000);
  let out = null;
  try {
    out = JSON.parse(r.stdout);
  } catch (_) {}
  if (r.ok && out && typeof out === 'object') return out;
  if (r.code === 127) throw new AuthError(503, 'no_session', 'swarmbox-tabs is not there', { retryable: true });
  const code = out && typeof out.err === 'string' && /^[a-z][a-z0-9_]*$/.test(out.err) ? out.err : 'backend_error';
  const message = (out && typeof out.msg === 'string' && out.msg.trim()) || r.stderr || `swarmbox-tabs ${args[0]} failed`;
  const [status, mapped, retryable] = TABS_ERRORS[code] || [502, code, true];
  throw new AuthError(status, mapped, message.slice(0, 500), { retryable: Boolean(retryable) });
}

/** The screen's text as lines: no escape sequence or control character (a tab stays), each cut, the last `n`. */
export function screenLines(textIn, n) {
  const clean = String(textIn || '')
    .replace(/\r\n?/g, '\n')
    // eslint-disable-next-line no-control-regex
    .replace(/\x1b\[[0-?]*[ -/]*[@-~]|\x1b\][^\x07\x1b]*(\x07|\x1b\\)|\x1b[@-_]/g, '')
    // eslint-disable-next-line no-control-regex
    .replace(/[\x00-\x08\x0b-\x1f\x7f\x80-\x9f]/g, '');
  const lines = clean.split('\n');
  while (lines.length > 1 && lines[lines.length - 1] === '') lines.pop();
  return lines.slice(-n).map((l) => (l.length > SCREEN_LINE_CHARS ? l.slice(0, SCREEN_LINE_CHARS) : l));
}

/**
 * swarmbox-tabs redact-styled's answer as the contract's lines and styles (1.5): the last `n`, a line that still holds a
 * control character cleaned and left plain, each cut to SCREEN_LINE_CHARS with its runs, the runs checked.
 */
export function styledLines(answer, n) {
  const inLines = Array.isArray(answer?.lines) ? answer.lines : [];
  const inStyles = Array.isArray(answer?.styles) ? answer.styles : [];
  const first = Math.max(0, inLines.length - n);
  const lines = [];
  const styles = [];
  const color = (c) => (Number.isInteger(c) && c >= 0 && c <= 255) || (typeof c === 'string' && /^#[0-9a-f]{6}$/.test(c));
  for (let i = first; i < inLines.length; i++) {
    const raw = String(inLines[i] ?? '');
    const [clean] = screenLines(raw, 1);
    const line = clean ?? '';
    const runs = [];
    if (line === raw || line === raw.slice(0, SCREEN_LINE_CHARS)) {
      const width = [...line].length;
      for (const r of Array.isArray(inStyles[i]) ? inStyles[i] : []) {
        if (!r || !Number.isInteger(r.at) || !Number.isInteger(r.len) || r.at < 0 || r.len < 1 || r.at >= width) continue;
        const run = { at: r.at, len: Math.min(r.len, width - r.at) };
        if (color(r.fg)) run.fg = r.fg;
        if (color(r.bg)) run.bg = r.bg;
        for (const k of ['bold', 'dim', 'italic', 'underline', 'inverse']) if (r[k] === true) run[k] = true;
        if (Object.keys(run).length > 2) runs.push(run);
      }
    }
    lines.push(line);
    styles.push(runs);
  }
  return { lines, styles };
}

/** Whether the voice service answers its health (for meta's voice.box_stt), cached a few seconds. */
export function createVoiceProbe({ address = voiceAddress(), ttlMs = 10_000, timeoutMs = 400 } = {}) {
  let at = 0;
  let up = false;
  let running = null;
  return async () => {
    if (Date.now() - at < ttlMs) return up;
    running ||= new Promise((resolve) => {
      const r = http.request(
        { host: address.host, port: address.port, method: 'GET', path: '/voice/health', headers: { Host: `${address.host}:${address.port}` }, timeout: timeoutMs },
        (res) => {
          res.resume();
          resolve(res.statusCode === 200);
        },
      );
      r.on('timeout', () => r.destroy());
      r.on('error', () => resolve(false));
      r.end();
    }).then((ok) => {
      up = ok;
      at = Date.now();
      running = null;
      return ok;
    });
    return running;
  };
}

/** POST /voice/audio (or /voice/audio?mode=preview) of the voice service with the WAV: {status, answer} or an error. */
function forwardVoice(address, wav, contentType, timeoutMs = VOICE_TIMEOUT_MS, voicePath = '/voice/audio') {
  return new Promise((resolve, reject) => {
    const loop = `${address.host}:${address.port}`;
    const r = http.request(
      {
        host: address.host,
        port: address.port,
        method: 'POST',
        path: voicePath,
        headers: { Host: loop, Connection: 'close', 'Content-Type': contentType, 'Content-Length': String(wav.length) },
        timeout: timeoutMs,
      },
      (res) => {
        const chunks = [];
        let size = 0;
        res.on('data', (c) => {
          size += c.length;
          if (size <= 64 * 1024) chunks.push(c);
        });
        res.on('end', () => {
          let answer = null;
          try {
            answer = JSON.parse(Buffer.concat(chunks).toString('utf8'));
          } catch (_) {}
          if (size > 64 * 1024 || !answer || typeof answer !== 'object' || Array.isArray(answer)) {
            return reject(new AuthError(503, 'voice_unavailable', 'the voice service sent an answer that is not JSON', { retryable: true }));
          }
          resolve({ status: res.statusCode, answer });
        });
        res.on('error', () => reject(new AuthError(503, 'voice_unavailable', 'the voice service is restarting', { retryable: true })));
      },
    );
    r.on('timeout', () => {
      r.destroy();
      reject(new AuthError(504, 'voice_timeout', 'the voice service is slow: try again in a moment', { retryable: true }));
    });
    r.on('error', () => reject(new AuthError(503, 'voice_unavailable', 'the voice service is not there', { retryable: true })));
    r.end(wav);
  });
}

/**
 * The commands and the screen. `route` is `${METHOD} /path` under /m/v1. Answers false when no route matches; refusals are
 * thrown as AuthError (routes-mobile.mjs writes them as the contract's error).
 */
export async function handleMobileCommand(req, res, url, route, { m, ctx, send, envelope }) {
  const [method, pathname] = [req.method, route.slice(route.indexOf(' ') + 1)];
  const snapshot = () => mobileSnapshot(ctx.hub.buildSnapshot(), { seq: m.head(), now: m.now(), home: process.env.HOME });
  const ack = (goalId = null, status = 200) => send(status, { ...envelope(), ok: true, goal_id: goalId });
  const changed = () => {
    try {
      ctx.hub.broadcast(ctx.hub.buildSnapshot({ type: 'sysop' }));
    } catch (_) {}
  };
  /** The token for `scope`, the body (at most `limit`), its signature: who, the raw body and whether step-up was attested. */
  const signed = async (scope, limit = COMMAND_BODY_LIMIT) => {
    const who = m.auth.authenticate(req, scope);
    const raw = await readRaw(req, limit);
    const { stepUp } = await m.auth.verifyCommand(req, who, raw);
    return { who, raw, stepUp };
  };
  const agentOf = (snap, id) => (AGENT_ID.test(id) ? snap.agents.find((a) => a.agent_id === id) : null);
  const hint = (snap, id) => {
    // the pointed agent becomes the active tab (what "this one" means for the sysop), only when it is one of the box's
    if (typeof id === 'string' && agentOf(snap, id)) writeActiveTab(id, { by: 'mobile', reason: 'pointed' });
  };
  /** Fail-closed audit write: refuses the mutation if the audit log cannot be written. */
  const auditOrFail = (event, fields) => {
    try {
      requireAudit(event, fields, { source: 'mobile', now: m.now });
    } catch (err) {
      m.log(`mobile: audit write failed for ${event}: ${err && err.message ? err.message : err}`);
      throw new AuthError(503, 'audit_failed', 'audit log cannot be written', { retryable: true });
    }
  };
  const expandCwd = (rawCwd) => {
    if (rawCwd === undefined) return HOME;
    if (typeof rawCwd !== 'string' || !rawCwd.trim()) throw new AuthError(400, 'bad_body', 'cwd must be a non-empty path');
    const s = rawCwd.trim();
    if (s === '~') return HOME;
    if (s.startsWith('~/')) return `${HOME}${s.slice(1)}`;
    if (!s.startsWith('/')) throw new AuthError(400, 'bad_body', 'cwd must be an absolute path or start with ~');
    return s;
  };

  if (method === 'POST' && pathname === '/sysop/goals') {
    const { raw } = await signed('goal');
    const body = jsonObject(raw);
    const agentHint = body.agent_hint;
    const hasClientId = Object.prototype.hasOwnProperty.call(body, 'client_id');
    if (!only(body, ['text', 'agent_hint', 'client_id']) || !text(body.text, 4000) ||
      !(agentHint === null || (typeof agentHint === 'string' && AGENT_ID.test(agentHint))) ||
      (hasClientId && !isClientId(body.client_id))) {
      throw new AuthError(400, 'bad_body', 'a goal is {text, agent_hint, client_id?}: text of 1 to 4000 characters, agent_hint an agent id or null, optional client_id UUIDv7');
    }
    const snap = snapshot();
    const target = agentHint && agentOf(snap, agentHint) ? agentHint : '';
    const r = await runSysopGoal(body.text.trim(), 'app', target, hasClientId ? body.client_id : '');
    if (!r.ok) throw sysopError(r, { status: 502, code: 'sysop_goal_failed', message: 'the goal was not taken', retryable: true });
    changed();
    const id = r.stdout.split('\n').pop().trim();
    return ack(id && id.length <= 128 && !/\s/.test(id) ? id : null);
  }

  if (method === 'POST' && pathname === '/sysop/stop') {
    jsonObject((await signed('goal')).raw);
    const r = await runCommand(SYSOP_BIN, ['stop']);
    changed();
    if (!r.ok) throw sysopError(r, { status: 409, code: 'nothing_to_stop', message: 'nothing to stop' });
    return ack();
  }

  if (method === 'POST' && pathname === '/sysop/reset') {
    const { who, raw } = await signed('goal');
    const body = jsonObject(raw);
    if (!only(body, [])) throw new AuthError(400, 'bad_body', 'reset takes an empty object');
    auditOrFail('mobile.sysop.reset', { device_id: who.deviceId });
    startNewConversation();
    changed();
    return ack();
  }

  if (method === 'PATCH' && pathname === '/sysop/config') {
    // 1.7 autonomy; 1.14 brain, model, countdown, autoname, autocontext, summaries (mobile-sysop.mjs), into the file the sysop
    // lays over the Studio's settings (sysop-store.mjs writeSysopConfig)
    const { who, raw } = await signed('goal');
    const body = jsonObject(raw);
    const { patch, why } = sysopConfigPatch(body);
    if (!patch) throw new AuthError(400, 'bad_body', why);
    auditOrFail('mobile.sysop.config', { device_id: who.deviceId, ...patch });
    try {
      writeSysopConfig(patch, { by: who.deviceId, now: m.now });
    } catch (err) {
      m.log(`mobile: sysop config not written: ${err && err.message ? err.message : err}`);
      throw new AuthError(503, 'state_damaged', 'the sysop\'s config.json cannot be written', { retryable: false });
    }
    changed();
    return ack();
  }

  if (method === 'POST' && pathname === '/agents') {
    const { who, raw } = await signed('agents.manage');
    const body = jsonObject(raw);
    const kindOk = typeof body.kind === 'string' &&
      (body.kind === 'shell' || body.kind === 'agent' || Boolean(normalizeAgentName(body.kind)));
    // new_folder (1.18, agent-create-request.schema.json): {git_init}, with a cwd and without a worktree_choice
    const newFolder = body.new_folder;
    const newFolderOk = newFolder === undefined || (newFolder !== null && typeof newFolder === 'object' && !Array.isArray(newFolder) &&
      only(newFolder, ['git_init']) && typeof newFolder.git_init === 'boolean' &&
      body.cwd !== undefined && body.worktree_choice === undefined);
    if (!only(body, ['kind', 'cwd', 'title', 'worktree_choice', 'resume', 'new_folder']) ||
      !kindOk ||
      !newFolderOk ||
      (body.title !== undefined && !text(body.title, 60)) ||
      (body.worktree_choice !== undefined && !['new', 'same'].includes(body.worktree_choice)) ||
      (body.resume !== undefined && !['continue', 'fresh'].includes(body.resume))) {
      throw new AuthError(400, 'bad_body', 'create agent takes {kind, cwd?, title?, worktree_choice?, resume?, new_folder?: {git_init}} (new_folder needs cwd, not worktree_choice)');
    }
    const cwd = expandCwd(body.cwd);
    const title = body.title !== undefined ? cleanSessionTitle(body.title) : '';
    if (body.title !== undefined && !title) throw new AuthError(400, 'bad_body', 'title cannot be empty');
    auditOrFail('mobile.agent.create', {
      device_id: who.deviceId, kind: body.kind, cwd, title: title || null,
      ...(newFolder ? { new_folder: true, git_init: newFolder.git_init } : {}),
    });
    // The new folder first (new-folder.mjs, all or nothing); a tab that then does not open takes it away again.
    let made = null;
    if (newFolder) {
      try {
        made = await makeNewFolder(cwd, { gitInit: newFolder.git_init });
      } catch (err) {
        if (err instanceof NewFolderError) throw new AuthError(err.status, err.code, err.message);
        throw err;
      }
    }
    const reqBody = {
      preset: body.kind === 'shell' ? 'shell' : 'agent',
      ...(body.kind !== 'shell' && body.kind !== 'agent' ? { agent: body.kind } : {}),
      cwd,
      ...(title ? { title } : {}),
      ...(body.worktree_choice ? { worktree_choice: body.worktree_choice } : {}),
      ...(body.resume ? { resume: body.resume } : {}),
    };
    let out;
    try {
      out = await createTabSession(made ? { ...reqBody, cwd: made.path } : reqBody, ctx);
    } catch (err) {
      if (made) made.undo();
      throw err;
    }
    if (out.status >= 400) {
      if (made) made.undo();
      throw new AuthError(out.status, out.body?.error || 'create_failed', out.body?.message || 'could not create agent');
    }
    const agentId = out.body?.terminal?.address || out.body?.address || '';
    return send(201, { ...envelope(), ok: true, agent_id: agentId, goal_id: null });
  }

  let p = /^\/approvals\/([^/]+)(\/cancel)?$/.exec(pathname);
  if (method === 'POST' && p) {
    let approvalId;
    try {
      approvalId = decodeURIComponent(p[1]);
    } catch (_) {
      throw new AuthError(400, 'bad_body', 'bad approval id');
    }
    const isCancelRoute = Boolean(p[2]);
    const authHeader = String(req.headers.authorization || '').trim();
    const headerCancelToken =
      typeof req.headers['x-sb-cancel-token'] === 'string' && req.headers['x-sb-cancel-token'].trim()
        ? req.headers['x-sb-cancel-token'].trim()
        : authHeader.startsWith('Cancel ')
          ? authHeader.slice(7).trim()
          : '';
    if (headerCancelToken || isCancelRoute) {
      // Lock Screen cancel-only token path: NEVER permits `allow`, strictly bound to `approvalId`.
      const raw = await readRaw(req, COMMAND_BODY_LIMIT);
      const body = jsonObject(raw);
      const token = headerCancelToken || (typeof body.cancel_token === 'string' ? body.cancel_token.trim() : '');
      const decision = isCancelRoute ? (body.decision ?? 'cancel') : body.decision;
      if (decision !== 'cancel') {
        throw new AuthError(403, 'scope_denied', 'cancel-only token cannot allow');
      }
      if (!only(body, ['decision', 'cancel_token'])) {
        throw new AuthError(400, 'bad_body', 'cancel takes {decision: cancel, cancel_token?}');
      }
      const check = m.attention?.consumeCancelToken(token, approvalId, decision) || {
        ok: false,
        status: 401,
        code: 'bad_token',
        message: 'cancel token unavailable',
      };
      if (!check.ok) {
        throw new AuthError(check.status || 401, check.code || 'bad_token', check.message || 'invalid cancel token');
      }
      const held = snapshot().pending.approvals.find((a) => a.approval_id === approvalId && a.state === 'pending');
      if (!held) throw new AuthError(409, 'approval_expired', 'that action is no longer waiting');
      const r = await runCommand(SYSOP_BIN, ['veto', '--id', approvalId, '--by', 'lockscreen']);
      m.attention?.revokeNotification('approval', approvalId, { state: 'cancelled', decided_by: 'lockscreen' });
      changed();
      if (!r.ok) throw sysopError(r, { status: 409, code: 'approval_expired', message: 'that action is no longer waiting' });
      return ack();
    }
    const { who, raw, stepUp } = await signed('approve');
    const body = jsonObject(raw);
    if (!only(body, ['decision']) || !['allow', 'cancel'].includes(body.decision)) {
      throw new AuthError(400, 'bad_body', 'a decision is {decision: allow|cancel}');
    }
    const held = snapshot().pending.approvals.find((a) => a.approval_id === approvalId && a.state === 'pending');
    if (!held) throw new AuthError(409, 'approval_expired', 'that action is no longer waiting');
    if (body.decision === 'allow' && held.risk === 'high') {
      if (!who.scopes.includes('approve.high')) throw new AuthError(403, 'scope_denied', 'this device may not approve.high');
      if (!stepUp) throw new AuthError(403, 'step_up_required', 'allowing a high risk needs step-up (or the Studio)');
    }
    const r = await runCommand(SYSOP_BIN, [body.decision === 'allow' ? 'approve' : 'veto', '--id', approvalId, '--by', who.deviceId]);
    m.attention?.revokeNotification('approval', approvalId, {
      state: body.decision === 'allow' ? 'allowed' : 'cancelled',
      decided_by: who.deviceId,
    });
    changed();
    if (!r.ok) throw sysopError(r, { status: 409, code: 'approval_expired', message: 'that action is no longer waiting' });
    return ack();
  }

  p = /^\/questions\/([^/]+)$/.exec(pathname);
  if (method === 'POST' && p) {
    const { raw } = await signed('goal');
    const body = jsonObject(raw);
    if (!only(body, ['answer']) || !text(body.answer, 1000)) {
      throw new AuthError(400, 'bad_body', 'an answer is {answer}: 1 to 1000 characters');
    }
    const open = snapshot().pending.questions.find((q) => q.question_id === p[1] && q.state === 'pending');
    if (!open) throw new AuthError(409, 'already_decided', 'that question is no longer open');
    const r = await runSysopAnswer(body.answer.trim(), p[1]);
    changed();
    if (!r.ok) throw sysopError(r, { status: 409, code: 'already_decided', message: 'that question is no longer open' });
    return ack();
  }

  p = /^\/agents\/([^/]+)\/(summary|send|screen)$/.exec(pathname);
  if (p && method === 'POST' && p[2] === 'summary') {
    jsonObject((await signed('read')).raw);
    const snap = snapshot();
    if (!agentOf(snap, p[1])) throw new AuthError(404, 'no_such_agent', `no agent ${p[1]}`);
    if (!snap.sysop || !snap.sysop.up) throw new AuthError(503, 'sysop_down', 'the sysop is not running', { retryable: true });
    const r = await runCommand(SYSOP_BIN, ['summarize', p[1]]);
    if (!r.ok) {
      // swarmbox-sysop summarize answers {"ok": false, "err", "msg"} on stdout; its words pass through where the contract has them.
      let out = null;
      try {
        out = JSON.parse(r.stdout);
      } catch (_) {}
      const err = out && typeof out.err === 'string' && /^[a-z][a-z0-9_]*$/.test(out.err) ? out.err : '';
      const why = ((out && typeof out.msg === 'string' && out.msg) || (r.stderr || r.stdout || '').split('\n').filter(Boolean).pop() ||
        'the sysop did not take it').slice(0, 500);
      if (err === 'off') throw new AuthError(409, 'summaries_off', why);
      if (err === 'bad_tab') throw new AuthError(404, 'no_such_agent', why);
      if (err === 'bus_down') throw new AuthError(503, 'bus_down', why, { retryable: true });
      throw new AuthError(503, 'sysop_down', why, { retryable: true });
    }
    return ack(null, 202);
  }

  if (p && method === 'POST' && p[2] === 'send') {
    const { who, raw, stepUp } = await signed('terminal.write');
    const body = jsonObject(raw);
    if (!only(body, ['mode', 'text']) || !['run', 'input'].includes(body.mode) || typeof body.text !== 'string' ||
      body.text === '' || codePoints(body.text) > 4000) {
      throw new AuthError(400, 'bad_body', 'a send is {mode: run|input, text}: text of 1 to 4000 characters');
    }
    const agent = agentOf(snapshot(), p[1]);
    if (!agent) throw new AuthError(404, 'no_such_agent', `no agent ${p[1]}`);
    // Into a blocked agent is an answer to its own dialog (a permission): needs step-up or an active 30s lease for (device, agent).
    const leased = m.auth.hasStepUpLease(who.deviceId, p[1]);
    if (agent.state === 'blocked' && !stepUp && !leased) {
      throw new AuthError(403, 'step_up_required', 'answering an agent\'s dialog needs step-up');
    }
    // The text on stdin (`-`): any text, however it starts; swarmbox-tabs drops the one newline added here.
    await tabs(['send', p[1], body.mode === 'run' ? '--run' : '--input', '-'], `${body.text}\n`);
    // a prompt typed in the app (not an answer to the agent's dialog): the Studio's last-prompt bar shows it too
    if (body.mode === 'input' && agent.state !== 'blocked') ctx.hub.recordPrompt?.(p[1], body.text, 'mobile');
    if (agent.state === 'blocked' && stepUp) {
      m.auth.grantStepUpLease(who.deviceId, p[1]);
    }
    return ack();
  }

  const agentAct = /^\/agents\/([^/]+)\/(close|rename|interrupt)$/.exec(pathname);
  if (agentAct && method === 'POST') {
    const [, agentId, act] = agentAct;
    const scope = act === 'interrupt' ? 'terminal.write' : 'agents.manage';
    const { who, raw } = await signed(scope);
    const body = jsonObject(raw);
    if (!agentOf(snapshot(), agentId)) throw new AuthError(404, 'no_such_agent', `no agent ${agentId}`);
    if (act === 'close') {
      const hasDrop = Object.prototype.hasOwnProperty.call(body, 'drop_pin');
      const hasPark = Object.prototype.hasOwnProperty.call(body, 'park');
      if (!only(body, ['drop_pin', 'park']) ||
        (hasDrop && typeof body.drop_pin !== 'boolean') ||
        (hasPark && typeof body.park !== 'boolean') ||
        (hasDrop && hasPark)) {
        throw new AuthError(400, 'bad_body', 'close takes {}, {drop_pin: boolean} or {park: boolean}');
      }
      const park = Boolean(body.park);
      const dropPin = Boolean(body.drop_pin);
      auditOrFail(park ? 'mobile.agent.park' : 'mobile.agent.close', {
        device_id: who.deviceId,
        agent_id: agentId,
        ...(park ? { park: true } : { drop_pin: dropPin }),
      });
      await closeTabSession(agentId, { dropPin, park }, ctx);
      m.auth.revokeStepUpLease(agentId);
      return ack();
    }
    if (act === 'rename') {
      if (!only(body, ['title']) || !text(body.title, 60)) {
        throw new AuthError(400, 'bad_body', 'rename takes {title}: 1 to 60 characters');
      }
      const title = cleanSessionTitle(body.title);
      if (!title) throw new AuthError(400, 'bad_body', 'title cannot be empty');
      auditOrFail('mobile.agent.rename', { device_id: who.deviceId, agent_id: agentId, title });
      const out = await renameTabSession(agentId, { title }, ctx);
      if (out.status >= 400) throw new AuthError(out.status, out.body?.error || 'rename_failed', out.body?.message || 'rename failed');
      return ack();
    }
    if (!only(body, [])) throw new AuthError(400, 'bad_body', 'interrupt takes an empty object');
    auditOrFail('mobile.agent.interrupt', { device_id: who.deviceId, agent_id: agentId });
    await interruptTabSession(agentId, ctx);
    return ack();
  }

  const dlgMatch = /^\/agents\/([^/]+)\/dialog\/([^/]+)$/.exec(pathname);
  if (dlgMatch && method === 'POST') {
    const [, agentId, rawOptId] = dlgMatch;
    const { who, raw, stepUp } = await signed('terminal.write');
    let optionId;
    try {
      optionId = decodeURIComponent(rawOptId);
    } catch (_) {
      throw new AuthError(400, 'bad_body', 'bad option id');
    }
    if (!OPTION_ID_RE.test(optionId)) throw new AuthError(400, 'bad_body', 'bad option id');
    const body = jsonObject(raw);
    if (!only(body, ['dialog_id']) || typeof body.dialog_id !== 'string' || !DIALOG_ID_RE.test(body.dialog_id)) {
      throw new AuthError(400, 'bad_body', 'dialog response takes {dialog_id}');
    }
    if (!agentOf(snapshot(), agentId)) throw new AuthError(404, 'no_such_agent', `no agent ${agentId}`);
    const leased = m.auth.hasStepUpLease(who.deviceId, agentId);
    if (!stepUp && !leased) {
      throw new AuthError(403, 'step_up_required', 'answering an agent\'s dialog needs step-up');
    }
    // Validate dialog_id atomically against the current sentinel.json on disk.
    const sentinel = readSentinel();
    const openDialog = sentinel && sentinel.dialogs && typeof sentinel.dialogs === 'object' ? sentinel.dialogs[agentId] : null;
    if (!openDialog || openDialog.dialog_id !== body.dialog_id) {
      throw new AuthError(409, 'dialog_expired', 'that dialog is no longer open');
    }
    const options = Array.isArray(openDialog.options) ? openDialog.options : [];
    const opt = options.find((o) => o && (o.id === optionId || o.option_id === optionId));
    if (!opt) throw new AuthError(409, 'dialog_expired', 'that dialog option is no longer valid');
    const key = typeof opt.key === 'string' && opt.key ? opt.key : optionId;
    auditOrFail('mobile.dialog.respond', {
      device_id: who.deviceId,
      agent_id: agentId,
      dialog_id: body.dialog_id,
      option_id: optionId,
      key,
    });
    if (Array.isArray(opt.keys) && opt.keys.length > 0) {
      await ctx.hc.call('terminal.keys', { terminal: agentId, keys: opt.keys.map(String) });
    } else {
      await tabs(['send', agentId, '--input', '-'], `${key}\n`);
    }
    if (stepUp) {
      m.auth.grantStepUpLease(who.deviceId, agentId);
    }
    changed();
    return ack();
  }

  const wakeMatch = /^\/parked\/([^/]+)\/wake$/.exec(pathname);
  if (wakeMatch && method === 'POST') {
    const [, pinId] = wakeMatch;
    const { who, raw } = await signed('agents.manage');
    const body = jsonObject(raw);
    if (!PIN_ID.test(pinId)) throw new AuthError(404, 'no_such_pin', `no parked session ${pinId}`);
    if (!only(body, ['worktree_choice']) || (body.worktree_choice !== undefined && !['new', 'same'].includes(body.worktree_choice))) {
      throw new AuthError(400, 'bad_body', 'wake takes {} or {worktree_choice: new|same}');
    }
    auditOrFail('mobile.parked.wake', { device_id: who.deviceId, pin_id: pinId });
    const out = await wakePinSession(pinId, body, ctx);
    if (out.status >= 400) {
      throw new AuthError(out.status, out.body?.error || 'wake_failed', out.body?.message || 'could not wake parked session');
    }
    const agentId = out.body?.terminal?.address || out.body?.address || '';
    return send(200, { ...envelope(), ok: true, agent_id: agentId, already_live: Boolean(out.body?.already_live), goal_id: null });
  }

  const wtMergeMatch = /^\/worktrees\/([^/]+)\/merge$/.exec(pathname);
  if (wtMergeMatch && method === 'POST') {
    const { who, raw } = await signed('agents.manage');
    let worktreeId;
    try {
      worktreeId = decodeURIComponent(wtMergeMatch[1]);
    } catch (_) {
      throw new AuthError(400, 'bad_body', 'bad worktree id');
    }
    const body = jsonObject(raw);
    if (!only(body, ['squash', 'clean']) ||
      (body.squash !== undefined && typeof body.squash !== 'boolean') ||
      (body.clean !== undefined && typeof body.clean !== 'boolean')) {
      throw new AuthError(400, 'bad_body', 'merge takes {} or {squash?: boolean, clean?: boolean}');
    }
    const rawSnap = ctx.hub.buildSnapshot();
    let wt = (Array.isArray(rawSnap.worktrees) ? rawSnap.worktrees : []).find((w) => w && w.id === worktreeId);
    if (!wt && typeof ctx.runWt === 'function') {
      try {
        const list = await ctx.runWt(['list']);
        if (Array.isArray(list)) wt = list.find((w) => w && w.id === worktreeId);
      } catch (_) {}
    }
    if (!wt || !wt.path) throw new AuthError(404, 'no_such_worktree', `no worktree ${worktreeId}`);
    auditOrFail('mobile.worktree.merge', {
      device_id: who.deviceId,
      worktree_id: worktreeId,
      path: wt.path,
      squash: Boolean(body.squash),
      clean: Boolean(body.clean),
    });
    try {
      await mergeWorktreeByPath(
        wt.path,
        { squash: Boolean(body.squash), clean: Boolean(body.clean) },
        ctx,
      );
      return send(200, { ...envelope(), ok: true, merged: true, conflict: false, files: [], message: null });
    } catch (err) {
      if (err && err.code === 'merge_conflict') {
        const files = Array.isArray(err.data?.conflict_files) ? err.data.conflict_files.map(String) : [];
        return send(200, {
          ...envelope(),
          ok: false,
          merged: false,
          conflict: true,
          files,
          message: typeof err.message === 'string' && err.message ? err.message : 'merge conflict',
        });
      }
      throw new AuthError(409, (err && err.code) || 'merge_failed', (err && err.message) || 'merge failed');
    }
  }

  // This box's settings (1.12): the languages, the default agent, the worktree mode, the facts (mobile-box-settings.mjs).
  if (await handleMobileBoxSettings(req, method, pathname, { m, send, envelope, helpers: { signed, auditOrFail, jsonObject, only } })) return true;

  // Previews and parked sessions (1.10): share, stop sharing, prune, rename and forget (mobile-manage.mjs).
  if (await handleMobileManage(req, url, method, pathname, { m, ctx, send, envelope, helpers: { signed, auditOrFail, ack, jsonObject, only, text } })) return true;

  // The sysop's activity (1.14, sysop.activity): events, automations (pause, resume, cancel), notes (delete) (mobile-activity.mjs).
  if (pathname.startsWith('/sysop/')) {
    if (await handleMobileActivity(req, url, method, pathname, { m, ctx, send, envelope, helpers: { signed, auditOrFail, ack, jsonObject, only } })) return true;
  }

  // The box's administration (1.14, box.admin, step-up always): jobs, restart, stacks, packages, addons, local models (mobile-admin.mjs).
  if (await handleMobileAdmin(req, url, method, pathname, { m, ctx, send, envelope, helpers: { signed, auditOrFail, jsonObject, only } })) return true;

  // The worktree screen (1.9 & 1.10): detail, diff, push, sync, remove, commit, resolve, queued-merge (mobile-worktrees.mjs).
  if (pathname.startsWith('/worktrees/')) {
    const helpers = { signed, auditOrFail, ack, jsonObject, only };
    if (await handleMobileWorktree(req, url, method, pathname, { m, ctx, send, envelope, helpers })) return true;
  }

  // Repository main actions and merge-all (1.10, mobile-repos.mjs), signed and audited like worktrees; its context, read
  // and written again (1.14, mobile-context.mjs).
  if (pathname.startsWith('/repos/')) {
    const helpers = { signed, auditOrFail, ack, jsonObject, only };
    if (await handleMobileContext(req, method, pathname, { m, ctx, send, envelope, helpers })) return true;
    if (await handleMobileRepo(req, url, method, pathname, { m, ctx, send, envelope, helpers })) return true;
  }

  const sized = /^\/agents\/([^/]+)\/size$/.exec(pathname);
  if (sized && (method === 'PUT' || method === 'DELETE')) {
    // The app's full-screen terminal (1.4): the PTY at the phone's size, the phone its active device (pty-bridge.mjs).
    const { who, raw } = await signed('terminal.write');
    const body = method === 'PUT' ? jsonObject(raw) : null;
    const whole = (v, lo, hi) => Number.isInteger(v) && v >= lo && v <= hi;
    if (body && (!only(body, ['cols', 'rows']) || !whole(body.cols, 20, 400) || !whole(body.rows, 6, 200))) {
      throw new AuthError(400, 'bad_body', 'a size is {cols: 20 to 400, rows: 6 to 200}');
    }
    if (!agentOf(snapshot(), sized[1])) throw new AuthError(404, 'no_such_agent', `no agent ${sized[1]}`);
    const bridge = ctx.ptyBridge;
    if (!bridge) throw new AuthError(503, 'unavailable', 'this box cannot size a terminal', { retryable: true });
    const holder = `mobile:${who.deviceId}`;
    if (body) await bridge.holdSize(sized[1], holder, body.cols, body.rows);
    else bridge.releaseSize(sized[1], holder);
    return ack();
  }

  if (p && method === 'GET' && p[2] === 'screen') {
    const who = m.auth.authenticate(req, 'terminal.read');
    const linesArg = url.searchParams.get('lines');
    const n = linesArg === null ? 80 : /^[1-9][0-9]{0,2}$/.test(linesArg) ? Number(linesArg) : 0;
    if (n < 1 || n > SCREEN_LINES_MAX) throw new AuthError(400, 'bad_request', 'lines is 1 to 200');
    if (!agentOf(snapshot(), p[1])) throw new AuthError(404, 'no_such_agent', `no agent ${p[1]}`);
    // The tab this device holds (its full-screen terminal, 1.4): the screen its own stream painted, in colour (1.5),
    // through the same secrets filter. Else the plain screen with marks.
    let held = ctx.ptyBridge?.heldScreen?.(p[1], `mobile:${who.deviceId}`, n);
    if (held && Buffer.byteLength(held.text) > 1_000_000) held = null; // swarmbox-tabs reads 1 MiB at most
    let lines, styles, alt;
    if (held) {
      const styled = await tabs(['redact-styled'], `${held.text}\n`);
      ({ lines, styles } = styledLines(styled, n));
      alt = held.alt === true;
    } else {
      const screen = await tabs(['screen', p[1], '--lines', String(n)]);
      lines = screenLines(screen.text, n);
      alt = screen.alternate === true;
    }
    const sig = createHash('sha256')
      .update(`${alt ? 1 : 0}\n${lines.join('\n')}${styles ? `\n${JSON.stringify(styles)}` : ''}`)
      .digest('hex')
      .slice(0, 16);
    if (url.searchParams.get('since') === sig) {
      res.writeHead(304, { ...SECURITY_HEADERS, 'Cache-Control': 'no-store' });
      res.end();
      return true;
    }
    return send(200, { ...envelope(), agent_id: p[1], lines, sig, alt_screen: alt, ...(styles ? { styles } : {}) });
  }

  if (method === 'POST' && pathname === '/voice/transcribe') {
    const ctype = String(req.headers['content-type'] || '').split(';')[0].trim().toLowerCase();
    m.auth.authenticate(req, 'goal');
    if (!AUDIO_TYPES.has(ctype)) throw new AuthError(415, 'bad_content_type', 'a recording is audio/wav');
    const { raw } = await signed('goal', VOICE_BODY_LIMIT);
    if (raw.length === 0) throw new AuthError(400, 'bad_body', 'the recording is empty');
    hint(snapshot(), url.searchParams.get('agent_hint'));
    const { status, answer } = await forwardVoice(m.voice, raw, ctype, VOICE_TIMEOUT_MS, '/voice/audio?mode=preview');
    if (answer.state === 'nothing_heard') {
      const message = typeof answer.message === 'string' && answer.message.trim() ? answer.message.slice(0, 200) : 'Nothing heard.';
      return send(200, { ...envelope(), ok: false, text: '', confidence: 0, risky_hint: false, state: 'nothing_heard', message });
    }
    if (answer.ok === true && typeof answer.text === 'string') {
      const confNum = typeof answer.confidence === 'number' && Number.isFinite(answer.confidence)
        ? Math.max(0, Math.min(1, answer.confidence))
        : 0;
      const message = typeof answer.message === 'string' && answer.message.trim() ? answer.message.slice(0, 200) : null;
      return send(200, {
        ...envelope(),
        ok: true,
        text: answer.text,
        confidence: confNum,
        risky_hint: answer.risky_hint === true,
        state: 'transcribed',
        message,
      });
    }
    const code = typeof answer.error === 'string' && /^[a-z][a-z0-9_]*$/.test(answer.error) ? answer.error : 'voice_unavailable';
    const message = typeof answer.message === 'string' && answer.message.trim() ? answer.message.slice(0, 200) : 'the voice service failed';
    const st = status >= 400 && status < 600 ? status : 502;
    throw new AuthError(st, code, message, { retryable: st >= 500 });
  }

  if (method === 'POST' && pathname === '/voice/audio') {
    const ctype = String(req.headers['content-type'] || '').split(';')[0].trim().toLowerCase();
    m.auth.authenticate(req, 'goal');
    if (!AUDIO_TYPES.has(ctype)) throw new AuthError(415, 'bad_content_type', 'a recording is audio/wav');
    const { raw } = await signed('goal', VOICE_BODY_LIMIT);
    if (raw.length === 0) throw new AuthError(400, 'bad_body', 'the recording is empty');
    hint(snapshot(), url.searchParams.get('agent_hint'));
    const { status, answer } = await forwardVoice(m.voice, raw, ctype);
    if (typeof answer.state === 'string' && VOICE_STATES.has(answer.state)) {
      const message = typeof answer.message === 'string' && answer.message.trim() ? answer.message.slice(0, 200) : null;
      changed();
      return send(200, { ...envelope(), ok: answer.ok === true && answer.state === 'sent', state: answer.state, message });
    }
    const code = typeof answer.error === 'string' && /^[a-z][a-z0-9_]*$/.test(answer.error) ? answer.error : 'voice_unavailable';
    const message = typeof answer.message === 'string' && answer.message.trim() ? answer.message.slice(0, 200) : 'the voice service failed';
    const st = status >= 400 && status < 600 ? status : 502;
    throw new AuthError(st, code, message, { retryable: st >= 500 });
  }

  return false;
}
