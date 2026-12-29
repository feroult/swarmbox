// Claude Code in the Chat (docs/chat-mode.md): the unmodified program in its program mode, stream-json both ways. The messages are typed
// in sdk.d.ts of @anthropic-ai/claude-agent-sdk (read, not shipped). Its transcript is written in almost the same words, so one reader
// serves the live messages, the older conversations and what happened in the terminal.
import { randomUUID } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

const KIND = {
  Read: 'read', Edit: 'edit', Write: 'edit', NotebookEdit: 'edit', Bash: 'execute', Grep: 'search', Glob: 'search', WebFetch: 'fetch',
  WebSearch: 'search', Task: 'agent', Agent: 'agent', AskUserQuestion: 'question', ExitPlanMode: 'plan',
};
const MODES = [
  { id: 'default', name: 'Ask', about: 'Asks before edits and commands', role: 'ask' },
  { id: 'acceptEdits', name: 'Accept edits', about: 'Edits files without asking', role: 'edits' },
  { id: 'plan', name: 'Plan', about: 'Reads and plans, changes nothing', role: 'plan' },
  { id: 'auto', name: 'Auto', about: 'A classifier decides what to ask', role: 'auto' },
  { id: 'bypassPermissions', name: 'Auto-approve', about: 'Never asks (the box is the sandbox)', role: 'bypass' },
];
// Commands that only do something in its own screen
const TERMINAL_ONLY = new Set(['login', 'logout', 'resume', 'permissions', 'hooks', 'memory', 'status', 'rewind', 'theme', 'vim', 'ide',
  'export', 'copy', 'cost', 'review', 'plugin', 'exit', 'quit', 'config', 'help', 'doctor']);
const TRANSCRIPT = /^(user|assistant|system|ai-title)$/;
const REFUSED = /doesn't want to proceed|user refused|user closed|wants to keep planning/i;
const NOT_A_PROMPT = /^<(system-reminder|task-notification|local-command-caveat)/;
const HEAD = 1 << 16; // bytes read of an older transcript to find its first prompt
const unpasted = (text) => text.replace(/<\/?pasted_content\b[^>]*>/g, '').trim(); // the marks it puts around what a person pasted

