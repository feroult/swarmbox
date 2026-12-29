// The addresses of bots-v1 (contracts/bots-v1/README.md) and what the service does at each.
import { pageOf } from '../api/journal.mjs';
import { badRequest, notFound } from '../api/refusal.mjs';
import { createServer as serverOf } from '../api/server.mjs';

const THREAD = /^[a-z0-9][a-z0-9_-]{0,31}$/;
const COMMIT = /^[0-9a-f]{40}([0-9a-f]{24})?$/;
const WORD = /^[A-Za-z0-9][A-Za-z0-9_.:@-]{0,63}$/;

// what is changed -> [method, schema, the block it belongs to, its name in the engine]
const OF_BOT = { answers: ['POST', 'answer', 'approvals', 'answer'], settings: ['PATCH', 'settings-change', 'settings', 'settings'], login: ['POST', 'login-action', 'login', 'login'], threads: ['POST', 'thread-open', 'conversation', 'open'] };
const OF_ONE = { threads: ['PATCH', 'thread-settings', 'conversation', 'thread'], routines: ['POST', 'routine-action', 'routines', 'routine'], memory: ['POST', 'note-action', 'memory', 'note'],
  repositories: ['POST', 'repository-action', 'repositories', 'repository'], summaries: ['POST', 'summary-action', 'summaries', 'summary'] };
const OF_THREAD = { messages: ['POST', 'message', 'conversation', 'message'], actions: ['POST', 'action', 'conversation', 'action'] };

/** `bots`: bots.mjs. */
export function createServer(bots, options) {
  function read([kind = '', id, what, name, rest], q) {
    if (rest !== undefined) throw notFound('address');
    if (!kind) return bots.hello();
    if (kind === 'events' && !id) return pageOf(bots.journal, q);
    if (kind === 'contexts' && !id) {
      if (!COMMIT.test(q.get('commit') || '')) throw badRequest('commit says which text');
      return bots.contexts.now(q.get('commit'));
    }
    if (kind !== 'bots' || !id) throw notFound('address');
    if (!what) return bots.view(id);
    if (what === 'memory' && name && THREAD.test(name)) return bots.note(id, name);
    if (what === 'repositories' && !name) {
      const [key, tab] = [q.get('id') || '', q.get('tab') || ''];
      if (tab ? !WORD.test(tab) : !/^[0-9a-f]{16}$/.test(key)) throw badRequest('id or tab says which text');
      return bots.repositoryText(id, { id: key, tab });
    }
    if (what === 'repositories' && name === 'check') {
      const place = { root: q.get('root'), path: q.get('path') || '' };
      if (!['home', 'box'].includes(place.root) || place.path.startsWith('/') || place.path.split('/').includes('..')) throw badRequest('root and path say which folder');
      return bots.repositoryCheck(id, place);
    }
    throw notFound('address');
  }

  async function answer({ method, parts, query, body }) {
    if (method === 'GET') return read(parts, query);
    if (!parts.length && method === 'PATCH') return bots.setMain(await body('main'));
    const [kind, id, what, name, more, rest] = parts;
    if (kind === 'contexts' && method === 'POST' && what === undefined && [undefined, 'began'].includes(id)) return id ? bots.contexts.began(await body('context-began')) : bots.contexts.ask(await body('context-ask'));
    const [how, schema, block, does] = (kind === 'bots' && id && rest === undefined
      && (more ? what === 'threads' && Object.hasOwn(OF_THREAD, more) && OF_THREAD[more] : name ? Object.hasOwn(OF_ONE, what) && OF_ONE[what] : Object.hasOwn(OF_BOT, what || '') && OF_BOT[what])) || [];
    if (how !== method || (name && !WORD.test(name))) throw notFound('address');
    return bots.change(id, block, does, name || null, await body(schema));
  }

  const channels = {
    bot: { open: (m) => bots.follow(m.bot_id), tell: (s) => (s.view ? { op: 'view', view: s.view } : s.changes.length ? { op: 'changes', changes: s.changes } : null) },
    live: { open: (m) => bots.live(m.bot_id), tell: (s) => s.live && { op: 'live', ...s.live } },
  };
  return serverOf({ answer, journal: bots.journal, channels, ...options });
}
