// The real Chat engine with the fake agent `demo` (tests/support/chat), on the socket where the core looks for it.
import fs from 'node:fs';
import { agentsIn, until } from './kit.mjs';
import { boot, fakeTabs, heard, hold, logOf, release, world } from '../chat/fake_world.mjs';

export async function engine(dir, extraEnv = {}) {
  fs.mkdirSync(`${dir}/run/chat`, { recursive: true });
  const bin = agentsIn(dir, [{ id: 'demo', label: 'Demo', installed: true }, { id: 'plain', label: 'Plain', installed: false }]);
  const tabs = fakeTabs();
  const baseEnv = {
    SWARMBOX_TEST_FAKE_SLOW_MS: '0',
    SWARMBOX_TEST_FAKE_TOUR_MS: '0',
    SWARMBOX_TEST_FAKE_HOLD_FILE: `${dir}/agent/hold`,
    SWARMBOX_TEST_CHAT_TERM_MS: '20',
    SWARMBOX_TEST_CHAT_KILL_MS: '300',
    ...extraEnv,
  };
  const start = (o = {}) => boot({ dir, sock: `${dir}/run/chat/engine.sock`, tabs, ...o, env: { ...baseEnv, ...(o.env || {}) } });
  const E = {
    ...await start(),
    tabs,
    env: { ...world(baseEnv, dir), SWARMBOX_AGENTS_CMD: bin },
    heard: () => heard(dir),
    hold: () => hold(dir),
    release: () => release(dir),
  };
  E.again = async (o) => { E.crash(); Object.assign(E, await start(o)); };
  E.end = async () => {
    release(dir);
    const holders = [...E.engine.chats.keys()].flatMap((id) => { try { return logOf(id, dir).filter((l) => l.d === 'start').map((l) => l.v.holder); } catch (_) { return []; } }).filter(Boolean);
    for (const id of [...E.engine.chats.keys()]) await E.engine.call(id, 'close').catch(() => {});
    await until(async () => holders.every((pid) => { try { process.kill(pid, 0); return false; } catch (_) { return true; } }), 'the end of the agents');
    E.crash();
  };
  return E;
}
