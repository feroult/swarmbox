// The plain values of every contract: a time, a text, a place.
import path from 'node:path';
import { badRequest } from './refusal.mjs';

export const time = (ms) => new Date(Number(ms) || 0).toISOString();
export const text = (v) => (typeof v === 'string' ? v : v === undefined || v === null ? '' : String(v));
/** The first characters, never half of one. */
export const start = (s, n) => (s.length <= n ? s : s.slice(0, n).replace(/[\uD800-\uDBFF]$/, ''));
const below = (dir, file) => (file === dir ? '' : file.startsWith(dir === '/' ? '/' : `${dir}/`) ? file.slice(dir === '/' ? 1 : dir.length + 1) : null);

/** A path as a place: never absolute. `folder`: the session's. */
export function placeOf(file, { home, folder }) {
  const full = path.resolve(folder || home, text(file).replace(/^~(?=\/|$)/, home));
  for (const [root, dir] of [['session', folder], ['home', home], ['box', '/']]) {
    const rest = dir ? below(dir, full) : null;
    if (rest !== null) return { root, path: rest };
  }
  return { root: 'box', path: '' };
}
export const pathOf = (place, { home, folder = '/' }) => path.join({ home, session: folder }[place.root] || '/', place.path);

/** The number `name` of a query, from 1 to `max`, which it also is when it is not given. */
export function numberIn(q, name, max) {
  if (!q.has(name)) return max;
  const n = Number(q.get(name));
  if (!Number.isInteger(n) || n < 1) throw badRequest(`${name} is not a number from 1 on`);
  return Math.min(n, max);
}
