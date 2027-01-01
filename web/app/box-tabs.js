// What a person does with the sessions of the box (contracts/box-v1), by the address the page shows them at (t3, c1). Each one is over when the page's
// picture shows it (feed.js). A refusal is a BoxRefusal with the words for the person (box-api.js).
import { BoxRefusal, actGroup, api, readGroup } from './box-api.js';
import { placeOf } from './box-rows.js';
import { theFeed } from './feed.js';
import { STUDIO_CLIENT_ID, state } from './state.js';
import { t } from './i18n.js';

const NAMED_MS = 4000;  // the box names a new terminal within one look at them
const THERE_MS = 6000;  // and a session it opened is on the screen
const STEP_MS = 40;
const KEYS = { esc: '{Esc}', tab: '{Tab}', enter: '{Enter}', up: '{Up}', down: '{Down}', left: '{Left}', right: '{Right}', 'ctrl+c': '{C-c}' };

async function until(look, ms) {
  for (const end = Date.now() + ms; ;) {
    const v = look();
    if (v || Date.now() > end) return v || null;
    await new Promise((ok) => { setTimeout(ok, STEP_MS); });
  }
}
const gone = () => new BoxRefusal(404, { error: 'no_such_tab' });

/** The session at an address, also of a terminal the box is just naming. */
export async function sessionOf(address) {
  const screens = () => theFeed().facts.screens;
  if (!screens().has(address)) throw gone();
  const id = await until(() => (screens().get(address) || { session: 'gone' }).session, NAMED_MS);
  if (!id) throw new BoxRefusal(503, { error: 'unavailable' });
  if (id === 'gone') throw gone();
  return id;
}
/** Where a session is on the screen once it left `from`, or ''. */
const movedTo = async (id, from) => (await until(() => [...theFeed().facts.screens.values()].find((s) => s.session === id && s.tab !== from), THERE_MS) || {}).tab || '';
const addressOf = (id) => until(() => ([...theFeed().facts.screens.values()].find((s) => s.session === id) || {}).tab, THERE_MS);

/** A change of a session (`/ID/messages`, `/ID/answers`...): what the box answered. */
export const change = (method, url, body, options) => api(method, `/box/v1/sessions${url}`, body, options).then((o) => { if (o.session) theFeed().knows(o.session); return o; });
const act = (id, action, more = {}, options = {}) => change('POST', `/${id}/actions`, { action, ...more }, options);

/** Who works where an agent would begin, and what the box does about it: ask, auto or off. */
const others = (cwd) => readGroup('repositories', { view: 'check', query: { path: cwd } }).catch(() => null); // a folder that cannot be looked at is told by what opens it

async function begin({ agent, cwd, view = 'terminal', apart = false, resume = null, context = true, title = null, keep = true }) {
  const { session } = await change('POST', '', {
    agent, view, folder: placeOf(cwd, theFeed().facts.home), worktree: apart ? { base: null } : null, mode: null, model: null, title, resume, context, keep, message: null,
  }, { what: t('chrome.call_new_tab'), lane: '' });
  return { address: await addressOf(session.id), session, worktree: apart ? session.worktree : null };
}

/**
 * A shell, or an agent (`agent`; else the default one). `where`: 'new' for a worktree of its own, 'same' for the folder as it is; left out, the setting
 * of the box says what is done when somebody works there already. `begun({ agent, cwd, apart, view })`: an agent is being opened, nothing more is asked. { address, session, worktree } or, when the person is to choose, { collision }.
 */
export async function openTab({ kind, agent, cwd, where = '', context, view }, begun = () => {}) {
  const dir = cwd || theFeed().facts.home;
  if (kind !== 'agent') return begin({ agent: null, cwd: dir });
  const who = agent || state.agentReg.defaultAgent;
  if (!who) throw new BoxRefusal(409, { error: 'no_agent' });
  let apart = where === 'new';
  if (!where) {
    const o = await others(dir);
    if (o && o.here.length && o.when === 'ask') return { collision: o, agent: who, cwd: dir };
    apart = Boolean(o && o.here.length && o.when === 'auto');
  }
  begun({ agent: who, cwd: dir, apart, view });
  return begin({ agent: who, cwd: dir, apart, context, view });
}

