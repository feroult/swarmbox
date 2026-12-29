// The addresses of box-v1 (contracts/box-v1/README.md) and what the core does at each.
import { badRequest, notFound } from '../api/refusal.mjs';
import { pageOf } from '../api/journal.mjs';
import { createServer as serverOf } from '../api/server.mjs';
import { numberIn } from '../api/words.mjs';

/** `core`: core.mjs. */
export function createServer(core, options) {
  const read = {
    '': () => core.hello(),
    sessions: (q) => core.list(q.get('page')),
    events: (q) => pageOf(core.journal, q),
  };
  const readOne = {
    '': (id) => core.session(id),
    conversation: (id, q) => core.conversation(id, q.get('before')),
    changes: async (id, q) => (await core.talk(id)).page(q.get('after'), q.has('wait_s') ? numberIn(q, 'wait_s', 60) * 1000 : 0),
  };
  // method and word -> [schema, what the core does]
  const change = {
    'POST messages': ['message', 'message'], 'POST answers': ['answer', 'answer'], 'POST actions': ['action', 'action'], 'PATCH ': ['session-settings', 'settings'],
  };

  async function answer({ method, parts: [kind = '', id = '', what = '', more = '', ...rest], query, body, headers }) {
    if ((method === 'GET' || method === 'HEAD') && kind === 'files' && id === 'raw' && ['home', 'box'].includes(what)) {
      const o = core.raw(what, [more, ...rest], { range: headers.range, download: query.get('download') === '1' });
      return method === 'HEAD' ? { ...o, stream: null } : o;
    }
    if (rest.length) throw notFound('address');
    if (method === 'GET') {
      if (!id && Object.hasOwn(read, kind)) return read[kind](query);
      if (kind === 'jobs' && !what) return id ? core.job(id) : core.jobs();
      if (core.hasGroup(kind) && !what) return core.group(kind, id, query);
      if (kind === 'sessions' && what === 'images' && more) return core.image(id, more);
      if (kind === 'sessions' && id && !more && Object.hasOwn(readOne, what)) return readOne[what](id, query);
      throw notFound('address');
    }
    if (method === 'POST' && kind === 'jobs' && what === 'actions' && !more) return core.act({ group: kind, id, body: await body('job-action') });
    if (method === 'POST' && core.hasGroup(kind) && id === 'actions' && !what) return core.act({ group: kind, id: null, body: await body('group-action') });
    const [schema, name] = (kind === 'sessions' && !more && (id ? change[`${method} ${what}`] : method === 'POST' ? ['session-open', 'open'] : null)) || [];
    if (!schema) throw notFound('address');
    return core.once({ name, session: id || null, body: await body(schema) });
  }

  const channels = {
    conversation: {
      open: (m) => core.talk(m.session_id),
      tell: (s) => (s.conversation ? { op: 'conversation', conversation: s.conversation } : s.changes.length ? { op: 'changes', changes: s.changes } : null),
    },
    screens: {
      open: async () => { await core.screens.whole(); return core.screens; },
      tell: (s) => (s.none ? null : { op: 'screens', whole: s.whole, screens: s.screens, gone: s.gone, front: s.front }),
    },
  };
  function sockets({ parts: [kind, id, what, more], query, req }) {
    if (kind === 'browser' && id === 'picture' && /^[A-Za-z0-9-]{8,64}$/.test(what || '') && more === undefined) return { joins: (o) => core.picture({ tab: what, ...o }) };
    if (kind !== 'sessions' || what !== 'terminal' || more !== undefined) return null;
    const mode = query.get('mode') || 'active';
    if (!['active', 'background', 'again'].includes(mode)) throw badRequest('mode is active, background or again');
    const word = (name, n) => (query.get(name) || '').slice(0, n);
    return core.terminal(id, { cols: query.get('cols'), rows: query.get('rows'), history: query.get('history'), client: word('client', 64), view: word('view', 80), mode }, req);
  }
  return serverOf({ answer, sockets, journal: core.journal, channels, ...options, listening: { here: core.here, ...options.listening } });
}
