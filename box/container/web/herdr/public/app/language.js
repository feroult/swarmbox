// The box's language for agents (agent-language.mjs on the server): the page reports its browser's languages at load, so `auto`
// follows the browser that opened the Studio last, and Settings → Box changes the choice.

import { state } from './state.js';

export const LANGUAGE_NAMES = { 'en-US': 'English', 'pt-BR': 'Português (Brasil)' };

function browserLanguages() {
  if (typeof navigator === 'undefined') return [];
  if (Array.isArray(navigator.languages) && navigator.languages.length) return [...navigator.languages];
  return navigator.language ? [navigator.language] : [];
}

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

// The language the box writes to agents in, or '' when it is not known (an unsupported browser language and no choice).
export function agentLocale() {
  return (state.language && state.language.resolved) || '';
}
