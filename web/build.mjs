#!/usr/bin/env node
// Makes the Web Studio: from these sources, a folder of finished files that the gateway gives as they are (box/docs/web-terminal.md).
//
//   node build.mjs OUT                  what the image does: the modules bundled, xterm, Mermaid and the fonts beside them, all packed
//   node build.mjs OUT --plain          the modules as they are, for a checkout and its tests: no program of npm runs
//   node build.mjs OUT --vendor DIR     what is not ours taken from a folder made before, in place of node_modules/ and assets/
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import zlib from 'node:zlib';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const NOT_PAGES = new Set(['app', 'viewer', 'node_modules', 'assets', 'tests', 'package.json', 'package-lock.json', 'build.mjs', 'AGENTS.md', 'README.md']);
const SCRIPT = /<script type="module" src="\/([\w-]+)\.js">/g;
const NAMED = /\b(src|href)="(\/(?!vendor\/)[\w./-]+\.(?:js|css))"/g;
const PACKED = new Set(['.js', '.css', '.html', '.svg', '.json', '.webmanifest']);
const PACKED_FROM = 1024; // bytes: less than this is as quick unpacked

const symbols = (name) => `node_modules/@fontsource/noto-sans-symbols-2/files/noto-sans-symbols-2-${name}-400-normal.woff2`;
/** What the pages use that is not ours, under /vendor: nothing is asked of another place. `assets/` is what the Dockerfile downloads. */
export const VENDOR = {
  'xterm.js': 'node_modules/@xterm/xterm/lib/xterm.js',
  'xterm.css': 'node_modules/@xterm/xterm/css/xterm.css',
  ...Object.fromEntries(['fit', 'web-links', 'canvas', 'unicode11'].map((n) => [`addon-${n}.js`, `node_modules/@xterm/addon-${n}/lib/addon-${n}.js`])),
  'mermaid.js': 'assets/mermaid.min.js',
  ...Object.fromEntries(['Regular', 'SemiBold', 'Bold', 'Italic'].map((n) => [`fonts/JetBrainsMono-${n}.woff2`, `assets/JetBrainsMono-${n}.woff2`])),
  'fonts/noto-symbols-braille.woff2': symbols('braille'),
  'fonts/noto-symbols-math.woff2': symbols('math'),
  'fonts/noto-symbols.woff2': symbols('symbols'),
  'fonts/nerd-symbols.woff2': 'node_modules/@azurity/pure-nerd-font/PureNerdFont.woff2',
};

function copy(from, to) {
  fs.mkdirSync(path.dirname(to), { recursive: true });
  fs.copyFileSync(from, to);
}

/**
 * The modules the pages start with, by name. A page has ONE: app/i18n.js waits for the box's language (a top-level await), and in Safari up to iOS 26
 * a second module script does not wait for what the first one still waits for: it runs with its imports undefined, and the page stays an empty frame.
 */
export const entriesOf = (dir) => [...new Set(fs.readdirSync(dir).filter((n) => n.endsWith('.html')).flatMap((n) => [...fs.readFileSync(path.join(dir, n), 'utf8').matchAll(SCRIPT)].map((m) => m[1])))].sort();

/** One file for each page, and what two of them share once: a page has one state, whichever of its scripts reads it. */
async function bundle(out) {
  const { build } = await import('esbuild');
  await build({
    entryPoints: entriesOf(HERE).map((n) => path.join(HERE, `${n}.js`)), outdir: out, chunkNames: 'parts/[hash]', bundle: true, splitting: true, format: 'esm', target: 'es2022', logLevel: 'warning', allowOverwrite: true,
  });
}

/**
 * A page names its scripts and styles by what is in them. It is never kept and they may be, unasked, by a tunnel or by a telephone that brings a
 * tab back: a new page with an old script shows keys in place of words. What is new has a new address.
 */
export function named(html, dir) {
  return html.replace(NAMED, (all, attr, url) => {
    const file = path.join(dir, url);
    if (!fs.existsSync(file)) throw new Error(`a page asks for ${url}, which is not there`);
    return `${attr}="${url}?v=${createHash('sha256').update(fs.readFileSync(file)).digest('base64url').slice(0, 12)}"`;
  });
}

function pack(file) {
  const bytes = fs.readFileSync(file);
  if (!PACKED.has(path.extname(file)) || bytes.length < PACKED_FROM) return;
  fs.writeFileSync(`${file}.br`, zlib.brotliCompressSync(bytes, { params: { [zlib.constants.BROTLI_PARAM_QUALITY]: 9, [zlib.constants.BROTLI_PARAM_SIZE_HINT]: bytes.length } }));
  fs.writeFileSync(`${file}.gz`, zlib.gzipSync(bytes, { level: 9 }));
}

export async function build(out, { plain = false, vendor = null } = {}) {
  fs.mkdirSync(out, { recursive: true });
  for (const name of fs.readdirSync(HERE)) {
    if (!(NOT_PAGES.has(name) || name === 'viewer.js') || (plain && ['app', 'viewer', 'viewer.js'].includes(name))) fs.cpSync(path.join(HERE, name), path.join(out, name), { recursive: true });
  }
  if (vendor) fs.cpSync(vendor, path.join(out, 'vendor'), { recursive: true });
  else for (const [name, from] of Object.entries(VENDOR)) copy(path.join(HERE, from), path.join(out, 'vendor', name));
  if (!plain) await bundle(out);
  for (const name of fs.readdirSync(out).filter((n) => n.endsWith('.html'))) {
    const file = path.join(out, name);
    fs.writeFileSync(file, named(fs.readFileSync(file, 'utf8'), out));
  }
  if (!plain) for (const e of fs.readdirSync(out, { recursive: true, withFileTypes: true })) if (e.isFile() && !/\.(br|gz)$/.test(e.name)) pack(path.join(e.parentPath, e.name));
}

if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  const at = args.indexOf('--vendor');
  const vendor = at < 0 ? null : args.splice(at, 2)[1];
  const plain = args.includes('--plain');
  const [out, ...rest] = args.filter((a) => a !== '--plain');
  if (!out || rest.length || (at >= 0 && !vendor)) { console.error('usage: build.mjs OUT [--plain] [--vendor DIR]'); process.exit(2); }
  await build(path.resolve(out), { plain, vendor: vendor && path.resolve(vendor) });
}
