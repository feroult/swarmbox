// Settings > System, its first two groups (box/docs/warden-design.md): the version the box runs and where it came from, whether a newer release is out
// (and what it brings), what is pending, and update, restart, recreate (reset), rebuild from a checkout in the box and back to the
// release, through the host's warden (the core's group `box`): the version in one card, the restart in the other. One primary button fits the moment;
// the others are in the ⋯ menu, each with a line that says what it does. An action that takes the box down ends the Web Studio too:
// the connection card says it restarts, the page asks for the box with a backoff, and reloads when it is another run of it (`run`). Without
// the warden, the card says what to run on the host.

import { actGroup, readGroup } from './box-api.js';
import { state, dom, registerActions } from './state.js';
import { setBoxRestarting } from './connection.js';
import { t, errorText, relativeTime } from './i18n.js';
import { kindOf, lineOf, problemOf, readJob, runningJobs, startJob } from './jobs.js';
import {
  copyTextWithFeedback, el, flashSettingsFeedback, makeGroup, makeSettingRow, makeSkeleton, makeSwitch, renderSettingsBody,
} from './settings.js';
import { makeOutcome, makeUnread, withCode } from './settings-parts.js';
import { applyBoxUpdate, updateShown } from './box-update.js';
import { scrollWithin } from './ui-chrome.js';

const ARM_MS = 4000;
const BACK_MAX_MS = 8000;
const COME_BACK_MS = 20 * 60000;   // a rebuild hands 2 GB to the host before the switch: wait long
const SAME_RUN_MS = 120000;        // the job ended but the box did not restart for this long: the switch did not happen
const shown = () => state.settingsOpen && state.settingsSection === 'system';
const rerender = () => { if (shown()) renderSettingsBody(); };
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
let armed = null;   // { key, timer }: the first press arms an action that ends the sessions, the second runs it
const PROGRESS_ID = 'box-progress';
// Which of the two cards the last action belongs to: the version's (a check, an update) or the restart's. What it does and how it ended show there.
let ofVersion = true;
// what a person reads of a progress line: the warden's words without its phase ("load: downloading…" says "downloading…")
const progressText = () => (state.boxProgress || '').replace(/^(?:accepted|load|switch|done)(?: \d+%)?: /, '') || t('settings.working');
// a new progress line changes only its own text (and the bar): the form around it, and the field being typed in, stay as they are
function showProgress() {
  const node = shown() ? document.getElementById(PROGRESS_ID) : null;
  if (node && !(state.boxBusy && state.boxBusy.verb === 'update')) node.textContent = progressText();
  else rerender();   // the update's steps follow the line too
}

// Asked at once or not at all in the loops that wait for the box to come back
const readBox = (fresh, options = { direct: true }) => readGroup('box', { query: { fresh: fresh ? '1' : '' }, ...options });

export async function loadBox(fresh = false) {
  try {
    const data = await readBox(fresh, { fallback: t('errors.box_status_failed') });
    const job = state.boxBusy ? null : (await runningJobs()).find((j) => kindOf(j)[0] === 'box');
    state.box = data;
    state.boxError = '';
    applyBoxUpdate({ ...(data.update || {}), settings: data.updates });
    if (job && !state.boxBusy) followBoxJob(job);
    else if (!state.boxBusy && wardenRunning(data)) followWarden(data.status.job);
  } catch (err) {
    state.boxError = err.message || String(err);
  }
  rerender();
}

// A job of the warden still running with no job of this Web Studio to follow: the page came back on the new box while the warden
// checks it (or another page started the job). The card shows its steps until status.json says how it ended.
const WARDEN_RUNNING = ['accepted', 'load', 'switch'];
const wardenRunning = (data) => Boolean(data.status && data.status.job && WARDEN_RUNNING.includes(data.status.job.phase));

async function followWarden(job) {
  state.boxBusy = { verb: job.verb || 'restart', warden: true };
  ofVersion = job.verb === 'update';
  state.boxMessage = null;
  const start = Date.now();
  let cur = job;
  while (cur && WARDEN_RUNNING.includes(cur.phase) && Date.now() - start < COME_BACK_MS) {
    state.boxProgress = `${cur.phase}: ${cur.message || ''}`;
    if (shown() && state.boxBusy && state.boxBusy.warden) rerender();
    await sleep(1500);
    try {
      const data = await readBox(true);
      state.box = data;
      cur = (data.status || {}).job;
    } catch (_) { /* the box may be going down again (a rollback): keep asking */ }
  }
  state.boxBusy = null;
  state.boxProgress = '';
  loadBox(true);
}

