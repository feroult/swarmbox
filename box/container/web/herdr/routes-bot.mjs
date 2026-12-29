// What a page asks of the bot its panel shows (/api/bot/*): each one is a request of bots-v1 (bots-link.mjs), and answers when the snapshot shows it.
// The bodies are the page's own; a refusal keeps a code the page has words for.
import fs from 'node:fs';
import { resolveAgentLocale } from './agent-language.mjs';
import { BotRefusal, botsOf } from './bots-link.mjs';
import { HOME, writeActiveTab } from './hc-client.mjs';
import { ApiError, readBody, sendJson } from './http-utils.mjs';

const LANGUAGE = /^[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$/;
const THREAD = /^[a-z0-9][a-z0-9_-]{0,31}$/;
const WORD = /^[A-Za-z0-9][A-Za-z0-9_.:@-]{0,63}$/;
const oneLine = (v, most) => (typeof v === 'string' ? v.replace(/\s+/g, ' ').trim().slice(0, most).trim() : '');
const need = (ok, code, message) => { if (!ok) throw new ApiError(400, code, message); };
const idOf = (v, shape, what) => { const s = typeof v === 'string' ? v.trim() : ''; need(shape.test(s), 'bad_arg', `${what} is required`); return encodeURIComponent(s); };

/** A folder of the box as the contract says it: under the home, or from the root of the box. */
export const placeOf = (dir, home = HOME) => (dir === home || dir.startsWith(`${home}/`) ? { root: 'home', path: dir.slice(home.length + 1) } : { root: 'box', path: dir.replace(/^\/+/, '') });

/** A button of the page names what it asks for; the box's language for agents wins over the browser's. */
export function messageOf(body, locale = null) {
  const label = body.source === 'ui' ? oneLine(body.label, 200) : '';
  const language = [locale, body.lang].find((l) => typeof l === 'string' && LANGUAGE.test(l)) || null;
  return { text: String(body.goal || '').trim(), spoken: body.source === 'voice', command: label ? { label, language } : null };
}

// address -> [the code of a refusal the page has no better words for, what it asks]
const ASKS = {
  goal: ['bot_goal_failed', async ({ bots, body, thread }) => {
    const message = messageOf(body, resolveAgentLocale());
    need(message.text, 'empty_goal', 'goal cannot be empty');
    if (body.terminal) writeActiveTab(String(body.terminal), { by: 'studio', reason: 'goal' });
    return { goal_id: (await bots.ask('POST', `/threads/${thread()}/messages`, message)).turn_id };
  }],
  approve: ['approve_failed', decide('allow')],
  veto: ['veto_failed', decide('deny')],
  answer: ['answer_failed', async ({ bots, body }) => {
    const text = String(body.answer || '').trim().slice(0, 1000);
    need(text, 'empty_answer', 'the answer is empty');
    await bots.ask('POST', '/answers', { ask_id: decodeURIComponent(idOf(body.id, WORD, 'the id of the question')), text });
  }],
  stop: ['stop_failed', async ({ bots, body, thread }) => {
    await bots.ask('POST', `/threads/${thread()}/actions`, { action: 'stop', turn_id: body.goal_id ? decodeURIComponent(idOf(body.goal_id, WORD, 'goal_id')) : null });
  }],
  new: ['bot_goal_failed', async ({ bots, thread }) => { await bots.ask('POST', `/threads/${thread()}/actions`, { action: 'clear' }); }],
  automation: ['automation_failed', async ({ bots, body }) => {
    need(['pause', 'resume', 'cancel', 'restore'].includes(body.action), 'bad_arg', 'action is pause, resume, cancel or restore');
    await bots.ask('POST', `/routines/${idOf(body.id, WORD, 'id')}`, { action: body.action });
  }],
  note: ['note_failed', async ({ bots, body }) => {
    need(body.action === 'delete', 'bad_arg', 'action is delete');
    await bots.ask('POST', `/memory/${idOf(body.name, WORD, 'name')}`, { action: 'remove' });
  }],
  sessions: ['session_create_failed', async ({ bots, body, panel }) => {
    const name = oneLine(body.name, 40);
    need(name, 'bad_arg', 'session name is required');
    const { thread_id: id } = await bots.ask('POST', '/threads', { name, scope: scopeOf(body.scope), autonomy: autonomyOf(body.autonomy) });
    return { session: { id }, sysop: panel() };
  }],
  connect: ['connect_failed', async ({ bots, body, panel }) => {
    const action = { disconnect: 'forget' }[body.action] || body.action;
    need(['start', 'cancel', 'forget', 'code'].includes(action), 'bad_action', 'action is start, code, cancel or disconnect');
    const code = typeof body.code === 'string' ? body.code.trim() : '';
    need(action !== 'code' || (code && code.length <= 512 && !/[\u0000-\u001f\u007f]/.test(code)), 'bad_code', 'that is not a code');
    try {
      await bots.ask('POST', '/login', action === 'code' ? { action, code } : { action });
    } catch (err) {
      if (action !== 'cancel' || err.code !== 'not_waiting') throw err; // it is over already, which is what was asked
    }
    return { login: panel().login };
  }],
  'context/rewrite': ['no_repo', async ({ bots, body }) => {
    const tab = String(body.tab || '');
    await bots.ask('POST', `/repositories/${idOf(body.key, WORD, 'key')}`, { action: 'rewrite', tab: WORD.test(tab) ? tab : null });
  }],
};

const scopeOf = (v) => { const s = oneLine(v, 240); return s && s !== 'all' ? s : null; };
const autonomyOf = (v) => { const s = oneLine(v, 64); return s && s !== 'inherit' ? s : null; };

function decide(decision) {
  return async ({ bots, body }) => {
    const waits = body.id || (bots.panel().pending || {}).id;
    if (!waits) throw new ApiError(409, 'approval_expired', 'nothing is waiting');
    await bots.ask('POST', '/answers', { ask_id: decodeURIComponent(idOf(waits, WORD, 'id')), decision });
  };
}

const ONE_THREAD = {
  archive: async (bots, id, body) => bots.ask('POST', `/threads/${id}/actions`, { action: body.archived === false ? 'unarchive' : 'archive' }),
  update: async (bots, id, body) => bots.ask('PATCH', `/threads/${id}`, {
    ...(oneLine(body.name, 40) ? { name: oneLine(body.name, 40) } : {}), ...(body.scope === undefined ? {} : { scope: scopeOf(body.scope) }), ...(body.autonomy === undefined ? {} : { autonomy: autonomyOf(body.autonomy) }),
  }),
};

/** The refusal in the page's words: `fallback` with what the service said, but for what has a meaning of its own on every address. */
function refusalOf(err, fallback, installed) {
  if (!(err instanceof BotRefusal)) return err;
  const as = (status, code) => new ApiError(status, code, err.message);
  if (err.code === 'already_answered') return as(409, fallback === 'answer_failed' ? fallback : 'approval_expired');
  if (err.status === 503) return as(503, installed ? 'bot_unavailable' : 'bot_not_installed');
  if (err.code === 'not_waiting' && fallback === 'connect_failed') return as(409, 'connect_not_waiting');
  return as(err.status, fallback);
}

export async function handleBotRoutes(req, res, url, pathname, { hc, hub }) {
  if (!pathname.startsWith('/api/bot/')) return false;
  const where = pathname.slice('/api/bot/'.length);
  const bots = botsOf(hc);
  const panel = () => bots.panel(hc.listSnapshot());
  const tell = () => hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));

  if (req.method === 'GET') {
    const q = url.searchParams;
    if (where === 'context') {
      try {
        const [tab, key] = [q.get('tab') || '', q.get('key') || ''];
        const got = await bots.read(`/repositories?${new URLSearchParams(tab ? { tab } : { id: key })}`);
        sendJson(res, 200, { ok: true, ...got });
      } catch (err) { throw err instanceof BotRefusal && err.status !== 503 ? new ApiError(404, 'no_context', 'no repository context for that') : refusalOf(err, 'no_context', true); }
      return true;
    }
    // How far the digest is from a folder's commit (the New agent box says whether the session waits for a new one)
    if (where === 'context/check') {
      const cwd = q.get('cwd') || '';
      need(cwd.startsWith('/') && fs.existsSync(cwd), 'bad_arg', 'an absolute folder is required');
      try {
        const o = await bots.read(`/repositories/check?${new URLSearchParams(placeOf(cwd))}`);
        sendJson(res, 200, { ok: true, need: o.need, wait: o.waits, changes: o.changed_files, at: o.written_at ? Date.parse(o.written_at) : 0 });
      } catch (err) {
        if (!(err instanceof BotRefusal)) throw err;
        sendJson(res, 200, { ok: false });
      }
      return true;
    }
    return false;
  }
  if (req.method !== 'POST') return false;

  const one = where.match(/^sessions\/([^/]+)\/(archive|update)$/);
  const [fallback, does] = one ? ['session_update_failed'] : (Object.hasOwn(ASKS, where) && ASKS[where]) || [];
  if (!fallback) return false;
  const body = (await readBody(req)) || {};
  // the conversation the page shows; the first one when it names none
  const named = String(body.session || '').trim().toLowerCase();
  const thread = () => (THREAD.test(named) && named !== 'default' ? named : (panel().sessions[0] || {}).id || 'default');
  let more;
  try {
    more = one ? { session: { id: (await ONE_THREAD[one[2]](bots, idOf(decodeURIComponent(one[1]), THREAD, 'session'), body)).thread_id }, sysop: panel() } : await does({ bots, body, thread, panel });
  } catch (err) {
    throw Object.assign(refusalOf(err, fallback, panel().bot.installed), where === 'connect' ? { more: { login: panel().login } } : {});
  }
  tell();
  sendJson(res, 200, { ok: true, ...more });
  return true;
}
