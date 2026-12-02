// The box's two languages (agent-language.mjs on the server): the interface's (i18n.js applies it) and the agents'. The page reports
// its browser's languages at load, so `auto` follows the browser that opened the Studio last, and Settings → Box changes the choices.

import { state } from './state.js';
import { LANGUAGE_NAMES, bootLanguage, browserLanguages, locale, rememberChoice, resolveUiLocale } from './i18n.js';

export { LANGUAGE_NAMES };

if (bootLanguage) state.language = bootLanguage;

async function patchLanguage(patch) {
  const r = await fetch('/api/language', {
    method: 'PATCH',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(patch),
  }).catch(() => null);
  if (!r || !r.ok) return null;
  const d = await r.json().catch(() => null);
  if (d && d.supported) state.language = d;
  return d;
}

export function reportBrowserLanguage() {
  return patchLanguage({ detected: browserLanguages() });
}

export function saveAgentLanguage(choice) {
  return patchLanguage({ agent: choice });
}

// The interface's choice: the page reloads when the language it shows changes, so every word (module-level ones too) follows.
export async function saveUiLanguage(choice) {
  const d = await patchLanguage({ ui: choice });
  if (!d) return null;
  rememberChoice(choice);
  if (resolveUiLocale(choice) !== locale() && typeof location !== 'undefined') location.reload();
  return d;
}

// The language this browser shows with `auto`.
export function browserUiLocale() {
  return resolveUiLocale('auto');
}

// The language the box writes to agents in, or '' when it is not known (an unsupported browser language and no choice).
export function agentLocale() {
  return (state.language && state.language.resolved) || '';
}
