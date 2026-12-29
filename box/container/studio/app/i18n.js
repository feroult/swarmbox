// The Web Studio's words in the interface language. t('ns.key', { name: 'x', n: 2 }) reads app/i18n/<ns>.js: the entry of the current
// locale, else the en-US one, else the key itself (a visible miss). An entry is a string with {placeholders}, or plural forms
// ({ one, other }, optionally zero) chosen by `n` with Intl.PluralRules.
//
// The locale is the box's `ui` choice (Settings -> Box -> Language, kept by agent-language.mjs): a locale makes every device show
// it, `auto` lets each browser show its first supported language, else English. It is settled once, before any module that imports
// this one runs (a top-level await of the box's settings), so module-level words are already translated; changing it reloads the
// page. Off a page (node tests), the locale stays en-US and nothing is fetched.

import CATALOGS from './i18n/index.js';
import { shortcutVars } from './shortcuts.js';

export const UI_LOCALES = ['en-US', 'pt-BR'];
export const DEFAULT_LOCALE = 'en-US';
export const LANGUAGE_NAMES = { 'en-US': 'English', 'pt-BR': 'Português (Brasil)' };
const CACHE_KEY = 'swarmbox.ui-language';
const BOT_KEY = 'swarmbox-bot-name';

let current = DEFAULT_LOCALE;
// {keys_<id>}: a shortcut's keys as this platform prints them (app/shortcuts.js), in any entry that names one
const KEY_VARS = shortcutVars();
// {bot}: the name of the bot of the panel, as its definition says it (the snapshots' sysop.bot.name)
const NAMES = { bot: 'Bot' };
const pluralRules = new Map();

// matchLocale('pt-PT') -> 'pt-BR', 'en-GB' -> 'en-US', 'es' -> null: a supported language by its primary subtag.
export function matchLocale(tag) {
  const t = String(tag || '').trim().toLowerCase();
  if (!t) return null;
  const exact = UI_LOCALES.find((l) => l.toLowerCase() === t);
  if (exact) return exact;
  const primary = t.split(/[-_]/)[0];
  return UI_LOCALES.find((l) => l.toLowerCase().split('-')[0] === primary) || null;
}

export function detectLocale(tags) {
  for (const tag of Array.isArray(tags) ? tags : [tags]) {
    const m = matchLocale(tag);
    if (m) return m;
  }
  return null;
}

export function browserLanguages() {
  if (typeof navigator === 'undefined') return [];
  if (Array.isArray(navigator.languages) && navigator.languages.length) return [...navigator.languages];
  return navigator.language ? [navigator.language] : [];
}

// The interface language for a choice ('auto' or a locale) and the browser's languages.
export function resolveUiLocale(choice, tags = browserLanguages()) {
  if (UI_LOCALES.includes(choice)) return choice;
  return detectLocale(tags) || DEFAULT_LOCALE;
}

export function locale() {
  return current;
}

export function setLocale(loc) {
  current = UI_LOCALES.includes(loc) ? loc : DEFAULT_LOCALE;
  if (typeof document !== 'undefined' && document.documentElement) document.documentElement.lang = current;
  return current;
}

export const botName = () => NAMES.bot;

/** The bot of the panel has another name: what is written in the page's markup says it. true when it changed. */
export function setBotName(name) {
  if (!name || name === NAMES.bot) return false;
  NAMES.bot = name;
  try { localStorage.setItem(BOT_KEY, name); } catch (_) {}
  if (typeof document !== 'undefined') applyI18n(document);
  return true;
}

function entry(loc, key) {
  const dot = key.indexOf('.');
  if (dot < 1) return undefined;
  const ns = CATALOGS[key.slice(0, dot)];
  const table = ns && ns[loc];
  return table ? table[key.slice(dot + 1)] : undefined;
}

export function has(key) {
  return entry(current, key) !== undefined || entry(DEFAULT_LOCALE, key) !== undefined;
}

