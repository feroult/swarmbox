// The command palette's fuzzy search, with no page in it (tests/fast/test_command_palette.py runs it under node).
//
// fuzzyMatch('nwt', 'New worktree') -> { score, indices }: every character of the query appears in the text in order (case
// ignored), and the score rewards characters that start a word, follow the one matched before, or start the text. null: no match.
// rankItems(items, 'sh api') keeps the items whose words match every space-separated part of the query, best first; the title
// counts double and is where the highlighted characters come from. An empty query keeps every item in its order.

const WORD_START_BONUS = 8;
const CONSECUTIVE_BONUS = 5;
const FIRST_CHAR_BONUS = 4;
const GAP_PENALTY = 0.15;

function isWordStart(text, i) {
  if (i === 0) return true;
  const prev = text[i - 1];
  const cur = text[i];
  if (!/[A-Za-z0-9]/.test(prev)) return true;
  return prev === prev.toLowerCase() && cur !== cur.toLowerCase(); // camelCase
}

// The best of two passes: greedy from the left, and one that prefers word starts (so "nw" in "New worktree" takes the W of
// "worktree", not the w of "New").
export function fuzzyMatch(query, text) {
  const q = String(query || '').toLowerCase();
  const s = String(text || '');
  if (!q) return { score: 0, indices: [] };
  const low = s.toLowerCase();
  let best = null;
  for (const preferStarts of [false, true]) {
    const indices = [];
    let from = 0;
    for (const ch of q) {
      let at = low.indexOf(ch, from);
      if (at < 0) { indices.length = 0; break; }
      if (preferStarts && !isWordStart(s, at) && indices[indices.length - 1] !== at - 1) {
        let k = at;
        while (k >= 0 && !isWordStart(s, k)) k = low.indexOf(ch, k + 1);
        if (k >= 0) at = k;
      }
      indices.push(at);
      from = at + 1;
    }
    if (indices.length !== q.length) continue;
    let score = 0;
    indices.forEach((i, n) => {
      score += 1;
      if (isWordStart(s, i)) score += WORD_START_BONUS;
      if (n > 0 && indices[n - 1] === i - 1) score += CONSECUTIVE_BONUS;
      if (n > 0) score -= GAP_PENALTY * (i - indices[n - 1] - 1);
    });
    if (indices[0] === 0) score += FIRST_CHAR_BONUS;
    if (!best || score > best.score) best = { score, indices };
  }
  return best;
}

// One item: { title, sub?, keywords? }. The result: [{ item, score, indices }] (indices: the title's matched characters).
export function rankItems(items, query) {
  const parts = String(query || '').trim().split(/\s+/).filter(Boolean);
  const list = Array.isArray(items) ? items : [];
  if (!parts.length) return list.map((item) => ({ item, score: 0, indices: [] }));
  const out = [];
  list.forEach((item, order) => {
    const title = String(item.title || '');
    const rest = [item.sub, item.keywords].filter(Boolean).join(' ');
    let score = 0;
    const indices = new Set();
    for (const part of parts) {
      const inTitle = fuzzyMatch(part, title);
      const inRest = rest ? fuzzyMatch(part, rest) : null;
      if (!inTitle && !inRest) return;
      if (inTitle && (!inRest || inTitle.score * 2 >= inRest.score)) {
        score += inTitle.score * 2;
        inTitle.indices.forEach((i) => indices.add(i));
      } else {
        score += inRest.score;
      }
    }
    out.push({ item, score, indices: [...indices].sort((a, b) => a - b), order });
  });
  out.sort((a, b) => b.score - a.score || a.order - b.order);
  return out.map(({ item, score, indices }) => ({ item, score, indices }));
}
