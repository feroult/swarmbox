// How far the box goes with a server elsewhere (container/api/http.mjs): moves, sizes and answers that stop. That it works at all where the box runs is in
// test_http_client.py.
// Run with: node --test tests/fast/test_api_http.mjs
import http from 'node:http';
import test from 'node:test';
import { httpRequest } from '../../container/api/http.mjs';
import { assert } from '../support/api/kit.mjs';

async function server(t) {
  const asked = [];
  const s = http.createServer((req, res) => {
    asked.push(req.url);
    const [, what, n] = req.url.split('/');
    if (what === 'to') { res.writeHead(302, { Location: Number(n) > 1 ? `/to/${n - 1}` : '/end' }); res.end('moved'); return; }
    if (what === 'nowhere') { res.writeHead(304); res.end(); return; }
    if (what === 'half') { res.writeHead(200); res.write('half'); return; }
    res.end('x'.repeat(Number(n) || 0));
  });
  await new Promise((ok) => { s.listen(0, '127.0.0.1', ok); });
  t.after(() => { s.closeAllConnections(); s.close(); });
  return { asked, at: (where) => `http://127.0.0.1:${s.address().port}${where}` };
}

test('three moves are followed and no more, and only for who reads', async (t) => {
  const { asked, at } = await server(t);
  assert.equal((await httpRequest(at('/to/3'))).status, 200);
  assert.deepEqual(asked, ['/to/3', '/to/2', '/to/1', '/end']);
  assert.equal((await httpRequest(at('/to/4'))).status, 302);
  assert.equal((await httpRequest(at('/to/1'), { method: 'POST' })).status, 302);
  assert.equal((await httpRequest(at('/nowhere'))).status, 304);
});

test('an answer may be as large as was said, and one that stops half way is late', async (t) => {
  const { at } = await server(t);
  assert.equal((await httpRequest(at('/big/100'), { maxBytes: 100 })).text.length, 100);
  await assert.rejects(httpRequest(at('/big/101'), { maxBytes: 100 }), /too large/);
  await assert.rejects(httpRequest(at('/half'), { timeoutMs: 40 }), { name: 'TimeoutError' });
  await assert.rejects(httpRequest('no address'), { code: 'ERR_INVALID_URL' });
});
