// Sysop Events / Notes tab and the panel's view switch (Chat, Now, Events): filters, prefetch groups, autocontext rows, and system events.
// The live schedules and triggers are in the Now view (sysop-mission.js).

import { state, dom, actions, isAgentId } from './state.js';
import { ICO_BOOK_SVG, ICO_CLOCK_SVG, ICO_BOLT_SVG, ICO_BELL_SVG, ICO_PENCIL_SVG, tabDisplayName, tabAgentKind } from './icons.js';
import { showTermToast, startInlineRename } from './ui-chrome.js';
import { boxFetch } from './box-call.js';
import { AUTOCONTEXT_STALE_MS, CTX_REASONS, fmtAgo, fmtClock, ctxRepoByKey, openContextViewer, openRepoContextPopover, rewriteContext } from './sysop-context.js';
import { t, has, errorText, locale } from './i18n.js';
import { linkTabs } from './sysop-chat.js';
import { renderMission, resetMission, tickTimes, cadence, autoWhy, runsMade, failedWord, automationAction, keepPanelToast, RESTORE_MS, failSentence } from './sysop-mission.js';

// A sentence of the catalog with elements in it: "Wrote the context of {repo}" -> ['Wrote the context of ', <repo>]
function withNodes(text, nodes) {
  const out = [];
  let last = 0;
  String(text).replace(/\{(\w+)\}/g, (m, k, at) => {
    out.push(text.slice(last, at), nodes[k] !== undefined ? nodes[k] : m);
    last = at + m.length;
    return m;
  });
  out.push(text.slice(last));
  return out.filter((x) => x !== '');
}

let eventsFilter = { kind: 'all', key: '' };
let lastEventsKey = '';
let sysopEventsInitialized = false;

export const SYSOP_VIEWS = ['chat', 'now', 'events'];
const viewTabs = () => [dom.sysopTabChatEl, dom.sysopTabNowEl, dom.sysopTabEventsEl];

// The views a bot has something for (its blocks); one it has nothing for has no tab.
const NEEDS = { chat: ['conversation'], now: ['routines'], events: ['history', 'memory'] };
let shownBlocks = '';
export function syncSysopViews(blocks) {
  if (!Array.isArray(blocks) || !blocks.length || blocks.join() === shownBlocks) return;
  shownBlocks = blocks.join();
  const has = SYSOP_VIEWS.filter((v) => NEEDS[v].some((b) => blocks.includes(b)));
  viewTabs().forEach((tab, i) => { if (tab) tab.classList.toggle('hidden', !has.includes(SYSOP_VIEWS[i]) || has.length < 2); });   // one view needs no switch
  if (has.length && !has.includes(state.sysopView || 'chat')) setSysopView(has[0]);
}

export function setSysopView(view) {
  state.sysopView = SYSOP_VIEWS.includes(view) ? view : 'chat';
  try { localStorage.setItem('sb.sysopView', state.sysopView); } catch (_) {}
  const v = state.sysopView;
  viewTabs().forEach((tab, i) => {
    if (!tab) return;
    const on = SYSOP_VIEWS[i] === v;
    tab.classList.toggle('is-on', on);
    tab.setAttribute('aria-selected', String(on));
    tab.tabIndex = on ? 0 : -1;      // one stop for the tab list; the arrows move inside it
  });
  if (dom.sysopFeedEl) dom.sysopFeedEl.classList.toggle('hidden', v !== 'chat');
  if (dom.sysopNowEl) dom.sysopNowEl.classList.toggle('hidden', v !== 'now');
  if (dom.sysopEventsEl) dom.sysopEventsEl.classList.toggle('hidden', v !== 'events');
  if (state.lastSysopSnap) {
    if (v === 'events') { lastEventsKey = ''; renderEvents(state.lastSysopSnap); }
    if (v === 'now') { resetMission(); renderMission(state.lastSysopSnap); }
  }
}

// Open the Now view (Alt+M), opening the panel if it is closed; pressed again on it, back to the chat
export function toggleSysopNow() {
  const open = typeof actions.isSysopShown === 'function' && actions.isSysopShown();
  const back = open && state.sysopView === 'now';
  if (!open) {
    if (typeof actions.isMobileLayout === 'function' && actions.isMobileLayout()) {
      if (typeof actions.setMobileSysop === 'function') actions.setMobileSysop(true);
    } else if (typeof actions.setDesktopSysop === 'function') {
      actions.setDesktopSysop(true);
    }
  }
  setSysopView(back ? 'chat' : 'now');
  // after the panel's own focus hand-off (a frame later), so the view's tab keeps it
  const tab = back ? dom.sysopTabChatEl : dom.sysopTabNowEl;
  requestAnimationFrame(() => requestAnimationFrame(() => { if (tab) tab.focus({ preventScroll: true }); }));
}

// Open the Events tab (filtered to one repository when `key` is given), opening the panel if it is closed
export function showSysopEvents(key = '') {
  eventsFilter = { kind: key ? 'context' : eventsFilter.kind, key: key || '' };
  if (typeof actions.isMobileLayout === 'function' && actions.isMobileLayout()) {
    if (typeof actions.setMobileSysop === 'function') actions.setMobileSysop(true);
  } else if (typeof actions.setDesktopSysop === 'function') {
    actions.setDesktopSysop(true);
  }
  setSysopView('events');
}

