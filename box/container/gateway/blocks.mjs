// What is behind the door: the APIs of the box, each on a unix socket. What comes in goes on to one of them as it is, and what it answers
// comes back as it is: nothing is kept here.
import fs from 'node:fs';
import http from 'node:http';
import net from 'node:net';
import path from 'node:path';
import { unavailable } from '../api/refusal.mjs';

export const socketsOf = (run) => ({
  box: path.join(run, 'core', 'box.sock'), bots: path.join(run, 'bots', 'bots.sock'), voice: path.join(run, 'voice', 'voice.sock'),
});
export const NAMES = { box: 'the core of the box', bots: 'the bots of the box', voice: 'the voice of the box' };
// between two neighbours and not for the other end (RFC 9110, 7.6.1)
export const HOP_BY_HOP = new Set(['connection', 'keep-alive', 'proxy-connection', 'transfer-encoding', 'te', 'trailer', 'upgrade', 'proxy-authorization', 'proxy-authenticate']);
export const without = (headers, more = []) => Object.fromEntries(Object.entries(headers).filter(([k]) => !HOP_BY_HOP.has(k) && !more.includes(k)));

/** An answer of another server given to who asked, whole or cut where it was cut. `kept(headers)` chooses what goes on. */
export function pass(up, res, { kept = without, failed }) {
  up.on('response', (r) => {
    res.writeHead(r.statusCode, r.statusMessage, kept(r.headers));
    r.pipe(res);
    r.on('error', () => res.destroy());
  });
  up.on('error', () => { if (res.headersSent) res.destroy(); else failed(); });
  res.on('close', () => { if (!res.writableFinished) up.destroy(); });
}

const MOST_HEAD = 65536;
/**
 * An upgraded connection joined to another server's, once that server agrees (101). Until then nothing of the client goes on: what stands before the box may
 * keep a connection that was refused and send the next request of somebody on it, which no door would have seen. `failed()`: nobody answers there.
 */
export function join({ to, method = 'GET', url, headers, socket, head, failed }) {
  const up = net.connect(to, () => {
    const lines = Object.entries(headers).flatMap(([k, v]) => [].concat(v).map((one) => `${k}: ${String(one).replace(/[\r\n]/g, '')}\r\n`));
    up.write(`${method} ${url} HTTP/1.1\r\n${lines.join('')}\r\n`);
    up.off('error', failed);
    let got = Buffer.alloc(0);
    const listen = (d) => {
      got = Buffer.concat([got, d]);
      const end = got.indexOf('\r\n\r\n');
      if (end === -1 && got.length < MOST_HEAD) return;
      up.off('data', listen);
      const status = end === -1 ? null : /^HTTP\/1\.[01] (\d{3})(?: [^\r\n]*)?\r\n/.exec(got.toString('latin1', 0, end + 4))?.[1];
      if (status !== '101') {
        const said = Number(status) >= 200 ? Number(status) : 502;
        socket.end(`HTTP/1.1 ${said} ${http.STATUS_CODES[said] || 'Refused'}\r\nConnection: close\r\nContent-Length: 0\r\n\r\n`);
        up.destroy();
        return;
      }
      up.pause();
      socket.write(got);
      if (head.length) up.write(head);
      up.pipe(socket);
      socket.pipe(up);
    };
    up.on('data', listen);
  });
  up.setNoDelay(true);
  up.on('error', failed).on('error', () => socket.destroy()).on('close', () => { if (!socket.writableEnded) socket.destroy(); });
  socket.on('error', () => up.destroy()).on('close', () => up.destroy());
  return up;
}

/** `ask(block, where)`: what a block says, for the gateway itself. */
export function createBlocks({ sockets, ms = 5000 }) {
  const ask = (block, where) => new Promise((resolve, reject) => {
    const away = () => reject(unavailable(`${NAMES[block]} does not answer`));
    const req = http.get({ socketPath: sockets[block], path: where, timeout: ms }, (res) => {
      const parts = [];
      res.on('data', (d) => parts.push(d)).on('error', away).on('end', () => {
        try { resolve({ status: res.statusCode, body: JSON.parse(Buffer.concat(parts).toString('utf8')) }); } catch (_) { away(); }
      });
    });
    req.on('timeout', () => req.destroy(new Error('no answer in time'))).on('error', away);
  });
  return {
    sockets,
    ask,
    has: (block) => fs.existsSync(sockets[block]),
    answers: (block) => ask(block, '/v1').then((r) => r.status === 200, () => false),
    /** A request sent on. `body`: the bytes, when they were read here; else they are taken from `req`. */
    send(block, req, { url, headers, body = null }) {
      const up = http.request({ socketPath: sockets[block], agent: false, method: req.method, path: url, headers });
      if (body) up.end(body); else req.pipe(up);
      return up;
    },
    async risk(bot, id) {
      const { status, body } = await ask('bots', `/v1/bots/${encodeURIComponent(bot)}`);
      const found = status === 200 && body.threads.flatMap((t) => t.asks).find((a) => a.id === id);
      return found ? found.risk : 'high'; // one that is not known is not a small one
    },
    async isShell(session) {
      const { status, body } = await ask('box', `/v1/sessions/${encodeURIComponent(session)}`);
      return status !== 200 || body.agent === null;
    },
  };
}
