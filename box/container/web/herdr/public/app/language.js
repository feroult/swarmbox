// The box's two languages, settings of its core: the interface's (i18n.js applies it) and the agents'. The page reports its browser's language at
// load, so `auto` follows the browser that opened the Studio last, and Settings → Box changes the choices.

import { applySettings } from './box-config.js';
import { state } from './state.js';
import { LANGUAGE_NAMES, bootLanguage, locale, rememberChoice, resolveUiLocale } from './i18n.js';

export { LANGUAGE_NAMES };

if (bootLanguage) state.language = bootLanguage;

const IDS = { ui: 'language.people', agent: 'language.agents', detected: 'language.seen' };
async function save(field, choice) {
  await applySettings({ [IDS[field]]: choice }, { settings: {} });
  const now = { ...state.language, [field]: choice };
  state.language = { ...now, resolved: [now.agent, now.ui, now.detected].find((l) => l && l !== 'auto' && l !== 'none') || null };
}

// At load: the language of the browser, best effort (a box that does not answer keeps what it knew).
export async function reportBrowserLanguage() {
  const seen = resolveUiLocale('auto');
  if (!state.language || state.language.detected !== seen) await save('detected', seen).catch(() => null);
}

export const saveAgentLanguage = (choice) => save('agent', choice);

// The interface's choice: the page reloads when the language it shows changes, so every word (module-level ones too) follows.
export async function saveUiLanguage(choice) {
  await save('ui', choice);
  rememberChoice(choice);
  if (resolveUiLocale(choice) !== locale() && typeof location !== 'undefined') location.reload();
}

// The language this browser shows with `auto`.
export function browserUiLocale() {
  return resolveUiLocale('auto');
}

// The language the box writes to agents in, or '' when it is not known (an unsupported browser language and no choice).
export function agentLocale() {
  return (state.language && state.language.resolved) || '';
}
