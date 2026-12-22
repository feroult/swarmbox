// The Sysop panel's Now view (G13): what runs, without asking the chat, in the manner of a CI status page.
// - One row per schedule or trigger: its name, when it runs in words, its last run (run N · when · what it found) and its next run.
//   Its one action, Pause (or Resume), is quiet text at the end of the name's line, always shown; Cancel is in the row's ⋯ menu (G47).
//   The row opens to what it does (its `about` line, else the user's words), its last runs, the ones that say the same folded into ranges
//   ("runs 1–5 · pulse ok"), and a closed Instructions disclosure over its prompt (G50: the brain's words, never shown unasked). A schedule
//   whose last run failed has a small error mark and the reason on its last-run line. The ended ones stay a day in a dim Ended group.
// - Cancel is undone, not confirmed (G44): an undo toast for 8 s at the foot of the view (focus on its Undo, Esc closes it), and the
//   row stays 10 s, dim, with Undo in place of its actions. The server restores a cancel for 10 minutes (Events keeps an Undo as long).
//   Pause, Resume and Restore answer with the same panel toast, without Undo (G55). Every toast names its schedule, and in Now it sits
//   just under the schedule's row, over the rows below without moving them (G62); without that row it sits at the foot.
// - One row per agent that works, is stuck, needs you, failed or is done, with how long ago it last reported; the ones that need you
//   come first. An idle agent and a shell have no row. An agent that needs you has Answer (its tab, on this tap only), a stuck one
//   Ask sysop (the question in the composer). Where the sidebar shows the agents, only those that need you, failed or are stuck have
//   a row, and the rest is a count ("2 working").
// Built from the sysop snapshot (automations with their history, sysop-store.mjs readAutomations) and the tabs (state.terminals, the
// stuck detector, the sentinel). It is drawn again only when what it shows changes; the relative times move in place.

import { state, dom, actions } from './state.js';
import { ICO_CLOCK_SVG, ICO_BOLT_SVG, tabState, tabStuck, tabDisplayName, tabAgentKind } from './icons.js';
import { agentAxis, AGENT_GLYPH } from './card-status.js';
import { fmtAgo, fmtClock } from './sysop-context.js';
import { t, locale, errorText } from './i18n.js';
import { boxFetch } from './box-call.js';

const RANGES_SHOWN = 5;          // an open row lists its last runs as this many ranges, then "Show all"
const ENDED_FOR = 24 * 3600000;  // an ended schedule stays in the Ended group this long
const UNDO_TOAST_MS = 8000;     // the undo toast after a Cancel
const TOAST_MS = 2400;          // the panel toast after a Pause, a Resume or a Restore
const ERROR_TOAST_MS = 5000;    // the panel toast of an action the sysop refused
const CANCELLED_ROW_MS = 10000; // the cancelled row stays this long, dim, with Undo
export const RESTORE_MS = 600000; // the server restores a cancel this long (automations.RESTORE_FOR)
// the agents' order: the ones that need you first
const AGENT_RANK = { blocked: 0, error: 1, stuck: 2, working: 3, done: 4 };
const open = new Set();     // the automations whose rows are open, by id: kept across redraws
const allRuns = new Set();  // the open rows that show all their runs
const instructions = new Set(); // the open rows whose Instructions (the brain's prompt) are shown
let menuFor = '';           // the automation whose ⋯ menu is open
let lastKey = '';

// aboutLine(a) -> what an automation (or a run of it: the same fields) does, as the user reads it: its `about` line, when it is in the
// page's language or its language was not kept; else when it runs, in the page's words ("Every 1 min"). After a switch of the box
// language the brain re-words `about` at the automation's next run (automations.frame); a schedule the breaker holds has no next run, so
// until then the page never shows a line in the other language (G85). An automation made before `about`: the user's words, else when.
const sameLang = (x, y) => String(x).split('-')[0].toLowerCase() === String(y).split('-')[0].toLowerCase();
export function aboutLine(a) {
  if (a.about && (!a.about_lang || sameLang(a.about_lang, locale()))) return a.about;
  if (!a.about && a.asked) return t('sysop.now_you_asked', { text: a.asked });
  const when = cadence(a);
  return when ? when.charAt(0).toLocaleUpperCase(locale()) + when.slice(1) : '';
}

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
  if (/^brain_(quota|login)$/.test(code)) return failShort(code);
  const s = t(key);
  return s === key ? '' : s;
}

// A failure in words (G84): one cause per error_code (the breaker's brain_paused_<x> is brain_<x>, a lost run's lost_run is lost, an unknown
// or missing code is "other"), and per cause one sentence (sysop.fail_<cause>) and one short form (sysop.fail_<cause>_short), with the
// time quota comes back when there is one. Chat, Now and Events word every failure from these; the brain's raw text is never shown.
const FAIL_CAUSES = new Set(['quota', 'login', 'overloaded', 'timeout', 'exit', 'error', 'lost', 'incomplete', 'queue_full', 'service_stopped',
  'disk_full', 'internal']);
