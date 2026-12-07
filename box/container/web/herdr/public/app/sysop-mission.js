// The Sysop panel's Now view (G13): what runs, without asking the chat, in the manner of a CI status page.
// - One row per schedule or trigger: its name, when it runs in words, its last run (run N · when · what it found) and its next run.
//   The row opens to its last 10 runs and its prompt; Pause (or Resume) and Cancel are always shown, never on hover only.
// - Cancel is undone, not confirmed (G44): an undo toast for 8 s at the foot of the view (focus on its Undo, Esc closes it), and the
//   row stays 10 s, dim, with Undo in place of its actions. The server restores a cancel for 10 minutes (Events keeps an Undo as long).
// - One row per agent that works, is stuck, needs you, failed or is done, with how long ago it last reported; the ones that need you
//   come first. An idle agent and a shell have no row.
// Built from the sysop snapshot (automations with their history, sysop-store.mjs readAutomations) and the tabs (state.terminals, the
// stuck detector, the sentinel). It is drawn again only when what it shows changes; the relative times move in place.

import { state, dom, actions } from './state.js';
import { ICO_CLOCK_SVG, ICO_BOLT_SVG, tabState, tabStuck, tabDisplayName, tabAgentKind } from './icons.js';
import { agentAxis, AGENT_GLYPH } from './card-status.js';
import { fmtAgo, fmtClock } from './sysop-context.js';
import { showTermToast } from './ui-chrome.js';
import { t, locale, errorText } from './i18n.js';

const RUNS_SHOWN = 10;
const UNDO_TOAST_MS = 8000;     // the undo toast after a Cancel
const CANCELLED_ROW_MS = 10000; // the cancelled row stays this long, dim, with Undo
export const RESTORE_MS = 600000; // the server restores a cancel this long (automations.RESTORE_FOR)
// the agents' order: the ones that need you first
const AGENT_RANK = { blocked: 0, error: 1, stuck: 2, working: 3, done: 4 };
const open = new Set();     // the automations whose rows are open, by id: kept across redraws
let lastKey = '';

// cadence(a) -> when an automation runs, in words of the page's language: "every 2 min", "once at 14:10", "when api needs you"
export function cadence(a) {
  if (a.kind === 'trigger') {
    // the tab by its name: a label of `hc` ("2:beta") or a tab id ("t3") reads as the tab's name today
    const raw = String(a.label || a.tab || '');
    const tm = (state.terminals || []).find((x) => x.address === raw || x.address === a.tab);
    const tab = (tm ? tabDisplayName(tm) : raw.replace(/^\d+:/, '')) || t('sysop.ev_tab');
    const when = ['blocked', 'idle', 'working', 'done', 'stalled', 'text', 'gone'].includes(a.when) ? a.when : 'other';
    return t(`sysop.now_when_${when}`, { tab, text: a.text || '' });
  }
  if (a.cron) return t('sysop.now_cron', { cron: a.cron });
  const s = Number(a.every) || 0;
  if (s > 0) {
    if (s % 86400 === 0) return t('sysop.now_every_day', { n: s / 86400 });
    if (s % 3600 === 0) return t('sysop.now_every_hour', { n: s / 3600 });
    if (s % 60 === 0) return t('sysop.now_every_min', { n: s / 60 });
    return t('sysop.now_every_sec', { n: s });
  }
  return a.at ? t('sysop.now_once', { time: fmtClock(a.at) }) : '';
}

// autoWhy(code, runs) -> why an automation ended, paused or skipped a run, in the page's language (automations.why_code), or ''
export function autoWhy(code, runs = 0) {
  if (!code || !/^[a-z_]+$/.test(code)) return '';
  if (code === 'max_runs') return t('sysop.auto_why_max_runs', { n: runs || 1 });
  const key = `sysop.auto_why_${code}`;
  const s = t(key);
  return s === key ? '' : s;
}

// fmtDay(ms) -> a day in the page's language: "Dec 14", "14 de dez."
export function fmtDay(ms) {
  return ms ? new Date(ms).toLocaleDateString(locale(), { month: 'short', day: 'numeric' }) : '';
}

