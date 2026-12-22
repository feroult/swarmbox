// Repository context (sysop.autocontext): on repository headers, agent cards, title bar, context popovers, and context viewer.

import { state, dom, actions, activeSession, agentLabel } from './state.js';
import { ICO_BOOK_SVG, ICO_CHECK_SVG, ICO_CLOCK_SVG, ICO_REFRESH_SVG, tabDisplayName, tabAgentKind } from './icons.js';
import { closeCardMenu, openPopover, closePopover, showTermToast } from './ui-chrome.js';
import { t, locale, errorText } from './i18n.js';
import { boxFetch } from './box-call.js';

// A sysop digest call that started more than this long ago and never ended (the service was killed) is shown as without answer
export const AUTOCONTEXT_STALE_MS = 5 * 60 * 1000;
// A launcher waits 30 s at most: a waiting record older than this belongs to a launcher that is gone (Ctrl+C)
export const CTX_WAIT_MAX_MS = 45 * 1000;
export const CTX_REASONS = {
  new: t('sysop.ctx_reason_new'),
  prefetch: t('sysop.ctx_reason_prefetch'),
  behind: t('sysop.ctx_reason_behind'),
  stale: t('sysop.ctx_reason_stale'),
  changed: t('sysop.ctx_reason_changed'),
  manual: t('sysop.ctx_reason_manual'),
};
const ctxReason = (reason) => CTX_REASONS[reason] || t('sysop.ctx_reason_background');
const short = (sha) => String(sha || '').slice(0, 7);

let lastCtxTabsKey = '';
export function getLastCtxTabsKey() { return lastCtxTabsKey; }
// A rewrite asked from a context card or the viewer: until the snapshot says the repository is writing, it counts as busy here
const ctxPending = new Map();   // key -> when the rewrite was asked
const ctxJustDone = new Map();  // key -> when a rewrite seen here ended with a new context (a check for a few seconds)
let ctxPopKey = '';             // the repository whose context card is open
let ctxPopSig = '';
let ctxViewer = null;           // { kind: 'repo'|'session', key, tab, at } of the context in the file drawer
let sysopContextInitialized = false;

export const phase = (el, ms) => {
  if (el) el.style.animationDelay = `-${Date.now() % ms}ms`;
  return el;
};

export function fmtAgo(ms) {
  if (!ms) return '';
  const m = Math.floor((Date.now() - ms) / 60000);
  if (m < 1) return t('sysop.ago_now');
  if (m < 60) return t('sysop.ago_min', { n: m });
  const h = Math.floor(m / 60);
  return h < 24 ? t('sysop.ago_hours', { n: h }) : t('sysop.ago_days', { n: Math.floor(h / 24) });
}

export function fmtClock(ms) {
  if (!ms) return '';
  const d = new Date(ms);
  const sameDay = new Date().toDateString() === d.toDateString();
  const hm = d.toLocaleTimeString(locale(), { hour: '2-digit', minute: '2-digit' });
  return sameDay ? hm : `${d.toLocaleDateString(locale(), { month: 'short', day: 'numeric' })} ${hm}`;
}

export function fmtAge(ms) {
  if (!ms) return '';
  const s = Math.max(0, Math.round((Date.now() - ms) / 1000));
  if (s < 60) return t('sysop.age_just_now');
  if (s < 3600) return t('sysop.age_min', { n: Math.floor(s / 60) });
  if (s < 86400) return t('sysop.age_hours', { n: Math.floor(s / 3600) });
  return t('sysop.age_days', { n: Math.floor(s / 86400) });
}

export function fmtShortAge(ms) {
  const s = Math.max(0, Math.round((Date.now() - (ms || 0)) / 1000));
  if (s < 60) return '<1m';
  if (s < 3600) return `${Math.floor(s / 60)}m`;
  if (s < 86400) return `${Math.floor(s / 3600)}h`;
  return `${Math.floor(s / 86400)}d`;
}

