// From the words of box-v1 and bots-v1 to those of ACP v2, as T3 Code draws them. No state, no clock, no disk.
import { pathOf } from '../api/words.mjs';

const MOST = 12000; // characters of what a tool said
const KINDS = { read: 'read', edit: 'edit', execute: 'execute', search: 'search', fetch: 'fetch', agent: 'think' };
const STATUS = { writing: 'pending', pending: 'pending', running: 'in_progress', done: 'completed' };

export const words = (text) => ({ type: 'text', text });
const cut = (s) => (s.length > MOST ? `${s.slice(0, MOST)}\n… (the rest is in SwarmBox)` : s);
export const message = (id, text) => ({ key: id, update: { sessionUpdate: 'agent_message', messageId: id, content: [words(text)] } });
export const thought = (id, text) => ({ key: id, update: { sessionUpdate: 'agent_thought', messageId: id, content: [words(text)] } });

/** One file's changes as a patch of git. */
function patchOf(d, file) {
  const [a, b] = [JSON.stringify(`a/${file}`), JSON.stringify(`b/${file}`)];
  const lines = [`diff --git ${a} ${b}`, `--- ${a}`, `+++ ${b}`];
  for (const h of d.hunks) {
    const olds = h.lines.filter((l) => l[0] !== '+').length;
    const news = h.lines.filter((l) => l[0] !== '-').length;
    lines.push(`@@ -${h.old_start},${olds} +${h.new_start},${news} @@`, ...h.lines);
  }
  return `${lines.join('\n')}\n`;
}

/** An item of a conversation as [{ key, update }]: the same key again takes the place of what T3 has. */
export function updatesOf(i, { home, folder }) {
  switch (i.type) {
    case 'text': return i.text.trim() ? [message(i.id, i.text)] : [];
    case 'thought': return i.text.trim() ? [thought(i.id, i.text)] : [];
    case 'notice': return i.level === 'info' ? [] : [message(i.id, `_${i.text}_`)];
    case 'plan': return [{ key: i.id, update: { sessionUpdate: 'plan_update', plan: { type: 'items', planId: i.id, entries: i.steps.map((s) => ({ content: s.text, priority: 'medium', status: { done: 'completed', running: 'in_progress' }[s.status] || 'pending' })) } } }];
    case 'tool': {
      if (i.kind === 'question' && !i.output) return [];
      const content = [];
      for (const d of i.diffs) {
        const file = pathOf(d.file, { home, folder });
        if (d.hunks.length) content.push({ type: 'diff', changes: [{ operation: 'modify', path: file }], patch: { format: 'git_patch', text: patchOf(d, file) } });
      }
      if (i.output && !content.length) content.push({ type: 'content', content: words(cut(i.output)) });
      return [{
        key: i.id,
        update: {
          sessionUpdate: 'tool_call_update', toolCallId: i.id, name: i.name, title: i.title || i.name, kind: KINDS[i.kind] || 'other', status: STATUS[i.status] || 'failed',
          ...(i.input ? { rawInput: i.kind === 'execute' ? { command: i.input } : { input: cut(i.input) } } : {}), ...(content.length ? { content } : {}),
        },
      }];
    }
    default: return [];
  }
}

const ACTIONS = { run: ['execute', 'Run'], input: ['execute', 'Type'] };

/** What a bot did, in a line. */
export function actionTitle({ name, args = {} }) {
  const tab = args.tab ? ` in ${args.tab}` : '';
  const [, verb] = ACTIONS[name] || [];
  const what = args.command || args.text;
  if (verb && what) return `${verb}${tab}: ${what}`;
  return [name.replace(/_/g, ' '), args.action, args.name || args.target || args.path || args.tab].filter((x) => typeof x === 'string' && x).join(' ');
}

export function step(id, { action, outcome, summary }) {
  return {
    key: id,
    update: {
      sessionUpdate: 'tool_call_update', toolCallId: id, name: action.name, title: actionTitle(action), kind: (ACTIONS[action.name] || ['other'])[0],
      status: outcome === undefined ? 'in_progress' : outcome === 'ok' ? 'completed' : 'failed', ...(summary ? { content: [{ type: 'content', content: words(cut(summary)) }] } : {}),
    },
  };
}

export const images = (prompt) => prompt.filter((b) => b.type === 'image' && b.data).map((b) => ({ mime: b.mimeType || 'image/png', data: b.data }));

const ONE = (options) => ({ oneOf: options.map((o) => ({ const: o.value, title: o.label, ...(o.about ? { description: o.about } : {}) })) });

/** A question of a session or of a bot as forms, one question in each: [{ id, params }]. T3 answers a permission request by itself in Full access, never a form. */
export function formsOf(ask) {
  const form = (id, text, field) => ({ id, params: { mode: 'form', message: text, requestedSchema: { type: 'object', required: [id], properties: { [id]: field } }, _meta: { 'cognition.ai/allowOther': true } } });
  if (ask.questions && ask.questions.length) {
    return ask.questions.map((q) => {
      const options = q.options.map((o) => ({ value: o.label, label: o.label, about: o.about }));
      const field = !options.length ? { type: 'string' } : q.many ? { type: 'array', minItems: 1, items: { anyOf: ONE(options).oneOf } } : { type: 'string', ...ONE(options) };
      return form(q.id, q.text, { title: ask.title || 'Question', ...field });
    });
  }
  const text = [ask.title, ask.command, ask.input, ask.text, ask.more].filter((s, i, all) => s && !all.slice(0, i).some((x) => x && x.includes(s))).join('\n'); // a title is often the command itself
  const options = ask.options.map((o) => (typeof o === 'string' ? { value: o, label: o } : { value: o.id, label: o.label }));
  return [form('choice', text || 'It waits for you', { title: ask.kind === 'question' ? 'Question' : 'Approval', type: 'string', ...(options.length ? ONE(options) : {}) })];
}