// The card's sentence for a running job; a verb with no sentence of its own (a new one of the warden) says it generically
// rather than showing the key.
const BUSY_VERBS = ['restart', 'reset', 'release', 'rebuild', 'load', 'prune'];
const busyText = (verb) => t(BUSY_VERBS.includes(verb) ? `settings.box_busy_${verb}` : 'settings.box_busy_other');

// waitForBox(run): the box is going down; reload when another run of it answers
// The box is back with a new Web Studio: the page loads again, on Settings › System when it was open, so the card tells what became
// of the switch (updated, rolled back) without a search for it
function comeBack() {
  const loc = window.location;
  if (!state.settingsOpen) { loc.reload(); return; }
  const qs = new URLSearchParams(loc.search);
  qs.set('settings', 'system');
  loc.replace(`${loc.pathname}?${qs.toString()}${loc.hash}`);
}

async function waitForBox(run) {
  setBoxRestarting(true);
  const start = Date.now();
  let wait = 1000;
  while (Date.now() - start < COME_BACK_MS) {
    await sleep(wait);
    try {
      const data = await readBox(false);
      if (data.run !== run) { comeBack(); return; }
      if (Date.now() - start > SAME_RUN_MS) break;
      wait = 1000;
    } catch (_) {
      wait = Math.min(wait * 2, BACK_MAX_MS);
    }
  }
  setBoxRestarting(false);
  state.boxMessage = { tone: 'warn', text: t('settings.box_not_back') };
  state.boxBusy = null;
  loadBox(true);
}

// followBoxJob(job): follow the job of the box; a read that fails means that the box went down for the switch
export async function followBoxJob(job) {
  const run = (state.box && state.box.run) || '';
  const action = kindOf(job)[1];
  ofVersion = action === 'update';
  state.boxBusy = { verb: action };
  state.boxProgress = lineOf(job);
  state.boxMessage = null;
  rerender();
  let last = job;
  let misses = 0;
  while (last.state === 'running') {
    await sleep(1200);
    try {
      last = await readJob(job.id, { direct: true });
      misses = 0;
      const line = lineOf(last);
      if (last.state !== 'running') { state.boxProgress = line; rerender(); } else if (line !== state.boxProgress) { state.boxProgress = line; showProgress(); }
    } catch (_) {
      misses += 1;
      if (misses >= 2) { waitForBox(run); return; }
    }
  }
  // the warden ended and the box still runs: nothing was switched (already on that image), so nothing comes back
  if (last.state === 'done' && last.result && last.result.unchanged) {
    state.boxBusy = null;
    state.boxProgress = '';
    const said = String(last.message || '').split('\n').reverse().find((l) => /^swarmbox-box: unchanged: /.test(l)) || '';
    state.boxMessage = { tone: 'ok', text: unchangedText(action, said.replace(/^swarmbox-box: unchanged: /, '')) };
    loadBox(true);
    return;
  }
  if (last.state === 'done') { waitForBox(run); return; }
  state.boxBusy = null;
  state.boxProgress = '';
  // a job the warden ran and lost is told by the card's own note (from status.json, which outlives this page): no second copy here
  const problem = problemOf(last);
  const told = /^(?:swarmbox-box: )?(?:failed|rolled-back):/m.test(problem.message);
  state.boxMessage = told ? null : { tone: 'warn', text: refusalText(problem) || errorText(problem, t('settings.box_failed')) };
  loadBox(true);
}

// the warden's two refusals that only ask to wait, in the page's language (any other failure keeps the warden's own words)
function refusalText(job) {
  const msg = String((job && job.message) || '');
  const rate = /refused \(rate-limited\)[^\n]*?(\d+) s\b/.exec(msg);
  if (rate) return t('settings.box_refused_rate', { seconds: rate[1] });
  if (/refused \(busy\)/.test(msg)) return t('settings.box_refused_busy');
  return '';
}

function unchangedText(verb, said) {
  if (verb === 'update') return t('settings.box_update_unchanged', { version: (state.box && state.box.version) || '' });
  return said || t('settings.box_unchanged');
}

async function boxAction(verb, body = {}) {
  if (state.boxBusy) return;
  if (armed) { clearTimeout(armed.timer); armed = null; }
  ofVersion = verb === 'update';
  state.boxBusy = { verb };
  state.boxMenuOpen = false;
  state.boxMessage = null;
  rerender();
  const r = await startJob('box', verb, '', body).catch((err) => ({ error: { message: err.message } }));
  if (r.job) { followBoxJob(r.job); return; }
  state.boxBusy = null;
  state.boxMessage = { tone: 'warn', text: errorText(r.error, t('settings.box_failed')) };
  rerender();
}

