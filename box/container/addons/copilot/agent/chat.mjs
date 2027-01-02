// GitHub Copilot CLI in the Chat (docs/chat-mode.md): its own ACP server, `copilot --acp`, unmodified. What is not here is the
// protocol's (acp.mjs). Sessions live under $COPILOT_HOME/session-state/<id>/{workspace.yaml,events.jsonl}.
import { randomUUID } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

const AGENT_MODE = 'https://agentclientprotocol.com/protocol/session-modes#agent';
const PLAN_MODE = 'https://agentclientprotocol.com/protocol/session-modes#plan';

// Copilot separates session mode (Agent / Plan / Autopilot) from permissions (allow_all: off / auto / on). Both switch live over ACP
// without restarting the process; startup passes --allow-all (and COPILOT_ALLOW_ALL=true for folder trust) only in Auto-approve.
const MODE_DEFS = [
  { id: 'ask', name: 'Ask', about: 'Asks before edits, commands and URLs', role: 'ask', acpMode: AGENT_MODE, allowAll: 'off' },
  { id: 'plan', name: 'Plan', about: 'Plans before changing files', role: 'plan', acpMode: PLAN_MODE, allowAll: 'off' },
  { id: 'assisted', name: 'Assisted', about: 'Reviews requests; asks when unsure', role: 'auto', acpMode: AGENT_MODE, allowAll: 'auto' },
  { id: 'bypass', name: 'Auto-approve', about: 'Never asks (the box is the sandbox)', role: 'bypass', acpMode: AGENT_MODE, allowAll: 'on' },
];
const PUBLIC_MODES = MODE_DEFS.map(({ id, name, about, role }) => ({ id, name, about, role }));
const MODE_BY_ID = Object.fromEntries(MODE_DEFS.map((m) => [m.id, m]));

const SHELL_TRAILER = /\n?<shellId:\s*\d+\s+completed with exit code (\d+)>\s*$/;
const rpc = (method, key, params) => ({ v: { jsonrpc: '2.0', id: `${method}#${key}`, method, params }, w: `${method}#${key}` });
const methodOf = (id) => String(id).split('#')[0];

const modeIdOf = (acpMode, allowAll) => {
  if (acpMode === PLAN_MODE) return 'plan';
  if (allowAll === 'on') return 'bypass';
  if (allowAll === 'auto') return 'assisted';
  return 'ask';
};

// Parse a unified git diff (from Copilot's edit/create rawInput.diff or rawOutput.detailedContent) into the common hunk shape with real
// line numbers and surrounding context lines.
function parseUnifiedDiff(text, fallbackPath = '') {
  if (!text || !text.includes('@@ ')) return null;
  const files = [];
  let file = null;
  let hunk = null;
  for (const raw of String(text).split('\n')) {
    if (raw.startsWith('diff --git ')) { hunk = null; continue; }
    const plus = /^\+\+\+ (?:b\/)?(.+)$/.exec(raw);
    if (plus && !hunk) {
      const p = plus[1] === '/dev/null' ? fallbackPath
        : (fallbackPath && (plus[1] === fallbackPath || `/${plus[1]}` === fallbackPath) ? fallbackPath : plus[1]);
      file = { path: p, hunks: [] };
      files.push(file);
      continue;
    }
    const hdr = /^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@/.exec(raw);
    if (hdr) {
      if (!file) { file = { path: fallbackPath, hunks: [] }; files.push(file); }
      hunk = { oldStart: Number(hdr[1]), oldLines: Number(hdr[2] ?? 1), newStart: Number(hdr[3]), newLines: Number(hdr[4] ?? 1), lines: [] };
      file.hunks.push(hunk);
      continue;
    }
    if (hunk && (raw[0] === ' ' || raw[0] === '+' || raw[0] === '-')) hunk.lines.push(raw);
  }
  const clean = files.filter((f) => f.hunks.some((h) => h.lines.some((l) => l[0] === '+' || l[0] === '-')));
  for (const f of clean) {
    for (const h of f.hunks) {
      while (h.lines.length && h.lines[h.lines.length - 1] === ' ' && h.lines.filter((l) => l[0] !== '+').length > h.oldLines) h.lines.pop();
      h.oldLines = h.lines.filter((l) => l[0] !== '+').length;
      h.newLines = h.lines.filter((l) => l[0] !== '-').length;
    }
  }
  return clean.length ? clean : null;
}

const fmtInt = (v) => Math.round(Number(v) || 0).toLocaleString('en-US');

