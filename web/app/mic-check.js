// Settings › Voice › Microphone: a Test button that opens the microphone as Speak does (voice.js testMicrophone) for a few seconds, shows
// its level in a bar and then says whether sound came, with what the browser says of the permission. On an iPhone's Home Screen app it is
// also the plain way to get the system's prompt before the first Speak. The outcome stays across redraws of the page (module state).

import { t } from './i18n.js';
import { el } from './dom.js';
import { micPermission, testMicrophone } from './voice.js';

let running = false;
let outcome = null;   // { tone, text } of the last test

const PERM_ID = 'mic-check-perm';
const LEVEL_ID = 'mic-check-level';
const METER_ID = 'mic-check-meter';
const OUT_ID = 'mic-check-outcome';
const BTN_ID = 'mic-check-btn';
const byId = (id) => document.getElementById(id);

function showPermission() {
  micPermission().then((p) => {
    const node = byId(PERM_ID);
    if (!node) return;
    node.textContent = t('settings.mic_check_perm', { state: t(`settings.mic_perm_${p || 'unknown'}`) });
    node.className = `s-badge ${{ granted: 'ok', denied: 'warn' }[p] || 'muted'}`;
  });
}

function showMeter() {
  const node = byId(METER_ID);
  if (node) node.hidden = !running;
}

function showOutcome() {
  const node = byId(OUT_ID);
  if (!node) return;
  node.textContent = outcome ? outcome.text : '';
  if (outcome) node.dataset.tone = outcome.tone; else delete node.dataset.tone;
}

async function run() {
  if (running) return;
  running = true;
  outcome = null;
  const btn = byId(BTN_ID);
  if (btn) { btn.disabled = true; btn.textContent = t('settings.mic_check_running'); }
  showOutcome();
  showMeter();
  const res = await testMicrophone((level) => {
    const bar = byId(LEVEL_ID);
    if (bar) bar.style.width = `${Math.round(level * 100)}%`;
  });
  running = false;
  outcome = { tone: res.tone, text: res.text };
  const b = byId(BTN_ID);
  if (b) { b.disabled = false; b.textContent = t('settings.mic_check_button'); }
  showOutcome();
  showMeter();
  showPermission();
}

export function renderMicCheck() {
  const row = el('div', { class: 's-card' }, [
    el('div', { class: 's-row mic-check-row' }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [el('span', { text: t('settings.mic_check_title') }), el('span', { class: 's-badge muted', id: PERM_ID })]),
        el('div', { class: 's-row-desc', text: t('settings.mic_check_desc') }),
        el('div', { class: 'mic-check-meter', id: METER_ID, hidden: running ? null : '', 'aria-hidden': 'true' }, [el('span', { id: LEVEL_ID, class: 'mic-check-level' })]),
        el('div', { class: 's-row-desc', id: OUT_ID, role: 'status' }),
      ]),
      el('div', { class: 's-row-actions' }, [
        el('button', {
          type: 'button', id: BTN_ID, class: 'sbtn-ghost', disabled: running ? 'true' : null,
          text: t(running ? 'settings.mic_check_running' : 'settings.mic_check_button'),
          onClick: (e) => { e.stopPropagation(); run(); },
        }),
      ]),
    ]),
  ]);
  queueMicrotask(() => { showOutcome(); showPermission(); });
  return row;
}
