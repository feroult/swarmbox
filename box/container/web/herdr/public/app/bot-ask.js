// What a person asks of the bot the panel shows (contracts/bots-v1), each in the words of the page's buttons. All of them are over when the panel shows
// what they did, and a refusal is a BoxRefusal with the page's own words for it.
import { BoxRefusal } from './box-api.js';
import { placeOf } from './box-rows.js';
import { bringForward } from './box-tabs.js';
import { theFeed } from './feed.js';
import { state } from './state.js';
import { t } from './i18n.js';

const LANGUAGE = /^[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$/;
const oneLine = (v, most) => String(v || '').replace(/\s+/g, ' ').trim().slice(0, most).trim();
const bots = () => theFeed().bots;

/** The panel as it is now. */
export const panelNow = () => bots().panel(state.terminals, state.serverHomeDir);

/** What was refused, as the page says it: `fallback` for all that has no meaning of its own. */
function refusalOf(err, fallback) {
  if (!(err instanceof BoxRefusal) || !err.data) return err;
  const { error: code, message } = err.data;
  const as = (word) => new BoxRefusal(err.status, { error: word, message });
  if (!code || code.startsWith('action_')) return err; // no answer, or let go by the person
  if (code === 'already_answered') return as(fallback === 'answer_failed' ? fallback : 'approval_expired');
  if (err.status === 503) return as(panelNow().bot.installed ? 'bot_unavailable' : 'bot_not_installed');
  if (code === 'not_waiting' && fallback === 'connect_failed') return as('connect_not_waiting');
  return as(fallback);
}
const ask = (fallback, method, where, body, what) => bots().ask(method, where, body, what ? { what: t(what) } : {}).catch((err) => { throw refusalOf(err, fallback); });
const refuse = (error, status = 400) => { throw new BoxRefusal(status, { error }); };

/** The conversation `id`, or the one it opens with. */
const thread = (id) => encodeURIComponent(id && id !== 'default' ? id : ((panelNow().sessions || [])[0] || {}).id || 'default');

/** `spoken`: said, not written; `label` and `language`: a button of the page asked, and in which language its words are. */
export async function sayToBot(text, { session = '', spoken = false, label = '', language = '' } = {}) {
  if (!text.trim()) refuse('empty_goal');
  if (state.activeId) await bringForward(state.activeId).catch(() => {}); // "this tab" is the one before the person
  const command = oneLine(label, 200) ? { label: oneLine(label, 200), language: LANGUAGE.test(language || '') ? language : null } : null;
  return ask('bot_goal_failed', 'POST', `/threads/${thread(session)}/messages`, { text: text.trim(), spoken, command }, 'chrome.call_goal');
}
export const answerBot = (id, text) => ask('answer_failed', 'POST', '/answers', { ask_id: id, text: text.trim().slice(0, 1000) }, 'chrome.call_answer');
export const decideForBot = (id, allow) => ask(allow ? 'approve_failed' : 'veto_failed', 'POST', '/answers', { ask_id: id, decision: allow ? 'allow' : 'deny' }, 'chrome.call_answer');
export const stopTurn = (id, session) => ask('stop_failed', 'POST', `/threads/${thread(session)}/actions`, { action: 'stop', turn_id: id });
export const clearThread = (session) => ask('session_update_failed', 'POST', `/threads/${thread(session)}/actions`, { action: 'clear' });
export const newThread = (name, scope, autonomy) => ask('session_create_failed', 'POST', '/threads', {
  name: oneLine(name, 40), scope: scope && scope !== 'all' ? oneLine(scope, 240) : null, autonomy: autonomy && autonomy !== 'inherit' ? autonomy : null,
}).then((o) => o.thread_id);
export const archiveThread = (id, archived) => ask('session_update_failed', 'POST', `/threads/${thread(id)}/actions`, { action: archived ? 'archive' : 'unarchive' });
/** pause, resume, cancel or restore. */
export const changeRoutine = (id, action) => ask('automation_failed', 'POST', `/routines/${encodeURIComponent(id)}`, { action });
export const forgetNote = (name) => ask('note_failed', 'POST', `/memory/${encodeURIComponent(name)}`, { action: 'remove' });

/** Its login: start, code, cancel or forget. The login as it is then. */
export async function botLogin(action, code) {
  try { await ask('connect_failed', 'POST', '/login', action === 'code' ? { action, code } : { action }); } catch (err) {
    if (action !== 'cancel' || err.data?.error !== 'connect_not_waiting') throw err; // it is over already, which is what was asked
  }
  return panelNow().login;
}

export const rewriteRepository = (key, tab) => ask('no_repo', 'POST', `/repositories/${encodeURIComponent(key)}`, { action: 'rewrite', tab: tab || null });
/** What it wrote of a repository, or gave to the session of a tab; null when there is none. */
export const repositoryText = (tab, key) => bots().read(`/repositories?${new URLSearchParams(tab ? { tab } : { id: key })}`).catch(() => null);
/** How far that is from the folder as it is now. */
export async function repositoryCheck(cwd) {
  const o = await bots().read(`/repositories/check?${new URLSearchParams(placeOf(cwd, state.serverHomeDir))}`);
  return { need: o.need, wait: o.waits, changes: o.changed_files, at: o.written_at ? Date.parse(o.written_at) : 0 };
}
