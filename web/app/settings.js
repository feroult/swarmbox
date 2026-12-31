// First-class Settings panel (Appearance + SwarmBox / Sysop / Voice / Addons & System configs),
// staged host config bar, live addon actions, and About popover.

import { UI_SIZES, setUiSize, uiSize } from './ui-scale.js';
import { botLogin } from './bot-ask.js';
import { state, dom, actions, resolveAgentName } from './state.js';
import {
  DEFAULT_THEME,
  THEMES,
  THEME_KEYS,
  SCROLLBACK_OPTIONS,
  effectiveLineHeightKey,
  computeLineHeight,
  computeFontSize,
  formatFontPx,
  setFontOffset,
  applyTerminalPrefs,
  applyTheme,
} from './themes.js';
import { openPopover, scrollWithin } from './ui-chrome.js';
import { LANGUAGE_NAMES, browserUiLocale, saveAgentLanguage, saveUiLanguage } from './language.js';
import { makeWindow, winButton, winCard, winRow } from './window.js';
import { t, has, locale, errorText } from './i18n.js';
import { copyText, el } from './dom.js';
import { SHORTCUTS, SHORTCUT_GROUPS, formatShortcut } from './shortcuts.js';
import { patchLayout } from './sidebar-layout.js';
import { TIDE_CHOICES, TIDE_DEFAULT } from './sidebar-order.js';
import { followJob, kindOf, lineOf, problemOf, runningJobs, startJob } from './jobs.js';
import { actGroup, readGroup } from './box-api.js';
import { applySettings, readBoxConfig } from './box-config.js';
import { followModelJob, loadModels, renderModelsSection } from './settings-models.js';
import { followPackagesJob, loadPackages, renderPackagesSection } from './settings-packages.js';
import { followBoxJob, loadBox, renderBoxGroup } from './settings-box.js';
import { followContainersJob, loadContainers, renderContainersSection } from './settings-containers.js';
import { followStorageJob, loadStorage, renderStorageSection } from './settings-storage.js';
import { loadMcp, mcpBusy, renderMcpSection } from './settings-mcp.js';
import { browserBusy, loadBrowser, renderBrowserSection } from './settings-browser.js';
import { loadDevices, renderDevicesSection } from './settings-devices.js';
import { loadT3, renderT3Section } from './settings-t3.js';
import { makeArming, makeEmpty, makeEmptyCard, makeOutcome, makeRowWords, makeUnread } from './settings-parts.js';
import { startTour } from './tour.js';
import { pixelIconHtml } from './icons.js';
import { findSettings } from './settings-find.js';
import { openDialog, closeDialog } from './dialog-focus.js';
import {
  storedEngine, setStoredEngine, cloudConsented, setCloudConsent, usableRecognizer, iosHomeScreenApp, speechLang, currentEngine,
  boxWhere, installDevice, syncVoiceHint,
} from './speech.js';
import { renderMicCheck } from './mic-check.js';

// "Quiet agents doze after": after how many minutes an agent with nothing for the user dozes to one line in the sidebar's Tide (the
// layout's preference; sidebar-order.js TIDE_CHOICES)
function foldIdleRow() {
  const label = (n) => (n === 0 ? t('settings.fold_idle_never') : n === 60 ? t('settings.fold_idle_hour') : t('settings.fold_idle_min', { n }));
  const current = state.layout && state.layout.prefs && typeof state.layout.prefs.fold_after_min === 'number'
    ? state.layout.prefs.fold_after_min : TIDE_DEFAULT;
  const choice = makeChoice('s-seg-fold-idle', TIDE_CHOICES.map((n) => ({ id: String(n), label: label(n) })), String(current), async (id) => {
    if (await patchLayout({ prefs: { fold_after_min: Number(id) } }, { quiet: true })) flashSettingsFeedback(t('settings.saved'));
    else flashSettingsFeedback(t('settings.save_failed'), 'warn');
    renderSettingsBody();
  });
  return makeSettingRow({ title: t('settings.fold_idle_title'), titleId: 's-seg-fold-idle', desc: t('settings.fold_idle_desc'), control: choice });
}

export const SECTION_META = {
  appearance: { title: t('settings.section_appearance_title'), sub: t('settings.section_appearance_sub') },
  box: { title: 'SwarmBox', sub: t('settings.section_box_sub') },
  agents: { title: t('settings.section_agents_title'), sub: t('settings.section_agents_sub') },
  mcp: { title: t('settings.section_mcp_title'), sub: t('settings.section_mcp_sub') },
  browser: { title: t('settings.section_browser_title'), sub: t('settings.section_browser_sub') },
  models: { title: t('settings.section_models_title'), sub: t('settings.section_models_sub') },
  sysop: { get title() { return t('chrome.landmark_sysop'); }, sub: t('settings.section_sysop_sub') },
  voice: { title: t('settings.section_voice_title'), sub: t('settings.section_voice_sub') },
  t3: { title: 'T3 Code', sub: t('settings.section_t3_sub') },
  stacks: { title: t('settings.section_stacks_title'), sub: t('settings.section_stacks_sub') },
  packages: { title: t('settings.section_packages_title'), sub: t('settings.section_packages_sub') },
  containers: { title: t('settings.section_containers_title'), sub: t('settings.section_containers_sub') },
  devices: { title: t('settings.section_devices_title'), sub: t('settings.section_devices_sub') },
  storage: { title: t('settings.section_storage_title'), sub: t('settings.section_storage_sub') },
  system: { title: t('settings.section_system_title'), sub: t('settings.section_system_sub') },
};

export { el };

export function currentHostField(group, key) {
  if (!state.boxConfig) return { value: '', default: '', custom: false };
  const src = group === 'bot' ? state.boxConfig.bot.settings : state.boxConfig.settings;
  return (src && src[key]) || { value: '', default: '', custom: false };
}

export function effectiveHostValue(group, key) {
  if (state.pendingBoxSettings.has(key)) return state.pendingBoxSettings.get(key);
  return currentHostField(group, key).value;
}

// A setting changed on this page is applied at once by its owner (box-config.js): the box keeps it over the host's value and starts again
// only what reads it. Until the answer the row shows the new value; a refused one goes back and says why. `null` gives a key back to the
// host's value. The creation settings (hostOnly) are the host's alone and never sent.
export async function applyBoxSettings(changes) {
  for (const [k, v] of Object.entries(changes)) state.pendingBoxSettings.set(k, v === null ? '' : String(v));
  syncHostBar();
  let out = null;
  try {
    out = await applySettings(changes, state.boxConfig);
    state.boxConfig = await readBoxConfig();
  } catch (err) {
    flashSettingsFeedback(err.data && err.data.rule && err.data.setting ? t('settings.save_failed_why', { why: err.data.rule }) : err.message || t('settings.save_failed'), 'warn');
  }
  for (const k of Object.keys(changes)) state.pendingBoxSettings.delete(k);
  if (out) {
    const voice = Object.keys(changes).some((k) => k.startsWith('voice.'));
    if (out.failed.length) flashSettingsFeedback(t('settings.applied_partly', { what: out.failed[0].message || out.failed[0].what }), 'warn');
    else if (out.jobs.length) flashSettingsFeedback(t('settings.applied_jobs'));
    else flashSettingsFeedback(t(voice ? 'settings.applied_web' : 'settings.applied'));
    for (const job of out.jobs) followAppliedJob(job);
    // the voice starts again with a voice.* value: voice.js asks the box's recognizer again (which one, where) as it comes back
    if (voice && !out.jobs.length) announceVoiceApplied();
  }
  syncHostBar();
  if (state.settingsOpen) renderSettingsBody();
  return Boolean(out);
}

// A job a setting started (an addon WITH names, the Whisper model the voice now uses): followed like the page's own, and said when done.
async function followAppliedJob(job) {
  if (kindOf(job)[0] === 'addons') { followAddonJob(job.target, job); return; }
  const end = await followJob(job);
  if (end.state === 'done') { flashSettingsFeedback(t('settings.applied_web')); announceVoiceApplied(); }   // a voice model job ends with the restart
  else flashSettingsFeedback(errorText(problemOf(end), t('settings.save_failed')), 'warn');
  loadBoxConfig(true);
}

function announceVoiceApplied() {
  if (typeof window !== 'undefined' && typeof window.dispatchEvent === 'function' && typeof CustomEvent === 'function') {
    window.dispatchEvent(new CustomEvent('swarmbox:voice-applied'));
  }
}

export function applyHostSetting(group, key, nextVal) {
  const val = String(nextVal ?? '').trim();
  if (currentHostField(group, key).hostOnly) return;
  if (val === currentHostField(group, key).value && !state.pendingBoxSettings.has(key)) return;
  applyBoxSettings({ [key]: val });
}

export function syncHostBar() {
  syncNavIndicators();
}

let feedbackTimer = null;
// The agent an addon brings: by its id or an alias
function agentOfAddon(name) {
  return state.agentReg.byId.get(resolveAgentName(name)) || state.agentReg.list.find((x) => x.addon === name) || null;
}

// Few and short values are all in sight, side by side; more, or longer ones, are a list.
const SEG_MAX = 3;
const SEG_CHARS = 30;
const inSight = (options) => options.length > 1 && options.length <= SEG_MAX && options.reduce((n, o) => n + String(o.label).length, 0) <= SEG_CHARS;

// valueChoice({ id, name, options, current, choose }): one of a few values, as segments or as a list (inSight). name: the attributes that
// name it. choose(id) saves; until it answers the new value shows as pending, and a refused one goes back.
function valueChoice({ id, name, options, current, choose }) {
  const segs = inSight(options);
  let node;
  const show = (value) => {
    if (!segs) { node.value = String(value); return; }
    for (const b of node.children) b.setAttribute('aria-pressed', b.getAttribute('data-value') === String(value) ? 'true' : 'false');
  };
  const pick = async (value) => {
    const next = options.find((o) => String(o.id) === value);
    if (!next) return;
    node.classList.add('is-pending');   // it may wait for the box (box-call.js)
    try {
      await choose(next.id);
    } finally {
      node.classList.remove('is-pending');
      show(current);   // a saved one was drawn again, in a new control
    }
  };
  if (segs) {
    node = el('div', { id, class: 's-seg', role: 'group', ...name }, options.map((o) => el('button', {
      type: 'button', id: `${id}-${o.id}`, 'data-value': String(o.id), 'aria-pressed': String(o.id) === String(current) ? 'true' : 'false', text: o.label,
      onClick: (e) => {
        if (e.currentTarget.getAttribute('aria-pressed') === 'true') return;
        show(o.id);
        return pick(String(o.id));
      },
    })));
    return node;
  }
  node = el('select', { id, class: 's-select', ...name, onChange: () => pick(node.value) }, options.map((o) => {
    const opt = el('option', { value: String(o.id), text: o.label });
    if (String(o.id) === String(current)) opt.selected = true;
    return opt;
  }));
  return node;
}

// makeChoice(labelId, options, current, choose): the choice of a row, named by the row's title (labelId). options: [{ id, label }].
export function makeChoice(labelId, options, current, choose) {
  return valueChoice({ id: `${labelId}-choice`, name: { 'aria-labelledby': labelId }, options, current, choose });
}

export function flashSettingsFeedback(text, tone = 'ok') {
  const node = document.getElementById('settings-feedback');
  if (!node) return;
  if (feedbackTimer) clearTimeout(feedbackTimer);
  node.textContent = text;
  node.dataset.tone = tone;
  node.classList.add('show');
  feedbackTimer = setTimeout(() => {
    node.classList.remove('show');
    feedbackTimer = null;
  }, Math.min(8000, (tone === 'warn' ? 3200 : 1900) + 40 * Math.max(0, String(text).length - 30)));   // a long sentence stays long enough to read
}

// A setting without an answer yet (n > 0): "Saving…" stays in the head until the answer's own words replace it
let savingTimer = null;
export function showSaving(n) {
  const node = document.getElementById('settings-feedback');
  if (!node) return;
  clearTimeout(savingTimer);
  if (!n) {
    if (node.dataset.tone === 'busy') { node.classList.remove('show'); node.dataset.tone = 'ok'; }
    return;
  }
  savingTimer = setTimeout(() => {
    if (feedbackTimer) { clearTimeout(feedbackTimer); feedbackTimer = null; }
    node.textContent = t('settings.saving');
    node.dataset.tone = 'busy';
    node.classList.add('show');
  }, 400);
}

export function makeBusyBtn(label, className = 'sbtn-ghost') {
  return el('button', { type: 'button', class: `${className} is-busy`, disabled: 'disabled', 'aria-busy': 'true' }, [
    el('span', { class: 's-spin', 'aria-hidden': 'true' }),
    el('span', { text: label }),
  ]);
}

function sectionBusy(sec) {
  if (sec === 'models') return Boolean(state.modelsBusy || state.installingAddons.has('local-models'));
  if (sec === 'sysop') return state.installingAddons.has('sysop');
  if (sec === 'voice') return state.installingAddons.has('voice');
  if (sec === 't3') return state.installingAddons.has('t3');
  if (sec === 'stacks') return Boolean(state.stacksBusy || state.stacksProjectBusy);
  if (sec === 'packages') return Boolean(state.packagesBusy || state.packagesSearching);
  if (sec === 'containers') return Boolean(state.containersBusy);
  if (sec === 'storage') return Boolean(state.storageBusy);
  if (sec === 'system') return Boolean(state.boxBusy);
  if (sec === 'mcp') return mcpBusy();
  if (sec === 'browser') return browserBusy();
  if (sec === 'agents') {
    const addons = state.boxConfig && Array.isArray(state.boxConfig.addons) ? state.boxConfig.addons : [];
    return addons.some((a) => a.agent && state.installingAddons.has(a.name));
  }
  return false;
}

function sectionEdited(sec) {
  if (!state.pendingBoxSettings || state.pendingBoxSettings.size === 0) return false;
  for (const k of state.pendingBoxSettings.keys()) {
    if (sec === 'sysop' && /^bots?\./.test(k)) return true;
    if (sec === 'voice' && k.startsWith('voice.')) return true;
    if (sec === 'browser' && k === 'BROWSER_URL') return true;
    if (sec === 'box' && !k.includes('.') && k !== 'BROWSER_URL') return true;
  }
  return false;
}

