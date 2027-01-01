// The real core, with the real Chat engine and a fake agent, and the bridge between it and the T3 of kit.mjs: the world of test_t3_box.mjs and
// test_t3_fall.mjs, one for a file.
import { after } from 'node:test';
import { engine } from '../core/engine.mjs';
import { fakeTabs, opening, programs, serve as coreOn } from '../core/kit.mjs';
import { serve, tempDir } from './kit.mjs';

/** `before(api)`: what happens in the box before T3 is there. `programs`: those of the box it has, as shell. */
export async function boxAndT3(before = async () => {}, { times, direct = false, programs: own = {}, env = {} } = {}) {
  const ends = [];
  const dir = tempDir({ after: (f) => ends.push(f) });
  after(async () => { for (const f of ends) await f(); });
  const E = await engine(dir);
  ends.unshift(E.end);
  const C = await coreOn({ after: (f) => ends.unshift(f) }, dir, { env: { ...E.env, ...(Object.keys(own).length ? programs(dir, own).env : {}), ...env }, tabs: fakeTabs() });
  const { api } = C;
  await before(api);
  const W = await serve({ after: (f) => ends.unshift(f) }, dir, { core: C.sock, home: C.home, times, direct });
  return {
    C, E, W, api, t3: W.t3,
    open: async (text, more) => (await api.post('/v1/sessions', opening({ mode: 'default', message: { text, images: [] }, ...more }))).session,
    said: async (id) => (await api.get(`/v1/sessions/${id}/conversation`)).items.filter((i) => i.type === 'user').map((i) => i.text),
    sessions: async () => (await api.get('/v1/sessions')).sessions.filter((s) => s.state !== 'closed'),
    begin: (more) => W.t3.thread({ model: 'demo', cwd: C.home, ...more }),
  };
}
