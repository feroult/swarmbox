// The box asked by a page: the groups of its core (contracts/box-v1, "Administration") and its bots (contracts/bots-v1), at the Studio's own address.
//
//   readGroup('stacks')                       what a group shows; { view, query } for one of its views
//   actGroup('browser', 'start')              { result } or { job } of an action
//   startJob('addons', 'install', 'voice')    the job of an action that takes long, or why there is none
//
// A refusal is an Error with the words for the person and `data`: { error, message } as errorText takes it. A core that is starting again is asked
// again for a while: a change keeps its name (`request.id`), so it is done once.

import { boxFetch, boxNow } from './box-call.js';
import { backgroundFetch } from './background.js';
import { errorText, t } from './i18n.js';

const AWAY_MS = 1000;
const PATIENCE = 12;

const LETTERS = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
/** The name of one thing a person asked: it is done once, however often it is sent. */
export const newRequest = () => ({ id: `req_${[...crypto.getRandomValues(new Uint8Array(26))].map((b) => LETTERS[b & 31]).join('')}`, author: { client: 'studio', device: null, actor: null } });

export class BoxRefusal extends Error {
  constructor(status, data, fallback) {
    super(errorText(data, fallback || (status ? `HTTP ${status}` : t('settings.network_error'))));
    Object.assign(this, { status, data });
  }
}
const problemOf = (body) => (body && body.error && body.error.code ? { error: body.error.code, message: body.error.message || '', ...(body.error.fields || {}) } : {});

/** One call of a block's API: the body of its answer. `background`: a timer asks; `now`: at once or not at all (box-call.js); `direct`: whatever is known of the connection; `by`:
 *  the page's own way to ask, for one that is not the Studio (page-box.js); `patience`: how many times a block that is starting is asked again; `what`: its words on
 *  the connection card, and `setting`: it is saved in Settings (box-call.js). */
export async function api(method, url, body, { background = false, now = false, direct = false, fallback = '', lane, what, setting, keepalive, by, patience = PATIENCE } = {}) {
  const init = body === undefined ? { cache: 'no-store' }
    : { method, headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ request: newRequest(), ...body }), lane, what, setting, keepalive };
  const send = by || (background ? backgroundFetch : now ? boxNow : direct ? fetch : boxFetch);
  for (let left = background || now || direct ? 0 : patience; ; left -= 1) {
    let r;
    try { r = await send(url, init); } catch (_) { throw new BoxRefusal(0, { message: t('settings.network_error') }); }
    const o = await r.json().catch(() => null);
    if (r.ok && o) return o;
    const data = o && typeof o.error === 'string' ? o : problemOf(o); // a cancelled call is worded by box-call.js
    if (data.error !== 'unavailable' || left <= 0) throw new BoxRefusal(r.status, data, fallback);
    await new Promise((done) => { setTimeout(done, AWAY_MS); });
  }
}

const words = (query) => { const q = new URLSearchParams(Object.entries(query || {}).filter(([, v]) => v !== undefined && v !== '')).toString(); return q ? `?${q}` : ''; };

export async function readGroup(group, { view = '', query, ...options } = {}) {
  return (await api('GET', `/box/v1/${group}${view ? `/${view}` : ''}${words(query)}`, undefined, options)).state;
}

/** The actions on one thing go one after the other. */
export function actGroup(group, action, target = '', args = {}, options = {}) {
  return api('POST', `/box/v1/${group}/actions`, { action, target: target || null, args }, { lane: `${group} ${target}`, ...options });
}

/** { job } when it runs (`busy`: one of its kind ran already, and this is that one), else { error: { error, message } }. */
export async function startJob(group, action, target = '', args = {}) {
  try { return { job: (await actGroup(group, action, target, args)).job, busy: false }; } catch (err) {
    if (err.data && err.data.error === 'job_busy' && err.data.job) {
      const job = await api('GET', `/box/v1/jobs/${err.data.job}`).catch(() => null);
      if (job) return { job, busy: true };
    }
    if (err.data) return { error: err.data, status: err.status };
    throw err;
  }
}

/** What a setting of the box is now. */
export const readSetting = async (id) => ((await readGroup('settings', { background: true })).items.find((i) => i.id === id) || {}).value;
/** A line of the page in the box's own log, for who looks for what went wrong on a device that is far away. It is not waited for. */
export const trace = (kind, entries) => { actGroup('traces', 'write', kind, { entries }, { background: true, keepalive: true }).catch(() => {}); };