// the first press arms, the second runs (each of these ends the running sessions; the pinned tabs come back). `key` tells apart two
// ways to the same verb (the menu's Rebuild and Build from a checkout); the redraw gives the focus back to the button pressed
function armOrRun(verb, body, key = verb) {
  if (armed && armed.key === key) { boxAction(verb, body); return; }
  if (armed) clearTimeout(armed.timer);
  armed = { key, timer: setTimeout(() => { armed = null; rerender(); }, ARM_MS) };
  rerender();
}
const isArmed = (key) => Boolean(armed && armed.key === key);

function label(verb, data) {
  if (isArmed(verb)) return t('settings.box_confirm');
  if (verb === 'rebuild') {
    const c = data.checkout || {};
    return c.head ? t('settings.box_rebuild_from', { commit: c.head.slice(0, 7) }) : t('settings.box_rebuild');
  }
  if (verb === 'update') return t('settings.box_update_to', { version: ((data.update || {}).latest) || '' });
  return t(`settings.box_${verb}`);
}

function wardenOn(data) {
  const st = data.status || {};
  return Boolean(data.socket) && data.reachable !== false && (!st.warden || st.warden === 'on');
}

// A command of the host, with its copy
function hostCommand(cmd) {
  return el('div', { class: 'box-cmd' }, [
    el('pre', { class: 'code-box', text: cmd }),
    el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.box_copy'), onClick: (e) => copyTextWithFeedback(cmd, e.currentTarget, t('settings.box_copy')) }),
  ]);
}

function hostHelp(data) {
  const st = data.status || {};
  return el('div', { class: 's-row s-row-col' }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title', text: t('settings.box_from_host') }),
      el('div', { class: 's-row-desc' }, withCode(st.warden === 'unsupported' ? t('settings.box_unsupported', { reason: st.reason || '' }) : t('settings.box_enable_hint'))),
    ]),
    hostCommand('swarmbox restart'),
  ]);
}

// Build from a checkout ends the sessions too: Enter or Build arms it, a second press runs it (empty: swarmbox-box's default)
const runFrom = () => armOrRun('rebuild', { from: (state.boxFromPath || '').trim() }, 'from');

function renderFrom() {
  const input = el('input', {
    id: 'box-from', class: 's-input wide', type: 'text', value: state.boxFromPath || '', placeholder: '~/swarmbox',
    'aria-label': t('settings.box_from_label'),
    onInput: (e) => { state.boxFromPath = e.target.value; },
    onKeyDown: (e) => { if (e.key === 'Enter') { e.preventDefault(); runFrom(); } },
  });
  const armedFrom = isArmed('from');
  return el('div', { class: 's-row s-row-col' }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title', text: t('settings.box_from_title') }),
      el('div', { class: 's-row-desc' }, withCode(t('settings.box_from_desc'))),
    ]),
    el('div', { class: 's-search-bar' }, [
      input,
      el('button', {
        id: 'box-build', type: 'button', class: armedFrom ? 'sbtn-primary sbtn-danger' : 'sbtn-primary',
        text: armedFrom ? t('settings.box_confirm') : t('settings.box_build'),
        onClick: runFrom,
      }),
    ]),
  ]);
}

// ------------------------------------------------------------------------------------------------ the version and the update

// A changelog line starts with a capital: the changelog's own "Added: the …" loses its kind word to the label beside it
const noteText = (text) => withCode(String(text || '').replace(/^[a-z]/, (c) => c.toUpperCase()));

// The image reference, short: the digest's first 12 characters, else the tag
function shortRef(ref) {
  const m = String(ref || '').match(/@sha256:([0-9a-f]{12})/);
  if (m) return `sha256:${m[1]}`;
  const tag = String(ref || '').split('/').pop();
  return tag.length > 32 ? `${tag.slice(0, 31)}…` : tag;
}

async function checkNow() {
  if (state.boxChecking) return;
  state.boxChecking = true;
  ofVersion = true;
  rerender();
  try {
    const { result: data } = await actGroup('box', 'check', '', {}, { fallback: t('settings.box_failed') });
    applyBoxUpdate(data);
    if (state.box) state.box = { ...state.box, update: data, updates: data.settings };
    if (data.error) {
      flashSettingsFeedback(t('settings.box_check_failed', { error: data.error }), 'warn');
    } else if (data.newer && data.latest) {
      flashSettingsFeedback(t('settings.box_update_short', { version: data.latest }));
    } else {
      flashSettingsFeedback(data.current && data.latest && data.current !== data.latest
        ? t('settings.box_newest', { version: data.latest })
        : t('settings.box_up_to_date'));
    }
  } catch (err) {
    const msg = t('settings.box_check_failed', { error: err.message || String(err) });
    state.boxMessage = { tone: 'warn', text: msg };
    flashSettingsFeedback(msg, 'warn');
  }
  state.boxChecking = false;
  rerender();
}

