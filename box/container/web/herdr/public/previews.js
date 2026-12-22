// The previews gallery page (/previews, previews.html): the shared previews and the servers detected in the box, from
// GET /api/previews (previews-gallery.mjs), polled while the page is visible. In the Studio's Previews panel (?embed=1,
// page-panel.js) Open shows the preview in the panel itself when the Studio may frame it (in_panel), ↗ in a browser tab, and
// Esc closes the panel.

import { copyText, el } from './app/dom.js';
import { applyI18n, errorText, has, t } from './app/i18n.js';
import { hostFetch } from './app/box-host.js';
import { initPageBox, pageRead } from './app/page-box.js';

const POLL_MS = 5000;
const EMBED = typeof document !== 'undefined' && document.body?.classList.contains('embed');
export const THEME_COLORS = {
  catppuccin: '#11111b',
  'purple-glow': '#0c0b10',
  'tokyo-night': '#16161e',
  nord: '#242933',
  'rose-pine': '#191724',
  'catppuccin-latte': '#eff1f5',
  'rose-pine-dawn': '#faf4ed',
  'tokyo-night-day': '#e6e7ed',
};

export function applyTheme(name, doc = typeof document !== 'undefined' ? document : null) {
  const key = Object.prototype.hasOwnProperty.call(THEME_COLORS, name) ? name : 'catppuccin';
  if (doc?.documentElement?.dataset) doc.documentElement.dataset.theme = key;
  const meta = doc?.querySelector?.('meta[name="theme-color"]');
  if (meta) meta.setAttribute('content', THEME_COLORS[key]);
  try { localStorage.setItem('swarmbox-herdr-theme', key); } catch (_) {}
  return key;
}

export async function syncTheme(
  doc = typeof document !== 'undefined' ? document : null,
  fetchImpl = typeof fetch === 'function' ? fetch : null,
) {
  if (!fetchImpl) return null;
  try {
    const r = await fetchImpl('/api/theme', { cache: 'no-store' });
    if (!r.ok) return null;
    const d = await r.json();
    if (d && d.theme) return applyTheme(d.theme, doc);
  } catch (_) {}
  return null;
}
// Whether the Studio may show a preview in its panel (GET /api/previews in_panel): else Open keeps its browser tab.
let inPanel = false;
let lastOk = 0;
let lastErr = '';

// A failed call in the page's words: the code's own words (errors.*) when it has them, else `fallback`; never the server's English
// message nor an HTTP status.
export function failureText(d, fallback) {
  const code = d && typeof d.error === 'string' ? d.error : '';
  return code && has(`errors.${code}`) ? errorText(d, fallback) : fallback;
}

function statusText(status) {
  return t(`previews.status_${status}`);
}

// At home the page is on localhost: the local address; through the tunnel, the public one.
export function bestUrl(urls, hostname = location.hostname) {
  const h = hostname;
  const home = h === 'localhost' || h === '127.0.0.1' || h === '[::1]' || h.endsWith('.localhost');
  return (home ? urls.local[0] : urls.public[0]) || urls.local[0] || '';
}

async function copy(text, btn) {
  await copyText(text);
  const was = btn.textContent;
  btn.textContent = t('previews.copied');
  setTimeout(() => { btn.textContent = was; }, 1200);
}

// Stopping a share (DELETE /api/previews/<port>, POST /api/previews/prune: swarmbox-preview rm). A preview that still answers asks
// once more: the button turns into "Stop sharing?" for a few seconds, and stays so while it keeps the focus (the 5 s refresh keeps
// the button itself); one that is down goes at once.
const ARM_MS = 4000;
let armed = { port: 0, until: 0 };
let busy = false;
let actionError = '';

let armTimer = 0;

// Whether the focus is on the Remove button of that port's card
function removeHasFocus(port) {
  const a = typeof document !== 'undefined' ? document.activeElement : null;
  return Boolean(a && a.getAttribute && a.getAttribute('data-act') === 'remove'
    && a.closest('.card')?.getAttribute('data-port') === String(port));
}

