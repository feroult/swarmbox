// Settings > System > Box (docs/warden-design.md): the image the box runs and where it came from, what is pending, and restart, reset
// (Apply changes), rebuild from a checkout in the box and back to the release, through the host's warden (`swarmbox-box`, as a job of
// the gateway: routes-box.mjs). One primary button fits the moment; the others are behind ⋯. An action that takes the box down ends the
// Web Studio too: the page shows "Switching…", asks /api/box with a backoff, and reloads when a new gateway answers (its `instance`
// changed). Without the warden, the card says what to run on the host.

import { state } from './state.js';
import { t, errorText } from './i18n.js';
import { startJob } from './jobs.js';
import { copyTextWithFeedback, el, makeBusyBtn, makeGroup, makeSkeleton, renderSettingsBody } from './settings.js';

const ARM_MS = 4000;
const BACK_MAX_MS = 8000;
const COME_BACK_MS = 20 * 60000;   // a rebuild hands 2 GB to the host before the switch: wait long
const SAME_GATEWAY_MS = 120000;     // the job ended but the same Web Studio still answers this long: the switch did not happen
const shown = () => state.settingsOpen && state.settingsSection === 'system';
const rerender = () => { if (shown()) renderSettingsBody(); };
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
let armed = null;   // { key, timer }: the first press arms an action that ends the sessions, the second runs it
const PROGRESS_ID = 'box-progress';
const boxLine = (job) => ((job && job.progress) || '').replace(/^swarmbox-box: /, '');
// a new progress line changes only its own text (and the bar): the form around it, and the field being typed in, stay as they are
function showProgress() {
  const node = shown() ? document.getElementById(PROGRESS_ID) : null;
  if (node) node.textContent = state.boxProgress || t('settings.working');
  else rerender();
}

export async function loadBox(fresh = false) {
  try {
    const r = await fetch(`/api/box${fresh ? '?fresh=1' : ''}`, { cache: 'no-store' });
    const data = await r.json();
    if (!r.ok) throw new Error(errorText(data, t('errors.box_status_failed')));
    state.box = data;
    state.boxError = '';
    if (data.job && !state.boxBusy) followBoxJob(data.job);
  } catch (err) {
    state.boxError = err.message || String(err);
  }
  rerender();
}

function overlay(text) {
  let node = document.getElementById('box-switching');
  if (!text) { if (node) node.remove(); return; }
  if (!node) {
    node = el('div', { id: 'box-switching', class: 'box-switching', role: 'status', 'aria-live': 'polite' }, [
      el('div', { class: 'box-switching-card' }, [el('span', { class: 'box-switching-spin', 'aria-hidden': 'true' }), el('span', { class: 'box-switching-text' })]),
    ]);
    document.body.appendChild(node);
  }
  node.querySelector('.box-switching-text').textContent = text;
}

// waitForBox(instance): the box is going down; reload when a gateway other than `instance` answers
async function waitForBox(instance) {
  overlay(t('settings.box_switching'));
  const start = Date.now();
  let wait = 1000;
  while (Date.now() - start < COME_BACK_MS) {
    await sleep(wait);
    try {
      const r = await fetch('/api/box', { cache: 'no-store' });
      const data = await r.json().catch(() => ({}));
      if (data.instance && data.instance !== instance) { window.location.reload(); return; }
      if (data.instance === instance && Date.now() - start > SAME_GATEWAY_MS) break;
      wait = 1000;
    } catch (_) {
      overlay(t('settings.box_reconnecting'));
      wait = Math.min(wait * 2, BACK_MAX_MS);
    }
  }
  overlay(null);
  state.boxMessage = { tone: 'warn', text: t('settings.box_not_back') };
  state.boxBusy = null;
  loadBox(true);
}