async function setUpdatePrefs(change, notify = false) {
  ofVersion = true;
  try {
    const { result: data } = await actGroup('box', 'updates', '', change, { fallback: t('settings.save_failed') });
    applyBoxUpdate(data);
    if (state.box) state.box = { ...state.box, update: data, updates: data.settings };
    if (notify) flashSettingsFeedback(t('settings.saved'));
  } catch (err) {
    const msg = t('settings.save_failed_why', { why: err.message || String(err) });
    state.boxMessage = { tone: 'warn', text: msg };
    if (notify) flashSettingsFeedback(msg, 'warn');
  }
  rerender();
}

// The line under the version: up to date, a newer release, skipped, not checked, failed, or checking by itself is off
function statusLine(data, up, prefs) {
  const parts = [];
  const ago = up.checked ? relativeTime(Date.parse(up.checked) / 1000) : '';
  let tone = 'muted';
  let words;
  if (state.boxChecking) {
    words = [el('span', { class: 's-spin', 'aria-hidden': 'true' }), t('settings.box_checking')];
  } else if (up.newer && prefs.skip === up.latest) {
    words = [t('settings.box_update_skipped', { version: up.latest }), ' · ',
      el('button', { id: 'box-unskip', type: 'button', class: 'box-link', text: t('settings.box_unskip'), onClick: () => setUpdatePrefs({ skip: null }) })];
  } else if (up.newer && failedHere(up)) {
    tone = 'warn';
    words = [t('settings.box_update_failed_short', { version: up.latest })];
  } else if (up.newer) {
    tone = 'info';
    words = [t('settings.box_update_short', { version: up.latest })];
  } else if (up.error && !up.latest) {
    tone = 'warn';
    words = [t('settings.box_check_failed', { error: up.error })];
  } else if (up.latest) {
    tone = up.error ? 'warn' : 'ok';
    words = [up.current === up.latest ? t('settings.box_up_to_date') : t('settings.box_newest', { version: up.latest })];
  } else {
    words = [t(prefs.auto === false ? 'settings.box_check_off' : 'settings.box_never_checked')];
  }
  if (ago && !state.boxChecking) words.push(` · ${t('settings.box_checked_ago', { ago })}`);
  parts.push(el('span', { class: 'box-status', 'data-tone': tone, title: up.error || null }, [
    el('span', { class: 'status-dot', 'data-state': { ok: 'done', info: 'update', warn: 'stopped', muted: 'idle' }[tone], 'aria-hidden': 'true' }),
    el('span', null, words),
  ]));
  const ref = ((data.status || {}).image || {}).current;
  if (ref) {
    parts.push(el('button', {
      id: 'box-ref', type: 'button', class: 'box-ref', text: shortRef(ref), title: `${ref} · ${t('settings.box_ref_copy')}`,
      'aria-label': t('settings.box_ref_copy_aria', { ref }),
      onClick: (e) => copyTextWithFeedback(ref, e.currentTarget, shortRef(ref)),
    }));
  }
  return el('div', { class: 'box-meta' }, parts);
}

function renderHead(data, up, prefs, origin) {
  const st = data.status || {};
  const img = st.image || {};
  const version = data.version || (state.boxConfig && state.boxConfig.version) || '';
  const built = Boolean(origin) || img.origin === 'box-build';
  const title = version ? t('settings.box_version', { version }) : (img.current || t('settings.unknown'));
  return el('div', { class: 's-row box-head' }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title' }, [
        el('span', { class: 'box-version', text: title }),
        el('span', { class: 's-badge muted', text: t(built ? 'settings.box_kind_build' : 'settings.box_kind_release') }),
      ]),
      statusLine(data, up, prefs),
      origin ? el('div', { class: 's-row-desc', text: t('settings.box_origin_build', { path: origin.path, commit: (origin.commit || '?').slice(0, 12) }) }) : null,
    ]),
    el('button', {
      id: 'box-check', type: 'button', class: 'sbtn-ghost', disabled: state.boxChecking || Boolean(state.boxBusy),
      text: state.boxChecking ? t('settings.box_checking') : t('settings.box_check_now'),
      onClick: checkNow,
    }),
  ]);
}