// The events the tab shows, newest first: a context call's `started` folds into its `made`/`failed`; the context written for the
// repositories you use when the box started (reason prefetch, within 3 minutes) is one row
function eventItems(evs) {
  const ended = new Set();
  const told = new Set();       // the brain breaker's notifies its pause event links to: the pause line says it once (G65)
  for (const ev of evs) {
    if (ev && ev.kind === 'autocontext' && (ev.phase === 'made' || ev.phase === 'failed')) ended.add(`${ev.key}|${ev.commit}`);
    if (ev && ev.kind === 'automation' && ev.phase === 'paused' && ev.notify) told.add(ev.notify);
  }
  const shown = evs.filter((ev) => ev && !(ev.kind === 'autocontext' && (ev.phase === 'session'
    || (ev.phase === 'started' && ended.has(`${ev.key}|${ev.commit}`)))) && !(ev.kind === 'notify' && told.has(ev.id)));
  const items = [];
  for (const ev of shown) {
    const last = items[items.length - 1];
    const pre = ev.kind === 'autocontext' && ev.reason === 'prefetch' && ev.phase !== 'started';
    if (pre && last && last.group && ev.ts - last.lastTs < 3 * 60 * 1000) {
      last.items.push(ev);
      last.lastTs = ev.ts;
      continue;
    }
    items.push(pre ? { group: true, items: [ev], lastTs: ev.ts, ts: ev.ts } : { ev, ts: ev.ts });
  }
  return items.map((it) => (it.group && it.items.length === 1 ? { ev: it.items[0], ts: it.ts } : it)).reverse();
}

function eventMatches(it) {
  const evs = it.group ? it.items : [it.ev];
  return evs.some((ev) => {
    if (eventsFilter.kind === 'context' && ev.kind !== 'autocontext') return false;
    if (eventsFilter.kind === 'names' && ev.kind !== 'autoname') return false;
    if (eventsFilter.kind === 'auto' && ev.kind !== 'automation' && ev.kind !== 'notify') return false;
    if (eventsFilter.key && ev.key !== eventsFilter.key) return false;
    return true;
  });
}

// "Now": a call running, or a failure the repository still has
function eventIsNow(it) {
  if (it.group) return false;
  const ev = it.ev;
  if (ev.kind !== 'autocontext') return false;
  if (ev.phase === 'started') return Date.now() - (ev.ts || 0) <= AUTOCONTEXT_STALE_MS;
  if (ev.phase === 'failed') {
    const r = ctxRepoByKey(ev.key);
    return Boolean(r && r.state === 'failed' && r.call && r.call.ts === ev.ts);
  }
  return false;
}

export function renderEventsBadge() {
  if (!dom.sysopEventsBadgeEl) return;
  const failed = ((state.sysopContext && state.sysopContext.on && state.sysopContext.repos) || []).filter((r) => r.state === 'failed' || r.state === 'stuck').length;
  dom.sysopEventsBadgeEl.textContent = failed ? String(failed) : '';
  dom.sysopEventsBadgeEl.classList.toggle('hidden', !failed);
  if (dom.sysopTabEventsEl) dom.sysopTabEventsEl.title = failed
    ? t('sysop.ev_tab_failed', { n: failed })
    : t('sysop.ev_tab_title');
}

// a filter chip; `id` finds it again after the redraw its press causes, so the focus stays on it
function makeChip(label, on, onClick, id) {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = `sysop-ev-chip${on ? ' is-on' : ''}`;
  b.setAttribute('aria-pressed', String(on));
  b.dataset.chip = id;
  b.textContent = label;
  b.addEventListener('click', onClick);
  return b;
}

