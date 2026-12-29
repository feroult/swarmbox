// HTTP routes for tabs (/api/tabs*) and for a parked session that comes back as one (/api/sessions/ID/resume).

import fs from 'node:fs';
import path from 'node:path';
import { getAgent } from './agents.mjs';
import {
  HOME,
  buildAgentArgv,
  cleanSessionTitle,
  defaultTitleForPath,
  detectTerminalAgent,
  isHiddenTerminal,
  listInstalledAgents,
  normalizeAgentName,
  readActiveTab,
  readWorktreePrefs,
  resolveDefaultAgent,
  uniqueTabName,
  writeActiveTab,
} from './hc-client.mjs';
import { botsOf } from './bots-link.mjs';
import { chatsOf } from './chat-link.mjs';
import { createChat } from './routes-chat.mjs';
import { enrichTerminalsWithRepo, normRealPath } from './repo-discovery.mjs';
import { isLoopbackAddress, readBody, sendJson } from './http-utils.mjs';
import { settingOf } from './settings-file.mjs';

// The older titles of a tab (swarmbox.past_titles, a JSON list, newest first), as swarmbox-tabs keeps them (past_titles there): a rename
// from the page records the title it replaces, so a name the Sysop's conversation still uses resolves to the renamed tab.
export const PAST_TITLES = 'swarmbox.past_titles';
const MAX_PAST_TITLES = 4;

export function pastTitles(raw) {
  let val = [];
  try { val = typeof raw === 'string' && raw.trim() ? JSON.parse(raw) : []; } catch (_) { return []; }
  const out = [];
  for (const x of Array.isArray(val) ? val : []) {
    const t = typeof x === 'string' ? x.trim().slice(0, 60) : '';
    if (t && !out.includes(t)) out.push(t);
  }
  return out.slice(0, MAX_PAST_TITLES);
}

export function nextPastTitles(raw, oldTitle, newTitle) {
  const old = String(oldTitle || '').trim().slice(0, 60);
  const newLow = String(newTitle || '').trim().toLowerCase();
  const out = old && old.toLowerCase() !== newLow ? [old] : [];
  for (const x of pastTitles(raw)) {
    if (x.toLowerCase() !== newLow && !out.some((o) => o.toLowerCase() === x.toLowerCase())) out.push(x);
  }
  return out.slice(0, MAX_PAST_TITLES);
}

// The names of the tabs being created, not in the list yet: two launches at once must not take the same one
/** Who works where an agent would start (the core's `repositories/check`), or null when nobody does. */
async function collisionAt(cwd, worktrees) {
  const o = await worktrees.check(cwd).catch(() => null); // the core is starting again: a tab does not wait for it
  return o && o.here.length ? o : null;
}