// What changed between the version the box runs and the newest release: the first items of the newest versions (Added first), and
// how many more there are
const KIND_ORDER = { added: 0, changed: 1, security: 2, fixed: 3, removed: 4, other: 5 };
const MAX_SHOWN = 5;
function renderNotes(up) {
  const notes = Array.isArray(up.notes) ? up.notes : [];
  const items = notes.flatMap((n) => (Array.isArray(n.items) ? n.items : [])).map((it, i) => ({ ...it, i }));
  if (!items.length) return null;
  const open = Boolean(state.boxNotesOpen);
  const shown = open ? items : [...items].sort((a, b) => (KIND_ORDER[a.kind] ?? 5) - (KIND_ORDER[b.kind] ?? 5) || a.i - b.i).slice(0, MAX_SHOWN);
  const rest = items.length - shown.length;
  // i18n-keys: added changed security fixed removed other
  const kindWord = (k) => t(`settings.box_kind_${KIND_ORDER[k] !== undefined ? k : 'other'}`);
  return el('div', { class: 'box-notes' }, [
    el('ul', { class: 'box-notes-list' }, shown.map((it) => el('li', { 'data-kind': it.kind }, [
      el('span', { class: 'box-note-kind', text: kindWord(it.kind) }),
      el('span', { class: 'box-note-text' }, noteText(it.text)),
    ]))),
    rest > 0 || open ? el('button', {
      id: 'box-notes-more', type: 'button', class: 'box-link', 'aria-expanded': open ? 'true' : 'false',
      text: open ? t('settings.box_notes_less') : t('settings.box_notes_more', { n: rest }),
      onClick: () => { state.boxNotesOpen = !open; rerender(); },
    }) : null,
  ]);
}

// The newest release is the one the last update went for, and the box did not come up on it (the warden went back by itself)
const failedHere = (up) => Boolean(up && up.latest && up.failed === up.latest);

function renderUpdate(data, up, on) {
  const failed = failedHere(up);
  const notes = Array.isArray(up.notes) ? up.notes : [];
  const newest = notes.find((n) => n.version === up.latest);
  const behind = notes.length;
  const meta = [
    newest && newest.date ? t('settings.box_update_date', { date: newest.date }) : null,
    behind > 1 ? t('settings.box_update_behind', { n: behind }) : null,
  ].filter(Boolean).join(' · ');
  const skip = el('button', {
    id: 'box-skip', type: 'button', class: failed ? 'sbtn-primary' : 'box-link muted', text: t('settings.box_update_skip'),
    onClick: () => setUpdatePrefs({ skip: up.latest }),
  });
  // after a failure here, Skip is the way out and trying again the second choice; else Update is the action and Skip a link
  const update = on ? el('button', {
    id: 'box-update', type: 'button',
    class: isArmed('update') ? `${failed ? 'sbtn-ghost' : 'sbtn-primary'} sbtn-danger` : (failed ? 'sbtn-ghost' : 'sbtn-primary'),
    text: isArmed('update') ? t('settings.box_confirm') : t(failed ? 'settings.box_update_retry' : 'settings.box_update_now'),
    onClick: () => armOrRun('update'),
  }) : null;
  const actions = failed ? [skip, update] : [update];
  if (up.notes_url) actions.push(el('a', { class: 'box-link', href: up.notes_url, target: '_blank', rel: 'noopener', text: t('settings.box_update_notes') }));
  if (!failed) actions.push(skip);
  return el('div', { class: `s-row s-row-col box-update${failed ? ' is-failed' : ''}`, role: 'region', 'aria-label': t('settings.box_update_title', { version: up.latest }) }, [
    el('div', { class: 's-row-title' }, [
      el('span', { class: 'box-update-ver', text: t('settings.box_update_title', { version: up.latest }) }),
      el('span', { class: `s-badge ${failed ? 'warn' : 'info'}`, text: t(failed ? 'settings.box_update_badge_failed' : 'settings.box_update_badge') }),
    ]),
    failed ? el('div', { id: 'box-update-failed', class: 's-row-desc box-update-failed', role: 'status', text: t('settings.box_update_failed_here', { version: up.latest, current: up.current || data.version || '' }) }) : null,
    meta ? el('div', { class: 's-row-desc', text: meta }) : null,
    renderNotes(up),
    on ? null : el('div', { class: 's-row-desc', text: t('settings.box_update_host') }),
    on ? null : hostCommand('swarmbox update --latest && swarmbox reset'),
    el('div', { class: 'box-update-actions' }, actions),
    on && !failed ? el('div', { class: 's-row-desc box-update-fine', text: t('settings.box_update_fine', { version: up.current || '' }) }) : null,
  ]);
}

