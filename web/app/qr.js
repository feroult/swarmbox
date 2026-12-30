// A QR code of an address, drawn here: an address with a password in it goes to no other site. Bytes, error correction M, versions 1 to 15 (412 bytes),
// as ISO/IEC 18004 has them. qrModules(text) -> rows of booleans, or null when it is too long; qrSvg(text, label) -> an <svg>.

const ECC = [0, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24]; // codewords of correction in a block, by version
const BLOCKS = [0, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10];
const QUIET = 4;

const alignsOf = (v) => {
  if (v === 1) return [];
  const n = Math.floor(v / 7) + 2;
  const step = Math.ceil((v * 4 + 4) / (n * 2 - 2)) * 2;
  return [6, ...Array.from({ length: n - 1 }, (_, i) => v * 4 + 10 - (n - 2 - i) * step)];
};
/** Modules that hold data, in codewords. */
const roomOf = (v) => {
  const n = v < 2 ? 0 : Math.floor(v / 7) + 2;
  return Math.floor(((16 * v + 128) * v + 64 - (n ? (25 * n - 10) * n - 55 : 0) - (v >= 7 ? 36 : 0)) / 8);
};

function times(a, b) { // in the field of the code, GF(256) over 0x11d
  let z = 0;
  for (let i = 7; i >= 0; i -= 1) z = (z << 1) ^ ((z >>> 7) * 0x11d) ^ (((b >>> i) & 1) * a);
  return z;
}
function correction(data, degree) {
  const by = new Array(degree).fill(0);
  by[degree - 1] = 1;
  for (let i = 0, root = 1; i < degree; i += 1, root = times(root, 2)) {
    for (let j = 0; j < degree; j += 1) by[j] = times(by[j], root) ^ (by[j + 1] || 0);
  }
  const left = new Array(degree).fill(0);
  for (const b of data) {
    const f = b ^ left.shift();
    left.push(0);
    by.forEach((c, i) => { left[i] ^= times(c, f); });
  }
  return left;
}

function codewords(bytes, v) {
  const [ecc, blocks, room] = [ECC[v], BLOCKS[v], roomOf(v)];
  const size = room - ecc * blocks;
  const bits = [];
  const put = (value, n) => { for (let i = n - 1; i >= 0; i -= 1) bits.push((value >>> i) & 1); };
  put(4, 4);
  put(bytes.length, v < 10 ? 8 : 16);
  for (const b of bytes) put(b, 8);
  put(0, Math.min(4, size * 8 - bits.length));
  while (bits.length % 8) bits.push(0);
  const data = [];
  for (let i = 0; i < bits.length; i += 8) data.push(parseInt(bits.slice(i, i + 8).join(''), 2));
  for (let pad = 0xec; data.length < size; pad ^= 0xec ^ 0x11) data.push(pad);
  const short = blocks - (room % blocks); // the first blocks have one codeword less
  const each = Math.floor(room / blocks) - ecc;
  const parts = [];
  for (let i = 0, at = 0; i < blocks; i += 1) { const n = each + (i < short ? 0 : 1); parts.push(data.slice(at, at + n)); at += n; }
  const checks = parts.map((p) => correction(p, ecc));
  const out = [];
  for (let i = 0; i <= each; i += 1) for (const p of parts) if (i < p.length) out.push(p[i]);
  for (let i = 0; i < ecc; i += 1) for (const c of checks) out.push(c[i]);
  return out;
}

const MASKS = [(x, y) => (x + y) % 2, (x, y) => y % 2, (x) => x % 3, (x, y) => (x + y) % 3, (x, y) => (Math.floor(x / 3) + Math.floor(y / 2)) % 2,
  (x, y) => ((x * y) % 2) + ((x * y) % 3), (x, y) => (((x * y) % 2) + ((x * y) % 3)) % 2, (x, y) => (((x + y) % 2) + ((x * y) % 3)) % 2];

/** How hard a reader has it: runs, squares of one colour, what looks like a corner, and more of one colour than of the other. */
function penalty(m) {
  const n = m.length;
  let all = 0;
  for (const rows of [m, m.map((_, x) => m.map((r) => r[x]))]) {
    for (const r of rows) {
      const s = r.map((d) => (d ? '1' : '0')).join('');
      for (const run of s.match(/0{5,}|1{5,}/g) || []) all += run.length - 2;
      for (let i = 0; i + 11 <= n; i += 1) { const w = s.slice(i, i + 11); if (w === '10111010000' || w === '00001011101') all += 40; }
    }
  }
  for (let y = 1; y < n; y += 1) for (let x = 1; x < n; x += 1) if (m[y][x] === m[y - 1][x] && m[y][x] === m[y][x - 1] && m[y][x] === m[y - 1][x - 1]) all += 3;
  const dark = m.flat().filter(Boolean).length;
  return all + Math.max(0, Math.ceil(Math.abs(dark * 20 - n * n * 10) / (n * n)) - 1) * 10;
}