// Zero takes `zero` when there is one, else `other` ("0 abas", "0 files"): CLDR's Portuguese would say "0 aba".
function pluralForm(loc, value, n) {
  if (Number(n) === 0) return value.zero !== undefined ? value.zero : value.other;
  if (!pluralRules.has(loc)) pluralRules.set(loc, new Intl.PluralRules(loc));
  const cat = pluralRules.get(loc).select(Number(n));
  return value[cat] !== undefined ? value[cat] : value.other;
}

export function t(key, vars = {}) {
  let loc = current;
  let value = entry(loc, key);
  if (value === undefined) { loc = DEFAULT_LOCALE; value = entry(loc, key); }
  if (value === undefined) return key;
  if (typeof value === 'object' && value) value = pluralForm(loc, value, vars.n);
  return String(value).replace(/\{(\w+)\}/g, (m, k) => (vars[k] !== undefined && vars[k] !== null ? String(vars[k]) : KEY_VARS[k] !== undefined ? KEY_VARS[k] : NAMES[k] !== undefined ? NAMES[k] : m));
}

// A failed call's words: the translation of its `error` code (errors.<code>) when there is one, else the server's message, else
// the fallback. A translation keeps the detail the server's message ends with ("...: <folder>", "...in: a.js, b.js") in its
// {detail}, and drops that slot when the message has none.
export function errorText(d, fallback = '') {
  const code = d && typeof d.error === 'string' ? d.error : '';
  // The codes the server and the page send (tests/fast/test_ui_i18n.py checks each is a key):
  // i18n-keys: action_cancelled action_cancelled_sent agent_auth_unavailable answer_failed answered approval_expired approve_failed
  // automation_failed bad_action bad_agent bad_api_mode bad_arg bad_base bad_box_path bad_code bad_engine_backend bad_engine_version bad_env bad_image
  // bad_json bad_key bad_mode bad_model_name bad_model_params bad_model_ref bad_model_search bad_origin bad_packages bad_path bad_prune bad_remove bad_search
  // bad_storage_target bad_target bad_title bad_update_prefs bad_url bad_usage_query base_missing base_not_checked_out bot_goal_failed
  // bot_not_installed bot_unavailable box_status_failed branch_exists browser_mode_failed browser_not_running browser_setting_failed
  // browser_start_failed browser_stop_failed browser_unavailable busy changed_meanwhile chat_off connect_failed connect_not_waiting
  // containers_api_failed containers_prune_failed containers_remove_failed containers_status_failed damaged_file detached_head dirty_base
  // dirty_worktree empty empty_answer empty_goal empty_image engine_reset_failed engine_update_failed folder_exists folder_failed folder_gone forbidden
  // git_init_failed in_terminal in_use in_use_tab internal interrupted invalid_path invalid_url job_busy job_lost login mcp_registry_unavailable
  // merge_conflict missing_cwd missing_path model_add_failed model_in_use model_search_failed model_unload_failed models_not_installed
  // no_notices notice_failed
  // models_status_failed moving no_agent no_agent_here no_answer_keys no_chat no_commits no_context no_failed_push no_folder no_git no_main_agent no_remote
  // no_repo no_start no_such_chat no_such_session no_such_tab no_verify_cmd not_a_directory not_a_file not_a_folder not_a_git_repo not_a_worktree
  // not_an_orphan not_carried not_found not_ready not_told note_failed nothing_to_merge orphan_project outcome_unknown outside packages_list_failed
  // packages_search_failed parked secret sent set_on_the_host stack_status_failed stop_failed storage_clean_failed
  // storage_status_failed sync_conflict tab_close_failed tab_open_failed terminal_asks too_big too_large unavailable undo_unavailable 
  // unknown_addon unknown_model unknown_project unmerged_commits unsupported_image upload_failed usage_failed veto_failed voice_model_failed
  // worktree_collision worktree_failed
  if (code && has(`errors.${code}`)) {
    const msg = d && typeof d.message === 'string' ? d.message : '';
    const cut = msg.lastIndexOf(': ');
    const detail = cut >= 0 ? msg.slice(cut + 2).trim() : '';
    if (detail) return t(`errors.${code}`, { detail });
    return t(`errors.${code}`).replace(/\s*[:(]?\s*\{detail\}\)?/, '');
  }
  return (d && (d.message || d.error)) || fallback;
}