// The update in progress: download (the box keeps running), switch, check; the step comes from the warden's progress line
const UPDATE_STEPS = ['download', 'switch', 'check'];
function updateStep(line) {
  if (/^switch: checking/.test(line)) return 2;
  if (/^switch/.test(line) || /^load: switching/.test(line)) return 1;
  return 0;
}
function renderSteps() {
  const at = updateStep(state.boxProgress || '');
  // i18n-keys: download switch check
  return el('ol', { class: 'box-steps', 'aria-label': t('settings.box_steps') }, UPDATE_STEPS.map((s, i) => el('li', {
    class: i < at ? 'done' : (i === at ? 'now' : ''), 'aria-current': i === at ? 'step' : null,
  }, [el('span', { class: 'box-step-bar', 'aria-hidden': 'true' }), el('span', { text: t(`settings.box_step_${s}`) })])));
}

// After an update the page comes back on the new version: once, it says so (until dismissed, for a day)
const SEEN_KEY = 'swarmbox.box.updated-seen';
function renderUpdated(data) {
  const job = (data.status || {}).job;
  if (!job || job.verb !== 'update' || job.phase !== 'done' || !job.finished) return null;
  const finished = Date.parse(job.finished);
  if (!(Date.now() - finished < 86400000)) return null;
  let seen = '';
  try { seen = localStorage.getItem(SEEN_KEY) || ''; } catch (_) {}
  if (seen === job.finished || /already runs/.test(job.message || '')) return null;
  const up = data.update || {};
  const prev = String(((data.status || {}).image || {}).previous || '');
  const was = (prev.match(/:(\d+\.\d+\.\d+[^@]*)$/) || [])[1] || '';
  const dismiss = () => { try { localStorage.setItem(SEEN_KEY, job.finished); } catch (_) {} rerender(); };
  return el('div', { class: 's-row box-updated', role: 'status' }, [
    el('span', { class: 'status-dot', 'data-state': 'done', 'aria-hidden': 'true' }),
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title', text: t('settings.box_updated', { version: data.version || '' }) }),
      was ? el('div', { class: 's-row-desc', text: t('settings.box_updated_was', { version: was }) }) : null,
    ]),
    up.releases_url && data.version ? el('a', { class: 'box-link', href: `${up.releases_url}/tag/v${data.version}`, target: '_blank', rel: 'noopener', text: t('settings.box_updated_notes') }) : null,
    el('button', { id: 'box-updated-ok', type: 'button', class: 'sbtn-ghost', text: t('settings.box_updated_ok'), onClick: dismiss }),
  ]);
}

// ------------------------------------------------------------------------------------------------ the ⋯ menu

let menuBound = false;
function closeMenu(focusMore = false) {
  if (!state.boxMenuOpen) return;
  state.boxMenuOpen = false;
  if (armed) { clearTimeout(armed.timer); armed = null; }
  rerender();
  if (focusMore) { const more = document.getElementById('box-more'); if (more) more.focus(); }
}
// a press outside the menu and its button closes it, and so does Esc, which the page's own handler of Settings hands here first
// (once per page: the listeners read the state)
function bindMenu() {
  if (menuBound || typeof document === 'undefined' || typeof document.addEventListener !== 'function') return;
  menuBound = true;
  registerActions({ settingsEscape: () => { if (!state.boxMenuOpen) return false; closeMenu(true); return true; } });
  document.addEventListener('pointerdown', (e) => {
    if (!state.boxMenuOpen || !e.target || typeof e.target.closest !== 'function') return;
    if (e.target.closest('#box-menu') || e.target.closest('#box-more')) return;
    closeMenu();
  }, true);
}

function menuKeys(e) {
  const items = [...e.currentTarget.querySelectorAll('[role="menuitem"], [role="menuitemcheckbox"]')];
  const i = items.indexOf(document.activeElement);
  const go = (n) => { e.preventDefault(); const it = items[(n + items.length) % items.length]; if (it) it.focus(); };
  if (e.key === 'ArrowDown') go(i + 1);
  else if (e.key === 'ArrowUp') go(i < 0 ? -1 : i - 1);
  else if (e.key === 'Home') go(0);
  else if (e.key === 'End') go(-1);
  else if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); closeMenu(true); }
  else if (e.key === 'Tab') closeMenu();
}