/** An agent (the one asked for, the default one, else a shell) in a worktree that has no tab. */
async function openWorktree(body, { hc, hub, worktrees, runWt }) {
  const dir = String(body.path || '');
  if (!dir || !fs.existsSync(dir)) return { status: 404, body: { error: 'missing_path', message: 'worktree folder does not exist' } };
  const st = await runWt(['status', dir]).catch(() => null);
  const asked = String(body.agent || '').trim().toLowerCase();
  const agent = normalizeAgentName(asked) || resolveDefaultAgent() || (asked === 'yolo' ? 'yolo' : '') || 'shell';
  const labels = { 'swarmbox.agent': agent, 'swarmbox.worktree': dir };
  for (const [k, v] of Object.entries({ branch: st?.branch, base: st?.base, repo: st?.repo_root })) if (v) labels[`swarmbox.${k}`] = v;
  const name = uniqueTabName(st?.branch ? st.branch.replace(/^sb\//, '') : path.basename(dir), agent, Array.from(hc.terminals.values()));
  const made = await hc.call('terminal.run', { argv: buildAgentArgv(agent, 'continue'), name, cwd: dir, keep: true, no_parent: true, labels });
  const terminal = (made && made.terminal) || made;
  if (terminal && terminal.address) {
    writeActiveTab(terminal.address, { by: 'studio', reason: 'open' });
    hc.terminals.set(terminal.address, terminal);
  }
  worktrees.refresh();
  hub.broadcast(hub.buildSnapshot({ type: 'snapshot' }));
  return { status: 201, body: { ...(terminal || {}), terminal } };
}

const namesOnTheirWay = new Set();

/** Shared deterministic tab/agent creation handler of POST /api/tabs. */
export async function createTabSession(body, { hc, hub, worktrees, runWt }) {
  const preset = String(body.preset || 'shell');
  let cwd = typeof body.cwd === 'string' && body.cwd.startsWith('/') ? body.cwd : HOME;
  const worktreeChoice = String(body.worktree_choice || '').trim().toLowerCase(); // '' | 'new' | 'same'
  const when = settingOf('worktrees.when', 'ask');

  let argv = ['/bin/bash', '-l'];
  let prefix = 'shell';
  let agentKind = 'shell';
  if (preset === 'agent') {
    // A named agent, else the default agent of the box, else `yolo` (which explains in the tab that there is none).
    const defaultAgent = resolveDefaultAgent();
    const requested = String(body.agent || '').trim().toLowerCase();
    const named = requested !== 'yolo' ? normalizeAgentName(requested) : '';
    const cmd = named || (!requested && defaultAgent) || 'yolo';
    agentKind = cmd === 'yolo' ? (defaultAgent || 'yolo') : cmd;
    argv = buildAgentArgv(cmd, body.resume === 'continue' ? 'continue' : 'fresh', process.env, { context: body.context !== false });
    prefix = cmd === 'yolo' ? 'agent' : cmd;
  }

  const labels = {};
  if (agentKind && agentKind !== 'shell') labels['swarmbox.agent'] = agentKind;
  if (preset === 'agent' && body.persist === false) labels['swarmbox.keep'] = 'off';
  let createdWorktree = null;
  const requestedCwd = cwd;

  if (preset === 'agent' && worktreeChoice !== 'same') {
    const collision = await collisionAt(cwd, worktrees);
    if (worktreeChoice === 'new' || (collision && when === 'auto')) {
      try {
        const wtRes = await runWt(['create', cwd]);
        // a part of the repository (mobile/): the agent starts in the same folder of the new worktree
        cwd = wtRes.start_path || wtRes.path;
        createdWorktree = wtRes;
        labels['swarmbox.worktree'] = wtRes.path;
        labels['swarmbox.branch'] = wtRes.branch;
        labels['swarmbox.base'] = wtRes.base;
        labels['swarmbox.repo'] = wtRes.repo_root;
      } catch (err) {
        return { status: 409, body: { error: err.code || 'worktree_failed', message: err.message } };
      }
    } else if (collision && when === 'ask') {
      return {
        status: 409,
        body: {
          error: 'worktree_collision',
          message: `${collision.repository.name} already has an active agent on ${collision.branch}`,
          cwd,
          preset,
          agent: agentKind,
          collision,
        },
      };
    }
  }

  const customTitle = cleanSessionTitle(body.title);
  if (customTitle) {
    labels['swarmbox.title'] = customTitle;
    labels['swarmbox.title_source'] = body.title_source === 'auto' ? 'auto' : 'user';
  }

  const asChat = preset === 'agent' && body.view === 'chat';
  if (asChat) return createChat(body, { agent: agentKind, cwd, requestedCwd, labels, createdWorktree }, { hc, worktrees, runWt });
  // Unticked "Repository context" in the New agent box: the agent comes back without it too
  if (preset === 'agent' && body.context === false) labels['swarmbox.context'] = 'off';
  if (preset === 'agent' && !customTitle) labels['swarmbox.title'] = defaultTitleForPath(cwd, agentKind);

  const name = uniqueTabName(body.name || customTitle, prefix, [...hc.terminals.values(), ...namesOnTheirWay]);
  const reserved = { name };
  namesOnTheirWay.add(reserved);
  const runParams = {
    argv,
    name,
    cwd,
    keep: true,
    no_parent: true,
  };
  if (Object.keys(labels).length > 0) runParams.labels = labels;
  let createdTerm;
  let addr;
  try {
    const created = await hc.call('terminal.run', runParams);
    createdTerm = (created && created.terminal) || created;
    addr = createdTerm && createdTerm.address;
    if (addr) {
      writeActiveTab(addr, { by: 'studio', reason: 'open' });
      hc.terminals.set(addr, createdTerm);
    }
  } finally {
    namesOnTheirWay.delete(reserved);
  }
  if (body.cwd) worktrees.used(requestedCwd);
  if (createdWorktree) worktrees.refresh();
  hub.broadcast(hub.buildSnapshot({ type: 'snapshot' }));
  const resp = { ...(createdTerm || {}), terminal: createdTerm };
  if (createdWorktree) resp.worktree = createdWorktree;
  return { status: 201, body: resp };
}

/** Shared deterministic tab rename handler of PATCH /api/tabs/:id. */
export async function renameTabSession(termId, body, { hc, hub }) {
  const title = cleanSessionTitle(body.title);
  if (!title) return { status: 400, body: { error: 'bad_title', message: 'title cannot be empty' } };
  const source = body.title_source === 'auto' ? 'auto' : 'user';
  const known = hc.terminals.get(termId);
  const kl = (known && known.labels) || {};
  const past = nextPastTitles(kl[PAST_TITLES], kl['swarmbox.title'], title);
  const labels = { 'swarmbox.title': title, 'swarmbox.title_source': source };
  if (known && JSON.stringify(past) !== JSON.stringify(pastTitles(kl[PAST_TITLES]))) labels[PAST_TITLES] = past.length ? JSON.stringify(past) : '';
  await hc.call('terminal.label', { terminal: termId, labels });
  const t = hc.terminals.get(termId);
  if (t) {
    t.labels = { ...(t.labels || {}), ...labels };
  }
  hub.broadcast(hub.buildSnapshot({ type: 'snapshot' }));
  return { status: 200, body: { ok: true, terminal: termId, title, title_source: source } };
}

/** DELETE /api/tabs/:id: the core closes the session of the tab, or parks it (`park`). An empty worktree goes with the last session in it. */
export async function closeTabSession(termId, { park = false } = {}, { hc, hub, worktrees, sessions }) {
  const { 'swarmbox.chat': chat, 'swarmbox.worktree': wtPath = '' } = (hc.terminals.get(termId) || {}).labels || {};
  if (chat && !park) { // the terminal a chat is open in: the chat goes on without it
    await hc.call('terminal.keep', { terminal: termId, keep: false }).catch(() => {});
    await hc.call('terminal.kill', { terminal: termId });
    return { status: 200, body: { ok: true, parked: false, auto_cleaned_worktree: false } };
  }
  const id = await sessions.of(termId);
  if (id === null) return { status: 404, body: NO_SUCH_TAB };
  if (!id) return AWAY;
  const wtHold = wtPath ? normRealPath(wtPath) : '';
  if (wtHold) worktrees.closing.add(wtHold);
  let gone = false;
  try {
    await sessions.act(id, park ? 'park' : 'close').catch((err) => { if (err.code !== 'not_found') throw err; });
    hc.terminals.delete(termId);
    if (wtPath && !park) gone = await worktrees.tidy(wtPath).catch(() => false);
  } finally {
    if (wtHold) worktrees.closing.delete(wtHold);
  }
  worktrees.refresh();
  hub.broadcast(hub.buildSnapshot({ type: 'snapshot' }));
  return { status: 200, body: { ok: true, parked: park, auto_cleaned_worktree: gone } };
}

/** Shared deterministic interrupt handler of POST /api/tabs/:id/interrupt. */
export async function interruptTabSession(termId, { hc }) {
  const r = await hc.call('terminal.interrupt', { terminal: termId, timeout: 2 });
  return { status: 200, body: r };
}

/** POST /api/sessions/:id/resume: a parked session as a tab again. `worktree_choice`: 'new' leaves it parked and starts its agent anew in a worktree of its own. */
export async function resumeSession(id, body, { hc, hub, worktrees, sessions, runWt }) {
  const s = sessions.parked().find((x) => x.id === id);
  if (!s && !sessions.get(id)) return { status: 404, body: { error: 'no_such_session', message: 'no such session' } };
  const choice = String((body && body.worktree_choice) || '').trim().toLowerCase();
  if (s && s.agent !== 'shell' && choice !== 'same') {
    const when = settingOf('worktrees.when', 'ask');
    const collision = s.missing_cwd ? null : await collisionAt(s.cwd, worktrees);
    if (choice === 'new' || (collision && when === 'auto')) return createTabSession({ preset: 'agent', agent: s.agent, cwd: s.cwd, worktree_choice: 'new', title: s.title }, { hc, hub, worktrees, runWt });
    if (collision && when === 'ask') {
      return { status: 409, body: { error: 'worktree_collision', message: `${collision.repository.name} already has an active agent on ${collision.branch}`, session: id, cwd: s.cwd, collision } };
    }
  }
  await sessions.act(id, 'resume');
  const there = () => hc.listSnapshot().find((t) => t.labels && t.labels['swarmbox.session'] === id);
  for (const until = Date.now() + 5000; !there() && Date.now() < until;) { await hc.refreshTerminals(); if (!there()) await new Promise((ok) => { setTimeout(ok, 50); }); }
  const terminal = there();
  if (!terminal) return AWAY;
  writeActiveTab(terminal.address, { by: 'studio', reason: 'resume' });
  hub.broadcast(hub.buildSnapshot({ type: 'snapshot' }));
  return { status: 200, body: { terminal } };
}

const AWAY = { status: 503, body: { error: 'unavailable', message: 'the core of the box does not answer' } };
const NO_SUCH_TAB = { error: 'no_such_tab', message: 'tab not found' };

// The refusal herdr-core gives a call on a terminal it does not have, or that has ended (swarmbox-tabs.py reads it the same way).
function isNoSuchTerminal(err) {
  const kind = err && err.data && err.data.kind;
  return kind === 'not_found' || kind === 'finished' || /\bno terminal\b|has finished/i.test(String((err && err.message) || ''));
}

export async function handleTabRoutes(req, res, url, pathname, { hc, hub, worktrees, sessions, runWt }) {
  if (pathname === '/api/tabs' && req.method === 'GET') {
    const resList = await hc.call('terminal.list', { all: false });
    const rawTerminals = [...(resList.terminals || []).filter((t) => t.state === 'live' && !isHiddenTerminal(t)), ...chatsOf(hc).rows()];
    const terminals = enrichTerminalsWithRepo(rawTerminals);
    sendJson(res, 200, {
      terminals,
      active: readActiveTab(),
      sysop: botsOf(hc).panel(rawTerminals),
      theme: hub.getTheme(),
      parked: sessions.parked(),
      worktrees: worktrees.pending(rawTerminals),
      worktree_prefs: readWorktreePrefs(),
      installed_agents: listInstalledAgents(),
      home: HOME,
    });
    return true;
  }

  // The order of the agent list (layout-store.mjs, docs/sidebar-order.md): the page's moves, folds and its preference
  if (pathname === '/api/layout') {
    if (req.method === 'GET') {
      sendJson(res, 200, { layout: hub.patchLayout ? hub.patchLayout({}) : null });
      return true;
    }
    if (req.method === 'PATCH') {
      const body = await readBody(req);
      if (!body || typeof body !== 'object' || Array.isArray(body)) {
        sendJson(res, 400, { error: 'bad_layout' });
        return true;
      }
      sendJson(res, 200, { layout: hub.patchLayout ? hub.patchLayout(body) : null });
      return true;
    }
  }

  if (pathname === '/api/tabs' && req.method === 'POST') {
    const body = await readBody(req);
    const out = await createTabSession(body, { hc, hub, worktrees, runWt });
    sendJson(res, out.status, out.body);
    return true;
  }

  if (pathname === '/api/worktrees/open' && req.method === 'POST') {
    const out = await openWorktree(await readBody(req), { hc, hub, worktrees, runWt });
    sendJson(res, out.status, out.body);
    return true;
  }

  const tabMatch = pathname.match(/^\/api\/tabs\/([^/]+)(?:\/(focus|send|keys|interrupt|answer|prompts|links))?$/);
  if (tabMatch) {
    try {
      const termId = decodeURIComponent(tabMatch[1]);
      const action = tabMatch[2];

      // where the links of the agent's answers go: a replayed terminal has only their words (public/app/answer-links.js)
      if (action === 'links' && req.method === 'GET') {
        sendJson(res, 200, { links: hub.answerLinks ? hub.answerLinks(termId) : [] });
        return true;
      }

      if (!action && req.method === 'PATCH') {
        const body = await readBody(req);
        const out = await renameTabSession(termId, body, { hc, hub });
        sendJson(res, out.status, out.body);
        return true;
      }

      if (!action && req.method === 'DELETE') {
        const park = url.searchParams.get('park') === '1';
        const out = await closeTabSession(termId, { park }, { hc, hub, worktrees, sessions });
        sendJson(res, out.status, out.body);
        return true;
      }

      if (action === 'focus' && req.method === 'POST') {
        if (!hc.terminals.has(termId)) { sendJson(res, 404, NO_SUCH_TAB); return true; }
        // a page that shows a chat says so here, as it has no terminal socket to say it (public/app/chat.js); a program names nobody
        const by = url.searchParams.get('by') || '';
        writeActiveTab(termId, { by: /^[\w-]{1,64}$/.test(by) ? by : '', reason: 'focus-request' });
        sendJson(res, 200, { ok: true, active: termId });
        return true;
      }

      if (action === 'send' && req.method === 'POST') {
        const body = await readBody(req);
        const r = await hc.call('terminal.send', {
          terminal: termId,
          text: String(body.text || ''),
          force: Boolean(body.force),
        });
        if (hub && hub.recordPrompt) hub.recordPrompt(termId, String(body.text || ''), 'studio');
        sendJson(res, 200, r);
        return true;
      }

      // The prompts the user sent to this tab, oldest first (the history of the Studio's last-prompt bar; prompt-store.mjs)
      if (action === 'prompts' && req.method === 'GET') {
        if (!hc.terminals.has(termId)) { sendJson(res, 404, NO_SUCH_TAB); return true; }
        sendJson(res, 200, { prompts: hub && hub.promptList ? await hub.promptList(termId) : [] });
        return true;
      }

      // A prompt a program of the box typed into the tab itself, past the Studio (the sysop's run, through swarmbox-tabs): it records it
      // here so the last-prompt bar shows it. Loopback only; only the sources that type past the Studio.
      if (action === 'prompts' && req.method === 'POST') {
        if (!isLoopbackAddress(req.socket && req.socket.remoteAddress)) {
          sendJson(res, 403, { error: 'forbidden', message: 'loopback only' });
          return true;
        }
        const body = await readBody(req);
        const src = String((body && body.src) || '');
        if (!['sysop'].includes(src) || typeof body.text !== 'string') {
          sendJson(res, 400, { error: 'bad_prompt', message: 'text (a string) and src (sysop) are required' });
          return true;
        }
        if (!hc.terminals.has(termId)) { sendJson(res, 404, NO_SUCH_TAB); return true; }
        const recorded = Boolean(hub && hub.recordPrompt && hub.recordPrompt(termId, body.text, src));
        sendJson(res, 200, { ok: true, recorded });
        return true;
      }

      if (action === 'answer' && req.method === 'POST') {
        // The Allow / Cancel card of a blocked agent: the keys its agent.conf declares (ANSWER_ALLOW, ANSWER_DENY: hc key names), pressed
        // as keys. An agent that declares none is answered in its own terminal, never with a guess: a typed `n` and Enter confirm the
        // highlighted option of a menu, which in a permission dialog is the one that allows (measured with Claude Code 2.1).
        const body = await readBody(req);
        if (typeof body.text === 'string') {
          const r = await hc.call('terminal.send', { terminal: termId, text: body.text, force: true });
          sendJson(res, 200, { ok: true, result: r });
          return true;
        }
        const term = hc.terminals.get(termId);
        if (term && term.kind === 'chat') {
          await chatsOf(hc).answer(termId, body.decision === 'allow' ? 'allow' : 'deny');
          sendJson(res, 200, { ok: true });
          return true;
        }
        const aid = detectTerminalAgent(term);
        const a = aid ? getAgent(aid) : null;
        const keys = a ? (body.decision === 'allow' ? a.answer.allow : a.answer.deny) : [];
        if (!keys.length) {
          sendJson(res, 409, { error: 'no_answer_keys', message: 'this agent does not say how its dialog is answered: answer it in its terminal' });
          return true;
        }
        const r = await hc.call('terminal.keys', { terminal: termId, keys });
        sendJson(res, 200, { ok: true, result: r, keys });
        return true;
      }

      if (action === 'keys' && req.method === 'POST') {
        const body = await readBody(req);
        const keys = Array.isArray(body.keys) ? body.keys.map(String) : [];
        const r = await hc.call('terminal.keys', { terminal: termId, keys });
        sendJson(res, 200, r);
        return true;
      }

      if (action === 'interrupt' && req.method === 'POST') {
        const out = await interruptTabSession(termId, { hc });
        sendJson(res, out.status, out.body);
        return true;
      }
    } catch (err) {
      // herdr-core does not know the id (or the terminal has ended): the same answer as GET /api/tabs/:id/worktree
      if (!isNoSuchTerminal(err)) throw err;
      sendJson(res, 404, NO_SUCH_TAB);
      return true;
    }
  }

  const back = /^\/api\/sessions\/(ses_[0-9A-Z]+)\/resume$/.exec(pathname);
  if (back && req.method === 'POST') {
    const out = await resumeSession(back[1], await readBody(req), { hc, hub, worktrees, sessions, runWt });
    sendJson(res, out.status, out.body);
    return true;
  }

  return false;
}
