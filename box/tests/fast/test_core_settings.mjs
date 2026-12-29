// The settings of the box over its API (container/core/settings.mjs): what each one says of itself, who wins, what a change writes and starts again,
// and two clients that change them at the same time.
import { execFileSync } from 'node:child_process';
import test from 'node:test';
import { Settings, hostEnv } from '../../container/core/settings.mjs';
import { assert, fakeTabs, fs, path, programs, serve, tempDir } from '../support/core/kit.mjs';

async function world(t, { bodies = {}, env = {}, dir = tempDir(t) } = {}) {
  const p = programs(dir, { 'swarmbox-chat': '', 'swarmbox-gateway': '', 'swarmbox-speech': '', ...bodies });
  const started = await serve(t, dir, { env: { ...p.env, ...env }, tabs: fakeTabs() });
  const { api } = started;
  const item = async (id) => (await api.group('settings')).items.find((i) => i.id === id);
  const revision = async () => (await api.group('settings')).revision;
  return { ...started, p, dir, item, revision, file: (name) => path.join(started.home, '.config', 'swarmbox', name), set: async (values, r) => api.does('settings', 'set', null, { revision: r || await revision(), values }), refused: async (values, r) => api.refuses('settings', 'set', null, { revision: r || await revision(), values }) };
}

test('each setting says what it takes, and where its value comes from: the box over the host over the default', async (t) => {
  const w = await world(t, { env: { SWARMBOX_YOLO: '0', SWARMBOX_CHAT_KEEP_DAYS: '7', SWARMBOX_VOICE_STT_DEVICE: 'toaster' } });
  const yolo = await w.item('YOLO');
  assert.deepEqual([yolo.type, yolo.value, yolo.default, yolo.from, yolo.effect], ['toggle', false, true, 'host', 'chat']);
  const device = await w.item('voice.stt.device');
  assert.deepEqual([device.value, device.from], ['auto', 'default'], 'a value of the host that is not one is no value');
  await w.set({ 'chat.keep_days': 0 });
  const days = await w.item('chat.keep_days');
  assert.deepEqual([days.value, days.from, days.min, days.max], [0, 'box', 0, 3650]);
  await w.set({ 'chat.keep_days': null });
  assert.deepEqual([(await w.item('chat.keep_days')).value, (await w.item('chat.keep_days')).from], [7, 'host']);
});

test('a new box runs its agents without asking and has its page, and does not reach the host that it is on', async (t) => {
  const { items } = await (await world(t)).api.group('settings');
  assert.deepEqual(Object.fromEntries(items.filter((i) => i.type === 'toggle').map((i) => [i.id, i.value])), { YOLO: true, 'chat.enabled': false, 'worktrees.copy_env': true, WEB: true, HOST_ACCESS: false });
});

test('a change is there for a shell, for the programs that the core starts, and after the core starts again', async (t) => {
  const w = await world(t, { bodies: { 'swarmbox-disk': 'echo "{\\"agent\\": \\"$SWARMBOX_AGENT\\", \\"browser\\": \\"$SWARMBOX_BROWSER_URL\\"}"' } });
  await w.set({ AGENT: 'codex', BROWSER_URL: '9222', 'voice.stt.vocabulary': "it's SwarmBox $(id)" });
  const { agent, browser } = await w.api.group('storage');
  assert.deepEqual([agent, browser], ['codex', 'http://host.containers.internal:9222']);
  const shell = execFileSync('sh', ['-c', '. "$1"; printf "%s|%s" "$SWARMBOX_AGENT" "$SWARMBOX_VOICE_STT_VOCABULARY"', 'sh', w.file('settings.env')], { encoding: 'utf8' });
  assert.equal(shell, "codex|it's SwarmBox $(id)");
  w.kill();
  fs.writeFileSync(w.file('settings.env'), 'export SWARMBOX_AGENT=old\n'); // a fall between the two files
  const again = await world(t, { dir: w.dir });
  assert.equal((await again.item('AGENT')).value, 'codex');
  assert.match(fs.readFileSync(w.file('settings.env'), 'utf8'), /SWARMBOX_AGENT='codex'/);
});