export default ({ acp, usageText, env }) => {
  const copilotHome = () => env.COPILOT_HOME || path.join(env.HOME || '/', '.copilot');
  const stateRoot = () => path.join(copilotHome(), 'session-state');

  const sameDir = (a, b) => {
    if (!a || !b) return false;
    if (a === b) return true;
    try { return fs.realpathSync(a) === fs.realpathSync(b); } catch (_) { return path.resolve(a) === path.resolve(b); }
  };

  function workspaceOf(dir) {
    const out = {};
    try {
      for (const line of fs.readFileSync(path.join(dir, 'workspace.yaml'), 'utf8').split('\n')) {
        const i = line.indexOf(':');
        if (i < 1) continue;
        const k = line.slice(0, i).trim();
        if (k === 'id' || k === 'cwd' || k === 'name' || k === 'updated_at' || k === 'created_at') {
          out[k] = line.slice(i + 1).trim().replace(/^['"]|['"]$/g, '');
        }
      }
    } catch (_) {}
    return out;
  }

  function hasMessages(eventsFile) {
    try {
      const fd = fs.openSync(eventsFile, 'r');
      try {
        const buf = Buffer.alloc(65536);
        const n = fs.readSync(fd, buf, 0, buf.length, 0);
        return buf.toString('utf8', 0, n).includes('"type":"user.message"');
      } finally { fs.closeSync(fd); }
    } catch (_) { return false; }
  }

  // Instant /usage without starting a turn: context from ACP usage_update + per-model token totals from this session's events.jsonl.
  function sessionUsage(S) {
    const byModel = new Map();
    let premium = 0;
    const id = S.info.nativeId;
    if (id) {
      const file = path.join(stateRoot(), id, 'events.jsonl');
      try {
        for (const line of fs.readFileSync(file, 'utf8').split('\n')) {
          if (!line.includes('"session.usage_record"')) continue;
          let ev;
          try { ev = JSON.parse(line); } catch (_) { continue; }
          if (!ev || ev.type !== 'session.usage_record' || !ev.data || !ev.data.usage) continue;
          const u = ev.data.usage;
          const name = u.modelDisplayName || u.model;
          if (!name) continue;
          const cur = byModel.get(name) || { input: 0, output: 0, cached: 0 };
          cur.input += Number(u.inputTokens) || 0;
          cur.output += Number(u.outputTokens) || 0;
          cur.cached += Number(u.cacheReadTokens) || 0;
          byModel.set(name, cur);
          if (typeof u.cost === 'number' && u.cost > 0) premium += u.cost;
        }
      } catch (_) {}
    }
    const notes = [];
    if (premium > 0) notes.push(`**Premium requests:** ${Number(premium.toFixed(2))}`);
    if (byModel.size) {
      const rows = [...byModel.entries()].map(([name, m]) => `| ${String(name).replace(/\|/g, '\\|')} | ${fmtInt(m.input)} | ${fmtInt(m.output)} | ${fmtInt(m.cached)} |`);
      notes.push(['| Model | Input | Output | Cache read |', '|---|---:|---:|---:|', ...rows].join('\n'));
    }
    return usageText({ context: S.info.context, note: notes.join('\n\n') });
  }

  const modeCalls = (S, modeId, keyPrefix = randomUUID()) => {
    const target = MODE_BY_ID[modeId] || MODE_BY_ID.ask;
    const sid = S.info.nativeId;
    const out = [];
    if (S.x.acpMode !== target.acpMode) out.push(rpc('session/set_mode', `${keyPrefix}:mode`, { sessionId: sid, modeId: target.acpMode }));
    if (S.x.allowAll !== target.allowAll) out.push(rpc('session/set_config_option', `${keyPrefix}:perm`, { sessionId: sid, configId: 'allow_all', value: target.allowAll }));
    return out;
  };

  const syncFromConfig = (S, configOptions) => {
    if (!Array.isArray(configOptions)) return;
    const modeOpt = configOptions.find((c) => c.id === 'mode' || c.category === 'mode');
    const allowOpt = configOptions.find((c) => c.id === 'allow_all' || c.category === 'permissions');
    const nextAcp = (modeOpt && modeOpt.currentValue) || S.x.acpMode || AGENT_MODE;
    const nextAllow = (allowOpt && allowOpt.currentValue) || S.x.allowAll || 'off';
    const nextMode = modeIdOf(nextAcp, nextAllow);
    const changed = nextAcp !== S.x.acpMode || nextAllow !== S.x.allowAll;
    S.x.acpMode = nextAcp;
    S.x.allowAll = nextAllow;
    S.x.mode = nextMode;
    if (changed) S.patch({ mode: nextMode });
  };

  const base = acp({
    commands: { usage: async (S) => sessionUsage(S) },
    ask: 'ask',
    bypass: 'bypass',
    can: { images: true, cost: false, plan: false, helpers: false, steer: true },
    unread: 'lost', // stopped, it forgets what it was given and did not read
    clientCapabilities: { _meta: { 'github.com/copilot': { interactive: true } } },
    command: (S, launch) => ({
      args: ['--acp', ...(S.info.mode === 'bypass' ? launch.yolo : []), ...launch.mcp, ...launch.context],
    }),
    terminal: (S) => ({
      yolo: S.info.mode === 'bypass',
      args: [
        ...(S.info.nativeId ? ['--resume', S.info.nativeId] : []),
        ...(S.info.mode === 'plan' ? ['--plan'] : []),
      ],
    }),
    // Copilot advertises terminal-only `copilot-login` in authMethods; calling ACP `authenticate` is unsupported.
    // Unauthenticated `session/new` returns -32000 (Authentication required), which acp.mjs maps to login: true.
    authMethod: () => null,
    kindOf: (u) => {
      const given = (k) => Boolean(u.rawInput) && typeof u.rawInput === 'object' && k in u.rawInput; // a patch is only text
      if (u.title === 'ask_user' || u.name === 'ask_user') return 'question';
      if (given('agent_type')) return 'agent';
      if (/^(Searching for|Finding files matching)/.test(u.title || '') || given('pattern')) return 'search';
      if (u.name === 'web_search') return 'search';
      if (u.name === 'web_fetch' || (given('url') && u.kind !== 'execute')) return 'fetch';
      if (u.name && u.name.includes('__')) return 'mcp';
      return u.kind;
    },
    askedIn: (u) => {
      if ((u.title !== 'ask_user' && u.name !== 'ask_user') || !u.rawInput) return null;
      const text = u.rawInput.message || u.rawInput.question;
      return text ? [{ text: String(text) }] : null;
    },
    errorIn: (text, u) => {
      if (u && u.messageId) return '';
      const m = text.match(/^\s*Error:\s+([\s\S]+)/);
      return m ? m[1].trim() : '';
    },
    ignoreChunk: (u) => !u.messageId && Boolean(u.content && u.content.type === 'text' && /^\s*Info:\s/.test(u.content.text || '')),
    diffsOf: (u, was) => {
      const isEdit = u.kind === 'edit' || (was && was.kind === 'edit');
      if (!isEdit) return null;
      const raw = (u.rawOutput && u.rawOutput.detailedContent) || (u.rawInput && u.rawInput.diff);
      if (!raw) return null;
      const fallback = (u.locations && u.locations[0] && u.locations[0].path) || (u.rawInput && (u.rawInput.fileName || u.rawInput.path)) || '';
      // its patch says a/home/me/x for /home/me/x
      const whole = (u.content || []).filter((c) => c.type === 'diff').map((c) => c.path).concat(fallback);
      return parseUnifiedDiff(raw, fallback).map((d) => (whole.includes(`/${d.path}`) ? { ...d, path: `/${d.path}` } : d));
    },
    toolPatch: (u, p, was) => {
      const said = /^User responded: ([\s\S]*)$/.exec(p.output || '');
      if (said && was && was.questions && !was.answers) p.answers = { [was.questions[0].text]: said[1].trim() }; // the history has no other
      // Copilot emits tool_call with status "pending" even when no permission will be asked (allow_all / read-only);
      // if permission or elicitation follows, those handlers set status back to "pending".
      if (u.sessionUpdate === 'tool_call' && p.status === 'pending') p.status = 'running';
      const kind = p.kind || (was && was.kind);
      if (kind === 'search' && u.title) p.title = u.title;
      if (kind === 'question' && u.rawInput && (u.rawInput.message || u.rawInput.question)) p.title = String(u.rawInput.message || u.rawInput.question);
      if (u.rawOutput && u.rawOutput.code === 'rejected') p.status = 'denied';
      if (kind === 'edit') {
        const raw = (u.rawOutput && u.rawOutput.detailedContent) || (u.rawInput && u.rawInput.diff) || '';
        if (/^create file mode |^--- (?:a\/)?\/dev\/null/m.test(raw)) p.created = true;
      }
      if (kind === 'execute' || p.output) {
        const shellExit = u.rawOutput && Array.isArray(u.rawOutput.contents) && u.rawOutput.contents.find((c) => c.type === 'shell_exit');
        const trailer = typeof p.output === 'string' ? SHELL_TRAILER.exec(p.output) : null;
        if (trailer) p.output = p.output.slice(0, trailer.index);
        const code = shellExit && typeof shellExit.exitCode === 'number' ? shellExit.exitCode : (trailer ? Number(trailer[1]) : null);
        if (code !== null && code !== 0) {
          p.exit = code;
          if (p.status === 'done') p.status = 'failed';
        }
      }
    },
    past(cwd) {
      const root = stateRoot();
      let entries = [];
      try { entries = fs.readdirSync(root); } catch (_) { return []; }
      const out = [];
      for (const id of entries) {
        const dir = path.join(root, id);
        const events = path.join(dir, 'events.jsonl');
        if (!fs.existsSync(events)) continue;
        const ws = workspaceOf(dir);
        if (!sameDir(ws.cwd, cwd)) continue;
        if (!ws.name && !hasMessages(events)) continue;
        let mtime = 0;
        try { mtime = fs.statSync(events).mtimeMs; } catch (_) {}
        out.push({ id: ws.id || id, title: ws.name || '', at: Date.parse(ws.updated_at || ws.created_at) || mtime });
      }
      return out.sort((a, b) => b.at - a.at);
    },
    kept: (S) => Boolean(S.info.nativeId) && fs.existsSync(path.join(stateRoot(), S.info.nativeId, 'events.jsonl')),
  });

  return {
    ...base,
    modes: PUBLIC_MODES,
    ask: 'ask',
    bypass: 'bypass',
    restartFor: () => false,

    next(S) {
      const x = S.x;
      if (x.step !== 'settings' || !S.info.mode || S.info.mode === x.mode) return base.next.call(this, S);
      const extra = modeCalls(S, S.info.mode, `start:${S.info.mode}`);
      const saved = x.mode;
      x.mode = S.info.mode;
      try { return [...base.next.call(this, S), ...extra]; } finally { x.mode = saved; }
    },

    setMode(S, modeId) { return modeCalls(S, modeId); },

    opened(S, r) {
      const want = S.info.mode;
      base.opened.call(this, S, r);
      const acpMode = (r.modes && r.modes.currentModeId) || AGENT_MODE;
      const allowOpt = (r.configOptions || []).find((c) => c.id === 'allow_all' || c.category === 'permissions');
      const allowAll = (allowOpt && allowOpt.currentValue) || (want === 'bypass' ? 'on' : 'off');
      S.x.acpMode = acpMode;
      S.x.allowAll = allowAll;
      S.x.mode = modeIdOf(acpMode, allowAll);
      S.patch({ modes: PUBLIC_MODES, mode: want || S.x.mode });
    },

    reply(S, m) {
      const method = methodOf(m.id);
      const call = S.x.calls[m.id] || {};
      if (method === 'session/set_config_option' && call.configId === 'allow_all') {
        delete S.x.calls[m.id];
        S.reply(m.id, m.result, m.error && (m.error.message || `error ${m.error.code}`));
        if (m.error) {
          const why = m.error.message || `error ${m.error.code}`;
          S.notice('agent_error', `${method}: ${why}`, { level: 'error', why });
          S.patch({ mode: S.x.mode });
          return;
        }
        if (m.result && m.result.configOptions) syncFromConfig(S, m.result.configOptions);
        else {
          S.x.allowAll = call.value;
          S.x.mode = modeIdOf(S.x.acpMode, S.x.allowAll);
          S.patch({ mode: S.x.mode });
        }
        return;
      }
      if (!m.error && method === 'session/set_mode') {
        delete S.x.calls[m.id];
        S.reply(m.id, m.result);
        S.x.acpMode = call.modeId || S.x.acpMode;
        S.x.mode = modeIdOf(S.x.acpMode, S.x.allowAll);
        S.patch({ mode: S.x.mode });
        return;
      }
      base.reply.call(this, S, m);
    },

    update(S, u) {
      if (u.sessionUpdate === 'current_mode_update') {
        S.x.acpMode = u.currentModeId;
        S.x.mode = modeIdOf(S.x.acpMode, S.x.allowAll);
        S.patch({ mode: S.x.mode });
        return;
      }
      base.update.call(this, S, u);
      if (u.sessionUpdate === 'config_option_update') syncFromConfig(S, u.configOptions);
    },
  };
};
