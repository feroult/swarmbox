// An agent that speaks the Agent Client Protocol (version 1), as an adapter of the engine. An addon's agent/chat.mjs gives what is its
// own: how it starts, how it signs in, the names of its tools (docs/chat-mode.md, "The adapter").
//
//   acp({ command(S, launch), terminal(S), ... , kindOf(update), authMethod(methods), processMode, past(cwd), kept(S), holds(S), unread })
//   unread: what becomes of a message given in a turn that is stopped before the agent reads it, 'later' (the default) or 'lost'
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
const OPEN = new Set(['pending', 'running']);
const AUTH_REQUIRED = -32000;
const NO_METHOD = -32601;

const rpc = (method, key, params) => ({ v: { jsonrpc: '2.0', id: `${method}#${key}`, method, params }, w: `${method}#${key}` });
const methodOf = (id) => String(id).split('#')[0];
const keyOf = (id) => String(id).slice(methodOf(id).length + 1);
const once = (list) => list.filter((o, i) => list.findIndex((x) => x.id === o.id) === i); // an account with one model may have it twice
const diffsOf = (content) => {
  const d = (content || []).filter((c) => c.type === 'diff');
  return d.length ? d.map((c) => ({ path: c.path, hunks: hunks(c.oldText || '', c.newText || '') })) : undefined;
};
const isCreated = (content) => {
  const d = (content || []).filter((c) => c.type === 'diff');
  return d.length > 0 && d.every((c) => !c.oldText);
};
const textOf = (content) => (content || []).filter((c) => c.type === 'content' && c.content.type === 'text').map((c) => c.content.text).join('\n');
const cmdOf = (u) => (u && u.rawInput && (u.rawInput.CommandLine || u.rawInput.command || u.rawInput.cmd)) || '';