test('only what reads a setting starts again, and only when its value is another one', async (t) => {
  const w = await world(t);
  const restarts = () => [w.p.calls('swarmbox-chat').length, w.p.calls('swarmbox-speech').length, w.p.calls('swarmbox-gateway').length];
  await w.set({ theme: 'nord', 'worktrees.when': 'off', TZ: 'Europe/Lisbon' });
  assert.deepEqual(restarts(), [0, 0, 0]);
  await w.set({ YOLO: false });
  assert.deepEqual(restarts(), [1, 0, 0]);
  await w.set({ 'voice.language': 'pt' });
  await w.set({ 'voice.language': 'pt' });
  await w.set({ 'voice.stt.device': 'auto' }); // chosen, and the same as before
  assert.deepEqual(restarts(), [1, 1, 0]);
});

test('what cannot be set is refused, with its rule, and nothing of the request is kept', async (t) => {
  const w = await world(t);
  for (const [code, values] of [
    ['unknown_setting', { nothing: 1 }], ['set_on_the_host', { WEB_PORT: 80 }], ['bad_setting', { AGENT: 'yolo' }], ['bad_setting', { AGENT: '' }], ['bad_setting', { YOLO: '1' }],
    ['bad_setting', { TZ: '../etc/passwd' }], ['bad_setting', { WITH: 'a, b' }], ['bad_setting', { BROWSER_URL: '70000' }], ['bad_setting', { 'chat.keep_days': 1.5 }],
    ['bad_setting', { 'voice.stt.model': 'small.en' }], ['bad_setting', { theme: 'a\nb' }], ['bad_setting', { 'language.people': 'tlh' }], ['bad_setting', {}], ['bad_setting', { theme: 'nord', 'voice.stt.device': 'tpu' }],
  ]) assert.equal((await w.refused(values)).code, code, JSON.stringify(values));
  assert.deepEqual((await w.refused({ 'chat.keep_days': -1 })).fields, { setting: 'chat.keep_days', rule: 'a whole number from 0 to 3650' });
  assert.equal(fs.existsSync(w.file('settings.json')), false);
});

test('who read older settings does not write over another one', async (t) => {
  const w = await world(t);
  const old = await w.revision();
  await w.set({ theme: 'nord' }, old);
  assert.equal((await w.refused({ theme: 'dracula' }, old)).code, 'changed_meanwhile');
  assert.equal((await w.set({ theme: 'nord' }, old)).result.items.find((i) => i.id === 'theme').value, 'nord', 'what is so already needs no change');
});

test('a damaged file is told and left as it is', async (t) => {
  const dir = tempDir(t);
  fs.mkdirSync(path.join(dir, 'home/.config/swarmbox'), { recursive: true });
  fs.writeFileSync(path.join(dir, 'home/.config/swarmbox/settings.json'), '{"values": {"AGE');
  const w = await world(t, { dir });
  assert.equal((await w.item('AGENT')).value, '');
  assert.equal((await w.refused({ AGENT: 'codex' })).code, 'damaged_file');
  assert.equal(fs.readFileSync(w.file('settings.json'), 'utf8'), '{"values": {"AGE');
});

test('addons that are chosen and not there are installed, each as a job; one that cannot be is told', async (t) => {
  const w = await world(t, { bodies: { 'swarmbox-addon': 'sleep 0.05' } });
  fs.mkdirSync(path.join(w.dir, 'image/voice'), { recursive: true });
  fs.writeFileSync(path.join(w.dir, 'image/voice/addon.conf'), 'NAME=voice\nVERSION=1\n');
  const { result } = await w.set({ WITH: 'voice,ghost' });
  assert.deepEqual(result.jobs.map((j) => [j.kind, j.target]), [['addons.install', 'voice']]);
  assert.deepEqual(result.failed, [{ what: 'ghost', message: 'no addon ghost' }]);
  assert.equal((await w.api.get(`/v1/jobs/${result.jobs[0].id}`)).kind, 'addons.install');
});

test('a voice model that is not there comes first, then the voice starts again', async (t) => {
  const dir = tempDir(t);
  const w = await world(t, { dir, bodies: {
    'swarmbox-addon': `echo ${dir}/bin/swarmbox-voice`,
    'swarmbox-voice': 'case "$1 $2" in "model list") printf "small  466 MB\\nbase  142 MB  installed\\n";; *) echo "small: 100%" >&2;; esac',
  } });
  const { result } = await w.set({ 'voice.stt.model': 'small' });
  assert.equal(result.jobs[0].kind, 'settings.voice_model');
  const ended = await w.api.ended(result.jobs[0].id);
  assert.equal(ended.state, 'done');
  assert.equal(w.p.calls('swarmbox-speech').length, 1);
  assert.deepEqual((await w.set({ 'voice.stt.model': 'base' })).result.jobs, []);
  assert.equal(w.p.calls('swarmbox-speech').length, 2);
});