/** The default agent goes on in a worktree nobody is in. */
export const openWorktree = (cwd) => begin({ agent: state.agentReg.defaultAgent || null, cwd, resume: state.agentReg.defaultAgent ? 'last' : null });

/** A parked session at work again. `where` as in openTab: 'new' leaves it parked, and its agent begins anew in a worktree of its own. */
export async function resumeParked(id, where = '') {
  const s = state.parked.find((x) => x.id === id);
  if (s && s.agent !== 'shell' && where !== 'same') {
    const o = where === 'new' || s.missing_cwd ? null : await others(s.cwd);
    if (where === 'new' || (o && o.here.length && o.when === 'auto')) return begin({ agent: s.agent, cwd: s.cwd, apart: true, title: s.title });
    if (o && o.here.length && o.when === 'ask') return { collision: o };
  }
  await act(id, 'resume');
  return { address: await addressOf(id), worktree: null };
}

export const forgetParked = (id) => act(id, 'close');
export const renameTab = async (address, title) => change('PATCH', `/${await sessionOf(address)}`, { title: title.slice(0, 120) }, { what: t('chrome.call_rename') });
export const parkTab = async (address) => act(await sessionOf(address), 'park', {}, { what: t('chrome.call_close_tab') });

/** Closes it, and an empty worktree goes with the last session in it. */
export async function closeTab(address) {
  const id = await sessionOf(address).catch((err) => { if (err.data && err.data.error === 'no_such_tab') return null; throw err; });
  if (!id) return;
  const { worktree } = theFeed().facts.screens.get(address) || {};
  const close = () => act(id, 'close', {}, { what: t('chrome.call_close_tab') }).catch((err) => { if (!err.data || err.data.error !== 'not_found') throw err; });
  if (!worktree) { await close(); return; }
  await theFeed().closing(worktree.path, async () => {
    await close();
    await actGroup('worktrees', 'tidy', worktree.path).catch(() => {}); // it stays, and the list shows it
  });
}

/** The same conversation in the other view: where it is then. */
async function move(address, action) {
  const id = await sessionOf(address);
  await act(id, action);
  return movedTo(id, address);
}
export const toChat = (address) => move(address, 'to_chat');
export const toTerminal = (address) => move(address, 'to_terminal');

/** A message for the agent there. */
export const sendTo = async (address, text) => change('POST', `/${await sessionOf(address)}/messages`, { content: { text, images: [] }, when: 'now' });
/** Keys mean something only now: they are not kept for a box that is away. */
export const pressKey = async (address, key) => actGroup('screens', 'keys', await sessionOf(address), { text: KEYS[key] || key }, { now: true });
/** The page shows it, so the box has it in front: who sends a key or a voice with no address means this one. */
export const bringForward = async (address) => actGroup('screens', 'focus', await sessionOf(address), { by: STUDIO_CLIENT_ID }, { now: true });

/** What the person asked there, oldest first: [{ text, at, src, id }]. */
export async function askedAt(address) {
  const { requests } = await readGroup('screens', { view: 'asked', query: { session: await sessionOf(address) } });
  return requests.map((r) => ({ text: r.text, at: Date.parse(r.at), src: r.by === 'program' ? 'sysop' : 'terminal', ...(r.item_id ? { id: r.item_id } : {}) }));
}
export const linksAt = async (address) => (await readGroup('screens', { view: 'links', query: { session: await sessionOf(address) }, now: true })).links;
/** The session at an address, or ''. */
export const sessionAt = (address) => (theFeed().facts.screens.get(address) || {}).session || '';
