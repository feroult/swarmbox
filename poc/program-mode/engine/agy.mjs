// Antigravity, unmodified, by its own ACP server (`agy acp`, Agent Client Protocol 1). Another ACP agent needs little more than command().
import { execFileSync } from 'node:child_process';
import { hunks } from './diff.mjs';

const HOME = process.env.HOME; const CMD = `${HOME}/.local/bin/agy`;
const BYPASS = { id: 'bypass', name: 'Auto-approve', about: 'Never asks (the box is the sandbox)' };
const STATUS = { in_progress: 'running', pending: 'pending', completed: 'done', failed: 'failed' };
let n = Date.now() % 1e6; const rpc = (method, params) => ({ jsonrpc: '2.0', id: `${method}#${++n}`, method, params });
const kindOf = (u) => (u.name === 'ask_question' ? 'question' : /subagent/.test(u.name || '') ? 'agent' : u.name === 'call_mcp_tool' ? 'mcp' : u.kind || 'other');
const diffs = (content) => { const d = (content || []).filter((c) => c.type === 'diff'); return d.length ? d.map((c) => ({ path: c.path, hunks: hunks(c.oldText || '', c.newText || '') })) : undefined; };
const text = (content) => (content || []).filter((c) => c.type === 'content' && c.content.type === 'text').map((c) => c.content.text).join('\n');
const sid = (S) => ({ sessionId: S.info.nativeId });

