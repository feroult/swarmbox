// The difference of two texts as hunks of lines, for an agent that gives only the text before and after.
// hunks(before, after, context) -> [{ oldStart, oldLines, newStart, newLines, lines: [' same', '-old', '+new'] }]
const MAX_CELLS = 4e6; // past this the middle is shown as replaced whole: a diff to read, not to apply

function split(text) {
  if (!text) return [];
  const out = String(text).split('\n');
  if (out[out.length - 1] === '') out.pop();
  return out;
}

// The middle of both texts as a list of lines with their sign, by the longest common subsequence.
function middle(a, b) {
  if (!a.length || !b.length || a.length * b.length > MAX_CELLS) return [...a.map((l) => `-${l}`), ...b.map((l) => `+${l}`)];
  const w = b.length + 1;
  const lcs = new Uint32Array((a.length + 1) * w);
  for (let i = a.length - 1; i >= 0; i--) {
    for (let j = b.length - 1; j >= 0; j--) {
      lcs[i * w + j] = a[i] === b[j] ? lcs[(i + 1) * w + j + 1] + 1 : Math.max(lcs[(i + 1) * w + j], lcs[i * w + j + 1]);
    }
  }
  const out = [];
  let i = 0;
  let j = 0;
  while (i < a.length && j < b.length) {
    if (a[i] === b[j]) { out.push(` ${a[i]}`); i++; j++; }
    else if (lcs[(i + 1) * w + j] >= lcs[i * w + j + 1]) out.push(`-${a[i++]}`);
    else out.push(`+${b[j++]}`);
  }
  while (i < a.length) out.push(`-${a[i++]}`);
  while (j < b.length) out.push(`+${b[j++]}`);
  return out;
}

export function hunks(before, after, context = 3) {
  const a = split(before);
  const b = split(after);
  let top = 0;
  while (top < a.length && top < b.length && a[top] === b[top]) top++;
  let end = 0;
  while (end < a.length - top && end < b.length - top && a[a.length - 1 - end] === b[b.length - 1 - end]) end++;
  const mid = middle(a.slice(top, a.length - end), b.slice(top, b.length - end));
  if (!mid.length) return [];
  const all = [...a.slice(0, top).map((l) => ` ${l}`), ...mid, ...a.slice(a.length - end).map((l) => ` ${l}`)];

  const out = [];
  let oldNo = 1;
  let newNo = 1;
  let cur = null;
  let quiet = 0; // unchanged lines since the last change of the open hunk
  for (let k = 0; k < all.length; k++) {
    const sign = all[k][0];
    if (sign !== ' ') {
      if (!cur) {
        const lead = Math.min(context, k);
        cur = { oldStart: oldNo - lead, oldLines: 0, newStart: newNo - lead, newLines: 0, lines: all.slice(k - lead, k) };
        out.push(cur);
      }
      cur.lines.push(all[k]);
      quiet = 0;
    } else if (cur) {
      // two changes closer than twice the context share a hunk
      const next = all.slice(k, k + 2 * context - quiet + 1).findIndex((l) => l[0] !== ' ');
      if (quiet < context || next >= 0) { cur.lines.push(all[k]); quiet++; } else cur = null;
    }
    if (sign !== '+') oldNo++;
    if (sign !== '-') newNo++;
  }
  for (const h of out) {
    h.oldLines = h.lines.filter((l) => l[0] !== '+').length;
    h.newLines = h.lines.filter((l) => l[0] !== '-').length;
    if (!h.oldLines) h.oldStart = Math.max(0, h.oldStart - 1);
  }
  return out;
}
