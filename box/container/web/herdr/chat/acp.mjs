// An agent that speaks the Agent Client Protocol (version 1), as an adapter of the engine. An addon's agent/chat.mjs gives what is its
// own: how it starts, how it signs in, the names of its tools (docs/chat-mode.md, "The adapter").
//
//   acp({ command(S, launch), terminal(S), ... , kindOf(update), authMethod(methods), processMode, past(cwd), kept(S) })
//
// The handshake is a chain (initialize, authenticate, session/new | load | resume, settings) held in S.x.step, which only the log moves:
// next(S) says what is owed at each step, and the holder drops what was already sent.
import { randomUUID } from 'node:crypto';
import { hunks } from './diff.mjs';
import { MAX_OUTPUT } from './session.mjs';

const STATUS = { in_progress: 'running', pending: 'pending', completed: 'done', failed: 'failed' };
const KINDS = new Set(['read', 'edit', 'execute', 'search', 'fetch', 'agent', 'mcp', 'question', 'plan', 'other']);
const STATE = new Set(['available_commands_update', 'config_option_update', 'usage_update', 'session_info_update']);
const HANDSHAKE = /^(initialize|authenticate|session\/(new|load|resume))$/;
const AUTH_REQUIRED = -32000;
const NO_METHOD = -32601;

const rpc = (method, key, params) => ({ v: { jsonrpc: '2.0', id: `${method}#${key}`, method, params }, w: `${method}#${key}` });
const methodOf = (id) => String(id).split('#')[0];
const keyOf = (id) => String(id).slice(methodOf(id).length + 1);
const diffsOf = (content) => {
  const d = (content || []).filter((c) => c.type === 'diff');
  return d.length ? d.map((c) => ({ path: c.path, hunks: hunks(c.oldText || '', c.newText || '') })) : undefined;
};
const isCreated = (content) => {
  const d = (content || []).filter((c) => c.type === 'diff');
  return d.length > 0 && d.every((c) => !c.oldText);
};
const textOf = (content) => (content || []).filter((c) => c.type === 'content' && c.content.type === 'text').map((c) => c.content.text).join('\n');

// The questions of an elicitation form: one property each; `<name>_other` is the free words of `<name>`.
export function questionsOf(schema) {
  const props = (schema && schema.properties) || {};
  const free = (id) => (props[`${id}_other`] ? `${id}_other` : '');
  return Object.entries(props)
    .filter(([id]) => !(id.endsWith('_other') && props[id.slice(0, -6)]))
    .map(([id, q]) => {
      const items = q.items || {};
      const choices = q.oneOf || items.anyOf || items.oneOf || (q.enum || items.enum || (q.type === 'boolean' ? [true, false] : []))
        .map((e) => ({ const: e, title: String(e) }));
      return {
        id, text: q.title || q.description || id, header: q.title && q.description ? q.description : '', multi: q.type === 'array',
        free: Boolean(free(id)) || !choices.length, other: free(id) || undefined, type: q.type,
        options: choices.map((o) => ({ id: String(o.const), label: String(o.title ?? o.const), about: o.description })),
      };
    });
}

function contentOf(questions, answers) {
  const content = {};
  for (const q of questions) {
    const given = [].concat(answers[q.id] ?? []).map(String);
    const known = given.filter((a) => q.options.some((o) => o.id === a));
    const own = given.filter((a) => !known.includes(a)).join(', ');
    if (known.length) content[q.id] = q.multi ? known : q.type === 'boolean' ? known[0] === 'true' : known[0];
    if (own) content[q.other || q.id] = /^(number|integer)$/.test(q.type) && !Number.isNaN(Number(own)) ? Number(own) : own;
  }
  return content;
}

