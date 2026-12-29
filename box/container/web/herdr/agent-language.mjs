// The box's two languages, settings of its core (docs/core.md, "Settings"):
//
// `language.people` is the language of the Web Studio's words (public/app/i18n.js): `auto` lets each browser show its own language, a locale
// makes every device show that one. `language.agents` is the language the box speaks to agents: the prompts of the Studio's buttons (Ask to
// commit, Resolve, the verify hand-off) and the language the sysop narrates and writes to agents in; `auto` means "the same as the
// interface": the `people` locale when one is chosen, else `language.seen`, the first supported language of the browser that opened the Studio
// last (the page reports it at load). The sysop reads the same settings (swarmbox_sysop/language.py), so a schedule that runs with
// no browser open speaks the same language. Only the words for people are translated: the language of commits, code and docs is the
// repository's own convention, which the coding agent reads from the project, so every prompt that makes one says to follow it.

import { settingOf } from './settings-file.mjs';

export const AGENT_LOCALES = ['en-US', 'pt-BR'];

// matchLocale('pt-PT') -> 'pt-BR', 'en-GB' -> 'en-US', 'es' -> null: a supported language by its primary subtag.
export function matchLocale(tag) {
  const t = String(tag || '').trim().toLowerCase();
  if (!t) return null;
  const exact = AGENT_LOCALES.find((l) => l.toLowerCase() === t);
  if (exact) return exact;
  const primary = t.split(/[-_]/)[0];
  return AGENT_LOCALES.find((l) => l.toLowerCase().split('-')[0] === primary) || null;
}

// The first supported language of a list of tags (navigator.languages) or of an Accept-Language header; null when none is.
export function detectLocale(tags) {
  const list = Array.isArray(tags)
    ? tags
    : String(tags || '').split(',').map((part) => part.split(';')[0]);
  for (const tag of list) {
    const m = matchLocale(tag);
    if (m) return m;
  }
  return null;
}

export const readLanguagePrefs = (env = process.env) => {
  const seen = settingOf('language.seen', 'none', env);
  return { ui: settingOf('language.people', 'auto', env), agent: settingOf('language.agents', 'auto', env), detected: seen === 'none' ? null : seen };
};

// The language the box writes to agents in: the agent choice, else the interface's choice, else the detected one; null when none
// says (the prompts are then in English and ask the agent to keep the conversation's language, as before this setting existed).
export function resolveAgentLocale(prefs = readLanguagePrefs()) {
  if (prefs.agent && prefs.agent !== 'auto') return prefs.agent;
  if (prefs.ui && prefs.ui !== 'auto') return prefs.ui;
  return prefs.detected || null;
}

export function languageSnapshot(prefs = readLanguagePrefs()) {
  return { ...prefs, resolved: resolveAgentLocale(prefs), supported: [...AGENT_LOCALES] };
}