// followBoxJob(job): follow the job of swarmbox-box; a read that fails means the box (and this Web Studio) went down for the switch
export async function followBoxJob(job) {
  const instance = (state.box && state.box.instance) || '';
  state.boxBusy = { verb: job.action };
  state.boxProgress = boxLine(job);
  state.boxMessage = null;
  rerender();
  let last = job;
  let misses = 0;
  while (last.state === 'running') {
    await sleep(1200);
    try {
      const r = await fetch(`/api/jobs/${encodeURIComponent(job.id)}`, { cache: 'no-store' });
      if (r.status === 404) { waitForBox(instance); return; }   // another Web Studio: the box restarted under us
      const data = await r.json();
      misses = 0;
      const phaseChanged = data.state !== last.state || data.phase !== last.phase;
      const line = boxLine(data);
      last = data;
      if (phaseChanged) { state.boxProgress = line; rerender(); } else if (line !== state.boxProgress) { state.boxProgress = line; showProgress(); }
    } catch (_) {
      misses += 1;
      if (misses >= 2) { waitForBox(instance); return; }
    }
  }
  if (last.state === 'ok') { waitForBox(instance); return; }
  state.boxBusy = null;
  state.boxProgress = '';
  state.boxMessage = { tone: 'warn', text: errorText(last, t('settings.box_failed')) };
  loadBox(true);
}

async function boxAction(verb, body = {}) {
  if (state.boxBusy) return;
  if (armed) { clearTimeout(armed.timer); armed = null; }
  state.boxBusy = { verb };
  state.boxMessage = null;
  rerender();
  const r = await startJob(`/api/box/${verb}`, body);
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
  return t(`settings.box_${verb}`);
}

function wardenOn(data) {
  const st = data.status || {};
  return Boolean(data.socket) && data.reachable !== false && (!st.warden || st.warden === 'on');
}