/** What is chosen for a session beside its agent: the model it runs, its mode, and how much it thinks. Those with an `id` are options of T3; for the mode T3 has
 * its Permissions, and here is Plan (`wayOf`). T3 keeps each list, with its value, for
 * all the threads of the agent: the value is always that nothing was chosen, and what a thread has is said by T3's own choice for it (t3.mjs). `unset` is that
 * value: an agent may have a model or a mode named "default". */
export const PICKS = {
  runs: { id: 'agent_model', name: 'Model', category: 'model_config', unset: 'unset', none: 'As in SwarmBox' },
  mode: { name: 'Mode' },
  effort: { id: 'effort', name: 'Effort', category: 'thought_level', unset: 'default', none: 'Default' },
};
const EFFORTS = { none: 'None', xhigh: 'Very high', max: 'Maximum' };
const list = ({ runs = [], efforts = [] }) => ({ runs, effort: efforts.map((v) => ({ id: v, name: EFFORTS[v] || v[0].toUpperCase() + v.slice(1) })) });
/** Of an agent, as `models` of a side has it. What has nothing to choose is left out. */
export const pickOptions = (agent) => [...Object.entries(list(agent)).filter(([, all]) => all.length).map(([k, all]) => {
  const { id, name, category, unset, none } = PICKS[k];
  return { configId: id, name, category, type: 'select', currentValue: unset, options: [{ value: unset, name: none }, ...all.map((o) => ({ value: o.id, name: o.name }))] };
}), ...((agent.modes || []).some((m) => m.role === 'plan') ? [planOption] : [])];
/** { runs, mode, effort } of anything that has some of them; null for what was not chosen. */
export const picksOf = (o) => Object.fromEntries(Object.keys(PICKS).map((k) => [k, (o && o[k]) || null]));
/** One option of T3 as [which, value]. */
/** Plan is an option too. T3 has a control of its own for it only with the agents it runs itself: with any other its page hides it, and says "no plan" with each
 * message (its interactionMode), which is nobody's choice. */
const PLAN = { id: 'plan', on: 'on', off: 'off' };
const planOption = { configId: PLAN.id, name: 'Plan', category: 'model_config', type: 'select', currentValue: PLAN.off, options: [{ value: PLAN.off, name: 'Off' }, { value: PLAN.on, name: 'On' }] };
/** Options of T3, as a choice of an agent has them, and back. */
export const plans = (options) => (options || []).some((o) => o.id === PLAN.id && o.value === PLAN.on);
export const optionsOf = (picks, plan) => [...Object.entries(picksOf(picks)).filter(([k, v]) => v && PICKS[k].id).map(([k, value]) => ({ id: PICKS[k].id, value })), ...(plan ? [{ id: PLAN.id, value: PLAN.on }] : [])];
export const picked = (id, value) => { const k = Object.keys(PICKS).find((x) => PICKS[x].id && PICKS[x].id === id); return k && [k, value === PICKS[k].unset ? null : value]; };

// The mode of an agent in T3 is two things, its Permissions and its Plan: { access, plan }. What the agent does in a mode is its `role` in box-v1, and T3
// has the same ones under other names, here from the one that asks most.
const ACCESS = { ask: 'approval-required', edits: 'auto-accept-edits', auto: 'auto', bypass: 'full-access' };
const ROLES = Object.keys(ACCESS);
const WAYS = { 'approval-required': 'Supervised', 'auto-accept-edits': 'Auto-accept edits', auto: 'Auto', 'full-access': 'Full access' };
export const FREE = ACCESS.bypass;
/** A mode ({ id, role }) as T3 has it; null for none. Plan says nothing of the access: what the agent may do after it is what it was. */
export const wayOf = (mode) => mode ? (mode.role === 'plan' ? { plan: true } : { access: ACCESS[mode.role] || ACCESS.ask, plan: false }) : null;
/** T3 shows this mode. */
export const fits = (mode, way) => { const w = wayOf(mode); return Boolean(w && way && w.plan === way.plan && (w.plan || w.access === way.access)); };
/** The mode of an agent for what is chosen in T3: `had` when it is that already, or else the first that is, or the nearest that asks more. undefined for none. */
export function modeFor(modes, way, had) {
  const same = modes.find((m) => m.id === had && fits(m, way)) || modes.find((m) => fits(m, way));
  if (same) return same;
  for (let i = way.plan ? 0 : ROLES.findIndex((r) => ACCESS[r] === way.access) - 1; i >= 0; i -= 1) { const m = modes.find((x) => x.role === ROLES[i]); if (m) return m; }
  return undefined;
}
export const nameOfWay = (way) => way.plan ? 'Plan' : WAYS[way.access];