// On a phone the sections are a row of chips that scrolls sideways: the active one is brought fully into view (centred when it
// can be) whenever a section opens, also from outside Settings (the Sysop panel's "Open Sysop settings"). Only the row scrolls,
// never the sheet or the page, and without animation when the person asked for reduced motion. The edge fades follow the row's
// scroll position (data-more-left / data-more-right).
function revealActiveNavChip() {
  const list = dom.settingsNavEl && dom.settingsNavEl.querySelector('.settings-nav-list');
  if (!list) return;
  const chip = list.querySelector('.snav-item.active');
  if (chip && list.scrollWidth > list.clientWidth + 1) {
    const lr = list.getBoundingClientRect();
    const cr = chip.getBoundingClientRect();
    const target = list.scrollLeft + (cr.left - lr.left) - (lr.width - cr.width) / 2;
    const left = Math.max(0, Math.min(target, list.scrollWidth - list.clientWidth));
    const still = typeof matchMedia === 'function' && matchMedia('(prefers-reduced-motion: reduce)').matches;
    if (typeof list.scrollTo === 'function') list.scrollTo({ left, behavior: still || !state.settingsOpen ? 'auto' : 'smooth' });
    else list.scrollLeft = left;
  }
  if (!list.dataset.fadeBound) {
    list.dataset.fadeBound = '1';
    list.addEventListener('scroll', () => syncNavFades(list), { passive: true });
    if (typeof ResizeObserver === 'function') new ResizeObserver(() => syncNavFades(list)).observe(list);
  }
  syncNavFades(list);
}

function syncNavFades(list) {
  const max = list.scrollWidth - list.clientWidth;
  list.toggleAttribute('data-more-left', max > 1 && list.scrollLeft > 1);
  list.toggleAttribute('data-more-right', max > 1 && list.scrollLeft < max - 1);
}

// What the nav says beside a section's name: how many agents the box has
function navCount(sec) {
  if (sec !== 'agents' || !state.boxConfig || !Array.isArray(state.boxConfig.addons)) return '';
  const n = state.boxConfig.addons.filter((a) => a.agent && a.installed).length;
  return n ? String(n) : '';
}

export function syncNavIndicators() {
  if (!dom.settingsNavEl) return;
  dom.settingsNavEl.querySelectorAll('.snav-item[data-section]').forEach((btn) => {
    const sec = btn.dataset.section;
    const busy = sectionBusy(sec);
    const edited = !busy && sectionEdited(sec);
    const said = navCount(sec);
    let count = btn.querySelector('.snav-count');
    if (said && !count) { count = el('span', { class: 'snav-count' }); btn.appendChild(count); }
    if (count) { if (said) count.textContent = said; else count.remove(); }
    let dot = btn.querySelector('.snav-dot');
    if (busy || edited) {
      if (!dot) {
        dot = el('span', { class: 'snav-dot', 'aria-hidden': 'true' });
        btn.appendChild(dot);
      }
      dot.className = `snav-dot ${busy ? 'is-busy' : 'is-edited'}`;
    } else if (dot) {
      dot.remove();
    }
  });
}

export async function copyTextWithFeedback(text, btn, idleLabel) {
  if (!text) return;
  await copyText(text);
  if (btn) {
    if (btn._copyTimer) clearTimeout(btn._copyTimer);
    btn.textContent = t('settings.copied');
    btn.classList.add('is-copied');
    btn._copyTimer = setTimeout(() => {
      btn.textContent = idleLabel;
      btn.classList.remove('is-copied');
      btn._copyTimer = null;
    }, 1600);
  }
}

// About (the SWARMBOX title, or the version at the foot of Settings): the version and the commit the image was built from
const REPO_URL = 'https://github.com/feroult/swarmbox';
export function splitCommit(raw) {
  const m = /^([0-9a-f]{7,40})(-dirty)?$/.exec(String(raw || '').trim());
  return m ? { sha: m[1], dirty: Boolean(m[2]) } : null;
}
export function aboutVersionLine(cfg) {
  const c = splitCommit(cfg && cfg.commit);
  const v = `SwarmBox v${(cfg && cfg.version) || 'dev'}`;
  return c ? `${v} (${c.sha.slice(0, 7)}${c.dirty ? '-dirty' : ''})` : v;
}
export async function openAboutPopover() {
  if (!state.boxConfig) await loadBoxConfig();
  const cfg = state.boxConfig || {};
  const version = cfg.version || 'dev';
  const c = splitCommit(cfg.commit);
  const isRelease = /^\d+\.\d+\.\d+/.test(version);
  const link = (href, text, title = null) => el('a', { href, target: '_blank', rel: 'noopener', text, title });
  const mark = el('span', { class: 'brand-mark' });
  const line = aboutVersionLine(cfg);
  const copyBtn = winButton(t('settings.about_copy_version'), { kind: 'primary' });
  copyBtn.addEventListener('click', () => copyTextWithFeedback(line, copyBtn, t('settings.about_copy_version')));
  openPopover(makeWindow({
    icon: mark,
    title: 'SwarmBox',
    sub: t('settings.about_tagline'),
    body: [winCard(
      winRow({ title: t('settings.version'), control: el('span', { class: 'win-value' }, isRelease ? link(`${REPO_URL}/releases/tag/v${version}`, `v${version}`) : version) }),
      winRow({
        title: t('settings.about_commit'),
        control: el('span', { class: 'win-value' }, !c ? t('settings.unknown') : [
          c.dirty ? el('span', { text: c.sha.slice(0, 12), title: c.sha }) : link(`${REPO_URL}/commit/${c.sha}`, c.sha.slice(0, 12), c.sha),
          c.dirty ? el('span', { class: 's-badge warn', text: t('settings.about_dirty'), title: t('settings.about_dirty_title') }) : null,
        ]),
      }),
    )],
    hint: [link(REPO_URL, 'GitHub'), link(`${REPO_URL}/releases`, t('settings.about_releases'))],
    actions: copyBtn,
  }), null, { label: 'SwarmBox' });
}

export async function loadBoxConfig(force = false) {
  if (state.boxConfigLoading && !force) return;
  state.boxConfigLoading = true;
  state.boxConfigError = '';
  try {
    state.boxConfig = await readBoxConfig();
    if (dom.settingsVersionEl && state.boxConfig.version) {
      dom.settingsVersionEl.textContent = aboutVersionLine(state.boxConfig);
    }
  } catch (err) {
    state.boxConfigError = err.message || t('settings.config_load_failed');
  } finally {
    state.boxConfigLoading = false;
    if (state.settingsOpen && state.settingsSection !== 'appearance') renderSettingsBody();
  }
}

// Where a group's settings count, under its name: 'browser' (kept in this browser) or 'host' (set on the host). A setting of the box
// applies at once, for every page: nothing to say.
const SCOPE_ICONS = {
  browser: '<rect x="3" y="4" width="18" height="13" rx="2"/><path d="M8 21h8"/>',
  host: '<rect x="5" y="11" width="14" height="9" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
};
export function makeScopeBadge(kind) {
  const sign = el('span', { class: 's-scope-ico', 'aria-hidden': 'true' });
  sign.innerHTML = `<svg viewBox="0 0 24 24" width="13" height="13" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">${SCOPE_ICONS[kind]}</svg>`;
  return el('span', { class: 's-scope' }, [sign, el('span', { text: t(`settings.scope_${kind}`) })]);
}

const advOpenState = new Map();
export function makeAdvanced(label, contentNode, { open = false, badge = null } = {}) {
  const key = `${state.settingsSection}:${label}`;
  const isOpen = advOpenState.has(key) ? advOpenState.get(key) : Boolean(open);
  const badgeNode = typeof badge === 'string'
    ? el('span', { class: 's-badge s-adv-badge', text: badge })
    : badge || null;
  return el('details', {
    class: 's-adv',
    open: isOpen ? '' : null,
    onToggle: (e) => {
      if (e.currentTarget && typeof e.currentTarget.open === 'boolean') advOpenState.set(key, e.currentTarget.open);
    },
  }, [
    el('summary', { class: 's-adv-summary' }, [
      el('span', { class: 's-adv-title', text: label }),
      badgeNode,
    ]),
    el('div', { class: 's-adv-body' }, [contentNode]),
  ]);
}

// makeChoiceList({ id, label, choices, current, choose }): one of a few ways, each with its words, its state and its own button: radios, moved
// through by the arrows. choices: [{ id, title, desc, usable, meta, action, extra }]. choose(id) saves and draws again.
export function makeChoiceList({ id, label, choices, current, choose }) {
  const pick = (c) => {
    choose(c.id);
    const card = document.getElementById(`${id}-${c.id}`);
    if (card) card.focus({ preventScroll: true });
  };
  const onButton = (e) => Boolean(e.target && typeof e.target.closest === 'function' && e.target.closest('button'));
  const cards = choices.map((c) => {
    const on = c.id === current;
    const usable = c.usable !== false;
    return el('div', {
      id: `${id}-${c.id}`,
      class: `s-choice-card${on ? ' active' : ''}${usable ? '' : ' is-disabled'}`,
      role: 'radio',
      'aria-checked': on ? 'true' : 'false',
      'aria-disabled': usable ? null : 'true',
      tabindex: on ? '0' : '-1',
      onClick: (e) => { if (usable && !onButton(e)) choose(c.id); },
      onKeydown: (e) => {
        if ((e.key !== ' ' && e.key !== 'Enter') || onButton(e)) return;
        e.preventDefault();
        if (usable) pick(c);
      },
    }, [
      el('span', { class: 's-choice-radio', 'aria-hidden': 'true' }),
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [el('span', { class: 's-row-name', text: c.title }), c.meta || null]),
        c.desc ? el('div', { class: 's-row-desc', text: c.desc }) : null,
        c.extra || null,
      ]),
      c.action || null,
    ]);
  });
  return el('div', {
    id,
    class: 's-choice-list',
    role: 'radiogroup',
    'aria-label': label,
    onKeydown: (e) => {
      const step = { ArrowDown: 1, ArrowRight: 1, ArrowUp: -1, ArrowLeft: -1 }[e.key];
      if (!step || e.altKey || e.ctrlKey || e.metaKey) return;
      const usable = choices.filter((c) => c.usable !== false);
      if (!usable.length) return;
      e.preventDefault();
      const at = usable.indexOf(choices[cards.indexOf(document.activeElement)]);
      pick(usable[(Math.max(at, 0) + step + usable.length) % usable.length]);
    },
  }, cards);
}

// makeGroup(label, rightNode, content, { desc }): one group of a page: its name and what it is for on one side, its cards on the other.
// rightNode: what goes under the name (a scope, a state, a button). content: a node or several.
export function makeGroup(label, rightNode, contentNode, { desc = '' } = {}) {
  return el('section', { class: 's-group' }, [
    el('div', { class: 's-group-head' }, [
      el('h3', { class: 's-group-label', text: label }),
      desc ? el('p', { class: 's-group-desc', text: desc }) : null,
      rightNode || null,
    ]),
    el('div', { class: 's-group-body' }, contentNode),
  ]);
}

// makeSkeleton(label, groups): what a section looks like while its data loads, in place of an empty page: shimmering groups of rows
// (rows per group), read out as the label.
export function makeSkeleton(label, groups = [2, 3]) {
  const frag = el('div', { class: 's-skeleton', role: 'status', 'aria-label': label, 'aria-busy': 'true' });
  groups.forEach((rows, g) => {
    const card = el('div', { class: 's-card' });
    for (let i = 0; i < rows; i++) {
      card.appendChild(el('div', { class: 's-row', 'aria-hidden': 'true' }, [
        el('div', { class: 's-row-info' }, [
          el('span', { class: 'sk-line sk-title', style: `width:${[38, 52, 30][(g + i) % 3]}%` }),
          el('span', { class: 'sk-line sk-desc', style: `width:${[72, 60, 84][(g + i) % 3]}%` }),
        ]),
        el('span', { class: 'sk-line sk-btn' }),
      ]));
    }
    frag.appendChild(el('section', { class: 's-group', 'aria-hidden': 'true' }, [
      el('div', { class: 's-group-head' }, [el('span', { class: 'sk-line sk-label' })]),
      el('div', { class: 's-group-body' }, card),
    ]));
  });
  return frag;
}

// One setting: its title, what it does under it, and its control. keyBadge: the key in the config, in the title's tooltip.
// more: what comes under the words (the way back to the host's value, a preview).
export function makeSettingRow({ title, titleId = null, keyBadge, desc, badge, control, stacked = false, more = null }) {
  return el('div', { class: `s-row${stacked ? ' s-row-col' : ''}` }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title' }, [
        el('span', { id: titleId, class: 's-row-name', text: title, title: keyBadge || null }),
        badge ? el('span', { class: `s-badge ${badge.tone || ''}`.trim(), text: badge.text }) : null,
      ]),
      desc ? el('div', { class: 's-row-desc', text: desc }) : null,
      more ? el('div', { class: 's-row-more' }, [more]) : null,
    ]),
    control,
  ]);
}

export function makeSwitch(checked, ariaLabel, onToggle) {
  const btn = el('button', {
    type: 'button',
    class: 's-switch',
    role: 'switch',
    'aria-checked': checked ? 'true' : 'false',
    'aria-label': ariaLabel,
    onClick: () => onToggle(!checked),
  });
  return btn;
}

export function makeHostFieldBadge(group, key) {
  if (state.pendingBoxSettings.has(key)) return { text: t('settings.badge_applying'), tone: '' };
  const f = currentHostField(group, key);
  if (f.box) return { text: t('settings.badge_box'), tone: 'ok' };
  if (f.custom) return { text: t('settings.badge_custom'), tone: 'ok' };
  return null;
}

// a host field's control has a stable id: a redraw (a change applied, a job's tick) gives it the focus and caret back
const hostFieldId = (group, key) => `host-${group}-${key}`.replace(/[^\w-]/g, '-');

// A creation setting (WEB, WEB_PORT, HOSTNAME, HOST_ACCESS): only the host creates the box, so the page shows its value and says so.
function makeHostOnlyRow(group, key, { title, desc, display }) {
  const f = currentHostField(group, key);
  const shown = display ? display(f.value) : (f.value || f.default || t('settings.option_default'));
  return makeSettingRow({
    title,
    keyBadge: key,
    desc,
    control: el('code', { class: 's-host-value-text', text: shown }),
  });
}

// The way back to the host's value, when the box has its own (it comes with the words of the setting).
function hostReset(group, key) {
  if (!currentHostField(group, key).box || state.pendingBoxSettings.has(key)) return null;
  return el('button', {
    type: 'button',
    class: 'sbtn-ghost s-use-host',
    text: t('settings.box_use_host'),
    title: t('settings.box_use_host_title'),
    onClick: () => applyBoxSettings({ [key]: null }),
  });
}

export function makeHostSelectRow(group, key, { title, desc, options, onSelect }) {
  if (currentHostField(group, key).hostOnly) return makeHostOnlyRow(group, key, { title, desc });
  const cur = effectiveHostValue(group, key);
  const hasCur = options.some((o) => o.value === cur);
  const list = hasCur ? options : [{ value: cur, label: cur || t('settings.option_default') }, ...options];
  const sel = valueChoice({
    id: hostFieldId(group, key),
    name: { 'aria-label': title },
    options: list.map((o) => ({ id: o.value, label: o.label })),
    current: cur,
    choose: (next) => {
      applyHostSetting(group, key, next);
      if (onSelect) onSelect(next);
      renderSettingsBody();
    },
  });
  return makeSettingRow({
    title,
    keyBadge: key,
    desc,
    badge: makeHostFieldBadge(group, key),
    control: sel,
    more: hostReset(group, key),
  });
}