export function acp(agent) {
  const processMode = agent.processMode || null; // a mode that is a flag of the process: { id, name, about }
  const session = (S) => ({ sessionId: S.info.nativeId });

  const self = {
    can: { images: true, cost: false, ...agent.can },
    modes: processMode ? [processMode] : [],
    ask: agent.ask || 'default',
    bypass: processMode ? processMode.id : agent.bypass,
    command: agent.command,
    terminal: agent.terminal,
    past: agent.past || (() => []),
    kept: agent.kept || (() => true),
    commands: agent.commands || {},

    begin(S, start) {
      S.x = { step: 'initialize', resume: (start.resume && start.resume.id) || null, load: Boolean(start.resume && start.resume.load), prompts: [], calls: {}, owed: {} };
    },

    next(S) {
      const x = S.x;
      const errors = Object.entries(x.owed || {}).map(([w, v]) => ({ v, w }));
      if (x.waits) return errors;
      if (x.step === 'initialize') {
        return [...errors, rpc('initialize', 0, {
          protocolVersion: 1,
          clientCapabilities: { fs: { readTextFile: false, writeTextFile: false }, terminal: false, elicitation: { form: {} } },
          clientInfo: { name: 'swarmbox', version: '1' },
        })];
      }
      if (x.step === 'authenticate') return [...errors, rpc('authenticate', 0, { methodId: x.auth })];
      if (x.step === 'session') {
        const at = { cwd: S.info.cwd, mcpServers: [] };
        if (!x.resume) return [...errors, rpc('session/new', 0, at)];
        return [...errors, rpc(x.load ? 'session/load' : 'session/resume', 0, { sessionId: x.resume, ...at })];
      }
      if (x.step === 'settings') {
        const { mode, model } = S.info;
        const isProcess = processMode && mode === processMode.id;
        if (mode && !isProcess && mode !== x.mode) errors.push(rpc('session/set_mode', `start:${mode}`, { ...session(S), modeId: mode }));
        if (model && model !== x.model) errors.push(rpc('session/set_model', `start:${model}`, { ...session(S), modelId: model }));
        else if (S.info.effort && S.info.effort !== x.effort && S.info.efforts.includes(S.info.effort)) {
          errors.push(rpc('session/set_config_option', `start:${S.info.effort}`, { ...session(S), configId: 'thought_level', value: S.info.effort }));
        }
      }
      return errors;
    },
    ready: (S) => S.x.step === 'settings',
    stuck: (S) => S.x.step === 'stuck',

    prompt: (S, want) => ({
      ...rpc('session/prompt', want.id, {
        ...session(S),
        prompt: [
          ...(want.text ? [{ type: 'text', text: want.text }] : []),
          ...(want.images || []).map((i) => ({ type: 'image', mimeType: i.mime, data: i.data })),
        ],
      }),
      w: want.id, // the engine's own name for it: the log then says that this one was sent
    }),
    // What waits for the person must be answered too, or the agent waits for it for ever.
    stop: (S) => [
      ...[...S.asks.values()].map((a) => self.answer(S, a, { option: 'cancel' })),
      { v: { jsonrpc: '2.0', method: 'session/cancel', params: session(S) }, w: `cancel:${randomUUID()}` },
    ],
    setModel: (S, modelId) => [rpc('session/set_model', randomUUID(), { ...session(S), modelId })],
    setMode: (S, modeId) => [rpc('session/set_mode', randomUUID(), { ...session(S), modeId })],
    setEffort: (S, value) => [rpc('session/set_config_option', randomUUID(), { ...session(S), configId: 'thought_level', value })],
    restartFor: (S, mode) => Boolean(processMode) && (mode === processMode.id) !== (S.info.mode === processMode.id),

    answer(S, ask, r) {
      let result;
      if (ask.kind === 'permission') {
        const deny = ask.options.find((o) => o.role === 'deny');
        const id = r.option === 'cancel' ? null : r.option || (deny && deny.id);
        result = { outcome: id ? { outcome: 'selected', optionId: id } : { outcome: 'cancelled' } };
      } else if (r.option === 'cancel' || r.option === 'deny') result = { action: 'cancel' };
      else result = { action: 'accept', content: contentOf(ask.questions, r.answers || {}) };
      return { v: { jsonrpc: '2.0', id: ask.raw, result }, w: `answer:${S.info.run}:${ask.id}` };
    },

    sent(S, m) {
      const x = S.x;
      if (m.method === 'session/prompt') {
        const p = m.params.prompt;
        const images = p.filter((b) => b.type === 'image').map((b) => S.image(b.mimeType, b.data));
        S.set(keyOf(m.id), {
          type: 'user', text: p.filter((b) => b.type === 'text').map((b) => b.text).join('\n'),
          ...(images.length ? { images } : {}), waiting: x.prompts.length > 0,
        });
        x.prompts.push(m.id);
        S.patch({ turn: true, error: null, activity: 'thinking' });
      } else if (m.method === 'session/cancel') S.patch({ activity: 'stopping' });
      else if (m.method) {
        x.calls[m.id] = m.params;
        if (HANDSHAKE.test(m.method)) x.waits = true;
        if (m.method === 'session/load') { S.wipe(); x.replay = true; }
      } else if (m.error) delete x.owed[`refuse:${m.id}`];
      else this.answered(S, m);
    },

    answered(S, m) {
      const a = [...S.asks.values()].find((q) => q.raw === m.id);
      if (!a) return;
      if (a.kind === 'question' && S.has(a.tool)) {
        const c = m.result.content;
        const words = (q) => [].concat(c[q.id] ?? []).map((v) => (q.options.find((o) => o.id === String(v)) || { label: String(v) }).label)
          .concat(c[q.other] || []).join(', ');
        S.set(a.tool, { answers: c ? Object.fromEntries(a.questions.map((q) => [q.text, words(q)])) : null, status: 'running' });
      }
      if (a.kind === 'permission' && S.has(a.tool)) {
        const o = a.options.find((y) => y.id === m.result.outcome.optionId);
        S.set(a.tool, { status: o && o.role !== 'deny' ? 'running' : 'denied' });
      }
      S.unask(a.id);
    },

    got(S, m) {
      if (m.method === 'session/update') this.update(S, m.params.update);
      else if (m.method === 'session/request_permission') this.permission(S, m);
      else if (m.method === 'elicitation/create') {
        if (S.has(m.params.toolCallId)) S.set(m.params.toolCallId, { status: 'pending' });
        S.ask({
          id: `a${m.id}`, raw: m.id, kind: 'question', tool: m.params.toolCallId, title: m.params.message || '', questions: questionsOf(m.params.requestedSchema),
        });
      } else if (m.method && m.id !== undefined) {
        S.x.owed[`refuse:${m.id}`] = { jsonrpc: '2.0', id: m.id, error: { code: NO_METHOD, message: `${m.method} is not supported by this client` } };
      } else if (!m.method) this.reply(S, m);
    },

    permission(S, m) {
      const c = m.params.toolCall;
      this.tool(S, c);
      const role = (kind) => (/^reject/.test(kind) ? 'deny' : kind === 'allow_always' ? 'always' : 'allow');
      S.ask({
        id: `a${m.id}`, raw: m.id, kind: 'permission', tool: c.toolCallId, name: c.name || c.kind, title: c.title || '', diffs: diffsOf(c.content),
        command: c.kind === 'execute' ? (c.rawInput && c.rawInput.CommandLine) || c.title : undefined,
        options: m.params.options.map((o) => ({ id: o.optionId, label: o.name, role: role(o.kind) })),
      });
    },

    // The answer to one of our calls.
    reply(S, m) {
      const x = S.x;
      const method = methodOf(m.id);
      S.reply(m.id, m.result, m.error && (m.error.message || `error ${m.error.code}`));
      if (HANDSHAKE.test(method)) x.waits = false;
      if (m.error) { this.failed(S, method, m); return; }
      const r = m.result || {};
      const call = x.calls[m.id] || {};
      delete x.calls[m.id];
      if (method === 'initialize') {
        x.auth = agent.authMethod(r.authMethods || []);
        x.step = x.auth ? 'authenticate' : 'session';
      } else if (method === 'authenticate') x.step = 'session';
      else if (HANDSHAKE.test(method)) this.opened(S, r);
      else if (method === 'session/set_mode') { x.mode = call.modeId; S.patch({ mode: x.mode }); }
      else if (method === 'session/set_model') { x.model = call.modelId; S.patch({ model: x.model }); }
      else if (method === 'session/set_config_option') S.patch(this.effort(S, r.configOptions, call.value));
      else if (method === 'session/prompt') {
        if (r.stopReason === 'cancelled') {
          S.settle();
          S.notice('stopped', 'Stopped.');
        } else if (r.stopReason && r.stopReason !== 'end_turn') {
          S.notice('ended', `The turn ended: ${r.stopReason}.`, { level: 'error', why: r.stopReason });
        }
        this.turnEnded(S, m.id);
      }
    },

    failed(S, method, m) {
      const x = S.x;
      const why = m.error.message || `error ${m.error.code}`;
      if (m.error.code === AUTH_REQUIRED || method === 'authenticate') {
        x.step = 'stuck';
        S.patch({ login: true, error: why, turn: false, activity: '' });
        S.notice('login', 'This agent needs you to sign in. Open it in the terminal once.', { level: 'error' });
        return;
      }
      S.notice('agent_error', `${method}: ${why}`, { level: 'error', why });
      if (method === 'session/prompt') this.turnEnded(S, m.id);
      else if (HANDSHAKE.test(method)) { x.step = 'stuck'; S.patch({ error: why }); }
      // a setting the agent refused is not owed again: what it has is what it is
      else if (method === 'session/set_mode') S.patch({ mode: x.mode });
      else if (method === 'session/set_model') S.patch({ model: x.model });
      else if (method === 'session/set_config_option') S.patch({ effort: x.effort });
    },

    opened(S, r) {
      const x = S.x;
      Object.assign(x, { replay: false, chunk: null, step: 'settings', mode: r.modes && r.modes.currentModeId, model: r.models && r.models.currentModelId });
      S.quiet();
      const chosen = S.info.effort;
      const modes = ((r.modes && r.modes.availableModes) || []).map((o) => ({ id: o.id, name: o.name, about: o.description, ...(o.id === 'default' ? { role: 'ask' } : {}) }));
      S.patch({
        nativeId: r.sessionId || x.resume, login: false, error: null,
        models: ((r.models && r.models.availableModels) || []).map((o) => ({ id: o.modelId, name: o.name, about: o.description })),
        modes: processMode ? [...modes, processMode] : modes,
        model: S.info.model || x.model || null, mode: S.info.mode || x.mode || null, ...this.effort(S, r.configOptions),
        ...(chosen ? { effort: chosen } : {}),
      });
    },

    effort(S, options, asked = null) {
      const o = (options || []).find((c) => c.id === 'thought_level');
      S.x.effort = (o && o.currentValue) || asked;
      return { ...(o || !asked ? { efforts: o ? (o.options || []).map((v) => v.value) : [] } : {}), effort: S.x.effort };
    },

    turnEnded(S, id) {
      const x = S.x;
      x.prompts = x.prompts.filter((p) => p !== id);
      S.set(keyOf(id), { waiting: false });
      // With another prompt given meanwhile, an agent may end this one at once and go on writing it: the next one begins with the next message.
      if (x.prompts.length) return;
      S.quiet();
      x.chunk = null;
      S.patch({ turn: false, activity: '' });
    },

    tool(S, u) {
      const id = u.toolCallId;
      const was = S.get(id);
      const p = { type: 'tool', status: STATUS[u.status] || (was && was.status) || 'running' };
      if (u.name || !was) {
        p.name = u.name || u.kind || 'tool';
        const kind = (agent.kindOf && agent.kindOf(u)) || u.kind;
        p.kind = KINDS.has(kind) ? kind : 'other';
      }
      if (u.title) p.title = (u.kind === 'execute' && u.rawInput && u.rawInput.CommandLine) || (u.locations && u.locations[0] && u.locations[0].path) || u.title;
      if (u.rawInput) p.input = u.rawInput;
      const asked = agent.askedIn && agent.askedIn(u);
      if (asked) p.questions = asked;
      const out = textOf(u.content) || (typeof u.rawOutput === 'string' ? u.rawOutput : u.rawOutput && u.rawOutput.output);
      if (out) p.output = String(out).slice(0, MAX_OUTPUT);
      const diffs = diffsOf(u.content);
      if (diffs) {
        p.diffs = diffs;
        if (isCreated(u.content)) p.created = true;
      }
      if (was && was.status === 'denied') p.status = 'denied'; // the agent only says "failed"
      S.quiet(); // what it was writing is whole
      S.set(id, p);
      S.x.chunk = null;
      if (p.status === 'running' && !S.x.replay) S.patch({ activity: `tool:${p.name || (was && was.name) || ''}` });
    },

    // Something new comes: what was being written is whole, and the prompt it answers was read.
    goesOn(S) {
      S.quiet();
      if (S.x.prompts.length) S.set(keyOf(S.x.prompts[0]), { waiting: false });
    },

    // A piece of a message. Pieces of one message share its id; an agent that gives none has them one after the other. One with no id
    // after one that had it is another message: the agent's own words, as the answer to a command.
    chunk(S, u, type, extra) {
      const x = S.x;
      const last = x.chunk;
      const goesOn = last && last.type === type && (type === 'user' || last.message === u.messageId);
      if (!goesOn) {
        let id = `${S.info.run}:${type}:${u.messageId || S.items.length}`;
        if (S.has(id)) id = `${id}:${S.items.length}`;
        if (extra.live) this.goesOn(S);
        S.set(id, { type, text: '', ...extra });
        x.chunk = { type, id, message: u.messageId };
      }
      const { id } = x.chunk;
      const c = u.content || {};
      if (c.type === 'text') S.append(id, 'text', S.get(id).text ? c.text : c.text.replace(/^\s*\n+/, ''));
      else if (c.type === 'image') S.set(id, { images: [...(S.get(id).images || []), S.image(c.mimeType, c.data)] });
    },

    update(S, u) {
      const { x } = S;
      const live = !x.replay;
      switch (u.sessionUpdate) {
        case 'agent_message_chunk': {
          // an agent that tells the provider's error as words of its answer
          const why = agent.errorIn && u.content && agent.errorIn(u.content.text || '');
          if (why) {
            if (live) { this.goesOn(S); S.patch({ error: why }); }
            S.notice('agent_error', why, { level: 'error', why });
            x.chunk = null;
            break;
          }
          if (live && S.info.error) S.patch({ error: null }); // it tried again by itself
          this.chunk(S, u, 'text', { live });
          if (live) S.patch({ activity: 'writing' });
          break;
        }
        case 'agent_thought_chunk':
          this.chunk(S, u, 'thought', { live });
          if (live) S.patch({ activity: 'thinking' });
          break;
        case 'user_message_chunk': if (x.replay) this.chunk(S, u, 'user', {}); break;
        case 'tool_call': case 'tool_call_update': this.tool(S, u); break;
        case 'plan': S.set(`plan${S.info.run}`, { type: 'plan', steps: (u.entries || []).map((e) => ({ text: e.content, status: e.status })) }); break;
        case 'available_commands_update':
          S.patch({ commands: u.availableCommands.map((c) => ({ name: c.name, about: c.description, hint: c.input && c.input.hint })) });
          break;
        case 'usage_update':
          S.patch({ context: { used: u.used, size: u.size }, ...(u.cost ? { cost: u.cost.amount } : {}) });
          break;
        case 'current_mode_update': if (!processMode || S.info.mode !== processMode.id) { x.mode = u.currentModeId; S.patch({ mode: u.currentModeId }); } break;
        case 'session_info_update': if (u.title) S.patch({ title: u.title }); break;
        case 'config_option_update': S.patch(this.effort(S, u.configOptions)); break;
        default:
      }
    },

    history() {},

    // The log without what it repeats: pieces of one message become one piece, and of what only says how things are, the last word stays.
    trim(lines) {
      const last = {};
      for (const l of lines) if (l.d === 'o' && l.v.method === 'session/update') last[l.v.params.update.sessionUpdate] = l;
      const out = [];
      let open = null; // { key, line } the piece the next one may join
      for (const l of lines) {
        const u = l.d === 'o' && l.v.method === 'session/update' ? l.v.params.update : null;
        if (u && STATE.has(u.sessionUpdate) && last[u.sessionUpdate] !== l) continue;
        const piece = u && /_chunk$/.test(u.sessionUpdate) && u.content && u.content.type === 'text';
        const key = piece ? `${u.sessionUpdate}:${u.messageId || ''}` : '';
        if (piece && open && open.key === key) {
          open.line.v.params.update.content.text += u.content.text;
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
}
