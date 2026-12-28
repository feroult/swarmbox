// Sysop chat panel: approval & question cards, notifications, tab-ref chips, markdown reply renderer, live goal streaming, feed, queue, and status strip.

import { state, dom, actions, applyAgentColor } from './state.js';
import { ICO_CLOCK_SVG, ICO_BOLT_SVG, ICO_BELL_SVG, tabDisplayName, tabAgentKind, pixelIconHtml, makeMiniPixelIcon } from './icons.js';
import { showTermToast } from './ui-chrome.js';
import { boxFetch } from './box-call.js';
import { phase, fmtAgo, fmtClock, syncContext } from './sysop-context.js';
import { showSysopEvents, renderEvents, stoppedWords, resumeButton, refusalWords, notifyWords } from './sysop-events.js';
import { aboutLine, failCause as causeOf, failSentence as causeSentence, failShort } from './sysop-mission.js';
import { t, has, errorText, locale } from './i18n.js';
import { sysopPanelState, pickPlaceholder, fitsOneLine, fitWhole, DOWN_PANELS } from './sysop-layout.js';
import { syncSysopConnect } from './sysop-connect.js';
import { loadBoxConfig } from './settings.js';
import { autonomyWord, getActiveSessionId, projectSysopSession, renderSysopSessions, sessionDisplayName } from './sysop-sessions.js';
import { glyph, setExpanded } from './disclosure.js';
import { typingTab, followPrompt } from './sysop-follow.js';

const requestFitAndResize = () => {
  requestAnimationFrame(() => {
    if (typeof actions.fitAndResize === 'function') actions.fitAndResize();
  });
};

// ---- What a screen reader hears of the panel: one polite region (#sysop-live), each message once
export function announce(text) {
  const el = typeof document !== 'undefined' ? document.getElementById('sysop-live') : null;
  if (!el || !text) return;
  el.textContent = '';
  setTimeout(() => { el.textContent = String(text); }, 60);    // emptied first: the same words twice are heard twice
}
const focusInPanel = () => {
  const panel = document.getElementById('sysop-panel');
  return Boolean(panel && document.activeElement && document.activeElement !== document.body && panel.contains(document.activeElement));
};

// ---- Keeping your place across a rebuild: the control that has the focus, said as its turn (goal id) and its role (data-focus) or
// its place among the controls of that turn, found again in what was drawn in its place
const FOCUSABLE = 'button, [tabindex="0"], a[href], input, textarea';
export function focusSpot(root) {
  const el = document.activeElement;
  if (!root || !el || el === document.body || !root.contains(el)) return null;
  const turn = el.closest('.turn');
  const scope = turn || root;
  return { el, gid: turn ? turn.dataset.gid || '' : '', role: el.dataset.focus || '', index: Array.from(scope.querySelectorAll(FOCUSABLE)).indexOf(el) };
}
export function restoreFocus(root, spot) {
  if (!spot) return;
  if (spot.el.isConnected) {
    // a control kept across the rebuild (the approval card is moved, not drawn again)
    if (document.activeElement !== spot.el) spot.el.focus({ preventScroll: true });
    return;
  }
  const scope = spot.gid ? Array.from(root.querySelectorAll('.turn')).find((el) => el.dataset.gid === spot.gid) : root;
  if (!scope) return;
  const all = Array.from(scope.querySelectorAll(FOCUSABLE));
  const found = spot.role ? all.find((el) => el.dataset.focus === spot.role) : all[spot.index];
  if (found) found.focus({ preventScroll: true });
}

// ---- The words of a step: `act` ({fn, args}, callAct of sysop-store.mjs) in the interface's language, what it did (the list of a turn)
// or, with `live`, what it is doing. Empty for a step the page has no words for (the server's English label is shown then).
export function actWords(act, live = false) {
  if (!act || typeof act.fn !== 'string' || !act.fn) return '';
  const a = act.args && typeof act.args === 'object' ? act.args : {};
  const vars = { tab: '', name: '', title: '', id: '', action: '', target: '', command: '', text: '', until: '', path: '', fn: act.fn, ...a };
  const say = (k, more = {}) => {
    const key = live ? `sysop.act_live_${k}` : `sysop.act_${k}`;
    return has(key) ? t(key, { ...vars, ...more }).trim() : '';
  };
  const tab = a.tab || '';
  switch (act.fn) {
    case 'box_state': return say(a.section === 'system' ? 'box_state_system' : 'box_state');
    case 'read_tab':
    case 'read_agent_activity': return say(tab ? act.fn : `${act.fn}_active`);
    case 'read_file': return say(a.path ? 'read_file' : 'read_file_any', { path: live ? String(a.path || '').slice(0, 48) : a.path });
    case 'box_info': return say('box_info');
    case 'tab': {
      const verb = a.action || '';
      if (verb === 'open') return say(a.worktree && !live ? 'tab_open_worktree' : 'tab_open', { name: a.name || a.agent || a.repo || 'shell' });
      if (verb === 'focus' || verb === 'rename' || verb === 'close') return say(tab ? `tab_${verb}` : `tab_${verb}_any`);
      if (verb === 'wake') return say('tab_wake', { name: a.pin_id || a.name || '' });
      return say('tab_other');
    }
    case 'worktree': return say(a.target || tab ? 'worktree' : 'worktree_any', { action: a.action || 'status', target: a.target || tab });
    case 'run': return live ? say(tab ? 'run' : 'run_any', { command: String(a.command || '').slice(0, 48) }) : say('run');
    case 'input': return live ? say(tab ? 'input' : 'input_any') : say('input');
    case 'wait': return say(a.until ? (tab ? 'wait_until' : 'wait_until_any') : (tab ? 'wait' : 'wait_any'));
    case 'say':
    case 'done': return live ? '' : say(act.fn);
    case 'schedule':
    case 'trigger':
    case 'note': return live ? say(act.fn) : say(`${act.fn}_${a.action || ''}`);
    case 'notify':
    case 'ask': return live ? say(act.fn) : say(a.text ? act.fn : `${act.fn}_any`);
    case 'answer': return say('answer');
    default: return live ? '' : say('other');
  }
}
// the live words of a turn from the snapshot (its last call), the server's English when the page has none
// the step a running turn is on, in the page's language: the store's "Thinking…" (no step yet) is its English placeholder
const liveActionOf = (turn) => {
  if (!turn) return '';
  const a = String(turn.live_action || '');
  return actWords(turn.live_act, true) || (a === 'Thinking…' ? t('sysop.live_thinking') : a);
};

export function stopCountdownTimer() {
  if (state.countdownTimer) {
    clearInterval(state.countdownTimer);
    state.countdownTimer = null;
  }
}

let shownApprovalId = null;
export function renderApprovalCard(sysop) {
  stopCountdownTimer();
  const pending = sysop && sysop.pending;

  if (pending) {
    const isVeto = pending.mode === 'veto';
    const fresh = shownApprovalId !== (pending.id || '');
    shownApprovalId = pending.id || '';
    state.currentApproval = { id: pending.id || '', kind: 'sysop', deadline: pending.deadline };
    dom.approvalCardEl.classList.remove('hidden');
    dom.mobileApprovalEl.classList.remove('hidden');
    const badge = isVeto ? t('sysop.approval_sending') : t('sysop.approval_confirm');
    dom.approvalBadgeEl.textContent = badge;
    dom.mobileApprovalBadgeEl.textContent = badge;
    const pendingTabObj = pending.tab ? state.terminals.find((t) => t.address === pending.tab) : null;
    dom.approvalTabEl.textContent = pendingTabObj ? tabDisplayName(pendingTabObj) : (pending.label || pending.tab || 'sysop');
    dom.approvalTextEl.textContent = pending.text || t('sysop.approval_pending');
    dom.mobileApprovalMsgEl.textContent = pending.text || t('sysop.approval_pending');

    if (pending.deadline) {
      const rem = Math.max(0, pending.deadline - Date.now() / 1000);
      const total = Math.max(rem, 4);
      dom.approvalBarEl.classList.remove('hidden');
      const tick = () => {
        const left = Math.max(0, pending.deadline - Date.now() / 1000);
        dom.approvalBarFillEl.style.width = `${Math.min(100, (left / total) * 100)}%`;
        if (left <= 0) stopCountdownTimer();
      };
      tick();
      state.countdownTimer = setInterval(tick, 150);
    } else {
      dom.approvalBarEl.classList.add('hidden');
    }

    if (fresh) {
      // a new card: where you are in the panel, its first choice takes the focus; elsewhere, it is read to you
      const allow = document.getElementById('btn-allow');
      if (allow && focusInPanel()) requestAnimationFrame(() => allow.focus({ preventScroll: true }));
      else announce(t('sysop.say_approval', { text: pending.text || t('sysop.approval_pending') }));
    }
    requestFitAndResize();
    return;
  }
  shownApprovalId = null;

  const wasVisible = !dom.mobileApprovalEl.classList.contains('hidden');
  state.currentApproval = null;
  dom.approvalCardEl.classList.add('hidden');
  dom.mobileApprovalEl.classList.add('hidden');
  dom.approvalBarEl.classList.add('hidden');
  if (wasVisible) requestFitAndResize();
}

// ---- A question of the Sysop (its brain's `ask`, docs/sysop-design.md, "Steering"): a button per option, or an answer of your own
let shownQuestionId = '';
let questionTimer = null;

export function renderQuestionCard(sysop) {
  if (!dom.questionCardEl) return;
  const q = sysop && sysop.question;
  if (!q) {
    if (shownQuestionId) {
      shownQuestionId = '';
      dom.questionCardEl.classList.add('hidden');
      clearInterval(questionTimer);
      requestFitAndResize();
    }
    return;
  }
  if (q.id === shownQuestionId && !dom.questionCardEl.classList.contains('hidden')) return;
  shownQuestionId = q.id;
  dom.questionTextEl.textContent = q.question;
  dom.questionOptionsEl.innerHTML = '';
  for (const opt of q.options || []) {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = 'question-opt';
    b.textContent = opt;
    b.addEventListener('click', () => sendAnswer(q.id, opt));
    dom.questionOptionsEl.appendChild(b);
  }
  dom.questionOptionsEl.classList.toggle('hidden', !(q.options || []).length);
  dom.questionInputEl.value = '';
  const wasInPanel = focusInPanel();
  dom.questionCardEl.classList.remove('hidden');
  clearInterval(questionTimer);
  // the countdown is not a live region (it changes every second): what is left is read at 60 s and at 10 s
  const said = new Set();
  const tick = () => {
    const left = Math.max(0, Math.round(q.deadline - Date.now() / 1000));
    dom.questionLeftEl.textContent = left > 90 ? t('sysop.question_left_min', { n: Math.ceil(left / 60) }) : t('sysop.question_left_secs', { n: left });
    for (const mark of [60, 10]) {
      if (left <= mark && left > 0 && !said.has(mark)) {
        said.add(mark);
        if (left > mark - 5) announce(t('sysop.question_left_secs', { n: mark }));
      }
    }
    if (left <= 0) clearInterval(questionTimer);
  };
  for (const mark of [60, 10]) if (q.deadline - Date.now() / 1000 < mark) said.add(mark);   // a card that comes late says neither again
  tick();
  questionTimer = setInterval(tick, 1000);
  if (typeof actions.isMobileLayout === 'function' && actions.isMobileLayout()) {
    if (typeof actions.setMobileSysop === 'function') actions.setMobileSysop(true);
  }
  // where you are in the panel, the first answer takes the focus; elsewhere, the question is read to you
  const first = dom.questionOptionsEl.querySelector('button') || dom.questionInputEl;
  if (wasInPanel && first) requestAnimationFrame(() => first.focus({ preventScroll: true }));
  else announce(t('sysop.say_question', { text: q.question }));
  requestFitAndResize();
}

export async function sendAnswer(id, text) {
  const answer = String(text || '').trim();
  if (!answer) return;
  const r = await boxFetch('/api/sysop/answer', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ id, answer, session: getActiveSessionId() }) });
  if (!r.ok) {
    const data = await r.json().catch(() => ({}));
    showTermToast(errorText(data, t('sysop.answer_not_waiting')), 'error', 4000);
    return;
  }
  dom.questionCardEl.classList.add('hidden');
  shownQuestionId = id;      // hidden until the snapshot drops it (or a new question comes)
  clearInterval(questionTimer);
  requestFitAndResize();
}

// ---- Notifications of the Sysop (its brain's `notify`): a toast in every open Web Studio, and the browser's notification when it is allowed
// (Settings -> Sysop) and the page is not in front. Each one once per page: the newest time seen is kept in this browser.
const NOTIFY_SEEN_KEY = 'sb.sysop.notifySeen';
let notifySeen = -1;
try { notifySeen = Number(localStorage.getItem(NOTIFY_SEEN_KEY) || '-1'); } catch (_) { notifySeen = -1; }

export function handleNotifications(sysop) {
  const evs = (Array.isArray(sysop && sysop.events) ? sysop.events : []).filter((e) => e && e.kind === 'notify');
  if (!evs.length) return;
  const newest = Math.max(...evs.map((e) => e.ts || 0));
  // the first look of this browser shows only what is very recent, not the backlog of the last hours
  const floor = notifySeen < 0 ? Date.now() - 2 * 60 * 1000 : notifySeen;
  const fresh = evs.filter((e) => (e.ts || 0) > floor && Date.now() - (e.ts || 0) < 10 * 60 * 1000).sort((a, b) => a.ts - b.ts);
  if (newest > notifySeen) {
    notifySeen = newest;
    try { localStorage.setItem(NOTIFY_SEEN_KEY, String(newest)); } catch (_) {}
  }
  for (const ev of fresh) showSysopNotice(ev);
}