export function makeHostToggleRow(group, key, { title, desc }) {
  if (currentHostField(group, key).hostOnly) {
    return makeHostOnlyRow(group, key, { title, desc, display: (v) => (v === '0' ? t('settings.state_off') : t('settings.state_on')) });
  }
  const on = effectiveHostValue(group, key) === '1';
  const sw = makeSwitch(on, title, (next) => {
    applyHostSetting(group, key, next ? '1' : '0');
    renderSettingsBody();
  });
  sw.id = hostFieldId(group, key);
  return makeSettingRow({
    title,
    keyBadge: key,
    desc,
    badge: makeHostFieldBadge(group, key),
    control: sw,
    more: hostReset(group, key),
  });
}

// A text setting is applied when it is left or Enter is pressed (the change event), not at each key.
// single: the field IS the setting: no "set in the box" mark and no way back to the host's value
export function makeHostInputRow(group, key, { title, desc, placeholder = '', type = 'text', wide = false, single = false }) {
  if (currentHostField(group, key).hostOnly) return makeHostOnlyRow(group, key, { title, desc });
  const cur = effectiveHostValue(group, key);
  const inp = el('input', {
    id: hostFieldId(group, key),
    class: `s-input${wide ? ' wide' : ''}`,
    type,
    value: cur,
    placeholder,
    enterkeyhint: 'done',
    'aria-label': title,
    onChange: (e) => applyHostSetting(group, key, e.target.value),
    onKeydown: (e) => { if (e.key === 'Enter' && typeof e.target.blur === 'function') e.target.blur(); },
  });
  return makeSettingRow({
    title,
    keyBadge: key,
    desc,
    badge: single ? (state.pendingBoxSettings.has(key) ? makeHostFieldBadge(group, key) : null) : makeHostFieldBadge(group, key),
    control: inp,
    more: single ? null : hostReset(group, key),
    stacked: wide,
  });
}

export function renderAppearanceSection() {
  const frag = document.createDocumentFragment();

  // 1. The themes: the Studio in small, each in its own colors
  const cards = el('div', { class: 'theme-cards', role: 'group', 'aria-label': t('settings.theme_palette') }, THEME_KEYS.map((key) => {
    const { label, css } = THEMES[key];
    const on = key === state.currentThemeKey;
    const line = (color, width, opacity = 1) => el('i', { style: { background: css[color], width, opacity: String(opacity) } });
    return el('button', {
      type: 'button',
      class: `theme-card${on ? ' active' : ''}`,
      'data-theme': key,
      'aria-pressed': on ? 'true' : 'false',
      onClick: () => applyTheme(key, true),
    }, [
      el('span', { class: 'theme-mini', 'aria-hidden': 'true', style: { background: css['--bg'] } }, [
        el('span', { style: { background: css['--surface-2'] } }, [line('--accent', '100%'), line('--text-dim', '80%', 0.6), line('--text-dim', '90%', 0.4)]),
        el('span', {}, [line('--text', '62%'), line('--text-dim', '88%'), line('--accent', '36%')]),
      ]),
      el('span', { class: 'theme-card-name', text: label || key }),
    ]);
  }));
  frag.appendChild(makeGroup(t('settings.theme_palette'), null, el('div', { class: 's-card' }, [el('div', { class: 's-block' }, [cards])]), { desc: t('settings.theme_synced') }));

  // 2. Text: the size of the interface, the terminal's font, the height of a line
  const sz = computeFontSize();
  const rangeEl = el('input', {
    id: 's-font-range',
    class: 's-range',
    type: 'range',
    min: '-4',
    max: '8',
    step: '0.5',
    value: String(state.fontOffset),
    'aria-label': t('settings.font_offset_aria'),
    onInput: (e) => setFontOffset(Number(e.target.value)),
  });
  const value = el('button', { id: 's-font-val', type: 'button', class: 's-step-val', text: formatFontPx(sz), title: t('settings.font_reset'), onClick: () => setFontOffset(0) });
  // a terminal in small: its font, line height and cursor as they are now
  const preview = el('div', {
    id: 's-font-preview',
    class: 'font-preview',
    'aria-hidden': 'true',
    style: { fontSize: `${Math.min(22, Math.max(11, sz))}px`, lineHeight: String(computeLineHeight()) },
  }, [
    el('div', {}, [
      el('span', { class: 'fp-band', text: '~/swarmbox' }),
      el('span', { class: 'fp-branch', text: 'main ' }),
      el('span', { class: 'fp-dirty', text: '● ' }),
      el('span', { class: 'fp-dim', text: window.innerWidth <= 860 ? '' : t('settings.font_preview_glyphs') }),
    ]),
    el('div', {}, [
      el('span', { class: 'fp-branch', text: '❯ ' }),
      el('span', { text: 'npm test' }),
      el('span', { class: `fp-cursor${state.cursorBlink ? ' is-blinking' : ''}`, 'data-style': state.cursorStyle }),
    ]),
  ]);

  const fontRow = makeSettingRow({
    title: t('settings.font_size_title'),
    desc: t('settings.font_size_desc'),
    control: el('div', { class: 'font-control-row' }, [rangeEl, value]),
  });

  const sizeRow = window.innerWidth <= 860 ? null : makeSettingRow({
    title: t('settings.ui_size_title'),
    titleId: 's-ui-size',
    desc: t('settings.ui_size_desc'),
    control: makeChoice('s-ui-size', UI_SIZES.map((v) => ({ id: v, label: v === 'auto' ? t('settings.ui_size_auto') : `${v}%` })), uiSize(), (val) => { setUiSize(val); renderSettingsBody(); }),
  });

  // a choice the terminals of this browser take: kept here, applied to the open ones, drawn again
  const keep = (field, storageKey) => (val) => {
    state[field] = val;
    try { localStorage.setItem(storageKey, String(val)); } catch (_) {}
    applyTerminalPrefs();
    renderSettingsBody();
  };
  const lhRow = makeSettingRow({
    title: t('settings.line_height_title'),
    titleId: 's-line-height',
    desc: t('settings.line_height_desc'),
    control: makeChoice('s-line-height', [
      { id: 'compact', label: t('settings.line_height_compact') },
      { id: 'studio', label: t('settings.line_height_studio') },
      { id: 'airy', label: t('settings.line_height_airy') },
    ], effectiveLineHeightKey(), keep('lineHeightPreset', 'swarmbox-herdr-lh')),
  });

  frag.appendChild(makeGroup(t('settings.typography'), makeScopeBadge('browser'), el('div', { class: 's-card' }, [sizeRow, fontRow, lhRow]), { desc: t('settings.typography_desc') }));

  // 3. Terminal Canvas card: Cursor style, cursor blink, scrollback buffer
  const resetBtn = el('button', {
    type: 'button',
    class: 'sbtn-ghost',
    text: t('settings.reset_appearance_do'),
    onClick: () => {
      state.fontOffset = 0;
      state.lineHeightPreset = '';
      state.cursorStyle = 'block';
      state.cursorBlink = true;
      state.scrollbackLines = 3000;
      try {
        localStorage.removeItem('swarmbox-herdr-font-offset');
        localStorage.removeItem('swarmbox-herdr-lh');
        localStorage.removeItem('swarmbox-herdr-cursor-style');
        localStorage.removeItem('swarmbox-herdr-cursor-blink');
        localStorage.removeItem('swarmbox-herdr-scrollback');
      } catch (_) {}
      setUiSize('auto');
      applyTheme(DEFAULT_THEME, true);
      applyTerminalPrefs();
      renderSettingsBody();
      flashSettingsFeedback(t('settings.saved'));
    },
  });

  const canvasCard = el('div', { class: 's-card' }, [
    el('div', { class: 's-block' }, [preview]),
    makeSettingRow({
      title: t('settings.cursor_style_title'),
      titleId: 's-cursor-style',
      desc: t('settings.cursor_style_desc'),
      control: makeChoice('s-cursor-style', [
        { id: 'block', label: t('settings.cursor_block') },
        { id: 'bar', label: t('settings.cursor_bar') },
        { id: 'underline', label: t('settings.cursor_underline') },
      ], state.cursorStyle, keep('cursorStyle', 'swarmbox-herdr-cursor-style')),
    }),
    makeSettingRow({
      title: t('settings.cursor_blink_title'),
      desc: t('settings.cursor_blink_desc'),
      control: makeSwitch(state.cursorBlink, t('settings.cursor_blink_title'), (next) => {
        state.cursorBlink = next;
        try { localStorage.setItem('swarmbox-herdr-cursor-blink', next ? '1' : '0'); } catch (_) {}
        applyTerminalPrefs();
        renderSettingsBody();
      }),
    }),
    makeSettingRow({
      title: t('settings.scrollback_title'),
      titleId: 's-scrollback',
      desc: t('settings.scrollback_desc'),
      control: makeChoice('s-scrollback', SCROLLBACK_OPTIONS.map((n) => ({ id: n, label: n >= 1000 ? `${n / 1000}k` : String(n) })),
        state.scrollbackLines, keep('scrollbackLines', 'swarmbox-herdr-scrollback')),
    }),
  ]);

  frag.appendChild(makeGroup(t('settings.terminal_canvas'), makeScopeBadge('browser'), canvasCard, { desc: t('settings.terminal_canvas_desc') }));

  // The first-run tour again (app/tour.js) and a clear section-wide reset row at the bottom.
  frag.appendChild(makeGroup(t('settings.start_over'), null, el('div', { class: 's-card' }, [
    makeSettingRow({
      title: t('settings.tour_title'),
      desc: t('settings.tour_desc'),
      control: el('button', {
        type: 'button',
        class: 'sbtn-ghost',
        id: 'btn-replay-tour',
        text: t('settings.tour_replay'),
        onClick: () => { closeSettings(); startTour(); },
      }),
    }),
    makeSettingRow({
      title: t('settings.reset_appearance'),
      desc: t('settings.reset_appearance_desc'),
      control: resetBtn,
    }),
  ])));
  return frag;
}

export function renderLoadingOrError() {
  if (state.boxConfigError) {
    return el('div', { class: 's-note', 'data-tone': 'error' }, [
      el('span', { class: 'status-dot', 'data-state': 'error' }),
      el('span', { text: t('settings.config_error', { error: state.boxConfigError }) }),
      el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.retry'), onClick: () => loadBoxConfig(true) }),
    ]);
  }
  return makeSkeleton(t('settings.config_loading'), [2, 3]);
}

export function renderBoxSection() {
  if (!state.boxConfig) return renderLoadingOrError();
  const frag = document.createDocumentFragment();
  const healthCount = Array.isArray(state.boxConfig.health) ? state.boxConfig.health.length : 0;

  // the box: its name, its health, its version (a press: About)
  const boxCards = [el('div', { class: 's-card' }, [
    makeSettingRow({
      title: currentHostField('box', 'NAME').value || 'SwarmBox',
      badge: healthCount === 0 ? { text: t('settings.health_ok'), tone: 'ok' } : { text: t('settings.health_notices', { n: healthCount }), tone: 'warn' },
      control: el('div', { class: 's-row-actions' }, [el('button', { type: 'button', class: 'sbtn-ghost', title: t('settings.about_title'), text: aboutVersionLine(state.boxConfig), onClick: () => openAboutPopover() })]),
    }),
  ])];
  if (healthCount > 0) {
    boxCards.push(el('div', { class: 's-note', 'data-tone': 'warn' }, [
      el('span', { class: 'status-dot', 'data-state': 'blocked' }),
      el('span', { text: state.boxConfig.health.join(' · ') }),
    ]));
  }

  frag.appendChild(makeGroup(t('settings.this_box'), null, boxCards, { desc: t('settings.this_box_desc') }));

  // 1. Live preferences first: Sessions, Language, Git Worktrees
  const choose = (id, value) => applyBoxSettings({ [id]: value });
  const bootMode = makeChoice('s-seg-boot-mode', [
    { id: 'autostart', label: t('settings.boot_autostart') },
    { id: 'parked', label: t('settings.boot_parked') },
  ], effectiveHostValue('box', 'sessions.at_start'), (id) => choose('sessions.at_start', id));
  const sessCard = el('div', { class: 's-card' }, [
    makeSettingRow({ title: t('settings.restore_sessions_title'), titleId: 's-seg-boot-mode', desc: t('settings.restore_sessions_desc'), control: bootMode }),
    foldIdleRow(),
  ]);
  frag.appendChild(makeGroup(t('settings.sessions'), null, sessCard, { desc: t('settings.sessions_desc') }));

  const lang = state.language || {};
  const localeNames = (lang.supported || Object.keys(LANGUAGE_NAMES)).map((id) => ({ id, label: LANGUAGE_NAMES[id] || id }));
  // a refused save keeps the choice it had (nothing re-renders) and says why
  const langChoice = (labelId, current, options, save) => makeChoice(labelId, options, current, async (id) => {
    try {
      await save(id);
    } catch (err) {
      const why = errorText(err && err.data, '');
      flashSettingsFeedback(why ? t('settings.save_failed_why', { why }) : t('settings.save_failed'), 'warn');
      return;
    }
    renderSettingsBody();
    flashSettingsFeedback(t('settings.saved'));
  });
  const langRow = (titleId, title, desc, control) => makeSettingRow({ title, titleId, desc, control });
  const uiAuto = t('settings.language_auto_named', { name: LANGUAGE_NAMES[browserUiLocale()] || browserUiLocale() });
  const langCard = el('div', { class: 's-card' }, [
    langRow('s-seg-ui-language', t('settings.language_ui_title'), t('settings.language_ui_desc'),
      langChoice('s-seg-ui-language', lang.ui || 'auto', [{ id: 'auto', label: uiAuto }, ...localeNames], saveUiLanguage)),
    langRow('s-seg-agent-language', t('settings.language_agent_title'), t('settings.language_agent_desc'),
      langChoice('s-seg-agent-language', lang.agent || 'auto', [{ id: 'auto', label: t('settings.language_agent_same') }, ...localeNames],
        saveAgentLanguage)),
  ]);
  frag.appendChild(makeGroup(t('settings.language_group'), null, langCard, { desc: t('settings.language_group_desc') }));

  const wtModeLabels = { ask: t('settings.worktree_mode_ask'), auto: t('settings.worktree_mode_auto'), off: t('settings.worktree_mode_off') };
  const wtMode = makeChoice('s-seg-worktree-mode', ['ask', 'auto', 'off'].map((m) => ({ id: m, label: wtModeLabels[m] })),
    effectiveHostValue('box', 'worktrees.when'), (id) => choose('worktrees.when', id));
  const wtEnvSw = makeSwitch(effectiveHostValue('box', 'worktrees.copy_env') === '1', t('settings.worktree_env_title'), (next) => choose('worktrees.copy_env', next ? '1' : '0'));
  const wtCard = el('div', { class: 's-card' }, [
    makeSettingRow({ title: t('settings.worktree_collision_title'), titleId: 's-seg-worktree-mode', desc: t('settings.worktree_collision_desc'), control: wtMode }),
    makeSettingRow({ title: t('settings.worktree_env_title'), desc: t('settings.worktree_env_desc'), control: wtEnvSw }),
  ]);
  frag.appendChild(makeGroup(t('settings.git_worktrees'), null, wtCard, { desc: t('settings.git_worktrees_desc') }));

  // 2. What the box applies by itself: the default agent, auto-approve, the time zone, the addons of every start
  const coreCard = el('div', { class: 's-card' }, [
    makeHostSelectRow('box', 'AGENT', {
      title: t('settings.field_box_agent_title'),
      desc: t('settings.field_box_agent_desc'),
      options: [{ value: '', label: t('settings.agent_none') }]
        .concat(state.agentReg.list.map((a) => ({ value: a.id, label: `${a.label || a.id} (${a.cmd || a.id})` }))),
    }),
    makeHostToggleRow('box', 'YOLO', {
      title: t('settings.field_box_yolo_title'),
      desc: t('settings.field_box_yolo_desc'),
    }),
    makeHostToggleRow('box', 'chat.enabled', {
      title: t('settings.field_box_chat_title'),
      desc: t('settings.field_box_chat_desc'),
    }),
    makeHostInputRow('box', 'TZ', {
      title: t('settings.field_box_tz_title'),
      desc: t('settings.field_box_tz_desc'),
      placeholder: 'local',
    }),
    makeHostInputRow('box', 'WITH', {
      title: t('settings.field_box_with_title'),
      desc: t('settings.field_box_with_desc'),
      placeholder: ['sysop', 'voice'].concat(state.agentReg.list.slice(0, 1).map((a) => a.addon || a.id)).join(','),
    }),
  ]);
  frag.appendChild(makeGroup(t('settings.runtime_web'), null, coreCard, { desc: t('settings.runtime_web_desc') }));

  // 3. The creation settings: only the host creates the box, so they are shown, never changed here
  const hostAdvCard = el('div', { class: 's-card' }, [
    makeHostToggleRow('box', 'WEB', {
      title: t('settings.field_box_web_title'),
      desc: t('settings.field_box_web_desc'),
    }),
    makeHostInputRow('box', 'WEB_PORT', {
      title: t('settings.field_box_web_port_title'),
      desc: t('settings.field_box_web_port_desc'),
    }),
    makeHostInputRow('box', 'HOSTNAME', {
      title: t('settings.field_box_hostname_title'),
      desc: t('settings.field_box_hostname_desc'),
    }),
  ]);
  frag.appendChild(makeGroup(t('settings.advanced_host_title'), null, hostAdvCard, { desc: t('settings.advanced_host_desc') }));

  return frag;
}