test('a program that did not start again is told, and what was chosen stays', async (t) => {
  const w = await world(t, { bodies: { 'swarmbox-chat': 'echo "swarmbox-chat: nobody watches it" >&2; exit 1' } });
  assert.deepEqual((await w.set({ YOLO: false })).result.failed, [{ what: 'chat', message: 'nobody watches it' }]);
  assert.equal((await w.item('YOLO')).value, false);
});

test('a value at the edge of what is allowed is taken, and one past it is not', async (t) => {
  const w = await world(t);
  for (const values of [{ 'chat.keep_days': 3650 }, { 'chat.keep_days': 0 }, { BROWSER_URL: '65535' }, { 'voice.stt.vocabulary': 'x'.repeat(500) }, { 'voice.stt.vocabulary': '' }, { 'voice.language': 'auto' }, { 'voice.language': 'por' }]) {
    const { result } = await w.set(values);
    for (const [id, v] of Object.entries(values)) assert.equal(result.items.find((i) => i.id === id).value, v);
  }
  for (const values of [{ 'chat.keep_days': 3651 }, { BROWSER_URL: '65536' }, { 'voice.stt.vocabulary': 'x'.repeat(501) }, { 'voice.language': 'portuguese' }, { 'voice.language': 'PT' }, { theme: 5 }]) assert.equal((await w.refused(values)).code, 'bad_setting', JSON.stringify(values));
  const [words, name] = [await w.item('voice.stt.vocabulary'), await w.item('AGENT')];
  assert.deepEqual([words.empty, name.empty, (await w.item('WEB_PORT')).rule], [true, false, null], 'an empty text is a choice only where it says so');
  assert.equal((await w.refused({ AGENT: 'yolo' })).fields.rule, name.rule);
  for (const values of [{ nothing: 1 }, { WEB_PORT: 80 }]) assert.equal((await w.refused(values)).retryable, false);
  assert.deepEqual([(await w.refused({ AGENT: 'yolo' })).retryable, (await w.refused({ theme: 'nord' }, 'old')).retryable], [false, true], 'only one who read older ones may ask again');
});

test('the host says a value as it says it to a shell, and only of its own box', (t) => {
  const dir = tempDir(t);
  const file = path.join(dir, 'environ');
  fs.writeFileSync(file, 'HOME=/home/me\0SWARMBOX_YOLO=1\0SWARMBOX_BROWSER_URL=http://a/?x=1\0odd\0');
  assert.deepEqual(hostEnv({ HOME: '/home/me' }, file), { HOME: '/home/me', SWARMBOX_YOLO: '1', SWARMBOX_BROWSER_URL: 'http://a/?x=1' });
  assert.deepEqual([hostEnv({ HOME: '/other' }, file), hostEnv({ HOME: '/other' }, '/nowhere')], [{ HOME: '/other' }, { HOME: '/other' }]);
  const of = (id, host) => { const s = new Settings({ env: {}, host, dir }); return [s.get(id), s.shown().items.find((i) => i.id === id).from]; };
  assert.deepEqual([of('worktrees.copy_env', { SWARMBOX_WORKTREES_COPY_ENV: '0' }), of('chat.enabled', { SWARMBOX_CHAT_ENABLED: '1' }), of('chat.enabled', { SWARMBOX_CHAT_ENABLED: 'yes' }), of('chat.keep_days', { SWARMBOX_CHAT_KEEP_DAYS: '1e2' })], [[false, 'host'], [true, 'host'], [false, 'default'], [30, 'default']]);
});

test('what is in the file and is no setting of the box, or not one of these, is as if it was not there', (t) => {
  const dir = tempDir(t);
  const file = path.join(dir, 'settings.json');
  fs.writeFileSync(file, JSON.stringify({ values: { theme: 'nord', AGENT: 5, WEB_PORT: 80, gone: 1 } }));
  const s = new Settings({ env: {}, host: {}, dir });
  assert.deepEqual([s.values, s.get('WEB_PORT'), fs.existsSync(path.join(dir, 'settings.env'))], [{ theme: 'nord' }, 7681, true]);
  fs.rmSync(path.join(dir, 'settings.env'));
  for (const [text, damaged] of [['{"values": {}}', false], ['{"values": 5}', true], ['x', true]]) {
    fs.writeFileSync(file, text);
    assert.equal(new Settings({ env: {}, host: {}, dir }).damaged, damaged, text);
    assert.equal(fs.existsSync(path.join(dir, 'settings.env')), false, 'nothing was chosen, nothing is written');
  }
});