export default {
  addon: 'antigravity', label: 'Antigravity', modes: [BYPASS], bypass: 'bypass',
  command: (S) => ({ cmd: CMD, args: ['acp', ...(S.info.mode === 'bypass' ? ['--dangerously-skip-permissions'] : [])], env: {} }),
  terminal: (S) => `${CMD}${S.info.nativeId ? ` --conversation ${S.info.nativeId}` : ''}${S.info.mode === 'bypass' ? ' --dangerously-skip-permissions' : ''}`,
  past() { try { return execFileSync(CMD, ['conversations', 'list'], { encoding: 'utf8', timeout: 8000 }).split('\n').map((l) => l.match(/^([0-9a-f-]{36})\s+\S+ \S+\s+(\S+ \S+)\s+\S+\s+(.*)$/)).filter(Boolean).map((m) => ({ id: m[1], title: m[3], at: Date.parse(`${m[2].replace(' ', 'T')}Z`) })); } catch { return []; } },

  begin(S, v) { Object.assign(S.x, { step: 'initialize', resume: v.resume?.id || null, again: !!v.resume?.again, turns: 0 }); },
  next(S) {
    const x = S.x; if (x.waits) return [];
    if (x.step === 'initialize') return [rpc('initialize', { protocolVersion: 1, clientCapabilities: { fs: { readTextFile: false, writeTextFile: false }, terminal: false, elicitation: { form: {} } }, clientInfo: { name: 'swarmbox-poc', version: '0' } })];
    if (x.step === 'authenticate') return [rpc('authenticate', { methodId: process.env.GEMINI_API_KEY ? 'gemini-api-key' : 'oauth-personal' })];
    if (x.step === 'session') return [x.resume ? rpc(x.again ? 'session/load' : 'session/resume', { sessionId: x.resume, cwd: S.info.cwd, mcpServers: [] }) : rpc('session/new', { cwd: S.info.cwd, mcpServers: [] })];
    if (x.step === 'settings') return [...(S.info.mode && S.info.mode !== 'bypass' && S.info.mode !== x.mode ? this.setMode(S, S.info.mode) : []), ...(S.info.model && S.info.model !== x.model ? this.setModel(S, S.info.model) : [])];
    return [];
  },
  ready: (S) => S.x.step === 'settings' || S.x.step === 'ready',
  prompt: (S, t, images = []) => [rpc('session/prompt', { ...sid(S), prompt: [{ type: 'text', text: t }, ...images.map((i) => ({ type: 'image', mimeType: i.mime, data: i.data }))] })],
  stop: (S) => [...[...S.asks.keys()].map((id) => ({ jsonrpc: '2.0', id, result: { outcome: { outcome: 'cancelled' } } })), { jsonrpc: '2.0', method: 'session/cancel', params: sid(S) }],
  setModel: (S, modelId) => [rpc('session/set_model', { ...sid(S), modelId })],
  setMode: (S, modeId) => [rpc('session/set_mode', { ...sid(S), modeId })],
  restartFor: (S, mode) => (mode === 'bypass') !== (S.info.mode === 'bypass'), // auto-approve is a flag of the process
  setEffort: (S, value) => [rpc('session/set_config_option', { ...sid(S), configId: 'thought_level', value })],
  answer(S, ask, r) {
    if (ask.kind === 'permission') return [{ jsonrpc: '2.0', id: ask.id, result: { outcome: r.option ? { outcome: 'selected', optionId: r.option } : { outcome: 'cancelled' } } }];
    if (r.option === 'cancel') return [{ jsonrpc: '2.0', id: ask.id, result: { action: 'cancel' } }];
    const content = {};
    for (const q of ask.questions) { const v = [].concat(r.answers[q.id] ?? []); const known = v.filter((a) => q.options.some((o) => o.id === a)); const free = v.filter((a) => !known.includes(a)).join(', '); if (known.length) content[q.id] = q.multi ? known : known[0]; if (free) content[q.other || q.id] = free; }
    return [{ jsonrpc: '2.0', id: ask.id, result: { action: 'accept', content } }];
  },

  sent(S, m) {
    if (m.method === 'session/prompt') { S.x.turns += 1; S.x.replying = m.id; const p = m.params.prompt; const pics = p.filter((b) => b.type === 'image').map((b) => `data:${b.mimeType};base64,${b.data}`); S.set(m.id, { type: 'user', text: p.filter((b) => b.type === 'text').map((b) => b.text).join('\n'), images: pics.length ? pics : undefined, waiting: S.info.turn }); S.patch({ turn: true, error: null, activity: 'Thinking' }); } else if (m.method === 'session/cancel') S.patch({ activity: 'Stopping' });
    else if (m.method && m.id) { S.x.calls ??= {}; S.x.calls[m.id] = m.params; if (/^(initialize|authenticate|session\/(new|load|resume))$/.test(m.method)) { S.x.waits = true; if (m.method === 'session/load') { S.wipe(); S.x.replay = true; } } } else if (m.id) { const a = S.asks.get(m.id); if (a?.kind === 'question') S.set(a.tool, { answers: m.result.content ? Object.fromEntries(a.questions.map((q) => [q.text, [].concat(m.result.content[q.id] ?? []).map((v) => q.options.find((o) => o.id === v)?.label || v).concat(m.result.content[q.other] || []).join(', ')])) : null }); if (a?.kind === 'permission') S.set(a.tool, { status: a.options.find((o) => o.id === m.result.outcome.optionId)?.bad === false ? 'running' : 'denied' }); S.unask(m.id); }
  },

  got(S, m) {
    if (m.method === 'session/update') { this.update(S, m.params.update); return; }
    if (m.method === 'session/request_permission') { const c = m.params.toolCall; this.tool(S, c); S.ask({ id: m.id, kind: 'permission', tool: c.toolCallId, name: c.name || c.kind, title: c.title, diffs: diffs(c.content), command: c.kind === 'execute' ? c.rawInput?.CommandLine || c.title : undefined, options: m.params.options.map((o) => ({ id: o.optionId, label: o.name, bad: /reject/.test(o.kind) })) }); return; }
    if (m.method === 'elicitation/create') {
      const p = m.params.requestedSchema?.properties || {};
      const questions = Object.entries(p).filter(([k]) => !(k.endsWith('_other') && p[k.slice(0, -6)])).map(([id, q]) => ({ id, text: q.title || q.description || id, multi: q.type === 'array', free: !!p[`${id}_other`] || !(q.oneOf || q.items?.anyOf || q.items?.oneOf || q.enum), other: p[`${id}_other`] ? `${id}_other` : undefined, options: (q.oneOf || q.items?.anyOf || q.items?.oneOf || (q.enum || q.items?.enum || []).map((e) => ({ const: e, title: e }))).map((o) => ({ id: o.const, label: o.title, about: o.description })) }));
      S.ask({ id: m.id, kind: 'question', tool: m.params.toolCallId, title: m.params.message, questions }); return;
    }
    if (m.method) return;
    const method = `${m.id}`.split('#')[0]; const x = S.x; const r = m.result;
    if (/^(initialize|authenticate|session\/(new|load|resume))$/.test(method)) x.waits = false;
    if (m.error) {
      if (m.error.code === -32000 || method === 'authenticate') { x.step = 'stuck'; S.patch({ login: true, error: m.error.message, turn: false }); S.notice('Antigravity needs you to sign in. Open it in the terminal once.', 'error'); return; }
      S.notice(`${method}: ${m.error.message}`, 'error'); if (method === 'session/prompt') this.end(S, m.id); else if (/new|load|resume/.test(method)) { x.step = 'stuck'; S.patch({ error: m.error.message }); }
      return;
    }
    if (method === 'initialize') x.step = 'authenticate';
    else if (method === 'authenticate') x.step = 'session';
    else if (/^session\/(new|load|resume)$/.test(method)) {
      x.replay = false; x.last = null; x.step = 'settings'; x.mode = r.modes?.currentModeId; x.model = r.models?.currentModelId;
      for (const it of S.items) if (it.live) S.set(it.id, { live: false });
      const efforts = r.configOptions?.find((c) => c.id === 'thought_level');
      S.patch({ nativeId: r.sessionId || x.resume, models: (r.models?.availableModels || []).map((o) => ({ id: o.modelId, name: o.name, about: o.description })), modes: [...(r.modes?.availableModes || []).map((o) => ({ id: o.id, name: o.name, about: o.description })), BYPASS], model: S.info.model || x.model, mode: S.info.mode || x.mode, efforts: efforts?.options.map((o) => o.value) || [], effort: efforts?.currentValue || null, login: false, error: null });
    } else if (method === 'session/set_mode') { x.mode = x.calls[m.id].modeId; S.patch({ mode: x.mode }); } else if (method === 'session/set_model') { x.model = x.calls[m.id].modelId; S.patch({ model: x.model }); } else if (method === 'session/set_config_option') { const o = r.configOptions?.find((c) => c.id === 'thought_level'); S.patch({ effort: o?.currentValue || x.calls[m.id].value }); } else if (method === 'session/prompt') { if (r.stopReason === 'cancelled') { S.close(); S.notice('Stopped.'); } else if (r.stopReason !== 'end_turn') S.notice(`The turn ended: ${r.stopReason}.`, 'error'); this.end(S, m.id); }
  },
  end(S, id) { S.x.turns = Math.max(0, S.x.turns - 1); S.set(id, { waiting: false }); for (const it of S.items) if (it.live) S.set(it.id, { live: false }); S.x.last = null; if (!S.x.turns) S.patch({ turn: false, activity: '' }); else for (const it of S.items) if (it.waiting) { S.set(it.id, { waiting: false }); break; } },

  tool(S, u) {
    const id = u.toolCallId; const was = S.byId.get(id); const d = diffs(u.content); const p = { type: 'tool', status: STATUS[u.status] || was?.status || 'running' };
    if (u.name || !was) { p.name = u.name || u.kind; p.kind = kindOf(u); }
    if (u.title) p.title = u.kind === 'execute' ? u.rawInput?.CommandLine || u.title : u.locations?.[0]?.path || u.title;
    if (u.rawInput) p.input = u.rawInput;
    const out = text(u.content) || (typeof u.rawOutput === 'string' ? u.rawOutput : u.rawOutput?.output); if (out) p.output = out.slice(0, 60000);
    if (d) p.diffs = d; if (u.name === 'ask_question') p.questions = u.rawInput?.questions;
    if (was?.status === 'denied') p.status = 'denied'; // the agent only says "failed"
    S.set(id, p); S.x.last = null; if (p.status === 'running') S.patch({ activity: p.name || was?.name || '' });
  },
  update(S, u) {
    const x = S.x; const chunk = (type, extra) => {
      const id = `${S.info.seg}:${type}:${u.messageId || (x.last?.type === type ? x.last.id : `r${S.items.length}`)}`; const same = x.last?.type === type && (type === 'user' || x.last.key === id);
      const at = same ? x.last.item : S.byId.has(id) ? `${id}+${S.items.length}` : id;
      if (!same) { S.set(at, { type, text: '', ...extra }); x.last = { type, item: at, key: id, id: u.messageId }; }
      if (u.content.type === 'text') S.append(at, 'text', type === 'user' && !S.byId.get(at).text ? u.content.text.replace(/^\s+/, '') : same ? u.content.text : u.content.text.replace(/^\n+/, '')); else if (u.content.type === 'image') S.set(at, { images: [...(S.byId.get(at).images || []), `data:${u.content.mimeType};base64,${u.content.data}`] });
    };
    switch (u.sessionUpdate) {
      case 'agent_message_chunk': chunk('text', { live: true }); if (!x.replay) S.patch({ activity: 'Writing' }); break;
      case 'agent_thought_chunk': chunk('thought', { live: true }); if (!x.replay) S.patch({ activity: 'Thinking' }); break;
      case 'user_message_chunk': if (x.replay) chunk('user'); break;
      case 'tool_call': case 'tool_call_update': this.tool(S, u); break;
      case 'plan': S.set('plan', { type: 'plan', steps: u.entries.map((e) => ({ text: e.content, status: e.status })) }); break;
      case 'available_commands_update': S.patch({ commands: u.availableCommands.map((c) => ({ name: c.name, about: c.description, hint: c.input?.hint })) }); break;
      case 'usage_update': S.patch({ context: { used: u.used, size: u.size } }); break;
      case 'current_mode_update': if (S.info.mode !== 'bypass') S.patch({ mode: u.currentModeId }); break;
      case 'session_info_update': if (u.title) S.patch({ title: u.title }); break;
      case 'config_option_update': { const o = u.configOptions?.find((c) => c.id === 'thought_level'); if (o) S.patch({ effort: o.currentValue }); break; }
      default:
    }
  },
  history() {},
};