// The brain's login, from the last sysop snapshot (bot-view.js): a host token (nothing to do here), a saved one
// (Connect again, Disconnect after one more word), or none (Connect). Nothing while the service does not say.
let askDisconnect = false;
function renderSysopLogin() {
  const login = state.lastRawSysop && state.lastRawSysop.login;
  if (!login || typeof login !== 'object') return null;
  const connect = () => { if (typeof actions.openSysopConnect === 'function') actions.openSysopConnect(); };
  const on = login.via === 'env' || login.via === 'saved' ? true : login.via !== 'agent' && login.connect ? false : null;   // null: not known here
  let desc;
  const buttons = [];
  if (login.via === 'env') desc = t('settings.sysop_login_env');
  else if (login.via === 'saved') {
    let date = '';
    try { date = new Date(Number(login.saved) || Date.now()).toLocaleDateString(locale(), { day: 'numeric', month: 'short', year: 'numeric' }); } catch (_) { date = ''; }
    desc = askDisconnect ? t('settings.sysop_login_disconnect_ask') : t('settings.sysop_login_saved', { date });
    if (askDisconnect) {
      buttons.push(el('button', { type: 'button', class: 'sbtn-ghost sbtn-danger', 'data-focus': 'disconnect-yes', text: t('settings.sysop_login_disconnect_yes'), onClick: disconnectSysop }));
      buttons.push(el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.sysop_login_disconnect_no'),
        onClick: () => { askDisconnect = false; renderSettingsBody(); } }));
    } else {
      if (login.connect) buttons.push(el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.sysop_login_reconnect'), onClick: connect }));
      buttons.push(el('button', { type: 'button', class: 'sbtn-ghost s-quiet', text: t('settings.sysop_login_disconnect'),
        onClick: () => {
          askDisconnect = true;
          renderSettingsBody();
          const yes = document.querySelector('[data-focus="disconnect-yes"]');
          if (yes) yes.focus({ preventScroll: true });
        } }));
    }
  } else if (login.via === 'agent') {
    desc = t('settings.sysop_login_agent');
    if (login.connect) buttons.push(el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.sysop_login_connect'), onClick: connect }));
  } else if (login.connect) {
    desc = t('settings.sysop_login_none');
    buttons.push(el('button', { type: 'button', class: 'sbtn-primary', text: t('settings.sysop_login_connect'), onClick: connect }));
  } else desc = t('settings.sysop_login_other');
  return makeGroup(t('settings.sysop_login_title'), null, el('div', { class: 's-card' }, [
    el('div', { class: 's-row sysop-login-row', 'data-via': login.via }, [
      el('div', { class: 's-row-info' }, [
        on === null ? null : el('div', { class: 's-row-title' }, [
          el('span', { class: 'status-dot', 'data-state': on ? 'done' : 'blocked' }), el('span', { text: t(on ? 'auth.connected' : 'auth.not_connected') }),
        ]),
        el('div', { class: 's-row-desc', role: 'status', text: desc }),
      ]),
      buttons.length ? el('div', { class: 's-row-actions' }, buttons) : null,
    ]),
  ]));
}

async function disconnectSysop() {
  let login = null;
  try { login = await botLogin('forget'); } catch (_) { login = null; }
  askDisconnect = false;
  if (login && state.lastRawSysop) {
    state.lastRawSysop = { ...state.lastRawSysop, login };
    if (typeof actions.renderSysop === 'function') actions.renderSysop(state.lastRawSysop);
  }
  renderSettingsBody();
}

export function renderSysopSection() {
  if (!state.boxConfig) return renderLoadingOrError();
  const frag = document.createDocumentFragment();
  const { id: botId, settings } = state.boxConfig.bot;
  const { up, state: st } = state.lastRawSysop || {}; // as the panel has it now
  const has = (id) => Boolean(settings[`bot.${id}`]);

  // The addon card at the top, with live/offline service status merged directly into it (1 block, not 2)
  const card = renderAddonCard(botId, addonInstalled(botId) ? {
    statusText: up ? t('settings.sysop_live', { state: st }) : t('settings.sysop_offline'),
    statusDot: up ? (st === 'idle' ? 'done' : st) : 'off',
  } : {});
  if (card) frag.appendChild(addonGroup(card, addonInstalled(botId)));
  const main = renderMainBot();
  if (main) frag.appendChild(main);
  if (addonAbsent(botId)) {
    frag.appendChild(renderAddonPreview('settings.sysop_preview'));
    return frag;
  }

  // How its brain logs in, and Connect / Disconnect (sysop-connect.js)
  const loginGroup = renderSysopLogin();
  if (loginGroup) frag.appendChild(loginGroup);

  // Visual 4-card Autonomy selector (full-auto is the default)
  const curAuto = effectiveHostValue('bot', 'bot.autonomy') || 'full-auto';
  const policies = [
    { value: 'full-auto', title: t('settings.policy_full_auto_title'), desc: t('settings.policy_full_auto_desc') },
    { value: 'auto', title: t('settings.policy_auto_title'), desc: t('settings.policy_auto_desc') },
    { value: 'confirm-risky', title: t('settings.policy_confirm_risky_title'), desc: t('settings.policy_confirm_risky_desc') },
    { value: 'confirm-all', title: t('settings.policy_confirm_all_title'), desc: t('settings.policy_confirm_all_desc') },
  ];
  const policyGrid = el('div', { class: 'policy-grid', role: 'radiogroup', 'aria-label': t('settings.autonomy_policy') }, policies.map((p) => el('button', {
    type: 'button',
    class: `policy-card${curAuto === p.value ? ' active' : ''}`,
    role: 'radio',
    'aria-checked': curAuto === p.value ? 'true' : 'false',
    onClick: () => {
      applyHostSetting('bot', 'bot.autonomy', p.value);
      renderSettingsBody();
    },
  }, [
    el('span', { class: 's-choice-radio', 'aria-hidden': 'true' }),
    el('span', { class: 's-row-info' }, [
      el('span', { class: 'policy-card-title', text: p.title, title: p.value }),
      el('span', { class: 'policy-card-desc', text: p.desc }),
    ]),
  ])));
  const policyRight = state.pendingBoxSettings.has('bot.autonomy') ? el('span', { class: 's-badge', text: t('settings.badge_applying') }) : null;
  if (has('autonomy')) frag.appendChild(makeGroup(t('settings.autonomy_policy'), policyRight, policyGrid, { desc: t('settings.autonomy_desc') }));

  // Notifications of the Sysop (its brain's notify): the browser shows them when the page is not in front
  const canNotify = 'Notification' in window;
  const perm = canNotify ? Notification.permission : 'unsupported';
  frag.appendChild(makeGroup(t('settings.notifications'), makeScopeBadge('browser'), el('div', { class: 's-card' }, [
    makeSettingRow({
      title: t('settings.notify_title'),
      badge: perm === 'granted' ? { tone: 'ok', text: t('settings.notify_on') } : perm === 'denied' ? { tone: 'warn', text: t('settings.notify_blocked') } : null,
      desc: perm === 'granted' ? t('settings.notify_granted')
        : perm === 'denied' ? t('settings.notify_denied')
          : perm === 'unsupported' ? t('settings.notify_unsupported')
            : t('settings.notify_default'),
      control: perm === 'default' ? el('button', {
        type: 'button',
        class: 'sbtn-primary',
        text: t('settings.notify_allow'),
        onClick: () => { Notification.requestPermission().then(() => renderSettingsBody()).catch(() => {}); },
      }) : null,
    }),
  ])));

  // Brain & primary behaviors
  const brainAgents = state.agentReg.list.filter((a) => a && (a.brain_models || []).length);
  const brainByName = (name) => {
    const id = state.agentReg.byName.get(String(name || '').trim().toLowerCase());
    return id ? brainAgents.find((a) => a.id === id) || null : null;
  };
  const withTokens = String(effectiveHostValue('box', 'WITH') || '').split(/[,\s]+/).filter(Boolean);
  const autoBrainAgent = brainByName(state.agentReg.defaultAgent)
    || withTokens.map(brainByName).find(Boolean)
    || brainAgents.find((a) => a.installed)
    || brainAgents[0]
    || null;
  const curBrain = effectiveHostValue('bot', 'bot.brain') || 'auto';
  const activeBrainAgent = curBrain === 'auto' ? autoBrainAgent : brainByName(curBrain);
  const modelsOf = (agent) => {
    if (!agent) return [];
    const list = Array.isArray(agent.brain_models) && agent.brain_models.length ? agent.brain_models : (agent.model ? [agent.model] : []);
    return [...new Set(list)];
  };
  const KNOWN_MODEL_LABELS = { haiku: 'settings.model_haiku', sonnet: 'settings.model_sonnet', opus: 'settings.model_opus' };
  const brainOptions = [
    { value: 'auto', label: autoBrainAgent ? `${t('settings.brain_auto')} (${autoBrainAgent.label || autoBrainAgent.id})` : t('settings.brain_auto') },
    ...brainAgents.map((a) => ({ value: a.id, label: `${a.label || a.id} (${a.id})` })),
  ];
  const modelOptions = [
    { value: 'auto', label: activeBrainAgent && activeBrainAgent.model ? `${t('settings.model_auto')} · ${activeBrainAgent.model}` : t('settings.model_auto') },
    ...modelsOf(activeBrainAgent).map((m) => ({ value: m, label: KNOWN_MODEL_LABELS[m] ? t(KNOWN_MODEL_LABELS[m]) : m })),
  ];
  const words = (id) => ({ title: t(`settings.field_sysop_${id}_title`), desc: t(`settings.field_sysop_${id}_desc`) });
  const rows = (list) => list.filter(([id]) => has(id)).map(([, make]) => make());
  const brainRows = rows([
    ['autoname', () => makeHostToggleRow('bot', 'bot.autoname', words('autoname'))],
    ['autocontext', () => makeHostToggleRow('bot', 'bot.autocontext', words('autocontext'))],
    ['summaries', () => makeHostSelectRow('bot', 'bot.summaries', {
      ...words('summaries'), options: ['auto', 'on', 'off'].map((value) => ({ value, label: t(`settings.summaries_${value}`) })),
    })],
    ['brain', () => makeHostSelectRow('bot', 'bot.brain', {
      ...words('brain'),
      options: brainOptions,
      onSelect: (nextBrain) => {
        const nextAgent = nextBrain === 'auto' ? autoBrainAgent : brainByName(nextBrain);
        const curModel = effectiveHostValue('bot', 'bot.model') || 'auto';
        if (curModel !== 'auto' && nextAgent && !modelsOf(nextAgent).includes(curModel)) applyHostSetting('bot', 'bot.model', 'auto');
      },
    })],
    ['model', () => makeHostSelectRow('bot', 'bot.model', { ...words('model'), options: modelOptions })],
  ]);
  if (brainRows.length) frag.appendChild(makeGroup(t('settings.brain_guardrails'), null, el('div', { class: 's-card' }, brainRows), { desc: t('settings.brain_desc') }));

  // How far one goal goes
  const LIMITS = [['countdown', '4'], ['max_steps', '0'], ['max_seconds', '0']];
  const limitRows = rows(LIMITS.map(([id, placeholder]) => [id, () => makeHostInputRow('bot', `bot.${id}`, { ...words(id), type: 'number', placeholder })]));
  if (limitRows.length) {
    frag.appendChild(makeGroup(t('settings.limits_group'), null, el('div', { class: 's-card' }, limitRows), { desc: t('settings.limits_desc') }));
  }

  // What the bot can be set to and this page has no words for: each setting says itself what it takes
  const others = Object.keys(settings).filter((k) => !WORDED.has(k.slice(4)));
  if (others.length) frag.appendChild(makeGroup(t('settings.bot_more'), null, el('div', { class: 's-card' }, others.map(plainBotRow))));
  return frag;
}

