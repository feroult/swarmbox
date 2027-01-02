// OpenCode in the Chat (docs/chat-mode.md): its own ACP server, `opencode acp`, unmodified. What is not here is the protocol's
// (acp.mjs). Sessions and usage live in $XDG_DATA_HOME/opencode/opencode.db (SQLite, read via Node's built-in node:sqlite).
import { execFile } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';

const MODES = [
  { id: 'ask', name: 'Ask', about: 'Asks before edits and commands', role: 'ask', tier: 'ask', acpMode: 'build' },
  { id: 'edits', name: 'Accept edits', about: 'Edits files without asking', role: 'edits', tier: 'edits', acpMode: 'build' },
  { id: 'plan', name: 'Plan', about: 'Reads and plans, changes nothing', role: 'plan', tier: 'ask', acpMode: 'plan' },
  { id: 'bypass', name: 'Auto-approve', about: 'Never asks (the box is the sandbox)', role: 'bypass', tier: 'bypass', acpMode: 'build' },
];
const PUBLIC_MODES = MODES.map(({ id, name, about, role }) => ({ id, name, about, role }));
const MODE_BY_ID = Object.fromEntries(MODES.map((m) => [m.id, m]));

const PERMISSIONS = {
  ask: { '*': 'ask', read: 'allow', glob: 'allow', grep: 'allow', list: 'allow', question: 'allow', todowrite: 'allow', todoread: 'allow' },
  edits: { '*': 'ask', read: 'allow', glob: 'allow', grep: 'allow', list: 'allow', question: 'allow', edit: 'allow', write: 'allow', todowrite: 'allow', todoread: 'allow' },
  bypass: null, // the config stays the user's, and what it would ask is allowed here: a rule that denies still denies, as with --auto
};

const KIND = {
  read: 'read', edit: 'edit', write: 'edit', shell: 'execute', bash: 'execute',
  grep: 'search', glob: 'search', websearch: 'search', webfetch: 'fetch',
  question: 'question', subagent: 'agent', task: 'agent', todowrite: 'plan', todoread: 'plan',
};

const TOOL_REPAIR = /<tool-repair>[\s\S]*?<\/tool-repair>\n?/g;

