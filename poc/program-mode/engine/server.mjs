// The engine: the conversations of the box, their agents in program mode, and the page that shows them. 127.0.0.1:$PORT (4500).
import { spawn, execFile, execFileSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import net from 'node:net';
import path from 'node:path';
import readline from 'node:readline';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';
import { Session } from './session.mjs';
import claude from './claude.mjs';
import agy from './agy.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url)); const WEB = path.join(HERE, '../web'); const STUDIO = '/usr/local/share/swarmbox/herdr-web/public';
const STATE = process.env.STATE || `${process.env.HOME}/poc/pm/state`; const PORT = +(process.env.PORT || 4500); const SLEEP = +(process.env.SLEEP_MIN || 30) * 60e3;
const { WebSocketServer } = createRequire('/usr/local/share/swarmbox/herdr-web/package.json')('ws'); const wss = new WebSocketServer({ noServer: true });
const AGENTS = { claude, agy }; const all = new Map(); const streams = new Set();
fs.mkdirSync(STATE, { recursive: true, mode: 0o700 });
const tabs = (...a) => new Promise((ok) => execFile('swarmbox-tabs', a, { timeout: 15000 }, (e, out) => { try { ok(JSON.parse(out)); } catch { ok({ err: 'tabs', msg: e?.message }); } }));
const write = (S, d, v) => { fs.appendFileSync(`${S.dir}/log.jsonl`, `${JSON.stringify({ t: Date.now(), d, v })}\n`); S.offset = fs.statSync(`${S.dir}/log.jsonl`).size; S.feed({ t: Date.now(), d, v }); };

function attach(S) { // to a holder that is there; resolves when the log was read
  return new Promise((ok) => {
    const c = net.connect(`${S.dir}/sock`); let live = false;
    c.on('error', () => ok(false));
    c.on('connect', () => { S.sock = c; c.write(`${JSON.stringify({ from: S.offset })}\n`); });
    c.on('close', () => { if (S.sock === c) S.sock = null; S.onEnd?.(); S.onEnd = null; });
    readline.createInterface({ input: c }).on('error', () => {}).on('line', (l) => {
      if (l === '{"d":"live"}') { live = true; pump(S); ok(true); return; }
      S.offset += Buffer.byteLength(l) + 1; S.feed(JSON.parse(l)); if (live) pump(S);
    });
  });
}
const send = (S, list) => { if (list.length) S.sock?.write(`${JSON.stringify({ send: list })}\n`); };
function pump(S) { // what the state owes the agent, once each: the answer comes back through the log
  if (!S.sock) return;
  const owed = S.a.next(S).filter((m) => { const k = m.method || m.request?.subtype || m.response?.request_id; const at = `${S.info.seg}:${k}`; if (Date.now() - (S.owed.get(at) || 0) < 300) return false; S.owed.set(at, Date.now()); return true; });
  send(S, owed); if (S.a.ready(S)) for (const f of S.outbox.splice(0)) send(S, f());
}
async function up(S, again = false) {
  if (S.sock) return true; if (S.starting) return S.starting;
  if (S.info.place === 'terminal') throw new Error('it is open in the terminal');
  S.starting = (async () => {
    const id = S.info.nativeId; const c = S.a.command(S, id);
    fs.writeFileSync(`${S.dir}/start.json`, JSON.stringify({ ...c, cwd: S.info.cwd, resume: id ? { id, again } : null }), { mode: 0o600 });
    S.offset = fs.existsSync(`${S.dir}/log.jsonl`) ? fs.statSync(`${S.dir}/log.jsonl`).size : 0;
    spawn(process.execPath, [path.join(HERE, 'holder.mjs'), S.dir], { detached: true, stdio: 'ignore' }).unref();
    for (let i = 0; i < 100; i += 1) { await new Promise((r) => setTimeout(r, 30)); if (fs.existsSync(`${S.dir}/sock`) && await attach(S)) return true; }
    throw new Error('the agent did not start');
  })().finally(() => { S.starting = null; });
  return S.starting;
}
const down = (S) => new Promise((ok) => { if (!S.sock) { ok(); return; } S.onEnd = ok; S.sock.write('{"stop":true}\n'); });
const act = async (S, f) => { await up(S); S.outbox.push(f); pump(S); };

function add(id, meta) {
  const S = new Session(id, meta, AGENTS[meta.agent]); Object.assign(S, { dir: `${STATE}/${id}`, offset: 0, outbox: [], owed: new Map(), used: Date.now() }); S.patch({ modes: S.a.modes });
  all.set(id, S); let due = null; S.subs.add(() => { S.used = Date.now(); due ??= setTimeout(() => { due = null; for (const s of streams) s.all(S.summary()); }, 60); }); return S;
}
function readLog(S) { try { const b = fs.readFileSync(`${S.dir}/log.jsonl`); for (const l of b.toString().split('\n')) if (l) { try { S.feed(JSON.parse(l)); } catch { /* a torn last line */ } } S.offset = b.length; } catch { /* no log yet */ } }

// The terminal: the same conversation in the agent's own screen, a normal tab of the box. One process at a time.
async function toTerminal(S) {
  if (S.info.turn) throw new Error('it is working: stop it or wait'); if (!S.info.nativeId && !S.info.login) await up(S);
  if (!S.info.nativeId && !S.info.login) throw new Error('there is no conversation yet: send a message first');
  await down(S); const cmd = S.a.terminal(S); S.tail = S.a.record ? { file: S.a.record(S), at: size(S.a.record(S)) } : null;
  try { execFileSync('bash', [`/usr/local/lib/swarmbox/addons/${S.a.addon}/agent/trust.sh`, S.info.cwd]); } catch { /* it will ask */ }
  const o = await tabs('open', '--name', `${(S.summary().title || 'chat').slice(0, 20).replace(/[^\w -]/g, '')} ${S.id.slice(0, 4)}`, '--cwd', S.info.cwd, '--focus'); if (o.err) throw new Error(o.msg || o.err);
  await tabs('send', o.tab, '--run', `${process.env.TERMINAL_PRE || ''}${cmd}; exit`); write(S, 'place', { place: 'terminal', tab: o.tab }); return o.tab;
}
const size = (f) => { try { return fs.statSync(f).size; } catch { return 0; } };
function follow(S) { // what the terminal wrote since
  if (!S.tail) return; const t = S.tail; const end = size(t.file); if (end <= t.at) return;
  const b = Buffer.alloc(end - t.at); const fd = fs.openSync(t.file, 'r'); fs.readSync(fd, b, 0, b.length, t.at); fs.closeSync(fd); const cut = b.lastIndexOf(10) + 1; t.at += cut;
  for (const l of b.subarray(0, cut).toString().split('\n')) if (l) { try { const v = JSON.parse(l); if (/^(user|assistant|system|ai-title)$/.test(v.type)) write(S, 'hist', v); } catch { /* not a line */ } }
}
async function toChat(S, gone) {
  let nativeId; try { nativeId = JSON.parse(fs.readFileSync(`/tmp/swarmbox/tabs/${S.info.tab}.session.json`, 'utf8')).session_id; } catch { /* the agent does not say */ }
  if (!gone) { await tabs('close', S.info.tab); await new Promise((r) => setTimeout(r, 500)); }
  if (nativeId && S.a.record && nativeId !== S.info.nativeId) { S.info.nativeId = nativeId; S.wipe(); S.tail = { file: S.a.record(S), at: 0 }; } // a /clear or a /resume in the terminal
  follow(S); S.tail = null; write(S, 'place', { place: 'chat', nativeId }); if (!S.a.record) await up(S, true);
}
setInterval(async () => {
  const inTab = [...all.values()].filter((S) => S.info.place === 'terminal'); if (!inTab.length) return;
  for (const S of inTab) { S.tail ??= S.a.record ? { file: S.a.record(S), at: size(S.a.record(S)) } : null; follow(S); }
  const l = await tabs('list'); if (!Array.isArray(l)) return; for (const S of inTab) if (S.info.place === 'terminal' && !S.moving && !l.some((t) => t.tab === S.info.tab)) await toChat(S, true).catch(() => {});
}, 700);
setInterval(() => { for (const S of all.values()) if (S.sock && !S.info.turn && !S.asks.size && !S.info.tasks.length && Date.now() - S.used > SLEEP) down(S); }, 20000);

const calls = {
  async new({ agent, cwd, mode, model, resume, text, images }) {
    if (!AGENTS[agent]) throw new Error('no such agent'); cwd = path.resolve(cwd.replace(/^~/, process.env.HOME)); if (!fs.statSync(cwd).isDirectory()) throw new Error('not a folder');
    const id = randomBytes(4).toString('hex'); const meta = { agent, cwd, mode: mode || AGENTS[agent].bypass, model: model || null }; fs.mkdirSync(`${STATE}/${id}`, { mode: 0o700 }); fs.writeFileSync(`${STATE}/${id}/meta.json`, JSON.stringify(meta)); const S = add(id, meta);
    if (resume) { S.meta.resume = resume; write(S, 'place', { place: 'chat', nativeId: resume }); if (S.a.record) { S.tail = { file: S.a.record(S), at: 0 }; follow(S); S.tail = null; } }
    await up(S, !!resume); if (text) await calls.prompt(S, { text, images }); for (const s of streams) s.all(S.summary()); return { id };
  },
  async prompt(S, { text, images }) { if (!text?.trim() && !images?.length) throw new Error('nothing to send'); await act(S, () => S.a.prompt(S, text, images)); return {}; },
  async stop(S) { if (S.sock) send(S, S.a.stop(S)); return {}; },
  async answer(S, r) { const a = S.asks.get(r.ask); if (!a || a.given) throw new Error('already answered'); if (r.option && a.options && r.option !== 'cancel' && !a.options.some((o) => o.id === r.option)) throw new Error('not an option'); a.given = true; send(S, S.a.answer(S, a, r)); return {}; },
  async model(S, { model }) { await act(S, () => S.a.setModel(S, model)); return {}; },
  async effort(S, { effort }) { await act(S, () => S.a.setEffort(S, effort)); return {}; },
  async mode(S, { mode }) { if (S.a.restartFor?.(S, mode)) { if (S.info.turn) throw new Error('it is working: this mode needs a pause'); await down(S); S.patch({ mode }); S.meta.mode = mode; fs.writeFileSync(`${S.dir}/meta.json`, JSON.stringify(S.meta)); await up(S); } else await act(S, () => S.a.setMode(S, mode)); return {}; },
  async task(S, { task }) { send(S, S.a.stopTask?.(S, task) || []); return {}; },
  async title(S, { title }) { if (S.sock) throw new Error('later'); write(S, 'title', title); return {}; },
  async terminal(S) { S.moving = true; try { return { tab: await toTerminal(S) }; } finally { S.moving = false; } },
  async chat(S) { if (S.info.place !== 'terminal') return {}; S.moving = true; try { await toChat(S); } finally { S.moving = false; } return {}; },
  async sleep(S) { if (S.info.turn) throw new Error('it is working'); await down(S); return {}; },
  async close(S) { await down(S); all.delete(S.id); fs.renameSync(S.dir, `${STATE}/closed-${S.id}`); for (const s of streams) s.all({ id: S.id, gone: true }); return {}; },
};

for (const id of fs.readdirSync(STATE).filter((d) => /^[0-9a-f]{8}$/.test(d))) {
  try { const S = add(id, JSON.parse(fs.readFileSync(`${STATE}/${id}/meta.json`, 'utf8'))); readLog(S); if (fs.existsSync(`${S.dir}/sock`)) { S.offset = size(`${S.dir}/log.jsonl`); if (!(await attach(S))) { fs.unlinkSync(`${S.dir}/sock`); if (S.info.proc) write(S, 'end', { code: 'the box stopped' }); } } else if (S.info.proc) write(S, 'end', { code: 'the box stopped' }); } catch (e) { console.error(id, e.message); }
}

// Everything a window needs, from where it stopped: the page takes it by WebSocket, the tests by a plain event stream.
function stream(url, say) {
  const S = all.get(url.searchParams.get('s')); const after = +(url.searchParams.get('after') || -1); const me = { all: (o) => say({ op: 'chat', chat: o }) };
  say({ op: 'chats', chats: [...all.values()].map((x) => x.summary()), agents: Object.fromEntries(Object.entries(AGENTS).map(([k, a]) => [k, { label: a.label, modes: a.modes, bypass: a.bypass }])), boot: BOOT });
  let f; if (S) { const old = after >= 0 && url.searchParams.get('boot') === BOOT && (S.ops[0]?.n ?? 0) <= after + 1; if (old) for (const o of S.ops) { if (o.n > after) say(o); } else say({ op: 'all', n: S.seq, items: S.items, asks: [...S.asks.values()], info: S.info }); S.subs.add(f = say); }
streams.add(me); return () => { streams.delete(me); if (f) S.subs.delete(f); };
}
const same = (rq) => { const o = rq.headers.origin; return !o || [rq.headers['x-forwarded-host'], rq.headers.host].includes(new URL(o).host); }; // the box's preview proxy rewrites the page's own origin to the inner address

const TYPES = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.webmanifest': 'application/manifest+json', '.png': 'image/png' };
http.createServer(async (rq, rs) => {
  const url = new URL(rq.url, 'http://x'); const json = (code, o) => { rs.writeHead(code, { 'content-type': 'application/json', 'cache-control': 'no-store' }); rs.end(JSON.stringify(o)); };
  try {
    if (url.pathname === '/api/stream') {
      rs.writeHead(200, { 'content-type': 'text/event-stream', 'cache-control': 'no-cache, no-transform', 'x-accel-buffering': 'no' }); const say = (o) => rs.write(`data: ${JSON.stringify(o)}\n\n`);
      const off = stream(url, say); const beat = setInterval(() => rs.write(': \n\n'), 15000); rq.on('close', () => { clearInterval(beat); off(); }); return;
    }
    if (url.pathname === '/api/past') { const cwd = path.resolve((url.searchParams.get('cwd') || '').replace(/^~/, process.env.HOME)); json(200, AGENTS[url.searchParams.get('agent')].past(cwd).sort((a, b) => b.at - a.at).slice(0, 30)); return; }
    if (url.pathname === '/api/files') { const S = all.get(url.searchParams.get('s')); const q = (url.searchParams.get('q') || '').toLowerCase(); let l = []; try { l = execFileSync('git', ['-C', S.info.cwd, 'ls-files', '-co', '--exclude-standard'], { encoding: 'utf8', maxBuffer: 3e7 }).split('\n'); } catch { l = fs.readdirSync(S.info.cwd); } json(200, l.filter((f) => f && f.toLowerCase().includes(q)).sort((a, b) => a.length - b.length).slice(0, 12)); return; }
    if (rq.method === 'POST' && url.pathname.startsWith('/api/')) {
      if (!same(rq)) { json(403, { error: 'another site' }); return; }
      if (!/^application\/json/.test(rq.headers['content-type'] || '')) { json(415, { error: 'json, please' }); return; }
      let raw = ''; for await (const c of rq) { raw += c; if (raw.length > 3e7) throw new Error('too big'); } const body = JSON.parse(raw || '{}'); const [, , what, id] = url.pathname.split('/');
      if (!Object.hasOwn(calls, what)) { json(404, { error: 'no such call' }); return; } if (what === 'new') { json(200, await calls.new(body)); return; }
      const S = all.get(id); if (!S) { json(404, { error: 'no such chat' }); return; } json(200, await calls[what](S, body)); return;
    }
    const p = path.normalize(url.pathname === '/' ? '/index.html' : url.pathname); const f = [WEB, STUDIO].map((d) => d + p).find((x) => fs.existsSync(x) && fs.statSync(x).isFile());
    if (!f) { json(404, { error: 'not here' }); return; } rs.writeHead(200, { 'content-type': TYPES[path.extname(f)] || 'application/octet-stream', 'cache-control': 'no-cache', 'content-security-policy': "default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; frame-ancestors 'self'" }); fs.createReadStream(f).pipe(rs);
  } catch (e) { json(400, { error: e.message }); }
}).on('upgrade', (rq, sock, head) => {
  const url = new URL(rq.url, 'http://x'); if (url.pathname !== '/api/stream' || !same(rq)) { sock.destroy(); return; }
  wss.handleUpgrade(rq, sock, head, (w) => { const off = stream(url, (o) => w.send(JSON.stringify(o))); const beat = setInterval(() => w.ping(), 15000); w.on('error', () => {}); w.on('close', () => { clearInterval(beat); off(); }); });
}).listen(PORT, '127.0.0.1', () => console.log(`engine on ${PORT}, ${all.size} chats`));
const BOOT = randomBytes(4).toString('hex');
