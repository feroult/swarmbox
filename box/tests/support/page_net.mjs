// A page of the Studio under Node, joined to real services of the box on their unix sockets: `joinPage({ bots: SOCKET, box: SOCKET })` gives the modules
// of public/app the fetch and the WebSocket of a browser. A block whose socket is not there does not answer, as through the gateway.
import http from 'node:http';
import { connect } from '../../container/api/ws.mjs';

const REFUSED = { error: { code: 'unavailable', message: 'it does not answer', retryable: true, request_id: null } };

export function joinPage(sockets) {
  const open = new Set();
  const of = (url) => { const u = new URL(url, 'http://box'); const [, block, ...rest] = u.pathname.split('/'); return { socketPath: sockets[block], path: `/${rest.join('/')}${u.search}` }; };
  globalThis.location = { protocol: 'http:', host: 'box', origin: 'http://box', pathname: '/', search: '' };
  globalThis.fetch = (url, { method = 'GET', body, headers = {} } = {}) => new Promise((resolve) => {
    const answer = (status, text) => resolve({ ok: status < 300, status, headers: new Map(), json: async () => JSON.parse(text) });
    const req = http.request({ ...of(url), method, headers: body ? { ...headers, 'Content-Length': Buffer.byteLength(body) } : {} }, (res) => {
      const parts = [];
      res.on('data', (d) => parts.push(d));
      res.on('error', () => answer(503, JSON.stringify(REFUSED)));
      res.on('end', () => answer(res.statusCode, Buffer.concat(parts).toString()));
    });
    req.on('error', () => answer(503, JSON.stringify(REFUSED)));
    req.end(body);
  });
  globalThis.WebSocket = class {
    constructor(url) {
      this.readyState = 0;
      open.add(this);
      const { socketPath, path } = of(url);
      const end = () => { open.delete(this); if (this.readyState === 3) return; this.readyState = 3; if (this.onclose) this.onclose({}); };
      connect(socketPath, path).then((ws) => {
        this.ws = ws;
        ws.on('message', (data) => { if (this.onmessage) this.onmessage({ data: String(data) }); });
        ws.on('close', end);
        if (this.readyState === 3) { ws.close(); return; }
        this.readyState = 1;
        if (this.onopen) this.onopen({});
      }, end);
    }

    send(s) { this.ws.send(s); }
    close() { const was = this.readyState; this.readyState = 3; open.delete(this); if (was === 1) this.ws.close(); }
  };
  return { close() { for (const s of [...open]) s.close(); } };
}
