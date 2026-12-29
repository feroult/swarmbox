// The Chat engine in memory: its answers come exactly when a test wants them.
export function fakeChats(agents = [{ id: 'demo' }]) {
  const no = (code) => { throw Object.assign(new Error(code), { code, status: 404 }); };
  const e = {
    here: true, list: [], posts: [], on: {}, fails: null,
    follow(f) { e.told = f; }, stop() {},
    async get(where) {
      if (e.fails) throw e.fails;
      if (where === 'agents') return { agents: agents.map((a) => ({ can: {}, ...a })) };
      if (where.startsWith('chats?') || where === 'chats') return { chats: e.list };
      const asked = e.list.find((c) => where === `chats/${c.id}/prompts`);
      if (asked) return { prompts: asked.prompts || [] };
      const chat = e.list.find((c) => where.startsWith(`chats/${c.id}/`));
      return chat ? { chat: { ...chat, facts: undefined }, facts: chat.facts || [], boot: 'b', n: 0 } : no('no_such_chat');
    },
    /** `on[WORD]`: what it does with a call whose address ends so. */
    async post(where, body = {}) { e.posts.push([where, body]); return (e.on[where.split('/').at(-1)] || (() => ({})))(body); },
    /** `facts`: what happened in it since the core looked last. */
    chat(more) { const c = { id: `c${e.list.length + 1}`, agent: 'demo', cwd: '/', place: 'chat', status: 'idle', proc: true, asks: [], fact: '', title: '', labels: {}, created: Date.now() + 1000, ...more }; e.list.push(c); return c; },
  };
  return e;
}