export function renderEvents(sysop) {
  state.lastSysopSnap = sysop;
  renderEventsBadge();
  renderMission(sysop);
  if (!dom.sysopEventsEl || state.sysopView !== 'events') return;
  const evs = Array.isArray(sysop.events) ? sysop.events : [];
  const autos = Array.isArray(sysop.automations) ? sysop.automations : [];
  const sysNotes = Array.isArray(sysop.notes) ? sysop.notes : [];
  const panel = state.sysopPanel || null;
  // drawn again only when what it shows changes (the times move in place, tickTimes); a call that goes stale moves to Earlier
  const key = JSON.stringify([panel && panel.name, evs, autos.filter((a) => a.state !== 'ended').length, sysNotes, eventsFilter,
    state.sysopContext && state.sysopContext.repos, state.terminals.map((t) => [t.address, tabDisplayName(t), Boolean(tabAgentKind(t))]),
    eventItems(evs).filter(eventIsNow).length, evs.filter((e) => cancelUndoable(e)).map((e) => e.id)]);
  if (key === lastEventsKey) return;
  lastEventsKey = key;
  // the list stays where you scrolled it
  const oldList = dom.sysopEventsEl.querySelector('.sysop-ev-list');
  const keepTop = oldList ? oldList.scrollTop : 0;
  const keepOuter = dom.sysopEventsEl.scrollTop;
  // the control you are on (a chip you pressed, a row's button) is found again in what is drawn in its place
  const was = dom.sysopEventsEl.contains(document.activeElement) ? document.activeElement : null;
  const wasChip = was && was.dataset.chip;
  const wasIndex = was ? Array.from(dom.sysopEventsEl.querySelectorAll('button')).indexOf(was) : -1;
  dom.sysopEventsEl.innerHTML = '';
  if (was) {
    queueMicrotask(() => {
      const btns = Array.from(dom.sysopEventsEl.querySelectorAll('button'));
      // the remove-filter chip goes when pressed: the focus goes to the Context chip it leaves on
      const next = wasChip ? (btns.find((b) => b.dataset.chip === wasChip) || btns.find((b) => b.dataset.chip === 'context')) : btns[wasIndex];
      if (next) next.focus({ preventScroll: true });
    });
  }

  // the Sysop not installed or not running records nothing: say which, instead of filters over an empty list (what it recorded
  // before it went down stays readable, G30)
  if (panel && panel.eventsEmpty && !evs.length && !autos.length && !sysNotes.length) {
    const off = document.createElement('div');
    off.className = 'sysop-ev-list';
    const empty = document.createElement('div');
    empty.className = 'sysop-ev-empty';
    empty.dataset.panel = panel.name;
    empty.textContent = t(panel.eventsEmpty);
    off.appendChild(empty);
    dom.sysopEventsEl.appendChild(off);
    keepPanelToast(dom.sysopEventsEl);
    return;
  }

  const bar = document.createElement('div');
  bar.className = 'sysop-ev-filters';
  const setKind = (kind) => () => { eventsFilter = { kind, key: kind === 'names' || kind === 'memory' ? '' : eventsFilter.key }; lastEventsKey = ''; renderEvents(sysop); };
  bar.append(makeChip(t('sysop.ev_filter_all'), eventsFilter.kind === 'all' && !eventsFilter.key, () => { eventsFilter = { kind: 'all', key: '' }; lastEventsKey = ''; renderEvents(sysop); }, 'all'),
    makeChip(t('sysop.ev_filter_context'), eventsFilter.kind === 'context', setKind('context'), 'context'),
    makeChip(t('sysop.ev_filter_names'), eventsFilter.kind === 'names', setKind('names'), 'names'),
    makeChip(t('sysop.ev_automations'), eventsFilter.kind === 'auto', setKind('auto'), 'auto'),
    makeChip(t('sysop.ev_filter_memory'), eventsFilter.kind === 'memory', setKind('memory'), 'memory'));
  if (eventsFilter.key) {
    const r = ctxRepoByKey(eventsFilter.key);
    const repo = (r && r.repo) || t('sysop.ev_repository');
    const rm = makeChip(`${repo} `, true, () => { eventsFilter = { kind: 'context', key: '' }; lastEventsKey = ''; renderEvents(sysop); }, 'repo');
    rm.removeAttribute('aria-pressed');
    rm.setAttribute('aria-label', t('sysop.ev_remove_filter', { repo }));
    const x = document.createElement('span');
    x.setAttribute('aria-hidden', 'true');
    x.textContent = '✕';
    rm.appendChild(x);
    bar.appendChild(rm);
  }
  dom.sysopEventsEl.appendChild(bar);
  // the chips scroll sideways when a language's words are longer than the panel: the fade at the end shows only while some are hidden
  const clip = () => bar.classList.toggle('is-clipped', bar.scrollLeft + bar.clientWidth < bar.scrollWidth - 1);
  bar.addEventListener('scroll', clip, { passive: true });
  if (typeof requestAnimationFrame === 'function') requestAnimationFrame(clip);

  const list = document.createElement('div');
  list.className = 'sysop-ev-list';
  if (eventsFilter.kind === 'all' || eventsFilter.kind === 'auto') renderAutomationsLink(list, autos);
  // the sysop's notes are its scratch memory, not events: they wait under Memory, and the timeline comes first (G50)
  if (eventsFilter.kind === 'memory') renderSysopNotes(list, sysNotes);
  const items = eventsFilter.kind === 'memory' ? [] : eventItems(evs).filter(eventMatches);
  const now = items.filter(eventIsNow);
  const earlier = items.filter((it) => !eventIsNow(it));
  const latestRenameByTab = new Map();
  for (const ev of evs) if (ev && ev.kind === 'autoname' && ev.tab && !latestRenameByTab.has(ev.tab)) latestRenameByTab.set(ev.tab, null);
  for (const ev of evs) if (ev && ev.kind === 'autoname' && ev.tab) latestRenameByTab.set(ev.tab, ev.id);
  const section = (title, its) => {
    if (!its.length) return;
    const h = document.createElement('div');
    h.className = 'sysop-ev-section';
    h.textContent = title;
    list.appendChild(h);
    for (const it of its) {
      if (it.group) list.appendChild(markLine(renderPrefetchGroup(it)));
      else if (it.ev.kind === 'autocontext') list.appendChild(markLine(renderAutocontextRow(it.ev)));
      else list.appendChild(markLine(renderSystemEventRow(it.ev, { isLatestForTab: latestRenameByTab.get(it.ev.tab) === it.ev.id })));
    }
  };
  section(t('sysop.ev_now'), now);
  section(now.length ? t('sysop.ev_earlier') : t('sysop.ev_last_12h'), earlier);
  if (!items.length && !list.querySelector('.sysop-ev-to-now, .sysop-note')) {
    const empty = document.createElement('div');
    empty.className = 'sysop-ev-empty';
    empty.textContent = eventsFilter.kind === 'all' && !eventsFilter.key
      ? t('sysop.ev_empty_all')
      : eventsFilter.kind === 'memory' ? t('sysop.ev_empty_memory') : t('sysop.ev_empty_kind');
    list.appendChild(empty);
  }
  // the note about the agents' cards only when there is an agent with a card to look at (G62)
  if (state.terminals.some((x) => tabAgentKind(x))) {
    const foot = document.createElement('div');
    foot.className = 'sysop-ev-foot';
    foot.textContent = t('sysop.ev_foot');
    list.appendChild(foot);
  }
  dom.sysopEventsEl.appendChild(list);
  keepPanelToast(dom.sysopEventsEl);
  list.scrollTop = keepTop;
  dom.sysopEventsEl.scrollTop = keepOuter;
}

