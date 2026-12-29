// The Chat in the Studio (docs/chat-mode.md, "The page"): a conversation in the place of the terminal, when the tab shown is a chat
// (its address is `cN` and its row's `kind` is "chat"). Each chat that was opened keeps its page, its scroll and what is being written,
// as a terminal keeps its pane; the connection of one is open only while it is shown. The Studio reaches it through tab-views.js.
import { state, dom, actions } from './state.js';
import { t, errorText } from './i18n.js';
import { boxFetch } from './box-call.js';
import { showTermToast } from './ui-chrome.js';
import { addTabView } from './tab-views.js';
import { chatAgents, knownChatAgents } from './chat-agents.js';
import { sweepDrafts } from './chat-composer.js';
import { createPane } from './chat-pane.js';

const PANES = 6;                // chats kept as they were left

const panes = new Map();        // address -> its pane
let shown = null;

const isChatAddress = (address) => /^c\d+$/.test(address || '');

function showChat(address) {
  let pane = panes.get(address);
  if (shown && shown !== pane) shown.hide();
  if (!pane) {
    pane = createPane(address, { openTerminal: () => openTerminal(address) });
    dom.chatViewEl.append(pane.root);
  }
  panes.delete(address);
  panes.set(address, pane); // the newest last
  for (const [a, p] of panes) { if (panes.size <= PANES) break; if (p !== pane) { p.dispose(); panes.delete(a); } }
  shown = pane;
  dom.chatViewEl.hidden = false;
  dom.termWrapEl.hidden = true;
  dom.appEl.dataset.view = 'chat';
  state.ptyConnected = true; // no terminal is waited for: a chat says itself when its connection is lost
  pane.show();
  syncChatButton();
}

function hideChat() {
  if (shown) shown.hide();
  shown = null;
  if (dom.chatViewEl.hidden) { syncChatButton(); return; }
  dom.chatViewEl.hidden = true;
  dom.termWrapEl.hidden = false;
  dom.appEl.dataset.view = 'terminal';
  syncChatButton();
}

// The rows of the box changed: what is gone goes, drafts too
function rowsChanged() {
  if (!state.chatOn) { syncChatButton(); return; } // the engine is away: its chats are not gone, and the one shown says it is reconnecting
  const live = new Set(state.terminals.map((x) => x.address));
  for (const x of state.terminals) if (x.labels && x.labels['swarmbox.chat']) live.add(x.labels['swarmbox.chat']);
  for (const [a, p] of panes) if (!live.has(a)) { if (p === shown) shown = null; p.dispose(); panes.delete(a); }
  sweepDrafts(live);
  syncChatButton();
}

// The other view of a tab that is no longer there: a chat that went to a terminal, or the terminal it came back from
function otherView(address) {
  if (isChatAddress(address)) return (state.terminals.find((x) => x.labels && x.labels['swarmbox.chat'] === address) || {}).address || '';
  const chat = lastOf.get(address);
  return chat && state.terminals.some((x) => x.address === chat) ? chat : '';
}
const lastOf = new Map(); // a terminal's address -> the chat it is

// A terminal of an agent with a Chat goes on in it, with its conversation
async function adopt(row) {
  dom.btnChatPlace.disabled = true;
  try {
    const argv = (row.foreground && row.foreground.argv) || [];
    const r = await boxFetch('/api/chat/chats/adopt', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ tab: row.address, argv, created: row.created_ms }) });
    const d = await r.json().catch(() => ({}));
    if (!r.ok) { showTermToast(errorText(d, t('chat.failed')), 'error', 6000); return; }
    lastOf.set(row.address, d.id); // the Studio goes there when the list has it (app.js, otherView)
    if (state.terminals.some((x) => x.address === d.id)) actions.connectPty(d.id);
  } catch (_) {
    showTermToast(t('chat.failed'), 'error', 6000);
  } finally { dom.btnChatPlace.disabled = false; }
}

async function move(address, what) {
  dom.btnChatPlace.disabled = true;
  try {
    const r = await boxFetch(`/api/chat/chats/${address}/${what}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' });
    const d = await r.json().catch(() => ({}));
    if (!r.ok) { showTermToast(errorText(d, t('chat.failed')), 'error', 6000); return; }
    // its other view may be listed already; else the Studio goes there when it is (app.js, otherView)
    const to = what === 'chat' ? address : d.tab;
    if (to && state.terminals.some((x) => x.address === to)) actions.connectPty(to);
  } catch (_) {
    showTermToast(t('chat.failed'), 'error', 6000);
  } finally { dom.btnChatPlace.disabled = false; }
}
const openTerminal = (address) => move(address, 'terminal');

// The button of the top bar: "Terminal" over a chat, "Chat" over the terminal of one
function syncChatButton() {
  const b = dom.btnChatPlace;
  if (!b) return;
  for (const x of state.terminals) if (x.labels && x.labels['swarmbox.chat']) lastOf.set(x.address, x.labels['swarmbox.chat']);
  const row = state.terminals.find((x) => x.address === state.activeId);
  const chat = row && row.labels && row.labels['swarmbox.chat'];
  const here = isChatAddress(state.activeId);
  // any terminal of an agent that has a Chat can go there
  const kind = row && !here && row.labels && row.labels['swarmbox.agent'];
  const known = knownChatAgents();
  if (kind && !known) chatAgents().then((l) => { if (l.length) syncChatButton(); });
  b.hidden = !(here || chat || (state.chatOn && kind && (known || []).some((a) => a.id === kind)));
  if (b.hidden) return;
  const words = t(here ? 'chat.open_terminal' : 'chat.back_to_chat');
  b.dataset.to = here ? 'terminal' : 'chat';
  b.title = t(here ? 'chat.open_terminal_title' : 'chat.back_to_chat_title');
  b.setAttribute('aria-label', words);
  b.lastElementChild.textContent = t(here ? 'chat.view_terminal' : 'chat.view_chat');
}

export function initChat() {
  if (!dom.btnChatPlace) return;
  addTabView({
    owns: isChatAddress,
    show: showChat,
    hide: hideChat,
    up: () => Boolean(shown),
    focus: () => { if (shown) shown.composer.focus(); },
    paste: (data) => { if (shown) shown.composer.addPictures(data && data.files); },
    reveal: (prompt) => (shown ? shown.reveal(prompt.id) : false),
    away: () => !state.chatOn,
    rowsChanged,
    follows: otherView,
  });
  dom.btnChatPlace.addEventListener('click', () => {
    if (isChatAddress(state.activeId)) { openTerminal(state.activeId); return; }
    const chat = lastOf.get(state.activeId);
    if (chat && state.terminals.some((x) => x.address === state.activeId && x.labels && x.labels['swarmbox.chat'])) { move(chat, 'chat'); return; }
    const row = state.terminals.find((x) => x.address === state.activeId);
    if (row) adopt(row);
  });
  let hiddenAt = 0;
  const back = () => { if (shown && hiddenAt && Date.now() - hiddenAt > 4000) shown.revive(); hiddenAt = 0; };
  document.addEventListener('visibilitychange', () => { if (document.hidden) hiddenAt = Date.now(); else back(); });
  // back in the window with nothing focused (an Alt+Tab, a panel that closed): the keys are the chat's
  window.addEventListener('focus', () => {
    if (shown && (!document.activeElement || document.activeElement === document.body) && !matchMedia('(pointer: coarse)').matches) shown.composer.focus();
  });
  window.addEventListener('online', () => { if (shown) shown.revive(); });
}
