// HTTP routes for health, theme, open-url, image paste, agent registry, config/addons,
// touch debug, Sysop controls/context, and read-only local file preview (/api/files/*).

import fs from 'node:fs';
import path from 'node:path';
import { agentIconPath, browserRegistry, resolveAgent } from './agents.mjs';
import {
  ADDON_BIN,
  HERDR_THEMES,
  HOME,
  SB_RUN_DIR,
  SYSOP_BIN,
  contextRepoTop,
  readBoxConfigSnapshot,
  readContextText,
  readSysopSnapshot,
  runCommand,
  runCommandEnv,
  saveTheme,
  startNewConversation,
  writeActiveTab,
} from './hc-client.mjs';
import {
  decodeRawPath,
  listDirectory,
  readTextFile,
  resolveAndStat,
  sandboxHeadersForRaw,
} from './file-preview.mjs';
import {
  MAX_IMAGE_BYTES,
  SECURITY_HEADERS,
  isLoopbackAddress,
  readBinaryBody,
  readBody,
  savePastedImage,
  sendJson,
  serveFile,
  validateOpenUrl,
} from './http-utils.mjs';

import { languageSnapshot, resolveAgentLocale, writeLanguagePrefs } from './agent-language.mjs';
import { detectTerminalAgent, terminalCwd } from './hc-client.mjs';
import { readPins } from './pins-store.mjs';
import { discoverProjects, stackParts } from './repo-discovery.mjs';

