// Grok CLI in the Chat (docs/chat-mode.md): its own ACP server (`grok agent --no-leader stdio`), unmodified.
// Built on acp.mjs, adding Grok's `_x.ai/*` extensions (questions, plan approval, subagents, live context/usage, rich edit diffs),
// permission modes (Ask, Plan, Auto, Auto-approve), and disk-backed session history & /usage.
import { randomUUID } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

const MODES = [
  { id: 'default', name: 'Ask', about: 'Asks before edits and commands', role: 'ask' },
  { id: 'plan', name: 'Plan', about: 'Reads and plans, changes nothing', role: 'plan' },
  { id: 'auto', name: 'Auto', about: 'A safety check decides what to ask', role: 'auto' },
  { id: 'bypassPermissions', name: 'Auto-approve', about: 'Never asks (the box is the sandbox)', role: 'bypass' },
];
const PROC_MODES = new Set(['auto', 'bypassPermissions']);
const TERMINAL_ONLY = new Set(['login', 'logout', 'resume', 'theme', 'exit', 'quit', 'home', 'dashboard', 'settings', 'remote', 'help', 'doctor', 'new', 'clear']);
const TOOL_KIND = {
  read_file: 'read', list_dir: 'read',
  search_replace: 'edit', write: 'edit', delete_file: 'edit', notebook_edit: 'edit',
  run_terminal_command: 'execute', kill_command_or_subagent: 'execute', get_command_or_subagent_output: 'execute',
  grep: 'search', glob: 'search', web_search: 'search', codebase_search: 'search',
  x_keyword_search: 'search', x_semantic_search: 'search', x_user_search: 'search',
  web_fetch: 'fetch', fetch: 'fetch', x_thread_fetch: 'fetch',
  spawn_subagent: 'agent',
  search_tool: 'mcp', use_tool: 'mcp',
  ask_user_question: 'question',
  todo_write: 'plan', enter_plan_mode: 'plan', exit_plan_mode: 'plan',
};
const META_KIND = {
  read: 'read', edit: 'edit', write: 'edit', delete: 'edit', execute: 'execute',
  search: 'search', fetch: 'fetch', task: 'agent', agent: 'agent', mcp: 'mcp',
  ask_user: 'question', question: 'question', plan: 'plan', enter_plan: 'plan', exit_plan: 'plan', think: 'plan',
};
const STATE_UPDATES = new Set(['available_commands_update', 'config_option_update', 'usage_update', 'session_info_update']);
const KEEP_XAI_UPDATES = new Set(['subagent_spawned', 'subagent_finished', 'image_dropped', 'turn_completed']);
const ROLE_ORDER = { allow: 0, always: 1, deny: 2 };
const STATUS = { in_progress: 'running', pending: 'pending', completed: 'done', failed: 'failed' };

const rpc = (method, key, params) => ({ v: { jsonrpc: '2.0', id: `${method}#${key}`, method, params }, w: `${method}#${key}` });
const methodOf = (id) => String(id).split('#')[0];
const toolMeta = (u) => (u && u._meta && u._meta['x.ai/tool']) || {};
const toolName = (u) => toolMeta(u).name || u.name || u.title || u.kind || 'tool';
const stripCmdTitle = (t) => {
  const m = /^Execute `([\s\S]*)`$/.exec(String(t || ''));
  return m ? m[1] : String(t || '');
};
const textOf = (content) => (content || []).filter((c) => c.type === 'content' && c.content && c.content.type === 'text').map((c) => c.content.text).join('\n');
const errorWhy = (err) => {
  if (!err) return '';
  if (err.data && typeof err.data === 'object' && err.data.message) return String(err.data.message);
  if (typeof err.data === 'string' && err.data.trim()) return err.data.trim();
  return err.message || `error ${err.code}`;
};

