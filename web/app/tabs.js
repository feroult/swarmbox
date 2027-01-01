// Sidebar, topbar, mobile sessions sheet, and active tab status bar rendering.

import { firstLine } from './first-line.js';
import { formatShortcut } from './shortcuts.js';
import { state, dom, actions, isAgentId, agentLabel, applyAgentColor } from './state.js';
import {
  ICO_BRANCH_SVG,
  ICO_BOOK_SVG,
  ICO_FOLDER_SVG,
  PROJECT_ICONS,
  ICO_PLUS_SM_SVG,
  ICO_MB_DOTS_SVG,
  ICO_MB_X_SVG,
  ICO_PENCIL_SVG,
  REPO_GROUP_ACCENTS,
  shortDisplayPath,
  tabTitleParts,
  tabState,
  tabSubtitle,
  tabLive,
  tabFolder,
  tabSummaryText,
  tabAgentKind,
  pixelIconAtWork,
  pixelIconHtml,
  makeMiniPixelIcon,
  stateBadgeText,
  stuckBadge,
  stateWord,
  tabStuck,
  tabBackground,
} from './icons.js';
import {
  agentAxis,
  agentTitle as agentTitleOf,
  AGENT_GLYPH,
  WORK_GLYPH,
  workAxis,
  nextStep,
  wtStatusOf,
  wtStatusVersion,
  forgetWtStatuses,
  WT_STATUS_TTL_MS,
  createUnseenTracker,
} from './card-status.js';
import { t as tr } from './i18n.js';
import {
  closeCardMenu,
  openCardMenu,
  openPopover,
  closePopover,
  openRenamePopover,
  startInlineRename,
  commitInlineRename,
  forgetSession,
  showTermToast,
  scrollWithin,
  openItemsMenu,
  keepMenuAnchor,
} from './ui-chrome.js';
import { makeWindow, winButton, winCard, winGroup, winRow } from './window.js';
import { openNewAgentPopover } from './new-agent.js';
import {
  orderTabs,
  accentOf,
  cardKey,
  isQuiet,
  tideOf,
  fuseOf,
  attentionOf,
  nextAttention,
  sectionOf,
  newestFirst,
  SECTIONS,
  GROUPINGS,
  projectLetters,
  PROJECT_ICON_NAMES,
} from './sidebar-order.js';
import { GIT_SVG, PULSE_MS, gitFootEl, headGitOf, gitPanelOpen, initGitPanel, placesOf, setGitPanel } from './git-panel.js';
import {
  initSidebarLayout,
  isCollapsed,
  isFolded,
  foldOverride,
  foldAfterMin,
  density,
  moveCard,
  moveGroup,
  setCollapsed,
  setCollapsedMany,
  unfold,
  groupBy,
  projectIcon,
  setProjectLook,
  tideHeld,
  setAwake,
  setPrefs,
  noteSeen,
  lastSeenMs,
  wokeMs,
  wake,
  pushUndo,
  tideNow,
  isDragging,
  undoLast,
} from './sidebar-layout.js';
import {
  terminalRepoGroupInfo,
  openWorktreePopover,
  requestCloseTab,
  openRepoWorktreesPopover,
  placeOf,
  shownPushJob,
  shownCheckJob,
  resumeSession,
} from './worktrees.js';
import { readGroup } from './box-api.js';
import { cameFrom, comingShown, showComing } from './soon.js';
import { bind as watchHand, byPointer } from './dialog-focus.js';

// Never wipe sidebar/tab DOM mid-click: defer background snapshot re-renders while a pointer
// is pressed on any tab bar so a live status tick between mousedown and mouseup never swallows clicks.
let tabBarPointerHeld = false;
let tabBarRenderDeferred = false;
let tabBarPointerTimer = null;
let tabsListenersBound = false;

// Closing a tab mid-turn asks twice: its ✕ arms into "End?" for CLOSE_ARM_MS and a second press ends it; Esc, the pointer leaving
// it, a press elsewhere or the timeout disarm it. An idle tab closes at once; the worktree popover (work to keep) comes first.
export const CLOSE_ARM_MS = 4000;
let closeArm = null; // { id, until, timer }

// closeNeedsArm(t) -> whether closing t would cut a turn short: working, or blocked on a dialog
export function closeNeedsArm(t) {
  const s = tabState(t);
  return s === 'working' || s === 'blocked';
}

// closeStep(arm, id, busy, now) -> 'close' or 'arm': what a press on the ✕ of tab id does, given the armed state
export function closeStep(arm, id, busy, now) {
  if (!busy) return 'close';
  return arm && arm.id === id && now < arm.until ? 'close' : 'arm';
}

export function closeArmedId() {
  return closeArm ? closeArm.id : '';
}

export function disarmClose(rerender = true) {
  if (!closeArm) return;
  clearTimeout(closeArm.timer);
  closeArm = null;
  if (rerender) rerenderKeepingFocus();
}

function armClose(id) {
  if (closeArm) clearTimeout(closeArm.timer);
  closeArm = { id, until: Date.now() + CLOSE_ARM_MS, timer: setTimeout(() => { closeArm = null; rerenderKeepingFocus(); }, CLOSE_ARM_MS) };
  // armed from its row (Delete): the armed ✕ takes the focus, so "End …?" is what a screen reader says and a second Delete ends it
  const from = typeof document !== 'undefined' ? document.activeElement : null;
  const place = from && from.dataset && from.dataset.rowFor === id ? from.dataset.place : '';
  rerenderKeepingFocus();
  if (place) {
    const btn = document.querySelector(`[data-close-for="${CSS.escape(id)}"][data-place="${place}"]`);
    if (btn) btn.focus({ preventScroll: true });
  }
}

// closeTab(t): a press on a ✕ (sidebar card or row, top tab, Sessions sheet)
export function closeTab(t) {
  const id = t.address;
  return requestCloseTab(id, {
    arm: () => {
      const cur = state.terminals.find((x) => x.address === id) || t;
      if (closeStep(closeArm, id, closeNeedsArm(cur), Date.now()) === 'arm') { armClose(id); return true; }
      disarmClose(false);
      return false;
    },
  });
}

// The ✕ of tab t in one place (card, row, top, sheet): its armed look and name, and what disarms it
function wireCloseBtn(btn, t, label, place, rowEl) {
  btn.dataset.closeFor = t.address;
  btn.dataset.place = place;
  btn.dataset.rowClose = '1';
  if (closeArm && closeArm.id === t.address) {
    btn.classList.add('is-armed');
    btn.textContent = tr('tabs.end_confirm');
    btn.title = tr('tabs.end_named', { name: label });
    btn.setAttribute('aria-label', btn.title);
    if (rowEl) rowEl.classList.add('is-close-armed');
  }
  btn.addEventListener('click', async (e) => {
    e.stopPropagation();
    closeCardMenu();
    await closeTab(t);
  });
  btn.addEventListener('pointerleave', (e) => {
    if (e.pointerType === 'mouse' && closeArm && closeArm.id === t.address) disarmClose();
  });
}

// The "Stuck" pill of tab t: its explanation describes the badge and the row for assistive tech; a press shows it (a note under the
// row, or a toast for a top tab) without activating the tab
let stuckNoteFor = '';
let stuckDescSeq = 0;
function wireStuckBadge(badge, t, rowEl, noteHost, place) {
  const text = badge.title;
  const desc = document.createElement('span');
  desc.className = 'stuck-desc';
  stuckDescSeq += 1;
  desc.id = `stuck-desc-${stuckDescSeq}`;
  desc.textContent = text;
  rowEl.appendChild(desc);
  badge.dataset.place = place;
  badge.setAttribute('aria-describedby', desc.id);
  rowEl.setAttribute('aria-describedby', desc.id);
  const key = `${place}|${t.address}`;
  const open = Boolean(noteHost) && stuckNoteFor === key;
  if (noteHost) badge.setAttribute('aria-expanded', open ? 'true' : 'false');
  if (open) {
    const note = document.createElement('div');
    note.className = 'stuck-note';
    note.textContent = text;
    noteHost.appendChild(note);
  }
  badge.addEventListener('click', (e) => {
    e.stopPropagation();
    if (!noteHost) { showTermToast(text, 'warn', 6000); return; }
    stuckNoteFor = open ? '' : key;
    rerenderKeepingFocus();
  });
}

// Busy: an agent with work in hand, working or waiting on you. A stuck agent stays busy, so the header, the sheet and the
// status bar give one number for the box however long it has been silent.
export const tabBusy = (tState) => tState === 'working' || tState === 'blocked';

// busyWords({ needs, stuck, working }) -> the busy words in full: what needs the user first ("1 needs you · 3 stuck"), else "2 working",
// else '' (the badge hides). Each agent is counted once, in one of the three, so the sum is the same in every language. A part never
// breaks inside (no-break spaces).
export const busyWords = (busy) => busyParts(busy).join(' · ');

function busyParts({ needs = 0, stuck = 0, working = 0 }) {
  const whole = (s) => s.replace(/ /g, '\u00a0');
  const parts = [];
  if (needs > 0) parts.push(whole(tr('tabs.busy_needs', { n: needs })));
  if (stuck > 0) parts.push(whole(tr('tabs.busy_stuck', { n: stuck })));
  if (!parts.length && working > 0) parts.push(whole(tr('tabs.busy_working', { n: working })));
  return parts;
}

// The stuck card's one action, "Ask sysop": a tap (click, Enter, Space) opens the sysop's chat with a question about this tab in
// the composer, which the user sends. It never sends and never switches the tab; "Open tab" is in the card's menu. In the sidebar's
// fixed-width card it wears the short word ({ short: true }), so the agent's name beside it is never cut; its full words stay its name.
export function stuckAskButton(t, label, sinceMs, { short = false } = {}) {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = 'stuck-ask';
  b.textContent = tr(short ? 'tabs.stuck_ask_short' : 'tabs.stuck_ask');
  if (short) b.setAttribute('aria-label', tr('tabs.stuck_ask'));
  b.title = tr('tabs.stuck_ask_title', { name: label });
  b.dataset.askFor = t.address;
  b.addEventListener('click', (e) => {
    e.stopPropagation();
    closeCardMenu();
    const n = Math.max(1, Math.floor((Date.now() - (sinceMs || Date.now())) / 60000));
    if (typeof actions.askSysop === 'function') actions.askSysop(tr('tabs.stuck_ask_goal', { name: label, n }));
  });
  return b;
}

function focusKey(el) {
  const ds = el && el.dataset;
  if (!ds || !ds.place) return '';
  if (ds.closeFor) return `close|${ds.closeFor}|${ds.place}`;
  if (ds.stuckFor) return `stuck|${ds.stuckFor}|${ds.place}`;
  if (ds.askFor) return `ask|${ds.askFor}|${ds.place}`;
  if (ds.rowFor) return `row|${ds.rowFor}|${ds.place}`;
  if (ds.gitToggle) return `git|toggle|${ds.place}`;
  if (ds.gitFor) return `git|${ds.gitFor}|${ds.place}`;
  if (ds.gitAct) return `gitact|${ds.gitAct}|${ds.place}`;
  if (ds.attnToggle) return `attn|toggle|${ds.place}`;
  if (ds.attnFor) return `attn|${ds.attnFor}|${ds.place}`;
  if (ds.tileFor) return `tile|${ds.tileFor}|${ds.place}`;
  if (ds.groupAdd) return `gadd|${ds.groupAdd}|${ds.place}`;
  // a group's own buttons share its chevron's key: when one goes with a redraw, the focus comes back to the chevron
  if (ds.groupFold || ds.groupFocus) return `gfold|${ds.groupFold || ds.groupFocus}|${ds.place}`;
  return '';
}

// a redraw rebuilds the rows: the row, ✕ or badge that had the focus has it again, so the arrows, Enter, Space, Delete and Esc keep
// working; when that tab is gone (closed), the focus goes to its list's stop instead of falling to the page. Closed with the mouse, it goes to
// the terminal or the message box: a row with the focus looks as one under the pointer
function restoreFocus(key) {
  if (!key || (document.activeElement && document.activeElement !== document.body)) return;
  const place = key.split('|').pop();
  let target = null;
  for (const el of document.querySelectorAll(`[data-place="${place}"]`)) {
    if (focusKey(el) === key) { target = el; break; }
  }
  const [what, address] = key.split('|');
  const closed = ['close', 'row', 'stuck', 'ask'].includes(what) && !state.terminals.some((t) => t.address === address);
  if (!target && closed && byPointer()) {
    if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop();
    return;
  }
  if (!target) target = [...document.querySelectorAll(`[data-row-for][data-place="${place}"]`)].find((r) => r.tabIndex === 0);
  if (target) target.focus({ preventScroll: true });
}

// a redraw also takes the row from under a pointer that stands still, and the browser sees the new one there only some frames later: its
// buttons would go and come back. The new row is drawn as hovered until the pointer moves.
const rowsUnderPointer = () => [...document.querySelectorAll('[data-row-for]:hover')].map((r) => [r.dataset.rowFor, r.dataset.place]);
const letHoverGo = () => { for (const r of document.querySelectorAll('[data-row-for][data-hover]')) delete r.dataset.hover; }; // (a work chip has a data-hover of its own)
function keepHover(under) {
  if (!under.length) return;
  for (const r of document.querySelectorAll('[data-row-for]')) if (under.some(([a, p]) => r.dataset.rowFor === a && r.dataset.place === p)) r.dataset.hover = '1';
  document.addEventListener('pointermove', letHoverGo, { once: true });
}

function rerenderKeepingFocus() {
  renderTabs(true);
}

// The rows of a session list (the sidebar's cards and shells, the top tabs, the Sessions sheet) are one Tab stop, as a tab list is:
// the selected row (or the one the arrows last reached, or the first) has tabindex 0 and the others -1. That row lends the stop to its
// own buttons (✕, ⋯, a badge), so they stay one Tab away without 30 tabs meaning 90 stops. ↑/↓ (←/→ on the top tabs), Home and End
// move, Enter and Space open, Delete closes (the busy tab's ✕ asks twice, as a press on it does).
const ROW_SCOPES = () => [document.querySelector('#sidebar .sidebar-body'), dom.topbarTabsEl, dom.sessionsSheetBodyEl].filter(Boolean);

function scopeRows(scope) {
  return [...scope.querySelectorAll('[data-row-for]')].filter((r) => r.getClientRects().length > 0 || r.tabIndex === 0);
}

function setRowStop(scope, stop) {
  for (const r of scope.querySelectorAll('[data-row-for]')) {
    const on = r === stop;
    r.tabIndex = on ? 0 : -1;
    for (const b of r.querySelectorAll('button')) b.tabIndex = on ? 0 : -1;
  }
}

function syncRowStops() {
  for (const scope of ROW_SCOPES()) {
    const rows = [...scope.querySelectorAll('[data-row-for]')];
    const focused = rows.find((r) => r.contains(document.activeElement));
    setRowStop(scope, focused || rows.find((r) => r.getAttribute('aria-selected') === 'true') || rows[0] || null);
  }
}

function onRowsKeydown(e) {
  if (e.altKey || e.ctrlKey || e.metaKey || e.defaultPrevented) return;
  const scope = e.currentTarget;
  const row = e.target && e.target.closest ? e.target.closest('[data-row-for]') : null;
  if (!row || !scope.contains(row) || e.target.closest('input')) return;
  if (e.key === 'Delete') {
    const x = row.querySelector('[data-row-close]');
    if (x) { e.preventDefault(); x.click(); }
    return;
  }
  if (e.target !== row) return; // Enter, Space and the arrows on its ✕, ⋯ or badge belong to that button
  // on an agent of the sidebar (a vertical list), ← collapses its project and → wakes it when it sleeps
  if ((e.key === 'ArrowLeft' || e.key === 'ArrowRight') && row.dataset.place === 'card' && row.dataset.cardKey) {
    e.preventDefault();
    const group = row.closest('.repo-group');
    const t = state.terminals.find((x) => x.address === row.dataset.rowFor);
    if (e.key === 'ArrowLeft' && group) collapseGroup(group.dataset.group, true);
    if (e.key === 'ArrowRight' && t && row.classList.contains('is-folded')) {
      if (isFolded(t)) unfold(t); else wake([t]);
    }
    return;
  }
  if (e.key === 'Enter' || e.key === ' ') {
    e.preventDefault();
    row.click();
    return;
  }
  const rows = scopeRows(scope);
  const i = rows.indexOf(row);
  const next = { ArrowDown: rows[i + 1], ArrowRight: rows[i + 1], ArrowUp: rows[i - 1], ArrowLeft: rows[i - 1], Home: rows[0], End: rows[rows.length - 1] };
  if (!(e.key in next)) return;
  e.preventDefault();
  const to = next[e.key];
  if (!to || to === row) return;
  setRowStop(scope, to);
  to.focus();
  scrollWithin(scope, to);
}

// a row is marked once for the list code above: which tab (or parked session) it stands for and in which list
function markRow(row, rowFor, place) {
  row.dataset.rowFor = rowFor;
  row.dataset.place = place;
  row.tabIndex = -1;
}

// "Now on <title>", once per switch, through the toast's polite live region; a toast on screen keeps it (it says something else)
let announcedActiveId = '';
function announceSwitch() {
  const id = state.activeId || '';
  const prev = announcedActiveId;
  announcedActiveId = id;
  if (!id || !prev || id === prev) return;
  const t = state.terminals.find((x) => x.address === id);
  const el = dom.termToastEl;
  if (!t || !el || el.classList.contains('visible')) return;
  el.classList.remove('interactive');
  el.dataset.tone = '';
  el.textContent = tr('chrome.now_on', { title: tabTitleParts(t).title });
}

export function releaseTabBarPointer() {
  if (tabBarPointerTimer) { clearTimeout(tabBarPointerTimer); tabBarPointerTimer = null; }
  if (!tabBarPointerHeld) return;
  tabBarPointerHeld = false;
  if (tabBarRenderDeferred) {
    tabBarRenderDeferred = false;
    setTimeout(() => { if (!tabBarPointerHeld) renderTabs(true); }, 0);
  }
}

export function initTabs() {
  if (tabsListenersBound || typeof window === 'undefined') return;
  tabsListenersBound = true;
  watchHand(); // a mouse or the keys, from the first press on (restoreFocus)
  for (const el of [dom.sidebarAgentsEl, dom.sidebarTabsEl, dom.topbarTabsEl, dom.sessionsSheetBodyEl]) {
    if (!el) continue;
    el.addEventListener('pointerdown', () => {
      tabBarPointerHeld = true;
      if (tabBarPointerTimer) clearTimeout(tabBarPointerTimer);
      tabBarPointerTimer = setTimeout(releaseTabBarPointer, 600);
    }, { passive: true, capture: true });
  }
  window.addEventListener('pointerup', releaseTabBarPointer, { passive: true, capture: true });
  window.addEventListener('pointercancel', releaseTabBarPointer, { passive: true, capture: true });
  // a press anywhere but the armed ✕, or Esc, disarms it; the redraw waits for the press like any other (no swallowed click)
  const disarmSoon = () => {
    if (!closeArm) return;
    disarmClose(false);
    setTimeout(() => renderTabs(), 0);
  };
  document.addEventListener('pointerdown', (e) => {
    const btn = e.target && e.target.closest ? e.target.closest('[data-close-for]') : null;
    if (closeArm && (!btn || btn.dataset.closeFor !== closeArm.id)) disarmSoon();
  }, { passive: true, capture: true });
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && closeArm) disarmClose();
  }, { capture: true });
  // a press outside the Inbox, or the git of the projects, closes its list
  document.addEventListener('pointerdown', (e) => {
    const strip = e.target && e.target.closest ? e.target.closest('.attn-strip, .git-strip') : null;
    if (attnOpen && !strip) setAttnOpen(false);
    if (gitPanelOpen() && !strip) setGitPanel(false);
  }, { passive: true, capture: true });
  for (const scope of ROW_SCOPES()) {
    scope.addEventListener('keydown', onRowsKeydown);
    scope.addEventListener('focusin', (e) => {
      const row = e.target && e.target.closest ? e.target.closest('[data-row-for]') : null;
      if (row && row.tabIndex !== 0) setRowStop(scope, row);
    });
  }
  const skip = document.getElementById('skip-to-terminal');
  if (skip) {
    skip.addEventListener('click', (e) => {
      const sess = state.tabSessions && state.tabSessions.get(state.activeId);
      if (!sess) return; // no tab: the link scrolls to the empty stage, which offers New agent / New shell
      e.preventDefault();
      sess.term.focus();
    });
  }
  if (!wtRefreshTimer) wtRefreshTimer = setInterval(refreshWorktreeStatuses, WT_STATUS_TTL_MS);
  // the agent list is the user's to order and fold (sidebar-layout.js): a drag holds the background redraws until the drop
  initSidebarLayout({
    render: (force) => renderTabs(force),
    hold: (on) => {
      if (on) {
        if (tabBarPointerTimer) { clearTimeout(tabBarPointerTimer); tabBarPointerTimer = null; }
        tabBarPointerHeld = true;
      } else releaseTabBarPointer();
    },
    read: () => { renderTabs(); updateFuses(); },
  });
  for (const el of [dom.sidebarAgentsEl, dom.sidebarInboxEl, dom.btnListView]) if (el) el.addEventListener('keydown', onAgentListKeydown);
  actions.cardMenuExtras = cardMenuExtras;
  for (const b of [dom.btnListView, dom.btnMobileListView]) if (b) b.addEventListener('click', () => openListMenu(b));
  if (dom.sessionsFindEl) dom.sessionsFindEl.addEventListener('input', () => { state.mobileSessionsFilter = dom.sessionsFindEl.value; renderTabs(true); });
  if (dom.sessionsSheetBodyEl) bindHold(dom.sessionsSheetBodyEl);
  // the scrollbar of the sidebar shows while it scrolls
  const body = dom.sidebarAgentsEl && dom.sidebarAgentsEl.closest('.sidebar-body');
  if (body) {
    let still = 0;
    body.addEventListener('scroll', () => {
      body.dataset.scrolling = '1';
      clearTimeout(still);
      still = setTimeout(() => { delete body.dataset.scrolling; }, 900);
    }, { passive: true });
  }
  // the tide runs on the clock: a quiet card dozes, then docks; its fuse empties on the way (only a change of level redraws)
  if (!tideTicker) {
    tideTicker = setInterval(() => {
      if (document.visibilityState === 'hidden') return;
      renderTabs();
      updateFuses();
    }, TIDE_TICK_MS);
  }
}

