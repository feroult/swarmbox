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
  const text = [ask.title, ask.command, ask.input, ask.text, ask.more].filter(Boolean).join('\n');
  const options = ask.options.map((o) => (typeof o === 'string' ? { value: o, label: o } : { value: o.id, label: o.label }));
  return [form('choice', text || 'It waits for you', { title: ask.kind === 'question' ? 'Question' : 'Approval', type: 'string', ...(options.length ? ONE(options) : {}) })];
}

/** The levels of effort of an agent as an option of T3, which shows them beside its name. T3 keeps the list, with its value, for all the threads of the
 * agent: the value is always that nothing was chosen, and what a thread has is said by T3's own choice for it (t3.mjs). */
export const EFFORT = 'effort';
export const UNSET = 'default';
const EFFORTS = { none: 'None', xhigh: 'Very high', max: 'Maximum' };
export const effortOption = (levels) => ({ configId: EFFORT, name: 'Effort', category: 'thought_level', type: 'select', currentValue: UNSET, options: [{ value: UNSET, name: 'Default' }, ...levels.map((v) => ({ value: v, name: EFFORTS[v] || v[0].toUpperCase() + v.slice(1) }))] });
