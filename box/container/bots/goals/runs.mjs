// The runs of the routines among the turns of a thread: which ones say something new, and which stand for many. No state, no clock, no disk.
const ENDED = new Set(['done', 'stopped', 'failed']);
const NEWS = new Set(['notify', 'ask']);
export const ended = (g) => ENDED.has(g.state);
const byRoutine = (g) => ((g.source === 'schedule' || g.source === 'trigger') && g.automation ? String(g.automation) : '');

/** A reply without its times, its counts, its case and its last punctuation: two runs with the same key said the same (service.py _reply_key). */
export function sayKey(text) {
  return String(text || '').toLowerCase()
    .replace(/[`*_]/g, '')
    .replace(/\b\d{1,2}:\d{2}(?::\d{2})?(?:\s*[ap]\.?m\.?)?/g, '#t')
    .replace(/\d+(?:[.,]\d+)?/g, '#')
    .replace(/\s+/g, ' ')
    .replace(/[\s.!?…:;,]+$/u, '')
    .trim();
}

/** { repeated, changed }: the ids of the runs that say what the one before said, and of those that say something else. A quiet run says nothing. */
export function compare(goals) {
  const repeated = new Set();
  const changed = new Set();
  const last = new Map(); // what it said, since it last went wrong
  const ever = new Map(); // what it ever said; '' after quiet runs only
  for (const g of goals) {
    const id = byRoutine(g);
    if (!id || !ended(g)) continue;
    if (g.state !== 'done') { last.delete(id); continue; }
    if (g.quiet === true) { if (!ever.has(id)) ever.set(id, ''); continue; }
    const key = sayKey(g.summary);
    if (key && last.get(id) === key) repeated.add(g.id);
    last.set(id, key);
    if (!key) continue;
    if (ever.has(id) && ever.get(id) !== key) changed.add(g.id);
    ever.set(id, key);
  }
  return { repeated, changed };
}

// a run with nothing of its own to show: it ended well, was quiet or said the same, and asked and told nobody anything
function plain(g, repeated, decided) {
  if (!byRoutine(g) || g.state !== 'done' || (g.error && !g.summary)) return '';
  const kind = g.quiet === true ? 'quiet' : repeated.has(g.id) ? 'repeated' : '';
  if (!kind || decided(g.id)) return '';
  const loud = (g.calls || []).some((c) => c && (NEWS.has(c.tool) || (c.outcome !== 'timeout' && (c.ok === false || c.is_error === true || c.outcome === 'failed'))));
  return loud ? '' : kind;
}

/**
 * [{ g, folded }]: between two turns of a person, plain runs of one routine in a row are only their first and their last. The last says how many it
 * stands for, by their numbers: the engine deletes the ones between (service.py prune_plan).
 */
export function fold(goals, repeated, decided = () => false) {
  const out = [];
  let rows = new Map();
  for (const g of goals) {
    const id = byRoutine(g);
    if (!id) { rows = new Map(); out.push({ g, folded: 0 }); continue; }
    const kind = plain(g, repeated, decided);
    const row = rows.get(id);
    if (!kind || !row || row.kind !== kind) {
      if (kind) rows.set(id, { kind, first: g, last: -1, dropped: 0 }); else rows.delete(id);
      out.push({ g, folded: 0 });
      continue;
    }
    if (row.last >= 0) { out[row.last] = null; row.dropped += 1; }
    const [a, b] = [Number(row.first.run) || 0, Number(g.run) || 0];
    row.last = out.length;
    out.push({ g, folded: a > 0 && b > a ? b - a - 1 : row.dropped });
  }
  return out.filter(Boolean);
}

/** The last turns, counted as they are read: the runs of one routine between two turns of a person are one row. */
export function lastRows(rows, { most = 15, turns = 60, hostError = () => false } = {}) {
  let n = 0;
  let seen = new Set();
  let from = rows.length;
  for (let i = rows.length - 1; i >= 0 && rows.length - i <= turns; i--) {
    const { g } = rows[i];
    const id = byRoutine(g);
    let row = 1;
    if (!id) seen = new Set();
    else if (g.state === 'stopped' || (g.state === 'failed' && !hostError(g))) seen.delete(id); // it stands alone, and ends the row
    else if (seen.has(id)) row = 0;
    else seen.add(id);
    if (n + row > most) break;
    n += row;
    from = i;
  }
  return rows.slice(from);
}