// "written 10:22 at 78ef75d · 9 files changed since" (what a session got, from the time it started)
export function ctxProvenance(s) {
  const parts = [];
  if (s.base_at) {
    parts.push(s.base ? t('sysop.prov_written_at', { time: fmtClock(s.base_at), commit: short(s.base) }) : t('sysop.prov_written', { time: fmtClock(s.base_at) }));
  }
  if (s.base && s.commit && s.base.slice(0, 7) !== s.commit.slice(0, 7)) {
    parts.push(s.changes ? t('sysop.prov_changed_since', { n: s.changes }) : t('sysop.prov_carried'));
  } else if (s.base) {
    parts.push(t('sysop.prov_exact'));
  }
  return parts.join(' · ');
}

// The session of the agent running in `t` and what it started with (null for a shell, or a session the launcher did not report)
export function ctxSessionFor(t) {
  if (!t || !state.sysopContext || !state.sysopContext.on || !state.sysopContext.sessions) return null;
  if (!tabAgentKind(t)) return null;
  const s = state.sysopContext.sessions[t.address] || null;
  if (s && s.waiting && Date.now() - (s.at || 0) > CTX_WAIT_MAX_MS) return null;
  return s;
}

export function ctxRepoByKey(key) {
  const repos = (state.sysopContext && state.sysopContext.on && state.sysopContext.repos) || [];
  return repos.find((r) => r.key === key) || null;
}

// The context of a sidebar repository group: the repository its agents' sessions name, else the one of the same name
export function ctxRepoForGroup(grp) {
  if (!grp || !grp.isGit || !state.sysopContext || !state.sysopContext.on) return null;
  for (const t of grp.terms || []) {
    const s = state.sysopContext.sessions && state.sysopContext.sessions[t.address];
    const r = s && s.key ? ctxRepoByKey(s.key) : null;
    if (r) return r;
  }
  return ((state.sysopContext.repos || []).find((r) => r.repo === grp.name)) || null;
}

// The context the sysop has for a folder: the repository whose top holds it, else the one of its name
export function ctxRepoForCwd(cwd) {
  if (!cwd || !state.sysopContext || !state.sysopContext.on) return null;
  const repos = state.sysopContext.repos || [];
  const byTop = repos.filter((r) => r.top && (cwd === r.top || cwd.startsWith(`${r.top}/`)))
    .sort((a, b) => b.top.length - a.top.length)[0];
  if (byTop) return byTop;
  const base = cwd.replace(/\/+$/, '').split('/').pop();
  return repos.find((r) => r.repo === base) || null;
}

// The "Repository context" row of the New agent box (a Git folder, autocontext on): ticked, the session starts with the sysop's
// context of the repository (and waits for the first one, or for a new one when the last is far behind the folder's commit: the
// sysop's check says so); unticked, without it. null when autocontext is off.
export function makeNewAgentCtxRow(cwd, get, set) {
  if (!state.sysopContext || !state.sysopContext.on) return null;
  const repo = ctxRepoForCwd(cwd);
  let check = null;
  const row = document.createElement('button');
  row.type = 'button';
  row.className = 'newag-ctx';
  row.setAttribute('role', 'switch');
  const box = document.createElement('span');
  box.className = 'newag-ctx-box';
  const label = document.createElement('span');
  label.className = 'newag-ctx-label';
  label.innerHTML = `${ICO_BOOK_SVG}<span>${t('sysop.ctx_repo_context')}</span>`;
  const meta = document.createElement('span');
  meta.className = 'newag-ctx-meta';
  const kbd = document.createElement('span');
  kbd.className = 'wt-kbd desktop-only';
  kbd.title = t('sysop.newag_ctx_kbd');
  kbd.textContent = 'C';
  // far behind the folder's commit: a second line says that the session waits for a new context (the meta keeps its age)
  const note = document.createElement('span');
  note.className = 'newag-ctx-note';
  note.hidden = true;
  row.append(box, label, meta, kbd, note);
  const update = () => {
    const on = get();
    row.classList.toggle('is-on', on);
    row.setAttribute('aria-checked', on ? 'true' : 'false');
    const behind = Boolean(on && check && check.need === 'behind' && !(repo && repo.state === 'writing'));
    meta.textContent = !on ? t('sysop.newag_ctx_off')
      : repo && repo.state === 'writing' ? t('sysop.newag_ctx_writing')
        : behind ? t('sysop.newag_ctx_written', { age: fmtAge(check.at) })
          : repo && repo.at ? t('sysop.newag_ctx_written', { age: fmtAge(repo.at) })
            : t('sysop.newag_ctx_written_now');
    note.hidden = !behind;
    note.textContent = behind
      ? (check.changes ? t('sysop.newag_ctx_behind_files', { n: check.changes }) : t('sysop.newag_ctx_behind_docs'))
      : '';
    row.classList.toggle('is-behind', behind);
    row.title = on ? t('sysop.newag_ctx_title_on') : t('sysop.newag_ctx_title_off');
  };
  row.addEventListener('click', () => { set(!get()); update(); });
  update();
  if (cwd) {
    boxFetch(`/api/sysop/context/check?cwd=${encodeURIComponent(cwd)}`, { cache: 'no-store' })
      .then((r) => (r.ok ? r.json() : null))
      .then((d) => { if (d && d.ok) { check = d; update(); } })
      .catch(() => {});
  }
  return { el: row, update };
}

