// Claude Code, unmodified, in its program mode (stream-json both ways; the messages are typed in @anthropic-ai/claude-agent-sdk, sdk.d.ts).
import { randomUUID } from 'node:crypto';
import fs from 'node:fs';
import { hunks } from './diff.mjs';

const HOME = process.env.HOME;
const KIND = { Read: 'read', Edit: 'edit', Write: 'edit', NotebookEdit: 'edit', Bash: 'execute', Grep: 'search', Glob: 'search', WebFetch: 'fetch', WebSearch: 'fetch', Task: 'agent', Agent: 'agent', AskUserQuestion: 'question', ExitPlanMode: 'plan' };
const flat = (c) => (typeof c === 'string' ? c : (c || []).map((b) => (b.type === 'text' ? b.text : b.type === 'image' ? '[picture]' : '')).join('\n'));
const titleOf = (name, i = {}) => { const s = i.file_path || i.command || i.pattern || i.url || i.query || i.description || i.skill || ''; return s ? `${s}`.split('\n')[0].slice(0, 200) : name; };
const MODES = [['default', 'Ask', 'Asks before edits and commands'], ['acceptEdits', 'Accept edits', 'Edits files without asking'], ['plan', 'Plan', 'Reads and plans, changes nothing'], ['auto', 'Auto', 'A classifier decides what to ask'], ['bypassPermissions', 'Auto-approve', 'Never asks (the box is the sandbox)']].map(([id, name, about]) => ({ id, name, about }));
const req = (request) => ({ type: 'control_request', request_id: `${request.subtype}#${randomUUID().slice(0, 8)}`, request });
const loose = (h) => h.map((x) => ({ ...x, oldStart: 0, newStart: 0 })); // a piece of a file: its line numbers are not known yet
const diffOf = (name, i, r) => {
  if (name === 'Edit') return [{ path: i.file_path, hunks: r?.structuredPatch?.length ? r.structuredPatch : loose(hunks(i.old_string, i.new_string)) }];
  if (name === 'Write') return [{ path: i.file_path, hunks: r?.structuredPatch?.length ? r.structuredPatch : hunks(r?.originalFile || '', i.content) }];
  return undefined;
};