function hostHelp(data) {
  const st = data.status || {};
  const cmd = 'swarmbox restart';
  const copy = el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.box_copy'), onClick: (e) => copyTextWithFeedback(cmd, e.currentTarget, t('settings.box_copy')) });
  return el('div', { class: 's-row s-row-col' }, [
    el('div', { class: 's-row-title', text: t('settings.box_from_host') }),
    el('div', { class: 's-row-desc', text: st.warden === 'unsupported'
      ? t('settings.box_unsupported', { reason: st.reason || '' })
      : t('settings.box_enable_hint') }),
    el('div', { class: 'addon-actions' }, [el('pre', { class: 'code-box', text: cmd }), copy]),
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
    el('div', { class: 's-row-desc', text: t('settings.box_from_desc') }),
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

export function renderBoxGroup() {
  const data = state.box;
  if (!data) {
    const content = state.boxError
      ? el('div', { class: 's-note', 'data-tone': 'error' }, [
        el('span', { class: 'status-dot', 'data-state': 'error' }),
        el('span', { text: t('settings.box_error', { error: state.boxError }) }),
        el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.retry'), onClick: () => loadBox(true) }),
      ])
      : makeSkeleton(t('settings.box_loading'), [2]);
    return makeGroup(t('settings.box_title'), null, content);
  }
  const st = data.status || {};
  const img = st.image || {};
  const origin = data.origin;
  const checkout = data.checkout || {};
  const pending = Boolean((st.pending || {}).reset);
  const dev = st.dev !== false;   // the rebuild is a dev option of the warden (`swarmbox warden on --dev`); an older host says nothing
  const canRebuild = dev && Boolean(origin && checkout.exists);
  const on = wardenOn(data);
  const busy = state.boxBusy;

  const rows = [];
  rows.push(el('div', { class: 's-row' }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title', text: img.current || (state.boxConfig && state.boxConfig.version ? `SwarmBox v${state.boxConfig.version}` : t('settings.unknown')) }),
      el('div', { class: 's-row-desc', text: origin
        ? t('settings.box_origin_build', { path: origin.path, commit: (origin.commit || '?').slice(0, 12) })
        : (img.origin === 'release' ? t('settings.box_origin_release') : '') }),
    ]),
    el('span', { class: `s-badge ${on ? 'ok' : 'muted'}`, text: on ? t('settings.box_warden_on') : t('settings.box_warden_off') }),
  ]));
  const notes = [];
  if (pending) notes.push(t('settings.box_pending_reset'));
  if (checkout.exists && checkout.differs) notes.push(t('settings.box_checkout_ahead', { commit: String(checkout.head || '').slice(0, 7) }));
  if (origin && !checkout.exists) notes.push(t('settings.box_checkout_gone', { path: origin.path }));
  if (img.host_script === 'differs') notes.push(t('settings.box_host_script'));
  if (!dev && on && origin) notes.push(t('settings.box_dev_off'));
  const job = st.job;
  if (job && (job.phase === 'failed' || job.phase === 'rolled-back')) {
    notes.push(t(job.phase === 'rolled-back' ? 'settings.box_rolled_back' : 'settings.box_last_failed', { verb: job.verb || '', message: job.message || '' }));
  }
  for (const n of notes) rows.push(el('div', { class: 's-row' }, [el('div', { class: 's-row-desc', text: n })]));

  if (!on) {
    rows.push(hostHelp(data));
  } else if (busy) {
    rows.push(el('div', { class: 's-row is-working' }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [
          el('span', { class: 's-spin', 'aria-hidden': 'true' }),
          el('span', { text: t(`settings.box_busy_${busy.verb}`) }),
        ]),
        el('div', { id: PROGRESS_ID, class: 's-row-desc job-progress', text: state.boxProgress || t('settings.working') }),
      ]),
      makeBusyBtn(t('settings.working')),
    ]));
  } else {
    const primary = pending ? 'reset' : (canRebuild && checkout.differs ? 'rebuild' : 'restart');
    const others = ['restart', 'reset', ...(canRebuild ? ['rebuild'] : []), ...(img.origin === 'box-build' || origin ? ['release'] : [])].filter((v) => v !== primary);
    const run = (verb) => armOrRun(verb);
    const isPrimaryArmed = isArmed(primary);
    const actionsRow = [
      el('button', {
        id: 'box-primary', type: 'button',
        class: isPrimaryArmed ? 'sbtn-primary sbtn-danger' : 'sbtn-primary',
        text: label(primary, data),
        onClick: () => run(primary),
      }),
      el('button', {
        id: 'box-more', type: 'button', class: state.boxMenuOpen ? 'sbtn-ghost s-on' : 'sbtn-ghost', text: '⋯', 'aria-label': t('settings.box_more'), 'aria-expanded': state.boxMenuOpen ? 'true' : 'false',
        onClick: () => { state.boxMenuOpen = !state.boxMenuOpen; rerender(); },
      }),
    ];
    rows.push(el('div', { class: 's-row' }, [
      el('div', { class: 's-row-desc', text: t('settings.box_sessions_note') }),
      el('div', { class: 'addon-actions' }, actionsRow),
    ]));
    if (state.boxMenuOpen) {
      rows.push(el('div', { class: 's-row' }, [el('div', { class: 'addon-actions' }, [
        ...others.map((v) => el('button', {
          id: `box-${v}`, type: 'button',
          class: isArmed(v) ? 'sbtn-ghost sbtn-danger' : 'sbtn-ghost',
          text: label(v, data),
          onClick: () => run(v),
        })),
        ...(dev ? [el('button', {
          id: 'box-from-open', type: 'button',
          class: state.boxFromOpen ? 'sbtn-ghost s-on' : 'sbtn-ghost',
          text: t('settings.box_from_open'),
          onClick: () => { state.boxFromOpen = !state.boxFromOpen; rerender(); },
        })] : []),
      ])]));
      if (dev && state.boxFromOpen) rows.push(renderFrom());
    }
  }
  // how the last action ended is read out (polite) as it shows
  if (state.boxMessage) rows.push(el('div', { class: 's-row' }, [el('div', { class: 's-row-desc', role: 'status', 'aria-live': 'polite', 'data-tone': state.boxMessage.tone, text: state.boxMessage.text })]));
  return makeGroup(t('settings.box_title'), null, el('div', { class: 's-card' }, rows));
}
