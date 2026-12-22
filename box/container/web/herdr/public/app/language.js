// The box's two languages (agent-language.mjs on the server): the interface's (i18n.js applies it) and the agents'. The page reports
// its browser's languages at load, so `auto` follows the browser that opened the Studio last, and Settings → Box changes the choices.

import { boxFetch } from './box-call.js';
import { state } from './state.js';
import { LANGUAGE_NAMES, bootLanguage, browserLanguages, locale, rememberChoice, resolveUiLocale } from './i18n.js';

export { LANGUAGE_NAMES };

if (bootLanguage) state.language = bootLanguage;

// PATCH /api/language: the box's languages as they are now, or throws a LanguageSaveError (its `data` is the answer's JSON, null when the
// request did not reach the box) so the caller can say why and keep the choice it had.
export class LanguageSaveError extends Error {
  constructor(status, data) {
    super((data && (data.message || data.error)) || (status ? `HTTP ${status}` : 'network'));
    this.status = status;
    this.data = data;
  }
}

async function patchLanguage(patch, send = boxFetch) {
  const r = await send('/api/language', {
    method: 'PATCH',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(patch),
  }).catch(() => null);
  if (!r) throw new LanguageSaveError(0, null);
  const d = await r.json().catch(() => null);
  if (!r.ok) throw new LanguageSaveError(r.status, d);
  if (d && d.supported) state.language = d;
  return d;
}

// At load: the browser's languages, best effort (a box that does not answer keeps what it knew).
export function reportBrowserLanguage() {
  return patchLanguage({ detected: browserLanguages() }, fetch).catch(() => null);
}

export function saveAgentLanguage(choice) {
  return patchLanguage({ agent: choice });
}

// The interface's choice: the page reloads when the language it shows changes, so every word (module-level ones too) follows.
export async function saveUiLanguage(choice) {
  const d = await patchLanguage({ ui: choice });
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
