// Who a request is taken to be of (container/gateway: keys, devices, api): pairing, the signature and every way to get it wrong, what the owner and the
// device itself change, revoking. Through the port, as a telephone does it.
import { test } from 'node:test';
import { CONTRACT, GATEWAY, Phone, ask, assert, fs, keys, knock, neighbour, path, sameSchemas, send, until, valid, world } from '../support/gateway/kit.mjs';

test('the copies of the request schemas are the contract\'s', () => sameSchemas(path.join(GATEWAY, 'contract'), CONTRACT));

test('a device pairs once, whatever happens to the answer, and is there after the gateway starts again', async (t) => {
  const w = await world(t);
  const p = new Phone(w);
  const first = await p.pair();
  assert.deepEqual([first.status, first.body.box_id, first.body.device.permissions.length], [200, 'box_01JF00Q2ZT', 6]);
  assert.equal((await p.pair({ name: 'Another name' })).body.device.id, p.id, 'the same key is the same device');
  await w.shut();
  await w.open();
  const hello = (await p.call('GET', '/gateway/v1')).body;
  assert.deepEqual([valid('hello', hello).you.as, hello.you.device.name], ['device', 'My phone']);
  assert.ok(!JSON.stringify((await w.owner('GET', '/gateway/v1/devices')).body).includes(p.keys.publicKey));
});

test('who is not paired learns which box this is and nothing else', async (t) => {
  const w = await world(t);
  await neighbour(t, w.sockets.box);
  const { body } = await send(w.port, 'GET', '/device/gateway/v1');
  assert.deepEqual([valid('hello', body).you, body.blocks], [{ as: 'nobody', device: null }, { box: true, bots: false }]);
  for (const url of ['/box/v1/sessions', '/bots/v1', '/gateway/v1/devices', '/box/v1']) {
    const r = await send(w.port, 'GET', `/device${url}`);
    assert.deepEqual([r.status, valid('error', r.body).error.code], [401, 'unsigned']);
  }
  assert.equal((await knock(w.port, '/device/box/v1/listen')).status, 401);
  for (const url of ['/device', '/device/', '/device/api/state', '/device/view', '/device/box', '/device/box/v2/x', '/device/box/v1/../../../api/state', '/device/%2e%2e/api/state']) {
    assert.ok([401, 404].includes((await send(w.port, 'GET', url)).status), url);
  }
  w.starting = true;
  assert.equal((await send(w.port, 'GET', '/device/gateway/v1')).status, 503);
});

test('a signature is of one device, one request, one box and one minute, and is taken once', async (t) => {
  const w = await world(t);
  const box = await neighbour(t, w.sockets.box);
  const p = await w.phone();
  const go = async (signature, method = 'GET', url = '/device/box/v1/sessions', body = null) => { const r = await send(w.port, method, url, { body, headers: signature ? { 'SwarmBox-Signature': signature } : {} }); return r.status === 200 ? 'ok' : r.body.error.code; };
  const good = await p.sign('GET', '/device/box/v1/sessions');
  assert.equal(await go(good), 'ok');
  assert.equal(await go(good), 'stale', 'heard on the way and sent again');
  assert.equal(await go(await p.sign('GET', '/device/box/v1/sessions?page=2')), 'unsigned', 'another address');
  assert.equal(await go(await p.sign('POST', '/device/box/v1/sessions')), 'unsigned', 'another method');
  assert.equal(await go(await p.sign('POST', '/device/box/v1/sessions', '{"a":1}'), 'POST', '/device/box/v1/sessions', '{"a":2}'), 'unsigned', 'another body');
  assert.equal(await go((await p.sign('GET', '/device/box/v1/sessions')).replace(/ sig=/, ' confirmed=1 sig=')), 'unsigned', 'a confirmation nobody gave');
  assert.equal(await go(await p.sign('GET', '/device/box/v1/sessions', '', { ts: w.at - 61000 })), 'stale');
  assert.equal(await go(await p.sign('GET', '/device/box/v1/sessions', '', { ts: w.at + 61000 })), 'stale');
  assert.equal(await go(await p.sign('GET', '/device/box/v1/sessions', '', { ts: w.at - 59000 })), 'ok');
  p.box = 'box_0000000000';
  assert.equal(await go(await p.sign('GET', '/device/box/v1/sessions')), 'unsigned', 'signed for another box');
  p.box = 'box_01JF00Q2ZT';
  const thief = new Phone(w);
  Object.assign(thief, { keys: await keys(), id: p.id, box: p.box });
  assert.equal(await go(await thief.sign('GET', '/device/box/v1/sessions')), 'unsigned', 'another key');
  for (const bad of ['v1', 'v2 device=x', 'Bearer abc', good.replace('v1', 'v1 ')]) assert.equal(await go(bad), 'unsigned', bad);
  assert.equal(box.asked.length, 2, 'nothing else reached the core');
});

test('what cannot send a header signs in the address, and the block does not see it', async (t) => {
  const w = await world(t);
  const box = await neighbour(t, w.sockets.box);
  const p = await w.phone();
  const signature = await p.sign('GET', '/device/box/v1/events?after=a%3A1&limit=2');
  assert.equal((await send(w.port, 'GET', `/device/box/v1/events?after=a%3A1&signature=${encodeURIComponent(signature)}&limit=2`)).status, 200);
  assert.equal(box.asked.at(-1).url, '/v1/events?after=a%3A1&limit=2');
  const ws = await knock(w.port, `/device/box/v1/listen?signature=${encodeURIComponent(await p.sign('GET', '/device/box/v1/listen'))}`);
  assert.equal(ws.status, 101);
  assert.equal(box.asked.at(-1).url, '/v1/listen');
  ws.socket.destroy();
});

