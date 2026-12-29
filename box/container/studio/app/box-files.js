// The files of the box for the page (contracts/box-v1, `files`): what a path a person or a terminal gave is, a folder, a text, and the address of the
// bytes. A path may name a line (a.js:12, a.js#L3-L9), begin with ~ or file://, or be relative to a folder.
import { actGroup, readGroup } from './box-api.js';

const RAW = '/box/v1/files/raw/box/';

/** { path, line, endLine, col } of a path as it is written somewhere. */
export function pathTarget(given) {
  let path = String(given || '').trim();
  if (/^(<.*>|".*"|'.*')$/.test(path)) path = path.slice(1, -1).trim();
  if (/^file:\/\//i.test(path)) {
    try { const u = new URL(path); path = decodeURIComponent(u.pathname) + u.hash; } catch (_) { path = path.slice(7); }
  }
  const mark = /#L(\d+)(?:-L?(\d+))?$/i.exec(path);
  const colon = mark ? null : /:(\d+)(?::(\d+))?$/.exec(path);
  if (mark || colon) path = path.slice(0, (mark || colon).index);
  return { path, line: Number((mark || colon || [])[1]) || null, endLine: Number((mark || [])[2]) || null, col: Number((colon || [])[2]) || null };
}

/** The address of the bytes of a file; `?download=1` gives them to keep. */
export const rawUrl = (path) => RAW + String(path || '').replace(/^\/+/, '').split('/').map(encodeURIComponent).join('/');
/** The path an address of bytes is of, or ''. */
export const pathOfRaw = (address) => (address.startsWith(RAW) ? `/${decodeURIComponent(address.slice(RAW.length))}` : '');

let roots = null;
async function short(path, options) {
  roots ||= readGroup('files', options).then((o) => o.roots).catch(() => { roots = null; return ['']; });
  const [home] = await roots;
  return home && (path === home || path.startsWith(`${home}/`)) ? `~${path.slice(home.length)}` : path;
}
const folderOf = (path) => path.slice(0, path.lastIndexOf('/')) || '/';
const shownOf = (f) => ({ ...f, category: f.category === 'text' ? 'code' : f.category, rawUrl: f.kind === 'file' ? rawUrl(f.path) : '' });

/** What a path is, where the page looks for a relative one: in `cwd`, then in `fallbackDir`. Fails with not_found, outside, secret... */
export async function statFile(given, { cwd = '', fallbackDir = '', ...options } = {}) {
  const { path, ...at } = pathTarget(given);
  let refused = null;
  for (const base of /^[/~]/.test(path) || !cwd ? [cwd || fallbackDir] : [...new Set([cwd, fallbackDir || cwd])]) {
    try {
      const f = await readGroup('files', { view: 'stat', query: { path, in: base }, ...options });
      const dir = f.kind === 'dir' ? f.path : folderOf(f.path);
      return { ...shownOf(f), ...at, dir, displayPath: await short(f.path, options) };
    } catch (err) {
      if (!err.data || !err.data.error || err.data.error.startsWith('action_')) throw err; // no answer
      if (!refused || err.data.error !== 'not_found') refused = err;
    }
  }
  throw refused;
}
export async function listFolder(path, options) {
  const { entries, truncated } = await readGroup('files', { view: 'list', query: { path }, ...options });
  return { items: entries.map(shownOf), truncated };
}
export const readText = async (path, options) => { const o = shownOf(await readGroup('files', { view: 'text', query: { path }, ...options })); return { ...o, dir: folderOf(o.path) }; };
/** The files of a folder with these letters in their path. */
export const findFiles = async (folder, letters) => (await readGroup('files', { view: 'find', query: { in: folder, q: letters }, background: true })).files;

export async function base64Of(blob) {
  const bytes = new Uint8Array(await blob.arrayBuffer());
  let s = '';
  for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(s);
}
/** Keeps a picture a person pasted: its path, to name it to an agent. */
export const keepImage = async (blob) => (await actGroup('files', 'keep_image', '', { data: await base64Of(blob) })).result.path;