export default {
  addon: 'claude', label: 'Claude Code', modes: MODES, bypass: 'bypassPermissions',
  command: (S, resume) => ({ cmd: process.env.CLAUDE_BIN || `${HOME}/.local/bin/claude`, args: ['-p', '--input-format', 'stream-json', '--output-format', 'stream-json', '--verbose', '--include-partial-messages', '--replay-user-messages', '--permission-prompt-tool', 'stdio', '--allow-dangerously-skip-permissions', '--permission-mode', S.info.mode || 'default', ...(S.info.model && S.info.model !== 'default' ? ['--model', S.info.model] : []), ...(resume ? ['--resume', resume] : [])], env: { CLAUDE_CODE_EMIT_SESSION_STATE_EVENTS: '1' } }),
  terminal: (S) => `${HOME}/.local/bin/claude${S.info.nativeId && !S.info.login ? ` --resume ${S.info.nativeId}` : ''} --permission-mode ${S.info.mode || 'default'}`,
  record: (S) => `${HOME}/.claude/projects/${S.info.cwd.replace(/[^a-zA-Z0-9]/g, '-')}/${S.info.nativeId}.jsonl`,
  past(cwd) { const dir = `${HOME}/.claude/projects/${cwd.replace(/[^a-zA-Z0-9]/g, '-')}`; try { return fs.readdirSync(dir).filter((f) => f.endsWith('.jsonl')).map((f) => { const s = fs.statSync(`${dir}/${f}`); const text = fs.readFileSync(`${dir}/${f}`, 'utf8').split('\n').map((l) => { try { return JSON.parse(l); } catch { return {}; } }).find((m) => m.type === 'user' && !m.isMeta && typeof m.message?.content === 'string')?.message.content; return text && { id: f.slice(0, -6), title: text.slice(0, 80), at: s.mtimeMs }; }).filter(Boolean); } catch { return []; } },

  begin(S) { S.patch({ modes: MODES, mode: S.info.mode || 'default' }); S.x.ctl = {}; S.x.auto = {}; },
  // What is owed to the agent now; asked again after every live line, so it must follow from the state alone.
  next(S) { const out = Object.entries(S.x.auto).map(([request_id, error]) => ({ type: 'control_response', response: { subtype: 'error', request_id, error } })); if (!S.x.hello) out.unshift(req({ subtype: 'initialize' })); if (S.x.wantContext && !S.info.turn) out.push(req({ subtype: 'get_context_usage' })); return out; },
  ready: (S) => !!S.x.hello,
  prompt: (S, text, images = []) => [{ type: 'user', uuid: randomUUID(), parent_tool_use_id: null, message: { role: 'user', content: images.length ? [...images.map((i) => ({ type: 'image', source: { type: 'base64', media_type: i.mime, data: i.data } })), { type: 'text', text }] : text } }],
  stop: () => [req({ subtype: 'interrupt' })],
  setModel: (S, model) => [req({ subtype: 'set_model', model })],
  setMode: (S, mode) => [req({ subtype: 'set_permission_mode', mode })],
  setEffort: (S, effortLevel) => [req({ subtype: 'apply_flag_settings', settings: { effortLevel } })],
  stopTask: (S, task_id) => [req({ subtype: 'stop_task', task_id })],
  answer(S, ask, r) {
    const allow = (o) => ({ behavior: 'allow', updatedInput: ask.raw.input, ...o });
    let response;
    if (ask.kind === 'question') response = r.option === 'cancel' ? { behavior: 'deny', message: 'The user closed the question without answering.' } : allow({ updatedInput: { ...ask.raw.input, answers: Object.fromEntries(ask.questions.map((q) => [q.id, [].concat(r.answers[q.id] ?? []).join(', ')])) } });
    else if (r.option === 'deny') response = { behavior: 'deny', message: r.text || (ask.kind === 'plan' ? 'The user wants to keep planning.' : 'The user refused this.') };
    else if (ask.kind === 'plan') response = allow({ updatedPermissions: [{ type: 'setMode', mode: r.option, destination: 'session' }] });
    else response = allow(r.option === 'always' ? { updatedPermissions: ask.raw.permission_suggestions } : {});
    return [{ type: 'control_response', response: { subtype: 'success', request_id: ask.id, response } }];
  },

  sent(S, m) {
    if (m.type === 'user') { const c = m.message.content; S.set(m.uuid, { type: 'user', text: flat(typeof c === 'string' ? c : c.filter((b) => b.type === 'text')), images: typeof c === 'string' ? undefined : c.filter((b) => b.type === 'image').map((b) => `data:${b.source.media_type};base64,${b.source.data}`), waiting: true }); S.patch({ turn: true, error: null, login: false }); } else if (m.type === 'control_request') { S.x.ctl[m.request_id] = m.request; if (m.request.subtype === 'initialize') S.x.hello = 1; if (m.request.subtype === 'get_context_usage') S.x.wantContext = false; if (m.request.subtype === 'interrupt') S.patch({ activity: 'Stopping' }); } else if (m.type === 'control_response') { delete S.x.auto[m.response.request_id]; const a = S.asks.get(m.response.request_id); if (a && S.byId.has(a.tool)) S.set(a.tool, { status: m.response.response.behavior === 'deny' ? 'denied' : 'running' }); if (a?.kind === 'question') S.set(a.tool, { answers: m.response.response.updatedInput?.answers || null }); S.unask(m.response.request_id); }
  },

  got(S, m) {
    const parent = m.parent_tool_use_id || undefined;
    switch (m.type) {
      case 'control_response': {
        const { request_id: id, response: r, error } = m.response; const q = S.x.ctl[id]; if (!q) return;
        if (error) { S.notice(error, 'error'); return; }
        if (q.subtype === 'initialize') { S.patch({ commands: (r.commands || []).map((c) => ({ name: c.name, about: c.description, hint: c.argumentHint })), models: (r.models || []).map((o) => ({ id: o.value, name: o.displayName, about: o.description, efforts: o.supportedEffortLevels || [] })), account: r.account?.subscriptionType || r.account?.apiKeySource || null }); S.x.wantContext = true; }
        if (q.subtype === 'set_model') S.patch({ model: q.model });
        if (q.subtype === 'set_permission_mode') S.patch({ mode: r?.mode || q.mode });
        if (q.subtype === 'apply_flag_settings') S.patch({ effort: q.settings.effortLevel });
        if (q.subtype === 'get_context_usage') S.patch({ context: { used: r.totalTokens, size: r.maxTokens, parts: r.categories.filter((c) => c.kind === 'used').map((c) => ({ name: c.name, tokens: c.tokens })) } });
        return;
      }
      case 'control_request': {
        const r = m.request;
        if (r.subtype !== 'can_use_tool') { S.x.auto[m.request_id] = 'not supported by this client'; return; }
        if (S.byId.has(r.tool_use_id)) S.set(r.tool_use_id, { status: 'pending' });
        const base = { id: m.request_id, tool: r.tool_use_id, raw: r, name: r.tool_name, title: titleOf(r.tool_name, r.input), why: r.decision_reason };
        if (r.tool_name === 'AskUserQuestion') S.ask({ ...base, kind: 'question', questions: r.input.questions.map((q) => ({ id: q.question, header: q.header, text: q.question, multi: !!q.multiSelect, free: true, options: q.options.map((o) => ({ id: o.label, label: o.label, about: o.description, preview: o.preview })) })) });
        else if (r.tool_name === 'ExitPlanMode') S.ask({ ...base, kind: 'plan', text: r.input.plan || '', options: [{ id: 'acceptEdits', label: 'Approve, accept edits' }, { id: 'default', label: 'Approve, ask for edits' }, { id: 'deny', label: 'Keep planning' }] });
        else { const s = r.permission_suggestions?.[0]; S.ask({ ...base, kind: 'permission', diffs: diffOf(r.tool_name, r.input), command: r.input.command, options: [{ id: 'allow', label: 'Allow' }, ...(s ? [{ id: 'always', label: s.type === 'setMode' ? 'Allow all edits' : s.type === 'addDirectories' ? 'Allow this folder' : `Always allow ${(s.rules || []).map((x) => x.ruleContent || x.toolName).join(', ')}` }] : []), { id: 'deny', label: 'Deny' }] }); }
        return;
      }
      case 'control_cancel_request': S.unask(m.request_id); return;
      case 'stream_event': return this.stream(S, m.event, parent);
      case 'assistant': return this.assistant(S, m, parent);
      case 'user': return this.user(S, m, parent);
      case 'result':
        S.patch({ cost: m.total_cost_usd, activity: '' }); S.x.wantContext = true;
        if (m.is_error && m.subtype !== 'success' && !/abort/.test(m.terminal_reason || '')) S.notice((m.errors || [m.subtype]).join('\n'), 'error');
        return;
      case 'conversation_reset': S.wipe(); S.patch({ nativeId: m.new_conversation_id, title: '' }); S.notice('New conversation. The one before stays in the history.'); return;
      case 'tool_progress': if (S.byId.has(m.tool_use_id)) S.set(m.tool_use_id, { seconds: m.elapsed_time_seconds }); return;
      case 'rate_limit_event': S.patch({ limit: m.rate_limit_info }); return;
      case 'system': break;
      default: return;
    }
    switch (m.subtype) {
      case 'init': S.patch({ nativeId: m.session_id, model: S.info.model || 'default', realModel: m.model, mode: m.permissionMode }); return;
      case 'session_state_changed': S.patch({ turn: m.state !== 'idle', ...(m.state === 'idle' ? { activity: '' } : {}) }); if (m.state === 'idle') { for (const it of S.items) { if (it.live) S.set(it.id, { live: false }); if (it.waiting) S.set(it.id, { waiting: false }); } } return;
      case 'status': S.patch({ activity: m.status === 'compacting' ? 'Compacting' : m.status === 'requesting' ? 'Thinking' : '', ...(m.permissionMode ? { mode: m.permissionMode } : {}) }); return;
      case 'compact_boundary': S.notice(`Context compacted: ${m.compact_metadata.pre_tokens} tokens before${m.compact_metadata.post_tokens ? `, ${m.compact_metadata.post_tokens} after` : ''}.`); return;
      case 'api_retry': S.patch({ activity: `Retrying (${m.attempt})` }); return;
      case 'background_tasks_changed': S.patch({ tasks: m.tasks.filter((t) => !t.ambient).map((t) => ({ id: t.task_id, name: t.description, kind: t.task_type })) }); return;
      case 'task_notification': S.notice(`Background task ${m.status}: ${m.summary}`); return;
      case 'commands_changed': if (m.commands) S.patch({ commands: m.commands.map((c) => (typeof c === 'string' ? { name: c } : { name: c.name, about: c.description })) }); return;
      case 'local_command_output': S.notice(m.content); return;
      case 'permission_denied': S.set(m.tool_use_id, { status: 'denied', output: m.message }); return;
      case 'informational': case 'notification': if (m.content || m.text) S.notice(m.content || m.text); return;
      default:
    }
  },

  stream(S, e, parent) {
    const x = S.x; const k = parent || '';
    x.msg ??= {};
    if (e.type === 'message_start') { x.msg[k] = e.message.id; return; }
    const id = `${x.msg[k]}:${e.index}`; x.ids ??= {};
    if (e.type === 'content_block_start') {
      const b = e.content_block;
      if (b.type === 'text') S.set(id, { type: 'text', text: '', live: true, parent });
      else if (b.type === 'thinking') S.set(id, { type: 'thought', text: '', live: true, parent });
      else if (b.type === 'tool_use') { x.ids[id] = b.id; S.set(b.id, { type: 'tool', name: b.name, kind: KIND[b.name] || 'other', title: b.name, status: 'writing', typing: '', parent }); }
      S.patch({ activity: b.type === 'thinking' ? 'Thinking' : b.type === 'text' ? 'Writing' : b.name });
    } else if (e.type === 'content_block_delta') { const d = e.delta; if (d.type === 'text_delta') S.append(id, 'text', d.text); else if (d.type === 'thinking_delta') S.append(id, 'text', d.thinking); else if (d.type === 'input_json_delta') S.append(x.ids[id], 'typing', d.partial_json); }
  },

  assistant(S, m, parent) {
    for (const [n, b] of (m.message.content || []).entries()) {
      if (b.type === 'tool_use') { S.set(b.id, { type: 'tool', name: b.name, kind: KIND[b.name] || (b.name.startsWith('mcp__') ? 'mcp' : 'other'), title: titleOf(b.name, b.input), input: b.input, status: 'running', typing: undefined, diffs: diffOf(b.name, b.input), questions: b.name === 'AskUserQuestion' ? b.input.questions : undefined, parent }); continue; }
      const type = b.type === 'text' ? 'text' : b.type === 'thinking' ? 'thought' : null; const text = b.text ?? b.thinking; if (!type || !text) continue;
      if (m.error || m.isApiErrorMessage) { S.patch({ login: m.error === 'authentication_failed', error: text }); S.notice(text, 'error'); continue; }
      const open = S.items.find((i) => i.live && i.type === type && i.id.startsWith(`${m.message.id}:`));
      S.set(open?.id || `${m.uuid}:${n}`, { type, text, live: false, parent, ...(m.aborted ? { cut: true } : {}) });
    }
  },

  user(S, m, parent) {
    const c = m.message.content; const blocks = typeof c === 'string' ? [{ type: 'text', text: c }] : c;
    if (m.isReplay && S.byId.get(m.uuid)) { S.set(m.uuid, { waiting: false }); return; }
    for (const b of blocks) {
      if (b.type === 'tool_result') { const it = S.byId.get(b.tool_use_id); if (!it) continue; const r = m.tool_use_result ?? m.toolUseResult; const out = flat(b.content); const said = /doesn't want to proceed|user refused|user closed|wants to keep planning/i.test(out); S.set(it.id, { status: b.is_error ? (it.status === 'denied' || said ? 'denied' : 'failed') : 'done', output: out.slice(0, 60000), diffs: diffOf(it.name, it.input || {}, r) || it.diffs, ...(r?.answers ? { answers: r.answers } : {}), ...(Array.isArray(b.content) && b.content.some((p) => p.type === 'image') ? { images: b.content.filter((p) => p.type === 'image').map((p) => `data:${p.source.media_type};base64,${p.source.data}`) } : {}) }); continue; }
      if (b.type !== 'text' || parent || m.isMeta || m.isSynthetic) continue;
      const out = b.text.match(/^<local-command-std(?:out|err)>([\s\S]*?)<\/local-command-std/);
      if (out) { if (out[1].trim()) S.notice(out[1].replace(/\x1b\[[0-9;]*m/g, '').trim()); } else if (/^\[Request interrupted/.test(b.text)) { S.close(); S.notice('Stopped.'); } else if (!/^<(system-reminder|task-notification|local-command-caveat)/.test(b.text)) { const cmd = b.text.match(/<command-name>(.*?)<\/command-name>[\s\S]*?<command-args>([\s\S]*?)<\/command-args>/); S.set(m.uuid, { type: 'user', text: cmd ? `${cmd[1]} ${cmd[2]}`.trim() : b.text, waiting: false }); }
    }
  },

  // A line of the transcript, which Claude Code writes in almost the same words.
  history(S, m) { if (m.isSidechain) return; if (m.type === 'assistant') this.assistant(S, m); else if (m.type === 'user') this.user(S, m); else if (m.type === 'system' && m.subtype === 'compact_boundary') S.notice('Context compacted.'); else if (m.type === 'ai-title') S.patch({ title: m.aiTitle }); },
};
