// The command palette's fuzzy search, with no page in it (tests/fast/test_command_palette.py runs it under node).
//
// fuzzyMatch('nwt', 'New worktree') -> { score, indices }: every character of the query appears in the text in order (case and
// accents ignored), and the score rewards characters that start a word, follow the one matched before, or start the text. null: no
// match.
// rankItems(items, 'sh api') keeps the items whose words match every space-separated part of the query, best first; the title
// counts double, a sub or keyword word that the part starts one and a half, and the title is where the highlighted characters come
// from. An empty query keeps every item in its order.

const WORD_START_BONUS = 8;
const CONSECUTIVE_BONUS = 5;
const FIRST_CHAR_BONUS = 4;
const GAP_PENALTY = 0.15;
const PREFIX_WEIGHT = 1.5;

function isWordStart(text, i) {
  if (i === 0) return true;
  const prev = text[i - 1];
  const cur = text[i];
  if (!/[A-Za-z0-9]/.test(prev)) return true;
  return prev === prev.toLowerCase() && cur !== cur.toLowerCase(); // camelCase
}

// Lower case without accents, one UTF-16 unit for one (so the indices still point into the original): "Configurações" and
// "configuracoes" match alike, in pt-BR words as in names.
function fold(text) {
  let out = '';
  for (const ch of text.toLowerCase()) {
    const bare = ch.normalize('NFD').replace(/[\u0300-\u036f]/g, '');
    out += bare.length === ch.length ? bare : ch;
  }
  return out;
}

// The best of two passes: greedy from the left, and one that prefers word starts (so "nw" in "New worktree" takes the W of
// "worktree", not the w of "New").
export function fuzzyMatch(query, text) {
  const q = fold(String(query || ''));
  const s = String(text || '');
  if (!q) return { score: 0, indices: [] };
  const low = fold(s);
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

// True when a word of the text starts with the part ("cost" in "cost tokens", "custo" in "Custo gasto").
function startsAWord(part, text) {
  const p = fold(part);
  return fold(text).split(/[^\p{L}\p{N}]+/u).some((w) => w.startsWith(p));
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
      // A sub or keyword word that starts with the part weighs more (still less than the title): "custo" finds Usage before
      // a title that only happens to hold c, u, s, t, o in order.
      const restScore = inRest ? inRest.score * (startsAWord(part, rest) ? PREFIX_WEIGHT : 1) : 0;
      if (inTitle && (!inRest || inTitle.score * 2 >= restScore)) {
        score += inTitle.score * 2;
        inTitle.indices.forEach((i) => indices.add(i));
      } else {
        score += restScore;
      }
    }
    out.push({ item, score, indices: [...indices].sort((a, b) => a - b), order });
  });
  out.sort((a, b) => b.score - a.score || a.order - b.order);
  return out.map(({ item, score, indices }) => ({ item, score, indices }));
}