export function ctxSessionWhy(s) {
  const repo = ctxRepoByKey(s.key);
  if (s.waiting && s.reason === 'behind') {
    return s.changes ? t('sysop.why_wait_behind_files', { repo: s.repo, n: s.changes }) : t('sysop.why_wait_behind_docs', { repo: s.repo });
  }
  if (s.waiting) return t('sysop.why_wait_first', { repo: s.repo });
  if (s.context) return t('sysop.why_started_with', { repo: s.repo, provenance: ctxProvenance(s) });
  if (s.off) return t('sysop.why_off');
  if (s.skipped) return t('sysop.why_skipped', { repo: s.repo });
  if (s.failed || (repo && repo.state === 'failed')) {
    return repo && repo.call && repo.call.error ? t('sysop.why_failed_error', { error: repo.call.error }) : t('sysop.why_failed');
  }
  if (repo && repo.state === 'writing') return t('sysop.why_writing', { repo: s.repo });
  return t('sysop.why_none', { repo: s.repo });
}

// The mark of a session's context: a book (pulsing: preparing; green: it started with it; amber: without), with words unless
// `compact`. A click opens the session's context card.
export function makeCtxChip(tab, s, compact = false, el = null) {
  const b = el || document.createElement('button');
  const clsState = s.waiting ? 'is-wait' : s.context ? '' : s.off ? 'is-off' : 'is-none';
  b.type = 'button';
  b.className = `${el ? el.className.replace(/\s*(is-none|is-wait|is-off|hidden)\b/g, '') : `agent-ctx-chip${compact ? ' is-compact' : ''}`}${clsState ? ` ${clsState}` : ''}`;
  const label = s.waiting ? t('sysop.chip_preparing') : s.context ? t('sysop.chip_context') : s.off ? t('sysop.chip_off') : t('sysop.chip_none');
  b.innerHTML = compact ? ICO_BOOK_SVG : `${ICO_BOOK_SVG}<span>${label}</span>`;
  b.title = t('sysop.chip_title', { why: ctxSessionWhy(s) });
  b.setAttribute('aria-label', b.title);
  b.onclick = (e) => {
    e.stopPropagation();
    closeCardMenu();
    openSessionContextPopover(tab.address);
  };
  return b;
}

// The context of the active tab's session in the title bar (desktop: book and words; mobile: the book)
export function renderTopbarCtx(active) {
  const s = active ? ctxSessionFor(active) : null;
  for (const [btn, compact] of [[dom.topbarCtxBtnEl, false], [dom.mobileCtxBtnEl, true]]) {
    if (!btn) continue;
    if (!s) {
      btn.classList.add('hidden');
      btn.onclick = null;
      continue;
    }
    makeCtxChip(active, s, compact, btn);
    btn.classList.remove('hidden');
  }
}

// The age band of a ready context: 'fresh' under an hour, 'aging' under a day, else 'stale'
export function ctxAgeBand(at, now = Date.now()) {
  const s = Math.max(0, (now - (at || 0)) / 1000);
  return s < 3600 ? 'fresh' : s < 86400 ? 'aging' : 'stale';
}