// a toast and a browser notification are plain text: the brain's inline Markdown without its marks (`api`, **docs** -> api, docs)
export const plainMarks = (s) => String(s || '').replace(/\*\*([^*\n]+)\*\*/g, '$1').replace(/`([^`\n]+)`/g, '$1');

export function showSysopNotice(ev) {
  const urgent = ev.level === 'urgent';
  const text = plainMarks(notifyWords(ev));
  showTermToast(t('sysop.say_reply', { text }), urgent ? 'error' : (ev.level === 'warn' ? 'warn' : 'ok'), urgent ? 0 : 9000);
  try {
    if ('Notification' in window && Notification.permission === 'granted' && (document.hidden || !document.hasFocus())) {
      const n = new Notification(t('sysop.sysop_name'), { body: text, tag: ev.id, requireInteraction: urgent });
      n.onclick = () => { window.focus(); showSysopEvents(); n.close(); };
    }
  } catch (_) {}
}

// ---- Sysop conversation (V2): one turn per goal, no nested boxes. The user's words in a bubble, the sysop's reply as plain text under a
// "Sysop · N actions" line, and an action that waits for the user as a calm confirmation card inside the conversation.
const openTurnActions = new Set();   // turn ids whose action list the user expanded (survives the 600 ms re-renders)
const closedTurnActions = new Set(); // turn ids whose action list the user closed (one with a failed step opens by itself)
const actRowOpen = new Map();        // `${turn id}:${step}` -> the user opened (true) or closed (false) that step's result
const openTurnPrompts = new Set();   // turn ids whose UI-action prompt details the user expanded
let lastFeedKey = '';
// the suggestions are the words you would type yourself: in the interface's language, like what you type
const SYSOP_SUGGESTIONS = [t('sysop.suggest_running'), t('sysop.suggest_summarize'), t('sysop.suggest_git')];
const STATE_WORDS = {
  idle: t('sysop.state_ready'), 'allow?': t('sysop.state_confirm'), sending: t('sysop.state_sending'), working: t('sysop.state_working'),
  queued: t('sysop.state_queued'), done: t('sysop.state_ready'), failed: t('sysop.state_failed'), stopped: t('sysop.state_ready'), off: t('sysop.state_off'),
};
const MIC_SVG = '<svg viewBox="0 0 24 24" width="11" height="11" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 2a3 3 0 0 0-3 3v7a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3Z"/><path d="M19 10v2a7 7 0 0 1-14 0v-2"/></svg>';

// Every tab a reply names (`shop-api`, t3, 1:shop-api, "shop-api (t3)") becomes the same chip: the agent's pixel icon and the tab's name.
// tabrefs.js finds them; a tab that has closed since keeps its name (the page remembers the tabs it saw) and is drawn dimmed, without a link.
const KNOWN_TABS_KEY = 'sb.sysop.knownTabs';
let knownTabs = {};
try { knownTabs = JSON.parse(localStorage.getItem(KNOWN_TABS_KEY) || '{}') || {}; } catch (_) { knownTabs = {}; }

export function getKnownTab(addr) {
  return addr ? (knownTabs[addr] || null) : null;
}

// The names a reply may call a tab by besides the one shown: its herdr name and the titles it had before a rename (swarmbox.past_titles,
// a JSON list kept by swarmbox-tabs and the rename route), so a name the conversation still uses is the renamed tab's chip
export function tabAliases(t) {
  const out = t && t.name ? [String(t.name)] : [];
  let past = [];
  try { past = JSON.parse((t && t.labels && t.labels['swarmbox.past_titles']) || '[]'); } catch (_) { past = []; }
  for (const p of Array.isArray(past) ? past : []) if (typeof p === 'string' && p.trim() && !out.includes(p.trim())) out.push(p.trim());
  return out;
}

export function rememberTabs() {
  let changed = false;
  for (const t of state.terminals) {
    if (!t || !t.address) continue;
    const rec = { name: tabDisplayName(t), aliases: tabAliases(t), kind: tabAgentKind(t) || 'shell' };
    const old = knownTabs[t.address];
    if (!old || old.name !== rec.name || old.kind !== rec.kind || JSON.stringify(old.aliases) !== JSON.stringify(rec.aliases)) {
      knownTabs[t.address] = rec;
      changed = true;
    }
  }
  if (!changed) return;
  const keys = Object.keys(knownTabs);
  for (const k of keys.slice(0, Math.max(0, keys.length - 80))) delete knownTabs[k];
  try { localStorage.setItem(KNOWN_TABS_KEY, JSON.stringify(knownTabs)); } catch (_) {}
}

export function tabRefContext() {
  const live = new Set();
  const out = [];
  for (const t of state.terminals) {
    if (!t || !t.address) continue;
    live.add(t.address);
    out.push({ address: t.address, name: tabDisplayName(t), aliases: tabAliases(t), kind: tabAgentKind(t) || 'shell', live: true });
  }
  for (const [address, rec] of Object.entries(knownTabs)) {
    // a record of an older page kept one alias (alias): read as the list
    const aliases = Array.isArray(rec.aliases) ? rec.aliases : (rec.alias ? [rec.alias] : []);
    if (!live.has(address)) out.push({ address, name: rec.name, aliases, kind: rec.kind, live: false });
  }
  return out;
}

export function tabChip(tab) {
  const chip = document.createElement('span');
  chip.className = `tab-ref${tab.live ? '' : ' closed'}`;
  // the colour of the agent's kind, as its row and card in the tab bar have it (applyAgentColor: --ac-accent); a shell keeps the accent
  if (tab.kind && tab.kind !== 'shell') applyAgentColor(chip, tab.kind);
  chip.appendChild(makeMiniPixelIcon(tab.kind || 'shell'));
  const name = document.createElement('span');
  name.className = 'tab-ref-name';
  name.textContent = tab.name;
  chip.appendChild(name);
  if (!tab.live) {
    chip.title = tab.unknown ? t('sysop.tab_gone') : t('sysop.tab_closed', { name: tab.name });
    return chip;
  }
  chip.title = t('sysop.tab_switch', { name: tab.name });
  chip.setAttribute('role', 'button');
  chip.tabIndex = 0;
  const go = () => {
    if (state.activeId !== tab.address) {
      if (typeof actions.connectPty === 'function') actions.connectPty(tab.address);
    } else if (typeof actions.focusTerminalIfDesktop === 'function') {
      actions.focusTerminalIfDesktop();
    }
  };
  chip.addEventListener('click', go);
  chip.addEventListener('keydown', (ev) => {
    if (ev.key === 'Enter' || ev.key === ' ') {
      ev.preventDefault();
      go();
    }
  });
  return chip;
}

export function linkTabs(text) {
  const frag = document.createDocumentFragment();
  const segs = window.SbTabRefs ? window.SbTabRefs.parse(text, tabRefContext()) : [{ t: 'text', v: String(text || '') }];
  const getCwd = () => (typeof actions.terminalCwdFor === 'function' ? actions.terminalCwdFor(state.activeId) : '');
  for (let i = 0; i < segs.length; i++) {
    const seg = segs[i];
    if (seg.t === 'tab') {
      // a parenthesis around a chip stays on its line: "(" + chip + ")" never breaks apart
      const prev = frag.lastChild;
      const next = segs[i + 1];
      const glue = document.createElement('span');
      glue.className = 'tab-ref-glue';
      if (prev && prev.nodeType === 3 && /\($/.test(prev.data)) {
        prev.data = prev.data.slice(0, -1);
        glue.append('(');
      }
      glue.appendChild(tabChip(seg.tab));
      if (next && next.t === 'text' && /^[),.;:]/.test(next.v)) {
        glue.append(next.v[0]);
        next.v = next.v.slice(1);
      }
      frag.appendChild(glue.childNodes.length > 1 ? glue : glue.firstChild);
    } else if (seg.t === 'text') {
      if (window.PathLinks) {
        const pMatches = window.PathLinks.extractPathMatches(seg.v);
        if (pMatches.length) {
          let pos = 0;
          for (const pm of pMatches) {
            if (pm.start > pos) frag.append(seg.v.slice(pos, pm.start));
            const chip = fileChip();
            chip.textContent = pm.text;
            chip.title = t('sysop.file_chip_title', { path: pm.text });
            chip.addEventListener('click', (ev) => {
              ev.preventDefault();
              if (typeof actions.openFilePreview === 'function') {
                actions.openFilePreview(pm.text, { cwd: getCwd(), newTab: Boolean(ev.ctrlKey || ev.metaKey || ev.button === 1) });
              }
            });
            frag.appendChild(chip);
            pos = pm.end;
          }
          if (pos < seg.v.length) frag.append(seg.v.slice(pos));
          continue;
        }
      }
      frag.append(seg.v);
    } else if (seg.t === 'code' && window.PathLinks && window.PathLinks.extractPathMatches(seg.v).length === 1 && window.PathLinks.extractPathMatches(seg.v)[0].text === seg.v.trim()) {
      const chip = fileChip();
      chip.textContent = seg.v;
      chip.title = t('sysop.file_chip_title', { path: seg.v });
      chip.addEventListener('click', (ev) => {
        ev.preventDefault();
        if (typeof actions.openFilePreview === 'function') {
          actions.openFilePreview(seg.v.trim(), { cwd: getCwd(), newTab: Boolean(ev.ctrlKey || ev.metaKey || ev.button === 1) });
        }
      });
      frag.appendChild(chip);
    } else {
      const tag = seg.t === 'code' ? 'code' : seg.t === 'bold' ? 'strong' : 'span';
      const el = document.createElement(tag);
      if (tag === 'span') el.className = `tr-${seg.t}`;
      el.textContent = seg.v;
      frag.appendChild(el);
    }
  }
  return frag;
}

// A path in a reply: a link (Enter opens it), so it flows inside the sentence; a <button> is always drawn as an inline block, which put
// a long path on a box of its own
function fileChip() {
  const chip = document.createElement('a');
  chip.href = '#';
  chip.className = 'sysop-file-chip';
  return chip;
}

// Rich Markdown rendering: fenced code blocks, headings, "- item" lists (with agent pixel icons), inline bold/code & clickable tab chips
export function renderReplyText(text, streaming = false) {
  const wrap = document.createElement('div');
  wrap.className = 'turn-reply';
  let list = null;
  let inFence = false;
  let fenceLines = [];
  const flushFence = () => {
    if (!fenceLines.length) return;
    const pre = document.createElement('pre');
    const code = document.createElement('code');
    code.textContent = fenceLines.join('\n');
    pre.appendChild(code);
    wrap.appendChild(pre);
    fenceLines = [];
  };
  for (const raw of String(text || '').split('\n')) {
    const trimmed = raw.trim();
    if (trimmed.startsWith('```')) {
      list = null;
      if (inFence) {
        flushFence();
        inFence = false;
      } else {
        inFence = true;
        fenceLines = [];
      }
      continue;
    }
    if (inFence) {
      fenceLines.push(raw);
      continue;
    }
    const line = trimmed;
    if (!line) {
      list = null;
      continue;
    }
    const heading = /^#{1,4}\s+(.*)$/.exec(line);
    if (heading) {
      list = null;
      const h = document.createElement('h4');
      h.appendChild(linkTabs(heading[1]));
      wrap.appendChild(h);
      continue;
    }
    // "- x" rows are a bulleted list and "1. x" rows a numbered one (it starts at its first number); a change of kind starts a new list
    const bullet = /^[-•*]\s+(.*)$/.exec(line);
    const num = bullet ? null : /^(\d{1,4})[.)]\s+(.*)$/.exec(line);
    if (bullet || num) {
      const kind = bullet ? 'UL' : 'OL';
      if (!list || list.tagName !== kind) {
        list = document.createElement(kind.toLowerCase());
        if (num && num[1] !== '1') list.setAttribute('start', String(Number(num[1])));
        wrap.appendChild(list);
      }
      const li = document.createElement('li');
      const frag = linkTabs((bullet ? bullet[1] : num[2]).replace(/^(`[^`]+`|[t@]\d[a-z0-9]{0,3}|\d+:[\w.-]+)\s*:\s*/i, '$1 '));
      let first = frag.firstChild;
      if (first && first.nodeType === 1 && first.classList.contains('tab-ref-glue') && first.firstChild && first.firstChild.nodeType === 1
        && first.firstChild.classList.contains('tab-ref') && /^[:–—-]?$/.test(first.textContent.slice(first.firstChild.textContent.length))) {
        const chip = first.firstChild;
        frag.replaceChild(chip, first);       // "chip:" at the head of a row: the row is the chip, the colon goes
        first = chip;
      }
      const lead = first && first.nodeType === 1 && first.classList.contains('tab-ref') ? first : null;
      const rest = document.createElement('span');     // one flex item, so inline code in it flows with the text
      if (lead) {
        li.appendChild(lead);
        // "`name` (t3): text" left a colon behind the chip: the row already says whose it is
        const t0 = frag.firstChild;
        if (t0 && t0.nodeType === 3) t0.data = t0.data.replace(/^\s*[:–—-]\s*/, ' ').replace(/^\s+/, '');
      }
      rest.appendChild(frag);
      li.appendChild(rest);
      list.appendChild(li);
    } else {
      list = null;
      const pEl = document.createElement('p');
      pEl.appendChild(linkTabs(line));
      wrap.appendChild(pEl);
    }
  }
  if (inFence) flushFence();
  if (streaming) {
    const cur = document.createElement('span');
    cur.className = 'turn-stream-cursor';
    cur.setAttribute('aria-hidden', 'true');
    const last = wrap.lastElementChild;
    if (last && (last.tagName === 'P' || last.tagName === 'H4')) last.appendChild(cur);
    else if (last && (last.tagName === 'UL' || last.tagName === 'OL') && last.lastElementChild) last.lastElementChild.appendChild(cur);
    else wrap.appendChild(cur);
  }
  return wrap;
}

// ---- The running goal, live (docs/sysop-design.md, "Streaming"): a reducer over the goal's events (sysop_events from the gateway, in seq
// order), drawn into the running turn only. What the model chose, typed, waits for and wrote shows as it happens; a burst of text is
// revealed at a steady pace that catches up within a few hundred milliseconds. The snapshot keeps the finished turns.
const Live = typeof window !== 'undefined' ? window.SbSysopLive : null;          // public/sysoplive.js: the reducer (pure, tested in Node)
const liveGoals = new Map();     // gid -> the reducer's state of that goal
const lastTurns = new Map();     // gid -> the snapshot's turn (prompt, started) for a redraw between snapshots
const liveActs = new Map();      // gid -> the last step of its live events ({fn, args}): the phone capsule names its target
const liveUnlisted = new Set();   // live gids the last snapshot's turns did not list (dropped if the next one does not either)
// how many goals the live maps hold (test_long_session.py: they follow the running goals)
export const liveMemory = () => ({ goals: liveGoals.size, acts: liveActs.size });
const liveTurnParts = (g, turn) => Live.parts(g, liveActionOf(turn));
const liveLine = (g, turn) => Live.line(g, liveActionOf(turn));

let livePaceRaf = 0;
export function paceLive() {
  livePaceRaf = 0;
  let more = false;
  const hidden = document.visibilityState === 'hidden';
  for (const [gid, g] of liveGoals) {
    const r = Live.pace(g, hidden);
    if (r.more) more = true;
    if (r.changed) redrawLiveTurn(gid);
  }
  if (more) livePaceRaf = requestAnimationFrame(paceLive);
}

export function scheduleLive(gid) {
  redrawLiveTurn(gid);
  if (!livePaceRaf) livePaceRaf = requestAnimationFrame(paceLive);
}

export function onSysopEvents(msg) {
  const gid = String(msg.gid || '');
  if (!gid || !Array.isArray(msg.events)) return;
  if (msg.replay || !liveGoals.has(gid)) liveGoals.set(gid, Live.goal());
  const g = liveGoals.get(gid);
  const before = g.seq;
  let typing = '';
  for (const raw of msg.events) {
    let ev = raw;
    if (ev && ev.act && typeof ev.act === 'object') {
      const label = actWords(ev.act, false);
      const live = actWords(ev.act, true);
      ev = { ...ev, label: label || ev.label, live: live || ev.live };
      if (ev.act.fn !== 'say' && ev.act.fn !== 'done') liveActs.set(gid, ev.act);
    }
    if (!Live.apply(g, ev) || msg.replay) continue;
    typing = typingTab(ev) || typing;
    // a tab opened a moment ago may not be listed yet when its run starts: tried once more when that run ends
    if (ev.type === 'call.end' && followLater && followLater.id === ev.id) {
      if (ev.ok !== false) typing = typing || followLater.address;
      followLater = null;
    } else if (typingTab(ev) && !tabListed(ev.tab)) followLater = { id: ev.id, address: ev.tab };
  }
  if (msg.replay) Live.showAll(g);     // what already happened is shown at once
  if (g.seq !== before || msg.replay) scheduleLive(gid);
  if (typing) followSysopPrompt(gid, typing);
}

// the Sysop types into an agent or a shell: on a phone the Studio goes there (sysop-follow.js says when; a desktop never moves)
let followLater = null;      // {id, address}: the run whose tab the page did not list yet
const tabListed = (a) => state.terminals.some((x) => x && x.address === a);
function followSysopPrompt(gid, address) {
  const app = dom.appEl;
  if (!app || typeof actions.isMobileLayout !== 'function') return;
  const act = (name, ...a) => { if (typeof actions[name] === 'function') actions[name](...a); };
  followPrompt(address, {
    source: String((lastTurns.get(gid) || {}).source || ''),
    hidden: document.visibilityState === 'hidden',
    mobile: actions.isMobileLayout(),
    sheetOpen: app.dataset.mobileSysop === '1',
    activeId: state.activeId,
    known: tabListed,
    closeSheet: () => act('setMobileSysop', false),
    reveal: (a) => act('revealTab', a),
    connect: (a) => act('connectPty', a),
    jumpToLive: () => act('jumpToLive'),
    frame: (fn) => requestAnimationFrame(fn),
  });
}

// Bring `old` to what `fresh` shows, in place: an element of the same tag and class is kept (its text nodes and attributes updated, its
// children the same way), anything else is replaced. What is already shown stays the same nodes, so it neither moves nor flickers, and a
// control keeps its focus. `keep` (the approval card) stays where it is, after the rest.
function morph(old, fresh, keep) {
  if (old.nodeType === Node.TEXT_NODE) {
    if (old.nodeValue !== fresh.nodeValue) old.nodeValue = fresh.nodeValue;
    return;
  }
  if (old.nodeType !== Node.ELEMENT_NODE) return;
  for (const a of Array.from(old.attributes)) if (!fresh.hasAttribute(a.name)) old.removeAttribute(a.name);
  for (const a of Array.from(fresh.attributes)) if (old.getAttribute(a.name) !== a.value) old.setAttribute(a.name, a.value);
  const was = Array.from(old.childNodes).filter((n) => n !== keep);
  const now = Array.from(fresh.childNodes);
  const tail = keep && keep.parentNode === old ? keep : null;
  const same = (x, y) => x.nodeType === y.nodeType && x.nodeName === y.nodeName && (x.nodeType !== Node.ELEMENT_NODE || x.className === y.className);
  now.forEach((n, i) => {
    const o = was[i];
    if (!o) old.insertBefore(n, tail);
    else if (same(o, n)) morph(o, n, keep);
    else o.replaceWith(n);
  });
  for (const o of was.slice(now.length)) o.remove();
}

// draw the running turn of `gid` again, in place: only what changed (the tail being written, the live line) is touched
export function redrawLiveTurn(gid) {
  if (!dom.sysopFeedEl) return;
  const old = Array.from(dom.sysopFeedEl.querySelectorAll('.turn.running')).find((el) => el.dataset.gid === gid || el.dataset.live === gid);
  const turn = lastTurns.get(gid);
  if (!old || !turn) return;
  const atEnd = feedAtEnd();
  const spot = focusSpot(old);
  const row = old.dataset.live === gid ? rowRuns.get(gid) : null;   // a schedule's run goes in its row
  if (row) row.runs = row.runs.map((r) => (r.id === gid ? turn : r));
  morph(old, row ? renderRunRow(row) : renderTurn(turn), dom.approvalCardEl);
  restoreFocus(dom.sysopFeedEl, spot);
  if (atEnd) pinFeed();
  noteFeedBelow();
  const g = liveGoals.get(gid);
  if (g && dom.sysopLiveStripTextEl && state.sysopOwnRunning) {
    const elapsed = turn.started ? Math.max(0, Math.floor((Date.now() - turn.started) / 1000)) : 0;
    setStripText(stripWord(liveLine(g, turn)), elapsed);
  }
}

// the phone's strip by the Stop button: only the state and the time (what it does is the last line of the turn, right above it).
// It is not a live region (its time changes every second): its word is read when it changes.
const stripWord = (line) => {
  const waiting = t('sysop.live_waiting_for_you');
  return String(line || '').startsWith(waiting) ? waiting : t('sysop.strip_working');
};
let stripSaid = '';
function setStripText(word, secs, sayIt = true) {
  if (!dom.sysopLiveStripTextEl) return;
  dom.sysopLiveStripTextEl.textContent = secs >= 1 ? `${word} · ${fmtDur(secs)}` : word;
  if (word !== stripSaid) {
    stripSaid = word;
    if (sayIt && dom.sysopLiveStripEl && dom.sysopLiveStripEl.offsetParent !== null) announce(word);
  }
}
const fmtDur = (secs) => (secs < 60 ? t('sysop.dur_secs', { n: secs }) : t('sysop.dur_min_secs', { m: Math.floor(secs / 60), s: String(secs % 60).padStart(2, '0') }));
const elapsedOf = (turn) => (turn && turn.started ? Math.max(0, Math.floor((Date.now() - turn.started) / 1000)) : 0);

// how a stopped goal ended: "Stopped by you", or only "Stopped" when the service went down with it
const stoppedWord = (turn) => (turn && turn.stopped_by === 'service' ? t('sysop.end_stopped') : t('sysop.foot_stopped'));
// a turn that ended without an accepted `done` (the brain stopped, or every call it made was refused): never Done, a warning (G74)
const didNotFinish = (turn) => Boolean(turn && turn.state === 'failed' && turn.error_code === 'incomplete');
// how an ended turn ended, in one word: the foot, the phone's strip and the screen reader say the same
const endWord = (turn) => {
  if (turn && turn.state === 'stopped') return stoppedWord(turn);
  if (didNotFinish(turn)) return t('sysop.end_incomplete');
  return turn && turn.state === 'failed' ? t('sysop.end_failed') : t('sysop.end_done');
};

// the last line of a turn, always one line high: what the Sysop is doing while it runs, then how the goal ended and how long it took.
// It is the same slot before and after, so nothing above or below it moves when the goal ends.
export function renderTurnFoot(turn, live) {
  const foot = document.createElement('div');
  foot.className = 'turn-foot';
  const mark = document.createElement('span');
  mark.className = 'turn-foot-mark';
  const txt = document.createElement('span');
  txt.className = 'turn-foot-text';
  const time = document.createElement('span');
  time.className = 'turn-foot-time';
  let secs = 0;
  if (turn.running) {
    foot.dataset.state = 'running';
    secs = turn.started ? Math.max(0, Math.floor((Date.now() - turn.started) / 1000)) : 0;
    txt.textContent = live ? live.line : (liveActionOf(turn) || t('sysop.live_thinking'));
    phase(mark, 1100);
    phase(txt, 2200);
  } else if (turn.state === 'queued') {
    // waiting its turn: dim, never Done (it has no answer yet)
    foot.dataset.state = 'queued';
    txt.textContent = t('sysop.foot_queued');
  } else if ((turn.state === 'running' || turn.state === 'waiting_approval') && state.sysopPanel && state.sysopPanel.name !== 'running') {
    // it had not ended when the Sysop went down: never Done (G30); back up, the service says how it ended (G32)
    foot.dataset.state = 'cut';
    txt.textContent = t('sysop.foot_cut');
  } else {
    foot.dataset.state = didNotFinish(turn) ? 'incomplete' : (turn.state === 'failed' || turn.state === 'stopped' ? turn.state : 'done');
    secs = turn.started && turn.ended > turn.started ? Math.round((turn.ended - turn.started) / 1000) : 0;
    // a goal sent again says so in its foot, after how it ended: "Failed · sent again" (G81)
    txt.textContent = resendable(turn) && resentTurns().has(turn.id) ? `${endWord(turn)} · ${t('sysop.resent_foot')}` : endWord(turn);
    // a failure that came at once still says how long it took: "Failed <1s", never a bare word (G81)
    if (secs < 1 && turn.started && turn.ended >= turn.started && foot.dataset.state !== 'done') time.textContent = t('sysop.dur_under_1');
  }
  txt.title = txt.textContent;
  if (secs >= 1) time.textContent = fmtDur(secs);
  if (turn.running) time.dataset.since = String(turn.started || '');
  foot.append(mark, txt, time);
  return foot;
}

// "2 min ago" of a turn, kept up to date in place (syncFeedClock): the minute passing never rebuilds the feed
function agoSpan(ms) {
  const el = document.createElement('span');
  el.className = 'turn-ago';
  el.dataset.ago = String(ms || '');
  el.textContent = fmtAgo(ms);
  return el;
}

// the clock of the feed, updated where it is shown: the running turns' time and every turn's age
function syncFeedClock() {
  for (const el of dom.sysopFeedEl.querySelectorAll('.turn-foot-time[data-since], .run-since[data-since]')) {
    const secs = Math.max(0, Math.floor((Date.now() - Number(el.dataset.since || 0)) / 1000));
    const txt = Number(el.dataset.since) && secs >= 1 ? fmtDur(secs) : '';
    if (el.textContent !== txt) el.textContent = txt;
  }
  for (const el of dom.sysopFeedEl.querySelectorAll('.turn-ago[data-ago]')) {
    const txt = fmtAgo(Number(el.dataset.ago || 0));
    if (el.textContent !== txt) el.textContent = txt;
  }
}

// ---- Timer runs (schedules and triggers): one dim line each, built from the run's fields in the page's language
const openRuns = new Set();   // runs and folded groups whose detail the user opened (by the id of their first goal)

// the automation's name: its own, else the live automation's (a goal written before runs had fields names only its id, "a3"), else
// "Schedule" or "Trigger": never a bare id
export function runName(turn) {
  if (turn.automation_name) return turn.automation_name;
  const id = turn.automation || (/^(a\d+)\b/.exec(turn.auto_head || '') || [])[1] || '';
  const autos = state.lastSysopSnap && Array.isArray(state.lastSysopSnap.automations) ? state.lastSysopSnap.automations : [];
  const a = id ? autos.find((x) => x.id === id) : null;
  if (a && a.name) return a.name;
  return turn.source === 'trigger' ? t('sysop.auto_trigger') : t('sysop.auto_schedule');
}
// What a run's automation does, as the user reads it (G56, as Now does since G50): its `about` line in the box language, else the user's
// own words, else when it runs (an automation made before `about`). Never its prompt: that is the brain's text, behind Instructions.
// An `about` in another language than the page's waits for its re-wording behind when it runs (sysop-mission.js aboutLine, G85).
function runAbout(turn) {
  const autos = state.lastSysopSnap && Array.isArray(state.lastSysopSnap.automations) ? state.lastSysopSnap.automations : [];
  const a = autos.find((x) => x.id === turn.automation)
    || { kind: turn.automation_kind || turn.source, every: turn.every, cron: turn.cron, at: turn.at };
  return aboutLine({ ...a, about: turn.about || '', about_lang: turn.about_lang || '', asked: turn.asked || '' });
}

// An open row or run keeps the line it opened with until it is closed (G85): a re-wording the brain makes meanwhile (another language,
// automations.reword) shows at the next opening, never under the eyes of the user who is reading it.
const openAbout = new Map();   // disclosure key -> the words its about line showed when it was opened
const aboutNow = new Map();    // disclosure key -> its words in the last snapshot: what an opening shows
function runAboutEl(turn, key) {
  let words = runAbout(turn);
  aboutNow.set(key, words);
  if (openRuns.has(key)) {
    if (openAbout.has(key)) words = openAbout.get(key);
    else openAbout.set(key, words);
  } else openAbout.delete(key);
  if (!words) return null;
  const p = document.createElement('p');
  p.className = 'sysop-now-about';
  p.textContent = words;
  return p;
}

// A run's Instructions: Now's dim disclosure, closed by default. The prompt is drawn only while it is open, and read from `runPrompts`
// (never from a DOM attribute), so a closed row holds none of it; a row kept across redraws (morph) keeps the listener of its first
// drawing, so the listener reads its key from the DOM.
const openInstr = new Set();     // the rows and runs (by their disclosure key) whose Instructions the user opened
const runPrompts = new Map();    // disclosure key -> the run whose prompt it shows
function instructionsBox(key) {
  const turn = runPrompts.get(key);
  const box = document.createElement('div');
  box.className = 'sysop-now-instr';
  box.id = `run-instr-${String(key).replace(/[^\w-]/g, '')}`;
  if (turn && turn.about && turn.asked) {
    const asked = document.createElement('p');
    asked.className = 'sysop-now-asked';
    asked.textContent = t('sysop.now_you_asked', { text: turn.asked });
    box.append(asked);
  }
  const prompt = document.createElement('p');
  prompt.className = 'sysop-now-prompt';
  prompt.textContent = (turn && turn.prompt) || '';
  box.append(prompt);
  return box;
}
function instructionsDisclosure(key, turn) {
  if (!turn || !turn.prompt) return [];
  runPrompts.set(key, turn);
  const open = openInstr.has(key);
  const btn = document.createElement('button');
  btn.type = 'button';
  btn.className = 'sysop-now-btn sysop-now-disc';
  btn.dataset.focus = 'run-instr';
  btn.dataset.instr = key;
  btn.textContent = t('sysop.now_instructions');
  btn.title = t('sysop.now_instructions_title');
  btn.setAttribute('aria-expanded', String(open));
  btn.setAttribute('aria-controls', `run-instr-${String(key).replace(/[^\w-]/g, '')}`);
  btn.addEventListener('click', () => {
    const k = btn.dataset.instr;
    const now = !openInstr.has(k);
    // the disclosure is the last of its detail, and its box comes under it
    const box = btn.parentNode && btn.parentNode.querySelector('.sysop-now-instr');
    if (now) {
      openInstr.add(k);
      if (!box && btn.parentNode) btn.parentNode.appendChild(instructionsBox(k));
    } else {
      openInstr.delete(k);
      if (box) box.remove();
    }
    btn.setAttribute('aria-expanded', String(now));
  });
  return open ? [btn, instructionsBox(key)] : [btn];
}

function runNumber(turn) {
  if (turn.run) return turn.run;
  const m = /\brun (\d+)/.exec(turn.auto_head || '');
  return m ? Number(m[1]) : 0;
}
const isTimer = (turn) => Boolean(turn && (turn.source === 'schedule' || turn.source === 'trigger'));
const isLiveRun = (turn) => Boolean(turn && (turn.running || turn.state === 'queued'));
// a run its schedule's row keeps: it ended done, with no ask and no approval. Only a failure (the run failed or did not finish), a stop,
// an ask or an approval takes a run out of its row (G72). A step that failed inside a run that ended done does not: a first run reads a
// note it has not written yet ("no note …") and goes on, and its words are the row's like any other run's
const plainRun = (turn) => Boolean(turn && turn.state === 'done' && !turn.error_code && !(turn.approvals || []).length
  && !(turn.actions || []).some((a) => a.fn === 'ask'));
// a run that notified the user, and the words it sent (an ended goal's snapshot may leave a step's `act` out: then its reply says them)
const notified = (turn) => Boolean(turn && (turn.actions || []).some((a) => a && a.fn === 'notify'));
const notifyText = (turn) => {
  const a = (turn.actions || []).filter((x) => x && x.fn === 'notify').pop();
  return String((a && a.act && a.act.args && a.act.args.text) || '').trim();
};
// a run that says again what the run before it said ("pulse ok" every minute: sysop-store.mjs same_as_prev)
const isRepeat = (turn) => Boolean(turn.same_as_prev && !turn.quiet && !notified(turn) && plainRun(turn));
// a run that failed for a host or brain reason (G79): its code is the box's, not its own work's: cut short by a restart (lost), the brain
// out of quota, not logged in, overloaded or out of time (brain_*, the breaker's brain_paused_*), a turn that did not finish (incomplete),
// a full queue, a stopped service, a full disk. Every failure with a code is one of these (service.py ERROR_CODES); a run that failed in
// its own work has none. Such a run is a dim line of its schedule's row, not a turn of its own
// (G80: a run with no schedule to name it, its automation gone, too: a row of its own, keyed by the run)
const isHostFail = (turn) => Boolean(isTimer(turn) && turn.state === 'failed' && turn.error_code);
// a run its schedule's row takes: one that goes or waits, one that ended with only its words (quiet, a repeat, news, or a notify), or one
// that failed for a host or brain reason. A run that failed in its own work, was stopped, asked or waited for an approval has a turn of its own
// (a follow-up that ended with an answer has a turn of its own too: the user asked for those words and waits for them)
const isAnswer = (turn) => Boolean(turn && turn.follow && !turn.quiet && !isLiveRun(turn));
const isRowRun = (turn) => Boolean(isTimer(turn) && (isHostFail(turn) || (turn.automation && !isAnswer(turn) && (isLiveRun(turn) || plainRun(turn)))));
// how many runs a turn stands for: the store sends a long range of quiet (or repeated) runs as its first and last, the last with `folded`
// (sysop-store.mjs foldRunChains), so counts stay true
const runCount = (turns) => turns.reduce((n, r) => n + 1 + (Number(r.folded) || 0), 0);
// a run with news: it notified the user (G72). Nothing else makes a news sub-line: a run that ended with words and no notify (a first
// run's "Baseline saved…", "pulse ok", a reply unlike the last one) is a plain run of its row, which reads its words
const isNews = (turn) => Boolean(turn && plainRun(turn) && notified(turn));
// a run's one time (G75): when it ended (sysop-store.mjs `t`, the time Now and Events show for it), while it goes when it started
const runAt = (turn) => Number(turn && (turn.t || turn.ended || turn.started)) || 0;

// The run numbers of these runs, as the row says them: "run 4", "runs 1–5", "runs 2–3, 5" (never a range across a run that is not
// among them), else "6 runs" when a run has no number. A folded run stands for the `folded` runs before it too.
function runNums(runs) {
  if (!runs.length) return '';
  const spans = [];
  for (const r of runs) {
    const n = runNumber(r);
    if (!n) return t('sysop.runs_count', { n: runCount(runs) });
    spans.push([Math.max(1, n - (Number(r.folded) || 0)), n]);
  }
  spans.sort((x, y) => x[0] - y[0]);
  const merged = [];
  for (const [a, b] of spans) {
    const last = merged[merged.length - 1];
    if (last && a <= last[1] + 1) last[1] = Math.max(last[1], b);
    else merged.push([a, b]);
  }
  if (merged.length === 1) {
    const [a, b] = merged[0];
    return a === b ? t('sysop.run_n', { n: a }) : t('sysop.runs_range', { a, b });
  }
  const list = merged.map(([a, b]) => (a === b ? String(a) : `${a}\u2013${b}`)).join(', ');
  return t('sysop.runs_list', { list });
}

// The turns as the feed draws them, in time order. A stretch is what lies between two turns of the user; in a stretch each schedule (and
// trigger) has one row segment, at the place of its first run there, and the segment takes the later runs of it: the one that goes is the
// row's live state, the quiet ones its range, the ones with news (a notify among them) its sub-lines. A run with a turn of its own (it
// failed, was stopped, asked, or waited for an approval) ends its schedule's segment: it stands under it, and the schedule's next runs
// open a new segment under that run, so no row counts a run drawn elsewhere or reaches past it. The user's turn ends every segment.
// A row is { row: true, automation, runs: [...] }; anything else is a turn. A run that failed for a host or brain reason stays in its row
// (G79): the row says it in a dim line, and the reason once for all the runs of one cause.
// the cause of a failure (sysop-mission.js failCause): the breaker's brain_paused_<x> the same cause as brain_<x>, lost_run as lost
const failCause = (turn) => causeOf(turn.error_code);
export function foldRuns(turns) {
  const out = [];
  let rows = new Map();
  for (const turn of turns) {
    if (isRowRun(turn)) {
      const key = turn.automation || `\u0000${turn.id}`;
      const row = rows.get(key);
      if (row) row.runs.push(turn);
      else {
        const fresh = { row: true, automation: turn.automation || '', runs: [turn] };
        rows.set(key, fresh);
        out.push(fresh);
      }
      continue;
    }
    if (!isTimer(turn)) rows = new Map();
    else if (turn.automation) rows.delete(turn.automation);
    out.push(turn);
  }
  return shareQuiet(out);
}

// Schedules with nothing to say share one line (G68): in a stretch, the rows of the schedules whose every run there ended quiet or said
// again what it said before (no news, no notify, none going or queued, none with a turn of its own: failed, stopped, asked, approval) are
// one item, { shared: true, rows, runs }, at the place of the stretch's first row. A schedule that has something to say keeps its row at
// the place of its first run (G51), so when one leaves the shared line it appears under it and the line itself stays where it was.
// A single quiet schedule is its own row, drawn at that same place.
const quietRow = (x) => Boolean(x.row && x.runs.every((r) => !isLiveRun(r) && !isNews(r)));
function shareQuiet(items) {
  const out = [];
  let part = [];
  const flush = () => {
    const loud = new Set(part.filter((x) => !quietRow(x) && x.automation).map((x) => x.automation));
    const quiet = part.filter((x) => quietRow(x) && !loud.has(x.automation));
    if (!quiet.length) { out.push(...part); part = []; return; }
    const at = part.findIndex((x) => x.row);
    const rest = part.filter((x) => !quiet.includes(x));
    const shared = quiet.length === 1 ? quiet[0]
      : { shared: true, rows: quiet, runs: quiet.flatMap((x) => x.runs).sort((a, b) => (Number(a.started) || 0) - (Number(b.started) || 0)) };
    rest.splice(part.slice(0, at).filter((x) => !quiet.includes(x)).length, 0, shared);
    out.push(...rest);
    part = [];
  };
  for (const x of items) {
    if (x.row || isTimer(x)) { part.push(x); continue; }
    flush();
    out.push(x);
  }
  flush();
  return out;
}

// a run's line (a disclosure button: click, Enter, Space, tap) and the detail it opens: glyph · words · live step
// `oneLine`: a schedule's row, which never wraps; its chevron stands after the words, so a word that gives way never hides it
// also: elements outside the detail that open and close with it (a run's Done line, which comes after its reply: G62)
function runDisclosure(key, source, words, step, detail, label, oneLine = false, also = []) {
  const open = openRuns.has(key);
  const id = `run-${String(key).replace(/[^\w-]/g, '')}`;
  const btn = document.createElement('button');
  btn.type = 'button';
  btn.className = 'run-line';
  btn.dataset.focus = 'run';
  btn.setAttribute('aria-expanded', String(open));
  btn.setAttribute('aria-controls', id);
  btn.title = label;
  const ico = document.createElement('span');
  ico.className = 'run-ico';
  ico.setAttribute('aria-hidden', 'true');
  ico.innerHTML = source === 'trigger' ? ICO_BOLT_SVG : ICO_CLOCK_SVG;
  btn.appendChild(ico);
  // each word carries its separator, and the chevron rides on the last one: a narrow panel wraps the line between words, never inside
  const text = document.createElement('span');
  text.className = 'run-text';
  btn.appendChild(text);
  let last = null;
  words.filter(Boolean).forEach((w, i) => {
    last = document.createElement('span');
    last.className = i === 0 && !(typeof w === 'object' && w.said) ? 'run-name' : 'run-word';
    if (i) {
      const dot = document.createElement('span');
      dot.className = 'run-sep';
      dot.setAttribute('aria-hidden', 'true');
      dot.textContent = '·';
      last.appendChild(dot);
    }
    // a word is its text, or { text, cls, since }: a class of its own (the times a narrow row leaves out), a clock kept in place;
    // `said`: a first word that is what schedules said, not a name (a shared line's "Watch: nothing new")
    if (typeof w === 'object') {
      if (w.cls) last.classList.add(...w.cls.split(' '));
      if (w.head) {
        const head = document.createElement('span');
        head.className = w.headCls || '';
        head.textContent = w.head;
        last.appendChild(head);
      }
      if (w.text) last.appendChild(document.createTextNode(w.text));
      if (w.tail) {
        const tail = document.createElement('span');
        tail.className = w.tailCls || '';
        tail.textContent = w.tail;
        last.appendChild(tail);
      }
      if (w.since) {
        const secs = Math.max(0, Math.floor((Date.now() - w.since) / 1000));
        const clock = document.createElement('span');
        clock.className = 'run-since';
        clock.dataset.since = String(w.since);
        clock.textContent = secs >= 1 ? fmtDur(secs) : '';
        last.appendChild(clock);
      }
    } else last.appendChild(document.createTextNode(w));
    text.appendChild(last);
  });
  if (step) {
    last = document.createElement('span');
    last.className = 'run-live';
    last.textContent = step;
    text.appendChild(last);
  }
  (oneLine ? btn : (last || text)).appendChild(glyph(open, 'run-chev'));
  detail.classList.add('run-detail');
  detail.id = id;
  detail.hidden = !open;
  for (const el of also) el.hidden = !open;
  btn.addEventListener('click', () => {
    const now = detail.hidden;
    detail.hidden = !now;
    for (const el of also) el.hidden = !now;
    detail.classList.toggle('is-opening', now);
    const about = detail.querySelector('.sysop-now-about');
    if (now) openRuns.add(key);
    else openRuns.delete(key);
    if (now && about) {
      if (aboutNow.has(key) && about.textContent !== aboutNow.get(key)) about.textContent = aboutNow.get(key);
      openAbout.set(key, about.textContent);
    } else openAbout.delete(key);
    setExpanded(btn, now);
  });
  return [btn, detail];
}

// The runs of a row that failed for a host or brain reason (G79), by cause, in the order each cause first failed: one dim line for each,
// "run 5 · 11:30 · failed: out of quota until 00:20", with the names before it where several schedules share it ("Watch, Pulse · run 5 ·
// …"). The reason is said once for all the runs of one cause, in short words; its sentence is in the row's opened list, beside each run.
function failGroups(runs) {
  const out = [];
  for (const r of runs.filter(isHostFail)) {
    const cause = failCause(r);
    const g = out.find((x) => x.cause === cause);
    if (g) g.runs.push(r);
    else out.push({ cause, runs: [r] });
  }
  return out;
}
// a failure's short reason: "out of quota until 00:20", "cut short by a restart" (a stable record: the time quota came back stays). The
// time only, never its day: the line must keep it whole in a 300 px panel, and the sentence, opened, has the day
const hhmm = (ms) => new Intl.DateTimeFormat(locale(), { hour: '2-digit', minute: '2-digit' }).format(new Date(ms));
function failWhy(group) {
  const until = Math.max(0, ...group.runs.map((r) => Number(r.error_until) || 0));
  return failShort(group.runs[0].error_code, until, hhmm);
}
// the words of a failed group's line: "failed: out of quota until 00:20", and the breaker's pause as its last word, without a time of its
// own: one cause and one time (G84)
function failWords(group) {
  const paused = group.runs.some((r) => /^brain_paused_/.test(r.error_code || ''));
  // a run a restart cut short did not fail in anything it did: its line says what happened, "cut short by a restart" (G80)
  if (group.cause === 'lost') return [failWhy(group)];
  return [t('sysop.run_fail_why', { why: failWhy(group) }), paused ? t('sysop.fail_paused') : ''].filter(Boolean);
}
const namesOf = (runs) => [...new Set(runs.map(runName))].join(', ');
// a run's own time on a line, or "last 11:32" for a range (G83: "last" only where the line ranges over several runs, a folded run counting
// as the runs it holds, never beside a single run's own time); a narrow panel leaves it out (run-at). `at`: the time, when it is not the
// last run's (a shared line's latest)
function whenWord(runs, cls = 'run-last run-at', at = runAt(runs[runs.length - 1])) {
  const [lead] = t('sysop.runs_last', { time: '\u0000' }).split('\u0000');
  return { text: '', head: runCount(runs) > 1 ? lead : '', headCls: 'run-last-w', tail: fmtClock(at), cls };
}
// a failed group as a dim line under a row's (or a shared line's) line: its names when several schedules are in it, its runs, its time,
// the reason. Not a control: the row's line opens to each run and its sentence
// `brief`: under a line that already names these runs (a row or a shared line that holds only them): the reason alone
function renderFailLine(group, withNames, brief = false) {
  const li = document.createElement('li');
  li.dataset.gid = group.runs[0].id || '';
  const line = document.createElement('div');
  line.className = group.cause === 'lost' ? 'run-fail is-cut' : 'run-fail';
  const mark = document.createElement('span');
  mark.className = 'run-fail-dot';
  mark.setAttribute('aria-hidden', 'true');
  const words = [withNames && !brief ? namesOf(group.runs) : '', brief ? '' : sharedNums(group.runs),
    brief ? '' : fmtClock(runAt(group.runs[group.runs.length - 1])), ...failWords(group)].filter(Boolean);
  const text = document.createElement('span');
  text.className = 'run-fail-text';
  text.textContent = words.join(' · ');
  line.append(mark, text);
  li.appendChild(line);
  return li;
}
// the run numbers of runs of one or more schedules: theirs when all say the same ("run 5"), else how many ("4 runs")
function sharedNums(runs) {
  const by = new Map();
  for (const r of runs) by.set(r.automation, (by.get(r.automation) || []).concat(r));
  const each = [...by.values()].map(runNums);
  return each.every((x) => x === each[0]) ? each[0] : t('sysop.runs_count', { n: runCount(runs) });
}
// a failed run in a row's opened list: its sentence in the box language ("The Sysop is out of quota until 00:20."), never what the brain
// wrote (G84: the raw text stays in the goal's state and serve.log)
function failSaid(li, said, turn) {
  li.classList.add('is-failed');
  said.textContent = goalErrorText(turn.error_code, turn.reply, turn.source, turn) || causeSentence(turn.error_code, Number(turn.error_until) || 0);
}
// the opened list of a line that only says failures: each run, its schedule, its time and its sentence ("Watch · run 4 · 11:30")
function failList(runs) {
  const list = document.createElement('ol');
  list.className = 'run-list';
  for (const r of runs) {
    const li = document.createElement('li');
    const head = document.createElement('span');
    head.className = 'run-word';
    const n = runNumber(r);
    head.textContent = [runName(r), n ? t('sysop.run_n', { n }) : '', fmtClock(runAt(r))].filter(Boolean).join(' · ');
    const said = document.createElement('span');
    said.className = 'run-sum';
    failSaid(li, said, r);
    li.append(head, said);
    list.appendChild(li);
  }
  return list;
}

// Agents a restart stopped (a system event of kind `interrupted`): one line where it happened among the turns, said once, with the one
// action "Ask Sysop to resume", which fills the composer and never sends
function renderStoppedLine(ev) {
  const el = document.createElement('div');
  el.className = 'turn feed-stopped';
  el.dataset.ev = ev.id || '';
  const ico = document.createElement('span');
  ico.className = 'feed-stopped-ico';
  ico.setAttribute('aria-hidden', 'true');
  ico.innerHTML = ICO_BELL_SVG;
  const words = document.createElement('span');
  words.className = 'feed-stopped-text';
  words.appendChild(linkTabs(stoppedWords(ev)));     // the agents' names are the tab chips a reply draws (a closed tab's is dim)
  el.append(ico, words, resumeButton(ev, 'stuck-ask feed-stopped-ask'));
  return el;
}

const stoppedEvents = (sysop) => (Array.isArray(sysop.system_events) ? sysop.system_events : [])
  .filter((e) => e && e.kind === 'interrupted' && Array.isArray(e.agents) && e.agents.length);

// A schedule's row in a stretch: one line that never moves, and under it its runs with news, one line each.
// The line is the range of its ended runs, what they said, and when the last one ran: "Watch · runs 1–9 · 1 change, 05:13 · last 05:17",
// "Pulse · runs 1–5 · pulse ok · last 03:06", "Watch · runs 19–32 · nothing new · last 01:21". While a run goes the range stays, and the run's
// live state takes the place of "last": "Pulse · runs 1–3 · pulse ok · run 4 · Thinking… 3s", so the row keeps its height.
// The line opens to the last RUNS_CAP runs and "Show all N". `rowRuns` keeps each drawn row by the ids of its runs, so the run that goes
// is drawn again in its row (redrawLiveTurn).
const RUNS_CAP = 10;
const NEWS_CAP = 3;           // the runs with news a row shows under its line; the earlier ones behind "+N earlier"
const allRuns = new Set();    // rows whose every run (and every run with news) the user asked to see (by the id of their first run)
const rowRuns = new Map();
// the times of a range: "01:08 – 01:21 AM" in one day (the locale's own range), else both in full
function clockSpan(a, b) {
  const one = new Date(a).toDateString() === new Date(b).toDateString();
  if (!one || !a || !b || a === b) return a === b || !b ? fmtClock(a) : `${fmtClock(a)} – ${fmtClock(b)}`;
  const day = new Date().toDateString() === new Date(a).toDateString() ? '' : `${new Date(a).toLocaleDateString(locale(), { month: 'short', day: 'numeric' })} `;
  return day + new Intl.DateTimeFormat(locale(), { hour: '2-digit', minute: '2-digit' }).formatRange(new Date(a), new Date(b));
}
// what a run said, as the row reads it: the reply's first line, without its Markdown marks
const unmark = (l) => l.replace(/^[#>*\-•\s`]+/, '').replace(/[*`]/g, '').replace(/(^|\W)_+|_+(?=\W|$)/g, '$1').trim();
const runSaid = (turn) => String(turn.reply || '').split('\n').map(unmark)
  .find(Boolean) || '';
// the whole reply of a run, one paragraph, without its Markdown marks (a sub-line opened)
const runWords = (turn) => String(turn.reply || '').split('\n').map(unmark)
  .filter(Boolean).join(' ');

// what a run with news said under its row, all of it as one paragraph: the sentence it sent the user with notify (G71: the news itself,
// not the reply's account of it, "I sent you a notification"), else its reply
const newsWords = (turn) => runWords({ reply: notifyText(turn) }) || runWords(turn);

// what a run says in a row's list: its words; a run the brain ended quiet "nothing new"; one that ended with no words "done"
const runSum = (turn) => (turn.quiet ? '' : runSaid(turn)) || t(turn.quiet ? 'sysop.runs_nothing_new' : 'sysop.runs_done');

// The words of a row's line for its ended runs: the range, then what they said, from the runs alone (the same runs read the same words in
// every snapshot). Runs with news are counted with the time of the last one ("2 changes, 05:13"); else the row reads what its last run with
// words said ("pulse ok": a first run, a single one, or one that says it again); "nothing new" only when every run ended quiet.
// `is-count`: a count, which a narrow row keeps whole (a reply gives way first)
function rowSummary(done) {
  const nums = runNums(done);
  const news = done.filter(isNews);
  if (news.length) {
    const lastNews = news[news.length - 1];
    return { nums, said: { text: t('sysop.runs_changes', { n: news.length }), cls: 'run-said is-count', tail: `, ${fmtClock(runAt(lastNews))}`,
      tailCls: 'run-at' }, news };
  }
  const spoke = done.filter((r) => !r.quiet).pop();
  if (spoke) return { nums, said: { text: runSum(spoke), cls: 'run-said' }, news: [] };
  return { nums, said: { text: t('sysop.runs_nothing_new'), cls: 'run-said is-count' }, news: [] };
}

// A run with news under its row's line (G71): its whole sentence at the chat's reading size, wrapping, its time last and dim as every run
// line has it. Past 3 lines (4 on a panel narrower than 420 px, where 3 would cut a 140-character sentence) it is clamped with "more",
// which shows the rest ("less" clamps it again). Whether it is clamped is measured
// (a ResizeObserver, so a narrower panel measures again) and kept by run, so a redraw draws the same class and morph keeps the node.
const clampedNews = new Set();
let newsSizer = null;
function measureNews(sub) {
  const words = sub.querySelector('.run-sub-body');
  if (!words || sub.classList.contains('is-full')) return;
  const over = words.scrollHeight > words.clientHeight + 1;
  const key = `news-${sub.dataset.gid}`;
  if (over) clampedNews.add(key);
  else clampedNews.delete(key);
  sub.classList.toggle('is-clamped', over);
}
function watchNews(sub) {
  if (typeof ResizeObserver !== 'function') return;
  if (!newsSizer) {
    newsSizer = new ResizeObserver((seen) => { for (const e of seen) { const sub = e.target.closest('.run-sub'); if (sub) measureNews(sub); } });
    // a clamped box keeps its size when the page's font arrives and the words get shorter: measure them again then
    if (document.fonts && document.fonts.addEventListener) {
      document.fonts.addEventListener('loadingdone', () => { if (dom.sysopFeedEl) dom.sysopFeedEl.querySelectorAll('.run-sub').forEach(measureNews); });
    }
  }
  const body = sub.querySelector('.run-sub-body');
  if (body) newsSizer.observe(body);
}
function renderNewsLine(turn) {
  const key = `news-${turn.id}`;
  const open = openRuns.has(key);
  const li = document.createElement('li');
  li.dataset.gid = turn.id || '';
  const sub = document.createElement('div');
  sub.className = `run-sub${open ? ' is-full' : ''}${open || clampedNews.has(key) ? ' is-clamped' : ''}`;
  sub.dataset.gid = turn.id || '';
  if (notified(turn)) {
    // a run that notified the user: the bell of a notification in the row's glyph column, in the colour of news that came to them
    const bell = document.createElement('span');
    bell.className = 'run-sub-bell';
    bell.setAttribute('aria-hidden', 'true');
    bell.innerHTML = ICO_BELL_SVG;
    sub.classList.add('is-notified');
    sub.append(bell);
  }
  // the time ends the sentence, dim, as on every run line; a clamped one shows it on the line of "more"
  const body = document.createElement('span');
  body.className = 'run-sub-body';
  const words = document.createElement('span');
  words.className = 'run-sub-text';
  words.appendChild(linkTabs(newsWords(turn)));
  const at = document.createElement('span');
  at.className = 'run-sub-at';
  at.textContent = fmtClock(runAt(turn));
  body.append(words, ' ', at);
  // "more" is drawn always and shown only on a clamped sentence: a redraw never adds or takes a node away
  const more = document.createElement('button');
  more.type = 'button';
  more.className = 'run-sub-more';
  more.dataset.focus = key;
  more.textContent = t(open ? 'sysop.news_less' : 'sysop.news_more');
  more.dataset.at = at.textContent;
  more.setAttribute('aria-expanded', String(open));
  // it reads all it needs from the DOM: a row kept across redraws (morph) keeps the listener of its first drawing
  more.addEventListener('click', () => toggleNewsLine(more));
  sub.append(body, more);
  li.appendChild(sub);
  watchNews(sub);
  return li;
}

function toggleNewsLine(more) {
  const sub = more.closest('.run-sub');
  if (!sub) return;
  const now = !sub.classList.contains('is-full');
  sub.classList.toggle('is-full', now);
  more.setAttribute('aria-expanded', String(now));
  more.textContent = t(now ? 'sysop.news_less' : 'sysop.news_more');
  const key = `news-${sub.dataset.gid}`;
  if (now) openRuns.add(key);
  else { openRuns.delete(key); measureNews(sub); }
}

function runStopButton(run) {
  const btn = document.createElement('button');
  btn.type = 'button';
  btn.className = 'run-stop';
  btn.dataset.focus = 'run-stop';
  btn.dataset.gid = run.id || '';
  btn.textContent = t('sysop.run_stop');
  const n = runNumber(run);
  const label = n ? t('sysop.run_stop_title', { name: runName(run), n }) : t('sysop.run_stop_title_any', { name: runName(run) });
  btn.title = label;
  btn.setAttribute('aria-label', label);
  // it reads its goal from the DOM: a row kept across redraws (morph) keeps the listener of its first drawing
  btn.addEventListener('click', () => { if (btn.dataset.gid) stopSysop(btn.dataset.gid); });
  return btn;
}

// `member`: the row inside a shared line's detail (renderSharedRow): the same row, without the turn's frame
export function renderRunRow(row, member = false) {
  const first = row.runs[0];
  const live = row.runs.find((r) => r.running) || row.runs.find((r) => r.state === 'queued') || null;
  const done = row.runs.filter((r) => !isLiveRun(r));
  // the runs that failed for a host or brain reason are said by their dim lines (or, when no run of the row did more, by the line itself);
  // the row's words are those of the others
  const ok = done.filter((r) => !isHostFail(r));
  const fails = failGroups(done);
  for (const r of row.runs) rowRuns.set(r.id, row);
  const el = document.createElement('div');
  el.className = `${member ? 'run-member' : 'turn turn-run'} run-group${live && live.running ? ' running' : ''}`;
  const onlyFail = !live && !ok.length && fails.length === 1;
  el.dataset.state = live ? (live.running ? 'running' : 'queued') : 'done';
  el.dataset.gid = first.id || '';
  el.dataset.gids = row.runs.map((r) => r.id).join(' ');
  if (live) el.dataset.live = live.id || '';
  const sum = ok.length ? rowSummary(ok) : null;
  // only failures, one cause, nothing going (onlyFail): the line names the runs, "Pulse · run 5 · 11:30", and the dim line under it says
  // the reason alone, "failed: out of quota until 00:20" (two short lines: a 300 px panel cuts one long one)
  let words = [runName(first)];
  if (live) {
    // the range takes the run that goes ("runs 1–4"), what the ended runs said stays, and the run's state takes the place of "last"
    words.push(runNums(row.runs));
    if (sum) words.push(sum.said);
    const lg = live.running ? liveGoals.get(live.id) : null;
    const step = live.running ? (lg ? liveLine(lg, live) : liveActionOf(live)) || t('sysop.live_thinking') : t('sysop.run_queued');
    words.push({ text: step, cls: 'run-state', since: live.running ? Number(live.started) || 0 : 0 });
  } else if (onlyFail) {
    words.push(runNums(done), whenWord(done));
  } else {
    // "last 05:17": a very narrow panel keeps the time and leaves out the word before it (both languages put the time last); the range is
    // every run of the row, the failed ones too. A single run reads its own time without "last", and a change's time is said once: when
    // the last change is the row's last time, the count goes without it ("1 change · last 11:27", never "1 change, 11:27 · last 11:27")
    const when = whenWord(done, 'run-last');
    let said = sum ? sum.said : { text: t('sysop.runs_failed', { runs: '' }).trim(), cls: 'run-said is-count' };
    if (said.tail && said.tail === `, ${when.tail}`) said = { ...said, tail: '' };
    words.push(runNums(done), said, when);
  }
  words = words.filter(Boolean);
  const detail = document.createElement('div');
  const list = document.createElement('ol');
  list.className = 'run-list';
  const key = `group-${first.id}`;
  // each run once: the runs with news drawn as sub-lines under the line are not listed again (the ones behind "+N earlier" are), and a
  // range never reaches across one of them
  const news = sum ? sum.news : [];
  const shownNews = allRuns.has(`news-${first.id}`) ? news : news.slice(-NEWS_CAP);
  const subIds = new Set(shownNews.map((r) => r.id));
  const listed = done.filter((r) => !subIds.has(r.id));
  const shown = allRuns.has(key) ? listed : listed.slice(-RUNS_CAP);
  // the runs, and the runs that repeat a reply as one range with it ("runs 1–5 · 03:02 – 03:06 · pulse ok")
  const spans = [];
  let prev = -2;
  for (const turn of shown) {
    const words = runSum(turn);
    const at = done.indexOf(turn);
    const span = at === prev + 1 ? spans[spans.length - 1] : null;
    prev = at;
    if (span && !span.runs[0].quiet && !notified(span.runs[0]) && isRepeat(turn)) { span.runs.push(turn); span.words = words; }
    else if (span && turn.folded && turn.quiet && span.runs.every((r) => r.quiet && !notified(r))) span.runs.push(turn);   // a folded quiet range
    else spans.push({ words, runs: [turn] });
  }
  for (const { words, runs } of spans) {
    const li = document.createElement('li');
    const head = document.createElement('span');
    head.className = 'run-word';
    const nums = runs.length === 1 && !runNumber(runs[0]) ? '' : runNums(runs);
    const when = runs.length === 1 ? fmtClock(runAt(runs[0])) : clockSpan(runAt(runs[0]), runAt(runs[runs.length - 1]));
    head.textContent = [nums, when].filter(Boolean).join(' · ');
    const said = document.createElement('span');
    said.className = 'run-sum';
    // a run alone in its span says all its words (a baseline's lines, a notify's sentence); a range its repeated words; a failed run its
    // sentence in the box language
    if (isHostFail(runs[0])) failSaid(li, said, runs[0]);
    else said.textContent = (runs.length === 1 && !runs[0].quiet && newsWords(runs[0])) || words;
    li.append(head, said);
    list.appendChild(li);
  }
  if (shown.length) detail.appendChild(list);
  // "Show all N" after the list: the earlier runs come above the ones shown, in time order
  if (shown.length < listed.length) {
    const more = document.createElement('button');
    more.type = 'button';
    more.className = 'run-more';
    more.dataset.focus = 'run-more';
    more.textContent = t('sysop.runs_show_all', { n: runCount(listed) });
    more.addEventListener('click', () => {
      allRuns.add(key);
      const fresh = rowRuns.get(first.id);
      if (!fresh || !el.parentNode) return;
      // drawn again in its place: what is above it stays, the list grows under the line; the focus goes to the first run shown now
      const now = renderRunRow(fresh, member);
      el.replaceWith(now);
      const runs = now.querySelector('.run-list');
      if (runs) { runs.tabIndex = -1; runs.focus({ preventScroll: true }); }
    });
    detail.appendChild(more);
  }
  // what the schedule does over its runs, and its Instructions under them: the same while a run goes and after (the last run's)
  const ofRow = live || row.runs[row.runs.length - 1];
  const about = runAboutEl(ofRow, key);
  if (about) detail.insertBefore(about, detail.firstChild);
  detail.append(...instructionsDisclosure(key, ofRow));
  const [line, opened] = runDisclosure(key, first.source, words, '', detail, t(live ? 'sysop.run_details' : 'sysop.runs_details'), true);
  // the line, and while a run goes its quiet Stop beside it: that run only, the schedule goes on (the composer's Stop is the user's)
  const head = document.createElement('div');
  head.className = 'run-head';
  head.appendChild(line);
  if (live && live.running) head.appendChild(runStopButton(live));
  el.appendChild(head);
  // the failed groups' dim lines
  const failSubs = fails;
  if (news.length || failSubs.length) {
    const subs = document.createElement('ol');
    subs.className = 'run-subs';
    if (shownNews.length < news.length) {
      const li = document.createElement('li');
      const more = document.createElement('button');
      more.type = 'button';
      more.className = 'run-earlier';
      more.dataset.focus = 'run-earlier';
      more.textContent = t('sysop.runs_earlier', { n: news.length - shownNews.length });
      more.addEventListener('click', () => {
        allRuns.add(`news-${first.id}`);
        const fresh = rowRuns.get(first.id);
        if (!fresh || !el.parentNode) return;
        const now = renderRunRow(fresh, member);
        el.replaceWith(now);
        // the focus goes to the news list, now from its first one (a sentence is not a control; its "more" is shown only when clamped)
        const list = now.querySelector('.run-subs');
        if (list) { list.tabIndex = -1; list.focus({ preventScroll: true }); }
      });
      li.appendChild(more);
      subs.appendChild(li);
    }
    shownNews.map((turn) => ({ at: runAt(turn), li: () => renderNewsLine(turn) }))
      .concat(failSubs.map((g) => ({ at: runAt(g.runs[0]), li: () => renderFailLine(g, false, onlyFail) })))
      .sort((a, b) => a.at - b.at).forEach((x) => subs.appendChild(x.li()));
    el.appendChild(subs);
  }
  el.appendChild(opened);
  if (live && live.running) {
    // the running run's approval card comes here (renderSysopFeed): an empty host takes no room
    const host = document.createElement('div');
    host.className = 'turn-sysop run-host';
    el.appendChild(host);
  }
  return el;
}

// The line the quiet schedules of a stretch share (shareQuiet): each schedule with its own words, the ones that say the same joined,
// "Watch: nothing new · Pulse: pulse ok · 9 runs · last 07:16" (G72). "Nothing new" is only for a schedule whose runs there all ended
// quiet; one that spoke reads what its last run with words said, as its row does. From 4 schedules "4 schedules · 23 runs · nothing new
// · last 07:16", and without the words when not all of them were quiet. It opens to one line per schedule, each its own row (its range
// and what it said), which opens as that row does. Every run is counted once: a schedule is here or in a row of its own, never both.
const SHARED_NAMES = 3;
// a long reply's first clause, as a line several schedules share says it: "Baseline saved: alpha and beta are idle…" is "Baseline saved"
// (its row, opened, has all of it); a short one ("pulse ok"), or one with no clause, is kept (a narrow line gives way at its end)
const SHARED_WORDS = 24;
const gist = (text) => {
  if (text.length <= SHARED_WORDS) return text;
  const m = /^(.{6,40}?)(?:\s*[:;\u2014]\s|\.\s|,\s)/u.exec(text);
  return m ? m[1] : text;
};
function sharedWords(rows) {
  const groups = [];
  for (const row of rows) {
    // a schedule whose runs here all failed for a host or brain reason has no words: its failed line says it (G79)
    const ok = row.runs.filter((r) => !isHostFail(r));
    if (!ok.length) continue;
    const spoke = ok.filter((r) => !r.quiet).pop();
    const said = spoke ? gist(runSum(spoke)) : t('sysop.runs_nothing_new');
    const g = groups.find((x) => x.said === said);
    if (g) g.names.push(runName(row.runs[0]));
    else groups.push({ said, names: [runName(row.runs[0])], quiet: !spoke });
  }
  return groups;
}
function renderSharedRow(group) {
  const runs = group.runs;
  const el = document.createElement('div');
  el.className = 'turn turn-run run-group run-shared';
  el.dataset.state = 'done';
  el.dataset.gid = group.rows[0].runs[0].id || '';
  el.dataset.gids = group.rows.flatMap((r) => r.runs.map((x) => x.id)).join(' ');
  const groups = sharedWords(group.rows);
  // the runs that failed for a host or brain reason, by cause across the schedules: "Watch, Pulse · run 5 · failed: out of quota until
  // 00:20" said once (G79). When no schedule here did more, the shared line is that line itself
  const fails = failGroups(runs);
  const count = { text: t('sysop.runs_count', { n: runCount(runs) }), cls: 'run-n' };
  // a narrow panel leaves the time out (run-at), so each schedule's words stay whole; opened, its rows' lists have the times
  const when = whenWord(runs, 'run-last run-at', Math.max(...runs.map(runAt)));
  // "Watch, Disk: nothing new": the names, then the words they share. "Nothing new" stays whole; the replies give way together (a
  // long one is said by its first clause, gist)
  const said = (g) => ({ text: g.said, head: t('sysop.runs_said_by', { names: g.names.join(', ') }), headCls: 'run-name', said: true,
    cls: g.quiet ? 'run-said is-count' : 'run-said' });
  const onlyFail = !groups.length && fails.length === 1;
  const words = onlyFail
    ? [{ text: namesOf(fails[0].runs), cls: 'run-name' }, sharedNums(fails[0].runs), whenWord(runs)]
    : group.rows.length > SHARED_NAMES
    ? [t('sysop.runs_schedules', { n: group.rows.length }), count,
      groups.length === 1 && groups[0].quiet ? { text: groups[0].said, cls: 'run-said is-count' } : '', when]
    : [...groups.map(said), count, when];
  const detail = document.createElement('div');
  detail.classList.add('run-members');
  if (onlyFail) {
    // the failed runs one tap away, each with its sentence; the rows still keep them (rowRuns), drawn only to be found again
    for (const row of group.rows) for (const r of row.runs) rowRuns.set(r.id, row);
    detail.appendChild(failList(runs));
  } else for (const row of group.rows) detail.appendChild(renderRunRow(row, true));
  const source = group.rows.every((r) => r.runs[0].source === 'trigger') ? 'trigger' : 'schedule';
  const [line, opened] = runDisclosure(`shared-${el.dataset.gid}`, source, words, '', detail, t('sysop.runs_details'), true);
  const head = document.createElement('div');
  head.className = 'run-head';
  head.appendChild(line);
  el.appendChild(head);
  if (fails.length) {
    const subs = document.createElement('ol');
    subs.className = 'run-subs';
    for (const g of fails) subs.appendChild(renderFailLine(g, true, onlyFail));
    el.appendChild(subs);
  }
  el.appendChild(opened);
  return el;
}

// The start of a step's result as the user reads it: without the frame markers of a screen, and for a failed step only its reason (not the
// words that tell the brain what to do next); a coded refusal (every_too_short) in the page's language, its English the fallback
export function actResult(a) {
  if (a && !a.ok && a.code && refusalWords(a.code, a.fields)) return refusalWords(a.code, a.fields);
  let s = String((a && a.summary) || '').replace(/\[screen of [^\]\n]*\]\n?/g, '\n').replace(/\n?\[end of screen [^\]\n]*\]/g, '');
  s = s.replace(/^\s*(error|timeout):\s*/, '');
  if (a && !a.ok) s = s.trim().split('\n')[0].split(/\.\s+(?:Nothing was|Do not|Say what|say what|Say so|say so)/)[0];
  return s.replace(/[ \t]+\n/g, '\n').replace(/\n{3,}/g, '\n\n').trim();
}

// The words of a step that did not do what its name says: a create that was refused, a wait whose text never came
function actWordsFor(a) {
  const args = (a.act && a.act.args) || {};
  if (!a.ok && (a.fn === 'schedule' || a.fn === 'trigger') && (args.action || 'create') === 'create') return t(`sysop.act_${a.fn}_not_created`);
  if (!a.ok && a.fn === 'done') return t('sysop.act_done_not');
  if (a.outcome === 'timeout' && a.fn === 'wait') return t('sysop.act_wait_timeout', { n: Number(args.seconds) >= 0 ? Number(args.seconds) : 2 });
  return actWords(a.act, false) || a.label || t('sysop.act_step');
}

// One step of a turn: its mark and words, and its result behind a disclosure (a failed step shows it from the start, a timeout is neutral)
function renderActRow(gid, i, a) {
  const li = document.createElement('li');
  const pending = a.state === 'chosen' || a.state === 'running' || a.state === 'waiting';
  const timeout = !pending && a.outcome === 'timeout';
  li.className = pending ? 'live' : (timeout ? 'timeout' : (a.ok ? 'ok' : 'err'));
  if (a.state) li.dataset.state = a.state;
  const glyph = pending ? (a.state === 'waiting' ? '⏸' : '…') : (timeout ? '–' : (a.ok ? '✓' : '✕'));
  const result = pending ? '' : actResult(a);
  const words = actWordsFor(a);
  if (!result) {
    const mark = document.createElement('span');
    mark.className = 'turn-act-mark';
    mark.setAttribute('aria-hidden', 'true');
    mark.textContent = glyph;
    li.append(mark, linkTabs(words));
    return li;
  }
  const key = `${gid}:${i}`;
  const open = actRowOpen.has(key) ? actRowOpen.get(key) : !a.ok;
  const rid = `turn-act-${String(gid).replace(/[^\w-]/g, '_')}-${i}`;
  const btn = document.createElement('button');
  btn.type = 'button';
  btn.className = 'turn-act-mark turn-act-open';
  btn.dataset.focus = `act-${i}`;
  btn.setAttribute('aria-expanded', String(open));
  btn.setAttribute('aria-controls', rid);
  btn.setAttribute('aria-label', `${words}: ${t(open ? 'sysop.act_result_hide' : 'sysop.act_result_show')}`);
  btn.textContent = glyph;
  const head = document.createElement('span');
  head.className = 'turn-act-words';
  head.appendChild(linkTabs(words));
  const res = document.createElement('div');
  res.className = 'turn-act-result';
  res.id = rid;
  res.hidden = !open;
  res.textContent = result;
  btn.dataset.key = key;
  btn.dataset.words = words;
  btn.addEventListener('click', () => toggleActResult(btn));
  li.classList.add('has-result');
  li.append(btn, head, res);
  return li;
}

// Open or close a step's result. It reads all it needs from the DOM: a row kept across redraws (morph) keeps the listener of its first
// drawing, so nothing of that drawing is closed over
function toggleActResult(btn) {
  const res = btn.parentNode && btn.parentNode.querySelector('.turn-act-result');
  if (!res) return;
  const now = res.hidden;
  res.hidden = !now;
  actRowOpen.set(btn.dataset.key, now);
  btn.setAttribute('aria-expanded', String(now));
  btn.setAttribute('aria-label', `${btn.dataset.words}: ${t(now ? 'sysop.act_result_hide' : 'sysop.act_result_show')}`);
}

// ---- Prose already shown is never rewritten (G85). A turn's reply, once its goal is final (done, failed, stopped), is frozen by goal id:
// every redraw puts back the same element, with the same text, and its words are kept in localStorage, so a reload (a switch of the
// language is one) draws the words the user read. What happened after is a dim line appended under them, once: the end of a goal whose
// words were already shown ("Interrupted by a restart."), "quota back 13:21". Before the goal is final its words are kept too: a snapshot
// or a replay without them (a reconnect, a restart of the Sysop) never blanks or shortens what was shown.
const SHOWN_KEY = 'sb.sysop.shownProse';
const SHOWN_MAX = 300;
let shownStore = null;          // gid -> { text, after: [lines], back }: the frozen words of the final turns
const shownEls = new Map();     // gid -> { el, lines }: the element they are drawn in, and how many appended lines it has
const shownLive = new Map();    // gid -> the words last shown of a goal that is not final yet
function shownWords() {
  if (shownStore) return shownStore;
  shownStore = new Map();
  try {
    const o = JSON.parse(localStorage.getItem(SHOWN_KEY) || '{}') || {};
    for (const [k, v] of Object.entries(o)) {
      if (v && typeof v.text === 'string') shownStore.set(k, { text: v.text, after: Array.isArray(v.after) ? v.after.map(String) : [], back: String(v.back || '') });
    }
  } catch { /* nothing kept */ }
  return shownStore;
}
function keepShown() {
  const m = shownWords();
  while (m.size > SHOWN_MAX) m.delete(m.keys().next().value);
  try { localStorage.setItem(SHOWN_KEY, JSON.stringify(Object.fromEntries(m))); } catch { /* kept for this page */ }
}
// the goals a snapshot no longer lists leave the page's memory (their words stay kept, for a reload)
function pruneShown(ids) {
  for (const gid of Array.from(shownEls.keys())) if (!ids.has(gid)) shownEls.delete(gid);
  for (const gid of Array.from(shownLive.keys())) if (!ids.has(gid)) shownLive.delete(gid);
}
const isFinal = (turn) => Boolean(turn && !turn.running && ['done', 'failed', 'stopped'].includes(turn.state));
// `after` shows all `before` showed (less its last 2 characters: a streaming cursor, a half-drawn Markdown mark)
const extendsText = (before, after) => after.startsWith(before.slice(0, Math.max(0, before.length - 2)));

// The reply element of a turn: `text` is what this snapshot gives (the live reply while it runs, the end's words after), `back` the dim
// line a failure gets once its cause has passed. Returns null when nothing was ever shown.
function shownReply(turn, text, streaming = false, back = '') {
  const gid = String(turn.id || '');
  const store = shownWords();
  let rec = gid ? store.get(gid) : null;
  if (!rec) {
    const was = shownLive.get(gid) || '';
    let main = text || was;
    const after = [];
    if (text && was && !extendsText(was, text)) {
      if (was.startsWith(text)) main = was;                   // a replay drawing again from its start
      else if (isFinal(turn) && turn.state !== 'done') {     // a failure or a stop after words already shown: said under them
        main = was;
        after.push(text);
      }
    }
    if (!main) return null;
    if (!gid || !isFinal(turn)) {
      if (gid) shownLive.set(gid, main);
      return renderReplyText(main, streaming && main === text);
    }
    rec = { text: main, after, back: '' };
    store.set(gid, rec);
    shownLive.delete(gid);
    keepShown();
  }
  if (back && !rec.back) {
    rec.back = back;
    keepShown();
  }
  const lines = [...rec.after, rec.back].filter(Boolean);
  let drawn = shownEls.get(gid);
  if (!drawn) {
    drawn = { el: renderReplyText(rec.text, false), lines: 0 };
    shownEls.set(gid, drawn);
  }
  for (const line of lines.slice(drawn.lines)) {
    const p = document.createElement('p');
    p.className = 'turn-reply-after';
    p.textContent = line;
    drawn.el.appendChild(p);
  }
  drawn.lines = lines.length;
  return drawn.el;
}

// the times the brain worked again: a goal or run that ended done, and the breaker's resumes (renderSysopFeed)
let backTimes = [];
// a goal that failed for the brain (out of quota, signed out, overloaded) whose cause has passed since: "quota back 13:21"
function backLine(turn) {
  const m = /^brain_(?:paused_)?(quota|login|overloaded)$/.exec(String(turn.error_code || ''));
  if (!m || turn.state !== 'failed' || turn.running) return '';
  const end = Number(turn.ended) || Number(turn.started) || 0;
  const at = backTimes.find((ms) => ms > end);
  return at ? t(`sysop.fail_back_${m[1]}`, { time: hhmm(at) }) : '';
}

export function renderTurn(turn) {
  const el = document.createElement('div');
  el.className = `turn${turn.running ? ' running' : ''}`;
  el.dataset.state = turn.state || '';
  el.dataset.gid = turn.id || '';

  if (turn.source === 'schedule' || turn.source === 'trigger') {
    // a goal the Sysop started itself (one of its automations): one dim line, never a bubble of the user's words. Its reply is drawn
    // under it only when the run had news; a run that is going shows its live step on the line itself.
    el.classList.add('turn-run');
    const lg = turn.running ? liveGoals.get(turn.id) : null;
    const step = turn.running ? (lg ? liveLine(lg, turn) : liveActionOf(turn)) || t('sysop.live_working') : '';
    const words = [runName(turn), runNumber(turn) ? t('sysop.run_n', { n: runNumber(turn) }) : '', fmtClock(runAt(turn))];
    const detail = document.createElement('div');
    const about = runAboutEl(turn, turn.id);
    if (about) detail.appendChild(about);
    if (turn.quiet && turn.reply) {
      const sum = document.createElement('div');
      sum.className = 'run-sum';
      sum.textContent = turn.reply;
      detail.appendChild(sum);
    }
    const ended = !turn.running && turn.state !== 'queued' && !(turn.quiet && turn.state === 'done');
    if (ended) {
      // a run with news, a failure or a stop: its line and its words right under it, two rows at most; its steps and how long it took
      // are behind the line, with what it was asked
      if (turn.state === 'failed' || turn.state === 'stopped') words.push(endWord(turn));
      const acts = Array.isArray(turn.actions) ? turn.actions : [];
      const notes = turnAsides(turn);
      if (acts.length || notes.length) {
        const steps = document.createElement('ol');
        steps.className = 'turn-acts';
        acts.map((a, i) => ({ at: Number(a.ts) || 0, row: () => renderActRow(turn.id, i, a) }))
          .concat(notes.map((n) => ({ at: Number(n.ts) || 0, row: () => renderNoteRow(n) })))
          .sort((x, y) => x.at - y.at).forEach((r) => steps.appendChild(r.row()));
        detail.appendChild(steps);
      }
    }
    // how the run ended ("Done 5s") closes it: after its reply when it has one, so an opened run reads steps, reply, end (G62)
    const foot = ended ? renderTurnFoot(turn, null) : null;
    if (foot && !turn.reply) detail.appendChild(foot);
    detail.append(...instructionsDisclosure(`turn-${turn.id}`, turn));
    const after = foot && turn.reply ? [foot] : [];
    for (const f of after) f.classList.add('run-foot');
    el.append(...runDisclosure(turn.id, turn.source, words, step, detail, t('sysop.run_details'), false, after));
    if (ended) {
      const rep = turn.reply ? shownReply(turn, goalErrorText(turn.error_code, turn.reply, turn.source, turn)) : null;
      if (rep) {
        rep.dataset.state = turn.state || 'done';
        rep.classList.add('run-news');
        el.appendChild(rep);
      }
      el.append(...after);
      return el;
    }
    if (turn.running || (turn.quiet && turn.state === 'done')) {
      // the running run's approval card comes here (renderSysopFeed): an empty host takes no room
      if (turn.running) {
        const host = document.createElement('div');
        host.className = 'turn-sysop run-host';
        el.appendChild(host);
      }
      return el;
    }
  } else if (turn.source === 'ui') {
    // a UI-triggered command: a compact formatted command card, never a user chat bubble
    const card = document.createElement('div');
    card.className = 'turn-ui-cmd';
    const ico = document.createElement('span');
    ico.className = 'turn-ui-cmd-ico';
    ico.innerHTML = ICO_BOLT_SVG;
    const txt = document.createElement('div');
    txt.className = 'turn-ui-cmd-text';
    const headRow = document.createElement('div');
    headRow.className = 'turn-ui-cmd-head';
    const tag = document.createElement('span');
    tag.className = 'turn-ui-cmd-tag';
    tag.textContent = t('sysop.ui_action_tag');
    const lbl = document.createElement('span');
    lbl.className = 'turn-ui-cmd-label';
    lbl.textContent = turn.ui_label || String(turn.prompt || '').split('\n')[0].trim();
    headRow.append(tag, lbl);
    txt.appendChild(headRow);
    if (turn.prompt) {
      const open = openTurnPrompts.has(turn.id);
      const tog = document.createElement('button');
      tog.type = 'button';
      tog.className = 'turn-ui-cmd-toggle';
      tog.dataset.focus = 'prompt';
      tog.setAttribute('aria-expanded', String(open));
      tog.append(glyph(open), document.createTextNode(` ${t('sysop.ui_action_prompt')}`));
      const body = document.createElement('pre');
      body.className = 'turn-ui-cmd-prompt';
      body.hidden = !open;
      body.textContent = turn.prompt;
      tog.addEventListener('click', () => {
        const now = body.hidden;
        body.hidden = !now;
        if (now) openTurnPrompts.add(turn.id);
        else openTurnPrompts.delete(turn.id);
        setExpanded(tog, now);
      });
      headRow.appendChild(tog);
      txt.appendChild(body);
    }
    const meta = document.createElement('div');
    meta.className = 'turn-meta';
    meta.append(agoSpan(turn.started));
    card.append(ico, txt);
    el.append(card, meta);
  } else if (turn.prompt) {
    const ask = document.createElement('div');
    ask.className = 'turn-ask';
    const bubble = document.createElement('div');
    bubble.className = 'turn-ask-bubble';
    bubble.textContent = turn.prompt;
    const meta = document.createElement('div');
    meta.className = 'turn-meta';
    if (turn.source === 'voice') meta.insertAdjacentHTML('beforeend', MIC_SVG);
    meta.append(agoSpan(turn.started));
    ask.append(bubble, meta);
    el.appendChild(ask);
  }

  const said = document.createElement('div');
  said.className = 'turn-sysop';
  const head = document.createElement('div');
  head.className = 'turn-sysop-head';
  head.appendChild(makeMiniPixelIcon('sysop'));
  const who = document.createElement('span');
  who.className = 'turn-who';
  who.textContent = t('sysop.sysop_name');
  head.appendChild(who);
  const lg = turn.running ? liveGoals.get(turn.id) : null;
  const live = lg ? liveTurnParts(lg, turn) : null;
  const acts = live ? live.acts : (Array.isArray(turn.actions) ? turn.actions : []);
  const notes = live ? live.notes : turnAsides(turn);
  let list = null;
  if (acts.length || notes.length) {
    const failed = acts.filter((a) => !a.ok).length;
    // a step that failed is shown, with why: the list opens by itself, unless the user closed it
    const open = openTurnActions.has(turn.id) || (failed > 0 && !closedTurnActions.has(turn.id));
    const tog = document.createElement('button');
    tog.type = 'button';
    tog.className = 'turn-acts-toggle';
    tog.dataset.focus = 'acts';
    tog.setAttribute('aria-expanded', String(open));
    tog.append(glyph(open), document.createTextNode(` ${t('sysop.steps_count', { n: acts.length + notes.length })}${failed ? ` · ${t('sysop.n_failed', { n: failed })}` : ''}`));
    list = document.createElement('ol');
    list.className = 'turn-acts';
    list.hidden = !open;
    // the steps and the notes in the order they began; a step keeps its index (its open result is keyed by it)
    const rows = acts.map((a, i) => ({ at: Number(live ? a.at : a.ts) || 0, row: () => renderActRow(turn.id, i, a) }))
      .concat(notes.map((n) => ({ at: Number(live ? n.at : n.ts) || 0, row: () => renderNoteRow(n) })));
    rows.sort((x, y) => x.at - y.at).forEach((r) => list.appendChild(r.row()));
    tog.addEventListener('click', () => {
      const now = list.hidden;
      list.hidden = !now;
      if (now) { openTurnActions.add(turn.id); closedTurnActions.delete(turn.id); } else { openTurnActions.delete(turn.id); closedTurnActions.add(turn.id); }
      setExpanded(tog, now);
    });
    const dot = document.createElement('span');
    dot.className = 'turn-sep';
    dot.textContent = '·';
    head.append(dot, tog);
  }
  said.appendChild(head);
  if (list) said.appendChild(list);

  const ended = turn.running ? '' : goalErrorText(turn.error_code, turn.reply, turn.source, turn);
  const streaming = Boolean(turn.running && live && live.reply && live.reply.streaming);
  const rep = shownReply(turn, turn.running ? ((live && live.reply && live.reply.text) || '') : ended, streaming, backLine(turn));
  if (rep) {
    rep.dataset.state = turn.running ? (streaming ? 'streaming' : 'running') : (turn.state || 'done');
    said.appendChild(rep);
  }
  said.appendChild(renderTurnFoot(turn, live));
  if (resendable(turn)) {
    // a user's goal the box dropped (a restart, a full queue, the service stopped), or one that did not finish: its words come back in
    // one tap (G59, G74)
    // once sent again, its foot says so and the buttons go (G81)
    if (resentTurns().has(turn.id)) el.dataset.resent = '1';
    else said.appendChild(renderResendRow(turn));
  }
  el.appendChild(said);
  return el;
}

// the brain's own failures (out of quota, not logged in, overloaded): its words were fine, so only "Try again" (G81)
const BRAIN_RETRY = ['brain_quota', 'brain_paused_quota', 'brain_login', 'brain_paused_login', 'brain_overloaded'];
const tryOnly = (turn) => didNotFinish(turn) || BRAIN_RETRY.includes(turn && turn.error_code);
// The failures where the goal itself never ran to its end through no fault of its words: the user can send it again as it was.
// Timer runs never come here (their branch of renderTurn returns first): nobody sends a run again.
const RESEND_CODES = new Set(['lost', 'queue_full', 'service_stopped', 'incomplete', ...BRAIN_RETRY]);
const resendable = (turn) => Boolean(turn && !turn.running && turn.state === 'failed' && RESEND_CODES.has(turn.error_code)
  && turn.prompt && turn.source !== 'schedule' && turn.source !== 'trigger' && turn.source !== 'ui');

// the turns already sent again, kept across a reload (the newest 50), so the lost one stays a dim record that says so
const RESENT_KEY = 'swarmbox-sysop-resent';
let resentCache = null;
function resentTurns() {
  if (!resentCache) {
    let ids = [];
    try { ids = JSON.parse(localStorage.getItem(RESENT_KEY) || '[]'); } catch (_) { /* a broken value is no list */ }
    resentCache = new Set(Array.isArray(ids) ? ids.map(String) : []);
  }
  return resentCache;
}
function markResent(id) {
  const set = resentTurns();
  set.add(id);
  try { localStorage.setItem(RESENT_KEY, JSON.stringify([...set].slice(-50))); } catch (_) { /* storage off: this page remembers */ }
}

// one request per turn: a second tap while the first is out does nothing (as the composer's own send, G52)
const resending = new Set();

// The sysop's login as the last snapshot said it (sysop-store.mjs readSysopLogin), and the newest goal of the user that failed for want
// of one: Connect offers it again once connected (sysop-connect.js)
let currentLogin = null;
const LOGIN_CODES = new Set(['brain_login', 'brain_paused_login']);
function lastLoginFailure() {
  const turns = Array.from(lastTurns.values()).filter((x) => x && x.state === 'failed' && LOGIN_CODES.has(x.error_code) && resendable(x));
  const last = turns.sort((a, b) => (Number(b.started) || 0) - (Number(a.started) || 0))[0];
  return last ? { prompt: last.prompt, session: getActiveSessionId() } : null;
}
// a goal that failed as not logged in, while Connect would give the brain a login it has not had since: a host token (env) is not
// Connect's to fix, and a goal older than the saved login failed before it
function connectFixes(turn) {
  const login = currentLogin;
  if (!turn || !LOGIN_CODES.has(turn.error_code) || !login || !login.connect || login.via === 'env') return false;
  return login.via === 'none' || (Number(turn.ended) || Number(turn.started) || 0) > (Number(login.saved) || 0);
}

// "Send again · Edit" under a lost turn's foot, "Try again" under one that did not finish or that the brain failed (its words were sent:
// only once more)
function renderResendRow(turn) {
  const row = document.createElement('div');
  row.className = 'turn-resend';
  const again = document.createElement('button');
  again.type = 'button';
  again.className = 'turn-resend-btn';
  again.dataset.focus = 'resend';
  again.textContent = t(tryOnly(turn) ? 'sysop.retry' : 'sysop.resend');
  const edit = document.createElement('button');
  edit.type = 'button';
  edit.className = 'turn-resend-btn';
  edit.dataset.focus = 'edit';
  edit.textContent = t('sysop.resend_edit');
  const session = getActiveSessionId();
  if (connectFixes(turn)) {
    // not logged in: its words were fine, the brain needs a login first; Connect, then this goal once more, in one flow
    const conn = document.createElement('button');
    conn.type = 'button';
    conn.className = 'turn-resend-btn is-primary';
    conn.dataset.focus = 'connect';
    conn.textContent = t('sysop.connect_cta');
    conn.addEventListener('click', () => {
      if (currentLogin && currentLogin.oauth !== false && typeof actions.openSysopConnect === 'function') actions.openSysopConnect({ retry: { prompt: turn.prompt, session } });
      else if (typeof actions.openAgentAuthSheet === 'function') actions.openAgentAuthSheet();
    });
    row.appendChild(conn);
  }
  if (resending.has(turn.id)) again.disabled = true;
  again.addEventListener('click', async () => {
    if (resending.has(turn.id) || typeof actions.sendGoal !== 'function') return;
    resending.add(turn.id);
    again.disabled = true;
    let ok = false;
    try {
      ok = await actions.sendGoal(turn.prompt, { session });
    } catch (_) { ok = false; }
    resending.delete(turn.id);
    again.disabled = false;
    if (!ok) return;
    markResent(turn.id);
    // the record dims in place; the focus that was on the button goes where the next words are typed
    const had = document.activeElement === again;
    const host = row.closest('.turn');
    if (host) host.dataset.resent = '1';
    // "Sent again" goes into the foot ("Failed 28s · sent again"), the row with its buttons goes (G81)
    const foot = row.parentNode && row.parentNode.querySelector('.turn-foot');
    if (foot) foot.replaceWith(renderTurnFoot(turn, null));
    if (row.parentNode) row.remove();
    if (had && dom.goalInputEl && !dom.goalInputEl.disabled) dom.goalInputEl.focus({ preventScroll: true });
  });
  edit.addEventListener('click', () => {
    const input = dom.goalInputEl;
    if (!input) return;
    input.value = turn.prompt;
    if (typeof actions.composerFilled === 'function') actions.composerFilled();
    input.focus({ preventScroll: true });
    const end = input.value.length;
    if (typeof input.setSelectionRange === 'function') {
      try { input.setSelectionRange(end, end); } catch (_) { /* a detached input */ }
    }
  });
  row.append(...(tryOnly(turn) ? [again] : [again, edit]));
  return row;
}

// What a finished turn wrote before its reply (its says and the free text between its tool calls), from the snapshot: the same after
// a reload. A turn written before `asides` existed has only its say notes, without a time (they go after its steps).
function turnAsides(turn) {
  if (Array.isArray(turn.asides)) return turn.asides.filter((n) => n && n.text);
  return (Array.isArray(turn.notes) ? turn.notes : []).filter(Boolean).map((n) => ({ kind: 'say', text: String(n), ts: Number.MAX_SAFE_INTEGER }));
}

// A note in the fold: what the sysop wrote while it worked, dim, beside its steps; never a paragraph of the reply
function renderNoteRow(n) {
  const li = document.createElement('li');
  li.className = 'note';
  li.dataset.kind = n.kind || 'say';
  const mark = document.createElement('span');
  mark.className = 'turn-act-mark';
  mark.setAttribute('aria-hidden', 'true');
  mark.textContent = '›';
  const words = document.createElement('span');
  words.className = 'turn-note-words';
  words.appendChild(linkTabs(n.text));
  li.append(mark, words);
  return li;
}

// A failed goal's words (G84): its cause's one sentence in the box language (sysop-mission.js failSentence), the time quota comes back
// in it when there is one, and the breaker's pause after it. The sentence is a record: it reads the same once quota is back. A failure
// without a known code says the "other" sentence: the brain's raw text (the reply of a failed goal, error_raw) is never shown.
function goalErrorText(code, sentence, source, turn = null) {
  // a turn that did not finish keeps the brain's last words; when it left none, the reply is the sysop's English sentence (error_raw),
  // which the foot already says in the box language: no reply
  if (code === 'incomplete') return turn && turn.error_raw ? '' : sentence;
  if (!code) return turn && turn.error_raw ? causeSentence('') : sentence;
  const said = causeSentence(code, Number(turn && turn.error_until) || 0);
  return /^brain_paused_/.test(code) ? `${said} ${t('sysop.fail_paused_long')}` : said;
}

// the command a down panel names: how to install it, how to start it again after a crash loop, how to see why it is not running
const PANEL_CMDS = { absent: 'swarmbox addon install sysop', crashloop: 'swarmbox-addon prepare' };
function panelBody(panel) {
  return t(panel.body, { cmd: `<code>${PANEL_CMDS[panel.name] || 'swarmbox addon doctor'}</code>` });
}

// the way out of a down panel, as a button: Sysop settings, or the service's log (its last lines say why it keeps crashing)
function panelAction(sysop, panel) {
  if (panel.action !== 'settings' && panel.action !== 'connect' && !(panel.action === 'log' && sysop.log)) return null;
  const cta = document.createElement('button');
  cta.type = 'button';
  cta.className = 'sysop-offline-cta';
  cta.dataset.focus = 'cta';
  if (panel.action === 'connect') {
    cta.textContent = t('sysop.connect_cta');
    cta.addEventListener('click', () => {
      const login = sysop && sysop.login;
      if (login && login.oauth !== false && typeof actions.openSysopConnect === 'function') actions.openSysopConnect({ retry: lastLoginFailure() });
      else if (typeof actions.openAgentAuthSheet === 'function') actions.openAgentAuthSheet();
    });
  } else if (panel.action === 'log') {
    cta.textContent = t('sysop.panel_open_log');
    cta.addEventListener('click', () => { if (typeof actions.openFilePreview === 'function') actions.openFilePreview(sysop.log, {}); });
  } else {
    cta.textContent = t('sysop.empty_open_addons');
    cta.addEventListener('click', () => { if (typeof actions.openSettings === 'function') actions.openSettings('sysop'); });
  }
  return cta;
}

// The Sysop down with a conversation (G30): the turns stay, and one line after them says why it can't answer and what to do. It is
// a status, read once by a screen reader, and keyed with the panel's situation, so it is drawn again only when that changes.
function renderDownNote(sysop, panel) {
  const note = document.createElement('div');
  note.className = 'sysop-down-note';
  note.dataset.panel = panel.name;
  note.setAttribute('role', 'status');
  const head = document.createElement('div');
  head.className = 'sysop-down-title';
  const mark = document.createElement('span');
  mark.className = 'sysop-down-mark';
  mark.setAttribute('aria-hidden', 'true');
  const title = document.createElement('span');
  title.textContent = t(panel.title);
  head.append(mark, title);
  note.appendChild(head);
  if (panel.body) {
    const body = document.createElement('p');
    body.className = 'sysop-down-body';
    body.innerHTML = panelBody(panel);
    note.appendChild(body);
  }
  const cta = panelAction(sysop, panel);
  if (cta) note.appendChild(cta);
  return note;
}

export function renderSysopEmpty(sysop, panel = sysopPanelState(sysop, null)) {
  const box = document.createElement('div');
  box.className = 'sysop-empty';
  box.dataset.panel = panel.name;
  const icon = document.createElement('div');
  icon.className = 'sysop-empty-icon';
  icon.innerHTML = pixelIconHtml('sysop');
  const title = document.createElement('div');
  title.className = 'sysop-empty-title';
  title.textContent = panel.title ? t(panel.title) : t('sysop.empty_title');
  const desc = document.createElement('p');
  desc.className = 'sysop-empty-desc';
  box.append(icon, title, desc);
  if (panel.name !== 'running') {
    // not installed, not running, reconnecting: what it is and the way out, never suggestions that would go nowhere
    if (panel.body) desc.innerHTML = panelBody(panel);
    else desc.remove();
    const cta = panelAction(sysop, panel);
    if (cta) box.appendChild(cta);
    return box;
  }
  const policy = (sysop.settings && sysop.settings.autonomy) || '';
  desc.textContent = policy === 'full-auto' ? t('sysop.empty_desc_full_auto') : t('sysop.empty_desc_ask');
  if (policy) {
    const pol = document.createElement('div');
    pol.className = 'sysop-empty-policy';
    pol.textContent = t('sysop.empty_policy', { policy: autonomyWord(policy) });
    box.appendChild(pol);
  }
  const sugg = document.createElement('div');
  sugg.className = 'sysop-suggest';
  for (const [i, text] of SYSOP_SUGGESTIONS.entries()) {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = 'sysop-suggest-btn';
    b.dataset.focus = `suggest-${i}`;
    const label = document.createElement('span');
    label.textContent = text;
    const ret = document.createElement('span');
    ret.className = 'sysop-suggest-ret';
    ret.textContent = '↵';
    b.append(label, ret);
    b.addEventListener('click', () => {
      if (typeof actions.sendGoal === 'function') actions.sendGoal(text);
      // the button goes with the empty conversation: the focus goes where the next words are typed
      if (dom.goalInputEl && !dom.goalInputEl.disabled) dom.goalInputEl.focus({ preventScroll: true });
    });
    sugg.appendChild(b);
  }
  box.appendChild(sugg);
  return box;
}

// The composer fits its box (sysop-layout.js): the placeholder is the longest of its words that fits one line (the key hint only off
// the phone, which has no Alt), and the hint beside Speak shows whole or not at all; again whenever the box changes width.
let placeholderWords = null;
let composerObserved = false;
export function fitComposer() {
  const el = dom.goalInputEl;
  if (el && placeholderWords) {
    const [long, short = long] = placeholderWords;
    const keyHint = placeholderWords.length > 1 && window.innerWidth > 860 ? t('sysop.key_hint') : '';
    const words = pickPlaceholder(fitsOneLine(el), long, short, keyHint);
    if (el.placeholder !== words) el.placeholder = words;
  }
  fitWhole(dom.voiceHintEl);
  if (!composerObserved && el && typeof ResizeObserver === 'function') {
    composerObserved = true;
    const ro = new ResizeObserver(() => fitComposer());
    ro.observe(el);
    if (dom.voiceHintEl) ro.observe(dom.voiceHintEl);
  }
}

// The Chat tab: you and the sysop (what it does by itself is in the Events tab)
export function renderSysopFeed(sysop, panel = sysopPanelState(sysop, null)) {
  const turns = Array.isArray(sysop.turns) ? sysop.turns : null;
  const steps = Array.isArray(sysop.steps) ? sysop.steps : [];
  const hasTurns = turns ? turns.length > 0 : steps.length > 0;
  currentLogin = sysop.login || null;
  // (the conversation stays while the Sysop is down: what was said is files, and it reads them, G30)
  dom.sysopFeedEl.classList.toggle('is-empty', !hasTurns);
  if (!panel.canSend) {
    placeholderWords = [t(panel.reason)];
  } else if (state.sysopOwnRunning) {
    // (a schedule or trigger run never changes the composer: what you write is answered during it, in your own turn, service.py steer_into)
    placeholderWords = [t('sysop.goal_redirect'), t('sysop.goal_redirect_short')];
  } else {
    placeholderWords = !hasTurns ? [t('sysop.goal_ask'), t('sysop.goal_ask_short')] : [t('sysop.goal_follow_up'), t('sysop.goal_follow_up')];
  }
  fitComposer();
  dom.btnSysopNew.classList.toggle('hidden', !hasTurns || !sysop.up);
  // the running turn drawn from its live events: the snapshot gives its prompt and start; a goal that ended leaves the live state
  const runningIds = new Set();
  for (const t of turns || []) {
    lastTurns.set(t.id, t);
    if (t.running) runningIds.add(t.id);
  }
  // A goal that ended leaves; so does one the turns no longer list (a new conversation, a cleared history), once it has been
  // missing from two snapshots in a row: a goal's first events may come just before the snapshot that lists it.
  for (const gid of Array.from(liveGoals.keys())) {
    const listed = (turns || []).some((t) => t.id === gid);
    const gone = listed ? !runningIds.has(gid) : Boolean(turns) && liveUnlisted.has(gid);
    if (gone) {
      liveGoals.delete(gid);
      liveActs.delete(gid);
      liveUnlisted.delete(gid);
    } else if (!listed && turns) liveUnlisted.add(gid);
    else liveUnlisted.delete(gid);
  }
  for (const gid of Array.from(liveActs.keys())) if (!liveGoals.has(gid)) liveActs.delete(gid);
  for (const gid of Array.from(lastTurns.keys())) {
    if (!(turns || []).some((t) => t.id === gid)) lastTurns.delete(gid);
  }
  const autos = Array.isArray(sysop.automations) ? sysop.automations : [];
  backTimes = (turns || []).filter((x) => !x.running && x.state === 'done').map((x) => Number(x.started) || 0)
    .concat(autos.map((a) => Number(a.brain_back) || 0)).filter(Boolean).sort((a, b) => a - b);
  if (turns) pruneShown(new Set(turns.map((x) => String(x.id || ''))));
  const keyTurns = (turns || []).map((t) => (t.running && liveGoals.has(t.id) ? { id: t.id, prompt: t.prompt, ui_label: t.ui_label, running: true, started: t.started, source: t.source } : t));
  announceTurnEnds(turns || []);
  // the snapshot comes every 600 ms: rebuild only when something shown changed; the clock (the running time, "2 min ago") is updated in
  // place, so a control you are on stays the same element while a goal runs
  const stopped = stoppedEvents(sysop);
  const key = JSON.stringify([sysop.up, panel.name, currentLogin && [currentLogin.via, currentLogin.saved, currentLogin.connect], sysop.settings && sysop.settings.autonomy, turns ? keyTurns : null, turns ? null : steps,
    state.terminals.map((t) => [t.address, tabDisplayName(t), tabAgentKind(t)]), stopped.map((e) => e.id), backTimes]);
  if (key !== lastFeedKey) {
    lastFeedKey = key;
    const atEnd = feedAtEnd() || !dom.sysopFeedEl.dataset.seen;
    const prevTop = dom.sysopFeedEl.scrollTop;
    const anchor = atEnd ? null : feedAnchor(dom.sysopFeedEl);
    const spot = focusSpot(dom.sysopFeedEl);
    dom.sysopFeedEl.innerHTML = '';
    // a stopped-agents line goes before the first turn that started after it
    const lines = stopped.slice();
    const linesBefore = (ms) => { while (lines.length && (!ms || lines[0].ts <= ms)) dom.sysopFeedEl.appendChild(renderStoppedLine(lines.shift())); };
    if (!hasTurns) {
      dom.sysopFeedEl.appendChild(renderSysopEmpty(sysop, panel));
      linesBefore(0);
    } else if (turns) {
      rowRuns.clear();
      runPrompts.clear();
      aboutNow.clear();
      for (const t of foldRuns(turns)) {
        linesBefore(Number((t.row || t.shared ? t.runs[0] : t).started) || Number.MAX_SAFE_INTEGER);
        dom.sysopFeedEl.appendChild(t.shared ? renderSharedRow(t) : t.row ? renderRunRow(t) : renderTurn(t));
      }
      linesBefore(0);
      if (!sysop.up || panel.name === 'connect') dom.sysopFeedEl.appendChild(renderDownNote(sysop, panel));
    } else {
      // an older gateway without turns: the flat steps of the current goal
      for (const s of steps) {
        const div = document.createElement('div');
        div.className = `step ${s.kind || 'info'}`;
        div.textContent = s.text || '';
        dom.sysopFeedEl.appendChild(div);
      }
    }
    syncVoiceItem();
    // emptying the feed can clamp its scroll to the top: back where it was, or at the end when you were there
    if (atEnd) pinFeed();
    else if (!keepAnchor(dom.sysopFeedEl, anchor)) dom.sysopFeedEl.scrollTop = prevTop;
    dom.sysopFeedEl.dataset.seen = '1';
    // the confirmation lives in the conversation, right under the turn that waits for it (moved before the focus comes back to it)
    const host = dom.sysopFeedEl.querySelector('.turn.running .turn-sysop') || dom.sysopFeedEl;
    if (dom.approvalCardEl.parentNode !== host) host.appendChild(dom.approvalCardEl);
    restoreFocus(dom.sysopFeedEl, spot);
  } else {
    syncVoiceItem();
    syncFeedClock();
  }
  const host = dom.sysopFeedEl.querySelector('.turn.running .turn-sysop') || dom.sysopFeedEl;
  if (dom.approvalCardEl.parentNode !== host) host.appendChild(dom.approvalCardEl);
  // an open confirmation is followed only from the end of the feed; scrolled up, the view stays where you read and the pill says it is there
  if (feedAtEnd()) pinFeed();
  noteFeedBelow();
}

// ---- Scrolled up, what you read stays where it is: the first row on screen is found again after a rebuild (by any goal it holds:
// a schedule's row takes new runs, and the oldest leave with the window) and the feed is scrolled so it is at the same height
const rowGids = (el) => String(el.dataset.gids || el.dataset.gid || '').split(' ').filter(Boolean);
function feedAnchor(feed) {
  if (typeof feed.getBoundingClientRect !== 'function') return null;
  const top = feed.getBoundingClientRect().top;
  for (const el of Array.from(feed.children)) {
    const r = el.getBoundingClientRect();
    if (r.bottom > top && rowGids(el).length) return { gids: rowGids(el), y: r.top - top };
  }
  return null;
}
function keepAnchor(feed, anchor) {
  if (!anchor) return false;
  const rows = Array.from(feed.children);
  const el = rows.find((e) => rowGids(e)[0] === anchor.gids[0]) || rows.find((e) => rowGids(e).some((g) => anchor.gids.includes(g)));
  if (!el) return false;
  feed.scrollTop += el.getBoundingClientRect().top - feed.getBoundingClientRect().top - anchor.y;
  return true;
}

// the end of a turn this page saw running is read once: the reply's first line, or that it failed or was stopped
const turnsSeenRunning = new Set();
let turnEndsPrimed = false;
function announceTurnEnds(turns) {
  for (const turn of turns) {
    if (!turn || !turn.id) continue;
    if (turn.running) { turnsSeenRunning.add(turn.id); continue; }
    if (!turnsSeenRunning.delete(turn.id) || !turnEndsPrimed) continue;
    if (turn.state === 'failed' || turn.state === 'stopped') announce(endWord(turn));
    else {
      const first = String(turn.reply || '').split('\n').map((l) => l.replace(/^[#>*\-•\s`]+/, '').trim()).find(Boolean);
      announce(first ? t('sysop.say_reply', { text: first.slice(0, 240) }) : t('sysop.end_done'));
    }
  }
  turnEndsPrimed = true;
}