const WORDED = new Set(['autonomy', 'autoname', 'autocontext', 'summaries', 'brain', 'model', 'countdown', 'max_steps', 'max_seconds']);
function plainBotRow(key) {
  const { takes } = currentHostField('bot', key);
  const title = key.slice(4).replace(/[_.-]+/g, ' ');
  if (takes.type === 'toggle') return makeHostToggleRow('bot', key, { title, desc: '' });
  if (takes.type === 'choice') return makeHostSelectRow('bot', key, { title, desc: '', options: takes.choices.map((value) => ({ value, label: value })) });
  return makeHostInputRow('bot', key, { title, desc: '', type: takes.type === 'number' ? 'number' : 'text' });
}

// Who takes what is said when no conversation is open, and whom the panel shows; there is a choice only among more than one
function renderMainBot() {
  const { bots, main } = state.boxConfig.bot;
  if (bots.length < 2) return null;
  const pending = state.pendingBoxSettings.get('bots.main');
  const sel = el('select', { id: 'main-bot', class: 's-select', 'aria-label': t('settings.main_bot_title'), onChange: (e) => applyBoxSettings({ 'bots.main': e.target.value || null }) },
    [...bots, { id: '', name: t('settings.main_bot_none') }].map((b) => {
      const opt = el('option', { value: b.id, text: b.name });
      if (b.id === (pending ?? main)) opt.selected = true;
      return opt;
    }));
  return makeGroup(t('settings.main_bot_group'), null, el('div', { class: 's-card' }, [
    makeSettingRow({ title: t('settings.main_bot_title'), keyBadge: 'bots.main', desc: t('settings.main_bot_desc'), control: sel }),
  ]));
}

// Speak in THIS browser (speech.js): the four ways, each with its state and what it needs (Install, Download, Revoke). Kept in the browser, not the box: another browser on the same box has its own pack, recognizer and consent.
function renderBrowserVoice() {
  const pref = storedEngine();
  const lang = speechLang();
  const R = usableRecognizer();   // none in an iPhone's Home Screen app: its browser recognition hears nothing there
  const device = R && state.voiceDevice.lang === lang ? state.voiceDevice.status : 'unavailable';
  const box = boxWhere();
  const now = currentEngine();
  const consented = cloudConsented();
  const voiceAddon = state.boxConfig && Array.isArray(state.boxConfig.addons)
    ? state.boxConfig.addons.find((x) => x.name === 'voice') : null;
  const voiceAbsent = addonAbsent('voice');
  const voiceInstalling = state.installingAddons.has('voice');
  const voiceMsg = state.addonMessages.get('voice');

  const status = (text, tone) => el('span', { class: `s-badge ${tone}`, text });
  const choose = (engine) => {
    setStoredEngine(engine);
    syncVoiceHint();
    renderSettingsBody();
  };

  // 1. Automatic: inline active badge showing the engine Speak uses right now
  const activeLabel = now ? t(`settings.voice_active_${now === 'box' ? box : now}`) : '';
  const autoMeta = now
    ? status(t('settings.voice_active_now', { engine: activeLabel }), 'ok')
    : status(t('settings.voice_now_none'), 'warn');

  // 2. The box's recognizer: what answers now and how fast (Parakeet and Whisper on a GPU are fast, Whisper on the CPU slower), or an
  // Install button directly inside the card when absent
  const boxMeta = voiceAbsent && !voiceInstalling
    ? status(t('settings.voice_not_installed'), 'muted')
    : box
      ? status(t(`settings.voice_box_${box}`), box === 'cpu' ? 'warn' : 'ok')
      : status(t('settings.voice_box_off'), 'muted');
  const boxAction = voiceAbsent
    ? (voiceInstalling
      ? makeBusyBtn((voiceMsg && voiceMsg.text) || t('settings.addon_install_busy'))
      : el('button', {
        type: 'button',
        class: 'sbtn-ghost',
        text: t('settings.addon_install'),
        onClick: (e) => { e.stopPropagation(); addonActionLive('voice', 'install'); },
      }))
    : null;
  const boxExtra = voiceAbsent && voiceAddon ? addonProgress(voiceAddon) : null;

  // 3. On this device: inline status + Download / Try again button
  const deviceMeta = device === 'downloadable' ? null
    : status(t(`settings.voice_device_${device}`), device === 'available' ? 'ok' : (device === 'downloading' || device === 'failed') ? 'warn' : 'muted');
  const deviceAction = (device === 'downloadable' || device === 'failed')
    ? el('button', {
      type: 'button',
      class: 'sbtn-ghost',
      text: t(device === 'failed' ? 'settings.voice_device_retry' : 'settings.voice_device_download'),
      onClick: (e) => {   // inside the tap: the browser downloads only for one
        e.stopPropagation();
        installDevice(lang).then(() => { syncVoiceHint(); renderSettingsBody(); });
        renderSettingsBody();
      },
    })
    : null;

  // 4. Browser's service: privacy note + Revoke button when consented, else status badge
  const cloudMeta = !R
    ? status(t(iosHomeScreenApp() ? 'settings.voice_cloud_not_in_app' : 'settings.voice_cloud_unavailable'), 'muted')
    : status(t(consented ? 'settings.voice_cloud_allowed' : 'settings.voice_cloud_ask'), consented ? 'ok' : 'muted');
  const cloudAction = R && consented
    ? el('button', {
      type: 'button',
      class: 'sbtn-ghost',
      text: t('settings.voice_cloud_revoke'),
      onClick: (e) => { e.stopPropagation(); setCloudConsent(false); syncVoiceHint(); renderSettingsBody(); },
    })
    : null;

  const list = makeChoiceList({
    id: 'voice-engine',
    label: t('settings.voice_browser_group'),
    current: pref,
    choose,
    choices: [
      { id: 'auto', title: t('settings.voice_engine_auto'), meta: autoMeta, desc: t('settings.voice_engine_desc') },
      { id: 'box', usable: Boolean(box) || pref === 'box', title: t('settings.voice_engine_box'), meta: boxMeta, desc: t(voiceAbsent ? 'settings.addon_card_voice_absent' : 'settings.voice_engine_box_desc'), action: boxAction, extra: boxExtra },
      { id: 'device', usable: device !== 'unavailable' || pref === 'device', title: t('settings.voice_device_title', { lang }), meta: deviceMeta, desc: t('settings.voice_device_desc'), action: deviceAction },
      { id: 'cloud', usable: Boolean(R) || pref === 'cloud', title: t('settings.voice_cloud_title'), meta: cloudMeta, desc: t('settings.voice_cloud_desc'), action: cloudAction },
    ],
  });

  return makeGroup(t('settings.voice_browser_group'), makeScopeBadge('browser'), list, { desc: t('settings.voice_browser_group_desc') });
}

// The recognizer of the box: Whisper (its model chosen in the next row) or Parakeet (voice.stt.model parakeet-v3, box/docs/voice.md). Back
// from Parakeet, Whisper gets the model the box runs now when that is a Whisper one, else auto.
const PARAKEET = 'parakeet-v3';
function renderVoiceRecognizerRow(parakeet) {
  const key = 'voice.stt.model';
  const live = currentHostField('voice', key).value;
  return makeSettingRow({
    title: t('settings.voice_recognizer_title'),
    titleId: 's-seg-voice-recognizer',
    keyBadge: key,
    badge: makeHostFieldBadge('voice', key),
    desc: t(parakeet ? 'settings.voice_recognizer_parakeet_desc' : 'settings.voice_recognizer_whisper_desc'),
    control: makeChoice('s-seg-voice-recognizer', [
      { id: 'whisper', label: t('settings.voice_recognizer_whisper') },
      { id: 'parakeet', label: t('settings.voice_recognizer_parakeet') },
    ], parakeet ? 'parakeet' : 'whisper', (id) => {
      applyHostSetting('voice', key, id === 'parakeet' ? PARAKEET : (live && live !== PARAKEET ? live : 'auto'));
      renderSettingsBody();
    }),
  });
}

export function renderVoiceSection() {
  if (!state.boxConfig) return renderLoadingOrError();
  const frag = document.createDocumentFragment();
  frag.appendChild(renderBrowserVoice());
  frag.appendChild(makeGroup(t('settings.mic_check_group'), makeScopeBadge('browser'), renderMicCheck()));

  const voiceAddon = state.boxConfig && Array.isArray(state.boxConfig.addons)
    ? state.boxConfig.addons.find((x) => x.name === 'voice') : null;
  const working = state.installingAddons.has('voice');
  const msg = state.addonMessages.get('voice');
  const failed = msg && msg.tone === 'warn' && msg.title && !working;

  if (addonAbsent('voice')) {
    if (failed) frag.appendChild(el('pre', { class: 'code-box addon-error', text: msg.title }));
    frag.appendChild(renderAddonPreview('settings.voice_preview'));
    return frag;
  }

  const rows = [];
  if (voiceAddon) {
    rows.push(addonRow(voiceAddon, { statusDot: state.voiceAddonAvailable ? 'done' : 'off', statusText: t(state.voiceAddonAvailable ? 'settings.voice_online' : 'settings.voice_offline') }));
    if (failed) rows.push(el('pre', { class: 'code-box addon-error', text: msg.title }));
  }

  // The recognizer first (Whisper or Parakeet, both one key: voice.stt.model), then Whisper's model only when it is Whisper
  const parakeet = effectiveHostValue('voice', 'voice.stt.model') === PARAKEET;
  rows.push(renderVoiceRecognizerRow(parakeet));
  if (!parakeet) {
    rows.push(makeHostSelectRow('voice', 'voice.stt.model', {
      title: t('settings.field_voice_model_title'),
      desc: t('settings.field_voice_model_desc'),
      options: [
        { value: 'auto', label: t('settings.voice_whisper_auto_short') },
        { value: 'tiny', label: t('settings.whisper_tiny') },
        { value: 'base', label: 'base' },
        { value: 'small', label: t('settings.whisper_small') },
        { value: 'medium', label: 'medium' },
        { value: 'large-v3-turbo-q5_0', label: 'large-v3-turbo-q5_0' },
        { value: 'large-v3-turbo', label: 'large-v3-turbo' },
        { value: 'large-v3', label: t('settings.whisper_large') },
      ],
    }));
  }
  rows.push(
    makeHostInputRow('voice', 'voice.language', {
      title: t('settings.field_voice_language_title'),
      desc: t('settings.field_voice_language_desc'),
      placeholder: 'auto',
    }),
    makeHostInputRow('voice', 'voice.stt.vocabulary', {
      title: t('settings.field_voice_vocabulary_title'),
      desc: t('settings.field_voice_vocabulary_desc'),
      placeholder: 'SwarmBox, herdr, Sysop, Podman',
      wide: true,
      single: true,
    }),
  );
  rows.push(makeHostSelectRow('voice', 'voice.stt.device', {
    title: t('settings.field_voice_device_title'),
    desc: t('settings.field_voice_device_desc'),
    options: ['auto', 'gpu', 'cpu'].map((value) => ({ value, label: t(`settings.device_${value}`) })),
  }));
  frag.appendChild(makeGroup(t('settings.voice_box_title'), null, el('div', { class: 's-card' }, rows), { desc: t('settings.voice_box_desc') }));
  return frag;
}

// The install of an addon, on the page of what it does: a coding agent in Agents (a list), local-models, sysop and voice on their own
// page (a card at the top, renderAddonCard), any other addon under System (a list). Install, update and remove (the install only:
// logins and settings stay). How an addon gets a new version (`update`): `self`, its own updater; `latest`, Update installs the
// newest release again; `image`, pinned, the version comes with the box's image and the box start brings it (swarmbox addon update,
// its downloaded data kept), so Update shows only when that has not happened yet.
const ADDON_ACTION_TEXT = {
  install: { busy: t('settings.addon_install_busy'), done: t('settings.addon_install_done'), failed: t('settings.addon_install_failed') },
  update: { busy: t('settings.addon_update_busy'), done: t('settings.addon_update_done'), failed: t('settings.addon_update_failed') },
  remove: { busy: t('settings.addon_remove_busy'), done: t('settings.addon_remove_done'), failed: t('settings.addon_remove_failed') },
};
const ADDON_SECTION = { 'local-models': 'models', voice: 'voice', sysop: 'sysop', t3: 't3' };
const ADDON_PAGES = new Set(['agents', 'models', 'sysop', 'voice', 't3', 'system']);   // the pages that show the install of an addon
const addonRemoveArmed = new Map();   // name -> timer: Remove asks for a second click before it runs

// The action runs as a job in the box (jobs.js): an install that downloads gigabytes takes minutes, and the row shows the last line
// the installer wrote until it ends.
export async function addonActionLive(name, action) {
  if (state.installingAddons.has(name)) return;
  const text = ADDON_ACTION_TEXT[action];
  state.installingAddons.add(name);
  state.addonMessages.set(name, { tone: '', text: text.busy, action });
  renderSettingsBody();
  let job = null;
  try {
    const s = await startJob('addons', action, name);
    if (s.job) job = s.job;
    else state.addonMessages.set(name, { tone: 'warn', text: errorText(s.error, text.failed), title: s.error.message || '' });
  } catch (err) {
    state.addonMessages.set(name, { tone: 'warn', text: err.message || t('settings.network_error') });
  }
  state.installingAddons.delete(name);
  if (job) await followAddonJob(name, job);
  else renderSettingsBody();
}

const renderIfShown = (section) => { if (state.settingsOpen && state.settingsSection === section) renderSettingsBody(); };

async function followAddonJob(name, job) {
  if (state.installingAddons.has(name)) return;
  const action = kindOf(job)[1];
  const text = ADDON_ACTION_TEXT[action] || ADDON_ACTION_TEXT.install;
  state.installingAddons.add(name);
  state.addonMessages.set(name, { tone: '', text: text.busy, progress: lineOf(job), action });
  renderSettingsBody();
  const end = await followJob(job, (j) => {
    const before = state.addonMessages.get(name);
    state.addonMessages.set(name, { tone: '', text: text.busy, progress: lineOf(j), action });
    if (!(state.settingsOpen && ADDON_PAGES.has(state.settingsSection))) return;
    // a new line changes only its own text: the page is drawn again when the job's first line shows, or it ends
    const nodes = before && before.progress && lineOf(j) ? document.querySelectorAll(`[data-addon-progress="${name}"]`) : [];
    if (nodes.length && j.state === 'running') for (const n of nodes) { n.textContent = lineOf(j); n.title = lineOf(j); }
    else renderSettingsBody();
  });
  if (end.state === 'done') {
    await loadBoxConfig(true);
    state.addonMessages.set(name, { tone: 'ok', text: text.done });
  } else {
    state.addonMessages.set(name, { tone: 'warn', text: errorText(problemOf(end), text.failed), title: problemOf(end).message, failed: text.failed });
  }
  state.installingAddons.delete(name);
  renderSettingsBody();
  // what the addon brings may have changed (the voice, a service): its page asks again
  if (typeof window !== 'undefined' && typeof window.dispatchEvent === 'function' && typeof CustomEvent === 'function') {
    window.dispatchEvent(new CustomEvent('swarmbox:addon-job-end', { detail: { name, state: end.state } }));
  }
}