// The pill of a repository header: ready (its age), writing (pulses), failed or no answer (amber)
export function makeRepoCtxPill(repo) {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = 'repo-ctx-pill';
  b.dataset.state = repo.state;
  // a ready context cools as it ages: fresh under an hour, aging under a day, then stale (the pill's colour, docs/sidebar-order.md)
  if (repo.state === 'ready') b.dataset.age = ctxAgeBand(repo.at);
  const word = repo.state === 'writing' ? t('sysop.pill_writing') : repo.state === 'failed' ? t('sysop.pill_failed')
    : repo.state === 'stuck' ? t('sysop.pill_stuck') : fmtShortAge(repo.at);
  b.innerHTML = `${ICO_BOOK_SVG}<span>${word}</span>`;
  if (repo.state === 'writing') phase(b.querySelector('svg'), 1400);
  const error = (repo.call && repo.call.error) || t('sysop.pill_see_events');
  b.title = repo.state === 'writing'
    ? t('sysop.pill_title_writing', { repo: repo.repo, reason: ctxReason(repo.call && repo.call.reason) })
    : repo.state === 'failed' ? (repo.at ? t('sysop.pill_title_failed_kept', { repo: repo.repo, error, age: fmtAge(repo.at) }) : t('sysop.pill_title_failed', { repo: repo.repo, error }))
      : repo.state === 'stuck' ? t('sysop.pill_title_stuck', { repo: repo.repo })
        : repo.base ? t('sysop.pill_title_ready_at', { repo: repo.repo, age: fmtAge(repo.at), commit: short(repo.base) })
          : t('sysop.pill_title_ready', { repo: repo.repo, age: fmtAge(repo.at) });
  b.setAttribute('aria-label', b.title);
  b.addEventListener('click', (e) => {
    e.stopPropagation();
    closeCardMenu();
    openRepoContextPopover(repo.key);
  });
  return b;
}

function ctxKv(rows) {
  const g = document.createElement('div');
  g.className = 'ctx-kv';
  for (const [k, v] of rows) {
    if (!v) continue;
    const a = document.createElement('span');
    a.className = 'ctx-kv-k';
    a.textContent = k;
    const b = document.createElement('span');
    b.className = 'ctx-kv-v';
    b.textContent = v;
    g.append(a, b);
  }
  return g;
}

function ctxPopHead(title, tone) {
  const head = document.createElement('div');
  head.className = `spop-head ctx-pop-head${tone ? ` is-${tone}` : ''}`;
  const t = document.createElement('span');
  t.className = 'ctx-pop-title';
  t.innerHTML = ICO_BOOK_SVG;
  const words = document.createElement('span');
  words.textContent = title;
  t.appendChild(words);
  head.appendChild(t);
  return head;
}

// The actions of a context card, one row: the main action takes the room, Events stays compact at the end
function ctxPopButton(label, kind, onClick, { icon = '', fit = false } = {}) {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = `spop-btn ${kind}${fit ? ' spop-btn-fit' : ''}`;
  b.innerHTML = icon;
  const words = document.createElement('span');
  words.textContent = label;
  b.appendChild(words);
  b.addEventListener('click', onClick);
  return b;
}

// The same two buttons on the card of a session and of a repository
function ctxViewButton(kind, onClick) {
  return ctxPopButton(t('sysop.ctx_view'), kind, onClick, { icon: ICO_BOOK_SVG });
}

function ctxEventsButton(key) {
  return ctxPopButton(t('sysop.ctx_events'), 'secondary', () => { closePopover(); if (typeof actions.showSysopEvents === 'function') actions.showSysopEvents(key); }, { icon: ICO_CLOCK_SVG, fit: true });
}

