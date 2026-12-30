// The real Chat engine with the fake agent `demo` (tests/support/chat), on the socket where the core looks for it.
import fs from 'node:fs';
import { agentsIn, assert, until } from './kit.mjs';

/** `dir` as fake_world.mjs reads it: once in a process, before it is imported. */
export async function engine(dir) {
  process.env.WORLD = dir;
  const world = await import('../chat/fake_world.mjs');
  assert.equal(world.T, dir);
  fs.mkdirSync(`${dir}/run/chat`, { recursive: true });
  const bin = agentsIn(dir, [{ id: 'demo', label: 'Demo', installed: true }, { id: 'plain', label: 'Plain', installed: false }]);
  const tabs = world.fakeTabs();
  const start = (o = {}) => world.boot({ sock: `${dir}/run/chat/engine.sock`, tabs, ...o });
  const E = { ...await start(), tabs, env: { ...world.world(), SWARMBOX_AGENTS_CMD: bin }, heard: world.heard };
  E.again = async (o) => { E.crash(); Object.assign(E, await start(o)); };
  E.end = async () => {
    const holders = [...E.engine.chats.keys()].flatMap((id) => { try { return world.logOf(id).filter((l) => l.d === 'start').map((l) => l.v.holder); } catch (_) { return []; } }).filter(Boolean);
    for (const id of [...E.engine.chats.keys()]) await E.engine.call(id, 'close').catch(() => {});
    await until(async () => holders.every((pid) => { try { process.kill(pid, 0); return false; } catch (_) { return true; } }), 'the end of the agents');
    E.crash();
  };
  return E;
}
