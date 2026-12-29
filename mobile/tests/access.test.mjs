// The login that stands before a box reached through a tunnel, played by a server that keeps to its RFCs: what a person sees of it is one page, once.
import assert from 'node:assert/strict';
import { createHash, randomBytes } from 'node:crypto';
import { test } from 'node:test';
import { Access, metadataOf, REDIRECT } from '../src/box/access.ts';

const META = 'https://box.example.com/.well-known/oauth-protected-resource';
const RESOURCE = 'https://box.example.com/device';

function login({ methods = ['S256'], browser } = {}) {
  const w = { calls: [], kept: null, codes: new Map(), good: new Set(), now: 1000000, n: 0, down: false, opened: 0 };
  const json = (o, status = 200) => new Response(JSON.stringify(o), { status });
  const tokens = () => { w.n += 1; w.good = new Set([`r${w.n}`]); return json({ access_token: `a${w.n}`, refresh_token: `r${w.n}`, expires_in: 900 }); };
  w.fetch = async (url, how = {}) => {
    w.calls.push(url);
    if (w.down) throw new TypeError('no network');
    if (url === META) return json({ authorization_servers: ['https://team.example.com/'] });
    if (url === 'https://team.example.com/.well-known/oauth-authorization-server') return json({ authorization_endpoint: 'https://team.example.com/auth', token_endpoint: 'https://team.example.com/token', registration_endpoint: 'https://team.example.com/reg', revocation_endpoint: 'https://team.example.com/revoke', code_challenge_methods_supported: methods });
    if (url.endsWith('/reg')) { assert.deepEqual(JSON.parse(how.body).redirect_uris, [REDIRECT]); return json({ client_id: 'c1' }, 201); }
    const form = new URLSearchParams(how.body);
    if (url.endsWith('/revoke')) { w.good.delete(form.get('token')); return new Response(''); }
    if (form.get('grant_type') === 'refresh_token') return w.good.has(form.get('refresh_token')) ? tokens() : json({ error: 'invalid_grant' }, 400);
    const challenge = w.codes.get(form.get('code'));
    return challenge && challenge === createHash('sha256').update(form.get('code_verifier')).digest('base64url') ? tokens() : json({ error: 'invalid_grant' }, 400);
  };
  const press = async (url) => {
    w.opened += 1;
    const q = new URL(url).searchParams;
    assert.equal(q.get('resource'), RESOURCE);
    w.codes.set('code1', q.get('code_challenge'));
    return `${REDIRECT}?code=code1&state=${q.get('state')}`;
  };
  w.access = (grant = null) => new Access(grant, { random: (n) => new Uint8Array(randomBytes(n)), browser: browser || press, keep: (g) => { w.kept = g; }, fetch: w.fetch, now: () => w.now });
  return w;
}
const refused = (p) => p.then(() => null, (err) => err.code);

test('only the answer of a login is taken for one', () => {
  const said = (status, value) => metadataOf(new Response('', { status, headers: value ? { 'www-authenticate': value } : {} }));
  assert.equal(said(401, `Bearer realm="x", resource_metadata="${META}"`), META);
  assert.equal(said(403, `Bearer resource_metadata="${META}"`), null);
  assert.equal(said(401), null, 'the refusal of the box itself');
});

test('the person signs in once: it is renewed before it ends, once for all who ask, and what renews it is kept each time', async () => {
  const w = login();
  const a = w.access();
  assert.deepEqual(await a.headers(), {}, 'no login, nothing said');
  assert.equal(await a.signIn(META, RESOURCE), true);
  assert.deepEqual(await a.headers(), { 'cf-access-token': 'a1' });
  assert.equal(w.kept.refresh, 'r1');
  w.now += 850000;
  assert.deepEqual(await Promise.all([a.headers(), a.headers(), a.headers()]), Array(3).fill({ 'cf-access-token': 'a2' }));
  assert.equal(w.kept.refresh, 'r2');
  const later = w.access(w.kept); // the app was closed, and opens again
  assert.deepEqual(await later.headers(), { 'cf-access-token': 'a3' });
  assert.equal(w.opened, 1);
});

test('a login that ended asks for the person, and one that only cannot be reached does not', async () => {
  const w = login();
  const a = w.access();
  await a.signIn(META, RESOURCE);
  w.now += 900000;
  w.down = true;
  assert.equal(await refused(a.headers()), 'offline');
  assert.equal(w.kept.refresh, 'r1', 'it is still good');
  w.down = false;
  w.good.clear();
  assert.equal(await refused(a.headers()), 'sign_in');
  assert.equal(w.kept.refresh, null);
  assert.equal(await a.signIn(META, RESOURCE), true);
  assert.equal(w.calls.filter((c) => c.endsWith('/reg')).length, 1, 'it is the same client');
});

test('a sign-in that is given up, answered by another page or cannot be safe signs nobody in', async () => {
  assert.equal(await login({ browser: async () => null }).access().signIn(META, RESOURCE), false);
  assert.equal(await refused(login({ browser: async () => `${REDIRECT}?code=code1&state=other` }).access().signIn(META, RESOURCE)), 'sign_in');
  assert.equal(await refused(login({ methods: ['plain'] }).access().signIn(META, RESOURCE)), 'unreadable');
});

test('leaving takes the login away at its server too', async () => {
  const w = login();
  const a = w.access();
  await a.signIn(META, RESOURCE);
  await a.signOut();
  assert.equal(w.good.size, 0);
  assert.deepEqual(await a.headers(), {});
});