// Stop and Esc end the goal that runs now, by its id: the goals queued behind it keep their place, and a stop that arrives once it has
// ended does not end the next one (stopping a schedule is Pause or Cancel on its row in Events). The × of a queued goal names that goal.
export function stopSysop(goalId = null) {
  const id = goalId || state.sysopRunningId;
  if (!id) return Promise.resolve();
  const payload = { goal_id: String(id), session: getActiveSessionId() };
  return boxFetch('/api/sysop/stop', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload),
  }).catch(() => {});
}

// the queue strip, rebuilt only when what it shows changed (a live region: each rebuild is read); the × you are on keeps the focus
let lastQueueKey = '';
export function renderSysopQueue(queue) {
  if (!dom.sysopQueueBarEl) return;
  const list = Array.isArray(queue) ? queue : [];
  const key = JSON.stringify(list.slice(0, 3).map((q) => [q.id, queuedWords(q)]));
  if (key === lastQueueKey) return;
  lastQueueKey = key;
  dom.sysopQueueBarEl.classList.toggle('hidden', !list.length);
  const was = dom.sysopQueueBarEl.contains(document.activeElement) ? document.activeElement : null;
  const wasId = was && was.dataset.qid;
  dom.sysopQueueBarEl.innerHTML = '';
  if (!list.length) {
    if (was && dom.goalInputEl) dom.goalInputEl.focus({ preventScroll: true });
    return;
  }
  for (const q of list.slice(0, 3)) {
    const row = document.createElement('div');
    row.className = 'sysop-queue-item';
    const tag = document.createElement('span');
    tag.className = 'sysop-queue-tag';
    tag.textContent = t('sysop.queue_tag');
    const txt = document.createElement('span');
    txt.className = 'sysop-queue-text';
    txt.textContent = queuedWords(q);
    const cancel = document.createElement('button');
    cancel.type = 'button';
    cancel.className = 'sysop-queue-cancel';
    cancel.title = t('sysop.queue_remove');
    cancel.setAttribute('aria-label', cancel.title);
    cancel.textContent = '×';
    cancel.dataset.qid = String(q.id || '');
    cancel.addEventListener('click', () => stopSysop(q.id));
    row.append(tag, txt, cancel);
    dom.sysopQueueBarEl.appendChild(row);
  }
  if (was) {
    // the same goal's ×, or (it went) the first one left
    const btns = Array.from(dom.sysopQueueBarEl.querySelectorAll('.sysop-queue-cancel'));
    const next = btns.find((b) => b.dataset.qid === wasId) || btns[0];
    if (next) next.focus({ preventScroll: true });
  }
}