function menuItem(id, title, desc, onClick, { danger = false, disabled = false } = {}) {
  return el('button', {
    id, type: 'button', role: 'menuitem', class: `box-mi${danger ? ' is-armed' : ''}`, 'aria-disabled': disabled ? 'true' : null,
    onClick: disabled ? null : onClick,
  }, [el('span', { class: 'box-mi-t', text: title }), desc ? el('span', { class: 'box-mi-d', text: desc }) : null]);
}

function renderMenu(data, verbs, dev) {
  const pending = Boolean(((data.status || {}).pending || {}).reset);
  // i18n-keys: restart reset rebuild release update
  const desc = (v) => t(`settings.box_desc_${v === 'reset' && pending ? 'reset_pending' : v}`);
  const items = verbs.map((v) => menuItem(`box-${v}`, label(v, data), isArmed(v) ? t('settings.box_sessions_note') : desc(v), () => armOrRun(v), { danger: isArmed(v) }));
  if (dev) {
    items.push(menuItem('box-from-open', t('settings.box_from_open'), t('settings.box_desc_from'), () => {
      state.boxFromOpen = !state.boxFromOpen;
      state.boxMenuOpen = false;
      rerender();
      const input = document.getElementById('box-from');
      if (input && state.boxFromOpen) input.focus();
    }));
  }
  return el('div', { id: 'box-menu', class: 'box-menu', role: 'menu', 'aria-label': t('settings.box_more'), onKeyDown: menuKeys }, items);
}

// What the box says of itself that asks for something: amber, a line each
const makeNote = (text) => el('div', { class: 's-row s-outcome' }, [
  el('span', { class: 'status-dot', 'data-state': 'blocked', 'aria-hidden': 'true' }),
  el('div', { class: 's-row-desc', 'data-tone': 'warn' }, withCode(text)),
]);

function renderBusy(up) {
  const verb = state.boxBusy.verb;
  const updating = verb === 'update';
  return el('div', { class: 's-row s-row-col is-working' }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title' }, [
        el('span', { class: 's-spin', 'aria-hidden': 'true' }),
        el('span', { text: updating ? t('settings.box_busy_update', { version: up.latest || '' }) : busyText(verb) }),
      ]),
      updating ? renderSteps() : null,
      el('div', { id: PROGRESS_ID, class: 's-row-desc job-progress', text: progressText() }),
      updating ? el('div', { class: 's-row-desc', text: t('settings.box_busy_update_note') }) : null,
    ]),
  ]);
}

// The action that fits the moment, and the ⋯ menu with the others
function renderPower(data, { primary, others, desc, dev, quiet }) {
  const isPrimaryArmed = isArmed(primary);
  return el('div', { class: 's-row' }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title', text: t(`settings.box_${primary}`) }),
      el('div', { class: 's-row-desc', text: isPrimaryArmed ? t('settings.box_confirm_note') : desc }),
    ]),
    el('div', { class: 'addon-actions' }, [
      el('button', {
        id: 'box-primary', type: 'button',
        class: isPrimaryArmed ? 'sbtn-primary sbtn-danger' : quiet ? 'sbtn-ghost' : 'sbtn-primary',
        text: label(primary, data),
        onClick: () => armOrRun(primary),
      }),
      el('div', { class: 'box-menu-anchor' }, [
        el('button', {
          id: 'box-more', type: 'button', class: state.boxMenuOpen ? 'sbtn-ghost s-on' : 'sbtn-ghost', text: '⋯', 'aria-label': t('settings.box_more'),
          title: t('settings.box_more'), 'aria-haspopup': 'menu', 'aria-expanded': state.boxMenuOpen ? 'true' : 'false', 'aria-controls': 'box-menu',
          onClick: () => {
            state.boxMenuOpen = !state.boxMenuOpen;
            if (!state.boxMenuOpen && armed) { clearTimeout(armed.timer); armed = null; }
            rerender();
            const menu = state.boxMenuOpen && document.getElementById('box-menu');
            if (menu) {
              scrollWithin(dom.settingsBodyEl, menu);   // the card may sit at the foot of the scrolled Settings
              const it = menu.querySelector('[role="menuitem"]');
              if (it) it.focus({ preventScroll: true });
            }
          },
          onKeyDown: (e) => { if (e.key === 'ArrowDown' && !state.boxMenuOpen) { e.preventDefault(); e.currentTarget.click(); } },
        }),
        state.boxMenuOpen ? renderMenu(data, others, dev) : null,
      ]),
    ]),
  ]);
}