// "8 seconds ago", "há 3 dias": a past moment (epoch seconds) in the locale's words, in its largest whole unit.
const UNITS = [['year', 31536000], ['month', 2592000], ['week', 604800], ['day', 86400], ['hour', 3600], ['minute', 60], ['second', 1]];
export function relativeTime(epochSeconds, nowMs = Date.now()) {
  const diff = Math.round(Number(epochSeconds) - nowMs / 1000);
  const [unit, size] = UNITS.find(([, s]) => Math.abs(diff) >= s) || ['second', 1];
  return new Intl.RelativeTimeFormat(current, { numeric: 'auto' }).format(Math.round(diff / size), unit);
}

// Static markup: data-i18n="key" sets the text, data-i18n-title / -placeholder / -aria-label set those attributes.
const ATTRS = [['i18nTitle', 'title'], ['i18nPlaceholder', 'placeholder'], ['i18nAriaLabel', 'aria-label']];
export function applyI18n(root) {
  if (!root || typeof root.querySelectorAll !== 'function') return;
  for (const node of root.querySelectorAll('[data-i18n],[data-i18n-title],[data-i18n-placeholder],[data-i18n-aria-label]')) {
    if (node.dataset.i18n) node.textContent = t(node.dataset.i18n);
    for (const [prop, attr] of ATTRS) if (node.dataset[prop]) node.setAttribute(attr, t(node.dataset[prop]));
  }
}

// The box's languages at boot (its settings language.*), for language.js; null off a page or when the call failed.
export let bootLanguage = null;

function cachedChoice() {
  try { return localStorage.getItem(CACHE_KEY) || 'auto'; } catch (_) { return 'auto'; }
}

export function rememberChoice(choice) {
  try { localStorage.setItem(CACHE_KEY, choice); } catch (_) {}
}

/** { ui, agent, detected } as chosen, and `resolved`: the one the box writes to agents in. */
function languagesOf(items) {
  const [ui, agent, detected] = ['language.people', 'language.agents', 'language.seen'].map((id) => (items.find((i) => i.id === id) || {}).value || '');
  return { ui, agent, detected, resolved: [agent, ui, detected].find((l) => l && l !== 'auto' && l !== 'none') || null };
}

async function boot() {
  let snap = null;
  let timer = null;
  try {
    const ctl = typeof AbortController === 'function' ? new AbortController() : null;
    timer = ctl ? setTimeout(() => ctl.abort(), 2500) : null;
    const r = await fetch('/box/v1/settings', ctl ? { signal: ctl.signal } : undefined);
    if (r.ok) snap = languagesOf((await r.json()).state.items);
  } catch (_) {
  } finally {
    if (timer) clearTimeout(timer); // a failed fetch too: no abort left pending
  }
  bootLanguage = snap;
  const choice = bootLanguage ? bootLanguage.ui || 'auto' : cachedChoice();
  if (bootLanguage) rememberChoice(choice);
  setLocale(resolveUiLocale(choice));
  try { NAMES.bot = localStorage.getItem(BOT_KEY) || NAMES.bot; } catch (_) {} // until the panel says it
  if (typeof document !== 'undefined') applyI18n(document);
}

if (typeof location !== 'undefined' && /^https?:$/.test(location.protocol) && typeof fetch === 'function') await boot();

// The classic scripts of the page (sysoplive.js, pathlinks.js, tabrefs.js) read the words through this global, at render time.
if (typeof globalThis !== 'undefined') globalThis.SwarmBoxI18n = { t, locale, has };
