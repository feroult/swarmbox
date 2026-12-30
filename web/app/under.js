// The folder of the tab shown, two clicks away in the top bar: its files in the viewer, and a shell in it, in a panel under the
// conversation (box/docs/web-terminal.md, "A shell under the agent"). The shell is a session of the box as any other: it has its row
// in the sidebar, and hiding the panel leaves it running. Each agent has its own, found again by its session. A phone has no room
// for two, so there the shell opens as a tab.
import { state, dom, actions } from './state.js';
import { t } from './i18n.js';
import { bringForward, openTab } from './box-tabs.js';
import { openFilePreview } from './file-preview.js';
import { shortDisplayPath } from './icons.js';
import { tried } from './ui-chrome.js';
import { showUnder } from './terminal.js';

const KEY = 'swarmbox.under';          // { session of the agent: { shell: its session, open } }, the newest last
const HEIGHT_KEY = 'swarmbox.under-height';
const KEPT = 40;
const STEP = 24;

let shells = {};
let opening = false;
let focusNext = '';                    // the shell just asked for: the keys go to it once it is there

const wide = () => window.innerWidth > 860;
const rowAt = (address) => state.terminals.find((x) => x.address === address);
const shellOf = (row) => { const own = shells[row.session]; return own && state.terminals.find((x) => x.session === own.shell); };
// a shell's folder is where it is now; an agent's is its own, whatever its command runs in
const folderOf = (row) => (!row.agent && row.foreground && row.foreground.cwd) || row.cwd || '';

function keep(row, shell, open) {
  delete shells[row.session];
  shells[row.session] = { shell, open };
  for (const id of Object.keys(shells).slice(0, -KEPT)) delete shells[id];
  try { localStorage.setItem(KEY, JSON.stringify(shells)); } catch (_) { /* a private window */ }
}

/** A shell is on its way to the panel: the page does not follow the box to it. */
export const underOpening = () => opening;

/** The panel and the buttons of the tab shown: at every tab shown, and when the list of them is new. */
export function syncUnder() {
  if (!dom.underEl) return;
  const row = rowAt(state.activeId);
  const shell = row && row.agent && wide() && shells[row.session] && shells[row.session].open ? shellOf(row) : null;
  showUnder(shell ? shell.address : '');
  if (shell) document.getElementById('under-place').textContent = shortDisplayPath(folderOf(shell));
  dom.btnFilesEl.hidden = !row || !folderOf(row);
  dom.btnUnderEl.hidden = !row || !row.agent;
  dom.btnUnderEl.setAttribute('aria-pressed', String(Boolean(shell)));
  if (shell && focusNext === shell.address) {
    focusNext = '';
    state.tabSessions.get(shell.address).term.focus();
  }
}

async function openUnder(row) {
  if (opening) return;
  let shell = shellOf(row);
  if (!shell) {
    opening = true;
    const tab = await tried(() => openTab({ kind: 'shell', cwd: folderOf(row) }), 'chrome.spawn_failed', 8000);
    // the box puts a new tab in front of all: the agent stays there, on this page and on the next one that opens
    if (tab && tab.address && wide() && state.activeId === row.address) await bringForward(row.address).catch(() => {});
    state.lastLocalTabSwitchMs = Date.now();
    opening = false;
    if (!tab || !tab.address) return;
    shell = { address: tab.address, session: tab.session.id };
  }
  keep(row, shell.session, true);
  if (!wide()) { actions.connectPty(shell.address); return; }
  focusNext = shell.address;
  syncUnder();
}

function hideUnder() {
  const row = rowAt(state.activeId);
  if (!row || !shells[row.session]) return;
  keep(row, shells[row.session].shell, false);
  syncUnder();
  actions.focusTerminalIfDesktop({ user: true });
}

export function toggleUnder() {
  const row = rowAt(state.activeId);
  if (!row || !row.agent) return;
  if (state.underId) hideUnder(); else openUnder(row);
}

export function openFilesHere(row = rowAt(state.activeId)) {
  if (row && folderOf(row)) openFilePreview(folderOf(row));
}

// the sign a button of the top bar has, for the same thing in a menu
const iconOf = (btn) => { const svg = btn.querySelector('svg').cloneNode(true); svg.setAttribute('width', '11'); svg.setAttribute('height', '11'); return svg; };

/** The items of a card's menu for its folder. */
export function folderItems(row) {
  if (!folderOf(row)) return [];
  const items = [{ label: t('page.files_here'), ico: iconOf(dom.btnFilesEl), onClick: () => openFilesHere(row) }];
  if (row.agent) {
    items.push({ label: t('page.under'), ico: iconOf(dom.btnUnderEl), onClick: () => { if (wide() && state.activeId !== row.address) actions.connectPty(row.address); openUnder(row); } });
  }
  return items;
}

function setHeight(px) {
  const all = dom.underEl.parentElement.clientHeight || 1;
  const part = `${Math.round(Math.min(75, Math.max(12, (px / all) * 100)))}%`;
  dom.underEl.style.setProperty('--under-h', part);
  return part;
}
const saveHeight = (part) => { try { localStorage.setItem(HEIGHT_KEY, part); } catch (_) { /* a private window */ } };

export function initUnder() {
  if (!dom.underEl) return;
  try {
    shells = JSON.parse(localStorage.getItem(KEY)) || {};
    const part = localStorage.getItem(HEIGHT_KEY);
    if (/^\d+%$/.test(part || '')) dom.underEl.style.setProperty('--under-h', part);
  } catch (_) { shells = {}; }
  dom.btnFilesEl.addEventListener('click', () => openFilesHere());
  dom.btnUnderEl.addEventListener('click', toggleUnder);
  document.getElementById('btn-under-close').addEventListener('click', hideUnder);
  document.getElementById('btn-under-tab').addEventListener('click', () => {
    const address = state.underId;
    hideUnder();
    actions.connectPty(address);
  });
  window.addEventListener('resize', syncUnder);

  const edge = document.getElementById('under-edge');
  let part = '';
  edge.addEventListener('pointerdown', (e) => {
    if (e.button) return;
    e.preventDefault();
    edge.setPointerCapture(e.pointerId);
    dom.underEl.dataset.dragging = '1'; // the terminals take their size once, at the end
  });
  edge.addEventListener('pointermove', (e) => {
    if (dom.underEl.dataset.dragging === '1') part = setHeight(dom.underEl.getBoundingClientRect().bottom - e.clientY);
  });
  const end = () => {
    if (dom.underEl.dataset.dragging !== '1') return;
    delete dom.underEl.dataset.dragging;
    if (part) saveHeight(part);
    actions.scheduleFit();
  };
  edge.addEventListener('pointerup', end);
  edge.addEventListener('pointercancel', end);
  edge.addEventListener('keydown', (e) => {
    if (e.key !== 'ArrowUp' && e.key !== 'ArrowDown') return;
    e.preventDefault();
    saveHeight(setHeight(dom.underEl.offsetHeight + (e.key === 'ArrowUp' ? STEP : -STEP)));
  });
}
