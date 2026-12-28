// The answer to /usage, the same for every agent (docs/chat-mode.md, "Commands of its own"): an adapter gives the numbers it has, and this
// writes them as Markdown. What is not known is left out.
//   context  { used, size } in tokens          limits  [{ name, used: 0..1, resets: ms or null }]
//   models   [{ name, input, output, cached, cost }]    cost  dollars of this conversation    note  words of the agent
const n = (v) => Math.round(Number(v) || 0).toLocaleString('en-US');
const pct = (v) => `${Math.round(Math.min(1, Math.max(0, v)) * 100)}%`;
const usd = (v) => `$${Number(v).toFixed(2)}`;
const cell = (v) => String(v).replace(/\|/g, '\\|').replace(/\s+/g, ' ');
const table = (head, rows) => [`| ${head.join(' | ')} |`, `|${head.map((_, i) => (i ? '---:' : '---')).join('|')}|`, ...rows.map((r) => `| ${r.map(cell).join(' | ')} |`)].join('\n');

export function span(ms) {
  const min = Math.max(1, Math.round(ms / 60000));
  if (min < 60) return `${min} min`;
  const h = Math.floor(min / 60);
  return h < 24 ? `${h} h ${min % 60} min` : `${Math.floor(h / 24)} d ${h % 24} h`;
}

export function usageText({ context, limits = [], models = [], cost = null, note = '' }, now = Date.now()) {
  const out = [];
  if (context && context.size) out.push(`**Context:** ${n(context.used)} of ${n(context.size)} tokens (${pct(context.used / context.size)})`);
  if (cost !== null) out.push(`**Estimated cost of this conversation:** ${usd(cost)}`);
  if (limits.length) out.push(table(['Limit', 'Used', 'Resets in'], limits.map((l) => [l.name, pct(l.used), l.resets > now ? span(l.resets - now) : '–'])));
  if (models.length) out.push(table(['Model', 'Input', 'Output', 'Cache read', 'Cost'], models.map((m) => [m.name, n(m.input), n(m.output), n(m.cached), usd(m.cost || 0)])));
  if (note) out.push(note);
  return out.join('\n\n') || 'Nothing was used yet.';
}