// runWord(r) -> what a run found, in a few words: its summary, else how it ended
function runWord(r) {
  if (r.summary) return String(r.summary).replace(/`([^`\n]+)`/g, '$1').replace(/\*\*([^*\n]+)\*\*/g, '$1');
  if (r.quiet) return t('sysop.now_quiet');
  if (r.state === 'failed') return t('sysop.end_failed');
  if (r.state === 'stopped') return t('sysop.end_stopped');
  return t('sysop.end_done');
}

// a relative time that moves in place (tickTimes): the element keeps its moment in data-ts
function agoEl(ms, cls = 'sysop-now-time') {
  const s = document.createElement('span');
  s.className = cls;
  s.dataset.ts = String(ms);
  s.textContent = fmtAgo(ms);
  return s;
}

function button(label, title, onClick, extra = '') {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = `sysop-now-btn${extra ? ` ${extra}` : ''}`;
  b.textContent = label;
  if (title) b.title = title;
  b.addEventListener('click', () => onClick());
  return b;
}

// automationAction(id, action, name): pause, resume, cancel or restore; a cancel answers with the undo toast, the rest with a short toast
export async function automationAction(id, action, name = '') {
  let r = null;
  let data = {};
  try {
    r = await fetch('/api/sysop/automation', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ id, action }) });
    data = await r.json().catch(() => ({}));
  } catch (_) { r = null; }
  if (!r || !r.ok) { showTermToast(errorText(data, t('sysop.ev_auto_not_changed')), 'error', 4000); return false; }
  if (action === 'cancel') showUndo(id, name);
  else {
    if (undo && undo.id === id) hideUndo();
    showTermToast({ pause: t('sysop.ev_auto_paused_toast'), resume: t('sysop.ev_auto_resumed_toast'), restore: t('sysop.ev_auto_restored_toast') }[action] || t('sysop.end_done'), 'ok', 1800);
  }
  return true;
}

// ---- the undo toast: one at a time, kept across the view's redraws (renderMission draws before it), so its focus is never lost
let undo = null;    // { id, name, el, timer }

function hideUndo(refocus = false) {
  if (!undo) return;
  const { id, el, timer } = undo;
  clearTimeout(timer);
  const had = el.contains(document.activeElement);
  el.remove();
  undo = null;
  if (had || refocus) {
    const row = dom.sysopNowEl && dom.sysopNowEl.querySelector(`.sysop-now-row[data-auto="${id}"] button`);
    if (row) row.focus({ preventScroll: true });
  }
}

export function showUndo(id, name) {
  const box = dom.sysopNowEl;
  hideUndo();
  if (!box) return;
  const el = document.createElement('div');
  el.className = 'sysop-undo';
  el.setAttribute('role', 'status');
  const msg = document.createElement('span');
  msg.className = 'sysop-undo-text';
  msg.textContent = t('sysop.now_cancelled_toast', { name: name || t('sysop.ev_auto_fallback') });
  const b = button(t('sysop.now_undo'), t('sysop.now_undo_title'), () => { hideUndo(true); automationAction(id, 'restore'); }, 'sysop-undo-btn');
  el.append(msg, b);
  el.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape') return;
    e.preventDefault();
    e.stopPropagation();
    hideUndo(true);
  });
  box.appendChild(el);
  undo = { id, name, el, timer: setTimeout(() => hideUndo(), UNDO_TOAST_MS) };
  b.focus({ preventScroll: true });
}

// cancelledRecently(a) -> an automation cancelled less than CANCELLED_ROW_MS ago: its row stays, dim, with Undo
export function cancelledRecently(a, now = Date.now()) {
  return Boolean(a && a.state === 'ended' && /^cancelled by /.test(a.why || '') && a.ended && now - a.ended < CANCELLED_ROW_MS);
}
let dimTimer = null;

// the lines under an automation's name: when it runs · next; then its last run: run N · when · what it found (one line, whole when open)
function autoMeta(a) {
  const last = a.history && a.history.length ? a.history[a.history.length - 1] : a.last_run;
  const when = document.createElement('span');
  when.className = 'sysop-now-sub';
  when.textContent = [cadence(a), a.state === 'paused' ? t('sysop.now_paused') : '',
    a.kind === 'schedule' && a.state === 'active' && a.next ? t('sysop.now_next', { time: fmtClock(a.next) }) : '',
    a.state !== 'ended' && a.expires ? t('sysop.now_ends', { date: fmtDay(a.expires) }) : ''].filter(Boolean).join(' · ');
  const lastEl = document.createElement('span');
  lastEl.className = 'sysop-now-sub sysop-now-last';
  if (last && last.run) {
    lastEl.append(t('sysop.run_n', { n: last.run }));
    if (last.t) lastEl.append(' · ', agoEl(last.t, 'sysop-now-ago'));
    const word = document.createElement('span');
    word.className = `sysop-now-found${last.state === 'failed' ? ' is-failed' : ''}`;
    word.textContent = runWord(last);
    lastEl.append(' · ', word);
    lastEl.title = runWord(last);
  } else {
    lastEl.textContent = t('sysop.now_no_runs');
  }
  return [when, lastEl];
}

// renderAutomationRow(a) -> one schedule or trigger, open when its id is in `open`
export function renderAutomationRow(a) {
  const row = document.createElement('div');
  row.className = `sysop-now-row sysop-now-auto is-${a.state}`;
  row.dataset.auto = a.id;
  const isOpen = open.has(a.id);
  const head = document.createElement('div');
  head.className = 'sysop-now-head';
  const tog = document.createElement('button');
  tog.type = 'button';
  tog.className = 'sysop-now-toggle';
  const name = a.name || (a.kind === 'trigger' ? t('sysop.auto_trigger') : t('sysop.auto_schedule'));
  tog.setAttribute('aria-expanded', String(isOpen));
  tog.setAttribute('aria-controls', `sysop-now-more-${a.id}`);
  tog.title = t('sysop.now_toggle', { name });
  const ico = document.createElement('span');
  ico.className = 'sysop-now-ico';
  ico.setAttribute('aria-hidden', 'true');
  ico.innerHTML = a.kind === 'trigger' ? ICO_BOLT_SVG : ICO_CLOCK_SVG;
  const nm = document.createElement('span');
  nm.className = 'sysop-now-name';
  nm.textContent = name;
  tog.append(ico, nm);
  const flip = () => {
    if (open.has(a.id)) open.delete(a.id); else open.add(a.id);
    lastKey = '';
    renderMission(state.lastSysopSnap || {});
  };
  tog.addEventListener('click', flip);
  // the lines under the name take the row's whole width (the buttons stay on the name's line); a click on them opens the row too,
  // the name's button is the control for the keyboard and a screen reader
  const meta = document.createElement('div');
  meta.className = 'sysop-now-meta';
  meta.append(...autoMeta(a));
  meta.addEventListener('click', flip);
  const acts = document.createElement('div');
  acts.className = 'sysop-now-acts';
  if (a.state === 'ended') {
    row.classList.add('is-cancelled');
    acts.appendChild(button(t('sysop.now_undo'), t('sysop.now_undo_title'), () => { hideUndo(); automationAction(a.id, 'restore'); }));
  } else if (a.state === 'paused') acts.appendChild(button(t('sysop.ev_auto_resume'), t('sysop.ev_auto_resume_title'), () => automationAction(a.id, 'resume')));
  else acts.appendChild(button(t('sysop.ev_auto_pause'), t('sysop.ev_auto_pause_title'), () => automationAction(a.id, 'pause')));
  if (a.state !== 'ended') acts.appendChild(button(t('sysop.ev_auto_cancel'), t('sysop.ev_auto_cancel_title'), () => automationAction(a.id, 'cancel', name)));
  for (const b of acts.children) b.setAttribute('aria-label', `${b.textContent} · ${name}`);
  head.append(tog, acts);
  row.append(head, meta);
  if (isOpen) {
    const more = document.createElement('div');
    more.className = 'sysop-now-more';
    more.id = `sysop-now-more-${a.id}`;
    const runs = (a.history || []).slice(-RUNS_SHOWN).reverse();
    const list = document.createElement('ol');
    list.className = 'sysop-now-runs';
    list.setAttribute('aria-label', t('sysop.now_runs_title'));
    for (const r of runs) {
      const li = document.createElement('li');
      li.className = `sysop-now-run${r.state === 'failed' ? ' is-failed' : ''}`;
      const n = document.createElement('span');
      n.className = 'sysop-now-run-n';
      n.textContent = t('sysop.run_n', { n: r.run || '?' });
      const when = document.createElement('span');
      when.className = 'sysop-now-run-t';
      when.textContent = fmtClock(r.t);
      const w = document.createElement('span');
      w.className = 'sysop-now-run-w';
      w.textContent = runWord(r);
      li.append(n, when, w);
      list.appendChild(li);
    }
    if (!runs.length) {
      const li = document.createElement('li');
      li.className = 'sysop-now-run';
      li.textContent = t('sysop.now_no_runs');
      list.appendChild(li);
    }
    const ph = document.createElement('div');
    ph.className = 'sysop-now-label';
    ph.textContent = t('sysop.now_prompt_title');
    const prompt = document.createElement('p');
    prompt.className = 'sysop-now-prompt';
    prompt.textContent = a.prompt || '';
    more.append(list, ph, prompt);
    row.appendChild(more);
  }
  return row;
}

// missionAgents(terminals) -> the agents worth a row, those that need you first: [{ t, axis, since }]
export function missionAgents(terminals) {
  const out = [];
  for (const tm of terminals || []) {
    if (!tabAgentKind(tm)) continue;
    const st = tabStuck(tm);
    const axis = agentAxis(tabState(tm), { stuck: Boolean(st) });
    if (!(axis in AGENT_RANK)) continue;
    const stalled = state.sentinel && state.sentinel.stalled && state.sentinel.stalled[tm.address];
    const since = axis === 'stuck'
      ? (st ? st.since_ms : (stalled && typeof stalled.since === 'number' ? stalled.since * 1000 : 0))
      : Number(tm.status_ms || 0);
    out.push({ t: tm, axis, since });
  }
  return out.sort((a, b) => AGENT_RANK[a.axis] - AGENT_RANK[b.axis] || (b.since || 0) - (a.since || 0));
}

const stuckFor = (since) => t('tabs.next_stuck_for', { n: Math.max(1, Math.floor((Date.now() - since) / 60000)) });

// renderAgentRow({ t, axis, since }) -> one agent: its glyph and name (a chip that switches to it), its state in words, and when
function renderAgentRow({ t: tm, axis, since }) {
  const row = document.createElement('div');
  row.className = `sysop-now-row sysop-now-agent is-${axis}`;
  row.dataset.tab = tm.address;
  const g = document.createElement('span');
  g.className = 'sysop-now-glyph';
  g.setAttribute('aria-hidden', 'true');
  g.textContent = AGENT_GLYPH[axis] || '';
  const name = tabDisplayName(tm);
  const chip = typeof actions.tabChip === 'function'
    ? actions.tabChip({ address: tm.address, name, kind: tabAgentKind(tm) || 'shell', live: true, unknown: false })
    : Object.assign(document.createElement('span'), { textContent: name });
  chip.classList.add('sysop-now-tab');
  const word = document.createElement('span');
  word.className = 'sysop-now-state';
  word.textContent = t(`sysop.now_agent_${axis}`);
  const meta = document.createElement('span');
  meta.className = 'sysop-now-sub';
  if (axis === 'stuck' && since) {
    const s = document.createElement('span');
    s.className = 'sysop-now-ago';
    s.dataset.since = String(since);
    s.textContent = stuckFor(since);
    meta.appendChild(s);
  } else if (since) {
    meta.appendChild(agoEl(since, 'sysop-now-ago'));
  }
  const msg = tm.status && tm.status.msg && axis === 'working' ? String(tm.status.msg) : '';
  if (msg) {
    const m = document.createElement('span');
    m.className = 'sysop-now-msg';
    m.textContent = msg;
    m.title = msg;
    meta.append(meta.childNodes.length ? ' · ' : '', m);
  }
  const text = document.createElement('span');
  text.className = 'sysop-now-text';
  const top = document.createElement('span');
  top.className = 'sysop-now-line';
  top.append(chip, word);
  text.append(top, meta);
  row.append(g, text);
  return row;
}

function section(title, count) {
  const h = document.createElement('h3');
  h.className = 'sysop-now-section';
  h.textContent = title;
  if (count) {
    const n = document.createElement('span');
    n.className = 'sysop-now-count';
    n.textContent = String(count);
    h.appendChild(n);
  }
  return h;
}

// renderMission(sysop): the Now view, drawn again only when what it shows changed
export function renderMission(sysop) {
  const box = dom.sysopNowEl;
  if (!box || state.sysopView !== 'now') return;
  const panel = state.sysopPanel || null;
  const now = Date.now();
  const autos = (Array.isArray(sysop && sysop.automations) ? sysop.automations : []).filter((a) => a.state !== 'ended' || cancelledRecently(a, now));
  // a cancelled row leaves when its 10 s are over: the view is drawn again then
  clearTimeout(dimTimer);
  const dimLeft = autos.filter((a) => a.state === 'ended').map((a) => CANCELLED_ROW_MS - (now - a.ended));
  if (dimLeft.length) dimTimer = setTimeout(() => { lastKey = ''; renderMission(state.lastSysopSnap || {}); }, Math.max(50, Math.min(...dimLeft) + 20));
  const agents = missionAgents(state.terminals);
  const key = JSON.stringify([panel && panel.name, autos, [...open], agents.map((x) => [x.t.address, tabDisplayName(x.t), x.axis, x.since,
    x.axis === 'working' ? (x.t.status && x.t.status.msg) || '' : '']), locale()]);
  if (key === lastKey) return;
  lastKey = key;
  // the control you are on is found again in what is drawn in its place, and the list stays where you scrolled it
  const was = box.contains(document.activeElement) ? document.activeElement : null;
  const wasRow = was && was.closest('.sysop-now-row');
  const wasAt = was ? [wasRow && (wasRow.dataset.auto || wasRow.dataset.tab), was.className] : null;
  const top = box.scrollTop;
  // everything but the undo toast goes; what is drawn goes before it
  for (const n of Array.from(box.childNodes)) if (!undo || n !== undo.el) n.remove();
  const put = (el) => box.insertBefore(el, undo && undo.el.parentNode === box ? undo.el : null);
  if (panel && panel.eventsEmpty) {
    const off = document.createElement('div');
    off.className = 'sysop-now-empty';
    off.textContent = t(panel.eventsEmpty);
    put(off);
    return;
  }
  if (!autos.length && !agents.length) {
    const empty = document.createElement('div');
    empty.className = 'sysop-now-empty';
    const h = document.createElement('div');
    h.className = 'sysop-now-empty-title';
    h.textContent = t('sysop.now_empty');
    const p = document.createElement('div');
    p.className = 'sysop-now-empty-sub';
    p.textContent = t('sysop.now_empty_sub');
    empty.append(h, p);
    put(empty);
  }
  if (agents.length) {
    const sec = document.createElement('section');
    sec.className = 'sysop-now-group';
    sec.appendChild(section(t('sysop.now_agents'), agents.length));
    for (const x of agents) sec.appendChild(renderAgentRow(x));
    put(sec);
  }
  if (autos.length) {
    const sec = document.createElement('section');
    sec.className = 'sysop-now-group';
    sec.appendChild(section(t('sysop.now_automations'), autos.filter((a) => a.state !== 'ended').length));
    for (const a of autos) sec.appendChild(renderAutomationRow(a));
    put(sec);
  }
  box.scrollTop = top;
  if (wasAt) {
    const rows = Array.from(box.querySelectorAll('.sysop-now-row'));
    const row = rows.find((r) => (r.dataset.auto || r.dataset.tab) === wasAt[0]);
    const el = row && Array.from(row.querySelectorAll('button')).find((b) => b.className === wasAt[1] && (b.textContent === was.textContent || b.className.includes('toggle')));
    if (el) el.focus({ preventScroll: true });
  }
}

// tickTimes(root): the relative times move on without a redraw
export function tickTimes(root) {
  if (!root) return;
  for (const el of root.querySelectorAll('[data-ts]')) {
    const v = fmtAgo(Number(el.dataset.ts));
    if (el.textContent !== v) el.textContent = v;
  }
  for (const el of root.querySelectorAll('[data-since]')) {
    const v = stuckFor(Number(el.dataset.since));
    if (el.textContent !== v) el.textContent = v;
  }
}

// forget the drawn key, so the next renderMission draws (a language change, a view switch)
export function resetMission() {
  lastKey = '';
}