// The questions of an elicitation form: one property each; `<name>_other` / `<name>_custom` is the free words of `<name>`.
export function questionsOf(schema) {
  const props = (schema && schema.properties) || {};
  const free = (id) => (props[`${id}_other`] ? `${id}_other` : props[`${id}_custom`] ? `${id}_custom` : '');
  return Object.entries(props)
    .filter(([id]) => !((id.endsWith('_other') && props[id.slice(0, -6)]) || (id.endsWith('_custom') && props[id.slice(0, -7)])))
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
  const isProcessMode = (m) => (agent.isProcessMode ? agent.isProcessMode(m) : Boolean(processMode && m === processMode.id));
  const initModes = agent.modes ? [...agent.modes] : [];
  if (processMode && !initModes.some((m) => m.id === processMode.id)) initModes.push(processMode);
  const session = (S) => ({ sessionId: S.info.nativeId });

  const self = {
    can: { images: true, cost: false, ...agent.can },
    modes: initModes,
    ask: agent.ask || 'default',
    bypass: processMode ? processMode.id : agent.bypass,
    command: agent.command,
    terminal: agent.terminal,
    ...(agent.closed ? { closed: agent.closed } : {}),
    past: agent.past || (() => []),
    kept: agent.kept || (() => true),
    commands: agent.commands || {},
    ...(agent.holds ? { holds: agent.holds } : {}),

    begin(S, start) {
      S.x = {
        step: 'initialize', resume: (start.resume && start.resume.id) || null, load: Boolean(start.resume && start.resume.load),
        prompts: [], steered: [], calls: {}, owed: {}, canResume: true,
      };
    },

    next(S) {
      const x = S.x;
      const errors = Object.entries(x.owed || {}).map(([w, v]) => ({ v, w }));
      if (x.waits) return errors;
      if (x.step === 'initialize') {
        return [...errors, rpc('initialize', 0, {
          protocolVersion: 1,
          clientCapabilities: { fs: { readTextFile: false, writeTextFile: false }, terminal: false, elicitation: { form: {} }, ...agent.clientCapabilities },
          clientInfo: { name: 'swarmbox', version: '1' },
        })];
      }
      if (x.step === 'authenticate') return [...errors, rpc('authenticate', 0, { methodId: x.auth })];
      if (x.step === 'session') {
        const servers = ((S.meta.profile || {}).servers || []).map(({ name, command, args, env }) => ({ name, command, args, env: Object.entries(env).map(([k, value]) => ({ name: k, value })) }));
        const at = { cwd: S.info.cwd, mcpServers: servers };
        if (!x.resume) return [...errors, rpc('session/new', 0, at)];
        const method = x.load || !x.canResume ? 'session/load' : 'session/resume';
        return [...errors, rpc(method, 0, { sessionId: x.resume, ...at })];
      }
      if (x.step === 'settings') {
        const { mode, model } = S.info;
        if (mode && !isProcessMode(mode) && mode !== x.mode) errors.push(rpc('session/set_mode', `start:${mode}`, { ...session(S), modeId: mode }));
        if (model && model !== x.model) {
          errors.push(x.modelConfigId
            ? rpc('session/set_config_option', `start:model:${model}`, { ...session(S), configId: x.modelConfigId, value: model })
            : rpc('session/set_model', `start:${model}`, { ...session(S), modelId: model }));
        } else if (S.info.effort && S.info.effort !== x.effort && S.info.efforts.includes(S.info.effort)) {
          errors.push(rpc('session/set_config_option', `start:${S.info.effort}`, { ...session(S), configId: x.effortId || 'thought_level', value: S.info.effort }));
        }
      }
      return errors;
    },
    ready: (S) => S.x.step === 'settings',
    stuck: (S) => S.x.step === 'stuck',

    prompt: (S, want) => ({
      ...rpc(S.x.steering && S.x.prompts.length ? '_session/steering' : 'session/prompt', want.id, {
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
    setModel: (S, modelId) => [S.x.modelConfigId
      ? rpc('session/set_config_option', randomUUID(), { ...session(S), configId: S.x.modelConfigId, value: modelId })
      : rpc('session/set_model', randomUUID(), { ...session(S), modelId })],
    setMode: (S, modeId) => [rpc('session/set_mode', randomUUID(), { ...session(S), modeId })],
    setEffort: (S, value) => [rpc('session/set_config_option', randomUUID(), { ...session(S), configId: S.x.effortId || 'thought_level', value })],
    restartFor: agent.restartFor || ((S, mode) => Boolean(processMode) && (mode === processMode.id) !== (S.info.mode === processMode.id)),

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
      if (m.method === 'session/prompt' || m.method === '_session/steering') {
        const p = m.params.prompt;
        const id = keyOf(m.id);
        const images = p.filter((b) => b.type === 'image').map((b) => S.image(b.mimeType, b.data));
        const during = x.prompts.length > 0;
        const delivery = during ? 'sent' : S.has(id) ? 'read' : undefined;
        S.set(id, {
          type: 'user', text: p.filter((b) => b.type === 'text').map((b) => b.text).join('\n'),
          ...(images.length ? { images } : {}), ...(delivery ? { delivery } : {}),
        });
        if (during) Object.assign(x, { steered: [...x.steered, id], fresh: false }); else x.begins = true;
        if (m.method === '_session/steering') {
          x.calls[m.id] = m.params;
        } else {
          delete x.owed[`prompt:${id}`];
          x.prompts.push(m.id);
          S.patch({ turn: true, error: null, activity: 'thinking' });
        }
      } else if (m.method === 'session/cancel') S.patch({ activity: 'stopping' });
      else if (m.method) {
        x.calls[m.id] = m.params;
        if (HANDSHAKE.test(m.method)) x.waits = true;
        if (m.method === 'session/load') {
          if (x.load) {
            x.replay = true;
            // back from the terminal: what the chat has stays (the agent's own record has no answers, no hours and not every picture)
            const mine = S.items.filter((i) => i.type === 'user' && !i.aside && i.text).map((i) => i.text.trim());
            if (mine.length) {
              x.known = { mine, held: [], back: false };
              const last = S.items.at(-1);
              if (last.code === 'to_chat') { S.set(last.id, { hidden: true }); x.known.back = true; } // said again after what the terminal adds
            } else S.wipe();
          }
          else x.skipReplay = true;
        }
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
        // a form of one field may name only the field: the tool has the question
        const asked = S.get(a.tool).questions || [];
        const text = (q) => (a.questions.length === 1 && asked.length === 1 ? asked[0].text : q.text);
        S.set(a.tool, { answers: c ? Object.fromEntries(a.questions.map((q) => [text(q), words(q)])) : null, status: 'running' });
      }
      if (a.kind === 'permission' && S.has(a.tool)) {
        const o = a.options.find((y) => y.id === m.result.outcome.optionId);
        S.set(a.tool, { status: o && o.role !== 'deny' ? 'running' : 'denied' });
      }
      S.unask(a.id);
    },

    // While the history is read again: is this a part of what the chat has already? Its messages are told by their words, in order. When they
    // do not match it is another history: it takes the place of the chat's.
    already(S, u) {
      const { known } = S.x;
      if (!known || STATE.has(u.sessionUpdate) || u.sessionUpdate === 'current_mode_update') return false;
      const text = u.sessionUpdate === 'user_message_chunk' && u.content && u.content.type === 'text' ? u.content.text.trim() : '';
      if (text) {
        const at = known.mine.indexOf(text);
        if (at >= 0) known.mine.splice(0, at + 1);
        else if (known.mine.every((t) => t[0] === '/')) { // a command may leave no message
          known.mine = [];
          known.held = null;
        } else {
          const { held } = known;
          S.x.known = null;
          S.wipe();
          for (const h of held) this.update(S, h);
          return false;
        }
      }
      if (!known.held) return false;
      known.held.push(u);
      return true;
    },
    // The history was read.
    replayed(S) {
      const { x } = S;
      if (x.known && x.known.back) S.notice('to_chat', 'Back in the chat.');
      Object.assign(x, { replay: false, skipReplay: false, chunk: null, known: null });
    },

    got(S, m) {
      if (m.method === 'session/update') { if (!this.already(S, m.params.update)) this.update(S, m.params.update); }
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
      const was = S.get(c.toolCallId);
      const diffs = (agent.diffsOf && agent.diffsOf(c, was)) || diffsOf(c.content) || (was && was.diffs);
      const kind = (was && was.kind) || c.kind;
      S.ask({
        id: `a${m.id}`, raw: m.id, kind: 'permission', tool: c.toolCallId, name: c.name || c.kind, title: c.title || '', diffs,
        command: kind === 'execute' ? cmdOf(c) || c.title : undefined,
        options: m.params.options.map((o) => ({ id: o.optionId, label: o.name, role: role(o.kind) })),
      });
    },

    // The answer to one of our calls.
    reply(S, m) {
      const x = S.x;
      const method = methodOf(m.id);
      const call = x.calls[m.id] || {};
      delete x.calls[m.id];
      S.reply(m.id, m.result, m.error && (m.error.message || `error ${m.error.code}`));
      if (HANDSHAKE.test(method)) x.waits = false;
      if (m.error && x.replay) this.replayed(S);
      if (m.error) { this.failed(S, method, m, call); return; }
      const r = m.result || {};
      if (method === 'initialize') {
        const caps = r.agentCapabilities || {};
        const sc = caps.sessionCapabilities || caps.session_capabilities;
        x.canResume = !(caps.loadSession || caps.load_session) || Boolean(sc && sc.resume);
        x.steering = Boolean(r._meta && r._meta.steering && r._meta.steering.supported);
        x.auth = agent.authMethod(r.authMethods || []);
        x.step = x.auth ? 'authenticate' : 'session';
      } else if (method === 'authenticate') x.step = 'session';
      else if (HANDSHAKE.test(method)) this.opened(S, r);
      else if (method === 'session/set_mode') { x.mode = call.modeId; S.patch({ mode: x.mode }); }
      else if (method === 'session/set_model') { x.model = call.modelId; S.patch({ model: x.model }); }
      else if (method === 'session/set_config_option') {
        const isModel = Boolean(x.modelConfigId && call.configId === x.modelConfigId);
        const isEffort = call.configId === (x.effortId || 'thought_level');
        const patch = {};
        if (isModel) { x.model = call.value; patch.model = x.model; }
        if (isModel && r.configOptions) Object.assign(patch, this.modelsFromConfig(S, r.configOptions, false));
        if (isEffort || (r.configOptions && r.configOptions.length)) Object.assign(patch, this.effort(S, r.configOptions, isEffort ? call.value : null));
        if (Object.keys(patch).length) S.patch(patch);
      } else if (method === '_session/steering') {
        const id = keyOf(m.id);
        if (r.outcome === 'promptRequired') {
          x.steered = x.steered.filter((s) => s !== id);
          x.owed[`prompt:${id}`] = { jsonrpc: '2.0', id: `session/prompt#${id}`, method: 'session/prompt', params: call };
        }
      } else if (method === 'session/prompt') {
        if (r.stopReason === 'cancelled') {
          S.settle();
          S.unread(agent.unread || 'later');
          x.steered = [];
          S.notice('stopped', 'Stopped.');
        } else if (r.stopReason && r.stopReason !== 'end_turn') {
          S.notice('ended', `The turn ended: ${r.stopReason}.`, { level: 'error', why: r.stopReason });
        }
        this.turnEnded(S, m.id);
      }
    },

    failed(S, method, m, call = {}) {
      const x = S.x;
      const data = m.error.data;
      const why = (data && (typeof data === 'string' ? data : data.message || data.details)) || m.error.message || `error ${m.error.code}`;
      if (m.error.code === AUTH_REQUIRED || method === 'authenticate') {
        x.step = 'stuck';
        S.patch({ login: true, error: why, turn: false, activity: '' });
        S.notice('login', 'This agent needs you to sign in. Open it in the terminal once.', { level: 'error' });
        return;
      }
      S.notice('agent_error', `${method}: ${why}`, { level: 'error', why });
      if (/^(session\/prompt|_session\/steering)$/.test(method)) {
        const id = keyOf(m.id);
        x.steered = x.steered.filter((s) => s !== id);
        if ((S.get(id) || {}).delivery === 'sent') S.set(id, { delivery: 'lost' });
        if (method === 'session/prompt') this.turnEnded(S, m.id);
      } else if (HANDSHAKE.test(method)) { x.step = 'stuck'; S.patch({ error: why }); }
      // a setting the agent refused is not owed again: what it has is what it is
      else if (method === 'session/set_mode') S.patch({ mode: x.mode });
      else if (method === 'session/set_model') S.patch({ model: x.model });
      else if (method === 'session/set_config_option') {
        if (x.modelConfigId && call.configId === x.modelConfigId) S.patch({ model: x.model });
        else if (call.configId === (x.effortId || 'thought_level')) S.patch({ effort: x.effort });
      }
    },

    opened(S, r) {
      const x = S.x;
      this.replayed(S);
      Object.assign(x, { step: 'settings', mode: r.modes && r.modes.currentModeId, model: r.models && r.models.currentModelId, modelConfigId: null });
      S.quiet();
      const chosen = S.info.effort;
      const avail = (r.modes && r.modes.availableModes) || [];
      const modes = avail.length
        ? avail.map((o) => ({ id: o.id, name: o.name, about: o.description, ...(o.id === 'default' ? { role: 'ask' } : {}) }))
        : (agent.modes || []);
      const allModes = processMode && !modes.some((m) => m.id === processMode.id) ? [...modes, processMode] : modes;
      let models = once(((r.models && r.models.availableModels) || []).map((o) => ({ id: o.modelId, name: o.name, about: o.description })));
      if (!models.length) {
        const mc = this.modelsFromConfig(S, r.configOptions, true);
        if (mc.models) models = mc.models;
      }
      S.patch({
        nativeId: r.sessionId || x.resume, login: false, error: null,
        models,
        modes: allModes,
        model: S.info.model || x.model || null, mode: S.info.mode || x.mode || null, ...this.effort(S, r.configOptions),
        ...(chosen ? { effort: chosen } : {}),
      });
    },

    modelsFromConfig(S, options, syncCurrent = false) {
      const o = (options || []).find((c) => c.category === 'model' || c.id === 'model');
      if (!o) return {};
      S.x.modelConfigId = o.id;
      if (syncCurrent && o.currentValue) S.x.model = o.currentValue;
      const flat = (o.options || []).flatMap((v) => (v.options ? v.options : [v]));
      const models = once(flat.map((v) => ({ id: v.value, name: v.name || v.value, about: v.description || '' })));
      return { models, ...(syncCurrent && o.currentValue ? { model: o.currentValue } : {}) };
    },

    effort(S, options, asked = null) {
      const o = (options || []).find((c) => c.id === 'thought_level' || c.category === 'thought_level');
      if (o) S.x.effortId = o.id;
      S.x.effort = (o && o.currentValue) || asked;
      const vals = o ? (o.options || []).flatMap((v) => (v.options ? v.options.map((g) => g.value) : [v.value])) : [];
      return { ...(o || !asked ? { efforts: vals } : {}), effort: S.x.effort };
    },

    turnEnded(S, id) {
      const x = S.x;
      x.prompts = x.prompts.filter((p) => p !== id);
      // With another prompt given meanwhile, an agent may end this one at once and go on writing it: the next one begins with the next message.
      if (x.prompts.length) return;
      for (const s of x.steered.splice(0)) S.read(s);
      S.quiet();
      x.chunk = null;
      S.patch({ turn: false, activity: '' });
    },

    tool(S, u) {
      const id = u.toolCallId;
      const was = S.get(id);
      const before = was && was.status;
      const p = { type: 'tool', status: STATUS[u.status] || (was && was.status) || 'running' };
      if (u.name || !was) {
        p.name = u.name || u.kind || 'tool';
        const kind = (agent.kindOf && agent.kindOf(u)) || u.kind;
        p.kind = KINDS.has(kind) ? kind : 'other';
      }
      const kind = p.kind || (was && was.kind);
      if (u.title || (kind === 'execute' && cmdOf(u))) {
        p.title = (kind === 'execute' && cmdOf(u)) || (u.locations && u.locations[0] && u.locations[0].path) || u.title;
      }
      if (u.rawInput) p.input = u.rawInput;
      const asked = agent.askedIn && agent.askedIn(u);
      if (asked) p.questions = asked;
      const out = textOf(u.content) || (typeof u.rawOutput === 'string' ? u.rawOutput : u.rawOutput && u.rawOutput.output);
      if (out) p.output = String(out).slice(0, MAX_OUTPUT);
      const exit = u.rawOutput && u.rawOutput.exit_code;
      if (typeof exit === 'number' && (p.status === 'done' || p.status === 'failed')) {
        p.exit = exit;
        if (exit) p.status = 'failed'; // for the agent the tool worked: the command did not
      }
      const diffs = (agent.diffsOf && agent.diffsOf(u, was)) || diffsOf(u.content);
      if (diffs) {
        p.diffs = diffs;
        if (isCreated(u.content)) p.created = true;
      }
      if (agent.toolPatch) Object.assign(p, agent.toolPatch(u, p, was) || {});
      if (was && was.status === 'denied') p.status = 'denied'; // the agent only says "failed"
      S.quiet(); // what it was writing is whole
      if (!was && !S.x.replay) this.comes(S, 'tool');
      S.set(id, p);
      S.x.chunk = null;
      if (!OPEN.has(p.status) && (!was || OPEN.has(before)) && !S.items.some((i) => i.type === 'tool' && !i.parent && OPEN.has(i.status))) S.x.fresh = true;
      if (p.status === 'running' && !S.x.replay) S.patch({ activity: `tool:${p.name || (was && was.name) || ''}` });
    },

    // Something new comes. ACP does not say when a message given during the turn is read: the model has it from its next request on, and that one
    // shows as what comes after the tools ended, or as other words (or a thought) after the words of the request before.
    comes(S, type, message) {
      const x = S.x;
      const was = x.came;
      x.came = { type, message };
      const next = x.fresh || (was && was.type === 'text' && (type === 'thought' || (type === 'text' && message !== was.message)));
      if (next) for (const s of x.steered.splice(0)) S.read(s);
      if (x.begins) for (const it of S.items) if (it.delivery === 'later') S.read(it.id);
      Object.assign(x, { fresh: false, begins: false });
    },

    // A piece of a message. Pieces of one message share its id; an agent that gives none has them one after the other. One with no id
    // after one that had it is another message: the agent's own words, as the answer to a command.
    chunk(S, u, type, extra) {
      const c = u.content || {};
      if (c.type === 'text' && !c.text) return;
      const x = S.x;
      const last = x.chunk;
      // a message of the person comes whole: its text, then its pictures. Two with nothing between them (a stop) are two.
      const another = type === 'user' && c.type === 'text' && last && S.get(last.id).text && !(u.messageId && last.message === u.messageId);
      const goesOn = last && last.type === type && !another && (type === 'user' || last.message === u.messageId);
      if (!goesOn) {
        let id = `${S.info.run}:${type}:${u.messageId || S.items.length}`;
        if (S.has(id)) id = `${id}:${S.items.length}`;
        if (extra.live) { S.quiet(); this.comes(S, type, u.messageId); }
        S.set(id, { type, text: '', ...extra });
        x.chunk = { type, id, message: u.messageId };
      }
      const { id } = x.chunk;
      if (c.type === 'text') S.append(id, 'text', S.get(id).text ? c.text : c.text.replace(/^\s*\n+/, ''));
      else if (c.type === 'image') S.set(id, { images: [...(S.get(id).images || []), S.image(c.mimeType, c.data)] });
    },

    update(S, u) {
      const { x } = S;
      if (x.skipReplay && !STATE.has(u.sessionUpdate) && u.sessionUpdate !== 'current_mode_update') return;
      const live = !x.replay;
      switch (u.sessionUpdate) {
        case 'agent_message_chunk': {
          if (agent.ignoreChunk && agent.ignoreChunk(u)) break;
          // an agent that tells the provider's error as words of its answer
          const why = agent.errorIn && u.content && agent.errorIn(u.content.text || '', u);
          if (why) {
            if (live) { S.quiet(); S.patch({ error: why }); }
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
          if (agent.ignoreChunk && agent.ignoreChunk(u)) break;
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
        case 'current_mode_update': if (!isProcessMode(S.info.mode)) { x.mode = u.currentModeId; S.patch({ mode: u.currentModeId }); } break;
        case 'session_info_update': if (u.title) S.patch({ title: u.title }); break;
        case 'config_option_update': S.patch({ ...(x.modelConfigId ? this.modelsFromConfig(S, u.configOptions, true) : {}), ...this.effort(S, u.configOptions) }); break;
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
        const special = u && u.content && ((agent.ignoreChunk && agent.ignoreChunk(u)) || (u.sessionUpdate === 'agent_message_chunk' && agent.errorIn && agent.errorIn(u.content.text || '', u)));
        const piece = u && !special && /^agent_.*_chunk$/.test(u.sessionUpdate) && u.content && u.content.type === 'text';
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
