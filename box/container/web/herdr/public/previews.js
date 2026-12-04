// The previews gallery page (/previews, previews.html): the shared previews and the servers detected in the box, from
// GET /api/previews (previews-gallery.mjs), polled while the page is visible. In the Studio's Previews panel (?embed=1,
// page-panel.js) Open shows the preview in the panel itself when the Studio may frame it (in_panel), ↗ in a browser tab, and
// Esc closes the panel.

import { applyI18n, t } from './app/i18n.js';

const POLL_MS = 5000;
const EMBED = typeof document !== 'undefined' && document.body?.classList.contains('embed');
// Whether the Studio may show a preview in its panel (GET /api/previews in_panel): else Open keeps its browser tab.
let inPanel = false;
let lastOk = 0;
let lastErr = '';

function statusText(status) {
  return t(`previews.status_${status}`);
}

function el(tag, attrs, ...kids) {
  const n = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs || {})) {
    if (k === 'class') n.className = v;
    else if (k.startsWith('on')) n.addEventListener(k.slice(2), v);
    else n.setAttribute(k, v);
  }
  for (const k of kids) if (k != null && k !== '') n.append(k);
  return n;
}

// At home the page is on localhost: the local address; through the tunnel, the public one.
export function bestUrl(urls, hostname = location.hostname) {
  const h = hostname;
  const home = h === 'localhost' || h === '127.0.0.1' || h === '[::1]' || h.endsWith('.localhost');
  return (home ? urls.local[0] : urls.public[0]) || urls.local[0] || '';
}

async function copy(text, btn) {
  try {
    await navigator.clipboard.writeText(text);
  } catch (_) {
    const ta = el('textarea', {}, text);
    document.body.append(ta);
    ta.select();
    try { document.execCommand('copy'); } catch (_) {}
    ta.remove();
  }
  const was = btn.textContent;
  btn.textContent = t('previews.copied');
  setTimeout(() => { btn.textContent = was; }, 1200);
}

function card(p) {
  const head = el('div', { class: 'head' },
    el('span', { class: 'port' }, `:${p.port}`),
    p.name ? el('span', { class: 'name' }, p.name) : null,
    el('span', { class: 'title', title: p.title || '' }, p.title || ''));
  const health = [statusText(p.status)];
  if (p.http_status) health.push(`HTTP ${p.http_status}`);
  if (p.status !== 'down') health.push(t('previews.latency', { ms: p.latency_ms }));
  const sub = el('div', { class: 'sub' }, el('span', {}, health.join(' · ')));
  if (p.repo) {
    sub.append(el('span', { title: p.repo.cwd || p.repo.root }, p.repo.name + (p.repo.branch ? ` @ ${p.repo.branch}` : '')));
    if (p.repo.is_worktree) sub.append(el('span', { class: 'badge' }, t('previews.worktree')));
  }
  if (p.command) sub.append(el('code', { class: 'cmd', title: p.command }, p.command));
  const actions = el('div', { class: 'actions' });
  if (p.shared) {
    const url = bestUrl(p.urls);
    const open = el('a', { class: 'btn primary', href: url, target: '_blank', rel: 'noopener' }, t('previews.open'));
    if (EMBED && inPanel) {
      // A plain click opens it in the panel; a Ctrl/Cmd/Shift or middle click keeps the link's own browser tab.
      open.addEventListener('click', (ev) => {
        if (ev.button !== 0 || ev.ctrlKey || ev.metaKey || ev.shiftKey || ev.altKey) return;
        ev.preventDefault();
        window.parent.postMessage({ type: 'panel:preview', url, title: p.name || p.title || `:${p.port}` }, location.origin);
      });
    }
    actions.append(open);
    if (EMBED) {
      actions.append(el('a', { class: 'btn tab', href: url, target: '_blank', rel: 'noopener', title: t('previews.open_tab'),
        'aria-label': t('previews.open_tab') }, '↗'));
    }
    actions.append(el('button', { type: 'button', onclick: (ev) => copy(url, ev.currentTarget) }, t('previews.copy_link')));
  } else {
    const cmd = `swarmbox-preview ${p.port}`;
    actions.append(el('button', { type: 'button', title: cmd, onclick: (ev) => copy(cmd, ev.currentTarget) }, t('previews.copy_share')));
  }
  const label = statusText(p.status);
  return el('div', { class: 'card', 'data-port': String(p.port) },
    el('span', { class: 'dot', 'data-status': p.status, title: label, role: 'img', 'aria-label': label }),
    el('div', { class: 'body' }, head, sub), actions);
}

function render(data) {
  inPanel = Boolean(data.in_panel);
  const shared = data.previews.filter((p) => p.shared);
  const detected = data.previews.filter((p) => !p.shared);
  document.getElementById('shared').replaceChildren(...(shared.length ? shared.map(card)
    : [el('div', { class: 'empty' }, t('previews.none_shared'), ' ', el('code', {}, 'swarmbox-preview <port>'))]));
  document.getElementById('detected').replaceChildren(...(detected.length ? detected.map(card)
    : [el('div', { class: 'hint' }, t('previews.none_detected'))]));
}

function tickMeta() {
  const meta = document.getElementById('meta');
  meta.classList.toggle('error', Boolean(lastErr));
  if (lastErr) {
    meta.textContent = t('previews.unreachable', { error: lastErr });
    return;
  }
  const s = Math.round((Date.now() - lastOk) / 1000);
  meta.textContent = s < 2 ? t('previews.checked_now') : t('previews.checked_ago', { n: s });
}

async function poll() {
  try {
    const r = await fetch('/api/previews', { cache: 'no-store' });
    if (!r.ok) throw new Error(`HTTP ${r.status}`);
    render(await r.json());
    lastOk = Date.now();
    lastErr = '';
  } catch (e) {
    lastErr = e.message || String(e);
  }
  tickMeta();
}

if (typeof document !== 'undefined') {
  applyI18n(document);
  if (EMBED) {
    window.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') window.parent.postMessage({ type: 'panel:close' }, location.origin);
    });
  }
  poll();
  setInterval(() => { if (!document.hidden) poll(); }, POLL_MS);
  setInterval(() => { if (lastOk && !lastErr) tickMeta(); }, 1000);
  document.addEventListener('visibilitychange', () => { if (!document.hidden) poll(); });
}
