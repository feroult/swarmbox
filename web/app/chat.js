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
import { anyDialog } from './dialog-focus.js';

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
}

function hideChat() {
  if (shown) shown.hide();
  shown = null;
  if (dom.chatViewEl.hidden) return;
  dom.chatViewEl.hidden = true;
  dom.termWrapEl.hidden = false;
  dom.appEl.dataset.view = 'terminal';
}

// The rows of the box changed: what is gone goes, drafts too
function rowsChanged() {
  for (const x of state.terminals) if (x.session) sessionOf.set(x.address, x.session);
  const { sessions } = theFeed().facts;
  for (const [id, p] of panes) if (!sessions.has(id)) { if (p === shown) shown = null; p.dispose(); panes.delete(id); }
  sweepDrafts(new Set(sessions.keys()));
  if (shown) shown.renew();
}

/** Where a session goes on when its tab left the list: from the Chat to a terminal, or back. */
function otherView(address) {
  const session = sessionOf.get(address);
  return (session && (state.terminals.find((x) => x.session === session && x.address !== address) || {}).address) || '';
}

const moving = new Set();       // addresses on their way

/** The same conversation in the other view, on the screen: the Studio follows the one it shows when the list has it (app.js). */
async function move(address, to) {
  if (moving.has(address)) return;
  moving.add(address);
  const there = await tried(() => to(address), 'chat.failed');
  moving.delete(address);
  if (typeof there === 'string' && there && state.activeId !== there) actions.connectPty(there);
}

// The item of a card's menu that takes its conversation to the other view; none for a tab that has only one
function moves(row) {
  const here = isChatAddress(row.address);
  // any terminal of an agent that has a Chat can go there
  if (!here && !(row.agent && chatAgents().some((a) => a.id === row.agent))) return [];
  return [{ label: t(here ? 'chat.as_terminal' : 'chat.as_chat'), view: here ? 'terminal' : 'chat', onClick: () => move(row.address, here ? toTerminal : toChat) }];
}

export function initChat() {
  if (!dom.chatViewEl) return;
  addTabView({
    owns: isChatAddress,
    show: showChat,
    hide: hideChat,
    up: () => Boolean(shown),
    focus: () => { if (shown) shown.composer.focus(); },
    paste: (data) => { if (shown) shown.composer.addPictures(data && data.files); },
    reveal: (prompt) => (shown ? shown.reveal(prompt.id) : false),
    moves,
    rowsChanged,
    follows: otherView,
  });
  let hiddenAt = 0;
  const back = () => { if (shown && hiddenAt && Date.now() - hiddenAt > 4000) shown.revive(); hiddenAt = 0; };
  document.addEventListener('visibilitychange', () => { if (document.hidden) hiddenAt = Date.now(); else back(); });
  // back in the window (an Alt+Tab): the keys are the chat's, though a click had left them on the conversation or on a button. Not from
  // a field, a row of the list, a frame, a question of the agent, a menu or a window over the page
  window.addEventListener('focus', () => {
    const at = document.activeElement;
    if (!shown || matchMedia('(pointer: coarse)').matches || anyDialog()) return;
    if (at && at.closest('input, textarea, select, iframe, [contenteditable="true"], [data-row-for], .repo-group-fold, .c-asks, .c-pop, .card-ctx-menu, [role="dialog"]')) return;
    actions.focusTerminalIfDesktop();
  });
  // The light over what runs is one for the whole page: hidden and shown again (another tab and back) it would begin again, each line at a
  // time of its own. Its delay is minus the moment it was made (chat-cards.js), so it counts from the page's beginning
  document.addEventListener('animationstart', (e) => {
    if (e.animationName !== 'c-shine') return;
    for (const a of e.target.getAnimations()) if (a.animationName === 'c-shine') a.startTime = -a.effect.getTiming().delay;
  });
  window.addEventListener('online', () => { if (shown) shown.revive(); });
}