// Two groups: the version of the box and its updates; and restarting it, with what waits for that
export function renderBoxGroup() {
  const data = state.box;
  const versionGroup = (card) => makeGroup(t('settings.box_version_group'), null, card, { desc: t('settings.box_version_group_desc') });
  if (!data) {
    if (!state.boxError) return makeSkeleton(t('settings.box_loading'), [2, 1]);
    return versionGroup(makeUnread(t('settings.box_error'), state.boxError, () => loadBox(true)));
  }
  bindMenu();
  const st = data.status || {};
  const img = st.image || {};
  const origin = data.origin;
  const checkout = data.checkout || {};
  const pending = Boolean((st.pending || {}).reset);
  const dev = st.dev !== false;   // the rebuild is a dev option of the warden (`swarmbox warden on --dev`); an older host says nothing
  const canRebuild = dev && Boolean(origin && checkout.exists);
  const on = wardenOn(data);
  const busy = state.boxBusy;
  const up = data.update || {};
  const prefs = data.updates || {};
  const built = Boolean(origin) || img.origin === 'box-build';
  const offer = updateShown({ ...up, settings: prefs }) && !built;
  const primary = pending ? 'reset' : (canRebuild && checkout.differs ? 'rebuild' : 'restart');
  const acts = on && !busy;   // the restart's row is there, and says itself what waits for it

  const job = st.job;
  const version = [renderHead(data, up, prefs, origin), renderUpdated(data)];
  if (job && job.verb === 'update') {
    // a rollback from the release still on offer is told by the offer itself (failedHere): no second line
    if (job.phase === 'rolled-back' && !(offer && failedHere(up))) version.push(makeNote(t('settings.box_update_rolled_back', { version: data.version || '' })));
    else if (job.phase === 'failed') version.push(makeNote(t('settings.box_update_failed', { message: job.message || '' })));
  }
  if (busy && busy.verb === 'update') version.push(renderBusy(up));
  else if (offer && !busy) version.push(renderUpdate(data, up, on));
  const auto = prefs.auto !== false;
  const autoSw = makeSwitch(auto, t('settings.box_auto_check_title'), () => setUpdatePrefs({ auto: !auto }, true));
  autoSw.id = 'box-auto';
  version.push(makeSettingRow({ title: t('settings.box_auto_check_title'), desc: t('settings.box_auto_check_desc'), control: autoSw }));

  const power = [];
  if (pending && !acts) power.push(makeNote(t('settings.box_pending_reset')));
  if (checkout.exists && checkout.differs && !(acts && primary === 'rebuild')) power.push(makeNote(t('settings.box_checkout_ahead', { commit: String(checkout.head || '').slice(0, 7) })));
  if (origin && !checkout.exists) power.push(makeNote(t('settings.box_checkout_gone', { path: origin.path })));
  if (img.host_script === 'differs') power.push(makeNote(t('settings.box_host_script')));
  if (!dev && on && origin) power.push(makeNote(t('settings.box_dev_off')));
  if (job && job.verb !== 'update' && (job.phase === 'failed' || job.phase === 'rolled-back')) {
    power.push(makeNote(t(job.phase === 'rolled-back' ? 'settings.box_rolled_back' : 'settings.box_last_failed', { verb: job.verb || '', message: job.message || '' })));
  }
  if (busy && busy.verb !== 'update') power.push(renderBusy(up));
  if (!on) {
    power.push(hostHelp(data));
  } else if (!busy) {
    const others = ['restart', 'reset', ...(canRebuild ? ['rebuild'] : []), ...(built ? ['release'] : []),
      ...(up.newer && !offer && !built ? ['update'] : [])].filter((v) => v !== primary);
    const desc = primary === 'rebuild' ? t('settings.box_checkout_ahead', { commit: String(checkout.head || '').slice(0, 7) })
      : t(`settings.box_desc_${pending ? 'reset_pending' : primary}`);
    // with an update on offer, that is the main action of the page: this one steps back
    power.push(renderPower(data, { primary, others, desc, dev, quiet: offer }));
    if (dev && state.boxFromOpen) power.push(renderFrom());
  }
  if (state.boxMessage) (ofVersion ? version : power).push(makeOutcome(state.boxMessage));

  const frag = document.createDocumentFragment();
  frag.appendChild(versionGroup(el('div', { class: 's-card' }, version)));
  if (power.length) frag.appendChild(makeGroup(t(dev && on ? 'settings.box_power_group_dev' : 'settings.box_power_group'), null, el('div', { class: 's-card' }, power), { desc: t('settings.box_group_desc') }));
  return frag;
}