// markLine(row) -> the row in Events' one structure (G60): an icon column, a text column, and its time on the first line at the right
// (moved from the row's meta into its body), with the buttons, if any, on a line under the text. It is marked one line (is-line: no
// rule) when it says one thing: no second line of words and nothing under it; a row with more keeps a quiet rule in the gutter that
// groups its lines, so every row's icon and text sit at the same x
export function markLine(row) {
  const body = row.querySelector('.sysop-sysev-body');
  const meta = row.querySelector('.sysop-sysev-meta');
  const tm = meta && meta.querySelector('.sysop-sysev-time');
  if (body && tm) body.appendChild(tm);
  if (meta && !meta.childNodes.length) meta.remove();
  const sub = row.querySelector('.sysop-sysev-sub');
  const one = !(sub && sub.textContent.trim()) && !row.querySelector('.sysop-sysev-meta');
  row.classList.toggle('is-line', one);
  return row;
}

// The live schedules and triggers are in the Now view: one line here says how many and leads there
// (counted by state: "2 schedules paused", "1 running, 1 paused", never "running" for a paused one)
export function automationsLinkText(autos) {
  const run = autos.filter((a) => a.state === 'active').length;
  const paused = autos.filter((a) => a.state === 'paused').length;
  if (run && paused) return t('sysop.ev_see_now_mixed', { run: t('sysop.ev_n_running', { n: run }), paused: t('sysop.ev_n_paused', { n: paused }) });
  if (paused) return t('sysop.ev_see_now_paused', { n: paused });
  return run ? t('sysop.ev_see_now', { n: run }) : '';
}

function renderAutomationsLink(list, autos) {
  const text = automationsLinkText(autos);
  if (!text) return;
  const b = document.createElement('button');
  b.type = 'button';
  b.className = 'sysop-ev-to-now';
  b.dataset.chip = 'to-now';
  b.textContent = text;
  b.addEventListener('click', () => setSysopView('now'));
  list.appendChild(b);
}

// noteTitle(slug) -> a note's name as a title: "watch-state" -> "Watch state"
export function noteTitle(slug) {
  const s = String(slug || '').replace(/[-_.]+/g, ' ').replace(/\s+/g, ' ').trim();
  return s ? s[0].toUpperCase() + s.slice(1) : String(slug || '');
}

// What the Sysop keeps across conversations (its notes), under Memory: shown, and removable, so nothing it remembers is hidden. A note
// reads as a title made from its slug (the slug dim beside it, as the sysop names it) and its first line in the page's text face
export function renderSysopNotes(list, items) {
  if (!items.length) return;
  const h = document.createElement('div');
  h.className = 'sysop-ev-section';
  h.textContent = t('sysop.ev_notes_title');
  list.appendChild(h);
  for (const n of items) {
    const row = document.createElement('div');
    row.className = 'sysop-sysev sysop-note';
    const body = document.createElement('div');
    body.className = 'sysop-sysev-body';
    const ico = document.createElement('span');
    ico.className = 'sysop-sysev-ico sysop-auto-ico';
    ico.innerHTML = ICO_PENCIL_SVG;
    const text = document.createElement('span');
    text.className = 'sysop-sysev-text';
    const slug = document.createElement('span');
    slug.className = 'sysop-note-slug';
    slug.textContent = n.name;
    text.append(noteTitle(n.name), ' ', slug);
    const sub = document.createElement('span');
    sub.className = 'sysop-sysev-sub sysop-note-body';
    sub.textContent = n.preview;
    sub.title = n.preview;
    text.appendChild(sub);
    body.append(ico, text);
    const meta = document.createElement('div');
    meta.className = 'sysop-sysev-meta';
    meta.appendChild(evButton(t('sysop.ev_note_delete'), t('sysop.ev_note_delete_title'), async () => {
      const r = await boxFetch('/api/bot/note', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ name: n.name, action: 'delete' }) });
      const data = await r.json().catch(() => ({}));
      showTermToast(r.ok ? t('sysop.ev_note_forgot', { name: noteTitle(n.name) }) : errorText(data, t('sysop.ev_note_not_deleted')), r.ok ? 'ok' : 'error', 2200);
    }));
    const ago = fmtAgo(n.at);
    if (ago) {
      const tm = document.createElement('span');
      tm.className = 'sysop-sysev-time';
      tm.dataset.ts = String(n.at);
      tm.textContent = ago;
      meta.appendChild(tm);
    }
    row.append(body, meta);
    list.appendChild(markLine(row));
  }
}

function evButton(label, title, onClick) {
  const v = document.createElement('button');
  v.type = 'button';
  v.className = 'sysop-sysev-edit';
  v.title = title;
  v.textContent = label;
  v.addEventListener('click', onClick);
  return v;
}

