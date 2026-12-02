// The box's two languages, in $XDG_CONFIG_HOME/swarmbox/language.json:
//
//   { "ui": "auto" | "en-US" | "pt-BR", "agent": "auto" | "en-US" | "pt-BR", "detected": "pt-BR" | "en-US" | null }
//
// `ui` is the language of the Web Studio's words (public/app/i18n.js): `auto` lets each browser show its own language, a locale
// makes every device show that one. `agent` is the language the box speaks to agents: the prompts of the Studio's buttons (Ask to
// commit, Resolve, the verify hand-off) and the language the sysop narrates and writes to agents in; `auto` means "the same as the
// interface": the `ui` locale when one is chosen, else `detected`, the first supported language of the browser that opened the Studio
// last (the page reports it at load). The sysop service reads the same file (swarmbox_sysop/language.py), so a schedule that runs with
// no browser open speaks the same language. Only the words for people are translated: the language of commits, code and docs is the
// repository's own convention, which the coding agent reads from the project, so every prompt that makes one says to follow it.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

export const AGENT_LOCALES = ['en-US', 'pt-BR'];
const CHOICES = new Set(['auto', ...AGENT_LOCALES]);

function configDir(env = process.env) {
  const xdg = env.XDG_CONFIG_HOME;
  const base = typeof xdg === 'string' && xdg.startsWith('/') ? xdg.replace(/\/+$/, '') : path.join(env.HOME || os.homedir(), '.config');
  return path.join(base, 'swarmbox');
}

export function languageFile(env = process.env) {
  return path.join(configDir(env), 'language.json');
}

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

export function readLanguagePrefs(env = process.env) {
  let d = null;
  try { d = JSON.parse(fs.readFileSync(languageFile(env), 'utf8')); } catch (_) {}
  return {
    ui: d && CHOICES.has(d.ui) ? d.ui : 'auto',
    agent: d && CHOICES.has(d.agent) ? d.agent : 'auto',
    detected: d && AGENT_LOCALES.includes(d.detected) ? d.detected : null,
  };
}

// patch: { ui?: a choice, agent?: a choice, detected?: a list of browser tags or one tag }. Writes only when something changed.
export function writeLanguagePrefs(patch = {}, env = process.env) {
  const cur = readLanguagePrefs(env);
  const next = { ...cur };
  for (const field of ['ui', 'agent']) {
    if (patch[field] === undefined) continue;
    if (!CHOICES.has(patch[field])) throw new Error(`${field} must be one of ${[...CHOICES].join(', ')}`);
    next[field] = patch[field];
  }
  if (patch.detected !== undefined) next.detected = detectLocale(Array.isArray(patch.detected) ? patch.detected : [patch.detected]);
  if (next.ui !== cur.ui || next.agent !== cur.agent || next.detected !== cur.detected) {
    const dir = configDir(env);
    fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
    const file = languageFile(env);
    const tmp = `${file}.tmp.${process.pid}`;
    fs.writeFileSync(tmp, JSON.stringify(next, null, 2) + '\n', { mode: 0o600 });
    fs.renameSync(tmp, file);
  }
  return next;
}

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

// ---- The prompts ------------------------------------------------------------------------------------------------------------
// Each locale has every key with the same {placeholders} (tests/fast/test_agent_language.py checks the parity). `origin` opens every
// prompt (the agent knows SwarmBox typed it, so its language is not the user switching languages); `conventions` and `reply` end
// it: an agent fixing a failing check commits too. `reply` keeps the language the user already speaks in the session and falls back
// to the box's only when the user has not written yet, as the sysop does for a [ui-action] (swarmbox_sysop/brain.py).