// resumeJobs(): follow what still runs in the box (Settings opened again, the page reloaded during an install)
async function resumeJobs() {
  for (const job of await runningJobs()) {
    const [group] = kindOf(job);
    if (group === 'addons') followAddonJob(job.target, job);
    else if (group === 'packages') followPackagesJob(job);
    else if (group === 'stacks' && !state.stacksBusy && !state.stacksProjectBusy) followStackJob(job);
    else if (group === 'models') followModelJob(job);
    else if (group === 'containers') followContainersJob(job);
    else if (group === 'storage') followStorageJob(job);
    else if (group === 'box' && !state.boxBusy) followBoxJob(job);
  }
}

// armAddonRemove(name, after): the first click arms Remove, the second runs it (then `after`, when given)
export function armAddonRemove(name, after = null) {
  if (addonRemoveArmed.has(name)) {
    clearTimeout(addonRemoveArmed.get(name));
    addonRemoveArmed.delete(name);
    addonActionLive(name, 'remove').then(() => { if (after) after(); });
    return;
  }
  addonRemoveArmed.set(name, setTimeout(() => { addonRemoveArmed.delete(name); renderSettingsBody(); }, 4000));
  renderSettingsBody();
}

// addonInstalled(name): the config of the box says the addon is installed
export function addonInstalled(name) {
  const addons = state.boxConfig && Array.isArray(state.boxConfig.addons) ? state.boxConfig.addons : [];
  return addons.some((a) => a.name === name && a.installed);
}

// addonAbsent(name): the image has the addon but it is not installed: its page shows what installing it brings, no controls that do nothing
function addonAbsent(name) {
  const addons = state.boxConfig && Array.isArray(state.boxConfig.addons) ? state.boxConfig.addons : [];
  return addons.some((a) => a.name === name && !a.installed);
}

// addonGroup(card, installed): the install card of a page's addon, as the first group of the page; what removing it keeps is said only when it is there
export function addonGroup(card, installed = true) {
  return makeGroup(t('settings.addon_group'), null, card, { desc: installed ? t('settings.addon_group_desc') : '' });
}

// renderAddonPreview(key): under the install card of an addon that is not installed, the settings it would bring, read-only
export function renderAddonPreview(key) {
  return makeGroup(t('settings.addon_preview_title'), null, el('div', { class: 's-note addon-preview', text: t(key) }));
}

// addonDescription(a): what the addon is, in the page's language for the addons of the image, else its addon.conf DESCRIPTION
function addonDescription(a) {
  const key = `settings.addon_desc_${a.name.replace(/-/g, '_')}`;
  return has(key) ? t(key) : a.description;
}

// addonParts(a, { onPage, after }): the badges (beside the name, in .s-row-meta), how it updates (after its description) and the buttons (alone
// in .addon-actions). Only the addon of a page has a main one (Install, Update now): in a list they would be a column of them.
function addonParts(a, { onPage = false, after = null } = {}) {
  const busy = state.installingAddons.has(a.name);
  const msg = state.addonMessages.get(a.name);
  const run = async (action) => { await addonActionLive(a.name, action); if (after) after(); };
  const meta = [];
  let updates = null;
  const actionsOut = [];
  if (a.level === 'user') meta.push(el('span', { class: 's-badge muted', text: t('settings.addon_user') }));
  if (msg && msg.text && !busy) {
    // on the page the card shows the installer's last lines under it: the badge only says what failed
    const text = onPage && msg.failed ? msg.failed : msg.text;
    meta.push(el('span', { class: `s-badge addon-badge ${msg.tone || 'muted'}`, text, title: msg.title || text, role: 'status', 'aria-live': 'polite' }));
  }
  if (busy) {
    actionsOut.push(makeBusyBtn((msg && msg.text) || t('settings.working')));
    return { meta, actions: actionsOut };
  }
  if (!a.installed) {
    if (onPage && !meta.length) meta.push(el('span', { class: 's-badge muted', text: t('settings.voice_not_installed') }));
    actionsOut.push(el('button', { type: 'button', class: onPage ? 'sbtn-primary' : 'sbtn-ghost', text: t('settings.addon_install'), onClick: () => run('install') }));
    return { meta, actions: actionsOut };
  }
  if (a.agent && state.agentAuth && Array.isArray(state.agentAuth.agents)) {
    const regAg = (state.agentReg && Array.isArray(state.agentReg.list))
      ? agentOfAddon(a.name) : null;
    const aid = (regAg && regAg.id) || a.name;
    const auth = state.agentAuth.agents.find((x) => x.id === aid);
    if (auth) {
      if (auth.connected) {
        meta.push(el('span', { class: 's-badge ok', text: t('auth.connected') }));
        if (auth.via !== 'env') {
          actionsOut.push(el('button', {
            type: 'button', class: 'sbtn-ghost', text: t('auth.btn_reconnect'),
            onClick: () => { if (typeof actions.openAgentConnect === 'function') actions.openAgentConnect(aid); },
          }));
          actionsOut.push(el('button', {
            type: 'button', class: 'sbtn-ghost s-quiet', text: t('auth.btn_disconnect'),
            onClick: () => { if (typeof actions.disconnectAgentAuth === 'function') actions.disconnectAgentAuth(aid); },
          }));
        }
      } else {
        meta.push(el('span', { class: 's-badge warn', text: t('auth.not_connected') }));
        actionsOut.push(el('button', {
          type: 'button', class: 'sbtn-ghost', text: t('auth.btn_connect'),
          onClick: () => { if (typeof actions.openAgentConnect === 'function') actions.openAgentConnect(aid); },
        }));
      }
    }
  }
  if (!onPage && ADDON_SECTION[a.name]) {
    actionsOut.push(el('button', {
      type: 'button', class: 'sbtn-ghost', text: t('settings.addon_settings'), onClick: () => openSettings(ADDON_SECTION[a.name]),
    }));
  }
  if (a.update_available) {
    meta.push(el('span', {
      class: 's-badge warn',
      text: t('settings.addon_update_pending', { from: a.version, to: a.image_version }),
      title: t('settings.addon_update_pending_title'),
    }));
  } else {
    meta.push(el('span', {
      class: 's-badge muted',
      text: a.version || t('settings.addon_installed'),
      title: a.follows_newest ? t('settings.addon_installed_latest') : (a.location === 'image' ? t('settings.addon_in_image') : null),
    }));
    const how = a.update === 'self' ? 'auto_update' : a.update === 'latest' && a.updates_itself ? 'auto_update_box' : a.update === 'image' ? 'follows_box' : '';
    if (how) updates = el('span', { text: t(how === 'follows_box' ? 'settings.addon_follows_box' : 'settings.addon_auto_update'), title: t(`settings.addon_${how}_title`) });
  }
  if (a.can_update) {
    actionsOut.push(el('button', {
      type: 'button',
      class: onPage && a.update_available ? 'sbtn-primary' : 'sbtn-ghost',
      text: a.update_available ? t('settings.addon_update_now') : t('settings.addon_update'),
      title: a.update_available ? t('settings.addon_update_to', { version: a.image_version }) : t('settings.addon_update_again'),
      onClick: () => run('update'),
    }));
  }
  if (a.can_remove) {
    const armed = addonRemoveArmed.has(a.name);
    actionsOut.push(el('button', {
      type: 'button',
      class: armed ? 'sbtn-ghost sbtn-danger' : 'sbtn-ghost s-quiet',
      text: armed ? t('settings.confirm') : t('settings.addon_remove'),
      title: t(onPage ? 'settings.addon_remove_page_title' : 'settings.addon_remove_title'),
      onClick: () => armAddonRemove(a.name, after),
    }));
  }
  return { meta, updates, actions: actionsOut };
}

function addonProgress(a) {
  const msg = state.addonMessages.get(a.name);
  return state.installingAddons.has(a.name) && msg && msg.progress
    ? el('div', { class: 'addon-desc job-progress', 'data-addon-progress': a.name, text: msg.progress, title: msg.progress }) : null;
}

function renderAddonListCard(addons, emptyKey) {
  const addonList = el('div', { class: 's-card addon-list' });
  if (addons.length === 0) {
    addonList.appendChild(el('div', { class: 'addon-row' }, [
      el('div', { class: 'addon-desc', text: t(emptyKey) }),
    ]));
    return addonList;
  }
  for (const a of addons) {
    const working = state.installingAddons.has(a.name);
    const parts = addonParts(a);
    const agent = a.agent ? agentOfAddon(a.name) : null;
    const name = (agent && agent.label) || a.name;
    const about = addonDescription(a);
    let face = null;
    if (agent) {
      face = el('span', { class: 'addon-face', 'aria-hidden': 'true' });
      face.innerHTML = pixelIconHtml(agent.id);
    }
    addonList.appendChild(el('div', { class: `addon-row${working ? ' is-working' : ''}` }, [
      face,
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [
          el('span', { class: 'addon-name', text: name }),
          parts.meta.length ? el('span', { class: 's-row-meta' }, parts.meta) : null,
        ]),
        about || parts.updates ? el('div', { class: 'addon-desc' }, [about, about && parts.updates ? ' · ' : null, parts.updates]) : null,
        addonProgress(a),
      ]),
      el('div', { class: 'addon-actions' }, parts.actions),
    ]));
  }
  return addonList;
}

// renderAddonCard(name, { after, statusText, statusDot }): the install of the addon of this page, at its top: what it is and its state
// (not installed; installed, its version and how it updates; an update waiting), with Install / Update / Remove. null before the config
// of the box is read, or when the image has no such addon.
export function renderAddonCard(name, options = {}) {
  const a = state.boxConfig && Array.isArray(state.boxConfig.addons) ? state.boxConfig.addons.find((x) => x.name === name) : null;
  if (!a) return null;
  const msg = state.addonMessages.get(name);
  const failed = msg && msg.tone === 'warn' && msg.title && !state.installingAddons.has(name);
  return el('div', { class: 's-card addon-card' }, [
    addonRow(a, options),
    failed ? el('pre', { class: 'code-box addon-error', text: msg.title }) : null,
  ]);
}

function addonRow(a, { after = null, statusText = null, statusDot = null } = {}) {
  const working = state.installingAddons.has(a.name);
  const dot = working ? 'working' : !a.installed ? 'off' : a.update_available ? 'blocked' : (statusDot || 'done');
  const parts = addonParts(a, { onPage: true, after });
  const page = ADDON_SECTION[a.name];
  if (parts.updates) parts.meta.push(el('span', { class: 's-badge muted' }, [parts.updates]));
  return el('div', { class: `addon-row${working ? ' is-working' : ''}` }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title' }, [
        el('span', { class: 'status-dot', 'data-state': dot }),
        el('span', { class: 'addon-name', text: page === 'sysop' ? t('chrome.landmark_sysop') : page ? SECTION_META[page].title : a.name }),
        parts.meta.length ? el('span', { class: 's-row-meta' }, parts.meta) : null,
      ]),
      el('div', { class: 'addon-desc', text: a.installed ? (statusText || addonDescription(a)) : t(`settings.addon_card_${a.name.replace('-', '_')}_absent`) }),
      addonProgress(a),
    ]),
    el('div', { class: 'addon-actions' }, parts.actions),
  ]);
}

export function renderAgentsSection() {
  if (!state.boxConfig) return renderLoadingOrError();
  if (!state.agentAuth && typeof actions.fetchAgentAuth === 'function') {
    actions.fetchAgentAuth().then(() => { if (state.settingsOpen && state.settingsSection === 'agents') renderSettingsBody(); });
  }
  const frag = document.createDocumentFragment();
  const addons = Array.isArray(state.boxConfig.addons) ? state.boxConfig.addons : [];
  const agents = addons.filter((a) => a.agent);
  const here = agents.filter((a) => a.installed);
  const more = agents.filter((a) => !a.installed);
  frag.appendChild(makeGroup(t('settings.agents_group'), null, renderAddonListCard(here, agents.length ? 'settings.agents_none_yet' : 'settings.agents_none'), { desc: t('settings.agents_group_desc') }));
  if (more.length) frag.appendChild(makeGroup(t('settings.agents_more'), null, renderAddonListCard(more, 'settings.agents_none'), { desc: t('settings.agents_more_desc') }));
  return frag;
}

export function renderSystemSection() {
  if (!state.boxConfig) return renderLoadingOrError();
  const frag = document.createDocumentFragment();

  // 0. The box: restart, apply changes, rebuild (settings-box.js)
  frag.appendChild(renderBoxGroup());

  // 1. Addons that have no page of their own (ADDON_SECTION): one of the user's own (a program for the whole box is a package)
  const addons = Array.isArray(state.boxConfig.addons) ? state.boxConfig.addons : [];
  const other = addons.filter((a) => !a.agent && !ADDON_SECTION[a.name]);
  if (other.length) {
    frag.appendChild(makeGroup(
      t('settings.addons_other'),
      el('span', { class: 's-badge muted', text: t('settings.addons_active', { active: other.filter((a) => a.installed).length, total: other.length }) }),
      renderAddonListCard(other, 'settings.addons_none'),
    ));
  }

  // 2. Git SSH public key
  const pubkey = state.boxConfig.public_key || '';
  const copyKeyBtn = pubkey
    ? el('button', {
        type: 'button',
        class: 'sbtn-ghost',
        text: t('settings.ssh_copy_key'),
        onClick: (e) => copyTextWithFeedback(pubkey, e.currentTarget, t('settings.ssh_copy_key')),
      })
    : null;
  const keyCard = el('div', { class: 's-card' }, [
    el('div', { class: 's-block' }, [pubkey ? el('pre', { class: 'code-box is-wrapped', text: pubkey }) : el('div', { class: 's-row-desc', text: t('settings.ssh_no_key') })]),
  ]);
  frag.appendChild(makeGroup(t('settings.ssh_identity'), copyKeyBtn, keyCard, { desc: pubkey ? t('settings.ssh_key_desc') : '' }));

  // 3. Keyboard shortcuts cheat sheet, a card for each kind (closed on a phone, that has no keys)
  const caps = (id) => formatShortcut(id).split(' · ').flatMap((chord, i) => [i ? '·' : null, ...chord.split(/\+(?!$)/).map((k) => el('kbd', { class: 'key', text: k }))]);
  const kbdCards = SHORTCUT_GROUPS.map(([group, titleKey]) => makeAdvanced(t(titleKey), el('div', { class: 's-card' }, SHORTCUTS.filter((sc) => sc.group === group).map((sc) => el('div', { class: 'kbd-row', 'data-shortcut-id': sc.id }, [
    el('span', { text: t(sc.label) }),
    el('span', { class: 'kbd-keys' }, caps(sc.id)),
  ]))), { open: typeof window === 'undefined' || window.innerWidth > 860 }));
  frag.appendChild(makeGroup(t('settings.keyboard_shortcuts'), null, kbdCards, { desc: t('settings.keyboard_shortcuts_desc') }));

  return frag;
}