// Back to "Remove" once the time is up and the button no longer has the focus
function disarmLater() {
  clearTimeout(armTimer);
  armTimer = setTimeout(() => {
    const { port } = armed;
    if (!port) return;
    if (removeHasFocus(port)) { disarmLater(); return; }
    armed = { port: 0, until: 0 };
    const b = document.querySelector(`.card[data-port="${port}"] [data-act="remove"]`);
    if (b) {
      b.textContent = t('previews.remove');
      b.classList.remove('confirm');
    }
  }, Math.max(50, armed.until - Date.now() + 50));
}

// One change of the registry at a time (POST shares, DELETE and prune stop sharing); `failed` words the error for the meta line.
async function change(url, method, failed, vars = {}) {
  busy = true;
  actionError = '';
  try {
    const r = await hostFetch(url, { method, cache: 'no-store' });
    const d = await r.json().catch(() => ({}));
    if (!r.ok || !d.ok) actionError = failureText(d, t(failed, vars));
  } catch (_) {
    actionError = t(failed, vars);
  }
  busy = false;
  armed = { port: 0, until: 0 };
  clearTimeout(armTimer);
  if (actionError) {
    announce(actionError);
    setTimeout(() => { actionError = ''; tickMeta(); }, 6000);
  }
  await poll();
}

function removeButton(p) {
  const on = armed.port === p.port;
  const b = el('button', { type: 'button', class: `btn danger${on ? ' confirm' : ''}`, 'data-act': 'remove',
    title: t('previews.remove_title', { port: p.port }) }, on ? t('previews.remove_confirm') : t('previews.remove'));
  if (busy) b.disabled = true;
  b.addEventListener('click', () => {
    if (p.status !== 'down' && armed.port !== p.port) {
      armed = { port: p.port, until: Date.now() + ARM_MS };
      b.textContent = t('previews.remove_confirm');
      b.classList.add('confirm');
      b.closest('.card')?.setAttribute('data-key', cardKey(p)); // the refresh keeps this card as it is now
      disarmLater();
      return;
    }
    change(`/api/previews/${p.port}`, 'DELETE', 'previews.remove_failed', { port: p.port });
  });
  return b;
}

// What a card shows apart from its health line (status words, HTTP code, latency): two answers with the same key draw the same
// card, so the 5 s refresh keeps it (and the focus and armed state of its buttons) and only rewrites that line.
function cardKey(p) {
  const { latency_ms: _l, http_status: _h, ...rest } = p;
  return JSON.stringify([rest, inPanel, busy, armed.port === p.port]);
}

function healthText(p) {
  const health = [statusText(p.status)];
  if (p.http_status) health.push(`HTTP ${p.http_status}`);
  if (p.status !== 'down') health.push(t('previews.latency', { ms: p.latency_ms }));
  return health.join(' · ');
}

