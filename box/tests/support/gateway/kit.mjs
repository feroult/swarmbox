// The gateway for its tests: the real modules of container/gateway on a port of their own, blocks that answer what a test says and keep what they were
// asked, and a telephone that signs as contracts/gateway-v1 says, written apart from the code it proves.
import { createHash, webcrypto } from 'node:crypto';
import http from 'node:http';
import net from 'node:net';
import { createApi } from '../../../container/gateway/api.mjs';
import { createBlocks } from '../../../container/gateway/blocks.mjs';
import { Devices } from '../../../container/gateway/devices.mjs';
import { createDoor } from '../../../container/gateway/door.mjs';
import { createPreviewProxy } from '../../../container/gateway/previews.mjs';
import { createPreviewRoutes } from '../../../container/gateway/routes.mjs';
import { createStudio } from '../../../container/gateway/studio.mjs';
import { checker } from '../../../container/api/schema.mjs';
import { ask, assert, blockOf, contractOf, fs, path, tempDir, until, validOf } from '../api/kit.mjs';

export { ask, assert, fs, path, tempDir, until };
export { sleep, sameSchemas } from '../api/kit.mjs';
export const CONTRACT = contractOf('gateway-v1');
export const GATEWAY = blockOf('gateway');
export const valid = validOf(CONTRACT);
export const BOX = { id: 'box_01JF00Q2ZT', name: 'swarmbox' };

export async function keys() {
  const pair = await webcrypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  return { ...pair, publicKey: Buffer.from(await webcrypto.subtle.exportKey('spki', pair.publicKey)).toString('base64url') };
}

/** One answer: { status, headers, body } (as JSON when it is), whatever its status. */
export function send(port, method, url, { headers = {}, body = null, host = '' } = {}) {
  return new Promise((resolve, reject) => {
    const req = http.request({ host: '127.0.0.1', port, method, path: url, agent: false, headers: { ...headers, ...(host ? { host } : {}), ...(body === null ? {} : { 'Content-Length': Buffer.byteLength(body) }) } }, (res) => {
      const parts = [];
      res.on('data', (d) => parts.push(d)).on('error', reject).on('end', () => {
        const bytes = Buffer.concat(parts);
        let o = bytes.toString('utf8');
        try { o = JSON.parse(o); } catch (_) {}
        resolve({ status: res.statusCode, headers: res.headers, body: o, bytes });
      });
    });
    req.on('error', reject);
    req.end(body);
  });
}

export function knock(port, url, headers = {}) {
  return new Promise((resolve, reject) => {
    const socket = net.connect(port, '127.0.0.1', () => socket.write(`GET ${url} HTTP/1.1\r\nHost: 127.0.0.1:${port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n${Object.entries(headers).map(([k, v]) => `${k}: ${v}\r\n`).join('')}\r\n`));
    const w = { socket, text: '', closed: false };
    socket.on('data', (d) => { w.text += d; w.status = Number(w.text.slice(9, 12)); resolve(w); });
    socket.on('close', () => { w.closed = true; resolve(w); });
    socket.on('error', reject);
  });
}

/** A telephone. `call` signs; `more` changes what is signed after it was (a forger). */
export class Phone {
  constructor(w, name = 'My phone') { Object.assign(this, { w, name, id: null }); }
  async pair(more = {}) {
    this.keys ||= await keys();
    const r = await send(this.w.port, 'POST', '/device/gateway/v1/devices', { body: JSON.stringify({ public_key: this.keys.publicKey, name: this.name, platform: 'ios', ...more }) });
    if (r.status === 200) { valid('paired', r.body); this.id = r.body.device.id; this.box = r.body.box_id; }
    return r;
  }
  async sign(method, url, body = '', { ts = this.w.now(), confirmed = false } = {}) {
    const text = ['swarmbox-v1', method, url, createHash('sha256').update(body).digest('hex'), ts, this.id, this.box, confirmed ? 1 : 0].join('\n');
    const sig = Buffer.from(await webcrypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, this.keys.privateKey, Buffer.from(text))).toString('base64url');
    return `v1 device=${this.id} ts=${ts}${confirmed ? ' confirmed=1' : ''} sig=${sig}`;
  }
  async call(method, url, body = null, { confirmed = false, headers = {} } = {}) {
    const text = body === null ? null : Buffer.isBuffer(body) ? body : JSON.stringify(body);
    return send(this.w.port, method, `/device${url}`, { body: text, headers: { 'SwarmBox-Signature': await this.sign(method, `/device${url}`, text || '', { confirmed }), ...headers } });
  }
  /** The code of a refusal, which has the shape of the contract. */
  async refused(...a) { const r = await this.call(...a); assert.ok(r.status >= 400, `${r.status} ${JSON.stringify(r.body)}`); return valid('error', r.body).error.code; }
}