export function qrModules(text) {
  const bytes = new TextEncoder().encode(text);
  const v = ECC.findIndex((ecc, i) => i > 0 && 4 + (i < 10 ? 8 : 16) + bytes.length * 8 <= (roomOf(i) - ecc * BLOCKS[i]) * 8);
  if (v < 1) return null;
  const n = v * 4 + 17;
  const m = Array.from({ length: n }, () => new Array(n).fill(false));
  const fixed = Array.from({ length: n }, () => new Array(n).fill(false));
  const set = (x, y, dark) => { if (x >= 0 && y >= 0 && x < n && y < n) { m[y][x] = Boolean(dark); fixed[y][x] = true; } };
  for (let i = 0; i < n; i += 1) { set(6, i, i % 2 === 0); set(i, 6, i % 2 === 0); }
  for (const [cx, cy] of [[3, 3], [n - 4, 3], [3, n - 4]]) {
    for (let y = -4; y <= 4; y += 1) for (let x = -4; x <= 4; x += 1) { const d = Math.max(Math.abs(x), Math.abs(y)); set(cx + x, cy + y, d !== 2 && d !== 4); }
  }
  const aligns = alignsOf(v);
  const last = aligns.length - 1;
  aligns.forEach((cy, i) => aligns.forEach((cx, j) => {
    if ((i === 0 && j === 0) || (i === 0 && j === last) || (i === last && j === 0)) return;
    for (let y = -2; y <= 2; y += 1) for (let x = -2; x <= 2; x += 1) set(cx + x, cy + y, Math.max(Math.abs(x), Math.abs(y)) !== 1);
  }));
  const kind = (mask) => { // level M is 0
    let rest = mask;
    for (let i = 0; i < 10; i += 1) rest = (rest << 1) ^ ((rest >>> 9) * 0x537);
    const bits = ((mask << 10) | rest) ^ 0x5412;
    const bit = (i) => (bits >>> i) & 1;
    for (let i = 0; i <= 5; i += 1) set(8, i, bit(i));
    set(8, 7, bit(6)); set(8, 8, bit(7)); set(7, 8, bit(8));
    for (let i = 9; i < 15; i += 1) set(14 - i, 8, bit(i));
    for (let i = 0; i < 8; i += 1) set(n - 1 - i, 8, bit(i));
    for (let i = 8; i < 15; i += 1) set(8, n - 15 + i, bit(i));
    set(8, n - 8, true);
  };
  kind(0);
  if (v >= 7) {
    let rest = v;
    for (let i = 0; i < 12; i += 1) rest = (rest << 1) ^ ((rest >>> 11) * 0x1f25);
    const bits = (v << 12) | rest;
    for (let i = 0; i < 18; i += 1) { const [a, b] = [n - 11 + (i % 3), Math.floor(i / 3)]; set(a, b, (bits >>> i) & 1); set(b, a, (bits >>> i) & 1); }
  }
  const data = codewords(bytes, v);
  let at = 0;
  for (let right = n - 1; right >= 1; right -= 2) {
    if (right === 6) right = 5;
    for (let i = 0; i < n; i += 1) {
      for (const x of [right, right - 1]) {
        const y = ((right + 1) & 2) === 0 ? n - 1 - i : i;
        if (!fixed[y][x] && at < data.length * 8) { m[y][x] = Boolean((data[at >>> 3] >>> (7 - (at & 7))) & 1); at += 1; }
      }
    }
  }
  const flip = (f) => { for (let y = 0; y < n; y += 1) for (let x = 0; x < n; x += 1) if (!fixed[y][x] && f(x, y) === 0) m[y][x] = !m[y][x]; };
  let best = 0;
  let least = Infinity;
  MASKS.forEach((f, i) => { flip(f); kind(i); const p = penalty(m); if (p < least) { best = i; least = p; } flip(f); });
  flip(MASKS[best]);
  kind(best);
  return m;
}

/** The code as a picture, dark on white in every theme: some cameras read no other. null when the text is too long for one. */
export function qrSvg(text, label) {
  const m = qrModules(text);
  if (!m) return null;
  const n = m.length + 2 * QUIET;
  const NS = 'http://www.w3.org/2000/svg';
  const part = (name, attrs) => { const e = document.createElementNS(NS, name); for (const [k, v] of Object.entries(attrs)) e.setAttribute(k, v); return e; };
  const svg = part('svg', { viewBox: `0 0 ${n} ${n}`, class: 's-qr', role: 'img', 'aria-label': label, 'shape-rendering': 'crispEdges' });
  svg.appendChild(part('rect', { width: String(n), height: String(n), fill: '#fff' }));
  svg.appendChild(part('path', { fill: '#000', d: m.flatMap((r, y) => r.map((d, x) => (d ? `M${x + QUIET} ${y + QUIET}h1v1h-1z` : ''))).join('') }));
  return svg;
}
