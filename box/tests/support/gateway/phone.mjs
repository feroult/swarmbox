// A telephone from the command line, for the tests that run the real gateway (contracts/gateway-v1). Its key and its id are in FILE.
//   node phone.mjs FILE http://127.0.0.1:PORT pair NAME
//   node phone.mjs FILE http://127.0.0.1:PORT call METHOD /box/v1/... [BODY | @WAV] [--confirmed]
//   node phone.mjs FILE http://127.0.0.1:PORT listen /box/v1/listen N      the first N messages of what happens
// It prints { status, body } as JSON; `listen` one message a line, and `closed` when it was cut.
import { createHash, randomBytes, webcrypto } from 'node:crypto';
import fs from 'node:fs';

const [file, base, what, ...more] = process.argv.slice(2);
const { subtle } = webcrypto;
const P = { name: 'ECDSA', namedCurve: 'P-256' };
const me = fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, 'utf8')) : {};
const out = async (r) => { const text = await r.text(); let body = text; try { body = JSON.parse(text); } catch (_) {} process.stdout.write(`${JSON.stringify({ status: r.status, body })}\n`); };

async function sign(method, url, body, confirmed) {
  const key = await subtle.importKey('jwk', me.key, P, false, ['sign']);
  const ts = Date.now();
  const text = ['swarmbox-v1', method, url, createHash('sha256').update(body).digest('hex'), ts, me.id, me.box, confirmed ? 1 : 0].join('\n');
  return `v1 device=${me.id} ts=${ts}${confirmed ? ' confirmed=1' : ''} sig=${Buffer.from(await subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, Buffer.from(text))).toString('base64url')}`;
}

if (what === 'pair') {
  const pair = await subtle.generateKey(P, true, ['sign', 'verify']);
  const r = await fetch(`${base}/device/gateway/v1/devices`, { method: 'POST', body: JSON.stringify({ public_key: Buffer.from(await subtle.exportKey('spki', pair.publicKey)).toString('base64url'), name: more[0], platform: 'ios' }) });
  if (r.ok) {
    const o = await r.clone().json();
    fs.writeFileSync(file, JSON.stringify({ key: await subtle.exportKey('jwk', pair.privateKey), id: o.device.id, box: o.box_id }), { mode: 0o600 });
  }
  await out(r);
} else if (what === 'call') {
  const confirmed = more.includes('--confirmed');
  const [method, path, given = ''] = more.filter((m) => m !== '--confirmed');
  const wav = given.startsWith('@');
  let body = wav ? fs.readFileSync(given.slice(1)) : given;
  if (given && !wav && method !== 'GET') { const o = JSON.parse(given); body = JSON.stringify({ request: { id: `req_${randomBytes(10).toString('hex').toUpperCase()}`, author: { client: 'app', device: null, actor: null } }, ...o }); }
  const url = `/device${path}`;
  await out(await fetch(base + url, { method, body: method === 'GET' ? undefined : body, headers: { 'Content-Type': wav ? 'audio/wav' : 'application/json', 'SwarmBox-Signature': await sign(method, url, body, confirmed) } }));
} else if (what === 'listen') {
  const url = `/device${more[0]}`;
  const ws = new WebSocket(`${base.replace('http', 'ws')}${url}${url.includes('?') ? '&' : '?'}signature=${encodeURIComponent(await sign('GET', url, '', false))}`);
  let left = Number(more[1] || 1);
  ws.onopen = () => ws.send(JSON.stringify({ op: 'listen', id: 'e', channel: 'events', after: null, types: null }));
  ws.onmessage = (m) => { process.stdout.write(`${m.data}\n`); left -= 1; if (!left) process.exit(0); };
  ws.onclose = () => { process.stdout.write('closed\n'); process.exit(left ? 1 : 0); };
}
