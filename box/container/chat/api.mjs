// The engine's door: HTTP with JSON on a unix socket of the run folder, which only the box's own user can open. No port, so no web page
// can reach it; the Web Studio (routes-chat.mjs) and swarmbox-tabs are its clients. A stream is one JSON object per line.
import { execFile } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { ChatError } from './engine.mjs';
import { transcript } from './transcript.mjs';

const MAX_BODY = 40 << 20;
const BEAT_MS = 15000;

async function bodyOf(req) {
  const parts = [];
  let size = 0;
  for await (const c of req) {
    size += c.length;
    if (size > MAX_BODY) throw new ChatError('too_big', 'the message is too big', 413);
    parts.push(c);
  }
  if (!size) return {};
  let o = null;
  try { o = JSON.parse(Buffer.concat(parts).toString('utf8')); } catch (_) {}
  if (!o || typeof o !== 'object') throw new ChatError('bad_body', 'JSON, please', 400);
  return o;
}

// The files under a folder Git does not know, the nearest first, up to a number that is read in a moment
async function walk(root, max = 5000) {
  const out = [];
  for (const queue = ['']; queue.length && out.length < max;) {
    const dir = queue.shift();
    const list = await fs.promises.readdir(path.join(root, dir), { withFileTypes: true }).catch(() => []);
    for (const f of list) {
      if (f.name.startsWith('.') || f.name === 'node_modules') continue;
      if (f.isDirectory()) queue.push(path.join(dir, f.name)); else out.push(path.join(dir, f.name));
    }
  }
  return out;
}

// The files of a folder that match some letters, the shortest paths first.
function filesOf(cwd, query) {
  const words = query.toLowerCase();
  const pick = (list) => list.filter((f) => f && f.toLowerCase().includes(words)).sort((a, b) => a.length - b.length || a.localeCompare(b)).slice(0, 20);
  return new Promise((resolve) => {
    execFile('git', ['-C', cwd, 'ls-files', '-co', '--exclude-standard'], { maxBuffer: 64 << 20, timeout: 5000 }, (err, out) => {
      if (!err) { resolve(pick(out.split('\n'))); return; }
      walk(cwd).then((list) => resolve(pick(list)));
    });
  });
}

export function createApi(engine) {
  // the conversations a list shows; with ?all=1 those of the services too (the core of the box asks so)
  const shown = (q) => (q.get('all') === '1' ? () => true : (S) => S.meta.listed !== false);
  const json = (res, code, o) => { res.writeHead(code, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(o)); };

  function stream(req, res, open) {
    res.writeHead(200, { 'Content-Type': 'application/x-ndjson' });
    const say = (o) => res.write(`${JSON.stringify(o)}\n`);
    const off = open(say);
    const beat = setInterval(() => res.write('\n'), BEAT_MS);
    req.on('close', () => { clearInterval(beat); off(); });
    res.on('error', () => {});
  }

  // From where the window stopped, when this engine still has the changes since; else everything.
  function streamOf(S, q) {
    return (say) => {
      const after = Number(q.get('after') ?? -1);
      const first = S.ops.length ? S.ops[0].n : S.seq + 1;
      say({ op: 'hello', boot: engine.boot });
      if (q.get('boot') === engine.boot && after >= 0 && after <= S.seq && first <= after + 1) {
        for (const o of S.ops) if (o.n > after) say(o);
      } else say(S.snapshot(Number(q.get('limit')) || undefined));
      S.subs.add(say);
      return () => S.subs.delete(say);
    };
  }

  return http.createServer(async (req, res) => {
    const url = new URL(req.url, 'http://chat');
    const [, v, kind, id, what, more] = url.pathname.split('/').map(decodeURIComponent);
    try {
      if (v !== 'v1') throw new ChatError('not_found', 'not here', 404);
      if (req.method === 'GET') {
        if (kind === 'health') { json(res, 200, { ok: true, boot: engine.boot, chats: engine.chats.size }); return; }
        if (kind === 'agents') { json(res, 200, { agents: await engine.agents() }); return; }
        if (kind === 'past') { json(res, 200, { past: await engine.past(url.searchParams.get('agent'), url.searchParams.get('cwd') || engine.env.HOME) }); return; }
        if (kind === 'files') { json(res, 200, { files: await filesOf(url.searchParams.get('cwd') || engine.env.HOME, url.searchParams.get('q') || '') }); return; }
        if (kind === 'stream') {
          stream(req, res, (say) => {
            const is = shown(url.searchParams);
            say({ op: 'chats', boot: engine.boot, chats: [...engine.chats.values()].filter(is).map((S) => S.summary()) });
            return engine.watch((o) => { if (o.listed !== false || url.searchParams.get('all') === '1') say(o); });
          });
          return;
        }
        if (kind === 'chats' && !id) { json(res, 200, { boot: engine.boot, chats: [...engine.chats.values()].filter(shown(url.searchParams)).map((S) => S.summary()) }); return; }
        if (kind === 'chats') {
          const S = engine.get(id);
          if (!what) { json(res, 200, S.summary()); return; }
          if (what === 'stream') { stream(req, res, streamOf(S, url.searchParams)); return; }
          if (what === 'text') { json(res, 200, { text: transcript(S, Number(url.searchParams.get('lines')) || 0) }); return; }
          if (what === 'prompts') { json(res, 200, { prompts: S.prompts() }); return; }
          if (what === 'facts') { json(res, 200, { boot: engine.boot, n: S.seq, chat: S.summary(), facts: S.factsAfter(url.searchParams.get('after') || '') }); return; }
          if (what === 'requests') { json(res, 200, { requests: S.requests() }); return; }
          if (what === 'items') {
            const page = S.older(url.searchParams.get('before') || '', Math.min(500, Number(url.searchParams.get('limit')) || 200));
            if (!page) throw new ChatError('no_such_item', 'no such item', 404);
            json(res, 200, page);
            return;
          }
          if (what === 'images') {
            const i = S.images.get(more);
            if (!i) throw new ChatError('no_such_image', 'no such picture', 404);
            res.writeHead(200, { 'Content-Type': i.mime });
            res.end(Buffer.from(i.data, 'base64'));
            return;
          }
        }
      } else if (req.method === 'POST' && kind === 'chats') {
        const body = await bodyOf(req);
        json(res, 200, { ok: true, ...(id === 'adopt' ? await engine.adopt(body) : id ? await engine.call(id, what, body) : await engine.create(body)) });
        return;
      }
      throw new ChatError('not_found', 'not here', 404);
    } catch (err) {
      if (res.headersSent) { res.end(); return; }
      if (err instanceof ChatError) json(res, err.status, { error: err.code, message: err.message, ...err.more });
      else json(res, 500, { error: err.code || 'internal', message: err.message });
    }
  });
}

export const socketOf = (env = process.env) => path.join(env.SB_RUN_DIR || '/tmp/swarmbox', 'chat', 'engine.sock');
