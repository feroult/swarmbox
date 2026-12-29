// A box for the tests of the app: the real gateway, the real core and the real engine of the Chat with its fake agent, on sockets of their own, and
// telephones that use it with the code of the app. Only one in a process: the engine reads its folder once.
import { randomBytes } from 'node:crypto';
import { engine } from '../../box/tests/support/core/engine.mjs';
import { fakeTabs, serve } from '../../box/tests/support/core/kit.mjs';
import { until, world } from '../../box/tests/support/gateway/kit.mjs';
import { Door } from '../src/box/door.ts';
import { Box, pair } from '../src/box/model.ts';
import { newKey } from '../src/box/sign.ts';

export { assert, sleep } from '../../box/tests/support/gateway/kit.mjs';
export { until };
export const random = (n) => new Uint8Array(randomBytes(n));

export async function boxOf(t, dir) {
  const E = await engine(dir);
  const T = fakeTabs();
  t.after(() => E.end());
  const w = await world(t);
  w.now = Date.now;
  const held = new Set();
  const hold = () => w.door.on('connection', (s) => { held.add(s); s.on('close', () => held.delete(s)); });
  hold();
  /** It falls with all it had open, and is there again, at another port. */
  w.falls = () => { w.door.close(); for (const s of held) s.destroy(); };
  w.stands = async () => { await w.open(); hold(); w.base = `http://127.0.0.1:${w.port}`; };
  Object.defineProperty(w, 'at', { get: Date.now });
  const start = async () => { const s = await serve(t, dir, { env: E.env, tabs: T }); w.sockets.box = s.sock; return s; };
  w.core = await start();
  /** In one process a core that ended keeps the sockets it had: they are cut here, as they are when a process ends. */
  w.again = async () => { w.core.stop(); for (const s of held) s.destroy(); w.core = await start(); };
  w.engine = E;
  w.base = `http://127.0.0.1:${w.port}`;
  w.telephone = async ({ person = async () => true, ...more } = {}) => {
    const { secret, publicKey } = newKey(random);
    const door = new Door({ base: w.base, me: null, random, ...more });
    const { device, box } = await pair(door, { publicKey, name: 'Pocket', platform: 'ios' });
    door.me = { device: device.id, box, secret };
    const b = new Box({ door, person });
    t.after(() => b.close());
    return b;
  };
  return w;
}
