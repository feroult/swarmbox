// Where a person comes back to after signing in to an MCP server (docs/mcp.md): the authorization server sends the browser to /api/mcp/oauth/callback
// of the address the Studio was opened at. The core of the box ends the sign-in; this is the page that says so.
import { SECURITY_HEADERS } from './http-utils.mjs';
import { CoreRefusal, act } from './blocks.mjs';

export const CALLBACK_PATH = '/api/mcp/oauth/callback';
const LONGEST = 4096;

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

export async function handleMcpRoutes(req, res, url, pathname) {
  if (pathname !== CALLBACK_PATH || req.method !== 'GET') return false;
  const one = (k) => { const v = url.searchParams.get(k) || ''; return v.length <= LONGEST ? v : ''; };
  let done = null;
  let message = '';
  try {
    done = (await act('mcp', 'login_finish', null, { state: one('state'), code: one('code'), issuer: one('iss'), error: one('error'), error_description: one('error_description') }, { ms: 200000 })).result;
  } catch (err) {
    if (!(err instanceof CoreRefusal)) throw err;
    message = err.message;
  }
  res.writeHead(done ? 200 : 400, {
    ...SECURITY_HEADERS,
    'Content-Security-Policy': CALLBACK_CSP,
    'Content-Type': 'text/html; charset=utf-8',
    'Cache-Control': 'no-store',
    'Referrer-Policy': 'no-referrer',
  });
  res.end(callbackPage(Boolean(done), done && String(done.name || ''), message));
  return true;
}
