/** A conversation as it is now: what the box gave whole, and each change after it (contracts/box-v1, `conversation` and `change`). */
import type { BoxChange, BoxConversation, BoxItem } from './contracts.ts';

const upsert = <T>(list: T[], one: T, same: (x: T) => boolean): T[] => { const at = list.findIndex(same); return at < 0 ? [...list, one] : list.with(at, one); };

/** `null` back: what comes does not follow what is here; the whole of it must be asked for. */
export function folded(c: BoxConversation, changes: BoxChange[]): BoxConversation | null {
  const [journal, last] = c.cursor.split(':');
  let n = Number(last);
  const now = { ...c };
  for (const ch of changes) {
    if (ch.n <= n) continue; // heard before
    if (ch.n !== n + 1) return null;
    n = ch.n;
    switch (ch.op) {
      case 'item': now.items = upsert(now.items, ch.item, (i) => i.id === ch.item.id); break;
      case 'item_gone': now.items = now.items.filter((i) => i.id !== ch.item_id); break;
      case 'append': now.items = now.items.map((i) => (i.id === ch.item_id ? { ...i, [ch.field]: ((i as any)[ch.field] ?? '') + ch.text } as BoxItem : i)); break;
      case 'ask': now.asks = upsert(now.asks, ch.ask, (a) => a.id === ch.ask.id); break;
      case 'ask_gone': now.asks = now.asks.filter((a) => a.id !== ch.ask_id); break;
      case 'queued': now.queue = upsert(now.queue, ch.queued, (q) => q.message_id === ch.queued.message_id); break;
      case 'unqueued': now.queue = now.queue.filter((q) => q.message_id !== ch.message_id); break;
      case 'live': now.live = ch.live; break;
      case 'cleared': now.items = []; now.older = 0; break;
      default: // one that this app does not know changes nothing it shows
    }
  }
  now.cursor = `${journal}:${n}`;
  return now;
}

/** The page before, put in front of what is here. */
export const withOlder = (c: BoxConversation, page: BoxConversation): BoxConversation => {
  const have = new Set(c.items.map((i) => i.id));
  return { ...c, items: [...page.items.filter((i) => !have.has(i.id)), ...c.items], older: page.older };
};

/** What the person wrote and the box has not said back yet. */
export interface Sending { id: string; text: string; images: number; failed: string | null }

export type Row =
  | { key: string; type: 'user'; item: Extract<BoxItem, { type: 'user' }> }
  | { key: string; type: 'text'; item: Extract<BoxItem, { type: 'text' }> }
  | { key: string; type: 'work'; items: BoxItem[]; live: boolean }
  | { key: string; type: 'plan'; item: Extract<BoxItem, { type: 'plan' }> }
  | { key: string; type: 'notice'; item: Extract<BoxItem, { type: 'notice' }> }
  | { key: string; type: 'other'; what: string };

/**
 * What a small screen shows: what was said, and what was done between two sayings as one row, opened by who wants it. What a helper did is inside the row of the
 * call that sent it.
 */
export function rowsOf(items: BoxItem[]): Row[] {
  const rows: Row[] = [];
  for (const item of items) {
    if (item.parent) { const last = rows.at(-1); if (last?.type === 'work') last.items.push(item); continue; }
    if (item.type === 'tool' || item.type === 'thought') {
      const last = rows.at(-1);
      const live = item.type === 'tool' ? ['writing', 'pending', 'running'].includes(item.status) : item.live;
      if (last?.type === 'work') { last.items.push(item); last.live ||= live; } else rows.push({ key: item.id, type: 'work', items: [item], live });
    } else if (item.type === 'user' || item.type === 'text' || item.type === 'plan' || item.type === 'notice') rows.push({ key: item.id, type: item.type, item } as Row);
    else rows.push({ key: (item as any).id, type: 'other', what: String((item as any).type) });
  }
  return rows;
}