export function failCause(code) {
  const c = String(code || '').replace(/^brain_(?:paused_)?/, '').replace(/^lost_run$/, 'lost');
  return FAIL_CAUSES.has(c) ? c : 'other';
}
// failSentence(code, until) -> "The Sysop is out of quota until Dec 8, 00:20."; until in ms, 0 without one
export function failSentence(code, until = 0) {
  const c = failCause(code);
  return c === 'quota' && until > 0 ? t('sysop.fail_quota_until', { time: fmtClock(until) }) : t(`sysop.fail_${c}`);
}
// failShort(code, until, clock) -> "out of quota until 00:20", for a line; `clock` formats the time (a line may say the time only)
export function failShort(code, until = 0, clock = fmtClock) {
  const c = failCause(code);
  return c === 'quota' && until > 0 ? t('sysop.fail_quota_until_short', { time: clock(until) }) : t(`sysop.fail_${c}_short`);
}

// brainClass(a) -> 'quota' or 'login' when the brain breaker paused this automation (its why: "brain: out of quota"), else ''
export function brainClass(a) {
  if (!a || a.state !== 'paused' || a.paused_by !== 'brain') return '';
  return /not logged in/.test(a.why || '') ? 'login' : 'quota';
}

// pausedWord(a) -> why a paused automation is paused, and by whom: "paused by you", "paused · brain out of quota" (G65; until when is
// said once, by the brain line at the top of Now)
export function pausedWord(a) {
  const cls = brainClass(a);
  if (cls) return `${t('sysop.now_paused')} · ${failShort(`brain_${cls}`)}`;
  return ['user', 'sysop', 'phone'].includes(a.paused_by) ? t(`sysop.now_paused_${a.paused_by}`) : t('sysop.now_paused');
}

// breakerRun(a, r) -> 'quota' or 'login' when run r failed because the brain was out of it, and the breaker has resumed the automation
// since: the run's error is old news, said as such ("out of quota · resumed 14:05"), without the error mark
function breakerRun(a, r) {
  const m = /^brain_(?:paused_)?(quota|login)$/.exec(String((r && r.error_code) || ''));
  return m && a.state === 'active' && a.brain_back && (r.t || 0) <= a.brain_back ? m[1] : '';
}
// heldRun(a, r) -> the same while the breaker still holds it: the brain line at the top says the whole sentence, the run only its cause
function heldRun(a, r) {
  const m = /^brain_(?:paused_)?(quota|login)$/.exec(String((r && r.error_code) || ''));
  return m && brainClass(a) ? m[1] : '';
}