let tideTicker = 0;
const TIDE_TICK_MS = 20000;


// --- the user's order of the agent list (sidebar-order.js, sidebar-layout.js, box/docs/sidebar-order.md) ------------------------------

// The cards of a group as shown, and the groups on screen, read from the list (the order the user sees)
// (the sidebar's cards and groups, or the rows and groups of the phone's sessions sheet)
const cardKeysIn = (wrap) => [...wrap.children].filter((x) => x.dataset.cardKey).map((x) => x.dataset.cardKey);
const groupKeysShown = (groupEl = null) => {
  const scope = (groupEl && groupEl.parentElement) || dom.sidebarAgentsEl;
  return [...scope.children].filter((x) => x.dataset.group).map((x) => x.dataset.group);
};

function moveCardEl(card, how) {
  const wrap = card.parentElement;
  const t = state.terminals.find((x) => x.address === card.dataset.rowFor);
  if (!t || !wrap || !wrap.dataset.group) return false; // (by state, the order is the state's)
  return moveCard(t, how, cardKeysIn(wrap), wrap.dataset.group);
}

function moveGroupEl(groupEl, how) {
  if (!groupEl || !groupEl.dataset.group) return false;
  return moveGroup(groupEl.dataset.group, how, groupKeysShown(groupEl));
}

// Alt+↑/↓ moves the card in focus, or the project on its tile or its collapsed line (with Shift: to the top / the bottom), → opens a collapsed one,
// Alt+[ and Alt+] collapse / expand every group, Ctrl+Z undoes the last move or fold
function onAgentListKeydown(e) {
  const tgt = e.target && e.target.closest ? e.target : null;
  if (!tgt || tgt.closest('input')) return;
  const card = tgt.closest('.agent-card[data-card-key]');
  const fold = tgt.closest('.repo-group-fold');
  const up = e.key === 'ArrowUp';
  if (e.altKey && !e.ctrlKey && !e.metaKey && (up || e.key === 'ArrowDown')) {
    const how = e.shiftKey ? (up ? 'top' : 'bottom') : (up ? -1 : 1);
    if (card && card === tgt) { e.preventDefault(); moveCardEl(card, how); }
    else if (fold || tgt.closest('.proj-tile')) { e.preventDefault(); moveGroupEl(tgt.closest('.repo-group'), how); }
    return;
  }
  if (fold && !e.altKey && !e.ctrlKey && !e.metaKey && (e.key === 'ArrowLeft' || e.key === 'ArrowRight')) {
    e.preventDefault();
    collapseGroup(fold.dataset.groupFold, e.key === 'ArrowLeft');
    return;
  }
  if (e.altKey && !e.ctrlKey && !e.metaKey && (e.code === 'BracketLeft' || e.code === 'BracketRight')) {
    e.preventDefault();
    setCollapsedMany(Object.fromEntries(groupKeysShown().map((g) => [g, e.code === 'BracketLeft'])));
    return;
  }
  if ((e.ctrlKey || e.metaKey) && !e.altKey && !e.shiftKey && (e.key === 'z' || e.key === 'Z')) {
    if (undoLast()) e.preventDefault();
  }
}