export function card(p) {
  const head = el('div', { class: 'head' },
    el('span', { class: 'port' }, `:${p.port}`),
    p.name ? el('span', { class: 'name' }, p.name) : null,
    el('span', { class: 'title', title: p.title || '' }, p.title || ''));
  const sub = el('div', { class: 'sub' }, el('span', { 'data-role': 'health' }, healthText(p)));
  if (p.repo) {
    sub.append(el('span', { title: p.repo.cwd || p.repo.root }, p.repo.name + (p.repo.branch ? ` @ ${p.repo.branch}` : '')));
    if (p.repo.is_worktree) sub.append(el('span', { class: 'badge' }, t('previews.worktree')));
  }
  if (p.command) sub.append(el('code', { class: 'cmd', title: p.command }, p.command));
  const actions = el('div', { class: 'actions' });
  if (p.shared) {
    const url = bestUrl(p.urls);
    const open = el('a', { class: 'btn primary', href: url, target: '_blank', rel: 'noopener', 'data-act': 'open' }, t('previews.open'));
    if (EMBED && inPanel) {
      // A plain click opens it in the panel; a Ctrl/Cmd/Shift or middle click keeps the link's own browser tab.
      open.addEventListener('click', (ev) => {
        if (ev.button !== 0 || ev.ctrlKey || ev.metaKey || ev.shiftKey || ev.altKey) return;
        ev.preventDefault();
        window.parent.postMessage({ type: 'panel:preview', url, title: p.name || p.title || `:${p.port}` }, location.origin);
      });
    }
    // Down: nothing to open, Remove is what is left to do.
    if (p.status !== 'down') actions.append(open);
    if (EMBED && p.status !== 'down') {
      actions.append(el('a', { class: 'btn tab', href: url, target: '_blank', rel: 'noopener', 'data-act': 'tab', title: t('previews.open_tab'),
        'aria-label': t('previews.open_tab') }, '↗'));
    }
    actions.append(el('button', { type: 'button', 'data-act': 'copy', onclick: (ev) => copy(url, ev.currentTarget) }, t('previews.copy_link')));
    actions.append(removeButton(p));
  } else {
    // Share it here (swarmbox-preview <port>, run by the box): it moves to Shared, with its addresses, at the next refresh.
    const share = el('button', { type: 'button', class: 'btn primary', 'data-act': 'share', title: t('previews.share_title', { port: p.port }),
      onclick: () => change(`/api/previews/${p.port}`, 'POST', 'previews.share_failed', { port: p.port }) }, t('previews.share'));
    if (busy) share.disabled = true;
    actions.append(share);
  }
  const label = t('previews.status_label', { status: statusText(p.status) });
  return el('div', { class: `card${p.shared && p.status === 'down' ? ' down' : ''}`, 'data-port': String(p.port), 'data-key': cardKey(p) },
    el('span', { class: 'dot', 'data-status': p.status, title: label, role: 'img', 'aria-label': label }),
    el('div', { class: 'body' }, head, sub), actions);
}

// Draws a section's cards by port: a card whose key did not change stays (its health line rewritten), any other is drawn again,
// and the focus goes back to the same action of the new card.
export function patchCards(box, list, empty) {
  if (!list.length) {
    if (!box.querySelector(':scope > .card') && box.firstElementChild) return; // the empty note is there already
    box.replaceChildren(empty());
    return;
  }
  const old = new Map([...box.querySelectorAll(':scope > .card')].map((c) => [c.getAttribute('data-port'), c]));
  const active = typeof document !== 'undefined' ? document.activeElement : null;
  const next = list.map((p) => {
    const was = old.get(String(p.port));
    if (was && was.getAttribute('data-key') === cardKey(p)) {
      const h = was.querySelector('[data-role="health"]');
      if (h) h.textContent = healthText(p);
      return was;
    }
    const fresh = card(p);
    const act = was && active && was.contains(active) ? active.getAttribute('data-act') : '';
    if (act) fresh.focusAct = act;
    return fresh;
  });
  // Only the nodes that change place move, so a kept card (and its focus) is never taken out of the page
  next.forEach((node, i) => {
    if (box.children[i] !== node) box.insertBefore(node, box.children[i] || null);
  });
  while (box.children.length > next.length) box.lastElementChild.remove();
  for (const node of next) {
    if (node.focusAct) {
      node.querySelector(`[data-act="${node.focusAct}"]`)?.focus();
      delete node.focusAct;
    }
  }
}

// Added and removed previews, said once to a screen reader (the visible "checked Ns ago" line is not a live region)
let seen = null;
function announceChanges(previews) {
  const now = new Map(previews.map((p) => [p.port, p.shared]));
  if (seen) {
    const say = [];
    const nowShared = previews.filter((p) => p.shared && seen.get(p.port) !== true).map((p) => String(p.port));
    const nowDetected = previews.filter((p) => !p.shared && !seen.has(p.port)).map((p) => String(p.port));
    const gone = [...seen.keys()].filter((port) => !now.has(port)).map((port) => String(port));
    const unshared = previews.filter((p) => !p.shared && seen.get(p.port) === true).map((p) => String(p.port));
    if (nowShared.length) say.push(t('previews.announce_shared', { n: nowShared.length, ports: nowShared.join(', ') }));
    if (unshared.length) say.push(t('previews.announce_unshared', { n: unshared.length, ports: unshared.join(', ') }));
    if (nowDetected.length) say.push(t('previews.announce_detected', { n: nowDetected.length, ports: nowDetected.join(', ') }));
    if (gone.length) say.push(t('previews.announce_gone', { n: gone.length, ports: gone.join(', ') }));
    if (say.length) announce(say.join(' '));
  }
  seen = now;
}

