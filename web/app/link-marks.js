// What can be opened looks like a link (box/docs/web-terminal.md, "Links"): in an agent's tab, the addresses, the file paths the box has and
// the links of the agent's answers on the screen are underlined, and take the theme's link colour where the program gave them none (a bare
// path is plain text to the agent). Decorations of xterm.js: the terminal's text, its copy and its columns stay as they are.

import { state } from './state.js';
import { statBoxPathCached, terminalCwdFor } from './file-preview.js';
import { buildWrappedPathRun, findWrappedUrlLinks } from './terminal-links.js';
import { answerLinksAt, linksOfTab } from './answer-links.js';

const PASS_MS = 250;            // the screen is read at most this often while a program draws
const LINKS_MAX_AGE_MS = 15000;
const FOUND_MS = 60000;         // a path is asked about again after this, sooner when the box did not have it
const MISSING_MS = 15000;
const MAX_ASKED = 300;
const URL_RE = /https?:\/\/[^\s"'<>`()[\]{}\u2500-\u257F]+/gi;
// Only what is plainly a path: a name like `server.mjs` opens with a tap too, but marking each one would underline half of the screen
const PATH_RE = /^(?:file:\/\/\/|~\/|\/)/i;
const PATH_HINT_RE = /file:\/\/\/|~\/|\/(?:home|tmp|var\/tmp|root|users|workspace|work)\//i;

const asked = new Map();        // cwd + path -> { at, has: null while it is asked, then whether the box has it }

function boxHas(path, cwd, again) {
  const key = `${cwd}\0${path}`;
  const hit = asked.get(key);
  if (hit && (hit.has === null || Date.now() - hit.at < (hit.has ? FOUND_MS : MISSING_MS))) return Boolean(hit.has);
  const entry = { at: Date.now(), has: null };
  asked.delete(key);
  asked.set(key, entry);
  if (asked.size > MAX_ASKED) asked.delete(asked.keys().next().value);
  statBoxPathCached(path, cwd, '').then((stat) => { entry.has = Boolean(stat); again(); });
  return Boolean(hit && hit.has);       // what was known stands until the answer
}

/** The ranges ({ start: {x, y}, end: {x, y} }, 1-based) to mark on rows y0..y1 (0-based) of a terminal; `has(path)` is asked of each path. */
export function linkRanges(term, y0, y1, { has, links = [] }) {
  const buf = term.buffer.active;
  const out = new Map();
  const add = (range) => out.set(`${range.start.y}:${range.start.x}`, range);
  for (let y = y0; y <= Math.min(y1, buf.length - 1); y++) {
    const text = buf.getLine(y)?.translateToString(true) || '';
    if (links.length) for (const l of answerLinksAt(buf, y + 1, links)) add(l.range);
    if (/https?:/i.test(text)) {
      const wrapped = findWrappedUrlLinks(term, y + 1);
      for (const l of wrapped) add(l.range);
      for (const m of text.matchAll(URL_RE)) {
        const url = m[0].replace(/[.,;:!?]+$/, '');
        const start = { x: cellOf(buf, y, m.index), y: y + 1 };
        if (!out.has(`${start.y}:${start.x}`)) add({ start, end: { x: start.x + url.length - 1, y: y + 1 } });
      }
    }
    if (PATH_HINT_RE.test(text)) {
      const run = buildWrappedPathRun(buf, y, term.cols);
      for (const m of run ? window.PathLinks.extractPathMatches(run.logical) : []) {
        if (PATH_RE.test(m.text) && has(m.text)) add({ start: run.posForOffset(m.start, false), end: run.posForOffset(m.end, true) });
      }
    }
  }
  return [...out.values()];
}

// The 1-based column of a character of a row's text (a wide character before it takes two)
function cellOf(buf, y, index) {
  const line = buf.getLine(y);
  let at = 0;
  for (let x = 0; x < line.length; x++) {
    const cell = line.getCell(x);
    if (cell.getWidth() === 0) continue;
    if (at >= index) return x + 1;
    at += cell.getChars().length || 1;
  }
  return index + 1;
}

// A range as one piece per row, without the blanks at a row's start and end: [{ line (0-based), x (0-based), width, plain }]
export function piecesOf(buf, { start, end }) {
  const out = [];
  for (let y = start.y; y <= end.y; y++) {
    const line = buf.getLine(y - 1);
    if (!line) continue;
    const blank = (x) => { const c = line.getCell(x); return !c || (c.getWidth() !== 0 && !c.getChars().trim()); };
    let a = y === start.y ? start.x - 1 : 0;
    let b = y === end.y ? end.x - 1 : line.length - 1;
    while (a <= b && blank(a)) a++;
    while (b >= a && blank(b)) b--;
    if (a <= b) out.push({ line: y - 1, x: a, width: b - a + 1, plain: line.getCell(a).isFgDefault() });
  }
  return out;
}

/** Keeps the links on the screen of an agent's terminal marked as it is drawn and scrolled. */
export function attachLinkMarks(term, address) {
  let marks = new Map();        // key -> decoration
  let look = '';
  let timer = 0;
  let gone = false;

  const clear = () => {
    for (const d of marks.values()) d.dispose();
    marks = new Map();
  };

  const pass = async () => {
    if (gone || state.activeId !== address || document.hidden) return;
    const tab = state.terminals.find((x) => x.address === address);
    if (!tab || !((tab.labels && tab.labels['swarmbox.agent']) || tab.agent)) { clear(); return; }
    const links = await linksOfTab(address, LINKS_MAX_AGE_MS);
    if (gone || state.activeId !== address) return;
    const buf = term.buffer.active;
    const color = (term.options.theme && term.options.theme.brightBlue) || '#7aa2f7';
    // a decoration keeps the size and the colour it was made with
    const cell = term._core?._renderService?.dimensions?.css?.cell || {};
    const now = `${buf.type} ${term.cols} ${cell.width} ${cell.height} ${color}`;
    if (now !== look) { clear(); look = now; }
    const cwd = terminalCwdFor(address);
    const ranges = linkRanges(term, buf.viewportY, buf.viewportY + term.rows - 1, { links, has: (p) => boxHas(p, cwd, schedule) });
    const wanted = new Map();
    for (const r of ranges) for (const p of piecesOf(buf, r)) wanted.set(`${p.line}:${p.x}:${p.width}:${p.plain}`, p);
    const kept = new Map();
    for (const [key, d] of marks) {
      // the line of a mark moves as the scrollback is trimmed: its key is made again from where it is now
      const at = d.isDisposed ? '' : `${d.marker.line}:${key.slice(key.indexOf(':') + 1)}`;
      if (at && wanted.has(at) && !kept.has(at)) kept.set(at, d);
      else d.dispose();
    }
    marks = kept;
    for (const [key, p] of wanted) {
      if (marks.has(key)) continue;
      const marker = term.registerMarker(p.line - buf.baseY - buf.cursorY);
      const d = marker && term.registerDecoration({ marker, x: p.x, width: p.width, ...(p.plain ? { foregroundColor: color } : {}) });
      if (!d) continue;
      d.onRender((el) => { el.classList.add('term-link-mark'); el.style.setProperty('--link', color); });
      d.onDispose(() => marker.dispose());
      marks.set(key, d);
    }
  };

  function schedule() {
    if (timer || gone) return;
    timer = setTimeout(() => { timer = 0; pass().catch(() => {}); }, PASS_MS);
  }
  term.onRender(schedule);
  term.onScroll(schedule);
  return () => { gone = true; clearTimeout(timer); };
}