// The signs of the menus' items
const MI = (d) => `<svg viewBox="0 0 16 16" width="13" height="13" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
const MI_UP = MI('<path d="M8 13V3.2M4 7.2l4-4 4 4"/>');
const MI_DOWN = MI('<path d="M8 3v9.8M4 8.8l4 4 4-4"/>');
const MI_TOP = MI('<path d="M3.5 2.8h9M8 13.4V6M4.6 9.4 8 6l3.4 3.4"/>');
const MI_AWAKE = MI('<circle cx="8" cy="8" r="2.8"/><path d="M8 1.6v1.2M8 13.2v1.2M1.6 8h1.2M13.2 8h1.2M3.5 3.5l.8.8M11.7 11.7l.8.8M12.5 3.5l-.8.8M4.3 11.7l-.8.8"/>');
const MI_REST = MI('<path d="M13.2 9.6A5.6 5.6 0 0 1 6.4 2.8a5.6 5.6 0 1 0 6.8 6.8Z"/>');
const MI_FOLD = MI('<path d="M8 1.8v4M5.8 3.9 8 6.1l2.2-2.2M8 14.2v-4M5.8 12.1 8 9.9l2.2 2.2M2.6 8h10.8"/>');
const MI_OPEN = MI('<path d="M8 6V1.8M5.8 4 8 1.8 10.2 4M8 10v4.2M5.8 12 8 14.2l2.2-2.2M2.6 8h10.8"/>');
const MI_PARK = MI('<path d="M3.2 8.6l3.1 3.1 6.5-7.2"/>');
const MI_LOOK = MI('<path d="M8 1.8a6.2 6.2 0 1 0 0 12.4c1.2 0 1.5-.8 1.2-1.6-.4-1.1.2-2 1.4-2h1.7c1.2 0 1.9-.9 1.9-2A6.5 6.5 0 0 0 8 1.8Z"/><path d="M5 8.2h.01M6.6 5.2h.01M10 5.2h.01"/>');

// The order items of a sidebar card's ⋯ menu (ui-chrome.js openCardMenu): move it, fold or open it
function cardMenuExtras(term, cardEl) {
  if (!cardEl || !cardEl.dataset.cardKey || !state.layout || !cardEl.parentElement) return [];
  const keys = cardEl.parentElement.dataset.group ? cardKeysIn(cardEl.parentElement) : [];
  const i = keys.indexOf(cardEl.dataset.cardKey);
  const items = [];
  if (i > 0) {
    items.push({ label: tr('tabs.menu_move_up'), ico: MI_UP, kbd: 'Alt+↑', onClick: () => moveCardEl(cardEl, -1) });
    items.push({ label: tr('tabs.menu_move_top'), ico: MI_TOP, kbd: 'Alt+Shift+↑', onClick: () => moveCardEl(cardEl, 'top') });
  }
  if (i >= 0 && i < keys.length - 1) items.push({ label: tr('tabs.menu_move_down'), ico: MI_DOWN, kbd: 'Alt+↓', onClick: () => moveCardEl(cardEl, 1) });
  // a quiet card can be kept awake (out of the tide until it works again)
  const ov = foldOverride(term);
  if (ov === false || (ov === null && isQuiet(axisOf(term)))) {
    items.push({
      label: ov === false ? tr('tabs.menu_back_to_tide') : tr('tabs.menu_keep_awake'),
      ico: ov === false ? MI_REST : MI_AWAKE,
      onClick: () => setAwake(term, ov !== false, cardEl.dataset.cardName || ''),
    });
  }
  return items;
}

// unfoldCard(t, cardEl): a one-line card opens: the user's fold is undone, a doze of the tide wakes (it dozes again after the minutes)
// collapseGroup(key, on): collapse or open a project from the keyboard or its menu; the focus goes to its line, or to its first agent
function collapseGroup(key, on) {
  if (isCollapsed(key) === on) return;
  keepFocusOnGroup(key);
  setCollapsed(key, on);
}

// projectNews(grp) -> what the git of a project says, the most pressing first: [{ words, tone, title }]: what runs or failed, else what
// is not pushed and not committed
function projectNews(grp) {
  const rs = grp.isGit && grp.root ? state.repoStatuses[grp.root] : null;
  if (!rs) return [];
  const branch = rs.branch || 'main';
  const pj = shownPushJob(rs);
  const check = shownCheckJob(rs);
  if (pj && pj.state === 'pushing') return [{ words: tr('tabs.head_pushing'), tone: 'running', push: true, title: tr('tabs.pushing_title', { branch, upstream: pj.upstream || rs.upstream || 'origin' }) }];
  if (pj && pj.state === 'push_failed') return [{ words: tr('tabs.head_push_refused'), tone: 'failed', push: true, title: tr('tabs.push_refused_title', { branch }) }];
  if (check && check.state === 'running') return [{ words: tr('tabs.head_checking'), tone: 'running', title: tr('tabs.check_running_title', { cmd: check.cmd || tr('tabs.checks'), branch }) }];
  if (check && check.state === 'failed') return [{ words: tr('tabs.head_check_failed'), tone: 'failed', title: tr('tabs.check_failed_title', { branch }) }];
  const out = [];
  if (rs.ahead_origin > 0) out.push({ words: tr('tabs.head_ahead', { n: rs.ahead_origin }), tone: 'ahead', push: true, n: rs.ahead_origin, title: tr('tabs.ahead_title', { branch, n: rs.ahead_origin, upstream: rs.upstream || 'origin' }) });
  if (rs.dirty) out.push({ words: tr('tabs.head_dirty', { n: rs.uncommitted_count || 1 }), tone: 'dirty', n: rs.uncommitted_count || 0, title: tr('tabs.dirty_title', { branch }) });
  return out;
}

// waitingWork(cs) -> whether the work of a worktree waits for the user, for the signs of git: a conflict always, commits to merge and
// files to commit only while its agent does not work (they change by the second then)
function waitingWork(cs) {
  const key = cs.work && cs.work.key;
  return key === 'conflict' || ((key === 'unmerged' || key === 'dirty') && cs.agent !== 'working' && cs.agent !== 'starting');
}

// changedWork(cs) -> whether a worktree has something of its own: its line always says it then, at work too
const changedWork = (cs) => Boolean(cs.work) && ['unmerged', 'dirty', 'conflict'].includes(cs.work.key);

// gitPlaces(groups, parked) -> what the panel of git lists (git-panel.js): the projects of the list, then the ones with worktrees that wait and no agent open
function gitPlaces(groups, parked) {
  const mine = new Set(groups.flatMap((g) => g.pendingWorktrees));
  const others = new Map();
  for (const w of parked) {
    if (mine.has(w)) continue;
    const key = `repo:${w.repo_root || w.repo_name}`;
    if (!others.has(key)) {
      others.set(key, { key, name: w.repo_name || shortDisplayPath(w.repo_root || w.path), isGit: true, root: w.repo_root || '', cwd: w.repo_root || '', accent: accentOf(key, REPO_GROUP_ACCENTS, state.layout),
        letters: projectLetters(w.repo_name || ''), terms: [], activeWorktrees: [], pendingWorktrees: [] });
    }
    others.get(key).pendingWorktrees.push(w);
  }
  return placesOf([...groups, ...others.values()], {
    news: projectNews,
    work: (t) => { const cs = cardStatus(t); return cs.work && { key: cs.work.key, n: cs.work.n, title: cs.workTitle, waits: waitingWork(cs) }; },
    busy: (g) => g.terms.some((t) => !g.activeWorktrees.includes(t) && ['working', 'starting'].includes(axisOf(t))),
  });
}

function fillTile(el, grp) {
  el.style.setProperty('--pc', grp.accent);
  const icon = PROJECT_ICONS[projectIcon(grp.key)];
  const mark = document.createElement('span');
  mark.className = 'proj-mark';
  if (icon) mark.innerHTML = icon;
  else mark.textContent = grp.letters;
  el.textContent = '';
  el.appendChild(mark);
}

// The tile of a project as a drawing, for the panel of git and the window of the project (which a tab may open, with no project drawn)
function tileFace(grp) {
  const tile = document.createElement('span');
  tile.className = 'proj-tile';
  fillTile(tile, { ...grp, accent: grp.accent || accentOf(grp.key, REPO_GROUP_ACCENTS, state.layout), letters: grp.letters || projectLetters(grp.name) });
  return tile;
}
actions.projectTile = tileFace;
initGitPanel({ tile: tileFace, phase, opening: () => setAttnOpen(false) });

// What a tile shows in place of its letters under the pointer: it opens a menu
const MENU_SIGN = '<svg viewBox="0 0 14 14" width="14" height="14" fill="currentColor" aria-hidden="true"><circle cx="2.8" cy="7" r="1.35"/><circle cx="7" cy="7" r="1.35"/><circle cx="11.2" cy="7" r="1.35"/></svg>';

// The tile of a project, on its line and, by state, after the name of each of its agents: its color and its two letters (or the
// drawing the user gave it). A press opens the project's menu, a drag moves the project; the rest of the row is the agent's
function projectTile(grp, tileFor) {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = 'proj-tile';
  b.dataset.tileFor = tileFor;
  b.dataset.place = 'card';
  b.dataset.menuAnchor = '1';
  fillTile(b, grp);
  const dots = document.createElement('span');
  dots.className = 'proj-dots';
  dots.innerHTML = MENU_SIGN;
  b.appendChild(dots);
  b.title = grp.name;
  b.setAttribute('aria-label', tr('tabs.project_menu', { repo: b.title }));
  b.setAttribute('aria-haspopup', 'menu');
  b.addEventListener('click', (e) => {
    e.stopPropagation();
    if (b.dataset.menuOpen === '1') closeCardMenu();
    else openProjectMenu(grp, b, b);
  });
  return b;
}

function newAgentIn(grp) {
  if (drawerOpen()) actions.setMobileSessions(false);
  openNewAgentPopover(false, grp.cwd);
}

// A project's menu (a press on its tile, a right click on its line): a new agent in it, its git and worktrees, its context, then
// what it does to the list
function openProjectMenu(grp, anchor, owner = null) {
  const g = grp.key;
  const groupEl = [...dom.sidebarAgentsEl.children].find((x) => x.dataset.group === g) || null;
  const shown = groupEl ? groupKeysShown(groupEl) : [];
  const i = shown.indexOf(g);
  const collapsed = isCollapsed(g);
  const asleep = sleepersOf(groupTerms(g));
  const items = [{
    label: tr('tabs.project_new_agent'), ico: MI('<path d="M8 3.2v9.6M3.2 8h9.6"/>'),
    onClick: () => newAgentIn(grp),
  }];
  if (grp.isGit) {
    const news = projectNews(grp);
    const trees = grp.activeWorktrees.length + grp.pendingWorktrees.length;
    const waiting = grp.activeWorktrees.filter((t) => waitingWork(cardStatus(t))).length + grp.pendingWorktrees.length;
    const pending = waiting ? tr('tabs.head_waiting', { n: waiting }) : '';
    const first = news[0];
    const says = !first ? pending || (trees ? tr('tabs.head_worktrees', { n: trees }) : '')
      : first.tone === 'ahead' && pending ? `↑${first.n} · ${pending}` : first.words;
    items.push({
      label: tr('tabs.group_menu_git'),
      ico: MI('<circle cx="4.5" cy="3.6" r="1.6"/><circle cx="4.5" cy="12.4" r="1.6"/><circle cx="11.6" cy="5" r="1.6"/><path d="M4.5 5.2v5.6M11.6 6.6c0 2.6-7.1 1.6-7.1 4.2"/>'),
      kbd: says,
      title: [...news.map((x) => x.title), trees ? tr('tabs.worktrees_in', { n: trees, repo: grp.name }) : '', waiting ? tr('tabs.waiting_title', { n: waiting }) : ''].filter(Boolean).join('\n'),
      onClick: () => openRepoWorktreesPopover(grp),
    });
  }
  const ctxRepo = typeof actions.ctxRepoForGroup === 'function' ? actions.ctxRepoForGroup(grp) : null;
  const pill = ctxRepo && typeof actions.makeRepoCtxPill === 'function' ? actions.makeRepoCtxPill(ctxRepo) : null;
  if (pill) items.push({ label: tr('tabs.group_menu_context'), ico: ICO_BOOK_SVG, kbd: pill.textContent, title: pill.title, onClick: () => pill.click() });
  items.push({ sep: true });
  if (asleep.length) items.push({ label: tr('tabs.group_menu_wake'), ico: MI_AWAKE, kbd: String(asleep.length), onClick: () => wakeGroup(g, grp.name) });
  if (groupEl) {
    items.push({ label: tr(collapsed ? 'tabs.group_menu_expand' : 'tabs.group_menu_collapse'), ico: collapsed ? MI_OPEN : MI_FOLD, kbd: collapsed ? '→' : '←', onClick: () => collapseGroup(g, !collapsed) });
    if (shown.length > 1) items.push({ label: tr('tabs.group_menu_collapse_others'), ico: MI_FOLD, onClick: () => setCollapsedMany(Object.fromEntries(shown.map((k) => [k, k !== g]))) });
    if (shown.some((k) => isCollapsed(k))) items.push({ label: tr('tabs.group_menu_expand_all'), ico: MI_OPEN, kbd: 'Alt+]', onClick: () => setCollapsedMany(Object.fromEntries(shown.map((k) => [k, false]))) });
  }
  items.push({ label: tr('tabs.project_look'), ico: MI_LOOK, onClick: () => openProjectLook(grp) });
  if (i >= 0 && shown.length > 1) {
    items.push({ sep: true });
    if (i > 0) {
      items.push({ label: tr('tabs.menu_move_up'), ico: MI_UP, kbd: 'Alt+↑', onClick: () => moveGroupEl(groupEl, -1) });
      items.push({ label: tr('tabs.menu_move_top'), ico: MI_TOP, kbd: 'Alt+Shift+↑', onClick: () => moveGroupEl(groupEl, 'top') });
    }
    if (i < shown.length - 1) items.push({ label: tr('tabs.menu_move_down'), ico: MI_DOWN, kbd: 'Alt+↓', onClick: () => moveGroupEl(groupEl, 1) });
  }
  openItemsMenu(items, anchor, owner, { label: grp.name, under: Boolean(owner) });
}

// The color and the drawing of a project's tile: a press on one shows it at once, on every page
function openProjectLook(grp) {
  const tile = document.createElement('span');
  tile.className = 'proj-tile';
  const row = (label, cls) => {
    const box = winCard();
    box.classList.add('proj-look-row', cls);
    box.setAttribute('role', 'group');
    box.setAttribute('aria-label', label);
    return box;
  };
  const colors = row(tr('tabs.project_color'), 'is-colors');
  const icons = row(tr('tabs.project_icon'), 'is-icons');
  const wrap = makeWindow({
    icon: tile, title: grp.name, sub: tr('tabs.project_look_sub'), cls: 'proj-look',
    body: [winGroup(tr('tabs.project_color'), colors), winGroup(tr('tabs.project_icon'), icons)],
  });
  const pick = (host, on, label, run) => {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = 'proj-look-pick';
    b.title = label;
    b.setAttribute('aria-label', label);
    b.addEventListener('click', () => { run(); sync(); });
    host.appendChild(b);
    marks.push(() => b.setAttribute('aria-pressed', on() ? 'true' : 'false'));
    return b;
  };
  const marks = [];
  const sync = () => {
    grp.accent = accentOf(grp.key, REPO_GROUP_ACCENTS, state.layout);
    wrap.style.setProperty('--pc', grp.accent);
    fillTile(tile, grp);
    for (const m of marks) m();
  };
  REPO_GROUP_ACCENTS.forEach((c, i) => {
    pick(colors, () => grp.accent === c, tr('tabs.project_color_n', { n: i + 1 }), () => setProjectLook(grp.key, { accent: i })).style.setProperty('--pc', c);
  });
  pick(icons, () => !projectIcon(grp.key), tr('tabs.project_letter'), () => setProjectLook(grp.key, { icon: null })).textContent = grp.letters;
  for (const n of PROJECT_ICON_NAMES) {
    pick(icons, () => projectIcon(grp.key) === n, tr(`tabs.project_icon_${n}`), () => setProjectLook(grp.key, { icon: n })).innerHTML = PROJECT_ICONS[n];
  }
  sync();
  openPopover(wrap, null, { label: tr('tabs.project_look') });
}

// The menu beside the search: what the list is grouped by and what it shows (the density), and waking who sleeps
function openListMenu(btn) {
  if (btn.dataset.menuOpen === '1') { closeCardMenu(); return; }
  const by = groupBy();
  const cur = density();
  const n = sleepersOf(state.terminals.filter((t) => tabAgentKind(t))).length;
  openItemsMenu([
    { head: tr('tabs.view_group') },
    ...GROUPINGS.map((k) => ({ label: tr(`tabs.view_by_${k}`), checked: by === k, data: { groupBy: k }, onClick: () => { if (by !== k) setPrefs({ group_by: k }); } })),
    { head: tr('tabs.view_show') },
    ...['all', 'tide', 'focus'].map((d) => ({
      label: tr(`tabs.tide_${d}`), checked: cur === d, data: { density: d }, title: tr(`tabs.tide_${d}_title`, { n: foldAfterMin() || 15 }),
      onClick: () => { if (cur !== d) setPrefs({ density: d }); },
    })),
    ...(n ? [{ sep: true }, { label: tr('tabs.view_wake_all'), ico: MI_AWAKE, kbd: 'Alt+W', onClick: () => wakeAll() }] : []),
  ], btn, btn, { under: true });
}

// The sections of the list by state. An agent whose state changes while the pointer is on the list stays where it is until it leaves, as the
// tide does; a section the user closed stays so in this browser (with the density Focus, the quiet one starts closed)
const SECTIONS_KEY = 'swarmbox-list-sections';
let sectionsClosed = null;
let sectionBefore = new Map();
let sinceBefore = new Map(); // address -> since when it is in its state, as the list was drawn
function sectionClosed(k) {
  if (!sectionsClosed) { try { sectionsClosed = JSON.parse(localStorage.getItem(SECTIONS_KEY) || '{}') || {}; } catch (_) { sectionsClosed = {}; } }
  return typeof sectionsClosed[k] === 'boolean' ? sectionsClosed[k] : (k === 'quiet' && density() === 'focus');
}
function closeSection(k, on) {
  if (sectionClosed(k) === on) return;
  sectionsClosed[k] = on;
  try { localStorage.setItem(SECTIONS_KEY, JSON.stringify(sectionsClosed)); } catch (_) {}
  renderTabs(true);
}
const sectionNow = (t) => (tideHeld() && sectionBefore.get(t.address)) || sectionOf(axisOf(t), unseenDone.has(t.address), tabBackground(t));
const sinceNow = (t) => (tideHeld() && sinceBefore.get(t.address)) || Number(t.status_ms) || Number(t.created_ms) || 0;
// those that work, the one that began last first: who comes back from waiting for the user is on top. Then those with only a command running
const workingNow = (terms) => {
  const list = newestFirst(terms.filter((t) => sectionNow(t) === 'working'), sinceNow);
  return [...list.filter((t) => !tabBackground(t)), ...list.filter(tabBackground)];
};

// groupTerms(g) -> the agent tabs of a repository group
function groupTerms(g) {
  return state.terminals.filter((t) => tabAgentKind(t) && terminalRepoGroupInfo(t).key === g);
}

// --- the tide (sidebar-order.js tideOf, box/docs/sidebar-order.md) -------------------------------------------------------------------

function tideInput(t, now) {
  const w = wokeMs(t);
  return {
    axis: axisOf(t),
    unseen: unseenDone.has(t.address),
    background: tabBackground(t),
    active: t.address === state.activeId,
    override: foldOverride(t),
    density: density(),
    afterMin: foldAfterMin(),
    sinceMs: Math.max(Number(t.status_ms) || 0, Number(t.created_ms) || 0, lastSeenMs(t), w),
    wokeMs: w,
    now,
  };
}
// tideLevel(t) -> 'card' | 'doze' | 'dock', at the time the list is drawn at (it stands still under the pointer)
const tideLevel = (t, now = tideNow()) => tideOf(tideInput(t, now));

// sleepersOf(terms) -> the ones the tide took (dozing or in the dock; a card the user folded is theirs, not the tide's)
function sleepersOf(terms) {
  const now = tideNow();
  return terms.filter((t) => foldOverride(t) !== true && tideLevel(t, now) !== 'card');
}

// wakeGroup(g, name): a repository's sleepers become cards again (they doze again after the minutes); wakeAll(): every repository's
function wakeGroup(g, name) {
  const list = sleepersOf(groupTerms(g));
  if (list.length) wake(list, tr('tabs.layout_woke', { n: list.length, repo: name }));
  keepFocusOnGroup(g);
}
export function wakeAll() {
  const list = sleepersOf(state.terminals.filter((t) => tabAgentKind(t)));
  if (!list.length) { showTermToast(tr('tabs.tide_none_asleep')); return; }
  wake(list, tr('tabs.layout_woke_all', { n: list.length }));
}

// The lit part of a waning moon, `lit` from 1 (full) to 0 (new): its left edge, then back along the edge of the shade, half an ellipse that bulges
// to the right over half a moon and to the left under it
function moonPath(lit) {
  return `M6 1A5 5 0 0 0 6 11A${(Math.abs(2 * lit - 1) * 5).toFixed(2)} 5 0 0 ${lit > 0.5 ? 0 : 1} 6 1Z`;
}
// The tide of a quiet card: a small moon beside its time that wanes on the way to its doze. `left`: 1 .. 0
function fuseEl(t, left) {
  const e = document.createElement('span');
  e.className = 'tide-moon';
  e.dataset.fuseFor = t.address;
  e.setAttribute('aria-hidden', 'true');
  e.innerHTML = '<svg viewBox="0 0 12 12"><circle cx="6" cy="6" r="5"/><path/></svg>';
  setFuse(e, left);
  return e;
}
function setFuse(e, left) {
  e.dataset.left = String(Math.round(left * 100));
  if (left <= 0.5) e.dataset.near = '1'; else delete e.dataset.near; // the sidebar shows the second half only
  e.querySelector('path').setAttribute('d', moonPath(Math.min(1, left * 2))); // full as it shows, new as the agent falls asleep
}

// updateFuses(): the fuse of each quiet card (how much of its way to a doze is left), on the clock
function updateFuses() {
  const now = tideNow();
  for (const root of [dom.sidebarAgentsEl, dom.sessionsSheetBodyEl]) {
    if (!root) continue;
    for (const el of root.querySelectorAll('.tide-moon')) {
      const t = state.terminals.find((x) => x.address === el.dataset.fuseFor);
      const left = t ? fuseOf(tideInput(t, now)) : null;
      if (left === null) el.hidden = true;
      else setFuse(el, left);
    }
  }
}

// markAllRead(): the answers not read yet leave the Inbox (one step to undo)
function markAllRead() {
  const was = unseenDone.markSeen(lastAttention.filter((e) => e.kind === 'ready').map((e) => e.address));
  if (!was.length) return;
  pushUndo(() => unseenDone.unmark(was), tr('tabs.attn_marked_read', { n: was.length }));
  keepFocusInList();
}

// keepFocusInList(): after a control of the list goes with the redraw, the focus stays in the list (Ctrl+Z still reaches it): on the
// Inbox's first row (its list open) or its button, else the button of the list's menu
function keepFocusInList() {
  if (!dom.sidebarAgentsEl) return;
  const now = document.activeElement;
  if (now && now !== document.body && now.isConnected) return;
  const inbox = drawerOpen() ? dom.sessionsInboxEl : dom.sidebarInboxEl;
  const to = (inbox && (inbox.querySelector('.attn-row') || inbox.querySelector('[data-attn-toggle]')))
    || dom.btnListView;
  if (to) to.focus({ preventScroll: true });
}

// keepFocusOnGroup(g): the focus stays in the list, on the group's collapsed line or its first agent, when the control that had it goes with the next redraw
// (so Ctrl+Z, the arrows and Alt+↑/↓ still reach the list); renderTabs takes it up (focusAfterRender)
let focusAfterRender = '';
function keepFocusOnGroup(g) {
  if (!dom.sidebarAgentsEl) return;
  const had = document.activeElement;
  if (had && had !== document.body && !dom.sidebarAgentsEl.contains(had) && !(had.closest && had.closest('.card-ctx-menu'))) return;
  focusAfterRender = g;
  setTimeout(placeGroupFocus, 0);
}
function placeGroupFocus() {
  const g = focusAfterRender;
  if (!g || !dom.sidebarAgentsEl) return;
  const now = document.activeElement;
  if (now && now !== document.body && now.isConnected && !now.closest('.card-ctx-menu, .repo-group, .repo-dock')) { focusAfterRender = ''; return; }
  const group = [...dom.sidebarAgentsEl.children].find((x) => x.dataset.group === g);
  const btn = group && (group.querySelector('.repo-group-fold') || group.querySelector('.agent-card'));
  if (btn && (!now || now === document.body || !now.isConnected)) { btn.focus({ preventScroll: true }); focusAfterRender = ''; }
}

// What waits on the user, in the order of the list (attentionOf), as the last full render saw it
let lastAttention = [];

// revealTab(address): the card of a tab being opened is shown: its group opens if it was collapsed, the card opens if the user
// folded it (Alt+1..9, Alt+J, the Inbox)
export function revealTab(address) {
  const t = state.terminals.find((x) => x.address === address);
  if (!t || !tabAgentKind(t)) return;
  const g = terminalRepoGroupInfo(t).key;
  if (groupBy() === 'state') closeSection(sectionNow(t), false);
  else if (isCollapsed(g)) setCollapsed(g, false);
  unfold(t);
}

// goToTab(address): open a tab from the Inbox, the dock or Alt+J, its card shown (revealTab)
function goToTab(address) {
  const t = state.terminals.find((x) => x.address === address);
  if (!t) return;
  if (attnOpen) setAttnOpen(false);
  revealTab(address);
  if (typeof actions.exitSysopFocus === 'function') actions.exitSysopFocus();
  if (state.activeId !== address && typeof actions.connectPty === 'function') actions.connectPty(address);
  if (typeof actions.setMobileSessions === 'function' && dom.appEl && dom.appEl.dataset.mobileSessions === '1') {
    actions.setMobileSessions(false);
  }
  if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop({ user: true });
  requestAnimationFrame(() => {
    const card = dom.sidebarAgentsEl && dom.sidebarAgentsEl.querySelector(`.agent-card[data-row-for="${CSS.escape(address)}"]`);
    if (card) scrollWithin(dom.sidebarAgentsEl, card);
  });
}

// Alt+J: the next agent that needs the user or has an answer not read yet, going round
export function goToNextAttention() {
  const addr = nextAttention(lastAttention, state.activeId);
  if (addr) goToTab(addr);
  else showTermToast(tr('tabs.attn_none'));
}

// The Inbox (box/docs/sidebar-order.md): what waits on the user. In the sidebar it is a button of its foot with a count, always there, so
// nothing that waits ever moves a card (inboxEl); the phone's drawer has the same in its own foot. A press opens the list
// over the cards: a row per agent, two lines like a card (its face, its name and repository, a tag (asks / new) and how long ago, on hover
// what a click does; then the question or the first line of the answer). A row opens its tab: the list closes and the card shows. Esc, a
// press outside it or the button again closes it.
const INBOX_SVG = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3 13h5l1.5 3h5L16 13h5"/><path d="M3 13 5.6 5h12.8L21 13v5a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/></svg>';
const READ_ALL_SVG = '<svg viewBox="0 0 14 12" width="13" height="12" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M1.5 6.5 4 9l5-6M6.5 8.6 7 9l5.5-6"/></svg>';

// ago(ms) -> how long ago, short ("now", "4m", "2h", "3d")
function ago(ms) {
  const m = Math.floor((Date.now() - (Number(ms) || Date.now())) / 60000);
  if (m < 1) return tr('tabs.ago_now');
  if (m < 60) return `${m}m`;
  if (m < 60 * 24) return `${Math.floor(m / 60)}h`;
  return `${Math.floor(m / 1440)}d`;
}

// fmtElapsed(sinceMs) -> live short elapsed time for working/starting agents ("4s", "42s", "3m", "2h")
function fmtElapsed(sinceMs, now = Date.now()) {
  if (!sinceMs) return '';
  const s = Math.max(0, Math.floor((now - Number(sinceMs)) / 1000));
  if (s < 60) return `${s}s`;
  const m = Math.floor(s / 60);
  if (m < 60) return `${m}m`;
  const h = Math.floor(m / 60);
  if (h < 24) return `${h}h`;
  return `${Math.floor(h / 24)}d`;
}

// Live 1s ticker for .agent-elapsed[data-since] (the clock of one at work, without full re-render)
let elapsedTicker = 0;
function tickElapsed(el, sinceMs) {
  if (!sinceMs) return;
  el.dataset.since = String(sinceMs);
  el.textContent = fmtElapsed(sinceMs);
  if (elapsedTicker || typeof document === 'undefined') return;
  elapsedTicker = setInterval(() => {
    if (document.hidden) return;
    const els = document.querySelectorAll('.agent-elapsed[data-since]');
    const now = Date.now();
    for (const e of els) e.textContent = fmtElapsed(Number(e.dataset.since), now);
    if (!els.length) { clearInterval(elapsedTicker); elapsedTicker = 0; }
  }, 1000);
}

// The state at the end of a line: only what asks for a look. At work, how long and a light that
// goes round a ring; a word when it needs the user or failed; a green dot for an answer
// not read yet; a prompt in a slow gray ring for a turn that is over with something still running. A quiet agent has nothing: how long ago is in the words on hover
function axisSignalEl(t, cs, { isUnseen = false, said = false } = {}) {
  if (cs.agent === 'stuck') return null; // rendered as clickable .stuck-badge button
  const wrap = document.createElement('span');
  wrap.className = 'agent-axis-a is-hide-hover';
  wrap.setAttribute('aria-hidden', 'true');

  if (cs.agent === 'working') {
    const pct = t.status && typeof t.status.progress === 'number' ? t.status.progress : null;
    const timeEl = document.createElement('span');
    if (pct !== null) {
      timeEl.className = 'agent-elapsed-pct';
      timeEl.textContent = `${pct}%`;
    } else {
      timeEl.className = 'agent-elapsed';
      tickElapsed(timeEl, t.status_ms || t.created_ms || Date.now());
    }
    const ring = document.createElement('span');
    ring.className = 'agent-axis-run';
    wrap.append(timeEl, phase(ring, RING_MS)); // last, so the rings are one column, the one of the green dot
    return wrap;
  }

  const word = { blocked: ['is-warn', 'tabs.attn_needs'], error: ['is-err', 'chrome.st_error'] }[cs.agent];
  if (word && said) return wrap; // its second line says it (saysEl)
  if (word) {
    const lbl = document.createElement('span');
    lbl.className = `agent-axis-label ${word[0]}`;
    lbl.textContent = tr(word[1]);
    wrap.append(lbl);
  } else if (isUnseen) {
    const dot = document.createElement('span');
    dot.className = 'agent-axis-new';
    wrap.append(dot);
  } else if (tabBackground(t)) {
    const n = tabBackground(t);
    const shell = document.createElement('span');
    shell.className = 'agent-axis-shell';
    shell.innerHTML = '<svg viewBox="0 0 16 16" aria-hidden="true"><path d="M2.4 4l4 4-4 4M8.6 12.2h5"/></svg>';
    const ring = document.createElement('span');
    ring.className = 'agent-axis-run';
    shell.append(phase(ring, SHELL_RING_MS));
    if (n > 1) {
      const many = document.createElement('span');
      many.className = 'agent-axis-many';
      many.textContent = String(n);
      wrap.append(many);
    }
    wrap.append(shell);
  }
  return wrap;
}

// By state, the second line of an agent that waits for the user: what it asks, why it failed, since when it is stuck (its badge, whose press
// explains it) or the first line of its new answer. One whose state changed under the pointer keeps the line, so nothing moves there
function saysEl(t, cs, { isUnseen = false, stuck = null } = {}) {
  const el = document.createElement('div');
  el.className = 'agent-card-says';
  if (stuck) {
    stuck.textContent = cs.stepText;
    el.append(stuck);
    return { el, tell() {} };
  }
  const word = { blocked: 'tabs.attn_needs', error: 'chrome.st_error' }[cs.agent];
  if (word) el.dataset.tone = cs.agent;
  const tell = (nt) => {
    const reply = state.replies && state.replies[t.address];
    const words = word ? tabLive(nt) || tr(word) : (reply && firstLine(reply.text)) || (isUnseen ? tr('tabs.attn_ready') : '');
    el.textContent = words || '\u00a0';
    el.title = words;
  };
  tell(t);
  return { el, tell };
}

// workAtRest(cs, section) -> whether the line of an agent says what changed in its worktree with no pointer on it; by state (`section`), only a
// quiet one does, and a conflict always
const workAtRest = (cs, section) => changedWork(cs) && (!section || section === 'quiet' || cs.work.key === 'conflict');

// Whether the Inbox's list is open, and what it lists (the last full render's): a redraw draws it again as it was
let attnOpen = false;
let attnHost = null; // the foot it is open in: the sidebar's or the drawer's
let attnItems = [];
let attnMeta = new Map();

function attnRowEl(it, info, next, idPrefix) {
  const meta = info.get(it.address) || {};
  const t = meta.t;
  const needs = it.kind === 'needs';
  const why = tr(needs ? 'tabs.attn_needs' : 'tabs.attn_ready');
  const row = document.createElement('button');
  row.type = 'button';
  row.className = 'attn-row';
  row.dataset.kind = it.kind;
  row.dataset.attnFor = it.address;
  row.dataset.place = `${idPrefix}attn`;
  if (it.address === next) row.dataset.next = '1';
  row.setAttribute('aria-label', tr('tabs.attn_row', { name: meta.name || it.address, why, repo: meta.repo || '' }));
  const face = makeMiniPixelIcon(meta.kind || 'agent');
  face.classList.add('attn-face');
  face.setAttribute('aria-hidden', 'true');
  if (meta.kind) applyAgentColor(face, meta.kind);
  const inf = document.createElement('span');
  inf.className = 'attn-info';
  const l1 = document.createElement('span');
  l1.className = 'attn-l1';
  const nm = document.createElement('span');
  nm.className = 'attn-name';
  nm.textContent = meta.name || it.address;
  l1.appendChild(nm);
  // its repository, unless the name says it already (an agent named after its folder)
  if (meta.repo && meta.repo !== meta.name) {
    const rp = document.createElement('span');
    rp.className = 'attn-repo';
    if (meta.accent) rp.style.setProperty('--attn-repo', meta.accent);
    rp.textContent = meta.repo;
    l1.appendChild(rp);
  }
  const slot = document.createElement('span');
  slot.className = 'attn-slot';
  slot.setAttribute('aria-hidden', 'true');
  const tag = document.createElement('span');
  tag.className = 'attn-tag';
  const when = document.createElement('span');
  when.className = 'attn-when';
  when.textContent = t ? ago(t.status_ms) : '';
  const w = document.createElement('span');
  w.className = 'attn-why';
  w.textContent = tr(needs ? 'tabs.attn_tag_needs' : 'tabs.attn_tag_ready');
  tag.append(when, w);
  const go = document.createElement('span');
  go.className = 'attn-go';
  go.textContent = tr(needs ? 'tabs.attn_go_needs' : 'tabs.attn_go_ready');
  slot.append(tag, go);
  l1.appendChild(slot);
  const l2 = document.createElement('span');
  l2.className = 'attn-l2';
  const reply = !needs && state.replies && state.replies[it.address];
  const said = reply && reply.text ? firstLine(reply.text) : (t ? tabSubtitle(t) : '');
  l2.textContent = said || why;
  inf.append(l1, l2);
  row.append(face, inf);
  if (needs) phase(row, 1400);
  // the list closes before the tab opens: the card it names is what the user sees next
  row.addEventListener('click', () => { setAttnOpen(false); goToTab(it.address); });
  return row;
}

// attnPopEl(): the list of what waits, over the cards
function attnPopEl(idPrefix = '') {
  const pop = document.createElement('div');
  pop.className = 'attn-pop';
  pop.id = `${idPrefix}attn-pop`;
  pop.setAttribute('role', 'group');
  pop.setAttribute('aria-labelledby', `${idPrefix}attn-title`);
  const head = document.createElement('div');
  head.className = 'attn-head';
  const title = document.createElement('span');
  title.id = `${idPrefix}attn-title`;
  title.textContent = tr(attnItems.length ? 'tabs.attn_title' : 'tabs.attn_none');
  head.appendChild(title);
  const news = attnItems.filter((it) => it.kind === 'ready').length;
  if (news) head.appendChild(readAllEl(news));
  pop.appendChild(head);
  const next = nextAttention(attnItems, state.activeId);
  for (const it of attnItems) pop.appendChild(attnRowEl(it, attnMeta, next, idPrefix));
  pop.addEventListener('keydown', (e) => {
    if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp' && e.key !== 'Home' && e.key !== 'End') return;
    const rows = [...pop.querySelectorAll('.attn-row')];
    const i = rows.indexOf(document.activeElement);
    const j = e.key === 'Home' ? 0 : e.key === 'End' ? rows.length - 1 : Math.max(0, Math.min(rows.length - 1, i + (e.key === 'ArrowDown' ? 1 : -1)));
    if (rows[j]) { e.preventDefault(); e.stopPropagation(); rows[j].focus({ preventScroll: true }); }
  });
  return pop;
}

// setAttnOpen(open, { focus, host }): the list opens over the cards in the foot `host`, or closes in the one it is open in, in what is drawn
// now (no redraw); focus: 'row' puts the focus on its first row, 'toggle' back on the button
function setAttnOpen(open, { focus = '', host = attnHost } = {}) {
  if (attnHost && attnHost !== host) setAttnOpen(false);
  attnOpen = Boolean(open && host);
  if (attnOpen && gitPanelOpen()) setGitPanel(false);
  attnHost = attnOpen ? host : null;
  const wrap = host && host.querySelector('.attn-strip');
  if (!wrap) return;
  const toggle = wrap.querySelector('[data-attn-toggle]');
  const had = wrap.querySelector('.attn-pop');
  if (had && !attnOpen) had.remove();
  if (!had && attnOpen) { const pop = attnPopEl(wrap.dataset.idPrefix || ''); pop.classList.add('is-entering'); wrap.appendChild(pop); }
  wrap.classList.toggle('is-open', attnOpen);
  if (toggle) toggle.setAttribute('aria-expanded', attnOpen ? 'true' : 'false');
  const to = focus === 'row' && attnOpen ? wrap.querySelector('.attn-row') : focus === 'toggle' ? toggle : null;
  if (to) to.focus({ preventScroll: true });
}

// readAllEl(news): ✓✓, the new answers marked as read
function readAllEl(news) {
  const ra = document.createElement('button');
  ra.type = 'button';
  ra.className = 'icon-btn icon-btn-sm attn-read-all';
  ra.innerHTML = READ_ALL_SVG;
  ra.title = tr('tabs.attn_read_all', { n: news });
  ra.setAttribute('aria-label', ra.title);
  ra.addEventListener('click', (e) => { e.stopPropagation(); markAllRead(); });
  return ra;
}

// The Inbox of a foot, the sidebar's or the drawer's (`host`): its button, with how many wait (amber when one asks, else green), and its list over the cards
function inboxEl(items, info, host = dom.sidebarInboxEl, idPrefix = '') {
  attnItems = items;
  attnMeta = info;
  const here = attnOpen && attnHost === host;
  const asks = items.filter((it) => it.kind === 'needs').length;
  const said = [];
  if (asks) said.push(tr('tabs.attn_count_needs', { n: asks }));
  if (items.length > asks) said.push(tr('tabs.attn_count_ready', { n: items.length - asks }));
  const wrap = document.createElement('div');
  wrap.className = `attn-strip attn-foot${here ? ' is-open' : ''}`;
  wrap.dataset.idPrefix = idPrefix;
  if (!items.length) wrap.dataset.empty = '1';
  const toggle = document.createElement('button');
  toggle.type = 'button';
  toggle.className = 'dock-btn attn-toggle-foot';
  toggle.dataset.place = `${idPrefix}attn`; // the focus comes back to the foot it was in, never to the one out of sight
  toggle.dataset.attnToggle = '1';
  toggle.setAttribute('aria-expanded', here ? 'true' : 'false');
  toggle.setAttribute('aria-controls', `${idPrefix}attn-pop`);
  toggle.innerHTML = INBOX_SVG;
  toggle.title = `${tr('tabs.attn_title')}: ${said.join(' · ') || tr('tabs.attn_strip_none')} (${formatShortcut('attention')})`;
  toggle.setAttribute('aria-label', `${tr('tabs.attn_title')}: ${said.join(', ') || tr('tabs.attn_strip_none')}`);
  if (items.length) {
    const n = document.createElement('span');
    n.className = 'dock-badge attn-badge';
    n.dataset.kind = asks ? 'needs' : 'ready';
    n.setAttribute('aria-hidden', 'true');
    n.textContent = String(items.length);
    toggle.appendChild(n);
  }
  toggle.addEventListener('click', () => setAttnOpen(attnHost !== host, { focus: attnHost === host || !attnItems.length ? 'toggle' : 'row', host }));
  wrap.appendChild(toggle);
  if (here) wrap.appendChild(attnPopEl(idPrefix));
  wrap.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && attnHost === host) { e.preventDefault(); e.stopPropagation(); setAttnOpen(false, { focus: 'toggle', host }); }
  });
  return wrap;
}

// zzzEl() -> the sleep sign, zZz: three letters that breathe in turn, on the clock so a redraw does not restart them
const ZZZ_MS = 3600;
function zzzEl() {
  const el = document.createElement('span');
  el.className = 'tide-zzz';
  el.setAttribute('aria-hidden', 'true');
  el.innerHTML = '<i>z</i><i>Z</i><i>z</i>';
  [...el.children].forEach((z, i) => { z.style.animationDelay = `-${(Date.now() - i * 500) % ZZZ_MS}ms`; });
  return el;
}

// What the git of a project waits for, on its line: a press opens the window of the project
function headGitEl(grp, collapsed, sheet) {
  const places = (grp.git && grp.git.places) || [];
  const g = headGitOf(places, collapsed);
  if (!g) return null;
  const b = document.createElement('button');
  b.type = 'button';
  b.className = 'repo-group-git';
  b.dataset.kind = g.kind;
  b.dataset.tileFor = `${sheet ? 'sheet:' : ''}git:${grp.key}`;
  b.dataset.place = sheet ? 'sheet' : 'card';
  b.innerHTML = GIT_SVG;
  if (g.kind === 'running') phase(b.firstElementChild, PULSE_MS); // the drawing itself says it, with no badge
  else {
    const n = document.createElement('span');
    n.className = 'dock-badge';
    n.setAttribute('aria-hidden', 'true');
    n.textContent = g.n;
    b.appendChild(n);
  }
  b.title = g.words;
  b.setAttribute('aria-label', tr('tabs.group_git', { repo: grp.name, words: g.words }));
  b.setAttribute('aria-haspopup', 'dialog');
  b.addEventListener('click', (e) => {
    e.stopPropagation();
    closeCardMenu();
    openRepoWorktreesPopover(grp);
  });
  return b;
}

// A project in the sidebar: its line (its tile, its name, what its git waits for, a new agent in it), and its agents under it. A press on the line
// collapses it: it says then how many of its agents need the user. `sheet`: in the phone's drawer; `open`: whole, as a search shows it
function projectEl(grp, { sheet = false, open = false } = {}) {
  const collapsed = isCollapsed(grp.key) && !open;
  const groupEl = document.createElement('div');
  groupEl.className = `repo-group${sheet ? ' ms-group' : ''}${collapsed ? ' is-collapsed' : ''}`;
  groupEl.dataset.group = grp.key;
  groupEl.dataset.groupName = grp.name;
  groupEl.style.setProperty('--rg-accent', grp.accent);
  const head = document.createElement('div');
  head.className = 'repo-group-head';
  if (sheet) head.dataset.headFor = grp.key;
  const name = document.createElement('span');
  name.className = 'repo-group-title repo-group-fold';
  name.textContent = grp.name;
  const count = (st) => grp.terms.filter((x) => tabState(x) === st).length;
  const needs = count('blocked');
  const working = count('working');
  const words = [tr('tabs.group_summary', { n: grp.terms.length })];
  if (needs) words.push(tr('tabs.group_summary_needs', { n: needs }));
  if (working) words.push(tr('tabs.group_summary_working', { n: working }));
  const ends = document.createElement('span');
  ends.className = 'repo-group-ends';
  const git = headGitEl(grp, collapsed, sheet);
  if (collapsed && needs) { // open, the lines of the agents say it
    const sum = document.createElement('span');
    sum.className = 'repo-group-count';
    sum.textContent = String(needs);
    ends.appendChild(sum);
  }
  const add = document.createElement('button');
  add.type = 'button';
  add.className = 'repo-group-add';
  add.innerHTML = MI('<path d="M8 3.2v9.6M3.2 8h9.6"/>');
  add.dataset.groupAdd = grp.key;
  add.dataset.place = sheet ? 'sheet' : 'card';
  add.title = tr('tabs.project_new_agent_in', { repo: grp.name });
  add.setAttribute('aria-label', add.title);
  add.addEventListener('click', (e) => { e.stopPropagation(); closeCardMenu(); newAgentIn(grp); });
  // the name is the control of the line for the keyboard and a screen reader; not a <button>, so a drag may begin on it
  name.setAttribute('role', 'button');
  name.tabIndex = 0;
  name.dataset.groupFold = grp.key;
  name.dataset.place = 'card';
  name.setAttribute('aria-expanded', collapsed ? 'false' : 'true');
  name.setAttribute('aria-label', `${tr(collapsed ? 'tabs.group_expand' : 'tabs.group_collapse', { repo: grp.name })}: ${words.join(', ')}`);
  head.title = [grp.name, words.join(' · ')].join('\n');
  name.addEventListener('mousedown', (e) => e.preventDefault()); // a press leaves the focus where the user types
  name.addEventListener('keydown', (e) => {
    if (e.key !== 'Enter' && e.key !== ' ') return;
    e.preventDefault();
    closeCardMenu();
    collapseGroup(grp.key, !collapsed);
  });
  ends.append(add);
  head.append(projectTile(grp, `${sheet ? 'sheet:' : ''}head:${grp.key}`), name, ...(git ? [git] : []), ends);
  head.addEventListener('click', (e) => {
    if (e.target && e.target.closest('button')) return;
    closeCardMenu();
    setCollapsed(grp.key, !collapsed);
  });
  head.addEventListener('contextmenu', (e) => {
    e.preventDefault();
    if (head.dataset.menuOpen === '1' || isDragging()) return; // a press held opened it (bindHold)
    openProjectMenu(grp, { x: e.clientX, y: e.clientY }, sheet ? head : null);
  });
  if (sheet) head.addEventListener('swarmbox-hold', () => openProjectMenu(grp, head, head));
  groupEl.appendChild(head);
  if (collapsed) return groupEl;
  const wrap = document.createElement('div');
  wrap.className = 'repo-group-cards';
  wrap.dataset.group = grp.key;
  wrap.setAttribute('role', 'group');
  wrap.setAttribute('aria-label', grp.name);
  wrap.append(...grp.cards);
  groupEl.appendChild(wrap);
  if (grp.docked.length) groupEl.appendChild(dockEl(grp, grp.docked, grp.asleep));
  return groupEl;
}

// A section of the list by state: its words and how many (a press closes or opens it), then its agents
function sectionEl(k, cards) {
  const closed = sectionClosed(k);
  const el = document.createElement('div');
  el.className = `state-group${closed ? ' is-collapsed' : ''}`;
  el.dataset.section = k;
  const head = document.createElement('button');
  head.type = 'button';
  head.className = 'state-group-head';
  head.setAttribute('aria-expanded', closed ? 'false' : 'true');
  head.innerHTML = '<span></span><small></small>';
  head.querySelector('span').textContent = tr(`tabs.section_${k}`);
  head.querySelector('small').textContent = String(cards.length);
  head.addEventListener('click', () => { closeCardMenu(); closeSection(k, !closed); });
  const wrap = document.createElement('div');
  wrap.className = 'state-group-cards';
  if (!closed) wrap.append(...cards);
  el.append(head, wrap);
  return el;
}

// A repository's dock: the faces of its agents the tide took (a press opens the tab), then the sleep sign, which says "wake N" on
// hover in the same place (a press wakes them all)
function dockEl(grp, docked, asleep) {
  const dock = document.createElement('div');
  dock.className = 'repo-dock';
  dock.dataset.dockGroup = grp.key;
  const faces = document.createElement('div');
  faces.className = 'repo-dock-faces';
  for (const t of docked) {
    const kind = tabAgentKind(t) || 'agent';
    const { title: label } = tabTitleParts(t);
    const f = document.createElement('button');
    f.type = 'button';
    f.className = 'repo-dock-face';
    f.dataset.dockFor = t.address;
    applyAgentColor(f, kind);
    f.appendChild(makeMiniPixelIcon(kind));
    const reply = state.replies && state.replies[t.address];
    const first = reply ? firstLine(reply.text) : '';
    f.title = first ? `${label}\n↳ ${first}` : label;
    f.setAttribute('aria-label', tr('tabs.dock_open', { name: label }));
    f.addEventListener('click', (e) => { e.stopPropagation(); closeCardMenu(); goToTab(t.address); });
    faces.appendChild(f);
  }
  const wk = document.createElement('button');
  wk.type = 'button';
  wk.className = 'repo-dock-wake';
  wk.dataset.wakeGroup = grp.key;
  wk.dataset.groupFocus = grp.key;
  wk.dataset.place = 'card';
  wk.setAttribute('aria-label', tr('tabs.dock_wake_named', { n: asleep, repo: grp.name }));
  const zzz = zzzEl();
  const count = document.createElement('b');
  count.textContent = String(docked.length);
  zzz.appendChild(count);
  const txt = document.createElement('span');
  txt.className = 'repo-dock-wake-txt';
  txt.textContent = tr('tabs.dock_wake', { n: asleep });
  wk.append(zzz, txt);
  wk.addEventListener('click', (e) => { e.stopPropagation(); closeCardMenu(); wakeGroup(grp.key, grp.name); });
  dock.append(faces, wk);
  return dock;
}

// FLIP: what the tide moved slides from where it was (a card that dozes, docks or wakes; the cards under it), in the sidebar and in the
// phone's drawer. A list that is not laid out (the other layout's) has no places.
const FLIP_ITEMS = '.agent-card[data-row-for], .ms-row[data-row-for], .repo-dock-face, .repo-group, .ms-group, .repo-dock, .tide-wake-all';
function listRects(list) {
  const m = new Map();
  if (!list || typeof list.getBoundingClientRect !== 'function') return m;
  for (const el of list.querySelectorAll(FLIP_ITEMS)) {
    const r = el.getBoundingClientRect();
    if (r.height) m.set(flipKey(el), r);
  }
  return m;
}
function flipKey(el) {
  if (el.dataset.rowFor) return `c:${el.dataset.rowFor}`;
  if (el.dataset.dockFor) return `c:${el.dataset.dockFor}`;
  if (el.dataset.dockGroup) return `d:${el.dataset.dockGroup}`;
  if (el.dataset.group) return `g:${el.dataset.group}`;
  return el.className;
}
// A redraw makes every row again, also in the middle of a move: what was moving goes on from the same point in the new row
const moves = new WeakMap(); // list -> Map(key of a row -> { fade, slide }), its animations
const going = (a) => Boolean(a && a.playState === 'running');
const isMoving = (list) => [...((list && moves.get(list)) || new Map()).values()].some((m) => going(m.fade) || going(m.slide));
function play(el, frames, time, old = null) {
  const a = el.animate(frames, time);
  if (old && old.startTime !== null) a.startTime = old.startTime;
  else if (old) a.currentTime = old.currentTime; // the browser has not begun it yet
  return a;
}
function slideFrom(list, before, { delay = 0, duration = 280 } = {}) {
  if (!before || !before.size || !list || typeof window === 'undefined') return;
  if (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  const time = { duration, delay, fill: 'backwards', easing: 'cubic-bezier(.22,1,.36,1)' };
  const items = [...list.querySelectorAll(FLIP_ITEMS)].filter((el) => el.animate && typeof el.getBoundingClientRect === 'function');
  const after = new Map(items.map((el) => [el, el.getBoundingClientRect()]));
  const carried = new Map(); // how far each one is from its place, what holds it included: a group takes its cards along
  const was = moves.get(list) || new Map();
  const now = new Map();
  moves.set(list, now);
  for (const el of items) {
    const key = flipKey(el);
    const from = before.has(key) ? key : `c:${cameFrom(el.dataset.rowFor)}`; // a new agent is where its coming row was
    const b = before.get(from);
    const a = after.get(el);
    const old = was.get(from) || {};
    const host = el.parentElement && el.parentElement.closest(FLIP_ITEMS);
    const along = carried.get(host) || 0;
    const m = {};
    now.set(key, m);
    carried.set(el, along);
    if (!b) { m.fade = play(el, [{ opacity: 0 }, { opacity: 1 }], time); continue; }
    if (going(old.fade)) m.fade = play(el, old.fade.effect.getKeyframes().map(({ opacity }) => ({ opacity })), old.fade.effect.getTiming(), old.fade);
    if (going(old.slide)) {
      m.slide = play(el, old.slide.effect.getKeyframes().map(({ transform }) => ({ transform })), old.slide.effect.getTiming(), old.slide);
      const top = el.getBoundingClientRect().top;
      if (Math.abs(top - b.top) <= 1) { carried.set(el, top - a.top); continue; }
      m.slide.cancel(); // its place is another one now
      m.slide = null;
    }
    const dy = b.top - a.top - along;
    if (Math.abs(dy) > 1) {
      carried.set(el, along + dy);
      m.slide = play(el, [{ transform: `translateY(${dy}px)` }, { transform: 'none' }], time);
    }
  }
}

// What a line says changes by itself as its agent starts: what it waits for takes the place of its time (waitEl) and gives it back, and its name
// comes. The new words fade in, and a redraw meanwhile does not begin them again. `what`: the part of the line, and the list it is in; `soft`: a
// change the person did not write
const said = new Map(); // `what:address` -> { value, fade }
function fadeNew(what, address, value, els, { soft = true, first = value } = {}) {
  const key = `${what}:${address}`;
  const old = said.get(key) || said.get(`${what}:${cameFrom(address)}`) || { value: first };
  const now = { value, fade: null };
  said.set(key, now);
  const turned = old.value !== value;
  if (!soft || (!turned && !going(old.fade))) return;
  if (typeof window === 'undefined' || (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches)) return;
  for (const el of els) if (el && el.animate) now.fade = play(el, [{ opacity: 0, offset: 0 }], { duration: 240, easing: 'ease-out' }, turned ? null : old.fade);
}
function fadeName(list, t, label, el, where = null) { // the sign of its place is beside the name, and comes with it
  el.classList.toggle('is-unnamed', Boolean(t.unnamed));
  if (where && t.unnamed) where.style.visibility = 'hidden';
  fadeNew(`name-${list}`, t.address, t.unnamed ? '' : label, [el, where], { soft: !t.unnamed && (t.labels || {})['swarmbox.title_source'] !== 'user' });
}
function forgetSaid(live) {
  for (const key of [...said.keys()]) if (!live.has(key.slice(key.indexOf(':') + 1))) said.delete(key);
}
// The name over the stage
function stageName(el, t, title) {
  const came = el.classList.contains('is-unnamed') && !t.unnamed;
  el.textContent = title;
  el.classList.toggle('is-unnamed', Boolean(t.unnamed));
  if (came && el.animate) el.animate([{ opacity: 0, offset: 0 }], { duration: 240, easing: 'ease-out' });
}

// The phone's drawer is closed most of the time, so the tide moves out of sight: the places of its rows before the first move since
// it closed are kept, and the moves show once it opens.
const DRAWER_SLIDE_MS = 240;
let drawerBefore = null;
const drawerOpen = () => Boolean(dom.appEl && dom.appEl.dataset.mobileSessions === '1');
// drawerOpening(): called as the drawer opens, before it is marked open. The list is brought to this moment, then what the tide moved
// slides once the drawer is in.
export function drawerOpening() {
  if (attnOpen) setAttnOpen(false);
  if (gitPanelOpen()) setGitPanel(false);
  if (state.mobileSessionsFilter) { state.mobileSessionsFilter = ''; dom.sessionsFindEl.value = ''; }
  renderTabs();
  updateFuses();
  const before = drawerBefore;
  drawerBefore = null;
  slideFrom(dom.sessionsSheetBodyEl, before, { delay: DRAWER_SLIDE_MS, duration: 420 });
}

// axisOf(t): the agent axis of a tab, as the cards draw it (also what the unseen tracker follows)
function axisOf(t) {
  const stackLoad = (state.stackLoading && state.stackLoading[t.address]) || null;
  const ctxSess = typeof actions.ctxSessionFor === 'function' ? actions.ctxSessionFor(t) : null;
  return agentAxis(tabState(t), { stuck: Boolean(tabStuck(t)), starting: Boolean(t.coming || stackLoad || (ctxSess && ctxSess.waiting)) });
}

// --- what a card says: the agent, its work, the next step (card-status.js) -----------------------------------------------------

let cardsRenderQueued = false;
function queueCardsRender() {
  if (cardsRenderQueued) return;
  cardsRenderQueued = true;
  setTimeout(() => { cardsRenderQueued = false; renderTabs(); }, 0);
}
// a card's worktree status is read when a render finds it due (a turn that ended, the minute's timer): never a person's request, so
// a background one (background.js); a failure keeps the last status (card-status.js)
const readWork = (addr) => readGroup('worktrees', { view: 'status', query: { worktree: placeOf(state.terminals.find((x) => x.address === addr)) }, background: true });
const escHtml = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

// cardStatus(t, tState, starting) -> the two axes of tab t, its next step and their words; a worktree tab's status is read in the
// background (the card gains its work chip when it arrives)
export function cardStatus(t, tState = tabState(t), starting = false) {
  const agent = agentAxis(tState, { stuck: Boolean(tabStuck(t)), starting });
  const isWt = Boolean(t && t.labels && t.labels['swarmbox.worktree']);
  const work = isWt ? workAxis(wtStatusOf(t.address, agent, { read: readWork, onChange: queueCardsRender })) : null;
  const step = nextStep(agent, work);
  let workLabel = '';
  let workTitle = '';
  if (work) {
    const vars = { n: work.n, base: work.base, files: (work.files || []).join(', ') || tr('worktrees.files_fallback') };
    workLabel = tr(`tabs.work_${work.key}`, vars);
    workTitle = tr(`tabs.work_title_${work.key}`, vars);
    if (work.behind > 0) workTitle += ` · ${tr('tabs.work_behind', { n: work.behind, base: work.base })}`;
  }
  // a stuck agent's step says how long nothing has moved, as a fact in dim text (the pill already says "Stuck")
  const silentSince = agent === 'stuck' ? tabStuck(t).since_ms : 0;
  const stepText = silentSince ? silentText(silentSince) : (step ? tr(`tabs.next_${step.key}`, step.vars) : '');
  const title = agentTitleOf(agent, tabBackground(t));
  return { agent, work, step, workLabel, workTitle, stepText, silentSince, agentTitle: tr(`tabs.agent_title_${title.key}`, title.vars) };
}

const silentText = (sinceMs) => tr('tabs.next_stuck_for', { n: Math.max(1, Math.floor((Date.now() - sinceMs) / 60000)) });

// The "no progress for N min" steps count on in place, once a minute, without a render
let silentTicker = 0;
function tickSilent(el, sinceMs) {
  if (!sinceMs) return;
  el.dataset.silentSince = String(sinceMs);
  el.title = el.textContent;
  if (silentTicker) return;
  silentTicker = setInterval(() => {
    const els = document.querySelectorAll('.next-step[data-silent-since]');
    for (const e of els) e.textContent = e.title = silentText(Number(e.dataset.silentSince));
    if (!els.length) { clearInterval(silentTicker); silentTicker = 0; }
  }, 30000);
}

// The work chip of a card: glyph + short words (compact: glyph + count, when a next step follows it), its explanation as title
// and label
// compact: the glyph and the count only; pill: the same, but a work with no count (in main, base gone) names its base ("✓ main")
function workChip(cs, compact = false, pill = false) {
  const chip = document.createElement('span');
  chip.className = 'work-chip';
  chip.dataset.work = cs.work.key;
  chip.title = cs.workTitle;
  chip.setAttribute('aria-label', cs.workTitle);
  const g = document.createElement('span');
  g.className = 'work-chip-glyph';
  g.setAttribute('aria-hidden', 'true');
  g.textContent = WORK_GLYPH[cs.work.key];
  const w = document.createElement('span');
  w.className = 'work-chip-text';
  w.setAttribute('aria-hidden', 'true');
  const bare = cs.work.n > 0 ? String(cs.work.n) : (pill && cs.work.base && (cs.work.key === 'merged' || cs.work.key === 'base_missing') ? cs.work.base : '');
  w.textContent = compact || pill ? bare : cs.workLabel;
  chip.append(g);
  if (w.textContent) chip.appendChild(w);
  return chip;
}

// placeOfAgent(t) -> where tab t works: { wt, branch, words }, `wt` true in a worktree and false in the main folder of its repository; null in a
// folder without git. The repository of its folder decides: an agent may leave its worktree, or go into one the box did not open
export function placeOfAgent(t) {
  const labels = (t && t.labels) || {};
  const repo = t && t.repo;
  if (!repo && !labels['swarmbox.worktree']) return null;
  const wt = repo ? Boolean(repo.is_worktree) : true;
  const own = wt && labels['swarmbox.worktree'] ? labels['swarmbox.branch'] || 'worktree' : '';
  const branch = own || (repo && repo.branch) || '';
  const words = own ? tr('tabs.wt_title', { branch, base: labels['swarmbox.base'] || 'main' })
    : [tr(wt ? 'tabs.place_worktree' : 'tabs.place_main'), branch].filter(Boolean).join(' · ');
  return { wt, branch: branch.replace(/^sb\//, ''), words };
}
const placeSvg = (place) => (place.wt ? ICO_BRANCH_SVG : ICO_FOLDER_SVG);

// The sign of an agent that works in the main folder of its repository, after the name; empty in a worktree, which says what changed in it
// (workChip) and no more. It takes the room up to the state
function whereEl(place) {
  const el = document.createElement('span');
  el.className = 'agent-card-where';
  el.setAttribute('aria-hidden', 'true'); // the line says it in words
  if (place && !place.wt) {
    el.dataset.where = 'main';
    el.title = place.words;
    el.innerHTML = placeSvg(place);
  }
  return el;
}

// What a card or row says to assistive tech, in one line and in reading order: name, agent state (axis A), work (axis B), next
// step, then the agent ("sb-wt-9251, idle, 1 commit not merged into main yet, Next: Review and merge, Claude")
function cardSentence(label, kindLabel, stateText, cs) {
  const parts = [label, String(stateText).toLocaleLowerCase()];
  if (cs.workTitle) parts.push(cs.workTitle);
  if (cs.stepText) parts.push(cs.silentSince ? cs.stepText : tr('tabs.next_label', { step: cs.stepText }));
  parts.push(kindLabel);
  return parts.join(', ');
}

// Worktree statuses age while nothing redraws the cards: read the due ones once a minute (a redraw follows only a change)
let wtRefreshTimer = null;
function refreshWorktreeStatuses() {
  if (typeof document !== 'undefined' && document.hidden) return;
  for (const t of state.terminals) {
    if (t.labels && t.labels['swarmbox.worktree'] && tabAgentKind(t)) cardStatus(t);
  }
}

// What an agent's launcher waits for (its environment, the project's first context), in the place of its state
function waitEl(stackLoad, ctxSess) {
  const wait = document.createElement('div');
  wait.className = 'agent-card-wait';
  wait.innerHTML = stackLoad ? ICO_FOLDER_SVG : ICO_BOOK_SVG;
  phase(wait.querySelector('svg'), 1400);
  const since = document.createElement('span');
  const at = (stackLoad ? stackLoad.at : ctxSess.at) || Date.now();
  since.dataset[stackLoad ? 'stackSince' : 'ctxSince'] = String(at);
  since.textContent = tr(stackLoad ? 'tabs.loading_stack' : 'tabs.preparing_context', { s: Math.max(0, Math.round((Date.now() - at) / 1000)) });
  wait.appendChild(since);
  if (stackLoad) wait.title = tr('tabs.loading_env_title', { project: stackLoad.project });
  else if (typeof actions.ctxSessionWhy === 'function') wait.title = actions.ctxSessionWhy(ctxSess);
  return wait;
}

// With the density Focus, the sleepers of two or more projects: one quiet line at the foot wakes them all (Alt+W); null with fewer
function wakeAllEl(groups) {
  const sleepy = groups.filter((g) => g.docked.length && !isCollapsed(g.key));
  if (sleepy.length < 2) return null;
  const n = sleepy.reduce((a, g) => a + g.asleep, 0);
  const all = document.createElement('button');
  all.type = 'button';
  all.className = 'tide-wake-all';
  all.setAttribute('aria-label', tr('tabs.wake_all_named', { n }));
  const cnt = document.createElement('span');
  cnt.className = 'tide-wake-all-n';
  cnt.textContent = tr('tabs.wake_all_asleep', { n });
  const go = document.createElement('span');
  go.className = 'tide-wake-all-go';
  go.textContent = tr('tabs.wake_all');
  all.append(zzzEl(), cnt, go);
  all.addEventListener('click', () => wakeAll());
  return all;
}

// --- the phone's drawer: the sidebar's list with the sidebar's parts, its lines as tall as a finger needs ---------------------------
// Nothing hovers there: a press held on a line opens its menu (bindHold). The ⋯ shows on the open tab, in the place of its avatar; on the
// others a screen reader and the keyboard still find it.

// drawerLine(rowFor, name, cls) -> { row, nm, right, acts }: a line, its name, the slot at its end and its buttons, for the caller to put in
function drawerLine(rowFor, name, cls = '') {
  const row = document.createElement('div');
  row.className = `agent-card ms-row${cls}`;
  row.setAttribute('role', 'option');
  row.setAttribute('aria-selected', cls.includes(' active') ? 'true' : 'false');
  markRow(row, rowFor, 'sheet');
  const nm = document.createElement('div');
  nm.className = 'agent-card-name';
  const text = document.createElement('span');
  text.className = 'agent-card-name-text';
  text.textContent = name;
  nm.appendChild(text);
  const right = document.createElement('div');
  right.className = 'agent-card-right';
  const acts = document.createElement('div');
  acts.className = 'agent-card-top-acts';
  return { row, nm, right, acts };
}

// An agent at work: its avatar jumps at its desk and a light goes round the ring beside its time (axisSignalEl). Both follow the clock, so a
// redraw goes on from where they were and every line keeps the same time
const JUMP_MS = 1500;
const RING_MS = 2400;
const SHELL_RING_MS = 4000; // around a prompt: what the agent left running
function atWorkOn(face, kind) {
  face.innerHTML = pixelIconAtWork(kind);
  phase(face.querySelector('.px-body'), JUMP_MS);
}

function lineFace(kind) {
  const face = document.createElement('div');
  face.className = 'pixel-stage';
  face.setAttribute('aria-hidden', 'true');
  face.innerHTML = pixelIconHtml(kind);
  return face;
}

// buildMobileSessionRow(t, { grp, level, tideAt, section, tile }) -> the line of a tab: an agent of the project `grp`, or a shell without one. `section`:
// the one it is in, by state; `tile`: with the tile of its project
export function buildMobileSessionRow(t, { grp = null, level = 'card', tideAt = 0, section = '', tile = false } = {}) {
  const tState = tabState(t);
  const { title: label } = tabTitleParts(t);
  const { row, nm, right, acts } = drawerLine(t.address, label, `${t.address === (state.activeId || (comingShown() || {}).address) ? ' active' : ''}${state.leavingSoon.has(t.address) ? ' is-leaving' : ''}`);
  const more = document.createElement('button');
  more.type = 'button';
  more.className = 'agent-card-more ms-act-btn';
  more.title = tr('tabs.session_actions_mobile');
  more.setAttribute('aria-label', tr('tabs.actions_for', { name: label }));
  more.innerHTML = ICO_MB_DOTS_SVG;
  more.addEventListener('click', (e) => {
    e.stopPropagation();
    if (row.dataset.menuOpen === '1') closeCardMenu();
    else openCardMenu(t, more, row);
  });
  if (t.coming) row.dataset.coming = '1'; else acts.appendChild(more);
  row.dataset.cardName = label;

  if (grp) {
    const kind = tabAgentKind(t);
    const ctxSess = typeof actions.ctxSessionFor === 'function' ? actions.ctxSessionFor(t) : null;
    const stackLoad = (state.stackLoading && state.stackLoading[t.address]) || null;
    const waiting = Boolean(stackLoad || (ctxSess && ctxSess.waiting));
    const cs = cardStatus(t, tState, waiting || Boolean(t.coming));
    const isUnseen = unseenDone.has(t.address);
    applyAgentColor(row, kind);
    row.dataset.axis = cs.agent;
    row.dataset.cardKey = cardKey(t);
    row.dataset.kindLabel = agentLabel(kind);
    if (isUnseen) row.dataset.unseen = '1';
    if (foldOverride(t) === false) row.dataset.awake = '1';
    if (level === 'doze') row.classList.add('is-folded');
    const place = placeOfAgent(t);
    const face = lineFace(kind);
    if (cs.agent === 'working') atWorkOn(face, kind);
    row.append(face, nm, whereEl(place));
    if (workAtRest(cs, section)) row.appendChild(workChip(cs, true, true));
    if (tile) row.append(projectTile(grp, `sheet:${t.address}`));
    const stuck = stuckBadge(t);
    const says = section === 'needs' ? saysEl(t, cs, { isUnseen, stuck }) : null;
    if (stuck) {
      const min = Math.max(1, Math.floor((Date.now() - (cs.silentSince || Date.now())) / 60000));
      if (!says) { stuck.textContent = `◷ ${min}m`; right.appendChild(stuck); }
      stuck.setAttribute('aria-label', `${tr('tabs.stuck_badge')} ${min}m`);
      const ask = stuckAskButton(t, label, cs.silentSince, { short: true });
      ask.dataset.place = 'sheet';
      row.appendChild(ask);
    } else if (waiting) right.appendChild(waitEl(stackLoad, ctxSess));
    else {
      const quiet = section === 'quiet'; // all of them are dimmed there: no sign of the tide
      const sign = level === 'doze' && !isFolded(t) && !quiet ? zzzEl() : axisSignalEl(t, cs, { isUnseen, said: Boolean(says) });
      const left = quiet ? null : fuseOf({ ...tideInput(t, tideAt), axis: cs.agent, unseen: isUnseen });
      if (left !== null) sign.prepend(fuseEl(t, left));
      right.appendChild(sign);
    }
    fadeNew('wait-sheet', t.address, waiting, [right.lastElementChild], { first: false });
    fadeName('sheet', t, label, nm.querySelector('.agent-card-name-text'), row.querySelector('.agent-card-where'));
    row.append(right, acts);
    if (says) { row.append(says.el); row.dataset.says = '1'; }
    if (stuck) wireStuckBadge(stuck, t, row, row, 'sheet');
    const pct = right.querySelector('.agent-elapsed-pct');
    onStatusTick(t, (nt) => {
      row.setAttribute('aria-label', `${grp.name}: ${cardSentence(label, agentLabel(kind), waiting || t.coming ? tr('tabs.state_starting') : stateBadgeText(tState, nt.status), cs)}${place ? `, ${place.words}` : ''}`);
      if (says) says.tell(nt);
      if (pct && nt.status && typeof nt.status.progress === 'number') pct.textContent = `${nt.status.progress}%`;
    });
  } else {
    row.classList.add('is-shell');
    row.append(lineFace('shell'), nm, right, acts);
    const where = document.createElement('span');
    where.className = 'ms-place';
    right.appendChild(where);
    onStatusTick(t, (nt) => { where.textContent = tabSubtitle(nt); });
  }

  row.addEventListener('click', (e) => {
    if (e.target && e.target.closest('button')) return;
    closeCardMenu();
    if (t.coming) showComing(t.address);
    else unfold(t);
    if (!t.coming && state.activeId !== t.address && typeof actions.connectPty === 'function') actions.connectPty(t.address);
    if (typeof actions.setMobileSessions === 'function') actions.setMobileSessions(false);
  });
  return row;
}

// A press held still on a line, an agent's or a project's with its tile, opens its menu, as a right click does; the click that lifting the finger makes opens nothing. (An iPhone
// sends no contextmenu, Android sends it a little later.) A finger that moves scrolls the list or drags the drawer.
const HOLD_MENU_MS = 450;
const HOLD_MENU_PX = 10;
function bindHold(list) {
  let hold = null;
  const drop = () => { if (hold) { clearTimeout(hold.timer); hold.row.classList.remove('is-held'); hold = null; } };
  const open = (row, at) => {
    if (row.dataset.headFor) { // the one there now: the list may have been drawn again since
      const head = [...list.querySelectorAll('.repo-group-head')].find((x) => x.dataset.headFor === row.dataset.headFor);
      if (head) head.dispatchEvent(new CustomEvent('swarmbox-hold'));
      return;
    }
    const t = state.terminals.find((x) => x.address === row.dataset.rowFor);
    if (t && row.dataset.menuOpen !== '1') openCardMenu(t, at, row);
  };
  const swallow = (e) => { e.preventDefault(); e.stopPropagation(); };
  const lifted = () => {
    for (const k of ['pointerup', 'pointercancel']) window.removeEventListener(k, lifted, true);
    setTimeout(() => document.removeEventListener('click', swallow, true), 80);
  };
  list.addEventListener('pointerdown', (e) => {
    drop();
    const row = e.target.closest('.ms-row, .repo-group-head');
    if (!row || e.pointerType === 'mouse' || e.target.closest('button:not(.repo-group-head > .proj-tile)')) return;
    row.classList.add('is-held');
    hold = { row, x: e.clientX, y: e.clientY, timer: setTimeout(() => {
      drop();
      document.addEventListener('click', swallow, true);
      for (const k of ['pointerup', 'pointercancel']) window.addEventListener(k, lifted, true);
      if (navigator.vibrate && navigator.userActivation && navigator.userActivation.hasBeenActive) navigator.vibrate(10);
      open(row, { x: e.clientX, y: e.clientY });
    }, HOLD_MENU_MS) };
  });
  list.addEventListener('pointermove', (e) => { if (hold && Math.hypot(e.clientX - hold.x, e.clientY - hold.y) > HOLD_MENU_PX) drop(); });
  for (const k of ['pointerup', 'pointercancel']) window.addEventListener(k, drop, true);
  list.addEventListener('contextmenu', (e) => {
    const row = e.target.closest('.ms-row');
    if (!row) return;
    e.preventDefault();
    if (!e.target.closest('button')) open(row, { x: e.clientX, y: e.clientY });
  });
}

/** The sessions in no tab, by why: those a restart interrupted, then those somebody settled. */
const parkedGroups = (parked) => [
  { why: 'interrupted', title: tr('page.interrupted'), list: parked.filter((s) => s.interrupted) },
  { why: 'settled', title: tr('page.settled'), list: parked.filter((s) => !s.interrupted) },
];
const parkedCount = (parked) => parkedGroups(parked).filter((g) => g.list.length)
  .map((g) => (g.why === 'settled' ? tr('tabs.n_settled', { n: g.list.length }) : tr('tabs.n_interrupted', { n: g.list.length }))).join(' · ');

export function renderMobileSessions(repoGroups, shellTerms, parked, { tideAt = tideNow() } = {}) {
  if (!dom.sessionsSheetBodyEl) return;
  dom.sessionsSheetBodyEl.innerHTML = '';

  let renderedCount = 0;
  // the search of the drawer: the sessions whose name, project or branch has the words, in their projects, none asleep or collapsed
  const find = String(state.mobileSessionsFilter || '').trim().toLocaleLowerCase();
  const found = (...words) => !find || words.join(' ').toLocaleLowerCase().includes(find);
  const byState = !find && groupBy() === 'state';
  const lines = new Map(); // address -> its line
  const groups = [];
  for (const grp of repoGroups) {
    const g = { ...grp, cards: [], docked: [], asleep: 0 };
    for (const t of grp.terms) {
      if (!found(tabTitleParts(t).title, grp.name, (t.labels && t.labels['swarmbox.branch']) || (t.repo && t.repo.branch) || '')) continue;
      renderedCount += 1;
      const tide = tideLevel(t, tideAt);
      const level = find ? 'card' : tide === 'dock' && (byState || density() !== 'focus') ? 'doze' : tide;
      if (level !== 'card' && !isFolded(t)) g.asleep += 1;
      if (level === 'dock') { g.docked.push(t); continue; }
      const line = buildMobileSessionRow(t, { grp, level, tideAt, section: byState ? sectionBefore.get(t.address) : '', tile: byState && repoGroups.length > 1 });
      lines.set(t.address, line);
      g.cards.push(line);
    }
    if (g.cards.length || g.docked.length) groups.push(g);
  }
  if (byState) {
    for (const k of SECTIONS) {
      const cards = state.visualOrder.filter((a) => lines.has(a) && sectionBefore.get(a) === k).map((a) => lines.get(a));
      if (cards.length) dom.sessionsSheetBodyEl.appendChild(sectionEl(k, cards));
    }
  } else {
    for (const g of groups) dom.sessionsSheetBodyEl.appendChild(projectEl(g, { sheet: true, open: Boolean(find) }));
    const all = wakeAllEl(groups);
    if (all) dom.sessionsSheetBodyEl.appendChild(all);
  }
  shellTerms = shellTerms.filter((t) => found(tabTitleParts(t).title, tabSubtitle(t)));
  parked = parked.filter((x) => found(x.title || '', x.cwd || ''));

  for (const { title, list } of parkedGroups(parked).filter((g) => g.list.length)) {
    const groupEl = document.createElement('div');
    groupEl.className = 'ms-group';
    const headEl = document.createElement('div');
    headEl.className = 'ms-group-head';
    const titleEl = document.createElement('div');
    titleEl.className = 'ms-group-title';
    titleEl.textContent = title;
    headEl.appendChild(titleEl);
    groupEl.appendChild(headEl);

    for (const s of list) {
      const pKind = isAgentId(s.agent) ? s.agent : 'shell';
      const { row, nm, right, acts } = drawerLine(`parked:${s.id}`, s.title || shortDisplayPath(s.cwd) || tr('tabs.session'), ' is-parked');
      applyAgentColor(row, pKind);
      row.append(lineFace(pKind), nm, right, acts);
      const wake = document.createElement('span');
      wake.className = `wake-pill${s.missing_cwd ? ' is-missing' : ''}`;
      wake.textContent = s.missing_cwd ? tr('tabs.missing_dir') : `▶ ${tr('tabs.wake')}`;
      right.appendChild(wake);
      const dismissBtn = document.createElement('button');
      dismissBtn.type = 'button';
      dismissBtn.className = 'agent-card-close ms-act-btn';
      dismissBtn.dataset.rowClose = '1';
      dismissBtn.title = tr('tabs.dismiss_saved');
      dismissBtn.setAttribute('aria-label', tr('tabs.dismiss_named', { name: s.title || tr('tabs.session') }));
      dismissBtn.innerHTML = ICO_MB_X_SVG;
      dismissBtn.addEventListener('click', (e) => {
        e.stopPropagation();
        forgetSession(s.id);
      });
      acts.appendChild(dismissBtn);
      row.addEventListener('click', (e) => {
        if (e.target && e.target.closest('button')) return;
        if (!s.missing_cwd) {
          resumeSession(s.id);
          if (typeof actions.setMobileSessions === 'function') actions.setMobileSessions(false);
        }
      });
      groupEl.appendChild(row);
      renderedCount += 1;
    }
    dom.sessionsSheetBodyEl.appendChild(groupEl);
  }

  // Shells section (desktop parity: always offers a quiet '+' next to Shells when sessions exist)
  if (shellTerms.length > 0 || (repoGroups.length > 0 && !find)) {
    const groupEl = document.createElement('div');
    groupEl.className = 'ms-group ms-shells-group';
    const headEl = document.createElement('div');
    headEl.className = 'ms-group-head';
    const titleEl = document.createElement('div');
    titleEl.className = 'ms-group-title ms-shells-title';
    titleEl.textContent = shellTerms.length > 0 ? `${tr('page.shells')} · ${shellTerms.length}` : tr('page.shells');
    const addShellBtn = document.createElement('button');
    addShellBtn.type = 'button';
    addShellBtn.className = 'ms-group-add';
    addShellBtn.id = 'btn-mobile-new-shell';
    addShellBtn.title = tr('page.new_shell');
    addShellBtn.setAttribute('aria-label', tr('page.new_shell'));
    addShellBtn.innerHTML = ICO_PLUS_SM_SVG;
    addShellBtn.addEventListener('click', (e) => {
      e.stopPropagation();
      if (typeof actions.setMobileSessions === 'function') actions.setMobileSessions(false);
      if (typeof actions.spawnTab === 'function') actions.spawnTab('shell');
    });
    headEl.append(titleEl, addShellBtn);
    groupEl.appendChild(headEl);
    for (const t of shellTerms) {
      groupEl.appendChild(buildMobileSessionRow(t));
      renderedCount += 1;
    }
    dom.sessionsSheetBodyEl.appendChild(groupEl);
  }

  const pCount = Array.isArray(state.pendingWorktrees) ? state.pendingWorktrees.length : 0;
  if (pCount > 0 && !find) {
    const pBtn = document.createElement('button');
    pBtn.type = 'button';
    pBtn.className = 'pending-wt-pill ms-pending-wt';
    pBtn.title = tr('page.pending_wt_title');
    pBtn.innerHTML = `<span class="pending-wt-left">${ICO_BRANCH_SVG}<span></span></span><span class="pending-wt-count">${pCount}</span>`;
    pBtn.querySelector('.pending-wt-left > span').textContent = tr('page.pending_wt');
    pBtn.addEventListener('click', () => {
      if (typeof actions.setMobileSessions === 'function') actions.setMobileSessions(false);
      if (typeof actions.openPendingWorktreesPopover === 'function') actions.openPendingWorktreesPopover();
    });
    dom.sessionsSheetBodyEl.appendChild(pBtn);
  }

  if (renderedCount === 0 && find) {
    const none = document.createElement('div');
    none.className = 'ms-empty';
    none.textContent = tr('tabs.find_none');
    dom.sessionsSheetBodyEl.appendChild(none);
  } else if (renderedCount === 0) {
    const empty = document.createElement('div');
    empty.className = 'ms-empty';
    const msg = document.createElement('div');
    msg.textContent = tr('tabs.empty_sessions');
    const acts = document.createElement('div');
    acts.className = 'stage-empty-actions';
    const start = (label, run) => {
      const b = document.createElement('button');
      b.type = 'button';
      b.className = 'stage-empty-btn';
      b.textContent = `+ ${label}`;
      b.addEventListener('click', () => {
        if (typeof actions.setMobileSessions === 'function') actions.setMobileSessions(false);
        run();
      });
      acts.appendChild(b);
    };
    start(tr('page.new_agent'), () => openNewAgentPopover(false, '', { showProjectPicker: true }));
    start(tr('tabs.new_shell'), () => { if (typeof actions.spawnTab === 'function') actions.spawnTab('shell'); });
    empty.append(msg, acts);
    dom.sessionsSheetBodyEl.appendChild(empty);
  }
}

// Active session action sheet (opens when tapping the center 2-line session title on mobile)
export function openMobileSessionSheet() {
  const active = state.terminals.find((t) => t.address === state.activeId);
  if (!active) {
    if (typeof actions.setMobileSessions === 'function') actions.setMobileSessions(true);
    return;
  }
  const { title: label } = tabTitleParts(active);
  const aKind = tabAgentKind(active) || 'shell';
  const isAgent = Boolean(tabAgentKind(active));
  const aState = tabState(active);
  const isLiveWt = Boolean(active.labels && active.labels['swarmbox.worktree'] && (!active.repo || active.repo.is_worktree));
  const wtBranch = isLiveWt ? (active.labels['swarmbox.branch'] || 'worktree') : '';
  const wtBase = (active.labels && active.labels['swarmbox.base']) || 'main';
  const ctxSess = typeof actions.ctxSessionFor === 'function' ? actions.ctxSessionFor(active) : null;

  const cwd = shortDisplayPath((active.foreground && active.foreground.cwd) || active.cwd || '');
  const face = document.createElement('span');
  face.className = 'win-svg';
  face.innerHTML = pixelIconHtml(aKind);
  const sign = (svg) => { const s = document.createElement('span'); s.className = 'win-svg'; s.innerHTML = svg; return s; };
  const item = (title, ico, onClick, { danger = false, desc = null } = {}) => winRow({
    lead: sign(ico), title, desc, cls: danger ? 'is-danger' : '', onClick: () => { closePopover(); onClick(); },
  });
  const items = [];
  if (ctxSess && typeof actions.openSessionContextPopover === 'function') {
    items.push(item(tr('sysop.ctx_repo_context'), ICO_BOOK_SVG, () => actions.openSessionContextPopover(active.address)));
  }
  if (isAgent) {
    const ov = foldOverride(active);
    items.push(item(
      ov === false ? tr('tabs.menu_back_to_tide') : tr('tabs.menu_keep_awake'),
      ov === false ? MI_REST : MI_AWAKE,
      () => setAwake(active, ov !== false, label),
    ));
  }
  items.push(item(tr('chrome.menu_rename'), ICO_PENCIL_SVG, () => openRenamePopover(active.address)));
  if (typeof actions.parkTab === 'function') {
    items.push(item(tr('tabs.menu_park'), MI_PARK, () => actions.parkTab(active.address), { desc: tr('palette.park_sub') }));
  }
  items.push(item(tr('chrome.menu_close_tab'), ICO_MB_X_SVG, () => requestCloseTab(active.address), { danger: true }));

  const wrap = makeWindow({
    icon: face, title: label, cls: 'ms-actions',
    sub: [cwd, isAgent ? agentLabel(aKind) : 'shell', stateWord(aState)].filter(Boolean).join(' · '),
    body: [
      wtBranch ? winCard(winRow({
        lead: 'branch', title: wtBranch, desc: `→ ${wtBase}`,
        control: winButton(tr('chrome.menu_merge_status'), { onClick: () => { closePopover(); openWorktreePopover(active.address); } }),
      })) : null,
      winCard(...items),
    ],
  });
  if (dom.mobileSessionBtn) dom.mobileSessionBtn.setAttribute('aria-expanded', 'true');
  openPopover(wrap, null, {
    label,
    onClose: () => { if (dom.mobileSessionBtn) dom.mobileSessionBtn.setAttribute('aria-expanded', 'false'); },
  });
}

// a looping animation keeps its phase across redraws (sidebar cards and the running sysop turn are drawn again on events): start it where the clock is
export function phase(el, ms) { if (el) el.style.animationDelay = `-${Date.now() % ms}ms`; return el; }

let lastTabsRenderKey = '';
let lastAgentReg = null;
let lastActiveId = null;
let tabsDrawn = false;
const unseenDone = createUnseenTracker();
function syncUnseenDone() {
  const entries = [];
  for (const t of state.terminals) {
    if (!tabAgentKind(t)) continue;
    entries.push({ address: t.address, axis: axisOf(t) });
  }
  const visible = typeof document === 'undefined' || document.visibilityState !== 'hidden';
  unseenDone.update(entries, { activeId: state.activeId, visible });
}
// What a status tick changes in place, per tab: its message and progress, and the subtitle drawn from them (the full render registers
// one closure per place that shows them; a status tick runs those of the tabs whose status moved)
let statusPatchers = new Map();
let lastStatusKeys = new Map();
function onStatusTick(t, fn) {
  let list = statusPatchers.get(t.address);
  if (!list) statusPatchers.set(t.address, (list = []));
  list.push(fn);
  fn(t);
}
const statusKeyOf = (t) => JSON.stringify([t.status && t.status.msg, t.status && t.status.progress, tabSubtitle(t)]);

// The key of what a full render draws: the tabs, their order, titles, kinds, states, parked sessions and the rest of the lists. The active tab
// (patched: its marker and the bar above the terminal) and each tab's message and progress (patched: statusPatchers) are not in it.
export function tabsRenderKey() {
  return JSON.stringify({
    editingTabId: state.editingTabId,
    mobileSessionsFilter: state.mobileSessionsFilter,
    ctx: typeof actions.getLastCtxTabsKey === 'function' ? actions.getLastCtxTabsKey() : '',
    parked: state.parked,
    pendingWorktrees: state.pendingWorktrees,
    repoStatuses: state.repoStatuses,
    summaries: state.summaries,
    stackLoading: state.stackLoading,
    stuck: state.stuck,
    closeArmed: closeArmedId(),
    worktreeStatuses: wtStatusVersion(),
    unseenDone: unseenDone.list(),
    stuckNoteFor,
    // the user's order and folds (in a fixed key order: the server's copy of the same layout draws nothing again), the tide's level of
    // each card (it changes with the clock), the last answers
    layout: layoutKey(state.layout),
    tide: tideKey(),
    // by state: the section each agent is in (one held under the pointer moves once it leaves) and the closed ones
    sections: groupBy() === 'state' ? [SECTIONS.map(sectionClosed), state.terminals.filter((t) => tabAgentKind(t)).map(sectionNow), workingNow(state.terminals.filter((t) => tabAgentKind(t))).map((t) => t.address)] : null,
    replies: Object.entries(state.replies || {}).map(([a, r]) => [a, r && r.text]),
    asks: state.asks,
    coming: [state.coming.map((c) => c.address), (comingShown() || {}).address || ''],
    leavingSoon: [...state.leavingSoon],
    terminals: state.terminals.map((t) => [
      t.address,
      tabState(t),
      Boolean(t.status && typeof t.status.progress === 'number'),
      t.status && t.status.background,
      t.status && t.status.kind,
      tabTitleParts(t),
      tabAgentKind(t),
      t.labels,
      t.repo,
      terminalRepoGroupInfo(t).key,
    ]),
  });
}

function layoutKey(l) {
  if (!l) return null;
  const sorted = (o) => Object.keys(o || {}).sort().map((k) => [k, o[k]]);
  return [l.groups || [], sorted(l.cards), [...(l.collapsed || [])].sort(), sorted(l.folded), sorted(l.accents), sorted(l.icons), sorted(l.prefs)];
}

function tideKey() {
  const now = tideNow();
  return state.terminals.filter((t) => tabAgentKind(t)).map((t) => `${t.address}:${tideLevel(t, now)}`).join(',');
}
let lastTideKey = '';
let lastAgentsKey = '';

// A redraw of the session lists. Only a change of the tabs, their order, titles, kinds, states or parked sessions (tabsRenderKey) rebuilds them;
// a status tick or another active tab (a switch forces a render) patches the rows in place, so they keep their nodes and the focus.
export function renderTabs(force = false) {
  noteSeen(state.activeId);
  syncUnseenDone();
  if (typeof actions.renderAskBar === 'function') actions.renderAskBar();
  const renderKey = tabsRenderKey();
  if (tabsDrawn && renderKey === lastTabsRenderKey && state.agentReg === lastAgentReg) {
    patchTabs(force);
    return;
  }
  if (tabBarPointerHeld && !force) {
    tabBarRenderDeferred = true;
    return;
  }
  // a name being written keeps its field: what changes meanwhile is drawn when it is done (commitInlineRename and Esc draw)
  if (state.editingTabId && state.terminals.some((t) => t.address === state.editingTabId)
    && document.querySelector(`.inline-rename-input[data-tab="${state.editingTabId}"]`)) return;
  tabBarRenderDeferred = false;
  lastTabsRenderKey = renderKey;
  lastAgentReg = state.agentReg;
  lastActiveId = state.activeId;
  tabsDrawn = true;
  statusPatchers = new Map();
  lastStatusKeys = new Map(state.terminals.map((t) => [t.address, statusKeyOf(t)]));
  const keepFocus = focusKey(document.activeElement);
  const under = rowsUnderPointer();
  // what the tide changed slides into place (a move of the user draws at once)
  const tideNowKey = tideKey();
  const tideMoved = Boolean(lastTideKey && tideNowKey !== lastTideKey);
  // and so do the others when an agent comes or goes, in the list that is on the screen
  const agentsKey = [...state.terminals.filter((t) => tabAgentKind(t)), ...state.coming].map((t) => t.address).join(' ');
  const cameOrWent = Boolean(lastAgentsKey && agentsKey !== lastAgentsKey);
  lastAgentsKey = agentsKey;
  const slide = tideMoved || cameOrWent || isMoving(dom.sidebarAgentsEl) ? listRects(dom.sidebarAgentsEl) : null;
  const drawerSlide = (tideMoved && (drawerOpen() || !drawerBefore)) || ((cameOrWent || isMoving(dom.sessionsSheetBodyEl)) && drawerOpen()) ? listRects(dom.sessionsSheetBodyEl) : null;
  lastTideKey = tideNowKey;
  const tideAt = tideNow();
  if (dom.sidebarTabsEl) dom.sidebarTabsEl.innerHTML = '';
  if (dom.topbarTabsEl) dom.topbarTabsEl.innerHTML = '';
  if (dom.sidebarAgentsEl) dom.sidebarAgentsEl.innerHTML = '';

  const live = new Set(state.terminals.map((t) => t.address));
  forgetWtStatuses(live);
  forgetSaid(new Set([...live, ...[...live].map(cameFrom), ...state.coming.map((c) => c.address)]));
  let agentCount = 0;
  let shellCount = 0;
  const busy = { needs: 0, stuck: 0, working: 0 };
  const repoGroups = [];
  const repoGroupMap = new Map();
  const shellTerms = [];
  // the tabs in the user's order (sidebar-order.js): the agents group by group and card by card, then the shells; Alt+1..9 follow it
  const ordered = orderTabs([...state.terminals, ...state.coming], state.layout, (t) => Boolean(tabAgentKind(t)));
  // by state, the agents go section by section, each in the user's order; those that work by time
  const byState = groupBy() === 'state';
  let atWork = new Map();
  if (byState) {
    const agents = ordered.filter((t) => tabAgentKind(t));
    atWork = new Map(workingNow(agents).map((t, i) => [t.address, i]));
    const since = new Map(agents.map((t) => [t.address, sinceNow(t)]));
    sectionBefore = new Map(agents.map((t) => [t.address, sectionNow(t)]));
    sinceBefore = since;
  }
  const manyProjects = byState && new Set(ordered.filter((t) => tabAgentKind(t)).map((t) => terminalRepoGroupInfo(t).key)).size > 1; // with one, its tile says nothing
  const place = (t) => (byState && sectionBefore.has(t.address) ? SECTIONS.indexOf(sectionBefore.get(t.address)) : SECTIONS.length);
  const shown = byState ? ordered.slice().sort((a, b) => place(a) - place(b) || (atWork.get(a.address) || 0) - (atWork.get(b.address) || 0)) : ordered;
  state.visualOrder = shown.filter((t) => !t.coming).map((t) => t.address);
  const nth = new Map(state.visualOrder.map((a, i) => [a, i]));
  const onStage = state.activeId || (comingShown() || {}).address || '';
  const cardOf = new Map(); // address -> its row in the sidebar
  const attnEntries = [];
  const attnInfo = new Map();

  ordered.forEach((t) => {
    const idx = nth.get(t.address);
    const tState = tabState(t);
    const { title: label } = tabTitleParts(t);
    const agentKind = tabAgentKind(t);
    const iconKind = agentKind || 'shell';
    const isActive = t.address === onStage;

    // 1. Sidebar: zero duplication — agents live in repo-grouped Pixel-Art Agent Cards; plain shells live in Shells list
    if (agentKind && dom.sidebarAgentsEl) {
      agentCount += 1;
      if (tabBusy(tState)) {
        if (tState === 'blocked') busy.needs += 1;
        else if (tabStuck(t)) busy.stuck += 1;
        else busy.working += 1;
      }

      const gInfo = terminalRepoGroupInfo(t);
      let grp = repoGroupMap.get(gInfo.key);
      if (!grp) {
        grp = { ...gInfo, accent: accentOf(gInfo.key, REPO_GROUP_ACCENTS, state.layout), letters: projectLetters(gInfo.name), cards: [], terms: [], docked: [], asleep: 0, activeWorktrees: [], pendingWorktrees: [] };
        repoGroupMap.set(gInfo.key, grp);
        repoGroups.push(grp);
      }
      if (t.labels && t.labels['swarmbox.worktree']) grp.activeWorktrees.push(t);
      grp.terms.push(t);

      const card = document.createElement('div');
      card.className = `agent-card${isActive ? ' active' : ''}`;
      card.setAttribute('role', 'tab');
      card.setAttribute('aria-selected', isActive ? 'true' : 'false');
      markRow(card, t.address, 'card');
      card.dataset.agent = agentKind;
      applyAgentColor(card, agentKind);
      card.dataset.state = tState;
      // its launcher waits for the first context of the repository, or its shell loads the project's environment: STARTING
      const ctxSess = typeof actions.ctxSessionFor === 'function' ? actions.ctxSessionFor(t) : null;
      const stackLoad = (state.stackLoading && state.stackLoading[t.address]) || null;
      const ctxWaiting = Boolean(stackLoad || (ctxSess && ctxSess.waiting));
      const cs = cardStatus(t, tState, ctxWaiting || Boolean(t.coming));
      card.dataset.axis = cs.agent;
      if (cs.work) card.dataset.work = cs.work.key;
      const isUnseen = unseenDone.has(t.address);
      if (isUnseen) card.dataset.unseen = '1';
      if (t.coming) card.dataset.coming = '1';
      if (state.leavingSoon.has(t.address)) card.classList.add('is-leaving');
      const summaryText = tabSummaryText(t);
      // its place in the user's order
      card.dataset.cardKey = cardKey(t);
      card.dataset.cardName = label;
      // the tide: a row, or one that sleeps, dimmed in its place; with the density Focus, a face in its project's dock
      const level = tideOf({ ...tideInput(t, tideAt), axis: cs.agent, unseen: isUnseen });
      const tide = level === 'dock' && (byState || density() !== 'focus') ? 'doze' : level;
      if (tide === 'doze') {
        card.classList.add('is-folded');
        card.dataset.tide = isFolded(t) ? 'user' : 'auto';
      }
      if (tide !== 'card' && !isFolded(t)) grp.asleep += 1;
      if (foldOverride(t) === false) card.dataset.awake = '1';
      if (!isActive) {
        attnEntries.push({ address: t.address, axis: cs.agent, unseen: isUnseen });
        attnInfo.set(t.address, { name: label, repo: gInfo.name, t, kind: agentKind, accent: grp.accent });
      }

      // One line: its agent, small, its name and its state at the end (by state, the tile of its project after the name, and a second
      // line for one that waits). On hover the buttons take the
      // place of the state
      const section = byState ? sectionBefore.get(t.address) : '';
      const tile = manyProjects ? projectTile(grp, t.address) : null;
      const stage = document.createElement('div');
      stage.className = 'pixel-stage';
      stage.setAttribute('aria-hidden', 'true');
      stage.innerHTML = pixelIconHtml(agentKind);
      card.dataset.kindLabel = agentLabel(agentKind);

      const isEditing = state.editingTabId === t.address;
      const cName = document.createElement('div');
      cName.className = `agent-card-name${isEditing ? ' is-editing' : ''}`;
      if (isEditing) {
        const inp = document.createElement('input');
        inp.type = 'text';
        inp.className = 'inline-rename-input';
        inp.dataset.tab = t.address;
        inp.value = label;
        inp.maxLength = 60;
        inp.addEventListener('click', (e) => e.stopPropagation());
        inp.addEventListener('keydown', (e) => {
          e.stopPropagation();
          if (e.key === 'Enter') { e.preventDefault(); commitInlineRename(t.address, inp.value); }
          else if (e.key === 'Escape') {
            e.preventDefault();
            state.editingTabId = null;
            renderTabs();
            if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop();
          }
        });
        inp.addEventListener('blur', () => {
          if (state.editingTabId === t.address) commitInlineRename(t.address, inp.value);
        });
        cName.appendChild(inp);
      } else {
        const nameSpan = document.createElement('span');
        nameSpan.className = 'agent-card-name-text';
        nameSpan.textContent = label;
        cName.appendChild(nameSpan);
        const isAutoNamed = t.labels && t.labels['swarmbox.title_source'] === 'auto';
        cName.title = isAutoNamed
          ? tr('tabs.rename_hint_auto', { name: label })
          : tr('tabs.rename_hint', { name: label });
        cName.addEventListener('dblclick', (e) => {
          e.stopPropagation();
          if (!t.coming) startInlineRename(t.address);
        });
      }

      if (cs.agent === 'working') atWorkOn(stage, agentKind);

      const cRight = document.createElement('div');
      cRight.className = 'agent-card-right';
      const cTopActs = document.createElement('div');
      cTopActs.className = 'agent-card-top-acts';
      const cMore = document.createElement('button');
      cMore.type = 'button';
      cMore.className = 'agent-card-more';
      cMore.title = tr('tabs.session_actions_card');
      cMore.setAttribute('aria-label', tr('tabs.actions_for', { name: label }));
      cMore.innerHTML = ICO_MB_DOTS_SVG;
      cMore.addEventListener('click', (e) => {
        e.stopPropagation();
        if (card.dataset.menuOpen === '1') closeCardMenu();
        else openCardMenu(t, cMore, card);
      });
      const cClose = document.createElement('button');
      cClose.type = 'button';
      cClose.className = 'agent-card-close';
      cClose.title = tr('tabs.close_tab');
      cClose.setAttribute('aria-label', tr('tabs.close_named', { name: label }));
      cClose.innerHTML = ICO_MB_X_SVG;
      wireCloseBtn(cClose, t, label, 'card', card);
      if (!t.coming) cTopActs.append(cMore, cClose); // there is nothing to act on yet

      const cStuck = stuckBadge(t);
      const says = section === 'needs' ? saysEl(t, cs, { isUnseen, stuck: cStuck }) : null;
      if (cStuck) {
        const stuckMin = Math.max(1, Math.floor((Date.now() - (cs.silentSince || Date.now())) / 60000));
        if (!says) { cStuck.textContent = `◷ ${stuckMin}m`; cRight.appendChild(cStuck); }
        cStuck.setAttribute('aria-label', `${tr('tabs.stuck_badge')} ${stuckMin}m`);
      }
      const quiet = section === 'quiet'; // all of them are dimmed there: no sign of the tide
      const axisEl = tide === 'doze' && !isFolded(t) && !quiet ? zzzEl() : axisSignalEl(t, cs, { isUnseen, said: Boolean(says) });
      if (axisEl) axisEl.classList.add('is-hide-hover');
      const left = quiet ? null : fuseOf({ ...tideInput(t, tideAt), axis: cs.agent, unseen: isUnseen });
      if (left !== null && axisEl) axisEl.prepend(fuseEl(t, left));

      // while its launcher waits (its environment, the project's first context), those words are in the place of the state
      if (ctxWaiting) {
        cRight.appendChild(waitEl(stackLoad, ctxSess));
      } else if (axisEl) cRight.appendChild(axisEl);

      const place = placeOfAgent(t);

      let placeWords = place ? place.words : tabFolder(t); // in the words of the line on hover
      let cWork = null;
      if (cs.work) {
        // work that is in its base asks for nothing: only its words on hover say it
        if (cs.work.key === 'merged') placeWords = [placeWords, cs.workTitle].filter(Boolean).join('\n');
        else {
          cWork = workChip(cs, true, true);
          if (!workAtRest(cs, section)) cWork.dataset.hover = '1';
        }
      }
      const cActs = document.createElement('span');
      cActs.className = 'agent-card-acts';
      // the head of the project tells of its context: a card only when its agent waits for it, or began without it
      if (ctxSess && typeof actions.ctxNeedsMark === 'function' && actions.ctxNeedsMark(ctxSess) && typeof actions.makeCtxChip === 'function') {
        cActs.appendChild(actions.makeCtxChip(t, ctxSess, true));
      }
      if (cs.agent === 'stuck') {
        const ask = stuckAskButton(t, label, cs.silentSince, { short: true });
        ask.dataset.place = 'card';
        cActs.appendChild(ask);
      }
      card.append(stage, cName, whereEl(place));
      if (cWork) card.appendChild(cWork);
      if (tile) card.append(tile);
      if (cActs.children.length) card.appendChild(cActs);
      card.append(cRight, cTopActs);
      if (says) { card.append(says.el); card.dataset.says = '1'; }
      if (cStuck) wireStuckBadge(cStuck, t, card, card, 'card');

      let waitBar = null;
      if (ctxWaiting) {
        const bar = waitBar = document.createElement('div');
        bar.className = 'ctx-progress';
        bar.innerHTML = '<i></i>';
        phase(bar.querySelector('i'), 1600);
        card.appendChild(bar);
      }
      if (!isEditing) fadeName('card', t, label, cName.querySelector('.agent-card-name-text'), card.querySelector('.agent-card-where'));
      fadeNew('wait-card', t.address, ctxWaiting, [cRight.lastElementChild, waitBar], { first: false });

      card.addEventListener('contextmenu', (e) => {
        e.preventDefault();
        e.stopPropagation();
        if (isDragging() || t.coming) return; // a long press that became a drag
        openCardMenu(t, { x: e.clientX, y: e.clientY }, card);
      });

      let pFill = null;
      if (tState === 'working' && t.status && typeof t.status.progress === 'number') {
        const pBar = document.createElement('div');
        pBar.className = 'agent-card-bar';
        pFill = document.createElement('i');
        pBar.appendChild(pFill);
        card.appendChild(pBar);
      }
      const pctEl = axisEl ? axisEl.querySelector('.agent-elapsed-pct') : null;
      const tabHint = idx < 9 ? tr('tabs.tab_n', { n: idx + 1 }) : '';
      onStatusTick(t, (nt) => {
        const sentence = cardSentence(label, agentLabel(agentKind), ctxWaiting || t.coming ? tr('tabs.state_starting') : stateBadgeText(tState, nt.status), cs);
        const now = ctxWaiting || cs.agent === 'stuck' ? '' : tabLive(nt);
        const since = ['idle', 'done', 'blocked', 'error'].includes(cs.agent) && (t.status_ms || t.created_ms);
        card.title = [sentence, now, since ? `${cs.agentTitle} · ${ago(since)}` : cs.agentTitle, summaryText, placeWords, tabHint].filter(Boolean).join('\n');
        card.setAttribute('aria-label', place ? `${sentence}, ${place.words}` : sentence);
        if (says) says.tell(nt);
        const pct = nt.status && nt.status.progress;
        if (typeof pct === 'number') {
          if (pctEl) pctEl.textContent = `${pct}%`;
          if (pFill) pFill.style.width = `${Math.max(5, Math.min(100, pct))}%`;
        }
      });

      const activateCard = () => {
        if (typeof actions.exitSysopFocus === 'function') actions.exitSysopFocus();
        if (t.coming) { showComing(t.address); return; }
        // a card kept folded opens again when the user opens its tab
        unfold(t);
        if (state.activeId !== t.address && typeof actions.connectPty === 'function') actions.connectPty(t.address);
        // the user's pick: its terminal takes the keys now, even from the composer, on a new tab too (G67)
        if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop({ user: true });
      };
      // the press keeps the focus on the terminal (the row would take it); the click opens the tab, so a press that drags the card
      // to another place (sidebar-layout.js) opens nothing
      card.addEventListener('mousedown', (e) => {
        if (e.button !== 0 || e.detail > 1) return;
        if (e.target && e.target.closest('button, input')) return;
        e.preventDefault();
      });
      card.addEventListener('click', (e) => {
        if (e.target && e.target.closest('button, input')) return;
        activateCard();
      });
      if (tide === 'dock') grp.docked.push(t);
      else grp.cards.push(card);
      cardOf.set(t.address, card);
    } else {
      shellCount += 1;
      shellTerms.push(t);
      const btn = document.createElement('div');
      btn.className = `tab-item${isActive ? ' active' : ''}${tState === 'blocked' ? ' is-blocked' : ''}${tState === 'working' ? ' is-working' : ''}`;
      btn.setAttribute('role', 'tab');
      btn.setAttribute('aria-selected', isActive ? 'true' : 'false');
      markRow(btn, t.address, 'row');
      const info = document.createElement('div');
      info.className = 'tab-info';
      const titleEl = document.createElement('div');
      titleEl.className = 'tab-title';
      if (state.editingTabId === t.address) {
        const inp = document.createElement('input');
        inp.type = 'text';
        inp.className = 'inline-rename-input';
        inp.dataset.tab = t.address;
        inp.value = label;
        inp.maxLength = 60;
        inp.addEventListener('click', (e) => e.stopPropagation());
        inp.addEventListener('keydown', (e) => {
          e.stopPropagation();
          if (e.key === 'Enter') { e.preventDefault(); commitInlineRename(t.address, inp.value); }
          else if (e.key === 'Escape') {
            e.preventDefault();
            state.editingTabId = null;
            renderTabs();
            if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop();
          }
        });
        inp.addEventListener('blur', () => {
          if (state.editingTabId === t.address) commitInlineRename(t.address, inp.value);
        });
        titleEl.appendChild(inp);
      } else {
        const titleText = document.createElement('span');
        titleText.className = 'tab-title-text';
        titleText.textContent = label;
        titleText.addEventListener('dblclick', (e) => { e.stopPropagation(); startInlineRename(t.address); });
        titleEl.appendChild(titleText);
      }
      const subEl = document.createElement('div');
      subEl.className = 'tab-sub';
      onStatusTick(t, (nt) => { subEl.textContent = tabSubtitle(nt); btn.title = `${label}\n${subEl.textContent}`; });
      info.append(titleEl, subEl);

      const right = document.createElement('div');
      right.className = 'tab-right';
      const closeBtn = document.createElement('button');
      closeBtn.type = 'button';
      closeBtn.className = 'tab-close';
      closeBtn.title = tr('tabs.close_tab');
      closeBtn.setAttribute('aria-label', tr('tabs.close_named', { name: label }));
      closeBtn.innerHTML = ICO_MB_X_SVG;
      wireCloseBtn(closeBtn, t, label, 'row', btn);
      right.append(closeBtn);

      btn.append(makeMiniPixelIcon(iconKind), info, right);
      const activateShellTab = () => {
        if (typeof actions.exitSysopFocus === 'function') actions.exitSysopFocus();
        if (state.activeId !== t.address && typeof actions.connectPty === 'function') actions.connectPty(t.address);
        // the user's pick: its terminal takes the keys now, even from the composer, on a new tab too (G67)
        if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop({ user: true });
      };
      btn.addEventListener('mousedown', (e) => {
        if (e.button !== 0 || e.detail > 1) return;
        if (e.target && e.target.closest('button, input')) return;
        e.preventDefault(); // the press opens the tab and its terminal keeps the focus (the row would take it)
        activateShellTab();
      });
      btn.addEventListener('click', (e) => {
        if (e.target && e.target.closest('button, input')) return;
        activateShellTab();
      });
      if (dom.sidebarTabsEl) dom.sidebarTabsEl.appendChild(btn);
    }

    // 2. Informative Horizontal Topbar Tab (Desktop — auto-shown when sidebar is collapsed via Alt+B)
    if (dom.topbarTabsEl) {
      const tt = document.createElement('div');
      tt.className = `top-tab${isActive ? ' active' : ''}`;
      if (unseenDone.has(t.address)) tt.dataset.unseen = '1';
      tt.setAttribute('role', 'tab');
      tt.setAttribute('aria-selected', isActive ? 'true' : 'false');
      markRow(tt, t.address, 'top');
      const ttCs = agentKind ? cardStatus(t, tState) : null; // one being opened has no sign: it would go at once
      onStatusTick(t, (nt) => {
        tt.title = ttCs
          ? cardSentence(label, agentLabel(agentKind), stateBadgeText(tState, nt.status), ttCs)
          : `${label} — ${tabSubtitle(nt) || stateWord(tState)}`;
        tt.setAttribute('aria-label', tt.title);
      });

      const ttName = document.createElement('span');
      ttName.className = 'top-tab-name';
      ttName.textContent = label;
      fadeName('top', t, label, ttName);
      const ttNum = document.createElement('span');
      ttNum.className = 'top-tab-num';
      ttNum.textContent = idx < 9 ? String(idx + 1) : '';
      const ttClose = document.createElement('button');
      ttClose.type = 'button';
      ttClose.className = 'top-tab-close';
      ttClose.title = tr('tabs.close_tab');
      ttClose.setAttribute('aria-label', tr('tabs.close_named', { name: label }));
      ttClose.textContent = '×';
      wireCloseBtn(ttClose, t, label, 'top', tt);

      tt.append(makeMiniPixelIcon(iconKind), ttName, ttNum);
      // the agent's glyph in its colour (never a colour-only dot), then its work's glyph; the words are in the tab's label
      const ttStuck = ttCs ? stuckBadge(t) : null;
      if (ttStuck) {
        ttStuck.classList.add('top-tab-state');
        ttStuck.dataset.axis = 'stuck';
        ttStuck.textContent = AGENT_GLYPH.stuck;
        tt.appendChild(ttStuck);
        wireStuckBadge(ttStuck, t, tt, null, 'top');
      } else if (ttCs && ttCs.agent !== 'idle') {
        const td = document.createElement('span');
        td.className = 'top-tab-state';
        td.dataset.axis = ttCs.agent;
        td.setAttribute('aria-hidden', 'true');
        td.textContent = AGENT_GLYPH[ttCs.agent];
        if (ttCs.agent === 'working') phase(td, 1400);
        else if (ttCs.agent === 'blocked') phase(td, 950);
        tt.appendChild(td);
      }
      if (ttCs && ttCs.work) {
        const tw = document.createElement('span');
        tw.className = 'top-tab-work';
        tw.dataset.work = ttCs.work.key;
        tw.setAttribute('aria-hidden', 'true');
        tw.textContent = ttCs.work.n > 0 ? `${WORK_GLYPH[ttCs.work.key]}${ttCs.work.n}` : WORK_GLYPH[ttCs.work.key];
        tt.appendChild(tw);
      }
      if (t.coming) { ttClose.disabled = true; ttClose.style.visibility = 'hidden'; } // its room is there from the start
      tt.appendChild(ttClose);
      tt.addEventListener('mousedown', (e) => { if (e.button === 0 && !(e.target && e.target.closest('button'))) e.preventDefault(); });
      tt.addEventListener('click', (e) => {
        if (e.target && e.target.closest('button')) return;
        if (t.coming) { showComing(t.address); return; }
        if (state.activeId !== t.address && typeof actions.connectPty === 'function') actions.connectPty(t.address);
        if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop({ user: true });
      });
      dom.topbarTabsEl.appendChild(tt);
    }
  });

  if (byState && dom.topbarTabsEl) {
    const tabs = new Map([...dom.topbarTabsEl.children].map((x) => [x.dataset.rowFor, x]));
    for (const t of shown) dom.topbarTabsEl.appendChild(tabs.get(t.address));
  }

  if (dom.tabCountEl) dom.tabCountEl.textContent = String(shellCount);

  // 4. The sessions in no tab: interrupted, settled (desktop sidebar + mobile tab strip)
  const { parked } = state;
  for (const { why, list } of parkedGroups(parked)) {
    const at = dom.parkedEls[why];
    if (!at.section || !at.list) continue;
    at.section.classList.toggle('hidden', list.length === 0);
    if (at.count) at.count.textContent = String(list.length);
    at.list.innerHTML = '';
    for (const s of list) {
      const pKind = isAgentId(s.agent) ? s.agent : 'shell';
      const card = document.createElement('div');
      card.className = 'agent-card is-parked';
      card.setAttribute('role', 'button');
      markRow(card, `parked:${s.id}`, 'card');
      card.dataset.agent = pKind;
      applyAgentColor(card, pKind);
      card.title = s.missing_cwd
        ? tr('tabs.dir_missing', { path: s.cwd })
        : tr('tabs.click_to_wake', { title: s.title, agent: s.agent || 'shell' });

      const stage = document.createElement('div');
      stage.className = 'pixel-stage';
      stage.setAttribute('aria-hidden', 'true');
      stage.innerHTML = pixelIconHtml(pKind);
      const nm = document.createElement('div');
      nm.className = 'agent-card-name';
      const nmText = document.createElement('span');
      nmText.className = 'agent-card-name-text';
      nmText.textContent = s.title || shortDisplayPath(s.cwd) || tr('tabs.session');
      nm.appendChild(nmText);
      const right = document.createElement('div');
      right.className = 'agent-card-right';
      const wake = document.createElement('span');
      wake.className = `wake-pill${s.missing_cwd ? ' is-missing' : ''}`;
      wake.textContent = s.missing_cwd ? tr('tabs.missing_dir') : `▶ ${tr('tabs.wake')}`;
      if (s.missing_cwd) wake.title = tr('tabs.state_missing');
      const topActs = document.createElement('div');
      topActs.className = 'agent-card-top-acts';
      const dismissBtn = document.createElement('button');
      dismissBtn.type = 'button';
      dismissBtn.className = 'agent-card-close';
      dismissBtn.dataset.rowClose = '1';
      dismissBtn.title = tr('tabs.dismiss_saved');
      dismissBtn.setAttribute('aria-label', tr('tabs.dismiss_named', { name: s.title || tr('tabs.session') }));
      dismissBtn.innerHTML = ICO_MB_X_SVG;
      dismissBtn.addEventListener('click', (e) => { e.stopPropagation(); forgetSession(s.id); });
      topActs.appendChild(dismissBtn);
      right.append(wake);

      const where = s.worktree && s.worktree.branch ? `${shortDisplayPath(s.cwd)} · ${s.worktree.branch}` : shortDisplayPath(s.cwd);
      card.title = `${card.title}\n${where}`;
      card.append(stage, nm, right, topActs);

      card.addEventListener('click', () => { if (!s.missing_cwd) resumeSession(s.id); });
      at.list.appendChild(card);
    }
  }

  // Pending worktrees pill in sidebar
  if (dom.sidebarPendingWtEl) {
    const pCount = Array.isArray(state.pendingWorktrees) ? state.pendingWorktrees.length : 0;
    dom.sidebarPendingWtEl.classList.toggle('hidden', pCount === 0);
    if (dom.pendingWtCountEl) dom.pendingWtCountEl.textContent = String(pCount);
  }

  if (dom.topbarTabsEl) {
    const tPlus = document.createElement('button');
    tPlus.type = 'button';
    tPlus.className = 'top-tab top-tab-add';
    tPlus.textContent = '+';
    tPlus.title = tr('page.new_shell_title');
    tPlus.setAttribute('aria-label', tr('page.new_shell'));
    tPlus.addEventListener('click', () => {
      if (typeof actions.spawnTab === 'function') actions.spawnTab('shell');
      if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop();
    });
    dom.topbarTabsEl.appendChild(tPlus);
  }

  lastAttention = attentionOf(attnEntries);
  const pWts = Array.isArray(state.pendingWorktrees) ? state.pendingWorktrees : [];
  let places = null;
  if (dom.sidebarAgentsEl && repoGroups.length > 0) {
    for (const grp of repoGroups) {
      if (grp.isGit) {
        grp.pendingWorktrees = pWts.filter((w) =>
          (grp.root && w.repo_root && w.repo_root === grp.root) ||
          (!w.repo_root && w.repo_name && w.repo_name === grp.name),
        );
      }
    }
    places = gitPlaces(repoGroups, pWts);
    for (const grp of repoGroups) grp.git = places.find((x) => x.grp.key === grp.key) || null;
    if (byState) {
      for (const k of SECTIONS) {
        const cards = shown.filter((t) => sectionBefore.get(t.address) === k).map((t) => cardOf.get(t.address));
        if (cards.length) dom.sidebarAgentsEl.appendChild(sectionEl(k, cards));
      }
    } else {
      for (const grp of repoGroups) dom.sidebarAgentsEl.appendChild(projectEl(grp));
      const all = wakeAllEl(repoGroups);
      if (all) dom.sidebarAgentsEl.appendChild(all);
    }
  }

  places = places || gitPlaces(repoGroups, pWts);
  for (const [el, prefix] of [[dom.sidebarInboxEl, ''], [dom.sessionsInboxEl, 'm-']]) {
    if (el) el.replaceChildren(...[gitFootEl(places, el, prefix), inboxEl(lastAttention, attnInfo, el, prefix)].filter(Boolean));
  }

  slideFrom(dom.sidebarAgentsEl, slide);
  if (focusAfterRender) placeGroupFocus();
  const busyText = busyWords(busy);
  if (dom.btnNewAgent) {
    dom.btnNewAgent.classList.remove('hidden');
    dom.btnNewAgent.title = tr('page.new_agent_any_title');
  }
  if (dom.sidebarAgentsSectionEl) {
    dom.sidebarAgentsSectionEl.classList.toggle('is-empty', agentCount === 0);
    dom.sidebarAgentsSectionEl.classList.toggle('hidden', agentCount === 0);
  }
  if (dom.sidebarShellsSectionEl) {
    dom.sidebarShellsSectionEl.classList.toggle('hidden', shellCount === 0 && agentCount === 0);
  }

  // the phone's drawer, and the dot of its menu button
  renderSwitcherCount();
  drawnGroups = repoGroups;
  renderMobileSessions(repoGroups, shellTerms, parked, { tideAt });
  if (drawerOpen()) slideFrom(dom.sessionsSheetBodyEl, drawerSlide);
  else if (drawerSlide && drawerSlide.size) drawerBefore = drawerSlide;

  renderActiveStrip(parked);

  if (dom.stageEmptyEl) {
    if (state.terminals.length + state.coming.length > 0) {
      dom.stageEmptyEl.classList.add('hidden');
      dom.stageEmptyEl.innerHTML = '';
    } else {
      if (typeof actions.syncStageLoader === 'function') actions.syncStageLoader(); // the last terminal may have left it on
      dom.stageEmptyEl.classList.remove('hidden');
      dom.stageEmptyEl.innerHTML = '';
      let stageWhySeq = 0;
      const card = document.createElement('div');
      card.className = 'stage-empty-card';
      const title = document.createElement('div');
      title.className = 'stage-empty-title';
      title.textContent = parked.length > 0 ? tr('tabs.sessions_parked') : tr('tabs.empty_sessions');
      const sub = document.createElement('div');
      sub.className = 'stage-empty-sub';
      sub.textContent = parked.length > 0
        ? tr('tabs.empty_parked_sub')
        : tr('tabs.empty_sub');
      card.append(title, sub);
      if (parked.length > 0) {
        const list = document.createElement('div');
        list.className = 'stage-empty-list';
        for (const s of parked) {
          const pKind = isAgentId(s.agent) ? s.agent : 'shell';
          const row = document.createElement('button');
          row.type = 'button';
          row.className = 'stage-empty-parked';
          // a place and a key, so the focus comes back to it after a redraw (focusKey/restoreFocus)
          row.dataset.rowFor = `parked:${s.id}`;
          row.dataset.place = 'stage';
          // a session whose folder is gone can't wake: it stays focusable and says why, on screen and to a screen reader
          if (s.missing_cwd) row.setAttribute('aria-disabled', 'true');
          const left = document.createElement('span');
          left.className = 'stage-empty-parked-left';
          const meta = document.createElement('span');
          meta.className = 'stage-empty-parked-meta';
          const nm = document.createElement('span');
          nm.className = 'stage-empty-parked-name';
          nm.textContent = s.title || shortDisplayPath(s.cwd) || tr('tabs.session');
          const pt = document.createElement('span');
          pt.className = 'stage-empty-parked-path';
          pt.textContent = `${agentLabel(pKind)} · ${shortDisplayPath(s.cwd)}`;
          meta.append(nm, pt);
          if (s.missing_cwd) {
            const why = document.createElement('span');
            why.className = 'stage-empty-parked-why';
            why.id = `stage-parked-why-${stageWhySeq += 1}`;
            why.textContent = tr('tabs.parked_missing_why', { path: shortDisplayPath(s.cwd) });
            meta.appendChild(why);
            row.setAttribute('aria-describedby', why.id);
          }
          left.append(makeMiniPixelIcon(pKind), meta);
          const pill = document.createElement('span');
          pill.className = `wake-pill${s.missing_cwd ? ' is-missing' : ''}`;
          pill.textContent = s.missing_cwd ? tr('tabs.missing_dir') : `▶ ${tr('tabs.wake')}`;
          row.append(left, pill);
          row.addEventListener('click', () => { if (!s.missing_cwd) resumeSession(s.id); });
          list.appendChild(row);
        }
        card.appendChild(list);
      }
      const actionsEl = document.createElement('div');
      actionsEl.className = 'stage-empty-actions';
      const btnAg = document.createElement('button');
      btnAg.type = 'button';
      btnAg.className = 'stage-empty-btn';
      btnAg.dataset.rowFor = 'new-agent';
      btnAg.dataset.place = 'stage';
      btnAg.textContent = `+ ${tr('page.new_agent')}`;
      btnAg.addEventListener('click', () => openNewAgentPopover());
      const btnSh = document.createElement('button');
      btnSh.type = 'button';
      btnSh.className = 'stage-empty-btn';
      btnSh.dataset.rowFor = 'new-shell';
      btnSh.dataset.place = 'stage';
      btnSh.textContent = `+ ${tr('tabs.new_shell')}`;
      btnSh.addEventListener('click', () => { if (typeof actions.spawnTab === 'function') actions.spawnTab('shell'); });
      actionsEl.append(btnAg, btnSh);
      card.appendChild(actionsEl);
      dom.stageEmptyEl.appendChild(card);
    }
  }

  if (dom.statusbarSummaryEl) {
    const parts = [tr('tabs.n_tabs', { n: state.terminals.length }), tr('tabs.n_agents', { n: agentCount })];
    if (parked.length > 0) parts.push(parkedCount(parked));
    if (busyText) parts.push(busyText);
    dom.statusbarSummaryEl.textContent = parts.join(' · ');
  }
  syncRowStops();
  restoreFocus(keepFocus);
  keepMenuAnchor();
  keepHover(under);
  announceSwitch();
}

// The mobile menu button's attention dot: shown quietly only when another tab asks or has a new unread answer
function renderSwitcherCount() {
  if (!dom.mobileSwitcherCountEl) return;
  const hasBgAttention = state.terminals.some((t) => t.address !== state.activeId && tabState(t) === 'blocked');
  const hasBgUnseen = !hasBgAttention && lastAttention.some((it) => it.kind === 'ready');
  dom.mobileSwitcherCountEl.textContent = '';
  dom.mobileSwitcherCountEl.classList.toggle('hidden', !hasBgAttention && !hasBgUnseen);
  dom.mobileSwitcherCountEl.classList.toggle('has-attention', hasBgAttention);
  dom.mobileSwitcherCountEl.classList.toggle('is-ready', hasBgUnseen);
}

// The place of the active tab, pressed in the bar: its worktree's window, or the git of its project
let drawnGroups = [];
export function openPlace() {
  const active = state.terminals.find((t) => t.address === state.activeId);
  const place = placeOfAgent(active);
  if (!place) return;
  if (place.wt && active.labels && active.labels['swarmbox.worktree']) openWorktreePopover(active.address);
  else openRepoWorktreesPopover(drawnGroups.find((g) => g.terms.includes(active)) || terminalRepoGroupInfo(active));
}

// The bar above the terminal (and the mobile 2-line session header): the active tab's name, agent, subtitle, state and worktree
function renderActiveStrip(parked) {
  const active = state.terminals.find((t) => t.address === state.activeId) || comingShown();
  const termCtxSepEl = document.querySelector('.term-ctx-sep');
  if (dom.btnInterruptEl) {
    const aSt = active ? tabState(active) : 'idle';
    dom.btnInterruptEl.disabled = !active || Boolean(active.coming);
    dom.btnInterruptEl.classList.toggle('is-disabled', !active);
    dom.btnInterruptEl.classList.toggle('is-hot', Boolean(active) && aSt === 'working');
    dom.btnInterruptEl.classList.toggle('is-muted', !active || aSt !== 'working');
  }
  if (active) {
    const aParts = tabTitleParts(active);
    const aState = tabState(active);
    const aKind = tabAgentKind(active) || 'shell';
    // a chat at rest has its state in the badge beside it and nothing else to tell
    const aText = active.kind === 'chat' && ['done', 'idle', 'blocked'].includes(aState) ? '' : tabSubtitle(active);
    const aSub = aText === `✓ ${tr('chrome.st_done')}` ? '' : aText; // done with nothing to say of it: the card says it already
    const aRepo = terminalRepoGroupInfo(active).name || '';
    if (dom.activeDotEl) dom.activeDotEl.dataset.state = aState;
    if (dom.activeNameEl) stageName(dom.activeNameEl, active, aParts.title);
    if (dom.mobileSwitcherIcoEl) {
      dom.mobileSwitcherIcoEl.innerHTML = '';
      dom.mobileSwitcherIcoEl.appendChild(makeMiniPixelIcon(aKind));
    }
    if (dom.activeAgentEl) {
      dom.activeAgentEl.textContent = aParts.pill;
      dom.activeAgentEl.classList.toggle('hidden', !aParts.pill);
    }
    if (termCtxSepEl) termCtxSepEl.classList.toggle('hidden', !aSub);
    if (dom.activeStatusEl) {
      dom.activeStatusEl.textContent = aSub;
      dom.activeStatusEl.classList.toggle('hidden', !aSub);
    }
    if (dom.termCtxIconEl) dom.termCtxIconEl.innerHTML = pixelIconHtml(aKind);
    if (dom.termCtxTitleEl) {
      stageName(dom.termCtxTitleEl, active, aParts.title);
      dom.termCtxTitleEl.title = aParts.pill ? `${aParts.title} · ${agentLabel(aParts.pill)}` : aParts.title;
    }
    if (dom.termCtxRepoEl) {
      dom.termCtxRepoEl.textContent = aRepo;
      dom.termCtxRepoEl.classList.toggle('hidden', !aRepo || aRepo === aParts.title);
    }
    const isLiveWt = Boolean(active.labels && active.labels['swarmbox.worktree'] && (!active.repo || active.repo.is_worktree));
    const aWtBranch = isLiveWt ? (active.labels['swarmbox.branch'] || 'worktree') : '';
    const aPlace = placeOfAgent(active);
    const aCs = tabAgentKind(active) ? cardStatus(active, aState) : null;
    if (dom.mobileActiveStateEl) {
      dom.mobileActiveStateEl.dataset.state = aState;
      dom.mobileActiveStateEl.textContent = active.coming ? tr('tabs.state_starting').toLocaleLowerCase() : tabAgentKind(active) ? stateWord(aState) : 'shell';
    }
    if (dom.mobileSessionSepEl) dom.mobileSessionSepEl.classList.toggle('hidden', !aPlace);
    if (dom.mobileActiveWtEl) {
      dom.mobileActiveWtEl.innerHTML = aPlace ? `${placeSvg(aPlace)}<span>${escHtml(aPlace.wt ? aPlace.branch : tr('tabs.place_main_short'))}</span>` : '';
      dom.mobileActiveWtEl.classList.toggle('hidden', !aPlace);
      dom.mobileActiveWtEl.classList.toggle('is-wt', Boolean(aPlace && aPlace.wt));
    }
    // the button of its place: the main folder, or the worktree, which carries its work's glyph and count; its title says it in words
    const aWork = aWtBranch && aCs && aCs.work ? aCs.work : null;
    const aWorkHtml = aWork
      ? ` <span class="wt-btn-work" data-work="${aWork.key}" aria-hidden="true">${WORK_GLYPH[aWork.key]}${aWork.n > 0 ? aWork.n : ''}</span>`
      : '';
    for (const btn of [dom.topbarWtBtnEl, dom.mobileWtBtnEl]) {
      if (!btn) continue;
      btn.classList.toggle('hidden', !aPlace);
      if (!aPlace) continue;
      btn.dataset.where = aPlace.wt ? 'worktree' : 'main';
      btn.innerHTML = `${placeSvg(aPlace)}<span>${escHtml(aPlace.wt ? aPlace.branch : tr('tabs.place_main'))}${aWorkHtml}</span>`;
      if (aWork) {
        const words = aCs.stepText ? `${aCs.workTitle}. ${tr('tabs.next_label', { step: aCs.stepText })}` : aCs.workTitle;
        btn.title = words;
        btn.setAttribute('aria-label', `${aPlace.words}. ${words}`);
      } else {
        btn.title = aWtBranch ? tr('page.wt_status') : aPlace.words;
        btn.removeAttribute('aria-label');
      }
    }
    if (typeof actions.renderTopbarCtx === 'function') actions.renderTopbarCtx(active);
    if (dom.termCtxStateEl) {
      // at rest there is nothing to say: only what works, waits or went wrong has its word here
      dom.termCtxStateEl.classList.toggle('hidden', ['done', 'idle'].includes(aState) && !(aCs && aCs.agent === 'stuck'));
      dom.termCtxStateEl.dataset.state = aState;
      dom.termCtxStateEl.dataset.axis = aCs ? aCs.agent : '';
      dom.termCtxStateEl.textContent = aCs && aCs.agent === 'stuck' ? tr('chrome.state_stuck') : stateBadgeText(aState, active.status);
      dom.termCtxStateEl.title = aCs ? aCs.agentTitle : '';
    }
  } else {
    const hasParked = parked.length > 0;
    if (dom.activeDotEl) dom.activeDotEl.dataset.state = 'idle';
    if (dom.activeNameEl) dom.activeNameEl.textContent = hasParked ? tr('tabs.sessions_parked') : tr('tabs.no_active_tab');
    if (dom.mobileActiveStateEl) {
      dom.mobileActiveStateEl.dataset.state = 'idle';
      dom.mobileActiveStateEl.textContent = hasParked ? parkedCount(parked) : tr('chrome.st_idle');
    }
    if (dom.mobileSessionSepEl) dom.mobileSessionSepEl.classList.add('hidden');
    if (dom.mobileActiveWtEl) dom.mobileActiveWtEl.classList.add('hidden');
    if (dom.mobileSwitcherIcoEl) dom.mobileSwitcherIcoEl.innerHTML = '';
    if (dom.activeAgentEl) dom.activeAgentEl.classList.add('hidden');
    if (dom.topbarWtBtnEl) dom.topbarWtBtnEl.classList.add('hidden');
    if (dom.mobileWtBtnEl) dom.mobileWtBtnEl.classList.add('hidden');
    if (typeof actions.renderTopbarCtx === 'function') actions.renderTopbarCtx(null);
    if (termCtxSepEl) termCtxSepEl.classList.toggle('hidden', !hasParked);
    if (dom.activeStatusEl) {
      dom.activeStatusEl.textContent = hasParked ? parkedCount(parked) : '';
      dom.activeStatusEl.classList.toggle('hidden', !hasParked);
    }
    if (dom.termCtxIconEl) dom.termCtxIconEl.innerHTML = pixelIconHtml('shell');
    if (dom.termCtxRepoEl) dom.termCtxRepoEl.classList.add('hidden');
    if (dom.termCtxTitleEl) dom.termCtxTitleEl.textContent = hasParked ? tr('tabs.sessions_parked') : tr('tabs.no_active_tab');
    if (dom.termCtxStateEl) {
      dom.termCtxStateEl.dataset.state = 'idle';
      dom.termCtxStateEl.textContent = ''; // how many wait is said beside it (activeStatusEl)
      dom.termCtxStateEl.classList.add('hidden');
    }
  }
}

// What changed since the last full render, when the lists themselves did not: the active tab's marker on every row (no node is
// replaced, so the focus stays), and the message and progress of the tabs whose status moved (their statusPatchers)
function patchTabs(force) {
  const activeChanged = state.activeId !== lastActiveId;
  let statusChanged = false;
  for (const t of state.terminals) {
    const k = statusKeyOf(t);
    if (lastStatusKeys.get(t.address) === k) continue;
    lastStatusKeys.set(t.address, k);
    statusChanged = true;
    for (const fn of statusPatchers.get(t.address) || []) fn(t);
  }
  if (!activeChanged && !statusChanged && !force) return;
  if (activeChanged) {
    lastActiveId = state.activeId;
    for (const scope of [dom.sidebarAgentsEl, dom.sidebarTabsEl, dom.topbarTabsEl, dom.sessionsSheetBodyEl]) {
      if (!scope) continue;
      for (const row of scope.querySelectorAll('[data-row-for]')) {
        if (row.dataset.rowFor.startsWith('parked:')) continue;
        const on = row.dataset.rowFor === (state.activeId || (comingShown() || {}).address);
        row.classList.toggle('active', on);
        row.setAttribute('aria-selected', on ? 'true' : 'false');
      }
    }
    renderSwitcherCount();
    syncRowStops();
  }
  renderActiveStrip(state.parked);
  announceSwitch();
}
