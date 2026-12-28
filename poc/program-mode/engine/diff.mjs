// Two texts to hunks: [{oldStart, newStart, lines: [" same", "-gone", "+new"]}], three lines of context.
export function hunks(a, b, ctx = 3) {
  const A = a === '' || a == null ? [] : a.replace(/\n$/, '').split('\n'); const B = b === '' || b == null ? [] : b.replace(/\n$/, '').split('\n');
  let p = 0; while (p < A.length && p < B.length && A[p] === B[p]) p += 1;
  let s = 0; while (s < A.length - p && s < B.length - p && A[A.length - 1 - s] === B[B.length - 1 - s]) s += 1;
  const x = A.slice(p, A.length - s); const y = B.slice(p, B.length - s); const mid = [];
  if (x.length * y.length > 2e6) mid.push(...x.map((l) => `-${l}`), ...y.map((l) => `+${l}`)); // too big to compare line by line
  else {
    const L = Array.from({ length: x.length + 1 }, () => new Uint32Array(y.length + 1));
    for (let i = x.length - 1; i >= 0; i -= 1) for (let j = y.length - 1; j >= 0; j -= 1) L[i][j] = x[i] === y[j] ? L[i + 1][j + 1] + 1 : Math.max(L[i + 1][j], L[i][j + 1]);
    let i = 0; let j = 0;
    while (i < x.length || j < y.length) { if (i < x.length && j < y.length && x[i] === y[j]) { mid.push(` ${x[i]}`); i += 1; j += 1; } else if (i < x.length && (j === y.length || L[i + 1][j] >= L[i][j + 1])) { mid.push(`-${x[i]}`); i += 1; } else { mid.push(`+${y[j]}`); j += 1; } }
  }
  const all = [...A.slice(0, p).map((l) => ` ${l}`), ...mid, ...A.slice(A.length - s).map((l) => ` ${l}`)];
  const keep = new Uint8Array(all.length); all.forEach((l, i) => { if (l[0] !== ' ') keep.fill(1, Math.max(0, i - ctx), i + ctx + 1); });
  const out = []; let o = 1; let n = 1; let h = null;
  all.forEach((l, i) => { if (keep[i]) { if (!h) out.push(h = { oldStart: o, newStart: n, lines: [] }); h.lines.push(l); } else h = null; if (l[0] !== '+') o += 1; if (l[0] !== '-') n += 1; });
  return out;
}