test('many wrong signatures stop everybody for a minute, and so do many new devices', async (t) => {
  const w = await world(t);
  await neighbour(t, w.sockets.box);
  const p = await w.phone();
  const thief = new Phone(w);
  Object.assign(thief, { keys: await keys(), id: p.id, box: p.box });
  for (let i = 0; i < 30; i++) assert.equal(await thief.refused('GET', '/box/v1/sessions'), 'unsigned');
  assert.equal(await p.refused('GET', '/box/v1/sessions'), 'too_many');
  w.at += 60000;
  assert.equal((await p.call('GET', '/box/v1/sessions')).status, 200);
  const many = [];
  for (let i = 0; i < 25; i++) many.push((await new Phone(w).pair()).body);
  assert.deepEqual(many.filter((b) => b.error).map((b) => b.error.code), Array(6).fill('too_many_devices'), 'twenty devices are the most');
});

test('the owner names a device and says what it may do; the device names itself, and nothing more of itself or of another', async (t) => {
  const w = await world(t);
  const [a, b] = [await w.phone('A'), await w.phone('B')];
  const change = async (id, more) => w.owner('PATCH', `/gateway/v1/devices/${id}`, ask(more));
  assert.deepEqual(valid('done', (await change(a.id, { name: 'Kitchen', permissions: ['talk', 'see'] })).body).device.permissions, ['see', 'talk']);
  assert.equal((await change(a.id, { notices: { service: 'expo', token: 'x', about: ['needs'], language: 'en' } })).status, 400);
  assert.equal((await change('dev_0000000000', { name: 'x' })).status, 404);
  assert.equal((await a.call('PATCH', `/gateway/v1/devices/${a.id}`, ask({ name: 'Pocket' }))).body.device.name, 'Pocket');
  assert.equal(await a.refused('PATCH', `/gateway/v1/devices/${a.id}`, ask({ permissions: ['manage'] })), 'forbidden');
  assert.equal(await a.refused('PATCH', `/gateway/v1/devices/${b.id}`, ask({ name: 'x' })), 'forbidden');
  assert.equal(await a.refused('GET', '/gateway/v1/devices'), 'forbidden');
  assert.equal(await a.refused('POST', `/gateway/v1/devices/${b.id}/actions`, ask({ action: 'revoke' })), 'forbidden');
  const told = await a.call('PATCH', `/gateway/v1/devices/${a.id}`, ask({ notices: { service: 'expo', token: 'ExponentPushToken[secret]', about: ['needs'], language: 'pt-BR' } }));
  assert.deepEqual(told.body.device.notices, { about: ['needs'], language: 'pt-BR' });
  assert.ok(!JSON.stringify((await w.owner('GET', '/gateway/v1/devices')).body).includes('secret'));
  const list = valid('device-list', (await w.owner('GET', '/gateway/v1/devices')).body).devices;
  assert.deepEqual(list.map((d) => d.name), ['Pocket', 'B']);
});

test('a change asked twice is done once, and another one with its name is refused', async (t) => {
  const w = await world(t);
  const p = await w.phone();
  const once = ask({ action: 'revoke' });
  const go = (o) => w.owner('POST', `/gateway/v1/devices/${p.id}/actions`, o);
  assert.deepEqual([(await go(once)).body, (await go(once)).body], [{ device: null }, { device: null }]);
  assert.equal((await go({ ...once, action: 'try_notice' })).body.error.code, 'request_reused');
  assert.equal((await go(ask({ action: 'revoke' }))).body.error.code, 'not_found');
});

test('a revoked device loses what it has open, and what it asks next', async (t) => {
  const w = await world(t);
  const box = await neighbour(t, w.sockets.box);
  const [p, other] = [await w.phone(), await w.phone()];
  const open = async (d) => knock(w.port, '/device/box/v1/listen', { 'SwarmBox-Signature': await d.sign('GET', '/device/box/v1/listen') });
  const [ws, kept] = [await open(p), await open(other)];
  ws.socket.write('hello');
  await until(() => ws.text.endsWith('<hello>'), 'the echo of the block');
  assert.equal((await w.owner('GET', '/gateway/v1/devices')).body.devices[0].online, true);
  assert.equal((await w.owner('POST', `/gateway/v1/devices/${p.id}/actions`, ask({ action: 'revoke' }))).status, 200);
  await until(() => ws.closed, 'the end of its socket');
  await until(() => box.sockets.size === 1, 'the end of it at the block');
  assert.equal(kept.closed, false);
  assert.equal(await p.refused('GET', '/box/v1/sessions'), 'unpaired');
  kept.socket.destroy();
  await until(() => !w.devices.open.size, 'nobody online');
});

test('a device revokes itself, and one without `see` keeps nothing open', async (t) => {
  const w = await world(t);
  await neighbour(t, w.sockets.box);
  const p = await w.phone();
  const ws = await knock(w.port, '/device/box/v1/listen', { 'SwarmBox-Signature': await p.sign('GET', '/device/box/v1/listen') });
  await w.gives(p.id, ['talk']);
  await until(() => ws.closed, 'the end of its socket');
  assert.equal((await p.call('POST', `/gateway/v1/devices/${p.id}/actions`, ask({ action: 'revoke' }))).status, 200);
  assert.equal(w.devices.all.size, 0);
});

test('a list of devices that cannot be read is kept aside, never written over', async (t) => {
  const w = await world(t);
  await w.phone();
  await w.shut();
  fs.writeFileSync(path.join(w.dir, 'devices.json'), '{"devices": [');
  await w.open();
  assert.equal(w.devices.all.size, 0);
  assert.ok(fs.readdirSync(w.dir).some((f) => f.startsWith('devices.json.damaged-')));
  assert.match(w.lines.join('\n'), /could not be read/);
});