function announce(text) {
  if (typeof document === 'undefined') return;
  let live = document.getElementById('previews-live');
  if (!live) {
    live = el('div', { id: 'previews-live', role: 'status', 'aria-live': 'polite',
      style: { position: 'absolute', width: '1px', height: '1px', overflow: 'hidden', clip: 'rect(0 0 0 0)', whiteSpace: 'nowrap' } });
    document.body.append(live);
  }
  live.textContent = '';
  setTimeout(() => { live.textContent = text; }, 50);
}

function render(data) {
  inPanel = Boolean(data.in_panel);
  const shared = data.previews.filter((p) => p.shared);
  const detected = data.previews.filter((p) => !p.shared);
  patchCards(document.getElementById('shared'), shared,
    () => el('div', { class: 'empty' }, t('previews.none_shared'), ' ', el('code', {}, t('previews.none_shared_cmd'))));
  const down = shared.filter((p) => p.status === 'down').length;
  const prune = document.getElementById('prune');
  prune.classList.toggle('hidden', down === 0);
  prune.textContent = t('previews.remove_down', { n: down });
  prune.title = t('previews.remove_down_title');
  prune.disabled = busy;
  patchCards(document.getElementById('detected'), detected, () => el('div', { class: 'hint' }, t('previews.none_detected')));
  announceChanges(data.previews);
}

function tickMeta() {
  const meta = document.getElementById('meta');
  meta.classList.toggle('error', Boolean(lastErr || actionError));
  if (lastErr) {
    meta.textContent = lastErr;
    return;
  }
  if (actionError) {
    meta.textContent = actionError;
    return;
  }
  const s = Math.round((Date.now() - lastOk) / 1000);
  meta.textContent = s < 2 ? t('previews.checked_now') : t('previews.checked_ago', { n: s });
}

// { background: true }: the timer's poll, a background request (app/background.js); a host that answers it with 503 (the box sleeps)
// leaves the list as it was, without an error
async function poll({ background = false } = {}) {
  const was = lastErr;
  let r = null;
  try {
    r = await pageRead('/api/previews', { cache: 'no-store' }, { background });
  } catch (_) { /* no answer: the connection card says so (page-box.js), and the list stays as it was */ }
  if (r && r.status === 503 && background) return;
  if (r && !r.ok) {
    lastErr = failureText(await r.json().catch(() => ({})), t('previews.list_failed'));
  } else if (r) {
    try {
      render(await r.json());
      lastOk = Date.now();
      lastErr = '';
    } catch (_) {
      lastErr = t('previews.list_failed');
    }
  }
  if (lastErr && lastErr !== was) announce(lastErr);
  tickMeta();
}

if (typeof document !== 'undefined' && document.getElementById?.('prune')) {
  applyI18n(document);
  initPageBox({ retry: () => poll() });
  syncTheme();
  window.addEventListener('storage', (ev) => {
    if (ev.key === 'swarmbox-herdr-theme' && ev.newValue) applyTheme(ev.newValue);
  });
  document.getElementById('prune').addEventListener('click', () => change('/api/previews/prune', 'POST', 'previews.prune_failed'));
  if (EMBED) {
    window.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') window.parent.postMessage({ type: 'panel:close' }, location.origin);
    });
  }
  poll();
  setInterval(() => { if (!document.hidden) poll({ background: true }); }, POLL_MS);
  setInterval(() => { if (lastOk && !lastErr) tickMeta(); }, 1000);
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden) {
      syncTheme();
      poll();
    }
  });
}
