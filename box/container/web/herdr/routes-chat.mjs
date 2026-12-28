// The page's way to the chat engine (chat/api.mjs), which listens on a unix socket no page can reach: `/api/chat/<path>` is the engine's
// `/v1/<path>`, and `/ws/chat/<id>` its stream of one conversation, a message per change. The gateway has checked the origin of both.
// A conversation is made and closed as a tab (POST and DELETE /api/tabs): routes-tabs.mjs asks the same questions about worktrees, then
// createChat here makes it.
import http from 'node:http';
import { CHAT_ID_RE, chatsOf } from './chat-link.mjs';
import { noteRecentDir, writeActiveTab } from './hc-client.mjs';
import { SECURITY_HEADERS, sendJson } from './http-utils.mjs';

const READS = /^(agents|past|files|chats\/c\d+(\/(items|text|images\/[0-9a-f]{16}))?)$/;
const CALLS = /^chats\/(adopt|c\d+\/(prompt|unwant|stop|answer|model|effort|mode|task|sleep|terminal|chat))$/;
const MAX_QUEUED = 8 << 20;    // what a slow page may have waiting before the engine is told to wait too
const BEAT_MS = 8000;          // a connection says it is alive this often, so the page can tell a dead one from a quiet agent (app/chat.js)
const NO_ENGINE = { error: 'chat_off', message: 'the chat engine does not answer' };

export function handleChatRoutes(req, res, url, pathname, { hc }) {
  if (!pathname.startsWith('/api/chat/')) return false;
  const where = pathname.slice('/api/chat/'.length);
  const known = req.method === 'GET' ? READS.test(where) : req.method === 'POST' && CALLS.test(where);
  if (!known) { sendJson(res, 404, { error: 'not_found', message: 'no such call' }); return true; }
  if (!hc.chats) { sendJson(res, 503, NO_ENGINE); return true; }
  const up = http.request({
    socketPath: hc.chats.socketPath, method: req.method, path: `/v1/${where}${url.search}`,
    headers: { 'Content-Type': 'application/json', ...(req.rawBody ? { 'Content-Length': req.rawBody.length } : req.headers['content-length'] ? { 'Content-Length': req.headers['content-length'] } : {}) },
  }, (r) => {
    const picture = r.statusCode === 200 && /^image\/(png|jpeg|gif|webp)$/.test(r.headers['content-type'] || '');
    res.writeHead(r.statusCode, {
      ...SECURITY_HEADERS,
      'Content-Type': picture ? r.headers['content-type'] : 'application/json; charset=utf-8',
      'Cache-Control': picture ? 'private, max-age=86400, immutable' : 'no-store', // a picture's name is its hash
    });
    r.pipe(res);
  });
  up.on('error', () => { if (!res.headersSent) sendJson(res, 503, NO_ENGINE); else res.destroy(); });
  res.on('close', () => up.destroy());
  if (req.rawBody) up.end(req.rawBody); else req.pipe(up); // the page's own calls are read already (box-actions.mjs)
  return true;
}

/** The agent in a chat instead of a terminal (docs/chat-mode.md): the folder and the worktree were chosen as for a tab. */
export async function createChat(body, { agent, cwd, requestedCwd, labels, createdWorktree }, { hc, worktreeHub, runWt }) {
  delete labels['swarmbox.persist'];
  const own = Object.fromEntries(['mode', 'model', 'effort', 'resume_id', 'context', 'text', 'images'].filter((k) => body[k] !== undefined).map((k) => [k, body[k]]));
  if (own.resume_id) own.resume = own.resume_id;
  delete own.resume_id;
  let made;
  try {
    made = await chatsOf(hc).request('POST', 'chats', { agent, cwd, labels, ...own });
  } catch (err) {
    if (createdWorktree) await runWt(['remove', createdWorktree.path]).catch(() => {}); // made for this chat, nothing in it
    throw err;
  }
  writeActiveTab(made.id, { by: 'studio', reason: 'open' });
  if (body.cwd) noteRecentDir(requestedCwd);
  if (createdWorktree) worktreeHub.refreshPendingWorktrees();
  const row = { address: made.id, kind: 'chat', cwd, labels };
  return { status: 201, body: { ...row, terminal: row, ...(made.refused ? { refused: made.refused } : {}), ...(createdWorktree ? { worktree: createdWorktree } : {}) } };
}

export const chatOfSocket = (pathname) => {
  const id = pathname.startsWith('/ws/chat/') ? pathname.slice('/ws/chat/'.length) : '';
  return CHAT_ID_RE.test(id) ? id : '';
};

// Closes: 4404 the chat is gone, 1013 the engine is away (try again).
export function handleChatSocket(ws, id, url, { hc, beatMs = BEAT_MS }) {
  if (!hc.chats) { ws.close(1013); return; }
  const q = new URLSearchParams();
  for (const k of ['after', 'boot', 'limit']) if (url.searchParams.has(k)) q.set(k, url.searchParams.get(k));
  const up = http.get({ socketPath: hc.chats.socketPath, path: `/v1/chats/${id}/stream?${q}` });
  let timer = null;
  const beat = setInterval(() => { if (ws.readyState === 1) ws.send('{"op":"beat"}'); }, beatMs);
  up.on('error', () => ws.close(1013));
  up.on('response', (r) => {
    if (r.statusCode !== 200) { r.resume(); ws.close(r.statusCode === 404 ? 4404 : 1013); return; }
    let rest = '';
    r.setEncoding('utf8');
    r.on('data', (chunk) => {
      const lines = (rest + chunk).split('\n');
      rest = lines.pop();
      for (const line of lines) {
        if (line && ws.readyState === 1) ws.send(line);
        if (line.startsWith('{"op":"gone"')) { ws.close(4404); return; }
      }
      if (ws.bufferedAmount < MAX_QUEUED || timer) return;
      r.pause();
      timer = setInterval(() => {
        if (ws.bufferedAmount > MAX_QUEUED / 2) return;
        clearInterval(timer);
        timer = null;
        r.resume();
      }, 100);
    });
    r.on('error', () => {});
    r.on('close', () => ws.close(1013));
  });
  ws.on('close', () => { clearInterval(timer); clearInterval(beat); up.destroy(); });
}
