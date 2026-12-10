// Web UI HTTP gateway dispatcher: origin guard, vendor assets, domain route dispatch, and static frontend serving.

import fs from 'node:fs';
import path from 'node:path';
import {
  ApiError,
  MIME,
  PUBLIC_DIR,
  SECURITY_HEADERS,
  VENDOR_ASSETS,
  checkSameOrigin,
  detectImageFormat,
  isLoopbackAddress,
  sendJson,
  sendNotFound,
  serveFile,
  validateOpenUrl,
} from './http-utils.mjs';
import { handleBoxRoutes } from './routes-box.mjs';
import { handleBrowserRoutes } from './routes-browser.mjs';
import { handleMcpRoutes } from './routes-mcp.mjs';
import { isMobilePath } from './studio-watching.mjs';
import { handlePreviewsRoutes } from './previews-gallery.mjs';
import { handleSystemRoutes } from './routes-system.mjs';
import { handleTabAndPinRoutes } from './routes-tabs.mjs';
import { handleWorktreeRoutes } from './routes-worktrees.mjs';

export {
  checkSameOrigin,
  isLoopbackAddress,
  validateOpenUrl,
  detectImageFormat,
};

// What a 500 says of a real failure: its first line, a capitalized first word lowercased, with no absolute path of the box in it (the log has the whole error).
export function internalMessage(err) {
  const line = String((err && err.message) || '').split('\n')[0].trim()
    .replace(/(^|[\s'"`(=])\/[^\s'"`):,]*/g, '$1<path>');
  if (!line) return 'the Web Studio failed to answer';
  const first = /^[A-Z][a-z]/.test(line) ? line.charAt(0).toLowerCase() : line.charAt(0); // "Boom", not "ENOENT"
  return first + line.slice(1).replace(/\.$/, '');
}

const BUNDLED_ENTRIES = new Set(['/app.js', '/viewer.js', '/previews.js', '/browser.js']);

export function createHttpHandler(ctx) {
  return async (req, res) => {
    const url = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
    const pathname = url.pathname;

    try {
      // Origin guard on all mutating API routes
      if (pathname.startsWith('/api/') && req.method !== 'GET' && req.method !== 'HEAD') {
        if (!checkSameOrigin(req)) {
          return sendJson(res, 403, { error: 'bad_origin', message: 'cross-origin calls are not allowed' });
        }
      }

      const vendorFile = VENDOR_ASSETS.get(pathname);
      if (vendorFile) return serveFile(res, vendorFile, true);

      // The mobile API, its own rules (routes-mobile.mjs). Chosen on the raw path, before any decoding: whatever is under /m/
      // is the mobile side's or nothing, so a path that would decode elsewhere (/m/v1/%2e%2e/api/...) never reaches a route.
      if (isMobilePath(req.url)) {
        if (typeof ctx.handleMobile === 'function') {
          if (await ctx.handleMobile(req, res, url, pathname, ctx)) return;
        } else if (ctx.mobile) {
          const { handleMobileRoutes } = await import('./routes-mobile.mjs');
          if (await handleMobileRoutes(req, res, url, pathname, ctx)) return;
        }
        return sendNotFound(req, res); // as a missing file: a box with the mobile side shut looks like one without it
      }
      if (await handleBoxRoutes(req, res, url, pathname)) return;
      if (await handleMcpRoutes(req, res, url, pathname)) return;
      if (await handleBrowserRoutes(req, res, url, pathname)) return;
      if (await handlePreviewsRoutes(req, res, pathname, ctx)) return;
      if (await handleSystemRoutes(req, res, url, pathname, ctx)) return;
      if (await handleTabAndPinRoutes(req, res, url, pathname, ctx)) return;
      if (await handleWorktreeRoutes(req, res, url, pathname, ctx)) return;

      // The usage page (/usage): the agents' tokens over time and per worktree, agent or model, from GET /api/usage
      if (pathname === '/usage' && (req.method === 'GET' || req.method === 'HEAD')) {
        return serveFile(res, path.join(PUBLIC_DIR, 'usage.html'), false);
      }

      // Standalone fullscreen viewer route (/view?path=...)
      if (pathname === '/view' && (req.method === 'GET' || req.method === 'HEAD')) {
        return serveFile(res, path.join(PUBLIC_DIR, 'view.html'), false);
      }

      // Static frontend assets
      if (pathname === '/favicon.ico') return serveFile(res, path.join(PUBLIC_DIR, 'favicon.svg'), true);
      // The image bundles each ES module graph into public/dist/ (npm run build), so /app.js and /viewer.js are one
      // request each instead of one per module; a checkout without a build serves the modular source unchanged.
      if (BUNDLED_ENTRIES.has(pathname)) {
        const bundled = path.join(PUBLIC_DIR, 'dist', pathname.slice(1));
        if (fs.existsSync(bundled)) return serveFile(res, bundled, false);
      }
      const rel = pathname === '/' ? 'index.html' : pathname.replace(/^\/+/, '');
      const safePath = path.normalize(path.join(PUBLIC_DIR, rel));
      if (safePath !== PUBLIC_DIR && !safePath.startsWith(PUBLIC_DIR + path.sep)) {
        res.writeHead(403, { ...SECURITY_HEADERS, 'Content-Type': 'text/plain; charset=utf-8' });
        return res.end('Forbidden');
      }
      // Only a file of public/ is served; anything else (an unknown page, a folder, a missing asset) is a not-found answer.
      let isFile = false;
      try { isFile = fs.statSync(safePath).isFile(); } catch (_) {}
      if (!isFile) return sendNotFound(req, res);
      return serveFile(res, safePath, false);
    } catch (err) {
      if (err instanceof ApiError) return sendJson(res, err.status, { error: err.code, message: err.message });
      console.error(`web: ${req.method} ${pathname} failed:`, (err && err.stack) || err);
      return sendJson(res, 500, { error: 'internal', message: internalMessage(err) });
    }
  };
}
