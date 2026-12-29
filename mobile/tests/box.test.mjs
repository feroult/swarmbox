// The app and a real box: what it is told, what it asks, and what happens when the way or the box fails. What is on the screen is not here.
import fs from 'node:fs';
import { after, test } from 'node:test';
import { assert, boxOf, until } from './world.mjs';
import { codeOf } from '../src/box/errors.ts';
import { grouped } from '../src/box/sessions.ts';

const dir = fs.mkdtempSync('/tmp/sbm-');
after(() => fs.rmSync(dir, { recursive: true, force: true }));

test('the app and a real box', async (t) => {
  const w = await boxOf(t, dir);
  const asked = [];
  const b = await w.telephone({ person: async (why) => { asked.push(why); return asked.length > 1; } });
  await b.open();
  await until(() => b.status.get() === 'open', 'the line');
  const is = (id, state) => until(() => b.sessions.get().get(id)?.state === state, `${id} ${state}, not ${b.sessions.get().get(id)?.state}`);
  const opening = (more = {}) => ({ agent: 'demo', view: 'chat', folder: { root: 'home', path: '' }, worktree: null, mode: null, model: null, title: null, resume: null, context: false, keep: true, message: null, ...more });
  let s;

  await t.test('a session is opened, asked and read as it is written', async () => {
    assert.deepEqual(b.hello.get().agents.map((a) => a.id), ['demo', 'plain']);
    s = await b.openSession(opening());
    const c = b.conversation(s.id);
    await until(() => c.store.get(), 'the conversation');
    await b.say(s.id, 'hello there');
    assert.deepEqual(b.sending.get()[s.id], [], 'what got there is no longer on its way');
    await until(() => c.store.get().items.some((i) => i.type === 'text' && !i.live), 'the answer');
    await is(s.id, 'idle');
    assert.deepEqual(c.store.get().items.map((i) => i.type).slice(0, 1), ['user']);
    assert.equal(c.store.get().items[0].by.client, 'app');
    c.leave();
  });

  await t.test('the gateway falls and comes back: what happened meanwhile is heard, and nothing is doubled', async () => {
    const c = b.conversation(s.id);
    await until(() => c.store.get(), 'the conversation');
    w.falls();
    await until(() => b.status.get() === 'lost', 'that it is lost');
    await w.core.api.act(s.id, 'messages', { request: { id: 'req_0123456789', author: { client: 'cli', device: null, actor: null } }, content: { text: 'said meanwhile', images: [] }, when: 'now' });
    await w.stands();
    b.door.base = w.base;
    await until(() => c.store.get().items.filter((i) => i.type === 'user' && i.text === 'said meanwhile').length === 1, 'what was said');
    const ids = c.store.get().items.map((i) => i.id);
    assert.equal(new Set(ids).size, ids.length);
    c.leave();
  });

  await t.test('a message whose answer was lost is sent again as the same one, and the agent gets it once', async () => {
    await is(s.id, 'idle');
    const real = b.door.fetch;
    let cuts = 3;
    b.door.fetch = async (...a) => { const r = await real(...a); if (cuts > 0 && a[1].method === 'POST') { cuts -= 1; throw new TypeError('Network request failed'); } return r; };
    b.door.sleep = async () => {};
    await assert.rejects(b.say(s.id, 'only once'), (err) => codeOf(err) === 'offline');
    const [waits] = b.sending.get()[s.id];
    assert.deepEqual([waits.text, waits.failed], ['only once', 'offline']);
    b.door.fetch = real;
    await b.again(s.id, waits.id);
    assert.deepEqual(b.sending.get()[s.id], []);
    const c = await w.core.api.get(`/v1/sessions/${s.id}/conversation`);
    assert.equal(c.items.filter((i) => i.type === 'user' && i.text === 'only once').length, 1);
  });

  await t.test('what changes the box asks the person, and without them nothing is asked of it', async () => {
    await is(s.id, 'idle');
    await assert.rejects(b.act('settings', 'set', null, { revision: 'x', values: {} }, 'Change the settings'), (err) => codeOf(err) === 'stopped');
    const { revision } = await b.group('settings');
    const seen = b.groups.get().settings;
    await b.act('settings', 'set', null, { revision, values: { 'chat.enabled': true } }, 'Change the settings');
    assert.deepEqual(asked, ['Change the settings', 'Change the settings']);
    await until(() => b.groups.get().settings > seen, 'that the settings are to be read again');
    assert.equal((await b.group('settings')).items.find((i) => i.id === 'chat.enabled').value, true);
  });

  await t.test('the clock of the telephone is wrong, and it is put right with nobody told', async () => {
    const real = b.door.now;
    b.door.now = () => Date.now() + 3600000;
    await b.group('settings');
    assert.ok(Math.abs(b.door.skew + 3600000) < 5000, String(b.door.skew));
    b.door.now = real;
    b.door.skew = 0;
  });

  await t.test('the core starts again: the list is right and the line goes on', async () => {
    await w.again();
    await until(() => b.status.get() === 'lost' || b.status.get() === 'open');
    const two = await until(async () => { try { return await b.openSession(opening({ title: 'after it' })); } catch { return null; } }, 'a session');
    await is(two.id, 'idle');
    assert.ok(grouped(b.sessions.get(), 'after').some((g) => g.sessions.some((x) => x.id === two.id)));
    await b.does(two.id, 'close');
    await until(() => !b.sessions.get().has(two.id), 'that it is gone');
  });

  await t.test('let out of the box, it knows at once and asks no more', async () => {
    w.devices.revoke(b.door.me.device, null);
    await until(() => b.status.get() === 'out', 'that it is out');
    await assert.rejects(b.group('settings'), (err) => codeOf(err) === 'unpaired');
  });
});