// ---- Settings > Stacks (box/docs/stacks-design.md) ---------------------------------------------------------------------------------------

const GB = 1 << 30;
const fmtGB = (b) => (typeof b === 'number'
  ? `${(b / GB).toLocaleString(locale(), { minimumFractionDigits: 1, maximumFractionDigits: 1 })} GB`
  : t('settings.unknown'));
// 'devenv, direnv and nix' in the interface language
const listWords = (words) => (typeof Intl.ListFormat === 'function' ? new Intl.ListFormat(locale(), { type: 'conjunction' }).format(words) : words.join(', '));
const homeShort = (p) => String(p || '').replace(/^\/home\/[^/]+(?=\/|$)/, '~');

export async function loadStacks() {
  try {
    state.stacks = await readGroup('stacks');
    state.stacksError = '';
  } catch (err) {
    state.stacksError = err.message || String(err);
  }
  if (state.settingsOpen && state.settingsSection === 'stacks') renderSettingsBody();
}

// A stack action runs as THE job of the stacks (one at a time, of the box or of a project). A click while one runs follows
// that one.
async function startStackJob(action, project, onRefused) {
  try {
    const s = await startJob('stacks', action, project);
    if (s.job) return s.job;
    onRefused({ tone: 'warn', text: errorText(s.error, `HTTP ${s.status}`) });
  } catch (err) {
    onRefused({ tone: 'warn', text: err.message || String(err) });
  }
  return null;
}

async function followStackJob(job) {
  const project = job.target;
  const action = kindOf(job)[1];
  if (project) state.stacksProjectBusy = project;
  else state.stacksBusy = action;
  state.stacksProgress = lineOf(job);
  renderIfShown('stacks');
  const end = await followJob(job, (j) => { state.stacksProgress = lineOf(j); renderIfShown('stacks'); });
  const ok = end.state === 'done';
  if (project) {
    const done = { trust: t('settings.stack_done_trust'), build: t('settings.stack_done_build'), untrust: t('settings.stack_done_untrust'), upgrade: t('settings.stack_done_upgrade') }[action];
    state.stacksProjectMsg.set(project, ok ? { tone: 'ok', text: done } : { tone: 'warn', text: errorText(problemOf(end), t('settings.stacks_failed')) });
    state.stacksProjectBusy = '';
    state.stacksReview = null;
  } else {
    state.stacksMessage = ok ? { tone: 'ok', text: end.message || t('settings.stacks_done') } : { tone: 'warn', text: errorText(problemOf(end), t('settings.stacks_failed')) };
    state.stacksBusy = '';
  }
  state.stacksProgress = '';
  await loadStacks();
}

async function stacksAction(action) {
  if (state.stacksBusy || state.stacksProjectBusy) return;
  state.stacksBusy = action;
  state.stacksMessage = null;
  renderSettingsBody();
  const job = await startStackJob(action, '', (msg) => { state.stacksMessage = msg; });
  state.stacksBusy = '';
  if (job) await followStackJob(job);
  else await loadStacks();
}

const armedButton = makeArming(() => renderIfShown('stacks'));   // Free space, Upgrade, Untrust and Remove folder ask for a second click

// An orphan folder of the worktree root (no worktree any more): deleted, not trusted. Not a job of the stacks: it touches no store.
async function removeOrphanFolder(p) {
  state.stacksProjectBusy = p.path;
  state.stacksProjectMsg.delete(p.path);
  renderSettingsBody();
  try {
    await actGroup('stacks', 'remove_orphan', p.orphan);
    state.stacksMessage = { tone: 'ok', text: t('settings.stack_orphan_removed') };
  } catch (err) {
    state.stacksProjectMsg.set(p.path, { tone: 'warn', text: err.message || String(err) });
  }
  state.stacksProjectBusy = '';
  await loadStacks();
}

async function stackProjectAction(p, action) {
  if (state.stacksProjectBusy || state.stacksBusy) return;
  if (action === 'remove-orphan') return removeOrphanFolder(p);
  state.stacksProjectBusy = p.path;
  state.stacksProjectMsg.delete(p.path);
  renderSettingsBody();
  const job = await startStackJob(action, p.path, (msg) => { state.stacksProjectMsg.set(p.path, msg); });
  state.stacksProjectBusy = '';
  if (job) await followStackJob(job);
  else { state.stacksReview = null; await loadStacks(); }
}

async function openStackReview(projectPath) {
  try {
    state.stacksReview = await readGroup('stacks', { view: 'review', query: { project: projectPath } });
  } catch (err) {
    state.stacksProjectMsg.set(projectPath, { tone: 'warn', text: err.message || String(err) });
  }
  renderSettingsBody();
}

// What trusting a project runs: its environment files, whole, before the one button that allows and builds them.
function renderStackReview(review) {
  const p = review.project;
  const declared = [p.recipe ? t('settings.stack_recipe', { recipe: p.recipe }) : null,
    p.packages && p.packages.length ? t('settings.stack_packages', { packages: p.packages.join(', ') }) : null,
    p.android ? 'Android SDK' : null].filter(Boolean).join(' · ');
  return el('div', { class: 's-block stack-review' }, [
    el('div', { class: 's-row-desc', text: [t('settings.stack_review_desc'), declared ? t('settings.stack_review_declares', { declared }) : ''].filter(Boolean).join(' ') }),
    ...review.files.map((f) => el('div', { class: 'stack-review-file' }, [
      el('div', { class: 's-row-title', text: f.truncated ? t('settings.stack_review_truncated', { name: f.name }) : f.name }),
      el('pre', { class: 'code-box', text: f.text }),
    ])),
    el('div', { class: 'addon-actions' }, [
      el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.cancel'), onClick: () => { state.stacksReview = null; renderSettingsBody(); } }),
      el('button', { type: 'button', class: 'sbtn-primary', text: t('settings.stack_trust_build'), onClick: () => stackProjectAction(p, 'trust') }),
    ]),
  ]);
}

export function renderStacksSection() {
  const st = state.stacks;
  if (!st) {
    if (state.stacksError) return makeUnread(t('settings.stacks_error'), state.stacksError, () => loadStacks());
    return makeSkeleton(t('settings.stacks_loading'), [1, 3]);
  }
  if (st.available === false) return makeEmptyCard({ title: t('settings.box_too_old'), desc: t('settings.stacks_unavailable') });
  const frag = document.createDocumentFragment();
  const busy = state.stacksBusy;
  const ready = st.state === 'ready';
  const [tone, label] = { ready: ['ok', t('settings.stack_state_ready')], 'not-set-up': ['muted', t('settings.stack_state_not_set_up')], problems: ['warn', t('settings.stack_state_problems')] }[st.state] || ['muted', st.state];

  // 1. The environment: the programs, or how to start; the problems doctor found, each with its fix
  const env = el('div', { class: 's-card' });
  env.appendChild(st.state === 'not-set-up'
    ? makeEmpty({
      title: t('settings.stack_not_set_up_title'),
      desc: (busy === 'setup' && state.stacksProgress) || t('settings.stack_not_set_up_desc'),
      action: busy === 'setup'
        ? makeBusyBtn(t('settings.stack_setting_up'), 'sbtn-primary')
        : el('button', { type: 'button', class: 'sbtn-primary', text: t('settings.stack_set_up'), disabled: busy ? 'disabled' : null, onClick: () => stacksAction('setup') }),
    })
    : el('div', { class: 's-row' }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title', text: `Nix ${st.nix || '?'}` }),
        el('div', { class: 's-row-desc', text: t('settings.stack_programs_desc', { programs: listWords((st.programs || 'devenv direnv').split(/\s+/).filter(Boolean)) }) }),
      ]),
      el('span', { class: `s-badge ${tone}`, text: label }),
    ]));
  for (const p of Array.isArray(st.problems) ? st.problems : []) {
    env.appendChild(el('div', { class: 's-row' }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title', text: p.check }),
        el('div', { class: 's-row-desc', text: p.detail }),
        p.fix ? el('div', { class: 's-row-desc', text: t('settings.stack_fix', { fix: p.fix }) }) : null,
      ]),
      el('span', { class: 's-badge warn', text: t('settings.stack_fail') }),
    ]));
  }
  env.appendChild(el('div', { class: 's-row' }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title', text: t('settings.stack_android_title') }),
      el('div', { class: 's-row-desc', text: st.kvm ? t('settings.stack_kvm_ok') : t('settings.stack_kvm_missing') }),
    ]),
    el('span', { class: `s-badge ${st.kvm ? 'ok' : 'muted'}`, text: st.kvm ? t('settings.stack_kvm_available') : t('settings.stack_no_kvm') }),
  ]));
  frag.appendChild(makeGroup(t('settings.stack_environment'), null, env, { desc: t('settings.stack_environment_desc') }));

  // 2. The store: what it takes, what is free, and freeing what no project uses
  if (st.state !== 'not-set-up') {
    const freeing = busy === 'gc';
    const store = el('div', { class: 's-card' }, [
      el('div', { class: 's-block' }, [
        el('div', { class: 's-big' }, [fmtGB(st.store && st.store.used), el('small', { text: t('settings.stack_store_free', { size: fmtGB(st.store && st.store.free) }) })]),
      ]),
      el('div', { class: `s-row${freeing ? ' is-working' : ''}` }, [
        el('div', { class: 's-row-info' }, [
          el('div', { class: 's-row-title', text: t('settings.stack_free_title') }),
          makeRowWords(t('settings.stack_free_desc'), freeing && state.stacksProgress),
        ]),
        freeing
          ? makeBusyBtn(t('settings.stack_freeing'))
          : armedButton('gc', t('settings.stack_free_space'), () => stacksAction('gc'), { title: t('settings.stack_free_space_title'), disabled: Boolean(busy) || !ready }),
      ]),
      busy ? null : makeOutcome(state.stacksMessage),
    ]);
    frag.appendChild(makeGroup(t('settings.stack_store'), null, store, { desc: t('settings.stack_store_desc') }));
  } else if (!busy && state.stacksMessage) env.appendChild(makeOutcome(state.stacksMessage));

  // 3. The projects: those direnv allows and the parts of the known repositories and worktrees. Trusting one runs its code, so its
  // environment files are shown whole before the one button that allows and builds them.
  const projects = Array.isArray(st.projects) ? st.projects : [];
  const list = el('div', { class: 's-card' });
  if (!projects.length) {
    list.appendChild(makeEmpty({ title: t('settings.stack_no_project'), desc: t(st.state === 'not-set-up' ? 'settings.stack_no_project_first' : 'settings.stack_no_project_hint') }));
  }
  for (const p of projects) {
    // like the New agent picker: `swarmbox › mobile` and where it is (a worktree, else its branch); the full path in the tooltip
    const label = p.repo ? (p.part ? `${p.repo} › ${p.part}` : p.repo) : homeShort(p.path);
    const where = p.worktree || p.branch || '';
    const whereTip = p.worktree
      ? t('settings.stack_where_worktree', { worktree: p.worktree, branch: p.branch || '?', path: homeShort(p.path) })
      : t('settings.stack_where_branch', { branch: p.branch || '?', path: homeShort(p.path) });
    const running = state.stacksProjectBusy === p.path;
    const msg = state.stacksProjectMsg.get(p.path);
    const metaBadges = [];
    const actionsEl = [];
    const ask = (action, words, opts) => armedButton(`${action}:${p.path}`, words, () => stackProjectAction(p, action), opts);
    if (running) {
      actionsEl.push(makeBusyBtn(t('settings.working')));
    } else if (p.orphan) {
      // what a removed worktree left (swarmbox-worktree scan): nothing to trust, only a folder to delete
      metaBadges.push(el('span', { class: 's-badge warn', text: t('settings.stack_orphan'), title: t('settings.stack_orphan_title', { folder: homeShort(p.orphan) }) }));
      actionsEl.push(ask('remove-orphan', t('settings.stack_remove_orphan'), { title: t('settings.stack_orphan_title', { folder: homeShort(p.orphan) }) }));
    } else if (!p.trusted) {
      metaBadges.push(el('span', { class: 's-badge warn', text: t('settings.stack_not_trusted') }));
      actionsEl.push(el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.stack_review_trust'), onClick: () => openStackReview(p.path) }));
    } else {
      metaBadges.push(el('span', { class: 's-badge ok', text: t(p.built ? 'settings.stack_built' : 'settings.stack_trusted') }));
      if (!p.built) actionsEl.push(el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.stack_build'), title: t('settings.stack_build_title'), onClick: () => stackProjectAction(p, 'build') }));
      // an .envrc of an older swarmbox-stack: replaced in place (only when it is exactly an older template); then it is yours to commit
      if (p.envrc === 'outdated') actionsEl.push(ask('upgrade', t('settings.stack_upgrade_envrc'), {
        confirm: p.agent_active ? t('settings.stack_confirm_agent_active') : null,
        title: [t('settings.stack_upgrade_title', { version: p.envrc_version }),
          !p.agent_active ? ''
            : p.worktree ? t('settings.stack_upgrade_agent_worktree', { worktree: p.worktree }) : t('settings.stack_upgrade_agent_checkout')]
          .filter(Boolean).join(' '),
      }));
      actionsEl.push(ask('untrust', t('settings.stack_untrust'), { title: t('settings.stack_untrust_title'), cls: 'sbtn-ghost s-quiet' }));
    }
    const row = el('div', { class: `s-row${running ? ' is-working' : ''}`, title: homeShort(p.path) }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [
          el('span', { text: label }),
          where ? el('span', { class: 'proj-branch-pill', text: where, title: whereTip, style: { maxWidth: 'none' } }) : null,
          metaBadges.length ? el('span', { class: 's-row-meta' }, metaBadges) : null,
        ]),
        el('div', {
          class: running && state.stacksProgress ? 's-row-desc job-progress' : 's-row-desc',
          'data-tone': !running && msg ? msg.tone : null,
          text: running && state.stacksProgress ? state.stacksProgress : msg ? msg.text : p.orphan ? t('settings.stack_orphan_desc') : (p.recipe || (p.packages && p.packages.length ? p.packages.join(', ') : t('settings.stack_custom_env'))),
        }),
      ]),
      el('div', { class: 'addon-actions' }, actionsEl),
    ]);
    list.appendChild(row);
    if (state.stacksReview && state.stacksReview.project.path === p.path) list.appendChild(renderStackReview(state.stacksReview));
  }
  frag.appendChild(makeGroup(t('settings.stack_projects'), null, list, { desc: t('settings.stack_projects_desc') }));
  return frag;
}