export function renderPrefetchGroup(it) {
  const made = it.items.filter((e) => e.phase === 'made');
  const failed = it.items.filter((e) => e.phase === 'failed');
  const row = document.createElement('div');
  row.className = `sysop-sysev sysop-sysev-ctx is-${failed.length && !made.length ? 'failed' : 'made'}`;
  const body = document.createElement('div');
  body.className = 'sysop-sysev-body';
  const ico = document.createElement('span');
  ico.className = 'sysop-sysev-ico';
  ico.innerHTML = ICO_BOOK_SVG;
  const text = document.createElement('span');
  text.className = 'sysop-sysev-text';
  const took = it.items.reduce((a, e) => a + (e.took || 0), 0);
  text.append(t('sysop.ev_prefetch', { n: made.length }));
  const sub = document.createElement('span');
  sub.className = 'sysop-sysev-sub';
  sub.textContent = [t('sysop.ev_prefetch_sub'), took ? t('sysop.ev_prefetch_took', { n: Math.round(took) }) : '',
    failed.length ? t('sysop.n_failed', { n: failed.length }) : ''].filter(Boolean).join(' · ');
  text.appendChild(sub);
  body.append(ico, text);
  const meta = document.createElement('div');
  meta.className = 'sysop-sysev-meta';
  const repos = document.createElement('span');
  repos.className = 'sysop-ev-repos';
  for (const e of it.items) {
    repos.appendChild(evButton(e.repo || t('sysop.ev_repository'), e.phase === 'made' ? t('sysop.ev_see_context_of', { repo: e.repo }) : `${e.repo}: ${e.error || t('sysop.pill_failed')}`,
      () => (e.phase === 'made' ? openContextViewer({ key: e.key }) : openRepoContextPopover(e.key))));
  }
  const tm = document.createElement('span');
  tm.className = 'sysop-sysev-time';
  tm.dataset.ts = String(it.lastTs);
  tm.textContent = fmtAgo(it.lastTs);
  meta.append(repos, tm);
  row.append(body, meta);
  return row;
}

function sysevTabChip(ev, liveTab, name) {
  const known = ev.tab && typeof actions.getKnownTab === 'function' ? actions.getKnownTab(ev.tab) : null;
  const kind = (liveTab && (tabAgentKind(liveTab) || 'shell'))
    || (isAgentId(ev.agent) ? ev.agent : '')
    || (known && known.kind)
    || 'shell';
  const chipObj = {
    address: ev.tab || '',
    name: name || (liveTab ? tabDisplayName(liveTab) : (known && known.name) || ev.tab || t('sysop.ev_tab')),
    kind,
    live: Boolean(liveTab),
    unknown: !liveTab && !known,
  };
  if (typeof actions.tabChip === 'function') return actions.tabChip(chipObj);
  const fallback = document.createElement('span');
  fallback.className = 'tab-ref';
  fallback.textContent = chipObj.name;
  return fallback;
}

export function renderAutocontextRow(ev) {
  const liveTab = ev.tab ? state.terminals.find((t) => t.address === ev.tab) : null;
  const stale = ev.phase === 'started' && Date.now() - (ev.ts || 0) > AUTOCONTEXT_STALE_MS;
  const row = document.createElement('div');
  row.className = `sysop-sysev sysop-sysev-ctx is-${stale ? 'stale' : ev.phase || 'made'}`;

  const body = document.createElement('div');
  body.className = 'sysop-sysev-body';
  const ico = document.createElement('span');
  ico.className = 'sysop-sysev-ico';
  ico.innerHTML = ICO_BOOK_SVG;
  const textWrap = document.createElement('span');
  textWrap.className = 'sysop-sysev-text';
  const repo = document.createElement('span');
  repo.className = 'sysop-sysev-repo';
  repo.textContent = ev.repo || t('sysop.repo_fallback');
  repo.title = ev.commit ? t('sysop.ev_repo_at_commit', { repo: ev.repo, commit: ev.commit }) : '';
  const forTab = ev.tab ? [' · ', ...withNodes(t('sysop.ev_for_tab'), { tab: sysevTabChip(ev, liveTab) })] : [];
  const sub = document.createElement('span');
  sub.className = 'sysop-sysev-sub';
  sub.textContent = CTX_REASONS[ev.reason] || '';
  if (ev.phase === 'started' && !stale) {
    textWrap.append(...withNodes(t('sysop.ev_ctx_writing'), { repo }), ...forTab);
  } else if (ev.phase === 'started') {
    textWrap.append(...withNodes(t('sysop.ev_ctx_no_answer'), { repo }), ...forTab);
  } else if (ev.phase === 'failed') {
    textWrap.append(...withNodes(t('sysop.ev_ctx_failed'), { repo }), ...forTab);
    sub.textContent = `${ev.error || t('sysop.pill_failed')}${ev.retry_min ? ` · ${t('sysop.ev_retry_in', { n: ev.retry_min })}` : ''}`;
  } else {
    textWrap.append(...withNodes(t('sysop.ev_ctx_wrote'), { repo }), ...forTab);
    if (ev.took != null) sub.textContent = `${sub.textContent ? `${sub.textContent} · ` : ''}${t('sysop.dur_secs', { n: ev.took })}`;
  }
  if (sub.textContent) textWrap.append(sub);
  body.append(ico, textWrap);

  const meta = document.createElement('div');
  meta.className = 'sysop-sysev-meta';
  if (ev.phase === 'failed' || stale) {
    const r = ctxRepoByKey(ev.key);
    if (r && r.state !== 'writing' && (r.top || ev.top)) meta.appendChild(evButton(t('sysop.ctx_retry_now'), t('sysop.ev_retry_title'), () => rewriteContext(ev.key)));
    meta.appendChild(evButton(t('sysop.ctx_settings'), t('sysop.ev_settings_title'), () => { if (typeof actions.openSettings === 'function') actions.openSettings('sysop'); }));
  } else if (ev.phase === 'made') {
    meta.appendChild(evButton(t('sysop.ctx_view'), t('sysop.ev_view_title'), () => openContextViewer({ key: ev.key })));
  }
  const ago = fmtAgo(ev.ts);
  if (ago) {
    const tm = document.createElement('span');
    tm.className = 'sysop-sysev-time';
    tm.dataset.ts = String(ev.ts);
    tm.textContent = ago;
    meta.appendChild(tm);
  }
  row.append(body, meta);
  if (ev.phase === 'started' && !stale) {
    const bar = document.createElement('div');
    bar.className = 'ctx-progress';
    bar.innerHTML = '<i></i>';
    row.appendChild(bar);
  }
  return row;
}