const unmd = (s) => String(s).replace(/`([^`\n]+)`/g, '$1').replace(/\*\*([^*\n]+)\*\*/g, '$1');
// runWord(r) -> what a run found, in a few words: the sentence it sent the user (its news, in the chat's and Events' words, G75), else
// "nothing new" for a run that ended quiet, whatever its summary says (G83: the chat's row says it so), else its summary, else how it ended
function runWord(r) {
  if (r.state === 'failed' || r.state === 'lost') return failShort(r.state === 'lost' && !r.error_code ? 'lost' : r.error_code, Number(r.error_until) || 0);
  if (r.news) return unmd(r.news);
  if (r.quiet) return t('sysop.runs_nothing_new');
  if (r.summary) return unmd(r.summary);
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

// a row's action: quiet text, the accent on hover and focus, its 40 px target on a phone from padding (no box)
function button(label, title, onClick, extra = '') {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = `sysop-now-btn${extra ? ` ${extra}` : ''}`;
  b.textContent = label;
  if (title) b.title = title;
  b.addEventListener('click', () => onClick());
  return b;
}

// automationAction(id, action, name): pause, resume, cancel or restore; each answers with the panel toast (G55), a cancel's with its Undo
export async function automationAction(id, action, name = '') {
  let r = null;
  let data = {};
  try {
    r = await boxFetch('/api/sysop/automation', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ id, action }) });
    data = await r.json().catch(() => ({}));
  } catch (_) { r = null; }
  if (!r || !r.ok) { showPanelToast(errorText(data, t('sysop.ev_auto_not_changed')), { id, error: true, ms: ERROR_TOAST_MS }); return false; }
  const named = { name: name || autoName(id) };
  if (action === 'cancel') showUndo(id, named.name);
  else showPanelToast({ pause: t('sysop.ev_auto_paused_toast', named), resume: t('sysop.ev_auto_resumed_toast', named), restore: t('sysop.ev_auto_restored_toast', named) }[action] || t('sysop.end_done'), { id });
  return true;
}

// autoName(id): the schedule's name from the last snapshot, for a toast whose caller did not give it
function autoName(id) {
  const all = state.lastSysopSnap && Array.isArray(state.lastSysopSnap.automations) ? state.lastSysopSnap.automations : [];
  const a = all.find((x) => x && x.id === id);
  if (!a) return t('sysop.ev_auto_fallback');
  return a.name || (a.kind === 'trigger' ? t('sysop.auto_trigger') : t('sysop.auto_schedule'));
}

// ---- the panel toast (G55): every action of Now (and Events' Undo) answers here, never in the terminal pane. One at a time, at the
// foot of the view the action came from, kept across that view's redraws (renderMission and renderEvents draw before it), so its focus
// is never lost; a cancel's carries Undo and takes the focus, the others only say what happened
let toast = null;    // { id, el, host, timer, undo }

function hideToast(refocus = false) {
  if (!toast) return;
  const { id, el, timer, undo } = toast;
  clearTimeout(timer);
  const had = el.contains(document.activeElement);
  el.remove();
  toast = null;
  if (undo && (had || refocus)) {
    const row = dom.sysopNowEl && dom.sysopNowEl.querySelector(`.sysop-now-row[data-auto="${id}"] button`);
    if (row) row.focus({ preventScroll: true });
  }
}

// keepPanelToast(box): a view that cleared itself puts the toast back at its foot
export function keepPanelToast(box) {
  if (toast && toast.host === box && toast.el.parentNode !== box) box.appendChild(toast.el);
}

// placeToast(): in Now, the toast of a schedule's action sits 4 px under that schedule's row, over what follows (G62: it answers
// where the click was, ~220 px away at the foot before); without the row (Events, a row gone) it is the sticky foot again
const TOAST_GAP = 4;
function placeToast() {
  if (!toast) return;
  const { el, host, id } = toast;
  const found = host === dom.sysopNowEl && id ? host.querySelector(`.sysop-now-row[data-auto="${id}"]`) : null;
  const row = found && typeof found.getBoundingClientRect === 'function' ? found : null;
  el.classList.toggle('is-anchored', Boolean(row));
  if (!row) { el.style.top = el.style.left = el.style.width = ''; return; }
  const hb = host.getBoundingClientRect();
  const rb = row.getBoundingClientRect();
  el.style.top = `${Math.round(rb.bottom - hb.top + host.scrollTop + TOAST_GAP)}px`;
  el.style.left = `${Math.round(rb.left - hb.left + (host.scrollLeft || 0))}px`;
  el.style.width = `${Math.round(rb.width)}px`;
}

// showPanelToast(text, {id, error, ms, action}) -> the toast's element (null without a view to hold it)
export function showPanelToast(text, { id = '', error = false, ms = TOAST_MS, action = null } = {}) {
  const box = state.sysopView === 'events' && dom.sysopEventsEl ? dom.sysopEventsEl : dom.sysopNowEl;
  hideToast();
  if (!box) return null;
  const el = document.createElement('div');
  el.className = `sysop-undo${error ? ' is-error' : ''}`;
  el.setAttribute('role', error ? 'alert' : 'status');
  const msg = document.createElement('span');
  msg.className = 'sysop-undo-text';
  msg.textContent = text;
  el.appendChild(msg);
  if (action) el.appendChild(action);
  el.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape') return;
    e.preventDefault();
    e.stopPropagation();
    hideToast(true);
  });
  box.appendChild(el);
  toast = { id, el, host: box, undo: Boolean(action), timer: setTimeout(() => hideToast(), ms) };
  placeToast();
  return el;
}

export function showUndo(id, name) {
  const b = button(t('sysop.now_undo'), t('sysop.now_undo_title'), () => { hideToast(true); automationAction(id, 'restore', name); }, 'sysop-undo-btn');
  if (showPanelToast(t('sysop.now_cancelled_toast', { name: name || t('sysop.ev_auto_fallback') }), { id, ms: UNDO_TOAST_MS, action: b })) {
    b.focus({ preventScroll: true });
  }
}

// cancelledRecently(a) -> an automation cancelled less than CANCELLED_ROW_MS ago: its row stays, dim, with Undo
export function cancelledRecently(a, now = Date.now()) {
  return Boolean(a && a.state === 'ended' && /^cancelled by /.test(a.why || '') && a.ended && now - a.ended < CANCELLED_ROW_MS);
}
let dimTimer = null;

// endedEvent(a, events) -> the last `ended` or `cancelled` event of an automation, which says why it ended (why_code), or null
function endedEvent(a, events) {
  return (events || []).filter((e) => e && e.kind === 'automation' && e.auto === a.id && (e.phase === 'ended' || e.phase === 'cancelled')).pop() || null;
}
function endedWhy(a, events) {
  const ev = endedEvent(a, events);
  return ev ? autoWhy(ev.why_code, runsMade(a)) : '';
}
// runsMade(x) -> the runs an automation (or its event) made, as the user counts them (G82): with a run limit, the ones that count toward it
// (a run the host or the brain failed is made again and does not); without one, the runs that did not fail. A record kept before the
// counts were kept has its fired runs.
export function runsMade(x) {
  const v = x.max_runs ? x.counted : x.ok_runs;
  return Number(v === undefined || v === null ? x.runs : v) || 0;
}
// failedWord(x) -> "2 failed" when runs of it failed (whatever the reason), else ''
export function failedWord(x) {
  const n = Number(x.failed_runs) || 0;
  return n ? t('sysop.runs_failed_n', { n }) : '';
}
// shortDay(ms) -> a day in a few letters of the page's language: "Dec 14", "14 dez." (no "de"); its spaces never break the line
export function shortDay(ms) {
  if (!ms) return '';
  const parts = new Intl.DateTimeFormat(locale(), { month: 'short', day: 'numeric' }).formatToParts(new Date(ms));
  return parts.filter((x) => x.type === 'day' || x.type === 'month').map((x) => x.value).join('\u00a0');
}
// ends(ms) -> when it ends: a time today, else a day
function ends(ms) {
  return new Date(ms).toDateString() === new Date().toDateString() ? fmtClock(ms) : shortDay(ms);
}
// limitWord(a) -> a schedule's run limit, in place of its end date: "4 of 6 runs", the runs that ended and count toward it, whatever runs
// now ("stops after 6 runs" before its first run ended), and "1 failed" held to it when runs failed (G82); '' without a limit (a one-time
// `at` has a limit of one, said by its cadence)
export function limitWord(a) {
  const max = Number(a.max_runs) || 0;
  if (!max || a.at) return '';
  const n = runsMade(a);
  const failed = failedWord(a);
  return (n ? t('sysop.now_runs_of', { n, max }) : t('sysop.now_limit', { n: max })) + (failed ? GLUE + failed : '');
}
// cadenceParts(a, events) -> the words of the line under a name, each kept whole on a line (only the cadence itself may wrap)
function cadenceParts(a, events) {
  if (a.state === 'ended' && !cancelledRecently(a)) {
    // its runs, unless why it ended already counts them ("after 12 runs")
    // and how many failed, beside the count: "ended 11:32 · after 6 runs · 2 failed", "4 runs · 1 failed · ended 11:32 · expired" (G82)
    const byLimit = (endedEvent(a, events) || {}).why_code === 'max_runs';
    return [byLimit ? '' : t('sysop.runs_count', { n: runsMade(a) }), byLimit ? '' : failedWord(a),
      a.ended ? t('sysop.now_ended_at', { time: fmtClock(a.ended) }) : '', endedWhy(a, events), byLimit ? failedWord(a) : ''];
  }
  const limit = a.state !== 'ended' ? limitWord(a) : '';
  return [cadence(a), a.state === 'paused' ? pausedWord(a) : '',
    a.kind === 'schedule' && a.state === 'active' && a.next ? t('sysop.now_next', { time: fmtClock(a.next) }) : '',
    limit || (a.state !== 'ended' && a.expires ? t('sysop.now_ends', { date: ends(a.expires) }) : '')];
}

// SEP: the separator between the words of a line; GLUE: the same, held to the words on both sides (no break beside it)
export const SEP = ' · ';
const GLUE = '\u00a0·\u00a0';
// the lines under an automation's name: when it runs · next (an ended one: its runs · when it ended · why); then its last run:
// run N · when · what it found (one line, whole when open), with a small error mark when it failed
function autoMeta(a, events) {
  const last = a.history && a.history.length ? a.history[a.history.length - 1] : a.last_run;
  const when = document.createElement('span');
  when.className = 'sysop-now-sub sysop-now-when';
  const line = document.createElement('span');
  line.className = 'sysop-now-parts';
  when.appendChild(line);
  // the line breaks only between its parts ("until Dec 14" never leaves "14" alone on the next line), and each separator belongs to
  // the part after it: the one that starts a line is clipped (.sysop-now-parts), so no line starts or ends with "·". The end of a live
  // schedule (its run limit or its end date) is its second line, on purpose: "every minute · next 06:54" / "until Dec 14"
  const words = cadenceParts(a, events);
  const endsLine = a.state !== 'ended' && Boolean(words[3]);
  words.filter(Boolean).forEach((word, i, all) => {
    if (endsLine && i && i === all.length - 1) {
      const br = document.createElement('span');
      br.className = 'sysop-now-break';
      line.appendChild(br);
    }
    const part = document.createElement('span');
    part.className = i ? 'sysop-now-part' : 'sysop-now-part is-cadence';
    const sep = document.createElement('span');
    sep.className = 'sysop-now-sep';
    sep.setAttribute('aria-hidden', 'true');
    sep.textContent = i ? SEP : '';
    const w = document.createElement('span');
    w.className = 'sysop-now-word';
    w.textContent = word;
    part.append(sep, w);
    line.appendChild(part);
  });
  const lastEl = document.createElement('span');
  lastEl.className = 'sysop-now-sub sysop-now-last';
  if (last && last.run) {
    // "run 5 · 09:24 · " holds to the first word of what it found: the line wraps inside those words, never beside a "·". The time is
    // the run's clock time, as the chat's row and Events say it (G75), not "now"
    lastEl.append(t('sysop.run_n', { n: last.run }));
    if (last.t) {
      const at = document.createElement('span');
      at.className = 'sysop-now-at';
      at.textContent = fmtClock(last.t);
      lastEl.append(GLUE, at);
    }
    lastEl.append(GLUE);
    const old = breakerRun(a, last);
    if ((last.state === 'failed' || last.state === 'lost') && !old) {
      const mark = document.createElement('span');
      mark.className = 'sysop-now-fail';
      mark.setAttribute('role', 'img');
      mark.setAttribute('aria-label', t('sysop.end_failed'));
      mark.textContent = AGENT_GLYPH.error;
      lastEl.append(mark, '\u00a0');
    }
    const word = document.createElement('span');
    word.className = 'sysop-now-found';
    const held = heldRun(a, last);
    word.textContent = old ? `${failShort(`brain_${old}`)} · ${t('sysop.now_resumed', { time: fmtClock(a.brain_back) })}`
    : held ? failShort(`brain_${held}`) : runWord(last);
    lastEl.append(word);
    lastEl.title = word.textContent;
  } else {
    lastEl.textContent = t('sysop.now_no_runs');
  }
  return [when, lastEl];
}

// runRanges(history) -> the runs, newest first, the ones that say the same as the run before them folded into one range: the quiet
// runs in a row are one ("runs 4–9 · nothing new"), and so are the runs that repeat a reply (same_as_prev, from G43's runReplyKey in
// sysop-store.mjs: "runs 1–5 · pulse ok"). A failed or stopped run is always its own. [{ runs: [oldest … newest], last }]
export function runRanges(history) {
  const out = [];
  for (const r of history || []) {
    const cur = out[out.length - 1];
    const prev = cur && cur.last;
    const plain = r.state === 'done';
    const joins = cur && plain && !r.news && !prev.news && prev.state === 'done' && (r.quiet ? prev.quiet : (!prev.quiet && r.same_as_prev));
    if (joins) { cur.runs.push(r); cur.last = r; } else out.push({ runs: [r], last: r });
  }
  return out.reverse();
}

function runsLabel(runs) {
  const a = runs[0].run;
  const b = runs[runs.length - 1].run;
  if (runs.length === 1) return t('sysop.run_n', { n: a || '?' });
  return a && b ? t('sysop.runs_range', { a, b }) : t('sysop.runs_count', { n: runs.length });
}
// runsTime(runs) -> when a range ran: "05:13 AM", or "05:11–05:12 AM" (a day period both share is said once, at the end)
function runsTime(runs) {
  const a = fmtClock(runs[0].t);
  const b = fmtClock(runs[runs.length - 1].t);
  if (runs.length === 1 || a === b) return a;
  const tail = (s) => (s.match(/\D+$/) || [''])[0];
  return tail(a) && tail(a) === tail(b) ? `${a.slice(0, -tail(a).length)}–${b}` : `${a}–${b}`;
}

// the ⋯ menu of a row: Cancel, the one action that ends something, away from the row's quiet one (G44's undo follows it)
function rowMenu(a, name, btn) {
  const menu = document.createElement('div');
  menu.className = 'sysop-now-menu';
  menu.id = `sysop-now-menu-${a.id}`;
  menu.setAttribute('role', 'menu');
  menu.setAttribute('aria-label', t('sysop.now_menu', { name }));
  const item = document.createElement('button');
  item.type = 'button';
  item.className = 'sysop-now-menu-item is-danger';
  item.setAttribute('role', 'menuitem');
  item.textContent = t(a.kind === 'trigger' ? 'sysop.now_cancel_trigger' : 'sysop.now_cancel_schedule');
  item.title = t('sysop.ev_auto_cancel_title');
  item.addEventListener('click', () => { closeMenu(); automationAction(a.id, 'cancel', name); });
  menu.addEventListener('keydown', (e) => {
    const items = Array.from(menu.querySelectorAll('[role="menuitem"]'));
    const i = items.indexOf(document.activeElement);
    if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); closeMenu(true); }
    else if (e.key === 'Tab') closeMenu();
    else if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault();
      const next = items[(i + (e.key === 'ArrowDown' ? 1 : items.length - 1)) % items.length];
      if (next) next.focus({ preventScroll: true });
    }
  });
  menu.appendChild(item);
  btn.setAttribute('aria-expanded', 'true');
  return menu;
}

function redraw() {
  lastKey = '';
  renderMission(state.lastSysopSnap || {});
}
// closeMenu(refocus): the open ⋯ menu closes; refocus puts the focus back on its ⋯
function closeMenu(refocus = false) {
  if (!menuFor) return;
  const id = menuFor;
  menuFor = '';
  redraw();
  if (refocus) {
    const b = dom.sysopNowEl && dom.sysopNowEl.querySelector(`.sysop-now-row[data-auto="${id}"] .sysop-now-menu-btn`);
    if (b) b.focus({ preventScroll: true });
  }
}
let menuListener = false;
function watchMenu() {
  if (menuListener || typeof document === 'undefined') return;
  menuListener = true;
  document.addEventListener('pointerdown', (e) => {
    if (!menuFor) return;
    const tgt = e.target;
    if (tgt && typeof tgt.closest === 'function' && tgt.closest('.sysop-now-menu, .sysop-now-menu-btn')) return;
    closeMenu();
  }, true);
}

// renderAutomationRow(a, events) -> one schedule or trigger, open when its id is in `open`
export function renderAutomationRow(a, events = []) {
  const row = document.createElement('div');
  const ended = a.state === 'ended' && !cancelledRecently(a);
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
    redraw();
  };
  tog.addEventListener('click', flip);
  // the lines under the name take the row's whole width (the actions stay on the name's line); a click on them opens the row too,
  // the name's button is the control for the keyboard and a screen reader
  const meta = document.createElement('div');
  meta.className = 'sysop-now-meta';
  meta.append(...autoMeta(a, events));
  meta.addEventListener('click', flip);
  const acts = document.createElement('div');
  acts.className = 'sysop-now-acts';
  let menu = null;
  if (a.state === 'ended' && !ended) {
    row.classList.add('is-cancelled');
    acts.appendChild(button(t('sysop.now_undo'), t('sysop.now_undo_title'), () => { hideToast(); automationAction(a.id, 'restore', name); }));
  } else if (!ended) {
    if (a.state === 'paused') acts.appendChild(button(t('sysop.ev_auto_resume'), t('sysop.ev_auto_resume_title'), () => automationAction(a.id, 'resume', name)));
    else acts.appendChild(button(t('sysop.ev_auto_pause'), t('sysop.ev_auto_pause_title'), () => automationAction(a.id, 'pause', name)));
    const more = document.createElement('button');
    more.type = 'button';
    more.className = 'sysop-now-menu-btn';
    more.textContent = '⋯';
    more.title = t('sysop.now_menu', { name });
    more.setAttribute('aria-haspopup', 'menu');
    more.setAttribute('aria-expanded', 'false');
    more.setAttribute('aria-controls', `sysop-now-menu-${a.id}`);
    more.addEventListener('click', () => {
      if (menuFor === a.id) { closeMenu(true); return; }
      menuFor = a.id;
      watchMenu();
      redraw();
      const first = dom.sysopNowEl && dom.sysopNowEl.querySelector(`.sysop-now-row[data-auto="${a.id}"] .sysop-now-menu-item`);
      if (first) first.focus({ preventScroll: true });
    });
    more.addEventListener('keydown', (e) => {
      if (e.key !== 'ArrowDown' || menuFor === a.id) return;
      e.preventDefault();
      more.click();
    });
    acts.appendChild(more);
    if (menuFor === a.id) menu = rowMenu(a, name, more);
  }
  for (const b of acts.querySelectorAll('.sysop-now-btn')) b.setAttribute('aria-label', `${b.textContent} · ${name}`);
  head.append(tog, acts);
  row.append(head);
  if (menu) row.append(menu);
  row.append(meta);
  if (isOpen) {
    const more = document.createElement('div');
    more.className = 'sysop-now-more';
    more.id = `sysop-now-more-${a.id}`;
    // what it does, in the user's words: `about` (the box language), else what they asked; the prompt is the brain's own text, with command
    // names and control words, so it waits behind a closed Instructions disclosure (G50)
    const aboutText = a.about || a.asked ? aboutLine(a) : '';
    if (aboutText) {
      const about = document.createElement('p');
      about.className = 'sysop-now-about';
      about.textContent = aboutText;
      more.append(about);
    }
    const ranges = runRanges(a.history);
    const shown = allRuns.has(a.id) ? ranges : ranges.slice(0, RANGES_SHOWN);
    const list = document.createElement('ol');
    list.className = 'sysop-now-runs';
    list.setAttribute('aria-label', t('sysop.now_runs_title'));
    for (const { runs, last } of shown) {
      const li = document.createElement('li');
      li.className = `sysop-now-run${last.state === 'failed' || last.state === 'lost' ? ' is-failed' : ''}${runs.length > 1 ? ' is-range' : ''}`;
      // the label column (which runs, and when, under it) is one width for the whole list, so every reply starts at the same x
      const label = document.createElement('span');
      label.className = 'sysop-now-run-l';
      const n = document.createElement('span');
      n.className = 'sysop-now-run-n';
      n.textContent = runsLabel(runs);
      const when = document.createElement('span');
      when.className = 'sysop-now-run-t';
      when.textContent = runsTime(runs);
      label.append(n, when);
      const w = document.createElement('span');
      w.className = 'sysop-now-run-w';
      w.textContent = runWord(last);
      li.append(label, w);
      list.appendChild(li);
    }
    if (!ranges.length) {
      const li = document.createElement('li');
      li.className = 'sysop-now-run';
      li.textContent = t('sysop.now_no_runs');
      list.appendChild(li);
    }
    more.append(list);
    if (shown.length < ranges.length) {
      more.append(button(t('sysop.runs_show_all', { n: (a.history || []).length }), '', () => { allRuns.add(a.id); redraw(); }, 'sysop-now-all'));
    }
    // the store sends the last runs only (the record keeps 50): say that older ones exist, so run 271 is not taken for the first
    const sent = (a.history || []).length;
    if (sent > 0 && (Number(a.runs) || 0) > sent) {
      const older = document.createElement('div');
      older.className = 'sysop-now-sub sysop-now-older';
      older.textContent = t('sysop.now_runs_last_of', { shown: sent, n: Number(a.runs) });
      more.append(older);
    }
    if (a.prompt) {
      const shown = instructions.has(a.id);
      const disc = button(t('sysop.now_instructions'), t('sysop.now_instructions_title'), () => {
        if (instructions.has(a.id)) instructions.delete(a.id); else instructions.add(a.id);
        redraw();
        const again = dom.sysopNowEl && dom.sysopNowEl.querySelector(`.sysop-now-row[data-auto="${a.id}"] .sysop-now-disc`);
        if (again) again.focus({ preventScroll: true });
      }, 'sysop-now-disc');
      disc.setAttribute('aria-expanded', String(shown));
      disc.setAttribute('aria-controls', `sysop-now-instr-${a.id}`);
      more.append(disc);
      if (shown) {
        const box = document.createElement('div');
        box.className = 'sysop-now-instr';
        box.id = `sysop-now-instr-${a.id}`;
        if (a.about && a.asked) {
          const asked = document.createElement('p');
          asked.className = 'sysop-now-asked';
          asked.textContent = t('sysop.now_you_asked', { text: a.asked });
          box.append(asked);
        }
        const prompt = document.createElement('p');
        prompt.className = 'sysop-now-prompt';
        prompt.textContent = a.prompt;
        box.append(prompt);
        more.append(box);
      }
    }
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

// the agents that ask for something: the rest is a count where the sidebar already lists them
const ACTS_ON = new Set(['blocked', 'error', 'stuck']);
// sidebarShown() -> the sidebar lists the agents beside the panel (a wide window, the sidebar open, the panel not in focus)
export function sidebarShown() {
  const app = dom.appEl;
  if (!app || !app.dataset) return false;
  const wide = typeof window !== 'undefined' && typeof window.matchMedia === 'function' ? window.matchMedia('(min-width: 861px)').matches : true;
  return wide && app.dataset.sidebarOpen === '1' && app.dataset.sysopFocus !== '1';
}

const stuckFor = (since) => t('tabs.next_stuck_for', { n: Math.max(1, Math.floor((Date.now() - since) / 60000)) });

// Answer: the agent's tab, where its question is, on the user's tap only (G01); on a phone the sheet steps aside
function answer(tm) {
  if (typeof actions.exitSysopFocus === 'function') actions.exitSysopFocus();
  if (state.activeId !== tm.address && typeof actions.connectPty === 'function') actions.connectPty(tm.address);
  // its terminal takes the keys at once on a desktop, even from the composer (G67); a phone keeps its focus
  if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop({ user: true });
  if (dom.appEl && dom.appEl.dataset.mobileSysop === '1' && typeof actions.setMobileSysop === 'function') actions.setMobileSysop(false);
}

// renderAgentRow({ t, axis, since }) -> one agent: its glyph and name (a chip that switches to it), its state in words, and when;
// one that needs you has Answer, a stuck one Ask sysop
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
    meta.append(meta.childNodes.length ? GLUE : '', m);
  }
  const text = document.createElement('span');
  text.className = 'sysop-now-text';
  const top = document.createElement('span');
  top.className = 'sysop-now-line';
  top.append(chip, word);
  text.append(top, meta);
  row.append(g, text);
  let act = null;
  if (axis === 'blocked') act = button(t('sysop.now_answer'), t('sysop.now_answer_title', { name }), () => answer(tm));
  else if (axis === 'stuck') {
    act = button(t('tabs.stuck_ask'), t('tabs.stuck_ask_title', { name }), () => {
      const n = Math.max(1, Math.floor((Date.now() - (since || Date.now())) / 60000));
      if (typeof actions.askSysop === 'function') actions.askSysop(t('tabs.stuck_ask_goal', { name, n }));
    });
  }
  if (act) {
    act.setAttribute('aria-label', `${act.textContent} · ${name}`);
    const acts = document.createElement('span');
    acts.className = 'sysop-now-acts';
    acts.appendChild(act);
    row.appendChild(acts);
  }
  return row;
}

// the brain breaker holds the schedules: one line at the top of Now says why and until when, in the failure's sentence (G65, G84)
function brainBanner(autos) {
  const held = autos.filter((a) => brainClass(a));
  if (!held.length) return null;
  const cls = held.some((a) => brainClass(a) === 'login') ? 'login' : 'quota';
  const until = cls === 'quota' ? Math.max(0, ...held.map((a) => a.paused_until || 0)) : 0;
  const row = document.createElement('div');
  // an agent row's shape and its "needs you" color (no new style): the glyph, the reason, and how the timers come back under it
  row.className = 'sysop-now-row sysop-now-agent is-blocked sysop-now-brain';
  row.setAttribute('role', 'status');
  const g = document.createElement('span');
  g.className = 'sysop-now-glyph';
  g.setAttribute('aria-hidden', 'true');
  g.textContent = AGENT_GLYPH.blocked;
  const text = document.createElement('span');
  text.className = 'sysop-now-text';
  const top = document.createElement('span');
  top.className = 'sysop-now-line';
  const word = document.createElement('span');
  word.className = 'sysop-now-state';
  word.textContent = failSentence(`brain_${cls}`, until);
  top.appendChild(word);
  const sub = document.createElement('span');
  sub.className = 'sysop-now-sub';
  sub.textContent = t('sysop.fail_paused');
  text.append(top, sub);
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
  const all = Array.isArray(sysop && sysop.automations) ? sysop.automations : [];
  const events = Array.isArray(sysop && sysop.events) ? sysop.events : [];
  const autos = all.filter((a) => a.state !== 'ended' || cancelledRecently(a, now));
  // an ended schedule (by itself, or cancelled more than 10 s ago) stays a day in the dim Ended group, newest first
  const ended = all.filter((a) => a.state === 'ended' && !cancelledRecently(a, now) && a.ended && now - a.ended < ENDED_FOR);
  if (menuFor && !autos.some((a) => a.id === menuFor && a.state !== 'ended')) menuFor = '';
  // a cancelled row leaves when its 10 s are over: the view is drawn again then
  clearTimeout(dimTimer);
  const dimLeft = autos.filter((a) => a.state === 'ended').map((a) => CANCELLED_ROW_MS - (now - a.ended));
  if (dimLeft.length) dimTimer = setTimeout(() => { lastKey = ''; renderMission(state.lastSysopSnap || {}); }, Math.max(50, Math.min(...dimLeft) + 20));
  const every = missionAgents(state.terminals);
  // where the sidebar lists the agents, Now keeps only the ones that ask for something, and counts the ones at work
  const side = sidebarShown();
  const agents = side ? every.filter((x) => ACTS_ON.has(x.axis)) : every;
  const working = side ? every.filter((x) => x.axis === 'working').length : 0;
  const whys = ended.map((a) => endedWhy(a, events));
  const key = JSON.stringify([panel && panel.name, autos, ended, whys, [...open], [...allRuns], [...instructions], menuFor, working,
    agents.map((x) => [x.t.address, tabDisplayName(x.t), x.axis, x.since, x.axis === 'working' ? (x.t.status && x.t.status.msg) || '' : '']), locale()]);
  if (key === lastKey) return;
  lastKey = key;
  // the control you are on is found again in what is drawn in its place, and the list stays where you scrolled it
  const was = box.contains(document.activeElement) ? document.activeElement : null;
  const wasRow = was && was.closest('.sysop-now-row');
  const wasAt = was ? [wasRow && (wasRow.dataset.auto || wasRow.dataset.tab), was.className] : null;
  const top = box.scrollTop;
  // everything but the panel toast goes; what is drawn goes before it
  for (const n of Array.from(box.childNodes)) if (!toast || n !== toast.el) n.remove();
  const put = (el) => box.insertBefore(el, toast && toast.el.parentNode === box ? toast.el : null);
  if (panel && panel.eventsEmpty) {
    const off = document.createElement('div');
    off.className = 'sysop-now-empty';
    off.textContent = t(panel.eventsEmpty);
    put(off);
    return;
  }
  if (!autos.length && !agents.length && !working) {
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
  const brain = brainBanner(autos);
  if (brain) put(brain);
  if (agents.length || working) {
    const sec = document.createElement('section');
    sec.className = 'sysop-now-group';
    sec.appendChild(section(t('sysop.now_agents'), agents.length));
    for (const x of agents) sec.appendChild(renderAgentRow(x));
    if (working) {
      const n = document.createElement('div');
      n.className = 'sysop-now-row sysop-now-working';
      n.textContent = t('sysop.now_working_count', { n: working });
      sec.appendChild(n);
    }
    put(sec);
  }
  if (autos.length) {
    const sec = document.createElement('section');
    sec.className = 'sysop-now-group';
    sec.appendChild(section(t('sysop.now_automations'), autos.filter((a) => a.state !== 'ended').length));
    for (const a of autos) sec.appendChild(renderAutomationRow(a, events));
    put(sec);
  }
  if (ended.length) {
    const sec = document.createElement('section');
    sec.className = 'sysop-now-group sysop-now-ended';
    sec.appendChild(section(t('sysop.now_ended'), ended.length));
    for (const a of ended) sec.appendChild(renderAutomationRow(a, events));
    put(sec);
  }
  box.scrollTop = top;
  placeToast();
  if (wasAt) {
    const rows = Array.from(box.querySelectorAll('.sysop-now-row'));
    const row = rows.find((r) => (r.dataset.auto || r.dataset.tab) === wasAt[0]);
    // the same control, or the one that took its place (Pause becomes Resume)
    const same = row ? Array.from(row.querySelectorAll('button')).filter((b) => b.className === wasAt[1]) : [];
    const el = same.find((b) => b.textContent === was.textContent) || (same.length === 1 ? same[0] : null);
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