const SYSOP_SOURCE_RE = /^[a-z][a-z0-9_-]{0,31}$/;
const BCP47_LANG_RE = /^[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$/;

// boxLocale: the box's language for agents (agent-language.mjs), which wins over the browser's `lang` of the button.
export function formatSysopGoalPayload(body, boxLocale = null) {
  const goal = String((body && body.goal) || '').trim();
  const rawSource = typeof (body && body.source) === 'string' ? body.source.trim() : '';
  const source = SYSOP_SOURCE_RE.test(rawSource) ? rawSource : 'web';
  if (!goal) return { goal: '', source, text: '' };
  if (source === 'ui') {
    const label = typeof body.label === 'string'
      ? body.label.replace(/[\r\n]+/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 200).trim()
      : '';
    if (label) {
      const rawLang = boxLocale || (typeof body.lang === 'string' ? body.lang.trim() : '');
      const lang = BCP47_LANG_RE.test(rawLang) ? rawLang : '';
      const header = lang ? `[ui-action lang=${lang}: ${label}]` : `[ui-action: ${label}]`;
      return { goal, source, text: `${header}\n${goal}` };
    }
  }
  return { goal, source, text: goal };
}

const STACK_BIN = process.env.SWARMBOX_TEST_STACK_BIN || 'swarmbox-stack';
const STACK_REVIEW_FILES = ['.envrc', 'devenv.nix', 'devenv.yaml', 'devenv.local.nix'];
const STACK_REVIEW_MAX = 64 * 1024;

// Every folder that may be a project with a stack, for `swarmbox-stack status --json DIR...`: the parts of the repositories the
// Studio knows and of their managed worktrees. Projects direnv already allows are found by the stack itself; these add the ones
// nobody trusted yet (a clone, a worktree whose environment files changed), so the page can offer to review them.
function stackCandidateDirs(terminals) {
  const out = new Set();
  try {
    for (const p of discoverProjects(terminals, readPins())) for (const part of p.parts || []) out.add(part.path);
  } catch (_) {}
  const wtRoot = path.join(process.env.XDG_DATA_HOME || path.join(HOME, '.local', 'share'), 'swarmbox', 'worktrees');
  let repos = [];
  try { repos = fs.readdirSync(wtRoot, { withFileTypes: true }).filter((d) => d.isDirectory()); } catch (_) {}
  for (const r of repos) {
    let wts = [];
    try { wts = fs.readdirSync(path.join(wtRoot, r.name), { withFileTypes: true }).filter((d) => d.isDirectory()); } catch (_) {}
    for (const w of wts) for (const part of stackParts(path.join(wtRoot, r.name, w.name))) out.add(part.path);
  }
  return [...out];
}

async function stackStatus(terminals) {
  const r = await runCommand(STACK_BIN, ['status', '--json', ...stackCandidateDirs(terminals)], null, 30000);
  if (r.code === 127) return { available: false };
  const data = JSON.parse(r.stdout);
  // a project whose checkout (the worktree, or the main folder) has a live agent: an action there shows up in that agent's git
  const live = terminals.filter((t) => detectTerminalAgent(t)).map((t) => terminalCwd(t)).filter(Boolean);
  for (const p of data.projects || []) {
    const top = p.part && p.path.endsWith(`/${p.part}`) ? p.path.slice(0, -(p.part.length + 1)) : p.path;
    p.agent_active = live.some((c) => c === top || c.startsWith(`${top}/`));
  }
  return { available: true, ...data };
}

/** A goal for the sysop, as the Studio sends it (also the mobile API's): `terminal` first becomes the active tab. */
export function runSysopGoal(text, source, terminal = '', clientId = '') {
  if (terminal) writeActiveTab(terminal);
  const args = ['goal', '--source', source];
  if (clientId) args.push('--client-id', clientId);
  args.push('--', '-');
  return runCommand(SYSOP_BIN, args, text + '\n');
}

/** The answer to the sysop's question `qid` (q<N>; another id answers the open question), as the Studio sends it. */
export function runSysopAnswer(answer, qid) {
  const args = ['answer'];
  if (/^q\d{1,6}$/.test(qid)) args.push('--id', qid);
  args.push('--', answer);
  return runCommand(SYSOP_BIN, args);
}

export async function handleSystemRoutes(req, res, url, pathname, { hc, hub, mobile }) {
  // Health & state
  if (pathname === '/api/health' && req.method === 'GET') {
    const snap = hub.buildSnapshot();
    sendJson(res, 200, {
      ok: true,
      mux: 'herdr',
      herdr: Boolean(hc.proc),
      tabs: snap.terminals.length,
      sysop_up: snap.sysop.up,
      theme: hub.getTheme(),
      home: HOME,
    });
    return true;
  }

  if (pathname === '/api/language' && req.method === 'GET') {
    sendJson(res, 200, languageSnapshot());
    return true;
  }
  // PATCH { ui?, agent?: 'auto' | 'en-US' | 'pt-BR', detected?: navigator.languages }: the page reports its browser's languages at
  // load, and Settings -> Box -> Language changes the two choices.
  if (pathname === '/api/language' && req.method === 'PATCH') {
    const body = await readBody(req, 16 * 1024);
    try {
      const patch = {};
      if (body && body.ui !== undefined) patch.ui = body.ui;
      if (body && body.agent !== undefined) patch.agent = body.agent;
      if (body && body.detected !== undefined) {
        patch.detected = Array.isArray(body.detected) ? body.detected.slice(0, 16).map(String) : String(body.detected);
      }
      sendJson(res, 200, { ok: true, ...languageSnapshot(writeLanguagePrefs(patch)) });
    } catch (err) {
      sendJson(res, 400, { error: 'bad_language', message: err.message });
    }
    return true;
  }

  if (pathname === '/api/theme' && req.method === 'GET') {
    const theme = hub.refreshTheme();
    sendJson(res, 200, { theme, themes: Object.keys(HERDR_THEMES) });
    return true;
  }
  if (pathname === '/api/theme' && req.method === 'POST') {
    const body = await readBody(req);
    const name = String(body.theme || '');
    if (!HERDR_THEMES[name]) { sendJson(res, 400, { error: 'unknown_theme' }); return true; }
    hub.setTheme(name);
    saveTheme(name);
    hub.broadcast(hub.buildSnapshot({ type: 'theme' }));
    sendJson(res, 200, { ok: true, theme: hub.getTheme() });
    return true;
  }

  if (pathname === '/api/open-url' && req.method === 'POST') {
    const remote = req.socket && req.socket.remoteAddress;
    if (!isLoopbackAddress(remote)) {
      sendJson(res, 403, { error: 'forbidden', message: 'loopback only' });
      return true;
    }
    const body = await readBody(req, 16 * 1024);
    // swarmbox-open <file>: an absolute path of a file of the box opens in the Studio's viewer
    if (body && typeof body.path === 'string') {
      const info = resolveAndStat(body.path, { homeDir: HOME });
      if (!body.path.startsWith('/') || !info.ok || info.kind !== 'file') {
        sendJson(res, 400, { error: 'invalid_path', message: 'an absolute path of an existing file is required' });
        return true;
      }
      let delivered = 0;
      for (const ws of hub.eventClients) {
        if (ws.readyState === 1) delivered += 1;
      }
      if (delivered > 0) hub.broadcast({ type: 'open_file', path: info.path, ts: Date.now() });
      sendJson(res, 200, { ok: true, delivered });
      return true;
    }
    const targetUrl = validateOpenUrl(body && body.url);
    if (!targetUrl) {
      sendJson(res, 400, { error: 'invalid_url', message: 'only http:// and https:// URLs are supported' });
      return true;
    }
    let delivered = 0;
    for (const ws of hub.eventClients) {
      if (ws.readyState === 1) delivered += 1;
    }
    if (delivered > 0) {
      hub.broadcast({ type: 'open_url', url: targetUrl, ts: Date.now() });
    }
    sendJson(res, 200, { ok: true, delivered });
    return true;
  }

  if (pathname === '/api/paste-image' && req.method === 'POST') {
    let buf;
    try {
      buf = await readBinaryBody(req, MAX_IMAGE_BYTES);
    } catch (err) {
      sendJson(res, err.status || 400, { error: 'upload_failed', message: err.message });
      return true;
    }
    if (!buf || buf.length === 0) {
      sendJson(res, 400, { error: 'empty_image', message: 'no image data received' });
      return true;
    }
    const saved = savePastedImage(buf);
    if (!saved) {
      sendJson(res, 415, { error: 'unsupported_image', message: 'supported formats: PNG, JPEG, WebP, GIF, BMP' });
      return true;
    }
    sendJson(res, 200, { ok: true, ...saved });
    return true;
  }

  // The agent registry for the page (docs/agents-design.md): /agents.js sets window.SWARMBOX_AGENTS before app.js runs, so the first
  // render already knows which tabs are agents; /api/agents refreshes it; /agents/<id>/icon.svg is an agent's icon as a file.
  if (pathname === '/agents.js' && req.method === 'GET') {
    const body = `window.SWARMBOX_AGENTS = ${JSON.stringify(browserRegistry()).replace(/</g, '\\u003c')};\n`;
    res.writeHead(200, { ...SECURITY_HEADERS, 'Content-Type': 'text/javascript; charset=utf-8', 'Cache-Control': 'no-store' });
    res.end(body);
    return true;
  }
  if (pathname === '/api/agents' && req.method === 'GET') {
    sendJson(res, 200, browserRegistry());
    return true;
  }
  {
    const m = /^\/agents\/([a-z0-9][a-z0-9_-]*)\/icon\.svg$/.exec(pathname);
    if (m && req.method === 'GET') {
      const icon = resolveAgent(m[1]) === m[1] ? agentIconPath(m[1]) : '';
      if (!icon) { sendJson(res, 404, { error: 'no_icon', message: 'no such agent or it has no icon' }); return true; }
      serveFile(res, icon, false);
      return true;
    }
  }

  if (pathname === '/api/config' && req.method === 'GET') {
    const theme = hub.refreshTheme();
    const cfg = readBoxConfigSnapshot(hc.listSnapshot());
    cfg.theme = theme;
    sendJson(res, 200, cfg);
    return true;
  }

  // Settings > Stacks (docs/stacks-design.md): the state of `swarmbox-stack status --json` (doctor's state, the programs, the store,
  // the known projects), and the two actions that need no project: set up (install Nix and the stack programs) and gc (free the store
  // of what no project uses). The actions on one project are below (/api/stacks/review and /api/stacks/project).
  if (pathname === '/api/stacks' && req.method === 'GET') {
    try {
      sendJson(res, 200, await stackStatus(hc.listSnapshot()));
    } catch (_) {
      sendJson(res, 502, { error: 'stack_status_failed', message: 'swarmbox-stack status gave no JSON' });
    }
    return true;
  }
  // The actions on one project (a known one only: the path must be in the status list). Trusting runs the project's code when it
  // loads, so the page shows what it declares first (GET review: its environment files, as text) and asks before it runs.
  if ((pathname === '/api/stacks/review' && req.method === 'GET') || (pathname === '/api/stacks/project' && req.method === 'POST')) {
    const body = req.method === 'POST' ? await readBody(req) : {};
    const want = String((req.method === 'POST' ? body.path : url.searchParams.get('path')) || '');
    let status;
    try { status = await stackStatus(hc.listSnapshot()); } catch (_) { status = { projects: [] }; }
    const proj = (status.projects || []).find((p) => p.path === want);
    if (!proj) { sendJson(res, 404, { error: 'unknown_project', message: `Not a known project: ${want}` }); return true; }
    if (req.method === 'GET') {
      const files = [];
      for (const name of STACK_REVIEW_FILES) {
        try {
          const st = fs.statSync(path.join(proj.path, name));
          if (!st.isFile()) continue;
          const fd = fs.openSync(path.join(proj.path, name), 'r');
          const buf = Buffer.alloc(Math.min(st.size, STACK_REVIEW_MAX));
          fs.readSync(fd, buf, 0, buf.length, 0);
          fs.closeSync(fd);
          files.push({ name, text: buf.toString('utf8'), truncated: st.size > STACK_REVIEW_MAX });
        } catch (_) {}
      }
      sendJson(res, 200, { project: proj, files });
      return true;
    }
    const action = String(body.action || '');
    if (!['trust', 'untrust', 'build', 'upgrade'].includes(action)) {
      sendJson(res, 400, { error: 'bad_action', message: `Unknown action: ${action}` });
      return true;
    }
    const r = await runCommand(STACK_BIN, [action, proj.path], null, 15 * 60000);
    const tail = (r.stderr || r.stdout || '').split('\n').filter(Boolean).slice(-3).join('\n');
    if (!r.ok) { sendJson(res, 502, { error: `stack_${action}_failed`, message: tail || `swarmbox-stack ${action} failed` }); return true; }
    sendJson(res, 200, { ok: true, action, message: tail || `swarmbox-stack ${action}: done` });
    return true;
  }
  const stackMatch = pathname.match(/^\/api\/stacks\/(setup|gc)$/);
  if (stackMatch && req.method === 'POST') {
    const action = stackMatch[1];
    const r = await runCommand(STACK_BIN, [action], null, 15 * 60000);
    const tail = (r.stderr || r.stdout || '').split('\n').filter(Boolean).slice(-3).join('\n');
    if (!r.ok) {
      sendJson(res, 502, { error: `stack_${action}_failed`, message: tail || `swarmbox-stack ${action} failed` });
      return true;
    }
    sendJson(res, 200, { ok: true, action, message: tail || `swarmbox-stack ${action}: done` });
    return true;
  }

  // Settings > Addons: install, update (a managed addon installed again: the newest release of a floating one, the version the
  // image names for a pinned one; an addon that updates itself is not offered) and remove (the install only, never its settings).
  const addonMatch = pathname.match(/^\/api\/addons\/([a-z0-9][a-z0-9_-]{0,40})\/(install|update|remove)$/);
  if (addonMatch && req.method === 'POST') {
    const [, addonName, action] = addonMatch;
    const curCfg = readBoxConfigSnapshot(hc.listSnapshot());
    const addon = curCfg.addons.find((a) => a.name === addonName);
    if (!addon) {
      sendJson(res, 404, { error: 'unknown_addon', message: `Addon "${addonName}" not found` });
      return true;
    }
    if ((action === 'update' && !addon.canUpdate) || (action === 'remove' && !addon.canRemove)) {
      sendJson(res, 409, { error: `addon_${action}_refused`, message: `${addonName} cannot be ${action === 'update' ? 'updated' : 'removed'} here` });
      return true;
    }
    const args = { install: ['install', addonName], update: ['install', addonName, '--force'], remove: ['remove', addonName] }[action];
    const r = await runCommand(ADDON_BIN, args, null, 180000);
    if (!r.ok) {
      sendJson(res, 502, {
        error: `addon_${action}_failed`,
        message: r.stderr || r.stdout || `swarmbox-addon ${args.join(' ')} failed`,
      });
      return true;
    }
    if (action !== 'remove') await runCommand(ADDON_BIN, ['prepare'], null, 60000);
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    sendJson(res, 200, {
      ok: true,
      addon: addonName,
      action,
      message: r.stdout || `${addonName}: ${action} done`,
      config: readBoxConfigSnapshot(hc.listSnapshot()),
    });
    return true;
  }

  // Lightweight mobile touch/scroll/zoom gesture diagnostic log (bounded to 250 lines in SB_RUN_DIR)
  const touchLogPath = path.join(SB_RUN_DIR, 'touch-debug.jsonl');
  if (pathname === '/api/debug/touch' && req.method === 'GET') {
    let lines = [];
    try {
      lines = fs.readFileSync(touchLogPath, 'utf8').split('\n').filter(Boolean).slice(-250).map((l) => {
        try { return JSON.parse(l); } catch (_) { return { raw: l }; }
      });
    } catch (_) {}
    sendJson(res, 200, { path: touchLogPath, count: lines.length, events: lines });
    return true;
  }
  if (pathname === '/api/debug/touch' && req.method === 'POST') {
    const body = await readBody(req, 16 * 1024);
    try {
      fs.mkdirSync(SB_RUN_DIR, { recursive: true, mode: 0o700 });
      const rec = { ts: new Date().toISOString(), ...(body && typeof body === 'object' ? body : {}) };
      let existing = [];
      try { existing = fs.readFileSync(touchLogPath, 'utf8').split('\n').filter(Boolean); } catch (_) {}
      existing.push(JSON.stringify(rec));
      if (existing.length > 250) existing = existing.slice(-250);
      fs.writeFileSync(touchLogPath, existing.join('\n') + '\n', { mode: 0o600 });
    } catch (_) {}
    sendJson(res, 200, { ok: true });
    return true;
  }

  // Real swarmbox-sysop controls
  if (pathname === '/api/sysop/goal' && req.method === 'POST') {
    const body = await readBody(req);
    const { goal, source, text } = formatSysopGoalPayload(body, resolveAgentLocale());
    if (!goal) { sendJson(res, 400, { error: 'empty_goal', message: 'goal cannot be empty' }); return true; }
    const r = await runSysopGoal(text, source, body.terminal ? String(body.terminal) : '');
    if (!r.ok) {
      sendJson(res, r.code === 127 ? 503 : 502, {
        error: 'sysop_goal_failed',
        message: r.stderr || r.stdout || `swarmbox-sysop exited ${r.code}`,
      });
      return true;
    }
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    sendJson(res, 200, { ok: true, goal_id: r.stdout, sysop: readSysopSnapshot(hc.listSnapshot()) });
    return true;
  }

  if (pathname === '/api/sysop/approve' && req.method === 'POST') {
    const body = await readBody(req).catch(() => ({}));
    const rawId = body && typeof body.id === 'string' ? body.id.trim() : '';
    const approvalId = /^[A-Za-z0-9._:-]{1,128}$/.test(rawId) ? rawId : '';
    const pendingId = approvalId || hub.buildSnapshot()?.sysop?.pending?.id || '';
    const args = ['approve'];
    if (approvalId) args.push('--id', approvalId);
    args.push('--by', 'web');
    const r = await runCommand(SYSOP_BIN, args);
    if (r.ok && pendingId) {
      mobile?.attention?.revokeNotification('approval', pendingId, { state: 'allowed', decided_by: 'web' });
    }
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    if (!r.ok) {
      const msg = r.stderr || r.stdout || 'nothing waiting';
      const expired = r.code === 8 || /\bapproval_expired\b/.test(msg);
      sendJson(res, 409, { error: expired ? 'approval_expired' : 'approve_failed', message: msg });
      return true;
    }
    sendJson(res, 200, { ok: true, message: r.stdout || 'allowed' });
    return true;
  }

  if (pathname === '/api/sysop/veto' && req.method === 'POST') {
    const body = await readBody(req).catch(() => ({}));
    const rawId = body && typeof body.id === 'string' ? body.id.trim() : '';
    const approvalId = /^[A-Za-z0-9._:-]{1,128}$/.test(rawId) ? rawId : '';
    const pendingId = approvalId || hub.buildSnapshot()?.sysop?.pending?.id || '';
    const args = ['veto'];
    if (approvalId) args.push('--id', approvalId);
    args.push('--by', 'web');
    const r = await runCommand(SYSOP_BIN, args);
    if (r.ok && pendingId) {
      mobile?.attention?.revokeNotification('approval', pendingId, { state: 'cancelled', decided_by: 'web' });
    }
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    if (!r.ok) {
      const msg = r.stderr || r.stdout || 'nothing waiting';
      const expired = r.code === 8 || /\bapproval_expired\b/.test(msg);
      sendJson(res, 409, { error: expired ? 'approval_expired' : 'veto_failed', message: msg });
      return true;
    }
    sendJson(res, 200, { ok: true, message: r.stdout || 'cancelled' });
    return true;
  }

  // Repository context (sysop.autocontext): the text a session started with, or the current digest of a repository
  if (pathname === '/api/sysop/context' && req.method === 'GET') {
    const got = readContextText({ tab: url.searchParams.get('tab') || '', key: url.searchParams.get('key') || '' });
    if (!got) { sendJson(res, 404, { error: 'no_context', message: 'no repository context for that' }); return true; }
    sendJson(res, 200, { ok: true, ...got });
    return true;
  }

  // How far the digest is from a folder's commit (the New agent box says whether the session waits for a new one); writes nothing
  if (pathname === '/api/sysop/context/check' && req.method === 'GET') {
    const cwd = url.searchParams.get('cwd') || '';
    if (!cwd.startsWith('/') || !fs.existsSync(cwd)) { sendJson(res, 400, { error: 'bad_arg', message: 'an absolute folder is required' }); return true; }
    const r = await runCommand(SYSOP_BIN, ['context', '--check', cwd], null, 8000);
    let info = null;
    try { info = r.ok ? JSON.parse(r.stdout) : null; } catch (_) { info = null; }
    if (!info || typeof info !== 'object') { sendJson(res, 200, { ok: false }); return true; }
    sendJson(res, 200, {
      ok: true,
      need: typeof info.need === 'string' ? info.need : null,
      wait: info.wait === true,
      changes: Number.isFinite(info.changes) ? info.changes : null,
      at: Number.isFinite(info.at) ? info.at * 1000 : 0,
    });
    return true;
  }

  // Rewrite: the sysop writes the digest of the repository again now (the panel shows the call)
  if (pathname === '/api/sysop/context/rewrite' && req.method === 'POST') {
    const body = await readBody(req);
    const top = contextRepoTop(String(body.key || ''));
    if (!top) { sendJson(res, 404, { error: 'no_repo', message: 'no repository with that digest' }); return true; }
    // the tab that asked rides in the environment: an older sysop ignores it instead of refusing an unknown option
    const tab = String(body.tab || '');
    const env = { ...process.env, SWARMBOX_SYSOP_CONTEXT_TAB: /^[A-Za-z0-9_.:@-]{1,64}$/.test(tab) ? tab : '' };
    runCommandEnv(SYSOP_BIN, ['context', '--force', top], env, 180000).then(() => hub.broadcast(hub.buildSnapshot({ type: 'sysop' })));
    sendJson(res, 202, { ok: true });
    return true;
  }

  // The answer to the question the running goal asks (its brain's `ask`): swarmbox-sysop answer writes it where the goal waits for it
  if (pathname === '/api/sysop/answer' && req.method === 'POST') {
    const body = await readBody(req).catch(() => ({}));
    const answer = String((body && body.answer) || '').trim().slice(0, 1000);
    const qid = String((body && body.id) || '');
    if (!answer) { sendJson(res, 400, { error: 'empty_answer', message: 'the answer is empty' }); return true; }
    const r = await runSysopAnswer(answer, qid);
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    if (!r.ok) { sendJson(res, 409, { error: 'answer_failed', message: r.stderr || r.stdout || 'no question is waiting' }); return true; }
    sendJson(res, 200, { ok: true });
    return true;
  }

  // Pause, resume or cancel a schedule or a trigger of the sysop
  if (pathname === '/api/sysop/automation' && req.method === 'POST') {
    const body = await readBody(req).catch(() => ({}));
    const id = String((body && body.id) || '');
    const action = String((body && body.action) || '');
    if (!/^a\d{1,6}$/.test(id) || !['pause', 'resume', 'cancel'].includes(action)) {
      sendJson(res, 400, { error: 'bad_arg', message: 'id a<N> and action pause, resume or cancel are required' });
      return true;
    }
    const r = await runCommand(SYSOP_BIN, ['automation', action, id]);
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    if (!r.ok) { sendJson(res, 409, { error: 'automation_failed', message: r.stderr || r.stdout || 'it could not be changed' }); return true; }
    sendJson(res, 200, { ok: true, message: r.stdout });
    return true;
  }

  // Remove a note the sysop keeps (swarmbox-sysop notes rm NAME)
  if (pathname === '/api/sysop/note' && req.method === 'POST') {
    const body = await readBody(req).catch(() => ({}));
    const name = String((body && body.name) || '');
    if (!/^[a-z0-9][a-z0-9_-]{0,39}$/.test(name) || (body && body.action) !== 'delete') {
      sendJson(res, 400, { error: 'bad_arg', message: 'a note name and action delete are required' });
      return true;
    }
    const r = await runCommand(SYSOP_BIN, ['notes', 'rm', name]);
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    if (!r.ok) { sendJson(res, 409, { error: 'note_failed', message: r.stderr || r.stdout || 'no such note' }); return true; }
    sendJson(res, 200, { ok: true });
    return true;
  }

  if (pathname === '/api/sysop/new' && req.method === 'POST') {
    startNewConversation();
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    sendJson(res, 200, { ok: true });
    return true;
  }

  if (pathname === '/api/sysop/stop' && req.method === 'POST') {
    const body = await readBody(req).catch(() => ({}));
    const rawId = body && body.goal_id ? String(body.goal_id).trim() : '';
    const goalId = /^[A-Za-z0-9._-]{1,64}$/.test(rawId) ? rawId : '';
    const r = await runCommand(SYSOP_BIN, goalId ? ['stop', goalId] : ['stop']);
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    if (!r.ok) { sendJson(res, 409, { error: 'stop_failed', message: r.stderr || r.stdout || 'nothing to stop' }); return true; }
    sendJson(res, 200, { ok: true, message: r.stdout || 'stopped' });
    return true;
  }

  // -------------------------------------------------------------------------
  // Local File Preview API (read-only, rooted at HOME and /tmp)
  // -------------------------------------------------------------------------
  if (pathname === '/api/files/stat' && req.method === 'GET') {
    const p = url.searchParams.get('path') || '';
    const cwd = url.searchParams.get('cwd') || '';
    const fallbackDir = url.searchParams.get('fallbackDir') || '';
    const info = resolveAndStat(p, { cwd, fallbackDir, homeDir: HOME });
    if (!info.ok) { sendJson(res, info.status || 404, { ok: false, error: info.error, message: info.message }); return true; }
    sendJson(res, 200, info);
    return true;
  }

  if (pathname === '/api/files/list' && req.method === 'GET') {
    const p = url.searchParams.get('path') || '';
    const cwd = url.searchParams.get('cwd') || '';
    const fallbackDir = url.searchParams.get('fallbackDir') || '';
    const info = resolveAndStat(p, { cwd, fallbackDir, homeDir: HOME });
    if (!info.ok) { sendJson(res, info.status || 404, { ok: false, error: info.error, message: info.message }); return true; }
    if (info.kind !== 'dir') {
      sendJson(res, 400, { ok: false, error: 'not_a_directory', message: 'target is not a directory' });
      return true;
    }
    const listing = listDirectory(info.path, HOME);
    sendJson(res, 200, { ...info, ...listing });
    return true;
  }

  if (pathname === '/api/files/read' && req.method === 'GET') {
    const p = url.searchParams.get('path') || '';
    const cwd = url.searchParams.get('cwd') || '';
    const fallbackDir = url.searchParams.get('fallbackDir') || '';
    const info = resolveAndStat(p, { cwd, fallbackDir, homeDir: HOME });
    if (!info.ok) { sendJson(res, info.status || 404, { ok: false, error: info.error, message: info.message }); return true; }
    if (info.kind !== 'file') {
      sendJson(res, 400, { ok: false, error: 'not_a_file', message: 'target is a directory' });
      return true;
    }
    const read = readTextFile(info.path);
    sendJson(res, 200, { ...info, content: read.content, truncated: read.truncated, binary: read.binary });
    return true;
  }

  if (pathname.startsWith('/api/files/raw/') && (req.method === 'GET' || req.method === 'HEAD')) {
    const decoded = decodeRawPath(pathname.slice('/api/files/raw/'.length));
    const info = resolveAndStat(decoded, { homeDir: HOME });
    if (!info.ok) {
      res.writeHead(info.status || 404, { ...SECURITY_HEADERS, 'Content-Type': 'text/plain; charset=utf-8' });
      res.end(info.message || 'Not found');
      return true;
    }
    if (info.kind !== 'file') {
      res.writeHead(400, { ...SECURITY_HEADERS, 'Content-Type': 'text/plain; charset=utf-8' });
      res.end('Target is a directory');
      return true;
    }
    const forceDownload = url.searchParams.get('download') === '1';
    const headers = {
      ...sandboxHeadersForRaw(info.category, info.name, forceDownload),
      'Content-Type': info.mime || 'application/octet-stream',
      'Accept-Ranges': 'bytes',
    };
    const total = info.size;
    const range = req.headers.range;
    if (range && /^bytes=\d*-\d*$/.test(range) && total > 0) {
      const [startStr, endStr] = range.slice(6).split('-');
      const start = startStr ? parseInt(startStr, 10) : Math.max(0, total - parseInt(endStr, 10));
      const end = endStr ? Math.min(total - 1, parseInt(endStr, 10)) : total - 1;
      if (Number.isNaN(start) || Number.isNaN(end) || start > end || start >= total) {
        res.writeHead(416, { ...headers, 'Content-Range': `bytes */${total}` });
        res.end();
        return true;
      }
      res.writeHead(206, {
        ...headers,
        'Content-Range': `bytes ${start}-${end}/${total}`,
        'Content-Length': String(end - start + 1),
      });
      if (req.method === 'HEAD') { res.end(); return true; }
      fs.createReadStream(info.path, { start, end }).pipe(res);
      return true;
    }
    res.writeHead(200, { ...headers, 'Content-Length': String(total) });
    if (req.method === 'HEAD') { res.end(); return true; }
    fs.createReadStream(info.path).pipe(res);
    return true;
  }

  return false;
}