// what a queued goal is, in the strip: your words, or a timer run by its name and number (never its frame, "[automation a2 (every …")
export function queuedWords(q) {
  if (q.source === 'schedule' || q.source === 'trigger') {
    const id = (/^\[automation (a\d+)\b/.exec(String(q.text || '')) || [])[1] || '';
    const name = runName({ automation_name: q.automation_name, automation: id, source: q.source });
    const n = q.run || runNumber({ auto_head: String(q.text || '').split('\n')[0] });
    return [name, n ? t('sysop.run_n', { n }) : ''].filter(Boolean).join(' · ');
  }
  return String(q.text || '').trim();
}

// The Stop buttons (the composer's, the phone capsule's, the phone strip's) are there only while the user's own goal runs: a timer run
// never changes the composer under the user (its Stop is on its schedule's row, renderRunRow)
function syncStopButtons(own) {
  if (dom.btnSysopStop) dom.btnSysopStop.classList.toggle('hidden', !own);
  if (dom.btnMobileDockStop) dom.btnMobileDockStop.classList.toggle('hidden', !own);
}

// Esc in the composer: with nothing typed it stops the user's own goal that runs (never a timer run); says whether it did
export function composerEscape(typed) {
  if (!state.sysopOwnRunning || String(typed || '').trim()) return false;
  stopSysop();
  return true;
}

// the phone's strip by the Stop button: there while a goal runs; when it ends it says so for a moment, then folds away slowly
// (it is above the composer: gone at once, the conversation would jump down by its height). When the turn's own foot is on screen,
// that foot says how it ended: the strip folds away at once, without saying it twice (G74)
let stripWasRunning = false;
let stripTimer = null;
function footOnScreen(turn) {
  const feed = dom.sysopFeedEl;
  if (!turn || !turn.id || !feed) return false;
  const host = [...feed.querySelectorAll('.turn')].find((e) => e.dataset.gid === String(turn.id));
  const foot = host && host.querySelector('.turn-foot');
  if (!foot) return false;
  const r = foot.getBoundingClientRect();
  const box = feed.getBoundingClientRect();
  return r.height > 0 && r.bottom > box.top && r.top < box.bottom;
}
export function syncLiveStrip(running, turns, liveAction, elapsed) {
  const el = dom.sysopLiveStripEl;
  if (running) {
    clearTimeout(stripTimer);
    stripTimer = null;
    el.classList.remove('hidden', 'folding');
    el.dataset.state = 'running';
    setStripText(stripWord(liveAction), elapsed);
  } else if (stripWasRunning) {
    const last = turns.length ? turns[turns.length - 1] : null;
    const st = last && (last.state === 'failed' || last.state === 'stopped') ? last.state : 'done';
    const secs = last && last.started && last.ended > last.started ? Math.round((last.ended - last.started) / 1000) : 0;
    el.dataset.state = didNotFinish(last) ? 'incomplete' : st;
    const shown = footOnScreen(last);
    // how it ended is read once by the end of the turn (announceTurnEnds), not again here
    setStripText(shown ? '' : endWord(last), shown ? 0 : secs, false);
    clearTimeout(stripTimer);
    stripTimer = setTimeout(() => {
      el.classList.add('folding');
      stripTimer = setTimeout(() => { el.classList.add('hidden'); el.classList.remove('folding'); stripTimer = null; }, 260);
    }, shown ? 0 : 1600);
  } else if (!stripTimer) {
    el.classList.add('hidden');
  }
  stripWasRunning = running;
}

// Whether the Sysop addon is installed, as the box config says: null until the page has the config. The config is asked for when
// the Sysop is seen down (once each time it goes down: it may have been removed or installed since), so the panel can tell
// "not installed" from "not running".
let configAskedWhileDown = false;
function sysopInstalled(up) {
  if (up) {
    configAskedWhileDown = false;
  } else if (!configAskedWhileDown) {
    configAskedWhileDown = true;
    loadBoxConfig().then(() => { if (state.lastSysopSnap) renderSysop(state.lastSysopSnap); });
  }
  const addons = state.boxConfig && Array.isArray(state.boxConfig.addons) ? state.boxConfig.addons : null;
  return addons ? addons.some((a) => a.name === 'sysop' && a.installed) : null;
}

// The composer follows the panel: when the Sysop can't take a goal, the textarea, Send and Speak are disabled and say why
// (the placeholder, and the accessible description of the buttons); typed text stays for when it is back.
function syncComposer(panel) {
  const off = !panel.canSend;
  if (dom.composerEl) dom.composerEl.dataset.offline = off ? '1' : '0';
  let why = document.getElementById('sysop-composer-why');
  if (!why && dom.composerEl) {
    why = document.createElement('span');
    why.id = 'sysop-composer-why';
    why.hidden = true;
    dom.composerEl.appendChild(why);
  }
  if (why) why.textContent = off ? t(panel.reason) : '';
  // the text box stays: what is typed is kept for when the Sysop is back, and the focus (Enter, Esc) never leaves it for a terminal
  // (G30); the buttons are off, and Enter sends nothing (app.js sendGoal)
  if (dom.goalInputEl) {
    dom.goalInputEl.disabled = false;
    if (off) dom.goalInputEl.setAttribute('aria-describedby', 'sysop-composer-why');
    else dom.goalInputEl.removeAttribute('aria-describedby');
  }
  for (const b of [dom.btnSendGoal, dom.btnSheetSend, dom.btnMic, dom.btnMobileMic, dom.btnSheetMic]) {
    if (!b) continue;
    b.disabled = off;
    if (off) b.setAttribute('aria-describedby', 'sysop-composer-why');
    else b.removeAttribute('aria-describedby');
  }
}

export function renderSysop(rawSysop) {
  if (!rawSysop) return;
  state.lastRawSysop = rawSysop;
  const sysop = projectSysopSession(rawSysop);
  // the panel's situation first: the session dots read it (sysop-sessions.js)
  const panel = sysopPanelState(sysop, sysopInstalled(Boolean(sysop.up)));
  state.sysopPanel = panel;
  syncSysopConnect(rawSysop.login || null);
  renderSysopSessions(rawSysop, sysop);
  if (dom.appEl) dom.appEl.dataset.sysopUp = sysop.up ? '1' : '0';
  if (dom.appEl) dom.appEl.dataset.sysopPanel = panel.name;
  const st = sysop.state || 'off';
  // the header dot and the phone capsule say the situation when the Sysop can't work (not installed, offline, reconnecting)
  const stWord = panel.word ? t(panel.word) : (STATE_WORDS[st] || STATE_WORDS.off);
  const running = st === 'working' || st === 'allow?' || st === 'sending' || st === 'queued';
  state.sysopRunning = running;
  // reconnecting, the dot is not the green of a Sysop ready for goals (a goal it was running goes on, and shows)
  // installed and down (stopped, restarting, crashing): --warn, as the session dot; not installed or unknown: dim
  const markSt = panel.canSend || running ? st : (DOWN_PANELS.has(panel.name) ? 'down' : 'off');

  if (dom.sysopDotEl) {
    dom.sysopDotEl.dataset.state = markSt;
    dom.sysopDotEl.title = t('sysop.say_reply', { text: stWord });
    dom.sysopDotEl.setAttribute('aria-label', dom.sysopDotEl.title);
  }
  const turns = Array.isArray(sysop.turns) ? sysop.turns : [];
  const activeTurn = turns.find((t) => t && t.running) || null;
  state.sysopRunningId = activeTurn && activeTurn.id ? String(activeTurn.id) : '';
  // a schedule or trigger run is not the user's: the composer, its Stop and Esc stay as they are while it goes
  const own = running && !isTimer(activeTurn);
  state.sysopOwnRunning = own;
  const activeLive = activeTurn ? liveGoals.get(activeTurn.id) : null;
  // (never the store's `sentence`: it is English, "1 queued")
  const liveAction = activeLive ? liveLine(activeLive, activeTurn) : (liveActionOf(activeTurn) || t('sysop.live_working'));
  const elapsed = elapsedOf(activeTurn);

  if (dom.mobileSysopBtn) {
    dom.mobileSysopBtn.dataset.state = markSt;
    dom.mobileSysopBtn.dataset.panel = panel.name;
  }
  if (dom.btnChatSysop) dom.btnChatSysop.dataset.state = markSt;
  if (dom.mobileSysopTextEl) {
    const baseName = t('sysop.sysop_name');
    const curSess = sysop.active_session;
    const name = curSess && curSess.id !== 'default' ? `${baseName} · ${sessionDisplayName(curSess)}` : baseName;
    if (panel.word) {
      dom.mobileSysopTextEl.textContent = `${name} · ${stWord}`;
    } else if (st === 'idle' || st === 'off') {
      dom.mobileSysopTextEl.textContent = name;
    } else if (running) {
      // the step under way says its target (the tab it runs in, the worktree it merges), read from the step, not from its words
      const act = activeTurn ? (liveActs.get(activeTurn.id) || activeTurn.live_act) : null;
      const target = act && act.args ? String(act.args.tab || act.args.target || act.args.name || act.args.pin_id || '') : '';
      const onStep = act && (liveAction === actWords(act, true) || liveAction === liveActionOf(activeTurn));
      const shortAct = (onStep && target) || liveAction.replace(/…$/, '');
      dom.mobileSysopTextEl.textContent = elapsed >= 1 ? `${name} · ${shortAct} · ${fmtDur(elapsed)}` : `${name} · ${shortAct}`;
    } else {
      dom.mobileSysopTextEl.textContent = `${name} · ${goalErrorText(sysop.error_code, sysop.sentence) || stWord}`;
    }
  }
  if (dom.btnToggleSysop) dom.btnToggleSysop.dataset.state = markSt;
  if (dom.composerEl) dom.composerEl.dataset.running = own ? '1' : '0';
  if (dom.sendLabelEl) dom.sendLabelEl.textContent = own ? t('sysop.send_queue') : t('sysop.send');
  syncStopButtons(own);
  fitWhole(dom.voiceHintEl);
  if (dom.sysopLiveStripEl) syncLiveStrip(own, turns, liveAction, elapsed);
  if (dom.sysopModelPillEl) {
    const m = sysop.settings && sysop.settings.model && sysop.settings.model !== 'auto' ? String(sysop.settings.model) : '';
    dom.sysopModelPillEl.textContent = m;
    dom.sysopModelPillEl.classList.toggle('hidden', !sysop.up || !m);
  }

  // Highlight sidebar card if Sysop is actively targeting a tab
  const liveTarget = (activeTurn && activeTurn.live_target) ? String(activeTurn.live_target).toLowerCase() : '';
  document.querySelectorAll('.tab-card[data-sysop-target="1"]').forEach((el) => { el.dataset.sysopTarget = '0'; });
  if (running && liveTarget) {
    for (const t of state.terminals) {
      const name = tabDisplayName(t).toLowerCase();
      if (t.address.toLowerCase() === liveTarget || name === liveTarget) {
        const card = document.querySelector(`.tab-card[data-addr="${CSS.escape(t.address)}"]`);
        if (card) card.dataset.sysopTarget = '1';
        break;
      }
    }
  }

  renderSysopQueue(sysop.queue);
  renderApprovalCard(sysop);
  renderQuestionCard(sysop);
  handleNotifications(sysop);
  syncComposer(panel);
  renderSysopFeed(sysop, panel);
  syncContext(sysop);   // sets state.sysopContext (it compares with the last one: a rewrite seen to end)
  renderEvents(sysop);
}

// ---- The end of the feed: while you are there it follows what comes, even when the panel around it changes height
// (a card, the queue strip, the keyboard); scrolled up, it stays where you are.
let feedStuck = true;
function feedAtEnd() {
  const f = dom.sysopFeedEl;
  return feedStuck || f.scrollHeight - f.scrollTop - f.clientHeight < 48;
}
function pinFeed() {
  dom.sysopFeedEl.scrollTop = dom.sysopFeedEl.scrollHeight;
  feedStuck = true;
  showFeedBelow(false);
}
const feedBelowOf = (f) => Math.max(0, f.scrollHeight - f.scrollTop - f.clientHeight);
// "New below": scrolled up, something came under what you read (a reply, a confirmation); the feed does not move, the pill takes you there
let feedBelowSeen = 0;
let feedBelowEl = null;
function noteFeedBelow() {
  const f = dom.sysopFeedEl;
  const below = feedBelowOf(f);
  if (!feedAtEnd() && below > feedBelowSeen + 4) showFeedBelow(true);
  feedBelowSeen = below;
}
function showFeedBelow(on) {
  const f = dom.sysopFeedEl;
  if (!f || !f.parentNode) return;
  if (!feedBelowEl) {
    if (!on) return;
    feedBelowEl = document.createElement('button');
    feedBelowEl.type = 'button';
    feedBelowEl.className = 'sysop-feed-below';
    feedBelowEl.hidden = true;
    feedBelowEl.addEventListener('click', () => {
      // the pill goes away under the focus: a keyboard user lands in the composer (desktop), not on the page
      const had = document.activeElement === feedBelowEl;
      pinFeed();
      if (had && dom.goalInputEl && window.innerWidth > 860) dom.goalInputEl.focus();
    });
    f.parentNode.insertBefore(feedBelowEl, f.nextSibling);
  }
  if (on) {
    feedBelowEl.textContent = `↓ ${t('sysop.feed_new_below')}`;
    // over the end of the feed, whatever sits under it (the queue strip, the composer)
    feedBelowEl.style.top = `${(f.offsetTop || 0) + f.clientHeight - 44}px`;
  }
  feedBelowEl.hidden = !on;
}

// ---- Your voice in the conversation before it is a turn: a bubble of yours while it is transcribed, gone when the turn
// it became shows up; a note in its place when nothing came of it (nothing heard, an error).
// phase: listening (the words so far, from the browser's own recognition), transcribing, sent, note, or ask (a question with choices:
// [{ label, primary, onPick }], e.g. may the audio go to the browser's recognition service)
let voiceItem = null;      // { phase, text, tone, choices?, known: ids of the turns before it }
let voiceItemTimer = null;
let voiceItemEl = null;

function setVoiceItem(item, ms = 0) {
  clearTimeout(voiceItemTimer);
  voiceItem = item;
  if (item && ms) voiceItemTimer = setTimeout(() => setVoiceItem(null), ms);
  syncVoiceItem();
}

function drawVoiceItem(item) {
  const el = document.createElement('div');
  el.className = 'turn turn-voice-pending';
  el.dataset.phase = item.phase;
  el.setAttribute('role', 'status');
  const ask = document.createElement('div');
  ask.className = 'turn-ask';
  const bubble = document.createElement('div');
  bubble.className = 'turn-ask-bubble voice-pending-bubble';
  if (item.tone) bubble.dataset.tone = item.tone;
  bubble.insertAdjacentHTML('beforeend', MIC_SVG);
  const txt = document.createElement('span');
  txt.className = 'voice-pending-text';
  txt.textContent = item.text;
  bubble.appendChild(txt);
  ask.appendChild(bubble);
  el.appendChild(ask);
  if (item.choices && item.choices.length) {
    const row = document.createElement('div');
    row.className = 'question-options voice-choices';
    for (const c of item.choices) {
      const b = document.createElement('button');
      b.type = 'button';
      b.className = c.primary ? 'question-opt voice-choice-primary' : 'question-opt';
      b.textContent = c.label;
      b.addEventListener('click', () => {
        if (voiceItem === item) setVoiceItem(null);
        c.onPick();
      });
      row.appendChild(b);
    }
    el.appendChild(row);
  }
  return el;
}

// keep the bubble the last thing of the feed (a rebuild of the feed drops it); off once the turn it became is in the feed
function syncVoiceItem() {
  const f = dom.sysopFeedEl;
  if (!f) return;
  if (voiceItem && voiceItem.phase === 'sent' && Array.from(lastTurns.keys()).some((id) => !voiceItem.known.has(id))) {
    clearTimeout(voiceItemTimer);
    voiceItem = null;
  }
  const key = voiceItem
    ? JSON.stringify([voiceItem.phase, voiceItem.text, voiceItem.tone, (voiceItem.choices || []).map((c) => c.label)])
    : '';
  const shown = voiceItemEl && voiceItemEl.parentNode === f;
  if (shown && voiceItemEl.dataset.key === key) return;
  const atEnd = feedAtEnd();
  if (shown) voiceItemEl.remove();
  voiceItemEl = null;
  if (voiceItem) {
    voiceItemEl = drawVoiceItem(voiceItem);
    voiceItemEl.dataset.key = key;
    const card = dom.approvalCardEl && dom.approvalCardEl.parentNode === f ? dom.approvalCardEl : null;
    f.insertBefore(voiceItemEl, card);
  }
  if (atEnd) pinFeed();
}

// you are speaking to the browser's own recognition: the words it heard so far, live (a gentle "Listening" before the first one)
export function showVoiceListening(words = '') {
  const text = String(words || '').trim();
  const known = voiceItem && voiceItem.phase === 'listening' ? voiceItem.known : new Set(lastTurns.keys());
  setVoiceItem({ phase: 'listening', text: text || t('voice.mic_listening'), tone: '', known }, 0);
}

// the words went to the Sysop as they were heard: they stay in your bubble until the turn they became is in the feed
export function voiceWordsSent(words) {
  const known = voiceItem && voiceItem.known ? voiceItem.known : new Set(lastTurns.keys());
  setVoiceItem({ phase: 'sent', text: String(words || '').trim() || t('sysop.voice_sent'), tone: '', known }, 5000);
}

// a question about the voice, answered by a tap in the conversation (never a dialog); it stays until answered or replaced
export function showVoiceChoice(msg, choices) {
  setVoiceItem({ phase: 'ask', text: msg, tone: '', choices, known: new Set() }, 0);
}

// the bubble of the voice, gone (a discarded recording)
export function clearVoiceItem() {
  if (voiceItem && voiceItem.phase !== 'note') setVoiceItem(null);
}

// the recording went to be transcribed
export function showVoiceTranscribing() {
  setVoiceItem({ phase: 'transcribing', text: t('sysop.voice_transcribing'), tone: '', known: new Set(lastTurns.keys()) }, 120000);
}

// the transcript went to the Sysop: the bubble says so (no more dots) until its turn is in the feed (a queued goal is in the queue strip instead)
export function voiceGoalSent() {
  if (!voiceItem || voiceItem.phase !== 'transcribing') return;
  setVoiceItem({ ...voiceItem, phase: 'sent', text: t('sysop.voice_sent') }, 5000);
}

// a note about the voice or a goal in the conversation, in place of the bubble (no message: no note)
export function showVoiceNote(msg, tone = '', ms = 4000) {
  if (!msg) {
    if (voiceItem && voiceItem.phase === 'note') setVoiceItem(null);
    return;
  }
  setVoiceItem({ phase: 'note', text: msg, tone, known: new Set() }, ms);
}

export function clearOpenTurnActions() {
  openTurnActions.clear();
  closedTurnActions.clear();
  actRowOpen.clear();
}

let sysopChatInitialized = false;
export function initSysopChat() {
  if (sysopChatInitialized || typeof document === 'undefined') return;
  sysopChatInitialized = true;
  actions.renderSysop = renderSysop;
  if (dom.sysopFeedEl) {
    dom.sysopFeedEl.addEventListener('scroll', () => {
      const f = dom.sysopFeedEl;
      if (f.clientHeight) feedStuck = f.scrollHeight - f.scrollTop - f.clientHeight < 48;
      feedBelowSeen = feedBelowOf(f);
      if (feedStuck) showFeedBelow(false);
    }, { passive: true });
    if (typeof ResizeObserver === 'function') {
      new ResizeObserver(() => { if (feedStuck && dom.sysopFeedEl.clientHeight) pinFeed(); }).observe(dom.sysopFeedEl);
    }
    // a step's whole row opens its result by pointer (its button does by keyboard); a tab chip or link in its words keeps its own click
    dom.sysopFeedEl.addEventListener('click', (e) => {
      const li = e.target && e.target.closest ? e.target.closest('.turn-acts li.has-result') : null;
      if (!li || e.target.closest('button, a, .turn-act-result')) return;
      const btn = li.querySelector('.turn-act-open');
      if (btn) toggleActResult(btn);
    });
  }
  if (dom.questionFreeEl) {
    dom.questionFreeEl.addEventListener('submit', (e) => {
      e.preventDefault();
      if (shownQuestionId) sendAnswer(shownQuestionId, dom.questionInputEl.value);
    });
  }
}
