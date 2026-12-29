// What the gateway itself answers (contracts/gateway-v1): who you are here, and the paired devices.
import { Once } from '../api/once.mjs';
import { Refusal, notFound } from '../api/refusal.mjs';
import { Requests } from '../api/requests.mjs';
import { time } from '../api/words.mjs';

const VERSION = '1.0';
const BLOCKS = ['box', 'bots', 'voice'];
const forbidden = (why) => new Refusal('forbidden', why, 403);

/** The answer to a call: `by`: { as: owner | device | nobody, device }, the rest as in api/server.mjs. */
export function createApi({ dir, devices, blocks, notices, box, now = Date.now }) {
  const once = new Once(new Requests(dir, { limit: 500 }), { now });
  /** `run()` changes something and gives the device as it was left. */
  const change = async (what, b, by, run) => {
    const { request, ...more } = b;
    const author = { client: by.device ? 'app' : request.author.client, device: by.device && by.device.id, actor: null };
    const done = await once.do({ id: request.id, author }, { what, more, by: author.device }, () => ({}), async () => ({ device: await run() }));
    return { device: done.device };
  };

  async function hello(by) {
    const it = box();
    if (!it) throw new Refusal('unavailable', 'the box is starting', 503, true);
    const there = await Promise.all(BLOCKS.map(async (b) => (blocks.has(b) || b !== 'voice' ? [[b, await blocks.answers(b)]] : [])));
    return { api: 'gateway-v1', version: VERSION, draft: true, box: it, blocks: Object.fromEntries(there.flat()), you: { as: by.as, device: by.device && devices.view(by.device) }, now: time(now()) };
  }

  return async ({ method, parts: [kind = '', id = '', what = '', rest], body, by }) => {
    if (method === 'GET' && !kind) return hello(by);
    if (kind !== 'devices' || rest !== undefined) throw notFound('address');
    if (method === 'POST' && !id) {
      if (by.as !== 'nobody') throw forbidden('a device pairs itself, from outside');
      return devices.pair(await body('pairing'));
    }
    if (by.as === 'nobody') throw new Refusal('unsigned', 'this needs the signature of a paired device', 401);
    if (method === 'GET' && !id) {
      if (by.device) throw forbidden('a device does not see the others');
      return { devices: devices.list() };
    }
    if (method === 'PATCH' && id && !what) { const b = await body('device-change'); return change(`change ${id}`, b, by, () => devices.change(id, b, by.device)); }
    if (method === 'POST' && what === 'actions') {
      const b = await body('device-action');
      return change(`${b.action} ${id}`, b, by, async () => {
        if (b.action === 'revoke') { devices.revoke(id, by.device); return null; }
        if (by.device && by.device.id !== id) throw forbidden('a device asks only for itself');
        const d = devices.get(id);
        await notices.test(d);
        return devices.view(d);
      });
    }
    throw notFound('address');
  };
}