// the automation an event is about, by name: the event's own, else the live automation's (an event written before events had names),
// else the names of a pause or resume of many, else "an automation" (never a bare id such as "a3")
export function eventAutoName(ev) {
  if (ev.name) return ev.name;
  const id = String(ev.auto || '');
  if (/^a\d+$/.test(id)) {
    const autos = (state.lastSysopSnap && Array.isArray(state.lastSysopSnap.automations)) ? state.lastSysopSnap.automations : [];
    const a = autos.find((x) => x.id === id);
    return a && a.name ? a.name : t('sysop.ev_auto_fallback');
  }
  return id || t('sysop.ev_auto_fallback');
}

// the line under it: why (ended after 3 runs, skipped: its last run was still going), then when it runs; all in the page's language
export function eventAutoSub(ev, trigger = ev.of === 'trigger') {
  // a cancel and an end say how many runs it made, how many failed, and who cancelled it: "5 runs · by you" (G44), "6 runs · 2 failed"
  // (G82: the runs the user got, as Now counts them)
  const made = runsMade(ev);
  const runs = [made > 0 ? t('sysop.ev_auto_runs', { n: made }) : '', failedWord(ev)].filter(Boolean).join(' · ');
  if (ev.phase === 'cancelled') {
    const by = (/^cancelled_(user|sysop|phone)$/.exec(ev.why_code || '') || [])[1];
    return [runs, by ? t(`sysop.ev_auto_by_${by}`) : ''].filter(Boolean).join(' · ');
  }
  if (ev.phase === 'ended') return [runs, ev.why_code === 'max_runs' ? '' : autoWhy(ev.why_code, made)].filter(Boolean).join(' · ');
  // the brain breaker's pause, its notify folded in (G65): the failure's one sentence, until when (G84); the title says it paused
  if (ev.phase === 'paused' && /^brain_(quota|login)$/.test(ev.why_code || '')) return failSentence(ev.why_code, Number(ev.until) || 0);
  const why = autoWhy(ev.why_code, ev.runs);
  const when = ev.phase === 'ended' ? '' : cadence({ kind: trigger ? 'trigger' : 'schedule', label: ev.label, when: ev.when,
    text: ev.match, cron: ev.cron, every: ev.every, at: ev.at });
  return [why, when].filter(Boolean).join(' · ');
}

// notifyWords(ev) -> a notify's words: the brain breaker's from its code, in the page's language: the failure's sentence and the pause's
// (G84; its English text is for the audit and the brain), else the brain's own text
export function notifyWords(ev) {
  const m = /^brain_paused_(quota|login)$/.exec(String((ev && ev.code) || ''));
  if (!m) return String((ev && ev.text) || '');
  return `${failSentence(m[0], Number(ev.until) || 0)} ${t('sysop.fail_paused_long')}`;
}

// ---- Agents a restart stopped (kind `interrupted`, swarmbox_sysop/agentwatch.py): one sentence, in the chat and in Events, with one
// action that opens the chat with a request to resume them in the composer; the user reads it and sends it (it never sends)
const listWords = (words) => (typeof Intl.ListFormat === 'function' ? new Intl.ListFormat(locale(), { type: 'conjunction' }).format(words) : words.join(', '));
const stoppedNames = (ev) => listWords((Array.isArray(ev.agents) ? ev.agents : []).map((a) => a.name || a.tab).filter(Boolean));

export function stoppedWords(ev) {
  const n = Array.isArray(ev.agents) ? ev.agents.length : 0;
  if (!n) return ev.text || '';
  const time = new Date(ev.at || ev.ts).toLocaleTimeString(locale(), { hour: '2-digit', minute: '2-digit' });
  return t(ev.box ? 'sysop.stopped_box' : 'sysop.stopped_sysop', { n, time, names: stoppedNames(ev) });
}

export function resumeButton(ev, className) {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = className;
  b.textContent = t('sysop.stopped_ask');
  b.title = t('sysop.stopped_ask_title');
  b.addEventListener('click', (e) => {
    e.stopPropagation();
    if (typeof actions.askSysop === 'function') actions.askSysop(t('sysop.stopped_ask_goal', { names: stoppedNames(ev) }));
  });
  return b;
}

// a notification the Sysop sent you, a schedule / trigger that ran, was skipped or ended, a damaged sysop file set aside, or agents a
// restart stopped
// cancelUndoable(ev) -> a cancel the server still restores: under 10 minutes old, and the automation is still the one it cancelled
export function cancelUndoable(ev, now = Date.now()) {
  if (!ev || ev.kind !== 'automation' || ev.phase !== 'cancelled' || !/^a\d+$/.test(String(ev.auto || '')) || now - (ev.ts || 0) >= RESTORE_MS) return false;
  const autos = (state.lastSysopSnap && Array.isArray(state.lastSysopSnap.automations)) ? state.lastSysopSnap.automations : [];
  const a = autos.find((x) => x.id === ev.auto);
  return Boolean(a && a.state === 'ended' && Math.abs((a.ended || 0) - (ev.ts || 0)) < 5000);
}

