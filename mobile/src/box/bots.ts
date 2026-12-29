/** A bot as it is now (contracts/bots-v1): its view, each change after it, and the turn that is being written. */
import type { BotsChange, BotsLiveEvent, BotsTurn, BotsView } from './contracts.ts';

export function changed(v: BotsView, changes: BotsChange[]): BotsView {
  let now = v;
  for (const c of changes) {
    now = { ...now, cursor: c.cursor };
    if (c.part === 'bot') now.bot = c.value;
    else if (c.part === 'thread' || c.part === 'turn') {
      const list = (c.part === 'thread' ? now.threads : now.turns) as { id: string }[];
      const at = list.findIndex((x) => x.id === c.id);
      const next = c.value === null ? list.filter((x) => x.id !== c.id) : at < 0 ? [...list, c.value] : list.with(at, c.value);
      now = c.part === 'thread' ? { ...now, threads: next as BotsView['threads'] } : { ...now, turns: next as BotsTurn[] };
    } else now.blocks = { ...now.blocks, [c.part]: c.value };
  }
  return now;
}

/** What a turn is saying right now, before the view has it. */
export interface Writing { turn: string; blocks: Record<string, string>; order: string[]; does: string | null }
export function written(was: Writing | null, m: { turn_id: string; whole: boolean; events: BotsLiveEvent[] }): Writing {
  let w: Writing = was && was.turn === m.turn_id && !m.whole ? { ...was, blocks: { ...was.blocks } } : { turn: m.turn_id, blocks: {}, order: [], does: null };
  for (const { type, data } of m.events) {
    const block = String(data.block ?? 'text');
    if (['text.delta', 'say.delta', 'reply.delta', 'text'].includes(type)) {
      if (!w.order.includes(block)) w = { ...w, order: [...w.order, block] };
      w.blocks[block] = type === 'text' ? data.text : (w.blocks[block] ?? '') + data.text;
      w.does = null;
    } else if (type === 'action.start' || type === 'call') w.does = typeof data.action === 'string' ? data.action : (data.action?.name ?? null);
    else if (type === 'call.end' || type === 'done') w.does = null;
  }
  return w;
}
export const textOf = (w: Writing): string => w.order.map((b) => w.blocks[b]).filter(Boolean).join('\n\n');

/** The first conversation with a bot has the name of the bot. */
export const threadName = (thread: { id: string; name: string } | undefined, bot: { name: string }): string => (!thread || (thread.id === 'default' && thread.name === 'default') ? bot.name : thread.name || bot.name);