export function openSessionContextPopover(address) {
  const term = state.terminals.find((x) => x.address === address);
  const s = term ? ctxSessionFor(term) : null;
  if (!term || !s) return;
  const repo = ctxRepoByKey(s.key);
  const frag = document.createDocumentFragment();
  const title = s.waiting ? t(s.reason === 'behind' ? 'sysop.pop_rewriting' : 'sysop.pop_preparing', { repo: s.repo })
    : s.context ? t('sysop.pop_started_with', { repo: s.repo }) : t('sysop.pop_started_without');
  const head = ctxPopHead(title, s.waiting ? 'wait' : s.context ? 'ok' : s.off ? '' : 'warn');
  // The same ↻ as the repository's card; the repository's card then opens to show the sysop writing
  if (repo && repo.top) {
    head.appendChild(ctxRefreshButton(repo, { busy: ctxBusy(repo), onClick: () => { rewriteContext(repo.key, address); openRepoContextPopover(repo.key); } }));
  }
  frag.appendChild(head);
  const sub = document.createElement('div');
  sub.className = 'spop-sub';
  sub.textContent = s.context
    ? t('sysop.pop_session_sub')
    : ctxSessionWhy(s);
  frag.appendChild(sub);
  frag.appendChild(ctxKv([
    [t('sysop.kv_session'), t('sysop.kv_session_value', { tab: tabDisplayName(term), agent: agentLabel(s.agent), time: fmtClock(s.at) })],
    [t('sysop.kv_at_commit'), short(s.commit)],
    [t('sysop.kv_written'), s.context && s.base_at ? t('sysop.kv_time_at', { time: fmtClock(s.base_at), commit: short(s.base) }) : ''],
    [t('sysop.kv_changed_since'), s.context && s.base && s.commit && s.base.slice(0, 7) !== s.commit.slice(0, 7) ? t('sysop.n_files', { n: s.changes || 0 }) : ''],
  ]));
  const acts = document.createElement('div');
  acts.className = 'ctx-pop-acts';
  if (s.context) acts.appendChild(ctxViewButton('primary', () => { closePopover(); openContextViewer({ tab: address }); }));
  acts.appendChild(ctxEventsButton(s.key));
  frag.appendChild(acts);
  openPopover(frag);
}

export function ctxBusy(repo) {
  if (!repo) return false;
  if (repo.state === 'writing') return true;
  const t = ctxPending.get(repo.key);
  return Boolean(t && Date.now() - t < 30000);
}

function capFirst(s) {
  return s ? s.charAt(0).toUpperCase() + s.slice(1) : s;
}

export function ctxRepoSig(repo) {
  if (!repo) return '';
  return [repo.state, repo.at, repo.call && repo.call.phase, repo.call && repo.call.ts, ctxBusy(repo), ctxJustDone.has(repo.key)].join('|');
}

// The ↻ in a context card's head: the same button on the repository's card and on an agent's
export function ctxRefreshButton(repo, { busy, done = false, onClick }) {
  const rb = document.createElement('button');
  rb.type = 'button';
  rb.className = `ctx-refresh${busy ? ' is-spinning' : ''}${done ? ' is-done' : ''}`;
  rb.innerHTML = done ? ICO_CHECK_SVG : ICO_REFRESH_SVG;
  rb.disabled = busy;
  rb.title = busy ? t('sysop.refresh_busy') : done ? t('sysop.refresh_done') : repo.at ? t('sysop.refresh_rewrite') : t('sysop.refresh_write');
  rb.setAttribute('aria-label', rb.title);
  rb.addEventListener('click', (e) => { e.stopPropagation(); onClick(); });
  return rb;
}