// refusalWords(code, fields, fallback) -> a refused schedule or trigger in the page's language, from its code (AutomationError.code: every_too_short
// {min: 60} -> "Schedules run at most once a minute"); an unknown code, or none, leaves the fallback (the English the brain read)
export function refusalWords(code, fields, fallback = '') {
  const key = `sysop.refused_${code || ''}`;
  return code && has(key) ? t(key, fields && typeof fields === 'object' ? fields : {}) : fallback;
}

export function renderAutomationEventRow(ev) {
  const row = document.createElement('div');
  const evPhase = ev.kind === 'notify' ? `notify-${ev.level || 'info'}` : (ev.kind === 'damaged_file' || ev.kind === 'interrupted') ? 'notify-warn' : ev.phase || 'fired';
  row.className = `sysop-sysev sysop-auto-ev is-${evPhase}`;
  const body = document.createElement('div');
  body.className = 'sysop-sysev-body';
  const ico = document.createElement('span');
  ico.className = 'sysop-sysev-ico sysop-auto-ico';
  const text = document.createElement('span');
  text.className = 'sysop-sysev-text';
  const sub = document.createElement('span');
  sub.className = 'sysop-sysev-sub';
  if (ev.kind === 'notify') {
    ico.innerHTML = ICO_BELL_SVG;
    // the brain's Markdown inline (code, bold, tab chips) with the chat's renderer; the level is the mark's color, and a word only when urgent
    if (ev.code) text.append(notifyWords(ev));
    else text.append(ev.text ? linkTabs(ev.text) : t('sysop.ev_notify_fallback'));
    // a timer run's news names its run as the chat's row does: "Watch · run 4 · 09:24" (G75: the one time of the run)
    const run = ev.run_name ? [ev.run_name, ev.run ? t('sysop.run_n', { n: ev.run }) : '', ev.run_t ? fmtClock(ev.run_t) : ''] : [];
    sub.textContent = [...run, ev.level === 'urgent' ? t('sysop.ev_notify_urgent') : ''].filter(Boolean).join(' · ');
    if (run.length) sub.classList.add('is-run');
  } else if (ev.kind === 'damaged_file') {
    ico.innerHTML = ICO_BELL_SVG;
    text.append(t('sysop.ev_damaged', { file: ev.file || '?' }));
    sub.textContent = t('sysop.ev_damaged_kept', { kept: ev.kept || '?' });
  } else if (ev.kind === 'interrupted') {
    ico.innerHTML = ICO_BELL_SVG;
    text.append(stoppedWords(ev));
  } else if (ev.phase === 'refused') {
    // a schedule or trigger the sysop asked for and did not get, with why: a refusal leaves a trace even when the reply forgets it
    const of = ev.of === 'trigger' ? 'trigger' : 'schedule';
    ico.innerHTML = of === 'trigger' ? ICO_BOLT_SVG : ICO_CLOCK_SVG;
    text.append(ev.auto ? t(`sysop.ev_auto_refused_${of}_named`, { auto: `“${ev.auto}”` }) : t(`sysop.ev_auto_refused_${of}`));
    sub.textContent = refusalWords(ev.code, ev.fields, ev.why || '');
  } else {
    // by name, and worded from its fields (automations.event_fields), never the English text the brain reads
    const trigger = ev.of === 'trigger' || /^a\d+ \[[a-z]+\] when /.test(String(ev.text || ''));
    ico.innerHTML = trigger ? ICO_BOLT_SVG : ICO_CLOCK_SVG;
    const key = { fired: 'sysop.ev_auto_fired', skipped: 'sysop.ev_auto_skipped', ended: 'sysop.ev_auto_ended', paused: 'sysop.ev_auto_paused_by', resumed: 'sysop.ev_auto_resumed_by',
      cancelled: 'sysop.ev_auto_cancelled', restored: 'sysop.ev_auto_restored' }[ev.phase] || 'sysop.ev_auto_other';
    text.append(t(key, { auto: eventAutoName(ev) }));
    sub.textContent = eventAutoSub(ev, trigger);
  }
  if (sub.textContent) text.appendChild(sub);
  body.append(ico, text);
  const meta = document.createElement('div');
  meta.className = 'sysop-sysev-meta';
  if (ev.kind === 'interrupted' && Array.isArray(ev.agents) && ev.agents.length) meta.appendChild(resumeButton(ev, 'sysop-sysev-edit'));
  if (cancelUndoable(ev)) {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = 'sysop-sysev-edit';
    b.textContent = t('sysop.now_undo');
    b.title = t('sysop.now_undo_title');
    b.setAttribute('aria-label', `${t('sysop.now_undo')} · ${eventAutoName(ev)}`);
    b.addEventListener('click', (e) => { e.stopPropagation(); automationAction(ev.auto, 'restore', eventAutoName(ev)); });
    meta.appendChild(b);
  }
  // a timer run's notify says the run's one time (run_t: when it ended, as the chat's row and Now say it, G75); its clock in the title
  const at = (ev.kind === 'notify' && ev.run_t) || ev.ts;
  const ago = fmtAgo(at);
  if (ago) {
    const tm = document.createElement('span');
    tm.className = 'sysop-sysev-time';
    tm.dataset.ts = String(at);
    tm.textContent = ago;
    tm.title = fmtClock(at);
    meta.appendChild(tm);
  }
  row.append(body, meta);
  return row;
}

