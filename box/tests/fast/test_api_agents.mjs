// The agents of the box as a block in Node knows them (container/api/agents.mjs): what the real swarmbox-agents says of a box with two agents.
import test from 'node:test';
import { Agents } from '../../container/api/agents.mjs';
import { assert, fs, path, tempDir } from '../support/core/kit.mjs';

const BIN = path.resolve(import.meta.dirname, '../../container/scripts/swarmbox-agents.py');

test('an agent is found by any of its names, with the folder of what it brings, and one that comes later is seen', async (t) => {
  const dir = tempDir(t);
  const add = (id, more = '') => {
    fs.mkdirSync(path.join(dir, 'addons', id, 'agent'), { recursive: true });
    fs.writeFileSync(path.join(dir, 'addons', id, 'addon.conf'), `SCHEMA=1\nNAME=${id}\nCOMMANDS="${id}"\nVERSION=1\n`);
    fs.writeFileSync(path.join(dir, 'addons', id, 'agent', 'agent.conf'), `SCHEMA=1\nID=${id}\nLABEL="${id}"\nCMD=${id}\n${more}`);
  };
  add('demo', 'ALIASES="demo-code"\n');
  fs.mkdirSync(path.join(dir, 'opt/demo/current'), { recursive: true });
  fs.writeFileSync(path.join(dir, 'opt/demo/current/.swarmbox-env'), '');
  const clock = { now: 0 };
  const agents = new Agents({ bin: BIN, now: () => clock.now, env: { PATH: process.env.PATH, HOME: dir, SWARMBOX_TEST_IMAGE_ADDONS: `${dir}/addons`, SWARMBOX_TEST_USER_ADDONS: `${dir}/none`, SWARMBOX_TEST_IMAGE_STATE: `${dir}/opt` } });
  assert.equal((await agents.named('/usr/bin/demo-code')).dir, path.join(dir, 'addons/demo/agent'));
  assert.equal((await agents.all()).default, 'demo');
  assert.ok((await agents.all()).shell_names.includes('bash'));
  for (const none of ['', 'nobody', null]) assert.equal(await agents.named(none), null);
  add('other');
  assert.equal(await agents.named('other'), null, 'not asked again at once');
  clock.now += 6000;
  assert.equal((await agents.named('-other')).id, 'other');
  assert.deepEqual((await agents.list({ installed: true })).map((a) => a.id), ['demo']);
});

test('while the program gives nothing the agents are those it said last', async (t) => {
  const dir = tempDir(t);
  const bin = path.join(dir, 'agents');
  fs.writeFileSync(bin, `#!/bin/sh\necho '{"default":"demo","shell_names":[],"agents":[{"id":"demo","aliases":[],"installed":true}]}'\n`, { mode: 0o755 });
  const said = [];
  const agents = new Agents({ bin, freshMs: 0, log: (l) => said.push(l) });
  assert.equal((await agents.list()).length, 1);
  fs.writeFileSync(bin, '#!/bin/sh\necho broken >&2\nexit 1\n');
  assert.equal((await agents.named('demo')).id, 'demo');
  assert.match(said[0], /broken/);
});