export function openRepoContextPopover(key) {
  const repo = ctxRepoByKey(key);
  if (!repo) return;
  const busy = ctxBusy(repo);
  const done = !busy && ctxJustDone.has(key) && Date.now() - ctxJustDone.get(key) < 4000;
  const sessions = Object.values((state.sysopContext && state.sysopContext.sessions) || {})
    .filter((s) => s.key === key && !s.waiting && state.terminals.some((x) => x.address === s.tab));
  const withIt = sessions.filter((s) => s.context).length;
  const frag = document.createDocumentFragment();
  const tone = busy ? 'wait' : repo.state === 'ready' ? 'ok' : 'warn';
  const head = ctxPopHead(busy ? t('sysop.pop_repo_writing', { repo: repo.repo }) : t('sysop.pop_repo', { repo: repo.repo }), tone);
  head.dataset.ctxKey = key;
  // ↻ rewrites it here: the card stays open, the arrow turns while the sysop writes, a check when the new one is in
  if (repo.top) head.appendChild(ctxRefreshButton(repo, { busy, done, onClick: () => rewriteContext(key) }));
  frag.appendChild(head);
  const sub = document.createElement('div');
  sub.className = 'spop-sub';
  const failedWords = () => [
    t('sysop.pop_repo_sub_failed', { error: (repo.call && repo.call.error) || t('sysop.pop_repo_no_reason') }),
    repo.call && repo.call.retry_min ? t('sysop.pop_repo_sub_retry', { n: repo.call.retry_min }) : '',
    repo.at ? t('sysop.pop_repo_sub_still', { age: fmtAge(repo.at) }) : '',
  ].filter(Boolean).join(' ');
  sub.textContent = busy
    ? (repo.state === 'writing'
      ? t('sysop.pop_repo_sub_writing', { reason: capFirst(ctxReason(repo.call && repo.call.reason)), age: fmtAge(repo.call && repo.call.ts) })
      : t('sysop.pop_repo_sub_asking'))
    : done ? t('sysop.pop_repo_sub_done')
      : repo.state === 'failed' ? failedWords()
        : repo.state === 'stuck' ? t('sysop.pop_repo_sub_stuck')
          : t('sysop.pop_repo_sub_ready');
  frag.appendChild(sub);
  if (busy) {
    const bar = document.createElement('div');
    bar.className = 'ctx-progress';
    bar.innerHTML = '<i></i>';
    frag.appendChild(bar);
  }
  frag.appendChild(ctxKv([
    [t('sysop.kv_written'), repo.at ? (repo.base ? t('sysop.kv_time_at', { time: fmtAge(repo.at), commit: short(repo.base) }) : fmtAge(repo.at)) : ''],
    [t('sysop.kv_why'), repo.call && repo.call.phase === 'made' ? CTX_REASONS[repo.call.reason] || '' : ''],
    [t('sysop.kv_sessions_with'), sessions.length ? t('sysop.kv_sessions_value', { with: withIt, n: sessions.length }) : ''],
  ]));
  const acts = document.createElement('div');
  acts.className = 'ctx-pop-acts';
  if (!busy && (repo.state === 'failed' || repo.state === 'stuck') && repo.top) {
    acts.appendChild(ctxPopButton(t('sysop.ctx_retry_now'), 'primary', () => rewriteContext(key)));
  }
  if (repo.at) acts.appendChild(ctxViewButton(repo.state === 'failed' || repo.state === 'stuck' ? 'secondary' : 'primary', () => { closePopover(); openContextViewer({ key }); }));
  acts.appendChild(ctxEventsButton(key));
  frag.appendChild(acts);
  ctxPopKey = key;
  ctxPopSig = ctxRepoSig(repo);
  openPopover(frag);
}

// The context card of this repository is still the open popover
export function ctxPopIsOpen(key) {
  return Boolean(state.popoverOpen && dom.popoverEl && key && dom.popoverEl.querySelector(`.ctx-pop-head[data-ctx-key="${CSS.escape(key)}"]`));
}

// Rewrite a repository's context. `stay` (the card, the viewer): the place it was asked from shows the work; otherwise a toast.
export async function rewriteContext(key, tab = '', { stay = true } = {}) {
  const repo = ctxRepoByKey(key);
  ctxPending.set(key, Date.now());
  ctxJustDone.delete(key);
  syncCtxSurfaces();
  try {
    const r = await boxFetch('/api/sysop/context/rewrite', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ key, tab }),
    });
    const d = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(errorText(d, `HTTP ${r.status}`));
    if (!stay) showTermToast(t('sysop.toast_writing', { repo: (repo && repo.repo) || t('sysop.repo_fallback') }), 'ok');
  } catch (e) {
    ctxPending.delete(key);
    syncCtxSurfaces();
    showTermToast(t('sysop.toast_cannot_write', { error: e.message || e }), 'error', 4000);
  }
}