export function renderSystemEventRow(ev, opts = {}) {
  if (ev.kind === 'autocontext') return renderAutocontextRow(ev);
  if (ev.kind === 'automation' || ev.kind === 'notify' || ev.kind === 'damaged_file' || ev.kind === 'interrupted') return renderAutomationEventRow(ev);
  const row = document.createElement('div');
  const liveTab = ev.tab ? state.terminals.find((t) => t.address === ev.tab) : null;
  const isLive = Boolean(liveTab);
  const canRename = Boolean(ev.kind === 'autoname' && isLive && opts.isLatestForTab);
  row.className = `sysop-sysev${isLive ? '' : ' is-closed'}`;

  const body = document.createElement('div');
  body.className = 'sysop-sysev-body';

  if (ev.kind === 'autoname') {
    const ico = document.createElement('span');
    ico.className = 'sysop-sysev-ico';
    ico.innerHTML = ICO_PENCIL_SVG;

    const textWrap = document.createElement('span');
    textWrap.className = 'sysop-sysev-text';
    const oldS = String(ev.old_title || ev.tab || t('sysop.ev_tab'));
    const newS = String(ev.new_title || '');
    const known = ev.tab && typeof actions.getKnownTab === 'function' ? actions.getKnownTab(ev.tab) : null;
    const chipKind = (liveTab && (tabAgentKind(liveTab) || 'shell'))
      || (isAgentId(ev.agent) ? ev.agent : '')
      || (known && known.kind)
      || 'shell';
    const chipObj = {
      address: ev.tab || '',
      name: newS || (liveTab ? tabDisplayName(liveTab) : oldS),
      kind: chipKind,
      live: isLive,
      unknown: !isLive && !known,
    };

    const oldEl = document.createElement('span');
    oldEl.className = 'sysop-sysev-old';
    oldEl.textContent = oldS;
    const arrow = document.createElement('span');
    arrow.className = 'sysop-sysev-arrow';
    arrow.textContent = '→';

    const chipEl = typeof actions.tabChip === 'function' ? actions.tabChip(chipObj) : document.createTextNode(chipObj.name);
    textWrap.append(...withNodes(t('sysop.ev_renamed'), { old: oldEl, arrow, tab: chipEl }));
    body.append(ico, textWrap);
  } else {
    // no mark of its own, but its place: its text starts at the same x as every other event's (G60)
    const ico = document.createElement('span');
    ico.className = 'sysop-sysev-ico';
    ico.setAttribute('aria-hidden', 'true');
    const textWrap = document.createElement('span');
    textWrap.className = 'sysop-sysev-text';
    textWrap.textContent = ev.text || t('sysop.ev_other');
    body.append(ico, textWrap);
  }

  const meta = document.createElement('div');
  meta.className = 'sysop-sysev-meta';
  if (ev.kind === 'autoname' && !isLive) {
    const closedTag = document.createElement('span');
    closedTag.className = 'sysop-sysev-state';
    closedTag.textContent = t('sysop.ev_closed');
    meta.appendChild(closedTag);
  }
  const ago = fmtAgo(ev.ts);
  if (ago) {
    const tm = document.createElement('span');
    tm.className = 'sysop-sysev-time';
    tm.dataset.ts = String(ev.ts);
    tm.textContent = ago;
    meta.appendChild(tm);
  }
  if (canRename) {
    const editBtn = document.createElement('button');
    editBtn.type = 'button';
    editBtn.className = 'sysop-sysev-edit';
    editBtn.title = t('sysop.ev_rename_title');
    editBtn.setAttribute('aria-label', t('sysop.ev_rename_aria', { name: ev.new_title || ev.tab }));
    editBtn.innerHTML = `${ICO_PENCIL_SVG}<span>${t('sysop.ev_rename')}</span>`;
    editBtn.addEventListener('click', () => startInlineRename(ev.tab));
    meta.appendChild(editBtn);
  }

  row.append(body, meta);
  return row;
}

export function initSysopEvents() {
  if (sysopEventsInitialized || typeof document === 'undefined') return;
  sysopEventsInitialized = true;
  try {
    const v = localStorage.getItem('sb.sysopView');
    if (SYSOP_VIEWS.includes(v)) state.sysopView = v;
  } catch (_) {}
  viewTabs().forEach((tab, i) => {
    if (!tab) return;
    tab.addEventListener('click', () => setSysopView(SYSOP_VIEWS[i]));
    // the tab list's keys (WAI-ARIA tabs): the arrows, Home and End pick a view and move the focus with it
    tab.addEventListener('keydown', (e) => {
      const n = SYSOP_VIEWS.length;
      const to = { ArrowRight: (i + 1) % n, ArrowLeft: (i + n - 1) % n, Home: 0, End: n - 1 }[e.key];
      if (to === undefined) return;
      e.preventDefault();
      setSysopView(SYSOP_VIEWS[to]);
      const next = viewTabs()[to];
      if (next) next.focus();
    });
  });
  setSysopView(state.sysopView);
  // "2m ago" moves on in place: no redraw, so the scroll, the open rows and the focus stay
  setInterval(() => {
    if (state.sysopView === 'now') tickTimes(dom.sysopNowEl);
    else if (state.sysopView === 'events') tickTimes(dom.sysopEventsEl);
  }, 30000);
}