const CATALOG = {
  'en-US': {
    origin: '[Sent by SwarmBox from a Web Studio button, not typed by the user.]',
    reply: "If the user has already written in this conversation, keep replying in the language they use; otherwise, reply in English.",
    reply_unknown: "Respond in the conversation's current language.",
    conventions: "For the commit message, follow this repository's conventions (language and format: see its git log and its AGENTS.md or CLAUDE.md).",
    commit_main: 'Review the uncommitted changes on the current branch, run relevant tests if needed, and create a clean git commit.',
    commit_worktree: 'Review our uncommitted changes in this worktree, run tests if relevant, and create a clean git commit.',
    resolve: 'Pull {base} into this worktree branch (git merge {base}), resolve any merge conflicts preserving both intents, run tests, and commit the resolution.',
    merged_one: 'Merged branch {branch} into {base}.',
    merged_many: 'Merged branches {branches} into {base}.',
    merged_none: 'Local commits on {base} are ready for verification.',
    commits: 'Commits: {list}.',
    files: 'Changed files: {list}.',
    more: ' (+{n} more)',
    verify_push_cmd: 'Please run the project verification (`{cmd}`) and any relevant tests. If everything passes, push {base} to origin. If anything fails, fix or report the failure before pushing.',
    verify_push: 'Please run the project verification/tests. If everything passes, push {base} to origin. If anything fails, fix or report the failure before pushing.',
    verify_cmd: 'Please run the project verification (`{cmd}`) and any relevant tests to confirm integration on {base}. Do not push yet; report the result (or fix any failure) so the user can review and push when ready.',
    verify: 'Please run the project verification/tests to confirm integration on {base}. Do not push yet; report the result (or fix any failure) so the user can review and push when ready.',
    fix_push_hook: 'Pushing {branch} to origin was refused by the pre-push hook ({hook}): "{reason}". Run what the hook runs, fix the failure, commit the fix, and push {branch} again.',
    fix_push: 'Pushing {branch} to origin was refused: "{reason}". Find out why and fix it (if origin has commits that {branch} lacks, integrate them first), then push {branch} again.',
  },
  'pt-BR': {
    origin: '[Enviada pelo SwarmBox por um botão do Web Studio, não digitada pelo usuário.]',
    reply: 'Se o usuário já escreveu nesta conversa, continue respondendo no idioma que ele usa; senão, responda em português do Brasil.',
    reply_unknown: 'Responda no idioma atual da conversa.',
    conventions: 'Na mensagem de commit, siga as convenções deste repositório (idioma e formato: veja o git log e o AGENTS.md ou CLAUDE.md).',
    commit_main: 'Revise as mudanças não commitadas na branch atual, rode os testes relevantes se precisar e crie um commit git limpo.',
    commit_worktree: 'Revise as nossas mudanças não commitadas nesta worktree, rode os testes se fizer sentido e crie um commit git limpo.',
    resolve: 'Traga a {base} para a branch desta worktree (git merge {base}), resolva os conflitos de merge preservando as duas intenções, rode os testes e commite a resolução.',
    merged_one: 'A branch {branch} foi mergeada na {base}.',
    merged_many: 'As branches {branches} foram mergeadas na {base}.',
    merged_none: 'Os commits locais na {base} estão prontos para verificação.',
    commits: 'Commits: {list}.',
    files: 'Arquivos alterados: {list}.',
    more: ' (+{n} outros)',
    verify_push_cmd: 'Rode a verificação do projeto (`{cmd}`) e os testes relevantes. Se tudo passar, faça push da {base} para o origin. Se algo falhar, corrija ou relate a falha antes do push.',
    verify_push: 'Rode a verificação/os testes do projeto. Se tudo passar, faça push da {base} para o origin. Se algo falhar, corrija ou relate a falha antes do push.',
    verify_cmd: 'Rode a verificação do projeto (`{cmd}`) e os testes relevantes para confirmar a integração na {base}. Não faça push ainda; relate o resultado (ou corrija a falha) para o usuário revisar e fazer o push quando quiser.',
    verify: 'Rode a verificação/os testes do projeto para confirmar a integração na {base}. Não faça push ainda; relate o resultado (ou corrija a falha) para o usuário revisar e fazer o push quando quiser.',
    fix_push_hook: 'O push da {branch} para o origin foi recusado pelo pre-push hook ({hook}): "{reason}". Rode o que o hook roda, corrija a falha, commite a correção e faça o push da {branch} de novo.',
    fix_push: 'O push da {branch} para o origin foi recusado: "{reason}". Descubra o motivo e corrija (se o origin tem commits que faltam na {branch}, integre-os antes), depois faça o push da {branch} de novo.',
  },
};