// The context card and the viewer follow the repository's state while open (writing, then the new context or the failure)
export function syncCtxSurfaces() {
  if (typeof actions.syncStageLoader === 'function') actions.syncStageLoader();
  for (const [key, t] of ctxPending) {
    const repo = ctxRepoByKey(key);
    const seen = repo && (repo.state === 'writing' || (repo.call && repo.call.ts >= t - 2000 && repo.call.phase !== 'started'));
    if (seen || Date.now() - t > 30000) ctxPending.delete(key);
  }
  if (ctxPopKey && ctxPopIsOpen(ctxPopKey)) {
    const repo = ctxRepoByKey(ctxPopKey);
    if (repo && ctxRepoSig(repo) !== ctxPopSig) openRepoContextPopover(ctxPopKey);
  } else {
    ctxPopKey = '';
  }
  if (ctxViewer && ctxViewer.kind === 'repo') {
    const fv = typeof actions.getFileViewer === 'function' ? actions.getFileViewer() : null;
    const open = state.fileDrawerOpen && fv && typeof fv.getInlineTag === 'function' && fv.getInlineTag() === `ctx:${ctxViewer.key}`;
    if (!open) {
      ctxViewer = null;
    } else {
      const repo = ctxRepoByKey(ctxViewer.key);
      if (typeof fv.setInlineBusy === 'function') fv.setInlineBusy(ctxBusy(repo));
      if (repo && !ctxBusy(repo) && repo.at && repo.at !== ctxViewer.at) openContextViewer({ key: ctxViewer.key });
    }
  }
}

// A rewrite seen to end with a new context: the check on the card for a few seconds
export function noteCtxDone(prev, next) {
  const before = new Map((prev || []).map((r) => [r.key, r]));
  for (const r of next || []) {
    const p = before.get(r.key);
    if (p && p.state === 'writing' && r.state === 'ready' && r.at && r.at !== p.at) {
      ctxJustDone.set(r.key, Date.now());
      setTimeout(() => { ctxJustDone.delete(r.key); syncCtxSurfaces(); }, 4000);
    }
  }
}

export async function openContextViewer({ tab = '', key = '' } = {}) {
  const qs = new URLSearchParams();
  if (tab) qs.set('tab', tab);
  else qs.set('key', key);
  let d = null;
  try {
    const r = await boxFetch(`/api/sysop/context?${qs.toString()}`, { cache: 'no-store' });
    d = await r.json().catch(() => null);
    if (!r.ok) d = null;
  } catch (_) { d = null; }
  if (!d || d.text == null) {
    ctxViewer = null;
    if (typeof actions.openFileDrawerInline === 'function') {
      actions.openFileDrawerInline({ title: t('sysop.ctx_repo_context'), subtitle: '', content: '', note: t('sysop.viewer_none'), noteTone: 'warn', kind: 'md', badge: 'CTX' });
    }
    return;
  }
  const m = d.meta || {};
  const repoKey = String(m.key || key || '');
  const settings = {
    label: t('sysop.ctx_settings'),
    onClick: () => {
      if (typeof actions.closeFileDrawer === 'function') actions.closeFileDrawer();
      if (typeof actions.openSettings === 'function') actions.openSettings('sysop');
    },
  };
  if (d.kind === 'session') {
    const s = { ...m, base_at: Number(m.base_at || 0) * 1000, at: Number(m.at || 0) * 1000 };
    const live = state.terminals.find((x) => x.address === tab);
    ctxViewer = { kind: 'session', key: repoKey, tab };
    // What a session got does not change: no refresh here; the repository's current context is one click away
    const drawerActions = repoKey && ctxRepoByKey(repoKey) && ctxRepoByKey(repoKey).at
      ? [{ label: t('sysop.viewer_current'), onClick: () => openContextViewer({ key: repoKey }) }, settings] : [settings];
    if (typeof actions.openFileDrawerInline === 'function') {
      actions.openFileDrawerInline({
        title: t('sysop.viewer_session_title', { tab: live ? tabDisplayName(live) : tab, repo: s.repo }),
        subtitle: t('sysop.viewer_session_sub', { agent: agentLabel(s.agent), time: fmtClock(s.at), commit: short(s.commit) }),
        note: t('sysop.viewer_session_note', { age: fmtAge(s.at), repo: s.repo, provenance: ctxProvenance(s) }),
        content: d.text,
        kind: 'md',
        badge: 'CTX',
        tag: `ctx-session:${tab}`,
        actions: drawerActions,
      });
    }
    return;
  }
  const at = Number(m.at || 0) * 1000;
  const repo = ctxRepoByKey(repoKey);
  ctxViewer = { kind: 'repo', key: repoKey, at: repo ? repo.at : at };
  if (typeof actions.openFileDrawerInline === 'function') {
    actions.openFileDrawerInline({
      title: t('sysop.pop_repo', { repo: m.repo || t('sysop.repo_fallback') }),
      subtitle: t('sysop.prov_written_at', { time: fmtClock(at), commit: short(m.base) }),
      note: m.base ? t('sysop.viewer_repo_note_at', { repo: m.repo, age: fmtAge(at), commit: short(m.base) }) : t('sysop.viewer_repo_note', { repo: m.repo, age: fmtAge(at) }),
      content: d.text || '',
      kind: 'md',
      badge: 'CTX',
      tag: `ctx:${repoKey}`,
      refresh: repoKey && repo && repo.top
        ? { title: t('sysop.viewer_refresh'), busy: ctxBusy(repo), onClick: () => rewriteContext(repoKey) }
        : null,
      actions: [settings],
    });
  }
}