export default ({ acp, hunks, usageText, env }) => {
  const dbPath = () => {
    const data = env.XDG_DATA_HOME || path.join(env.HOME || '/', '.local', 'share');
    return path.join(data, 'opencode', 'opencode.db');
  };

  function withDb(fn, fallback) {
    const file = dbPath();
    if (!fs.existsSync(file)) return fallback;
    let db;
    try {
      db = new DatabaseSync(file, { readOnly: true });
      return fn(db);
    } catch (_) {
      return fallback;
    } finally {
      if (db) try { db.close(); } catch (_) {}
    }
  }

  function mergeConfigContent(baseRaw, permission) {
    let obj = {};
    if (baseRaw) {
      try {
        const parsed = JSON.parse(baseRaw);
        if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) obj = parsed;
      } catch (_) {}
    }
    return JSON.stringify(permission ? { ...obj, permission } : obj);
  }

  let making = null;
  const tierOf = (modeId) => (MODE_BY_ID[modeId] || MODE_BY_ID.ask).tier;
  const acpModeOf = (modeId) => (MODE_BY_ID[modeId] || MODE_BY_ID.ask).acpMode;

  // Instant /usage without starting a turn: live context from ACP usage_update + per-model token totals from opencode.db.
  function sessionUsage(S) {
    const id = S.info.nativeId;
    const stats = id ? withDb((db) => {
      const rows = db.prepare("SELECT data FROM session_message WHERE session_id = ? AND type = 'assistant'").all(id);
      const byModel = new Map();
      let cost = 0;
      for (const r of rows) {
        let d;
        try { d = JSON.parse(r.data); } catch (_) { continue; }
        if (!d || typeof d !== 'object' || !d.tokens) continue;
        const tk = d.tokens;
        const cache = tk.cache || {};
        const name = (d.model && (d.model.id || d.model.name)) || d.modelID || 'model';
        const cur = byModel.get(name) || { name, input: 0, output: 0, cached: 0, cost: 0 };
        cur.input += Number(tk.input) || 0;
        cur.output += (Number(tk.output) || 0) + (Number(tk.reasoning) || 0);
        cur.cached += Number(cache.read) || 0;
        const c = Number(d.cost) || 0;
        cur.cost += c;
        cost += c;
        byModel.set(name, cur);
      }
      return { models: [...byModel.values()], cost: cost > 0 ? cost : null };
    }, { models: [], cost: null }) : { models: [], cost: null };

    if (stats.cost !== null) return usageText({ context: S.info.context, cost: stats.cost, models: stats.models });
    const fmt = (v) => Math.round(Number(v) || 0).toLocaleString('en-US');
    const note = stats.models.length
      ? ['| Model | Input | Output | Cache read |', '|---|---:|---:|---:|',
        ...stats.models.map((m) => `| ${String(m.name).replace(/\|/g, '\\|')} | ${fmt(m.input)} | ${fmt(m.output)} | ${fmt(m.cached)} |`)].join('\n')
      : '';
    return usageText({ context: S.info.context, note });
  }

  const base = acp({
    commands: { usage: async (S) => sessionUsage(S) },
    modes: PUBLIC_MODES,
    ask: 'ask',
    bypass: 'bypass',
    can: { images: true, cost: false, plan: false, helpers: false, steer: true },
    isProcessMode: () => false,
    restartFor: (S, mode) => tierOf(mode) !== tierOf(S.info.mode || 'ask'),
    command: (S, launch) => {
      const tier = tierOf(S.info.mode || 'ask');
      const baseCfg = (launch.env && launch.env.OPENCODE_CONFIG_CONTENT) || env.OPENCODE_CONFIG_CONTENT || '';
      const words = {
        args: ['acp', ...launch.mcp, ...launch.context],
        env: { OPENCODE_CONFIG_CONTENT: mergeConfigContent(baseCfg, PERMISSIONS[tier]) },
      };
      // The first start ever makes the database, and two at once race: one makes it, the others wait for it.
      if (!launch.cmd || fs.existsSync(dbPath())) return words;
      making ??= new Promise((done) => {
        execFile(launch.cmd, ['session', 'list', '--standalone'], { cwd: S.info.cwd, env: { ...env, ...launch.env }, timeout: 10000 }, () => { making = null; done(); });
      });
      return making.then(() => words);
    },
    terminal: (S) => ({
      yolo: S.info.mode === 'bypass',
      args: S.info.nativeId ? ['--session', S.info.nativeId] : [],
    }),
    // OpenCode advertises terminal-only `opencode-login` in authMethods; do not call ACP `authenticate`.
    authMethod: () => null,
    kindOf: (u) => {
      const name = String(u.name || '').toLowerCase();
      if (KIND[name]) return KIND[name];
      if (name.includes('__') || name.startsWith('mcp_')) return 'mcp';
      return u.kind;
    },
    askedIn: (u) => {
      if (u.name !== 'question' || !u.rawInput || !Array.isArray(u.rawInput.questions)) return null;
      return u.rawInput.questions.map((q) => ({ text: String(q.question || '') }));
    },
    diffsOf: (u, was) => {
      // In edits/bypass mode, `write` runs without a permission diff; synthesize a new-file diff from rawInput.
      if (u.name === 'write' && (!u.content || !u.content.some((c) => c.type === 'diff')) && !(was && was.diffs)) {
        const p = u.rawInput && (u.rawInput.path || u.rawInput.filePath);
        const text = u.rawInput && u.rawInput.content;
        if (p && typeof text === 'string') return [{ path: p, hunks: hunks('', text) }];
      }
      return null;
    },
    toolPatch: (u, p, was) => {
      const name = (u.name || (was && was.name) || '').toLowerCase();
      if (typeof p.output === 'string' && p.output.includes('<tool-repair>')) {
        p.output = p.output.replace(TOOL_REPAIR, '').trim();
      }
      const meta = u.rawOutput && u.rawOutput.metadata;
      if (meta && typeof meta.exit === 'number' && meta.exit !== 0) {
        p.exit = meta.exit;
        if (p.status === 'done') p.status = 'failed';
      }
      if (meta && Array.isArray(meta.answers) && was && was.questions && !was.answers) p.answers = Object.fromEntries(was.questions.map((q, i) => [q.text, [].concat(meta.answers[i] || []).join(', ')]));
      if (u.rawOutput && /declined this tool call/i.test(String(u.rawOutput.error || ''))) p.status = 'denied';
      if (name === 'write' && /Created file/i.test(p.output || '')) p.created = true;
      if ((p.kind || (was && was.kind)) === 'question' && u.rawInput && Array.isArray(u.rawInput.questions) && u.rawInput.questions[0]) {
        p.title = String(u.rawInput.questions[0].question || p.title || '');
      }
    },
    past(cwd) {
      let real = cwd;
      try { real = fs.realpathSync(cwd); } catch (_) {}
      return withDb((db) => {
        const rows = db.prepare(
          'SELECT id, title, time_updated, time_created FROM session_v2 '
          + 'WHERE (directory = ? OR directory = ?) AND parent_id IS NULL AND time_archived IS NULL '
          + "AND EXISTS (SELECT 1 FROM session_message m WHERE m.session_id = session_v2.id AND m.type = 'user') "
          + 'ORDER BY time_updated DESC LIMIT 40',
        ).all(cwd, real);
        return rows.map((r) => ({ id: r.id, title: r.title || '', at: Number(r.time_updated || r.time_created) || 0 }));
      }, []);
    },
    kept: (S) => Boolean(S.info.nativeId) && withDb(
      (db) => Boolean(db.prepare('SELECT 1 FROM session_v2 WHERE id = ? AND time_archived IS NULL LIMIT 1').get(S.info.nativeId)),
      false,
    ),
  });

  const mapBackMode = (S, acpMode) => (acpMode === 'plan' ? 'plan' : (S.info.mode === 'plan' ? 'ask' : S.info.mode || 'ask'));

  return {
    ...base,
    modes: PUBLIC_MODES,
    ask: 'ask',
    bypass: 'bypass',

    next(S) {
      const x = S.x;
      if (x.step !== 'settings') return base.next.call(this, S);
      const wantAcp = acpModeOf(S.info.mode || 'ask');
      const saved = x.mode;
      x.mode = S.info.mode;
      try {
        const out = base.next.call(this, S);
        if (wantAcp !== x.acpMode) {
          out.push({
            v: { jsonrpc: '2.0', id: `session/set_mode#start:${wantAcp}`, method: 'session/set_mode', params: { sessionId: S.info.nativeId, modeId: wantAcp } },
            w: `session/set_mode#start:${wantAcp}`,
          });
        }
        return out;
      } finally { x.mode = saved; }
    },

    permission(S, m) {
      if (S.info.mode !== 'bypass') { base.permission.call(this, S, m); return; }
      const yes = m.params.options.find((o) => o.kind === 'allow_once') || m.params.options.find((o) => o.kind === 'allow_always');
      if (!yes) { base.permission.call(this, S, m); return; }
      this.tool(S, m.params.toolCall);
      S.x.owed[`auto:${m.id}`] = { jsonrpc: '2.0', id: m.id, result: { outcome: { outcome: 'selected', optionId: yes.optionId } } };
    },

    sent(S, m) {
      if (!m.method && S.x.owed[`auto:${m.id}`]) { delete S.x.owed[`auto:${m.id}`]; return; }
      base.sent.call(this, S, m);
    },

    setMode(S, modeId) {
      return base.setMode.call(this, S, acpModeOf(modeId));
    },

    opened(S, r) {
      const want = S.info.mode || 'ask';
      base.opened.call(this, S, r);
      const modeOpt = (r.configOptions || []).find((c) => c.id === 'mode' || c.category === 'mode');
      S.x.acpMode = (r.modes && r.modes.currentModeId) || (modeOpt && modeOpt.currentValue) || 'build';
      S.x.mode = want;
      S.patch({ modes: PUBLIC_MODES, mode: want });
    },

    reply(S, m) {
      const method = String(m.id).split('#')[0];
      const call = S.x.calls[m.id] || {};
      if (!m.error && method === 'session/set_mode') {
        delete S.x.calls[m.id];
        S.reply(m.id, m.result);
        S.x.acpMode = call.modeId || S.x.acpMode;
        S.x.mode = mapBackMode(S, S.x.acpMode);
        S.patch({ mode: S.x.mode });
        return;
      }
      base.reply.call(this, S, m);
    },

    update(S, u) {
      if (u.sessionUpdate === 'current_mode_update') {
        S.x.acpMode = u.currentModeId;
        S.x.mode = mapBackMode(S, S.x.acpMode);
        S.patch({ mode: S.x.mode });
        return;
      }
      base.update.call(this, S, u);
    },
  };
};
