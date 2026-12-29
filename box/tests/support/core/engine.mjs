// The real Chat engine with the fake agent `demo` (tests/support/chat), on the socket where the core looks for it.
import fs from 'node:fs';
import { assert, until } from './kit.mjs';

/** `dir` as fake_world.mjs reads it: once in a process, before it is imported. */
export async function engine(dir) {
  process.env.WORLD = dir;
  const world = await import('../chat/fake_world.mjs');
  assert.equal(world.T, dir);
  fs.mkdirSync(`${dir}/run/chat`, { recursive: true });
  const bin = `${dir}/agents`;
  fs.writeFileSync(bin, `#!/bin/sh\necho '[{"id":"demo","label":"Demo","installed":true},{"id":"plain","label":"Plain","installed":false}]'\n`, { mode: 0o755 });
  const tabs = world.fakeTabs();
  const start = (o = {}) => world.boot({ sock: `${dir}/run/chat/engine.sock`, tabs, ...o });
  const E = { ...await start(), tabs, env: { ...world.world(), SWARMBOX_CORE_AGENTS_CMD: bin }, heard: world.heard };
  E.again = async (o) => { E.crash(); Object.assign(E, await start(o)); };
  E.end = async () => {
    const holders = [...E.engine.chats.keys()].map((id) => { try { return world.logOf(id)[0].v.holder; } catch (_) { return null; } }).filter(Boolean);
    for (const id of [...E.engine.chats.keys()]) await E.engine.call(id, 'close').catch(() => {});
    await until(async () => holders.every((pid) => { try { process.kill(pid, 0); return false; } catch (_) { return true; } }), 'the end of the agents');
    E.crash();
  };
  return E;
}