export function tickCtxSince() {
  if (dom.termStageLoaderEl && dom.termStageLoaderEl.classList.contains('is-ctx')) {
    if (typeof actions.syncStageLoader === 'function') actions.syncStageLoader();
  }
  for (const el of document.querySelectorAll('[data-ctx-since]')) {
    const secs = Math.max(0, Math.round((Date.now() - Number(el.dataset.ctxSince || 0)) / 1000));
    el.textContent = t('tabs.preparing_context', { s: secs });
  }
  for (const el of document.querySelectorAll('[data-stack-since]')) {
    const secs = Math.max(0, Math.round((Date.now() - Number(el.dataset.stackSince || 0)) / 1000));
    el.textContent = t('tabs.loading_stack', { s: secs });
  }
}

export function syncContext(sysop) {
  const prevRepos = state.sysopContext && state.sysopContext.repos;
  state.sysopContext = (sysop && sysop.context) || null;
  noteCtxDone(prevRepos, state.sysopContext && state.sysopContext.repos);
  const k = JSON.stringify([state.sysopContext && state.sysopContext.on, state.sysopContext && state.sysopContext.sessions,
    state.sysopContext && (state.sysopContext.repos || []).map((r) => [r.key, r.state, Math.floor((r.at || 0) / 60000), Math.floor(Date.now() / 60000)])]);
  if (k !== lastCtxTabsKey) {
    lastCtxTabsKey = k;
    if (typeof actions.renderTabs === 'function') actions.renderTabs();
  }
  syncCtxSurfaces();
}

export function initSysopContext() {
  if (sysopContextInitialized || typeof document === 'undefined') return;
  sysopContextInitialized = true;
  // "preparing context · 6s" counts while a launcher waits (the snapshot only comes when something changes)
  if (dom.stageLoaderCtxSkipEl) {
    dom.stageLoaderCtxSkipEl.addEventListener('click', () => {
      const sess = activeSession();
      if (sess) {
        if (typeof actions.sendPtyInput === 'function') actions.sendPtyInput('\r', sess);
        try { sess.term.focus(); } catch (_) {}
      }
    });
  }
  startCtxSinceTimer();
}

// The counters tick every second while the page shows; a hidden tab stops the timer and gets it back, once, when it shows again
// (the counters read the clock, so they catch up at once).
let ctxSinceTimer = null;
function startCtxSinceTimer() {
  if (ctxSinceTimer) return;
  if (document.visibilityState === 'hidden') {
    document.addEventListener('visibilitychange', startCtxSinceTimer, { once: true });
    return;
  }
  tickCtxSince();
  ctxSinceTimer = setInterval(() => {
    if (document.visibilityState !== 'hidden') { tickCtxSince(); return; }
    clearInterval(ctxSinceTimer);
    ctxSinceTimer = null;
    startCtxSinceTimer();
  }, 1000);
}