export function promptCatalog() {
  return CATALOG;
}

function t(locale, key, vars = {}) {
  const table = CATALOG[locale] || CATALOG['en-US'];
  return String(table[key]).replace(/\{(\w+)\}/g, (m, k) => (vars[k] !== undefined ? String(vars[k]) : m));
}

// Every prompt starts by saying SwarmBox sent it, and ends with where the language of a commit comes from (the repository) and the
// language to reply in (the session's, else the box's).
function wrap(locale, body) {
  const loc = CATALOG[locale] ? locale : null;
  return `${t(loc, 'origin')} ${body} ${t(loc, 'conventions')} ${t(loc, loc ? 'reply' : 'reply_unknown')}`;
}

// locale: 'en-US', 'pt-BR', or null (not known: English, keeping the conversation's language). Default: the box's setting.
function pick(locale) {
  return locale === undefined ? resolveAgentLocale() : locale;
}

export function buildCommitPrompt(scope = 'worktree', locale) {
  const loc = pick(locale);
  return wrap(loc, t(loc, scope === 'main' ? 'commit_main' : 'commit_worktree'));
}

export function buildResolveConflictPrompt(base = 'main', locale) {
  const loc = pick(locale);
  const target = String(base || 'main').trim() || 'main';
  return wrap(loc, t(loc, 'resolve', { base: target }));
}

// A push that was refused (by the pre-push hook when hook is set): the agent on main fixes it and pushes again.
export function buildFixPushPrompt({ branch = 'main', reason = '', hook = '' } = {}, locale) {
  const loc = pick(locale);
  const b = String(branch || 'main').trim() || 'main';
  const why = String(reason || '').trim() || 'git push failed';
  return wrap(loc, hook ? t(loc, 'fix_push_hook', { branch: b, reason: why, hook }) : t(loc, 'fix_push', { branch: b, reason: why }));
}

export function buildVerifyHandoffPrompt(context = {}, verifyCmd = '', locale) {
  const loc = pick(locale);
  const branches = Array.isArray(context.mergedBranches) ? context.mergedBranches.filter(Boolean) : [];
  const commits = Array.isArray(context.commitsSummary) ? context.commitsSummary.filter(Boolean) : [];
  const files = Array.isArray(context.files) ? context.files.filter(Boolean) : [];
  const base = String(context.base || 'main').trim() || 'main';
  const more = (all, shown) => (all.length > shown ? t(loc, 'more', { n: all.length - shown }) : '');
  const parts = [];
  if (branches.length === 1) parts.push(t(loc, 'merged_one', { branch: branches[0], base }));
  else if (branches.length > 1) parts.push(t(loc, 'merged_many', { branches: branches.join(', '), base }));
  else parts.push(t(loc, 'merged_none', { base }));
  if (commits.length > 0) parts.push(t(loc, 'commits', { list: commits.slice(0, 6).join('; ') + more(commits, 6) }));
  if (files.length > 0) parts.push(t(loc, 'files', { list: files.slice(0, 8).join(', ') + more(files, 8) }));
  const shouldPush = context.push !== undefined ? Boolean(context.push) : true;
  const key = (shouldPush ? 'verify_push' : 'verify') + (verifyCmd ? '_cmd' : '');
  parts.push(t(loc, key, { cmd: verifyCmd, base }));
  return wrap(loc, parts.join(' '));
}
