// The few pages the gateway writes itself: a preview that is not there, the Studio still starting.

// Framed by its own origin only, and nothing about this address told to another one.
export const PAGE_HEADERS = {
  'Content-Security-Policy': "frame-ancestors 'self'",
  'X-Frame-Options': 'SAMEORIGIN',
  'Referrer-Policy': 'same-origin',
  'Cross-Origin-Opener-Policy': 'same-origin',
  'X-Content-Type-Options': 'nosniff',
  'Cache-Control': 'no-store',
};

export const escapeHtml = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

/**
 * `text` is HTML. `frame`: who may frame it besides itself (the Studio, for the page of a preview whose server is down, which shows where the preview would).
 * `again`: seconds after which the page asks again by itself.
 */
export function sendPage(res, status, title, text, { frame = null, again = 0 } = {}) {
  const body = `<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="color-scheme" content="light dark">`
    + `<title>${escapeHtml(title)}</title><body style="font:15px/1.5 system-ui,sans-serif;max-width:40rem;margin:3rem auto;padding:0 16px">`
    + `<h1 style="font-size:1.2rem">${escapeHtml(title)}</h1><p>${text}</p></body>`;
  const headers = { ...PAGE_HEADERS, 'Content-Type': 'text/html; charset=utf-8', 'Content-Length': Buffer.byteLength(body), ...(again ? { Refresh: String(again), 'Retry-After': String(again) } : {}) };
  if (frame) {
    headers['Content-Security-Policy'] = ["frame-ancestors 'self'", ...frame].join(' ');
    delete headers['X-Frame-Options'];
  }
  res.writeHead(status, headers);
  res.end(body);
}
