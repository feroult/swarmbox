// Settings > MCP (docs/mcp.md): the box's MCP servers through `swarmbox-mcp`. Every answer is the command's own JSON; a secret or a
// config travels on its standard input, never on its command line (another user's `ps` would see it). The OAuth callback is a GET the
// browser lands on after the authorization server: it finishes the login (its `state` is the one-use proof that this box started it)
// and answers a small page that tells the Settings page (BroadcastChannel, /mcp-callback.js) and closes itself. "Find a server" searches
// the MCP Registry through this server (mcp-registry.mjs); before a remote server is added, a probe says whether the box reaches it and
// how it signs in.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { runCommand } from './hc-client.mjs';
import { search as searchRegistry } from './mcp-registry.mjs';
import { SECURITY_HEADERS, readBody, sendJson } from './http-utils.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
export const MCP_NAME_RE = /^[a-z0-9][a-z0-9_-]{0,47}$/;
const KEY_RE = /^[A-Za-z_][A-Za-z0-9_]{0,63}$/;
const ACTIONS = new Set(['edit', 'enable', 'disable', 'remove', 'test', 'logout', 'secret', 'login']);
const SYNC_TIMEOUT_MS = 200000;   // a change runs `swarmbox-addon prepare --mcp` for every agent
const TEST_TIMEOUT_MS = 60000;
const READ_TIMEOUT_MS = 30000;
export const CALLBACK_PATH = '/api/mcp/oauth/callback';

export function mcpBin() {
  if (process.env.SWARMBOX_MCP_BIN) return process.env.SWARMBOX_MCP_BIN;
  if (fs.existsSync('/usr/local/bin/swarmbox-mcp')) return '/usr/local/bin/swarmbox-mcp';
  return path.resolve(HERE, '..', '..', 'scripts', 'swarmbox-mcp.py');
}

function parse(r) {
  try {
    const v = JSON.parse(String(r.stdout || '').trim().split('\n').pop() || '');
    return v && typeof v === 'object' ? v : null;
  } catch (_) {
    return null;
  }
}

// run(args, stdin, timeout): the command's JSON, or {ok:false, error, message} with the HTTP status it maps to
async function run(args, stdin = null, timeoutMs = SYNC_TIMEOUT_MS) {
  const r = await runCommand(mcpBin(), args, stdin, timeoutMs);
  const data = parse(r);
  if (r.ok && data) return { status: 200, data };
  return fromFailure(r, data);
}

function fromFailure(r, data) {
  if (data && data.ok === false) {
    const status = data.error === 'not_found' ? 404 : r.code === 2 ? 400 : 409;
    // its bad_url is about a server's address, not the Browser's (whose code has words of its own): its message shows
    const error = data.error === 'bad_url' ? 'mcp_bad_url' : data.error || 'mcp_failed';
    return { status, data: { error, message: data.message || 'swarmbox-mcp failed' } };
  }
  if (r.code === 124) return { status: 504, data: { error: 'mcp_timeout', message: 'swarmbox-mcp did not answer in time' } };
  const msg = String(r.stderr || r.stdout || 'swarmbox-mcp failed').trim().split('\n').pop().slice(0, 300);
  return { status: 502, data: { error: 'mcp_unavailable', message: msg } };
}

// the origin the browser sees (a tunnel's https name, a port of home): the one it sent, if it names this very host
export function redirectUriFor(origin, hostHeader) {
  let u;
  try { u = new URL(String(origin || '')); } catch (_) { return null; }
  if ((u.protocol !== 'http:' && u.protocol !== 'https:') || u.pathname !== '/' || u.search || u.hash || u.username) return null;
  if (!hostHeader || u.host.toLowerCase() !== String(hostHeader).trim().toLowerCase()) return null;
  return `${u.protocol}//${u.host}${CALLBACK_PATH}`;
}