// A tool's result as a person reads it: without the marks and the words that are for the model alone.
const FRAME = /\[Subagent hand-back\][\s\S]*?The report follows:\n/;
function readable(name, raw) {
  let out = raw.replace(/<\/?tool_use_error>/g, '').replace(/\n?Shell cwd was reset to [^\n]*\s*$/, '');
  if (kindOf(name) === 'agent') {
    const framed = FRAME.exec(out);
    if (framed) out = out.slice(framed.index + framed[0].length).replace(/^ {2}/gm, '');
    out = out.replace(/\n?agentId: \S+ \([\s\S]*$/, '').replace(/\n?<usage>[\s\S]*?<\/usage>\s*$/, '').trim();
  }
  // too long for the model: where it went, without what the model must do about it
  if (/^Error: result \([\d,]+ characters/.test(out)) out = out.split('\n')[0];
  const code = name === 'Bash' ? /^Exit code (\d+)\n?/.exec(out) : null;
  if (code) return { output: out.slice(code[0].length), exit: Number(code[1]) };
  const found = name === 'WebSearch' ? /^Links: (\[.*\])$/m.exec(out) : null;
  if (found) {
    try { return { output: '', links: JSON.parse(found[1]).filter((l) => /^https?:/.test(l.url)).map((l) => ({ title: String(l.title || l.url), url: l.url })) }; } catch (_) { /* as it came */ }
  }
  return { output: out };
}

const kindOf = (name) => KIND[name] || (name.startsWith('mcp__') ? 'mcp' : 'other');
const flat = (c) => (typeof c === 'string' ? c : (c || []).map((b) => (b.type === 'text' ? b.text : '')).filter(Boolean).join('\n'));
const titleOf = (name, i = {}) => {
  const s = i.file_path || i.notebook_path || i.command || i.pattern || i.url || i.query || i.description || i.skill || '';
  return s ? String(s).split('\n')[0].slice(0, 200) : name;
};
// A job goes by its description, and one with none by its whole command: its first line, cut, is its name.
const jobName = (s) => String(s || '').trim().split('\n')[0].slice(0, 120);
const control = (request, key = randomUUID()) => ({
  v: { type: 'control_request', request_id: `${request.subtype}#${key}`, request }, w: `${request.subtype}#${key}`,
});

// The windows of a plan, as it names them. It tells them with /usage (percent, a date) and beside each answer (a fraction, seconds).
const WINDOWS = { five_hour: '5 hours', seven_day: '7 days', seven_day_opus: '7 days, Opus', seven_day_sonnet: '7 days, Sonnet' };
const limitsOf = (list, whole) => Object.entries(list || {}).filter(([k, l]) => WINDOWS[k] && l && typeof l.utilization === 'number')
  .map(([k, l]) => ({ name: WINDOWS[k], used: l.utilization / whole, resets: whole === 1 ? l.resetsAt * 1000 : Date.parse(l.resets_at) || null }));

export default ({ hunks, usageText, env, maxOutput }) => {
  const root = () => path.join(env.CLAUDE_CONFIG_DIR || path.join(env.HOME, '.claude'), 'projects');
  const folder = (cwd) => path.join(root(), cwd.replace(/[^a-zA-Z0-9]/g, '-'));

  // How a transcript begins: whether anything was said in it, and its first prompt ('' when that has no words: a picture, a command). It
  // reads on while nothing was said, for what stands before the first prompt can be long.
  function opening(file) {
    const fd = fs.openSync(file, 'r');
    try {
      const { size } = fs.fstatSync(fd);
      for (let want = HEAD; ; want *= 4) {
        const buf = Buffer.alloc(Math.min(want, size));
        const lines = buf.toString('utf8', 0, fs.readSync(fd, buf, 0, buf.length, 0)).split('\n');
        let begun = false;
        for (const l of lines) {
          let m;
          try { m = JSON.parse(l); } catch (_) { continue; }
          if (!m || m.isMeta || m.isSidechain || !m.message) continue;
          if (m.type === 'assistant') begun = true;
          if (m.type !== 'user') continue;
          const text = unpasted(flat(m.message.content));
          if (text.startsWith('<')) continue; // a command or a note of its own
          begun = true;
          if (text) return { begun, title: text.replace(/\s+/g, ' ').slice(0, 80) };
        }
        if (begun || want >= size) return { begun, title: '' };
      }
    } finally { fs.closeSync(fd); }
  }

  // A piece of a file has no line numbers until the edit is done.
  const loose = (list) => list.map((h) => ({ ...h, oldStart: 0, newStart: 0 }));
  const diffsOf = (name, i, r) => {
    const done = r && r.structuredPatch && r.structuredPatch.length ? r.structuredPatch : null;
    if (name === 'Edit') return [{ path: i.file_path, hunks: done || loose(hunks(i.old_string, i.new_string)) }];
    if (name === 'Write') return [{ path: i.file_path, hunks: done || hunks((r && r.originalFile) || '', i.content) }];
    if (name === 'NotebookEdit' && i.new_source) return [{ path: i.notebook_path, hunks: loose(hunks('', i.new_source)) }]; // the cell as it is now
    return undefined;
  };
  const questionsOf = (input) => (input.questions || []).map((q) => ({
    id: q.question, header: q.header, text: q.question, multi: Boolean(q.multiSelect), free: true,
    options: (q.options || []).map((o) => ({ id: o.label, label: o.label, about: o.description, preview: o.preview })),
  }));
  const alwaysLabel = (s) => {
    if (s.type === 'setMode') return { label: 'Allow all edits', role: 'edits' };
    if (s.type === 'addDirectories') return { label: 'Allow this folder', role: 'folder' };
    const what = (s.rules || []).map((r) => r.ruleContent || r.toolName).join(', ');
    return { label: `Always allow ${what}`, role: 'always', what };
  };
  const effortsOf = (models, id) => (models.find((m) => m.id === (id || 'default')) || {}).efforts || [];

  // Its /usage waits for the turn to end; the same numbers by its control channel do not.
  async function usage(S, args, { ask }) {
    let r;
    try { r = await ask(control({ subtype: 'get_usage' })); } catch (err) {
      if (err.code === 'refused') return null; // one that does not know the request: its own command
      throw err;
    }
    const { session = {} } = r;
    const told = limitsOf(r.rate_limits, 100);
    return usageText({
      context: S.info.context, cost: session.total_cost_usd ?? null,
      limits: told.length ? told : limitsOf(S.info.limit && S.info.limit.unifiedWindows, 1),
      models: Object.entries(session.model_usage || {}).map(([name, m]) => ({ name, input: m.inputTokens, output: m.outputTokens, cached: m.cacheReadInputTokens, cost: m.costUSD })),
    });
  }

  return {
    commands: { usage, cost: usage, stats: usage },
    can: { images: true, cost: true, plan: true, helpers: true, tasks: true, deny_words: true },
    modes: MODES,
    ask: 'default',
    bypass: 'bypassPermissions',

    command: (S, launch, resume) => ({
      args: [
        '-p', '--input-format', 'stream-json', '--output-format', 'stream-json', '--verbose', '--include-partial-messages',
        '--replay-user-messages', '--permission-prompt-tool', 'stdio', '--allow-dangerously-skip-permissions',
        '--permission-mode', S.info.mode || 'default', ...(S.info.model && S.info.model !== 'default' ? ['--model', S.info.model] : []),
        ...launch.mcp, ...launch.context, ...(resume ? ['--resume', resume.id] : []),
      ],
      env: { CLAUDE_CODE_EMIT_SESSION_STATE_EVENTS: '1' },
    }),
    // Closed (chat/closed.mjs): no program of its own, no settings but these, no hooks, no commands; what is not allowed is refused without asking. It
    // reaches its servers' calls by their full names only, and says so to itself. Its instructions count from when they change (snapshot off): by default it
    // goes on with those the conversation began with.
    closed(S, { profile, home, write }, resume) {
      const calls = profile.servers.flatMap((s) => s.calls.map((c) => `mcp__${s.name}__${c}`));
      const how = calls.length ? `\n\nWhat you can call, by the exact names you call them: ${calls.join(', ')}. These instructions name them without the prefix; always call the full name: a bare name is refused and does nothing.` : '';
      const mcp = write('config/servers.json', JSON.stringify({ mcpServers: Object.fromEntries(profile.servers.map(({ name, command, args, env: e }) => [name, { command, args, env: e }])) }));
      return {
        args: [
          '-p', '--input-format', 'stream-json', '--output-format', 'stream-json', '--verbose', '--include-partial-messages', '--replay-user-messages',
          '--tools', '', '--strict-mcp-config', '--mcp-config', mcp, ...(calls.length ? ['--allowedTools', calls.join(',')] : []), '--permission-mode', 'dontAsk',
          '--setting-sources', '', '--settings', '{"disableAllHooks":true}', '--disable-slash-commands', '--system-prompt-snapshot', 'off', '--system-prompt-file', write('config/instructions.md', profile.instructions + how),
          ...(S.info.model && S.info.model !== 'default' ? ['--model', S.info.model] : []), ...(resume ? ['--resume', resume.id] : []),
        ],
        env: { CLAUDE_CONFIG_DIR: home.config, CLAUDE_CODE_EMIT_SESSION_STATE_EVENTS: '1' },
      };
    },
    terminal: (S) => {
      const yolo = S.info.mode === 'bypassPermissions';
      return { yolo, args: [...(S.info.nativeId ? ['--resume', S.info.nativeId] : []), ...(yolo ? [] : ['--permission-mode', S.info.mode || 'default'])] };
    },

    // ---- its own record of a conversation
    record: (S) => (S.info.nativeId ? path.join(folder(S.info.cwd), `${S.info.nativeId}.jsonl`) : null),
    wanted: (line) => TRANSCRIPT.test(line.type || '') && !line.isSidechain,
    kept(S) { return Boolean(this.record(S)) && fs.existsSync(this.record(S)); },
    past(cwd) {
      const dir = folder(cwd);
      let files = [];
      try { files = fs.readdirSync(dir).filter((f) => f.endsWith('.jsonl')); } catch (_) { return []; }
      return files.map((f) => ({ id: f.slice(0, -6), at: fs.statSync(path.join(dir, f)).mtimeMs, file: path.join(dir, f) }))
        .sort((a, b) => b.at - a.at).slice(0, 40)
        .map(({ id, at, file }) => ({ id, at, ...opening(file) })).filter((c) => c.begun).map(({ id, at, title }) => ({ id, at, title }));
    },
    begun: (file) => { try { return opening(file).begun; } catch (err) { if (err.code === 'ENOENT') return false; throw err; } },

    // ---- to the agent
    begin(S) {
      S.x = { calls: {}, refuse: {}, message: {}, tools: {}, turns: 0, jobs: {}, spent: S.info.cost || 0 };
      S.patch({ mode: S.info.mode || 'default' });
    },
    next(S) {
      const { x } = S;
      const out = Object.entries(x.refuse).map(([id, error]) => ({
        v: { type: 'control_response', response: { subtype: 'error', request_id: id, error } }, w: `refuse:${id}`,
      }));
      if (!x.hello) out.push(control({ subtype: 'initialize' }, 0));
      if (x.known && S.info.effort && x.effort !== S.info.effort) out.push(control({ subtype: 'apply_flag_settings', settings: { effortLevel: S.info.effort } }, `start:${S.info.effort}`));
      if (x.context && !S.info.turn) out.push(control({ subtype: 'get_context_usage' }, x.turns));
      return out;
    },
    ready: (S) => Boolean(S.x.known),
    prompt: (S, want) => ({
      v: {
        type: 'user', uuid: want.id, parent_tool_use_id: null,
        message: {
          role: 'user',
          content: want.images && want.images.length
            ? [...want.images.map((i) => ({ type: 'image', source: { type: 'base64', media_type: i.mime, data: i.data } })), ...(want.text ? [{ type: 'text', text: want.text }] : [])]
            : want.text,
        },
      },
      w: want.id,
    }),
    stop: () => [control({ subtype: 'interrupt' })],
    setModel: (S, model) => [control({ subtype: 'set_model', model })],
    setMode: (S, mode) => [control({ subtype: 'set_permission_mode', mode })],
    setEffort: (S, effortLevel) => [control({ subtype: 'apply_flag_settings', settings: { effortLevel } })],
    stopTask: (S, id) => [control({ subtype: 'stop_task', task_id: id })],
    answer(S, ask, r) {
      const { input, permission_suggestions: suggestions } = ask.raw;
      const allow = (more) => ({ behavior: 'allow', updatedInput: input, ...more });
      const deny = (message) => ({ behavior: 'deny', message: r.text || message });
      let response;
      if (ask.kind === 'question') {
        response = r.option === 'cancel' || r.option === 'deny' ? { behavior: 'deny', message: 'The user closed the question without answering.' }
          : allow({ updatedInput: { ...input, answers: Object.fromEntries(ask.questions.map((q) => [q.id, [].concat((r.answers || {})[q.id] ?? []).join(', ')])) } });
      } else if (r.option === 'deny' || r.option === 'cancel') {
        response = deny(ask.kind === 'plan' ? 'The user wants to keep planning.' : 'The user refused this.');
      } else if (ask.kind === 'plan') response = allow({ updatedPermissions: [{ type: 'setMode', mode: r.option, destination: 'session' }] });
      else response = allow(r.option === 'always' ? { updatedPermissions: suggestions } : {});
      return { v: { type: 'control_response', response: { subtype: 'success', request_id: ask.id, response } }, w: `answer:${ask.id}` };
    },

    sent(S, m) {
      const { x } = S;
      if (m.type === 'user') {
        const c = m.message.content;
        const images = typeof c === 'string' ? [] : c.filter((b) => b.type === 'image').map((b) => S.image(b.source.media_type, b.source.data));
        S.set(m.uuid, { type: 'user', text: flat(c), ...(images.length ? { images } : {}), waiting: S.info.turn });
        S.patch({ turn: true, error: null, login: false, ...(S.info.turn ? {} : { activity: 'thinking' }) });
      } else if (m.type === 'control_request') {
        const { subtype } = m.request;
        x.calls[m.request_id] = m.request;
        if (subtype === 'initialize') x.hello = true;
        if (subtype === 'get_context_usage') x.context = false;
        if (subtype === 'apply_flag_settings') x.effort = m.request.settings.effortLevel;
        if (subtype === 'interrupt') S.patch({ activity: 'stopping' });
      } else if (m.type === 'control_response') {
        const { request_id: id, response } = m.response;
        delete x.refuse[id];
        const a = S.asks.get(id);
        if (!a) return;
        if (S.has(a.tool)) {
          const answers = a.kind === 'question' ? { answers: (response.updatedInput && response.updatedInput.answers) || null } : {};
          S.set(a.tool, { status: response.behavior === 'deny' ? 'denied' : 'running', ...answers });
        }
        S.unask(id);
      }
    },

    // ---- from the agent
    got(S, m) {
      const parent = m.parent_tool_use_id || undefined;
      switch (m.type) {
        case 'control_response': this.reply(S, m.response); break;
        case 'control_request': this.request(S, m); break;
        case 'control_cancel_request': S.unask(m.request_id); break;
        case 'stream_event': this.stream(S, m.event, parent); break;
        case 'assistant': this.assistant(S, m, parent); break;
        case 'user': this.user(S, m, parent); break;
        case 'result':
          S.patch({ cost: S.x.spent + m.total_cost_usd }); // it counts from its start: the conversation had others before
          if (m.is_error && m.subtype !== 'success' && !/abort/.test(m.terminal_reason || '')) {
            const why = (m.errors || [m.subtype]).join('\n');
            S.notice('agent_error', why, { level: 'error', why });
          }
          break;
        case 'conversation_reset':
          S.wipe();
          S.patch({ nativeId: m.new_conversation_id, title: '' });
          S.notice('cleared', 'New conversation. The one before stays in the history.');
          break;
        case 'tool_progress': if (S.has(m.tool_use_id)) S.set(m.tool_use_id, { seconds: Math.round(m.elapsed_time_seconds) }); break;
        case 'rate_limit_event': S.patch({ limit: m.rate_limit_info }); break;
        case 'system': this.system(S, m); break;
        default:
      }
    },

    reply(S, { request_id: id, response: r = {}, error }) {
      const { x } = S;
      const q = x.calls[id];
      if (!q) return;
      delete x.calls[id];
      S.reply(id, r, error);
      if (error) {
        if (q.subtype === 'initialize') { x.known = true; S.patch({ error }); }
        if (!/^get_/.test(q.subtype)) S.notice('agent_error', error, { level: 'error', why: error });
        return;
      }
      if (q.subtype === 'initialize') {
        const models = (r.models || []).map((o) => ({ id: o.value, name: o.displayName, about: o.description, efforts: o.supportedEffortLevels || [] }));
        x.known = true;
        x.context = true;
        S.patch({
          models, efforts: effortsOf(models, S.info.model),
          commands: (r.commands || []).filter((c) => !TERMINAL_ONLY.has(c.name)).map((c) => ({ name: c.name, about: c.description, hint: c.argumentHint })),
        });
      } else if (q.subtype === 'set_model') S.patch({ model: q.model, efforts: effortsOf(S.info.models, q.model) });
      else if (q.subtype === 'set_permission_mode') S.patch({ mode: r.mode || q.mode });
      else if (q.subtype === 'apply_flag_settings') S.patch({ effort: q.settings.effortLevel });
      else if (q.subtype === 'get_context_usage') {
        S.patch({ context: { used: r.totalTokens, size: r.maxTokens, parts: (r.categories || []).filter((c) => c.kind === 'used').map((c) => ({ name: c.name, tokens: c.tokens })) } });
      }
    },

    // It asks: may this tool run, a question, a plan. Anything else is refused, or it would wait for ever.
    request(S, m) {
      const r = m.request;
      if (r.subtype !== 'can_use_tool') { S.x.refuse[m.request_id] = 'not supported by this client'; return; }
      if (S.has(r.tool_use_id)) S.set(r.tool_use_id, { status: 'pending' });
      const base = { id: m.request_id, tool: r.tool_use_id, raw: r, name: r.tool_name, title: titleOf(r.tool_name, r.input), why: r.decision_reason };
      if (r.tool_name === 'AskUserQuestion') S.ask({ ...base, kind: 'question', questions: questionsOf(r.input) });
      else if (r.tool_name === 'ExitPlanMode') {
        S.ask({
          ...base, title: 'The plan is ready', kind: 'plan', text: r.input.plan || '',
          options: [
            { id: 'acceptEdits', label: 'Approve, accept edits', role: 'plan_edits' },
            { id: 'default', label: 'Approve, ask for edits', role: 'plan_ask' },
            { id: 'deny', label: 'Keep planning', role: 'plan_keep' },
          ],
        });
      } else {
        const s = (r.permission_suggestions || [])[0];
        S.ask({
          ...base, kind: 'permission', diffs: diffsOf(r.tool_name, r.input), command: r.input.command, about: r.input.description,
          input: r.input.command || r.input.file_path ? undefined : r.input,
          options: [{ id: 'allow', label: 'Allow', role: 'allow' }, ...(s ? [{ id: 'always', ...alwaysLabel(s) }] : []), { id: 'deny', label: 'Deny', role: 'deny' }],
        });
      }
    },

    system(S, m) {
      const { x } = S;
      switch (m.subtype) {
        case 'init': S.patch({ nativeId: m.session_id, model: S.info.model || 'default', realModel: m.model, mode: m.permissionMode }); break;
        case 'session_state_changed': {
          const idle = m.state === 'idle';
          if (idle && S.info.turn) { x.turns += 1; x.context = true; }
          S.patch({ turn: !idle, ...(idle ? { activity: '' } : {}) });
          if (idle) for (const it of S.items) if (it.live || it.waiting) S.set(it.id, { live: false, waiting: false });
          break;
        }
        case 'status':
          S.patch({ activity: m.status === 'compacting' ? 'compacting' : m.status === 'requesting' ? 'thinking' : '', ...(m.permissionMode ? { mode: m.permissionMode } : {}) });
          break;
        case 'compact_boundary': S.notice('compacted', 'Context compacted.', { before: m.compact_metadata && m.compact_metadata.pre_tokens }); break;
        case 'api_retry': S.patch({ activity: `retry:${m.attempt}` }); break;
        case 'background_tasks_changed': S.patch({ tasks: m.tasks.filter((t) => !t.ambient).map((t) => ({ id: t.task_id, name: jobName(t.description), kind: t.task_type })) }); break;
        case 'task_started': x.jobs[m.task_id] = { name: jobName(m.description), back: Boolean(m.is_backgrounded) }; break;
        // The end of what ran in the background. A helper's words belong in its card. What the agent waited for
        // needs no line at all: a plain command that takes some seconds is told of here too, just before its result.
        case 'task_notification': {
          const job = x.jobs[m.task_id];
          delete x.jobs[m.task_id];
          const it = S.get(m.tool_use_id);
          const waited = job && !job.back && it && !it.back && (it.kind === 'agent' || it.status === 'running');
          if (it && it.back) {
            const code = /\(exit code (\d+)\)/.exec(m.summary || '');
            S.set(it.id, { back: false, status: { completed: 'done', failed: 'failed' }[m.status] || 'stopped', ...(code && Number(code[1]) ? { exit: Number(code[1]) } : {}), ...(it.kind === 'agent' && m.summary ? { output: m.summary.slice(0, maxOutput) } : {}) });
          }
          if (waited) break;
          const what = (job && job.name) || jobName((it && it.about) || m.summary);
          S.notice('task', `Background task ${m.status}: ${what}`, { status: m.status, what });
          break;
        }
        case 'commands_changed':
          if (m.commands) S.patch({ commands: m.commands.map((c) => (typeof c === 'string' ? { name: c } : { name: c.name, about: c.description })).filter((c) => !TERMINAL_ONLY.has(c.name)) });
          break;
        case 'local_command_output': if (m.content && m.content.trim() !== 'Compacted') S.notice('said', m.content); break;
        case 'permission_denied': S.set(m.tool_use_id, { status: 'denied', output: m.message }); break;
        case 'informational': case 'notification': if (m.content || m.text) S.notice('said', m.content || m.text); break;
        default:
      }
    },

    // The pieces of a message while it is written: its blocks are `<message>:<index>`.
    stream(S, e, parent) {
      const { x } = S;
      const who = parent || '';
      if (e.type === 'message_start') { x.message[who] = e.message.id; return; }
      const id = `${x.message[who]}:${e.index}`;
      if (e.type === 'content_block_start') {
        const b = e.content_block;
        if (b.type === 'text' || b.type === 'thinking') S.set(id, { type: b.type === 'text' ? 'text' : 'thought', text: '', live: true, parent });
        else if (b.type === 'tool_use') {
          x.tools[id] = b.id;
          S.set(b.id, { type: 'tool', name: b.name, kind: kindOf(b.name), title: b.name, status: 'writing', typing: '', ...(b.name === 'ToolSearch' ? { hidden: true } : {}), parent });
        }
        if (!parent) S.patch({ activity: b.type === 'thinking' ? 'thinking' : b.type === 'text' ? 'writing' : `tool:${b.name}` });
      } else if (e.type === 'content_block_delta') {
        const d = e.delta;
        if (d.type === 'text_delta') S.append(id, 'text', d.text);
        else if (d.type === 'thinking_delta') S.append(id, 'text', d.thinking);
        else if (d.type === 'input_json_delta') S.append(x.tools[id], 'typing', d.partial_json);
      } else if (e.type === 'content_block_stop') {
        const it = S.get(id); // a thought may come with no words, and then nothing else says that it is over
        if (it && it.type === 'thought' && it.live) S.set(id, { live: false });
      }
    },

    // A whole block: it takes the place of its pieces.
    assistant(S, m, parent) {
      for (const [n, b] of (m.message.content || []).entries()) {
        if (b.type === 'tool_use') {
          const was = S.get(b.id);
          S.set(b.id, {
            type: 'tool', name: b.name, kind: kindOf(b.name), title: titleOf(b.name, b.input), about: b.input && b.input.description, input: b.input,
            status: was && was.status !== 'writing' ? was.status : 'running', typing: undefined, diffs: diffsOf(b.name, b.input),
            ...(b.name === 'AskUserQuestion' ? { questions: questionsOf(b.input) } : {}), ...(b.name === 'ExitPlanMode' ? { plan: b.input.plan } : {}), ...(/\/\.claude\/plans\//.test((b.input && b.input.file_path) || '') ? { hidden: true } : {}), ...(b.name === 'ToolSearch' ? { hidden: true } : {}), parent,
          });
          continue;
        }
        const text = b.text ?? b.thinking;
        const type = b.type === 'text' ? 'text' : b.type === 'thinking' ? 'thought' : null;
        if (!type || !text) continue;
        if (m.error || m.isApiErrorMessage) {
          const login = m.error === 'authentication_failed';
          S.patch({ login, error: text });
          S.notice(login ? 'login' : 'agent_error', text, { level: 'error', why: text });
          continue;
        }
        const open = S.items.findLast((i) => i.live && i.type === type && i.id.startsWith(`${m.message.id}:`));
        S.set(open ? open.id : `${m.uuid}:${n}`, { type, text, live: false, parent, ...(m.aborted ? { cut: true } : {}) });
      }
    },

    user(S, m, parent) {
      const c = m.message.content;
      if (m.isReplay && S.has(m.uuid)) { S.set(m.uuid, { waiting: false }); return; }
      for (const b of typeof c === 'string' ? [{ type: 'text', text: c }] : c) {
        if (b.type === 'tool_result') this.result(S, m, b);
        else if (b.type === 'text' && !parent && !m.isMeta && !m.isSynthetic) this.said(S, m, b.text);
      }
    },
    result(S, m, b) {
      const it = S.get(b.tool_use_id);
      if (!it) return;
      const r = m.tool_use_result ?? m.toolUseResult;
      // a helper sent to the background answers with words meant for the model alone: its own end is told later (task_notification)
      const back = Boolean(r && (r.isAsync || r.backgroundTaskId));
      const waits = back && !('toolUseResult' in m); // its end is told later, but never in a transcript
      const raw = back ? '' : flat(b.content);
      const { output: out, ...more } = readable(it.name, raw);
      const pictures = Array.isArray(b.content) ? b.content.filter((p) => p.type === 'image' && p.source && p.source.data) : [];
      const failed = it.status === 'denied' || REFUSED.test(out) ? 'denied' : 'failed';
      S.set(it.id, {
        status: b.is_error ? failed : waits ? 'running' : 'done', output: out.slice(0, maxOutput), ...more, ...(waits ? { back: true } : {}), ...(it.name === 'Write' && r && r.type === 'create' ? { created: true } : {}), diffs: diffsOf(it.name, it.input || {}, r) || it.diffs,
        ...(r && r.answers ? { answers: r.answers } : {}),
        ...(pictures.length ? { images: pictures.map((p) => S.image(p.source.media_type, p.source.data)) } : {}),
      });
    },
    said(S, m, text) {
      const out = text.match(/^<local-command-std(?:out|err)>([\s\S]*?)<\/local-command-std/);
      if (out) {
        const clean = out[1].replace(/\x1b\[[0-9;]*m/g, '').trim();
        if (clean && clean !== 'Compacted') S.notice('said', clean); // that one has its own line
      } else if (/^\[Request interrupted/.test(text)) {
        S.settle();
        S.notice('stopped', 'Stopped.');
      } else if (!NOT_A_PROMPT.test(text)) {
        const cmd = text.match(/<command-name>(.*?)<\/command-name>[\s\S]*?<command-args>([\s\S]*?)<\/command-args>/);
        S.set(m.uuid, { type: 'user', text: cmd ? `${cmd[1]} ${cmd[2]}`.trim() : unpasted(text), waiting: false });
      }
    },

    // A line of its transcript.
    history(S, m) {
      if (m.type === 'assistant') this.assistant(S, m);
      else if (m.type === 'user') this.user(S, m);
      else if (m.type === 'system' && m.subtype === 'compact_boundary') S.notice('compacted', 'Context compacted.');
      else if (m.type === 'ai-title' && m.aiTitle) S.patch({ title: m.aiTitle });
    },

    // The log without what it repeats: the pieces of a block that came whole afterwards, its housekeeping, and of what is said again at
    // every turn (its set-up, its settings, the use of the context, the cost), all but the last word.
    trim(lines) {
      const last = {};
      const runs = new Map(); // each line, in which start of the program
      let run = 0;
      for (const l of lines) { if (l.d === 'start') run += 1; runs.set(l, run); }
      const repeated = (l) => {
        if (l.d !== 'o') return '';
        const { type, subtype } = l.v;
        if (type === 'system' && subtype === 'init') return 'init';
        if (type === 'result' && !l.v.is_error) return `result ${runs.get(l)}`; // each start of it counts its cost from zero
        const m = type === 'control_response' && l.v.response.subtype === 'success' ? /^(initialize|get_context_usage)#/.exec(l.v.response.request_id) : null;
        return m ? m[1] : '';
      };
      for (const l of lines) last[repeated(l)] = l;
      const at = {};
      const whole = new Set();
      const blockOf = (l, k) => {
        const { event: e, parent_tool_use_id: p } = l.v;
        if (e.type === 'message_start') at[p || ''] = e.message.id;
        return e.index === undefined ? null : `${k}${p || ''}/${at[p || '']}/${e.index}`;
      };
      const isPiece = (l) => l.d === 'o' && l.v.type === 'stream_event';
      for (const l of lines) {
        if (isPiece(l) && l.v.event.type === 'content_block_stop') whole.add(blockOf(l, `${runs.get(l)}:`)); else if (isPiece(l)) blockOf(l, '');
      }
      return lines.filter((l) => {
        if (l.d === 'o' && l.v.type === 'command_lifecycle') return false;
        if (l.d === 'o' && l.v.subtype === 'status' && !l.v.permissionMode) return false;
        if (repeated(l) && last[repeated(l)] !== l) return false;
        if (!isPiece(l)) return true;
        const { type } = l.v.event;
        if (type === 'message_start') { blockOf(l, ''); return true; }
        const block = blockOf(l, `${runs.get(l)}:`);
        return block !== null && !whole.has(block);
      });
    },
  };
};
