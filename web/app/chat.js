// The Chat in the Studio (box/docs/chat-mode.md, "The page"): a conversation in the place of the terminal, when the tab shown is a chat
// (its address is `cN`). Each chat that was opened keeps its page, its scroll and what is being written,
// as a terminal keeps its pane; the connection of one is open only while it is shown. The Studio reaches it through tab-views.js.
import { state, dom, actions } from './state.js';
import { t } from './i18n.js';
import { sessionAt, toChat, toTerminal } from './box-tabs.js';
import { theFeed } from './feed.js';
import { tried } from './ui-chrome.js';
import { addTabView } from './tab-views.js';
import { chatAgents } from './chat-agents.js';
import { sweepDrafts } from './chat-composer.js';
import { createPane } from './chat-pane.js';

const PANES = 6;                // chats kept as they were left

const panes = new Map();        // session -> its pane
const sessionOf = new Map();    // address -> the session last seen there
let shown = null;

const isChatAddress = (address) => /^c\d+$/.test(address || '');

function showChat(address) {
  const session = sessionAt(address) || sessionOf.get(address);
  let pane = panes.get(session);
  if (shown && shown !== pane) shown.hide();
  if (!pane) {
    pane = createPane(session, { openTerminal: () => move(state.activeId, toTerminal) });
    dom.chatViewEl.append(pane.root);
  }
  panes.delete(session);
  panes.set(session, pane); // the newest last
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
  for (const x of state.terminals) if (x.session) sessionOf.set(x.address, x.session);
  const { sessions } = theFeed().facts;
  for (const [id, p] of panes) if (!sessions.has(id)) { if (p === shown) shown = null; p.dispose(); panes.delete(id); }
  sweepDrafts(new Set(sessions.keys()));
  if (shown) shown.renew();
  syncChatButton();
}

/** Where a session goes on when its tab left the list: from the Chat to a terminal, or back. */
function otherView(address) {
  const session = sessionOf.get(address);
  return (session && (state.terminals.find((x) => x.session === session && x.address !== address) || {}).address) || '';
}

/** The same conversation in the other view; the Studio follows it when the list has it (app.js, otherView). */
async function move(address, to) {
  dom.btnChatPlace.disabled = true;
  const there = await tried(() => to(address), 'chat.failed');
  dom.btnChatPlace.disabled = false;
  if (typeof there === 'string' && there && state.activeId !== there) actions.connectPty(there);
}

// The button of the top bar: "Terminal" over a chat, "Chat" over the terminal of one
function syncChatButton() {
  const b = dom.btnChatPlace;
  if (!b) return;
  const row = state.terminals.find((x) => x.address === state.activeId);
  const here = isChatAddress(state.activeId);
  // any terminal of an agent that has a Chat can go there
  b.hidden = !here && !(row && row.agent && chatAgents().some((a) => a.id === row.agent));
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
    rowsChanged,
    follows: otherView,
  });
  dom.btnChatPlace.addEventListener('click', () => {
    if (state.activeId) move(state.activeId, isChatAddress(state.activeId) ? toTerminal : toChat);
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