function escapeHtml(s) {
  return String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

// The page after an authorization: no inline script (the policy allows only the Studio's own file), the result in data attributes.
export function callbackPage(ok, name, message) {
  const title = ok ? 'Connected' : 'Not connected';
  const text = ok ? `${name || 'The server'} is connected. The agents get it in their new sessions.` : (message || 'The authorization failed.');
  return `<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="dark"><title>${escapeHtml(title)} · SwarmBox MCP</title>
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#11111b;color:#cdd6f4;font:15px/1.5 system-ui,sans-serif}
main{max-width:30rem;padding:2rem;text-align:center}h1{font-size:1.3rem;margin:0 0 .5rem;color:${ok ? '#a6e3a1' : '#f38ba8'}}
a{color:#89b4fa}</style></head>
<body><main id="mcp-result" data-ok="${ok ? '1' : '0'}" data-name="${escapeHtml(name || '')}">
<h1>${escapeHtml(title)}</h1><p>${escapeHtml(text)}</p>
<p><a href="/?settings=mcp">Back to Settings › MCP</a></p></main>
<script src="/mcp-callback.js"></script></body></html>
`;
}

const CALLBACK_CSP = "default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'self'";

async function handleCallback(req, res, url) {
  const q = url.searchParams;
  const one = (k) => {
    const v = q.get(k);
    return v && v.length <= 4096 && !/[\u0000-\u001f\u007f]/.test(v) ? v : '';
  };
  const state = one('state');
  let ok = false;
  let name = '';
  let message = '';
  if (!/^[A-Za-z0-9_-]{8,128}$/.test(state)) {
    message = 'This answer carries no authorization this box started.';
  } else {
    // --opt=value: a value that starts with a dash stays a value (the code is useless without the verifier the box keeps)
    const args = ['login-finish', '--json', `--state=${state}`];
    if (one('error')) {
      args.push(`--error=${one('error')}`);
      if (one('error_description')) args.push(`--error-description=${one('error_description')}`);
    } else {
      args.push(`--code=${one('code')}`);
      if (one('iss')) args.push(`--iss=${one('iss')}`);
    }
    const r = await run(args);
    ok = r.status === 200 && r.data.ok !== false;
    name = ok ? String(r.data.name || '') : '';
    message = ok ? '' : String(r.data.message || 'The authorization failed.');
  }
  res.writeHead(ok ? 200 : 400, {
    ...SECURITY_HEADERS,
    'Content-Security-Policy': CALLBACK_CSP,
    'Content-Type': 'text/html; charset=utf-8',
    'Cache-Control': 'no-store',
    'Referrer-Policy': 'no-referrer',
  });
  res.end(callbackPage(ok, name, message));
  return true;
}

function bad(res, error, message) {
  sendJson(res, 400, { error, message });
  return true;
}

export async function handleMcpRoutes(req, res, url, pathname) {
  if (!pathname.startsWith('/api/mcp')) return false;

  if (pathname === CALLBACK_PATH && req.method === 'GET') return handleCallback(req, res, url);

  if (pathname === '/api/mcp' && req.method === 'GET') {
    const r = await run(['list', '--json'], null, READ_TIMEOUT_MS);
    sendJson(res, r.status, r.data);
    return true;
  }

  if (pathname === '/api/mcp/registry' && req.method === 'GET') {
    const q = String(url.searchParams.get('q') || '').trim();
    if (q.length < 2 || q.length > 100 || /[\u0000-\u001f\u007f]/.test(q)) return bad(res, 'mcp_bad_query', 'search with 2 to 100 characters');
    try {
      sendJson(res, 200, { query: q, ...(await searchRegistry(q)) });
    } catch (err) {
      sendJson(res, 502, { error: 'mcp_registry_unavailable', message: err.message || 'the MCP Registry cannot be reached' });
    }
    return true;
  }

  if (pathname === '/api/mcp/probe' && req.method === 'POST') {
    const body = await readBody(req, 8 * 1024).catch(() => ({}));
    const target = typeof body.url === 'string' ? body.url.trim() : '';
    if (!/^https?:\/\/[^\s/?#]+[^\s]*$/.test(target) || target.length > 2048) return bad(res, 'mcp_bad_url', 'the url must be an http:// or https:// address');
    // --url=value: a value that starts with a dash stays a value
    const r = await run(['probe', `--url=${target}`, '--json'], null, TEST_TIMEOUT_MS);
    sendJson(res, r.status, r.data);
    return true;
  }

  if (pathname === '/api/mcp/servers' && req.method === 'POST') {
    const body = await readBody(req, 64 * 1024);
    const name = typeof body.name === 'string' ? body.name.trim() : '';
    if (!MCP_NAME_RE.test(name)) return bad(res, 'bad_name', 'a name is lowercase letters, digits, - and _ (at most 48)');
    if (!body.config || typeof body.config !== 'object' || Array.isArray(body.config)) return bad(res, 'bad_config', 'no config');
    const spec = { config: body.config, replace: Boolean(body.replace) };
    if (body.secrets && typeof body.secrets === 'object' && !Array.isArray(body.secrets)) spec.secrets = body.secrets;
    const r = await run(['add', name, '--json'], JSON.stringify(spec));
    sendJson(res, r.status, r.data);
    return true;
  }

  const m = /^\/api\/mcp\/servers\/([^/]+)\/([a-z]+)$/.exec(pathname);
  if (m && req.method === 'POST') {
    let name = '';
    try { name = decodeURIComponent(m[1]); } catch (_) { name = ''; }
    const action = m[2];
    if (!MCP_NAME_RE.test(name)) return bad(res, 'bad_name', 'not a server name');
    if (!ACTIONS.has(action)) {
      sendJson(res, 404, { error: 'not_found', message: 'no such action' });
      return true;
    }
    const body = await readBody(req, 64 * 1024).catch(() => ({}));
    let r;
    if (action === 'edit') {
      const spec = {};
      if (body.config && typeof body.config === 'object' && !Array.isArray(body.config)) spec.config = body.config;
      if (body.secrets && typeof body.secrets === 'object' && !Array.isArray(body.secrets)) spec.secrets = body.secrets;
      r = await run(['edit', name, '--json'], JSON.stringify(spec));
    } else if (action === 'secret') {
      const key = typeof body.key === 'string' ? body.key : '';
      if (!KEY_RE.test(key)) return bad(res, 'bad_secret', 'not a secret name');
      if (body.unset) {
        r = await run(['secret', name, key, '--unset', '--json'], '');
      } else {
        const value = typeof body.value === 'string' ? body.value.trim() : '';
        if (!value || value.length > 16384 || /[\u0000-\u001f\u007f]/.test(value)) return bad(res, 'bad_secret', 'the value must be one line of text');
        r = await run(['secret', name, key, '--json'], `${value}\n`);
      }
    } else if (action === 'login') {
      const redirect = redirectUriFor(body.origin, req.headers.host);
      if (!redirect) return bad(res, 'bad_origin', 'the origin must be the address of this Web Studio');
      r = await run(['login', name, '--redirect-uri', redirect, '--json'], null, TEST_TIMEOUT_MS);
    } else if (action === 'test') {
      // a test that ran is an answer, whether the server passed or not (its JSON has `tools`): the page shows its result
      const t = await runCommand(mcpBin(), ['test', name, '--json'], null, TEST_TIMEOUT_MS + 5000);
      const data = parse(t);
      r = data && Array.isArray(data.tools) ? { status: 200, data } : fromFailure(t, data);
    } else {
      r = await run([action, name, '--json']);
    }
    sendJson(res, r.status, r.data);
    return true;
  }
  return false;
}