/** A block: `answer(asked)` gives { status, headers, body }. An upgrade is joined and says back what it hears. */
export async function neighbour(t, socketPath, answer = () => ({ body: {} })) {
  fs.mkdirSync(path.dirname(socketPath), { recursive: true });
  const n = { asked: [], sockets: new Set(), answer };
  const server = http.createServer((req, res) => {
    const parts = [];
    req.on('data', (d) => parts.push(d)).on('end', () => {
      const text = Buffer.concat(parts);
      let body = null;
      try { body = JSON.parse(text); } catch (_) {}
      const a = { method: req.method, url: req.url, headers: req.headers, body, text };
      n.asked.push(a);
      const { status = 200, headers = { 'content-type': 'application/json' }, body: out } = n.answer(a);
      res.writeHead(status, headers);
      res.end(typeof out === 'string' || Buffer.isBuffer(out) ? out : JSON.stringify(out));
    });
  });
  server.on('upgrade', (req, socket) => {
    n.asked.push({ method: 'UPGRADE', url: req.url, headers: req.headers });
    n.sockets.add(socket);
    socket.on('close', () => n.sockets.delete(socket)).on('error', () => {}).on('end', () => socket.destroy());
    socket.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n');
    socket.on('data', (d) => socket.write(`<${d}>`));
  });
  await new Promise((ok) => { server.listen(socketPath, ok); });
  n.close = () => new Promise((ok) => { for (const s of n.sockets) s.destroy(); server.close(ok); server.closeAllConnections(); });
  t.after(() => n.close());
  return n;
}

/** `pages`: the folder of the Studio, null with it off. */
export async function world(t, { state = {}, pages = null, ...more } = {}) {
  const dir = tempDir(t, 'sbg-');
  const w = { dir, at: Date.UTC(2026, 11, 29), lines: [], visits: 0, tested: [], state: { ports: [], domains: [], hosts: [], flat: [], ...state }, now: () => w.at };
  w.sockets = Object.fromEntries(['box', 'bots', 'voice'].map((n) => [n, path.join(dir, n, 's')]));
  const log = (l) => w.lines.push(l);
  w.blocks = createBlocks({ sockets: w.sockets });
  w.open = () => {
    w.devices = new Devices({ dir, box: () => (w.starting ? null : BOX), now: w.now, log });
    w.api = createApi({ dir, devices: w.devices, blocks: w.blocks, notices: { test: async (d) => w.tested.push(d.id) }, box: () => (w.starting ? null : BOX), now: w.now });
    const routes = createPreviewRoutes({ read: async () => w.state });
    w.door = createDoor({ blocks: w.blocks, devices: w.devices, api: w.api, check: checker(path.join(GATEWAY, 'contract')), previews: createPreviewProxy({ routes, reservedPorts: [7681] }), studio: createStudio({ dir: pages }), visited: () => { w.visits += 1; }, log, ...more });
    return new Promise((ok) => { w.door.listen(0, '127.0.0.1', () => { w.port = w.door.address().port; ok(); }); });
  };
  w.shut = () => new Promise((ok) => { w.door.close(ok); w.door.closeAllConnections(); });
  await w.open();
  t.after(() => { w.door.close(); w.door.closeAllConnections(); });
  w.phone = async (...a) => { const p = new Phone(w, ...a); assert.equal((await p.pair()).status, 200); return p; };
  /** The owner, at a page of the box. */
  w.owner = async (method, url, body = null) => { const r = await send(w.port, method, url, { body: body && JSON.stringify(body) }); return r; };
  w.gives = async (id, permissions) => assert.equal((await w.owner('PATCH', `/gateway/v1/devices/${id}`, ask({ permissions }))).status, 200);
  w.fileOf = () => fs.readFileSync(path.join(dir, 'devices.json'), 'utf8');
  return w;
}