export default ({ acp, hunks, usageText, env, maxOutput }) => {
  const sessionsRoot = () => path.join(env.GROK_HOME || path.join(env.HOME, '.grok'), 'sessions');

  // Grok groups sessions under `<sessions>/<encodeURIComponent(cwd)>/`, or for long paths a hashed dir with a `.cwd` file.
  function cwdDirs(cwd) {
    const root = sessionsRoot();
    const direct = path.join(root, encodeURIComponent(cwd));
    const found = [];
    if (fs.existsSync(direct)) found.push(direct);
    let entries = [];
    try { entries = fs.readdirSync(root); } catch (_) { return found; }
    for (const d of entries) {
      const full = path.join(root, d);
      if (full === direct) continue;
      let decoded = '';
      try { decoded = decodeURIComponent(d); } catch (_) {}
      if (decoded === cwd) { found.push(full); continue; }
      try {
        if (fs.readFileSync(path.join(full, '.cwd'), 'utf8').trim() === cwd) found.push(full);
      } catch (_) {}
    }
    return found;
  }

  function sessionFile(cwd, id, name) {
    if (!cwd || !id) return null;
    for (const dir of cwdDirs(cwd)) {
      const p = path.join(dir, id, name);
      if (fs.existsSync(p)) return p;
    }
    return null;
  }

  const kindOf = (u) => {
    const meta = toolMeta(u);
    const name = meta.name || u.name || '';
    if (TOOL_KIND[name]) return TOOL_KIND[name];
    if (meta.namespace === 'mcp' || name.startsWith('mcp__')) return 'mcp';
    if (META_KIND[meta.kind]) return META_KIND[meta.kind];
    return META_KIND[u.kind] || u.kind || 'other';
  };

  // Shift hunk line numbers when Grok supplies the starting line of a slice.
  const shiftHunks = (list, oldOffset, newOffset) => list.map((h) => ({
    ...h,
    oldStart: Math.max(0, h.oldStart + oldOffset),
    newStart: Math.max(0, h.newStart + newOffset),
  }));

  const countLines = (s) => {
    if (!s) return 0;
    const n = s.split('\n').length;
    return s.endsWith('\n') ? n - 1 : n;
  };

  // Build diffs from ACP `content` (preserving `context_before`/`context_after` and real line numbers from `_meta.details`).
  function diffsOf(content, rawInput) {
    const diffs = (content || []).filter((c) => c.type === 'diff');
    if (diffs.length) {
      return diffs.map((c) => {
        const details = c._meta && Array.isArray(c._meta.details) && c._meta.details.length ? c._meta.details : null;
        if (details) {
          const all = [];
          for (const d of details) {
            const before = d.context_before || '';
            const after = d.context_after || '';
            const oldStr = `${before}${d.old_string || ''}${after}`;
            const newStr = `${before}${d.new_string || ''}${after}`;
            const bLines = countLines(before);
            const oldOff = Math.max(0, (d.old_line || 1) - bLines - 1);
            const newOff = Math.max(0, (d.new_line || d.old_line || 1) - bLines - 1);
            all.push(...shiftHunks(hunks(oldStr, newStr), oldOff, newOff));
          }
          return { path: c.path, hunks: all };
        }
        const oldOff = c._meta && c._meta.old_line > 1 ? c._meta.old_line - 1 : 0;
        const newOff = c._meta && c._meta.new_line > 1 ? c._meta.new_line - 1 : oldOff;
        return { path: c.path, hunks: shiftHunks(hunks(c.oldText || '', c.newText || ''), oldOff, newOff) };
      });
    }
    if (rawInput && rawInput.file_path) {
      if (typeof rawInput.old_string === 'string' && typeof rawInput.new_string === 'string') {
        return [{ path: rawInput.file_path, hunks: hunks(rawInput.old_string, rawInput.new_string) }];
      }
      if (typeof rawInput.content === 'string') {
        return [{ path: rawInput.file_path, hunks: hunks('', rawInput.content) }];
      }
    }
    return undefined;
  }

  const isCreated = (content, rawInput) => {
    const diffs = (content || []).filter((c) => c.type === 'diff');
    if (diffs.length) return diffs.every((c) => !c.oldText);
    return Boolean(rawInput && rawInput.variant === 'Write');
  };

  const questionsOf = (list) => (list || []).map((q) => ({
    id: q.question, header: q.header || '', text: q.question, multi: Boolean(q.multiSelect), free: true,
    options: (q.options || []).map((o) => ({ id: o.label, label: o.label, about: o.description || '' })),
  }));

  const contextSize = (S) => {
    const sizes = (S.x && S.x.sizes) || {};
    return sizes[S.info.model] || Object.values(sizes)[0] || 500000;
  };

  const patchContext = (S, used) => {
    if (typeof used === 'number' && used > 0) S.patch({ context: { used, size: contextSize(S) } });
  };

  const formatUsage = (S) => {
    let modelUsage = null;
    const file = sessionFile(S.info.cwd, S.info.nativeId, 'usage.json');
    if (file) {
      try {
        const doc = JSON.parse(fs.readFileSync(file, 'utf8'));
        modelUsage = doc && doc.session && doc.session.modelUsage;
      } catch (_) {}
    }
    if (!modelUsage && S.x && S.x.modelUsage) modelUsage = S.x.modelUsage;
    const models = Object.entries(modelUsage || {}).map(([name, m]) => {
      const inp = Number(m.inputTokens) || 0;
      const cached = Number(m.cachedReadTokens) || 0;
      return { name, input: Math.max(inp - cached, 0), output: Number(m.outputTokens) || 0, cached: Math.min(cached, inp), cost: 0 };
    }).filter((m) => m.input || m.output || m.cached);
    return usageText({ context: S.info.context, models });
  };

  const base = acp({
    commands: { usage: async (S) => formatUsage(S) },
    can: { images: true, cost: false, plan: true, helpers: true, tasks: false, deny_words: false },
    ask: 'default',
    bypass: 'bypassPermissions',
    command: (S, launch) => {
      const mode = S.info.mode || 'default';
      return {
        args: [
          ...launch.context,
          ...(mode === 'auto' ? ['--permission-mode', 'auto'] : []),
          'agent', '--no-leader',
          ...(mode === 'bypassPermissions' ? launch.yolo : []),
          ...launch.mcp,
          'stdio',
        ],
      };
    },
    terminal: (S) => {
      const mode = S.info.mode || 'default';
      const yolo = mode === 'bypassPermissions';
      return {
        yolo,
        args: [
          ...(S.info.nativeId ? ['--resume', S.info.nativeId] : []),
          ...(yolo ? [] : ['--permission-mode', mode]),
        ],
      };
    },
    authMethod: () => null, // XAI_API_KEY & saved auth.json authenticate automatically; unauthenticated triggers -32000 -> login
    kindOf,
    past(cwd) {
      const seen = new Map();
      for (const dir of cwdDirs(cwd)) {
        let ids = [];
        try { ids = fs.readdirSync(dir); } catch (_) { continue; }
        for (const id of ids) {
          const sumPath = path.join(dir, id, 'summary.json');
          let st;
          try { st = fs.statSync(sumPath); } catch (_) { continue; }
          if (!st.isFile()) continue;
          let doc;
          try { doc = JSON.parse(fs.readFileSync(sumPath, 'utf8')); } catch (_) { continue; }
          if (!doc || (!(doc.num_chat_messages > 0) && !(doc.num_messages > 0))) continue;
          const at = Date.parse(doc.updated_at || doc.last_active_at || doc.created_at) || st.mtimeMs;
          const title = String(doc.generated_title || doc.session_summary || '').trim().slice(0, 80);
          if (!seen.has(id) || seen.get(id).at < at) seen.set(id, { id, title, at });
        }
      }
      return [...seen.values()].sort((a, b) => b.at - a.at).slice(0, 40);
    },
    kept(S) {
      return Boolean(sessionFile(S.info.cwd, S.info.nativeId, 'summary.json') || sessionFile(S.info.cwd, S.info.nativeId, 'updates.jsonl'));
    },
  });

  const effortOf = (S, options, asked = null) => {
    const o = (options || []).find((c) => c.id === 'reasoning_effort' || c.category === 'thought_level' || c.id === 'thought_level');
    if (o) S.x.effortId = o.id;
    S.x.effort = (o && o.currentValue) || asked;
    return { ...(o || !asked ? { efforts: o ? (o.options || []).map((v) => v.value) : [] } : {}), effort: S.x.effort };
  };

  const sessionParams = (S) => ({ sessionId: S.info.nativeId });

  const self = {
    ...base,
    oneByOne: true, // it has a queue of its own, and reads none of it before the turn ends: ours can be taken back
    modes: MODES,
    ask: 'default',
    bypass: 'bypassPermissions',
    can: { images: true, cost: false, plan: true, helpers: true, tasks: false, deny_words: false },

    begin(S, start) {
      base.begin(S, start);
      Object.assign(S.x, {
        effortId: 'reasoning_effort',
        sizes: {},
        modelUsage: {},
        subagents: {},   // childSessionId -> parent toolCallId
        subChunks: {},   // childSessionId -> { type, id, message }
        lastSubTool: null,
      });
      S.patch({ mode: S.info.mode || 'default', modes: MODES });
    },

    restartFor: (S, mode) => mode !== S.info.mode && (PROC_MODES.has(mode) || PROC_MODES.has(S.info.mode)),

    stop: (S) => [
      ...[...S.asks.values()].map((a) => self.answer(S, a, { option: 'cancel' })),
      { v: { jsonrpc: '2.0', method: 'session/cancel', params: sessionParams(S) }, w: `cancel:${randomUUID()}` },
    ],

    setEffort: (S, value) => [rpc('session/set_config_option', randomUUID(), { ...sessionParams(S), configId: (S.x && S.x.effortId) || 'reasoning_effort', value })],

    next(S) {
      const x = S.x;
      if (x.step !== 'settings') return base.next(S);
      const out = Object.entries(x.owed || {}).map(([w, v]) => ({ v, w }));
      if (x.waits) return out;
      const { mode, model } = S.info;
      if (mode && !PROC_MODES.has(mode) && mode !== x.mode) {
        out.push(rpc('session/set_mode', `start:${mode}`, { ...sessionParams(S), modeId: mode }));
      }
      if (model && model !== x.model) {
        out.push(rpc('session/set_model', `start:${model}`, { ...sessionParams(S), modelId: model }));
      } else if (S.info.effort && S.info.effort !== x.effort && S.info.efforts.includes(S.info.effort)) {
        out.push(rpc('session/set_config_option', `start:${S.info.effort}`, { ...sessionParams(S), configId: x.effortId || 'reasoning_effort', value: S.info.effort }));
      }
      return out;
    },

    answer(S, ask, r) {
      if (ask.raw && typeof ask.raw === 'object' && ask.raw.method === '_x.ai/ask_user_question') {
        const result = r.option === 'cancel' || r.option === 'deny'
          ? { outcome: 'cancelled' }
          : {
              outcome: 'accepted',
              answers: Object.fromEntries(ask.questions.map((q) => [q.id, [].concat((r.answers || {})[q.id] ?? []).join(', ')])),
            };
        return { v: { jsonrpc: '2.0', id: ask.raw.id, result }, w: `answer:${S.info.run}:${ask.id}` };
      }
      if (ask.raw && typeof ask.raw === 'object' && ask.raw.method === '_x.ai/exit_plan_mode') {
        const approved = r.option && r.option !== 'deny' && r.option !== 'cancel';
        return { v: { jsonrpc: '2.0', id: ask.raw.id, result: { outcome: approved ? 'approved' : 'cancelled' } }, w: `answer:${S.info.run}:${ask.id}` };
      }
      return base.answer(S, ask, r);
    },

    answered(S, m) {
      const a = [...S.asks.values()].find((q) => (q.raw && typeof q.raw === 'object' ? q.raw.id : q.raw) === m.id);
      if (!a) return;
      if (a.raw && typeof a.raw === 'object' && a.raw.method === '_x.ai/ask_user_question') {
        if (S.has(a.tool)) {
          const accepted = m.result && m.result.outcome === 'accepted';
          S.set(a.tool, { answers: accepted ? m.result.answers || null : null, status: accepted ? 'running' : 'denied' });
        }
        S.unask(a.id);
        return;
      }
      if (a.raw && typeof a.raw === 'object' && a.raw.method === '_x.ai/exit_plan_mode') {
        if (S.has(a.tool)) {
          const approved = m.result && m.result.outcome === 'approved';
          S.set(a.tool, { status: approved ? 'running' : 'denied' });
        }
        S.unask(a.id);
        return;
      }
      base.answered(S, m);
    },

    sent(S, m) {
      if (!m.method && !m.error) { this.answered(S, m); return; }
      base.sent(S, m);
    },

    got(S, m) {
      if (m.method === 'session/update') {
        const sid = m.params && m.params.sessionId;
        const u = m.params && m.params.update;
        if (!u) return;
        const parent = sid && S.info.nativeId && sid !== S.info.nativeId ? (S.x.subagents[sid] || S.x.lastSubTool || undefined) : undefined;
        if (parent) {
          this.childUpdate(S, sid, u, parent);
          return;
        }
        if (m.params._meta && typeof m.params._meta.totalTokens === 'number') patchContext(S, m.params._meta.totalTokens);
        if (!this.already(S, u)) this.update(S, u);
        return;
      }
      if (m.method === 'session/request_permission') { this.permission(S, m); return; }
      if (m.method === '_x.ai/ask_user_question') { this.askQuestion(S, m); return; }
      if (m.method === '_x.ai/exit_plan_mode') { this.askPlan(S, m); return; }
      if (m.method === '_x.ai/session_notification') { this.xaiNotify(S, m.params || {}); return; }
      if (m.method && m.method.startsWith('_x.ai/') && m.id === undefined) return; // ignore other push notifications
      if (!m.method) { this.reply(S, m); return; }
      base.got(S, m);
    },

    askQuestion(S, m) {
      const p = m.params || {};
      const toolId = p.toolCallId;
      if (toolId && S.has(toolId)) S.set(toolId, { status: 'pending' });
      const qs = questionsOf(p.questions);
      S.ask({
        id: `a${m.id}`,
        raw: { id: m.id, method: '_x.ai/ask_user_question' },
        kind: 'question',
        tool: toolId,
        name: 'ask_user_question',
        title: (qs[0] && qs[0].text) || 'Question',
        questions: qs,
      });
    },

    askPlan(S, m) {
      const p = m.params || {};
      const toolId = p.toolCallId;
      const text = p.planContent || '';
      if (toolId && S.has(toolId)) S.set(toolId, { status: 'pending', plan: text });
      S.ask({
        id: `a${m.id}`,
        raw: { id: m.id, method: '_x.ai/exit_plan_mode' },
        kind: 'plan',
        tool: toolId,
        name: 'exit_plan_mode',
        title: 'The plan is ready',
        text,
        options: [
          { id: 'approve', label: 'Approve plan', role: 'plan_ask' },
          { id: 'deny', label: 'Keep planning', role: 'plan_keep' },
        ],
      });
    },

    xaiNotify(S, params) {
      const u = params.update;
      if (!u) return;
      if (u.sessionUpdate === 'subagent_spawned' && u.child_session_id) {
        const match = S.items.findLast((i) => i.type === 'tool' && i.kind === 'agent' && (!u.description || i.title === u.description || i.about === u.description));
        const toolId = (match && match.id) || S.x.lastSubTool;
        if (toolId) S.x.subagents[u.child_session_id] = toolId;
      } else if (u.sessionUpdate === 'subagent_finished' && u.child_session_id) {
        const toolId = S.x.subagents[u.child_session_id];
        if (toolId && S.has(toolId)) {
          const out = typeof u.output === 'string' ? u.output.slice(0, maxOutput) : undefined;
          S.set(toolId, { status: u.status === 'completed' ? 'done' : 'failed', ...(out ? { output: out } : {}) });
        }
        delete S.x.subChunks[u.child_session_id];
      } else if (u.sessionUpdate === 'image_dropped' && Array.isArray(u.notes) && u.notes.length) {
        S.notice('said', u.notes.join('\n'));
      } else if (u.sessionUpdate === 'retry_state' && u.type === 'retrying') {
        S.patch({ activity: `retry:${u.attempt || 1}` });
      } else if (u.sessionUpdate === 'turn_completed') {
        if (u.usage && u.usage.modelUsage) {
          for (const [k, v] of Object.entries(u.usage.modelUsage)) {
            const cur = S.x.modelUsage[k] || { inputTokens: 0, outputTokens: 0, cachedReadTokens: 0 };
            S.x.modelUsage[k] = {
              inputTokens: cur.inputTokens + (Number(v.inputTokens) || 0),
              outputTokens: cur.outputTokens + (Number(v.outputTokens) || 0),
              cachedReadTokens: cur.cachedReadTokens + (Number(v.cachedReadTokens) || 0),
            };
          }
        }
        if (!S.info.turn) { S.quiet(); S.x.chunk = null; }
      }
    },

    // Updates emitted for a nested subagent session: attached to its parent `spawn_subagent` tool item.
    childUpdate(S, sid, u, parent) {
      if (u.sessionUpdate === 'tool_call' || u.sessionUpdate === 'tool_call_update') {
        this.tool(S, u, parent);
      } else if (u.sessionUpdate === 'agent_message_chunk' || u.sessionUpdate === 'agent_thought_chunk') {
        const type = u.sessionUpdate === 'agent_message_chunk' ? 'text' : 'thought';
        const c = u.content || {};
        if (c.type !== 'text' || !c.text) return;
        const last = S.x.subChunks[sid];
        if (!last || last.type !== type || last.message !== u.messageId) {
          const id = `${S.info.run}:sub:${sid}:${type}:${S.items.length}`;
          S.set(id, { type, text: '', live: !S.x.replay, parent });
          S.x.subChunks[sid] = { type, id, message: u.messageId };
        }
        const { id } = S.x.subChunks[sid];
        S.append(id, 'text', S.get(id).text ? c.text : c.text.replace(/^\s*\n+/, ''));
      }
    },

    permission(S, m) {
      const c = m.params.toolCall || {};
      this.tool(S, c);
      const existing = S.get(c.toolCallId);
      const role = (kind) => (/^reject/.test(kind) ? 'deny' : kind === 'allow_always' ? 'always' : 'allow');
      const options = (m.params.options || [])
        .map((o, idx) => ({ id: o.optionId, label: o.name, role: role(o.kind), _k: o.kind, _i: idx }))
        .sort((a, b) => (ROLE_ORDER[a.role] - ROLE_ORDER[b.role]) || (a._k === 'reject_once' ? -1 : b._k === 'reject_once' ? 1 : a._i - b._i))
        .map(({ id, label, role: r }) => ({ id, label, role: r }));
      const kind = kindOf(c);
      const cmd = kind === 'execute' ? ((c.rawInput && (c.rawInput.command || c.rawInput.CommandLine)) || stripCmdTitle(c.title)) : undefined;
      const diffs = diffsOf(c.content, c.rawInput) || (existing && existing.diffs);
      S.ask({
        id: `a${m.id}`,
        raw: m.id,
        kind: 'permission',
        tool: c.toolCallId,
        name: toolName(c),
        title: cmd || (existing && existing.title) || c.title || '',
        about: c.rawInput && c.rawInput.description,
        diffs,
        command: cmd,
        options,
      });
    },

    tool(S, u, parent) {
      const id = u.toolCallId;
      const was = S.get(id);
      const meta = toolMeta(u);
      const name = meta.name || u.name || (was && was.name) || u.title || u.kind || 'tool';
      const kind = kindOf({ ...u, name });
      const p = {
        type: 'tool',
        status: STATUS[u.status] || (was && was.status) || 'running',
        ...(parent ? { parent } : {}),
      };
      if (meta.name || u.name || !was || was.kind === 'other') {
        p.name = name;
        p.kind = kind;
      }
      if (kind === 'agent' && !parent) S.x.lastSubTool = id;
      const raw = u.rawInput;
      if (raw) {
        p.input = raw;
        if (raw.description) p.about = raw.description;
      }
      const cmd = kind === 'execute' ? ((raw && (raw.command || raw.CommandLine)) || (u.title && stripCmdTitle(u.title))) : '';
      const loc = (u.locations && u.locations[0] && u.locations[0].path) || (raw && (raw.file_path || raw.path)) || '';
      if (cmd) p.title = cmd;
      else if (loc) p.title = loc;
      else if (u.title && (!was || u.title !== name)) p.title = u.title;
      else if (!was) p.title = name;
      if (name === 'ask_user_question' && raw && Array.isArray(raw.questions)) p.questions = questionsOf(raw.questions);
      if (kind === 'edit' && /\/\.grok\/sessions\/.*\/plan\.md$/.test(loc)) p.hidden = true;
      // what only the history tells: the answers given, and a plan that was sent back
      const answered = u.rawOutput && u.rawOutput.UserAnswered && u.rawOutput.UserAnswered.answers;
      if (Array.isArray(answered) && !(was && was.answers)) p.answers = Object.fromEntries(answered.map((a) => [a.question, [].concat(a.picked || []).join(', ')]));
      if (name === 'exit_plan_mode' && u.status === 'completed' && /wants to revise the plan/i.test(textOf(u.content))) p.status = 'denied';
      // Only attach text output when the tool has started/finished (pre-run Bash tool_call_update puts description in content).
      if (u.status || u.rawOutput) {
        let out = textOf(u.content);
        if (!out && u.rawOutput) {
          if (typeof u.rawOutput === 'string') out = u.rawOutput;
          else if (typeof u.rawOutput.output === 'string') out = u.rawOutput.output;
          else if (typeof u.rawOutput.text === 'string') out = u.rawOutput.text;
          else if (u.rawOutput.message) out = u.rawOutput.message;
        }
        if (out) p.output = String(out).slice(0, maxOutput);
      }
      if (u.rawOutput && u.rawOutput.type === 'Bash' && typeof u.rawOutput.exit_code === 'number' && (u.status === 'completed' || u.status === 'failed')) {
        p.exit = u.rawOutput.exit_code;
        if (p.exit) p.status = 'failed'; // Grok says that the tool completed
      }
      const diffs = diffsOf(u.content, raw);
      if (diffs) {
        p.diffs = diffs;
        if (isCreated(u.content, raw)) p.created = true;
      }
      if ((u._meta && u._meta.toolNotRun === 'rejected') || (was && was.status === 'denied')) p.status = 'denied';
      if (!parent) {
        S.quiet();
        S.x.chunk = null;
      }
      S.set(id, p);
      if (p.status === 'running' && !S.x.replay && !parent) S.patch({ activity: `tool:${p.name || (was && was.name) || ''}` });
    },

    update(S, u) {
      if (u.sessionUpdate === 'tool_call' || u.sessionUpdate === 'tool_call_update') { this.tool(S, u); return; }
      if (u.sessionUpdate === 'config_option_update') { S.patch(effortOf(S, u.configOptions)); return; }
      if (u.sessionUpdate === 'available_commands_update') {
        S.patch({
          commands: (u.availableCommands || [])
            .filter((c) => !TERMINAL_ONLY.has(c.name))
            .map((c) => ({ name: c.name, about: c.description, hint: c.input && c.input.hint })),
        });
        return;
      }
      if (u.sessionUpdate === 'current_mode_update') {
        if (!PROC_MODES.has(S.info.mode)) { S.x.mode = u.currentModeId; S.patch({ mode: u.currentModeId }); }
        return;
      }
      if (u.sessionUpdate === 'user_message_chunk' && S.x.replay && u._meta && u._meta.promptIndex !== undefined) {
        if (S.x.lastPromptIdx !== u._meta.promptIndex) { S.x.chunk = null; S.x.lastPromptIdx = u._meta.promptIndex; }
      }
      if ((u.sessionUpdate === 'agent_message_chunk' || u.sessionUpdate === 'agent_thought_chunk') && u.content && u.content.type === 'text' && !u.content.text) return;
      base.update(S, u);
    },

    reply(S, m) {
      const method = methodOf(m.id);
      if (m.error) {
        const why = errorWhy(m.error);
        base.reply(S, { ...m, error: { ...m.error, message: why } });
        return;
      }
      const r = m.result || {};
      if (/^session\/(new|load|resume)$/.test(method)) {
        const x = S.x;
        x.waits = false;
        S.reply(m.id, r, '');
        delete x.calls[m.id];
        const avail = (r.models && r.models.availableModels) || [];
        for (const o of avail) {
          const tokens = o._meta && o._meta.totalContextTokens;
          if (tokens) x.sizes[o.modelId] = tokens;
        }
        this.replayed(S);
        Object.assign(x, {
          step: 'settings',
          mode: PROC_MODES.has(S.info.mode) ? S.info.mode : 'default',
          model: r.models && r.models.currentModelId,
        });
        S.quiet();
        const chosen = S.info.effort;
        const title = r._meta && r._meta['x.ai/sessionDetail'] && r._meta['x.ai/sessionDetail'].title;
        S.patch({
          nativeId: r.sessionId || (r._meta && r._meta.sessionId) || x.resume,
          login: false,
          error: null,
          models: avail.map((o) => ({ id: o.modelId, name: o.name, about: o.description })),
          modes: MODES,
          model: S.info.model || x.model || null,
          mode: S.info.mode || 'default',
          ...(title && !S.info.title ? { title } : {}),
          ...effortOf(S, r.configOptions),
          ...(chosen ? { effort: chosen } : {}),
        });
        return;
      }
      if (method === 'session/set_config_option') {
        const call = S.x.calls[m.id] || {};
        delete S.x.calls[m.id];
        S.reply(m.id, r, '');
        S.patch(effortOf(S, r.configOptions, call.value));
        return;
      }
      if (method === 'session/prompt') {
        if (r._meta && typeof r._meta.totalTokens === 'number') patchContext(S, r._meta.totalTokens);
        // Permission denial terminates the turn with stopReason "cancelled" + cancellationCategory "PermissionRejected": do not double-report "Stopped."
        if (r.stopReason === 'cancelled' && r._meta && r._meta.cancellationCategory === 'PermissionRejected') {
          S.reply(m.id, r, '');
          base.turnEnded(S, m.id);
          return;
        }
      }
      base.reply(S, m);
    },

    // Drop noisy `_x.ai/*` progress/housekeeping notifications, keep only the latest state updates, and coalesce text/thought chunks
    // (preserving the latest `_meta.totalTokens` so a trimmed log folds to the exact same state).
    trim(lines) {
      const last = {};
      const stateKey = (l) => {
        if (l.d !== 'o' || l.v.method !== 'session/update' || !l.v.params || !l.v.params.update) return '';
        const su = l.v.params.update.sessionUpdate;
        return STATE_UPDATES.has(su) ? `${l.v.params.sessionId || ''}:${su}` : '';
      };
      for (const l of lines) {
        const k = stateKey(l);
        if (k) last[k] = l;
      }
      const out = [];
      let open = null;
      for (const l of lines) {
        if (l.d === 'o' && l.v.method && l.v.method.startsWith('_x.ai/') && l.v.id === undefined) {
          if (l.v.method !== '_x.ai/session_notification') continue;
          const su = l.v.params && l.v.params.update && l.v.params.update.sessionUpdate;
          if (!KEEP_XAI_UPDATES.has(su)) continue;
        }
        const k = stateKey(l);
        if (k && last[k] !== l) continue;
        const u = l.d === 'o' && l.v.method === 'session/update' && l.v.params ? l.v.params.update : null;
        const piece = u && /^agent_.*_chunk$/.test(u.sessionUpdate) && u.content && u.content.type === 'text';
        const sid = (l.v && l.v.params && l.v.params.sessionId) || '';
        const key = piece ? `${sid}:${u.sessionUpdate}:${u.messageId || ''}` : '';
        if (piece && open && open.key === key) {
          open.line.v.params.update.content.text += u.content.text;
          if (l.v.params._meta && typeof l.v.params._meta.totalTokens === 'number') {
            open.line.v.params._meta = { ...(open.line.v.params._meta || {}), totalTokens: l.v.params._meta.totalTokens };
          }
          continue;
        }
        const line = piece ? structuredClone(l) : l;
        open = piece ? { key, line } : null;
        out.push(line);
      }
      return out;
    },
  };
  return self;
};