// The top of a page: the sign of its entry in the nav, its name (the dialog's own title says it to a screen reader) and what it is for
function renderPageHead(meta) {
  const tile = el('span', { class: 'win-ico', 'aria-hidden': 'true' });
  const sign = dom.settingsNavEl && dom.settingsNavEl.querySelector(`.snav-item[data-section="${state.settingsSection}"] svg`);
  if (sign && typeof sign.cloneNode === 'function') tile.append(sign.cloneNode(true));
  return el('div', { class: 'settings-big' }, [tile, el('div', {}, [
    el('div', { class: 'settings-big-name', 'aria-hidden': 'true', text: meta.title }),
    el('div', { class: 'settings-big-sub', text: meta.sub }),
  ])]);
}

export function renderSettingsBody() {
  if (!dom.settingsBodyEl) return;
  const meta = SECTION_META[state.settingsSection] || SECTION_META.appearance;
  if (dom.settingsTitleEl) dom.settingsTitleEl.textContent = meta.title;
  if (dom.settingsNavEl) {
    dom.settingsNavEl.querySelectorAll('.snav-item').forEach((btn) => {
      const isActive = btn.dataset.section === state.settingsSection;
      btn.classList.toggle('active', isActive);
      if (isActive) btn.setAttribute('aria-current', 'page');
      else btn.removeAttribute('aria-current');
    });
    revealActiveNavChip();
  }
  // a redraw keeps the focus where it was: the control with the same id gets it back, a text field its caret and selection too
  const active = document.activeElement;
  const keep = active && active.id && dom.settingsBodyEl.contains(active) ? { id: active.id, start: null, end: null, dir: null } : null;
  if (keep) { try { keep.start = active.selectionStart; keep.end = active.selectionEnd; keep.dir = active.selectionDirection; } catch (_) {} }
  dom.settingsBodyEl.innerHTML = '';
  dom.settingsBodyEl.appendChild(renderPageHead(meta));
  renderSectionInto();
  if (keep) {
    const again = document.getElementById(keep.id);
    if (again && dom.settingsBodyEl.contains(again) && !again.disabled) {
      again.focus({ preventScroll: true });
      if (typeof keep.start === 'number' && typeof again.setSelectionRange === 'function') {
        try { again.setSelectionRange(keep.start, keep.end, keep.dir || 'none'); } catch (_) {}
      }
    }
  }
  syncHostBar();
  revealFound();
}

// A setting picked in the search: its section opens, and its row comes into view, marked for a moment. A redraw in that
// moment (the config read as Settings opens) finds it again.
let found = null;   // { title, until, seen }
function revealFound() {
  if (!found || Date.now() > found.until) { found = null; return; }
  const name = [...dom.settingsBodyEl.querySelectorAll('.s-row-name')].find((n) => n.textContent === found.title);
  const row = name && name.closest('.s-row, .s-choice-card');
  if (!row) return;
  const more = row.closest('details');
  if (more) more.open = true;
  row.classList.add('is-found');
  if (!found.seen) scrollWithin(dom.settingsBodyEl, row);
  found.seen = true;
}

function initSettingsFind() {
  const field = document.getElementById('settings-find');
  const out = document.getElementById('settings-found');
  const list = dom.settingsNavEl && dom.settingsNavEl.querySelector('.settings-nav-list');
  if (!field || !out || !list) return;
  const draw = () => {
    const q = field.value.trim();
    list.hidden = Boolean(q);
    out.hidden = !q;
    out.textContent = '';
    if (!q) return;
    const hits = findSettings(q, SECTION_META);
    if (!hits.length) out.appendChild(el('div', { class: 'settings-found-none', role: 'status', text: t('settings.find_none') }));
    for (const h of hits) {
      out.appendChild(el('button', {
        type: 'button',
        class: 'snav-item',
        onClick: () => {
          found = h.title ? { title: h.title, until: Date.now() + 2500, seen: false } : null;
          field.value = '';
          draw();
          openSettings(h.section);
        },
      }, [el('span', { class: 'settings-found-name', text: h.title || SECTION_META[h.section].title }), h.title ? el('small', { text: SECTION_META[h.section].title }) : null]));
    }
  };
  field.addEventListener('input', draw);
  field.addEventListener('keydown', (e) => {
    const first = out.querySelector('button');
    if (e.key === 'Escape' && field.value) { e.preventDefault(); e.stopPropagation(); field.value = ''; draw(); }
    else if (e.key === 'Enter' && first) { e.preventDefault(); first.click(); }
    else if (e.key === 'ArrowDown' && first) { e.preventDefault(); first.focus(); }
  });
}

function renderSectionInto() {
  if (state.settingsSection === 'appearance') dom.settingsBodyEl.appendChild(renderAppearanceSection());
  else if (state.settingsSection === 'box') dom.settingsBodyEl.appendChild(renderBoxSection());
  else if (state.settingsSection === 'agents') dom.settingsBodyEl.appendChild(renderAgentsSection());
  else if (state.settingsSection === 'mcp') dom.settingsBodyEl.appendChild(renderMcpSection());
  else if (state.settingsSection === 'browser') dom.settingsBodyEl.appendChild(renderBrowserSection());
  else if (state.settingsSection === 'sysop') dom.settingsBodyEl.appendChild(renderSysopSection());
  else if (state.settingsSection === 'voice') dom.settingsBodyEl.appendChild(renderVoiceSection());
  else if (state.settingsSection === 't3') dom.settingsBodyEl.appendChild(renderT3Section());
  else if (state.settingsSection === 'stacks') dom.settingsBodyEl.appendChild(renderStacksSection());
  else if (state.settingsSection === 'packages') dom.settingsBodyEl.appendChild(renderPackagesSection());
  else if (state.settingsSection === 'containers') dom.settingsBodyEl.appendChild(renderContainersSection());
  else if (state.settingsSection === 'devices') dom.settingsBodyEl.appendChild(renderDevicesSection());
  else if (state.settingsSection === 'storage') dom.settingsBodyEl.appendChild(renderStorageSection());
  else if (state.settingsSection === 'models') dom.settingsBodyEl.appendChild(renderModelsSection());
  else dom.settingsBodyEl.appendChild(renderSystemSection());
}

let mobileView = 'index';
function syncMobileView() {
  const dlg = dom.settingsDialogEl || (typeof document !== 'undefined' ? document.getElementById('settings-dialog') : null);
  if (dlg && dlg.dataset) dlg.dataset.mobileView = mobileView;
}

export function openSettings(section = null) {
  if (section && SECTION_META[section]) state.settingsSection = section;
  if (dom.appEl && dom.appEl.dataset.mobileSysop === '1') {
    if (typeof actions.setMobileSysop === 'function') actions.setMobileSysop(false);
  }
  const wasOpen = state.settingsOpen;
  if (!wasOpen) advOpenState.clear();
  const isMobile = typeof window !== 'undefined' && window.innerWidth <= 860;
  mobileView = isMobile && !section ? 'index' : 'section';
  syncMobileView();
  state.settingsOpen = true;
  dom.settingsOverlayEl.classList.add('open');
  markSettingsButtons(true);
  // what an action said last time is not news now: the rows show the state of the box again (a failed request no longer sticks)
  for (const name of [...state.addonMessages.keys()]) if (!state.installingAddons.has(name)) state.addonMessages.delete(name);
  renderSettingsBody();
  loadBoxConfig(true);
  if (state.settingsSection === 'stacks') loadStacks();
  if (state.settingsSection === 'packages') loadPackages();
  if (state.settingsSection === 'containers') loadContainers();
  if (state.settingsSection === 'storage') loadStorage();
  if (state.settingsSection === 'devices') loadDevices();
  if (state.settingsSection === 't3') loadT3();
  if (state.settingsSection === 'models') loadModels();
  if (state.settingsSection === 'system') loadBox(true);
  if (state.settingsSection === 'mcp') loadMcp();
  if (state.settingsSection === 'browser') loadBrowser();
  resumeJobs();
  // the focus goes to the section's own entry of the nav (or the mobile Back button when drilling straight into a section)
  const current = () => {
    if (isMobile && mobileView === 'section') {
      const back = typeof document !== 'undefined' && document.getElementById('btn-settings-back');
      if (back) return back;
    }
    return dom.settingsOverlayEl.querySelector(`.snav-item[data-section="${state.settingsSection}"]`);
  };
  openDialog(dom.settingsOverlayEl, { initial: wasOpen && !section ? null : current });
}

export function closeSettings() {
  if (!state.settingsOpen) return;
  state.settingsOpen = false;
  dom.settingsOverlayEl.classList.remove('open');
  markSettingsButtons(false);
  // focus back to the opener (or the terminal), then inert, and hidden once the 200 ms fade and slide are over
  closeDialog(dom.settingsOverlayEl, { hideAfter: 240 });
}

// The toolbar's Settings buttons are .active while the dialog is open, as the panels' are.
function markSettingsButtons(on) {
  for (const b of document.querySelectorAll('[data-open-settings]')) b.classList.toggle('active', on);
}

export function toggleSettings() {
  if (state.settingsOpen) closeSettings();
  else openSettings();
}

// The status bar's hint: the most used shortcuts of app/shortcuts.js, as many whole ones as fit (the last ones go first), then a
// link to the full list in Settings › System.
export function renderShortcutHint(box) {
  if (!box) return;
  box.textContent = '';
  const items = SHORTCUTS.filter((sc) => sc.hint).map((sc, i) => el('span', {
    class: 'sb-hint',
    text: `${i ? ' · ' : ''}${formatShortcut(sc.id)} ${t(sc.hint)}`,
  }));
  const all = el('button', {
    type: 'button',
    class: 'sb-all-shortcuts',
    text: t('page.shortcuts_all'),
    title: t('page.shortcuts_all_title'),
    onClick: () => openSettings('system'),
  });
  for (const item of items) box.appendChild(item);
  box.appendChild(all);
  const fit = () => {
    for (const item of items) item.hidden = false;
    for (let i = items.length - 1; i >= 0 && box.scrollWidth > box.clientWidth; i -= 1) items[i].hidden = true;
  };
  fit();
  // the room changes with the window and with the summary beside it; a fit ends at the same width, so it does not loop
  if (typeof ResizeObserver === 'function') {
    const ro = new ResizeObserver(fit);
    ro.observe(box);
    if (box.parentElement) ro.observe(box.parentElement);
  } else {
    window.addEventListener('resize', fit);
  }
  if (document.fonts && document.fonts.ready) document.fonts.ready.then(fit, () => {});
}

// The keys printed in the static markup (data-shortcut="<id>"), as this platform prints them.
function applyShortcutLabels(root) {
  for (const node of root.querySelectorAll('[data-shortcut]')) {
    const keys = formatShortcut(node.dataset.shortcut);
    node.textContent = node.dataset.first ? keys.split(' · ')[0] : keys; // where there is room for one of its keys
  }
}

export function initSettings() {
  applyShortcutLabels(document);
  renderShortcutHint(document.getElementById('statusbar-shortcuts'));
  const btnAbout = document.getElementById('btn-about');
  if (btnAbout) btnAbout.addEventListener('click', () => { openAboutPopover(); });
  if (dom.settingsVersionEl) dom.settingsVersionEl.addEventListener('click', () => { openAboutPopover(); });
  const btnSettingsClose = document.getElementById('btn-settings-close');
  const btnSettingsNavClose = document.getElementById('btn-settings-nav-close');
  const btnSettingsBack = document.getElementById('btn-settings-back');
  const settingsHandleEl = document.getElementById('settings-handle');
  initSettingsFind();
  if (btnSettingsClose) btnSettingsClose.addEventListener('click', closeSettings);
  if (btnSettingsNavClose) btnSettingsNavClose.addEventListener('click', closeSettings);
  if (btnSettingsBack) {
    btnSettingsBack.addEventListener('click', () => {
      mobileView = 'index';
      syncMobileView();
      const activeNav = dom.settingsNavEl && (dom.settingsNavEl.querySelector('.snav-item.active')
        || dom.settingsNavEl.querySelector(`.snav-item[data-section="${state.settingsSection}"]`));
      if (activeNav) activeNav.focus();
    });
  }
  if (settingsHandleEl) settingsHandleEl.addEventListener('click', closeSettings);
  if (dom.settingsOverlayEl) {
    // a click outside closes the window; a text selected in it whose drag ends outside does not
    let pressedOutside = false;
    dom.settingsOverlayEl.addEventListener('pointerdown', (e) => { pressedOutside = e.target === dom.settingsOverlayEl; });
    dom.settingsOverlayEl.addEventListener('click', (e) => {
      if (e.target === dom.settingsOverlayEl && pressedOutside) closeSettings();
    });
  }
  if (dom.settingsNavEl) {
    dom.settingsNavEl.addEventListener('click', (e) => {
      const btn = e.target.closest('.snav-item[data-section]');
      if (!btn) return;
      mobileView = 'section';
      syncMobileView();
      state.settingsSection = btn.dataset.section;
      dom.settingsBodyEl.scrollTop = 0;
      renderSettingsBody();
      if (typeof window !== 'undefined' && window.innerWidth <= 860 && btnSettingsBack) {
        btnSettingsBack.focus({ preventScroll: true });
      }
      if (state.settingsSection === 'stacks') loadStacks();
      if (state.settingsSection === 'packages') loadPackages();
      if (state.settingsSection === 'containers') loadContainers();
      if (state.settingsSection === 'storage') loadStorage();
      if (state.settingsSection === 'devices') loadDevices();
      if (state.settingsSection === 't3') loadT3();
      if (state.settingsSection === 'models') loadModels();
      if (state.settingsSection === 'system') loadBox(true);
      if (state.settingsSection === 'mcp') loadMcp();
      if (state.settingsSection === 'browser') loadBrowser();
      if (!['appearance', 'stacks', 'packages', 'containers', 'storage', 'devices'].includes(state.settingsSection) && !state.boxConfig) loadBoxConfig(true);
    });
  }
  // /?settings=<section> (the page after an MCP authorization links back so): that section opens, and the address loses the query
  try {
    const qs = new URLSearchParams(window.location.search);
    const want = qs.get('settings');
    if (want && SECTION_META[want] && dom.settingsOverlayEl) {
      qs.delete('settings');
      const rest = qs.toString();
      window.history.replaceState(null, '', `${window.location.pathname}${rest ? `?${rest}` : ''}${window.location.hash}`);
      setTimeout(() => openSettings(want), 0);
    }
  } catch (_) {}
}
