// The links of an agent's answers, given back to a terminal that lost them (docs/web-terminal.md, "Links").
//
// An agent prints a Markdown link as an OSC 8 hyperlink: its words in a colour, where it goes kept beside them. herdr-core's replay (a
// reload, a phone waking, a tab opened again) keeps the words and the colour and drops where it goes, so a link that worked no longer
// did. The box still knows it, from the agent's own transcript (GET /api/tabs/<tab>/links): coloured words that are a link's label get
// its target back. When xterm still has the hyperlink it goes first.

import { state } from './state.js';
import { boxNow } from './box-call.js';

const LINKS_TTL_MS = 3000;
const MAX_RUN_ROWS = 8;
const WORD_RE = /[\p{L}\p{N}_]/u;

const squash = (s) => String(s).replace(/\s+/g, '');

// The coloured runs of rows y0..y1 (0-based): [{ chars: [{ ch, x, x2, y, gap }] }]. A run is text of one colour that is not the default;
// blanks do not end it (`gap` marks the character after one), nor does a row's end when the next row goes on in the same colour.
export function colouredRuns(buf, y0, y1) {
  const runs = [];
  let run = null;
  let key = '';
  const cell = buf.getNullCell();
  for (let y = y0; y <= y1; y++) {
    const line = buf.getLine(y);
    let gap = true;
    for (let x = 0; line && x < line.length; x++) {
      line.getCell(x, cell);
      const w = cell.getWidth();
      if (w === 0) continue;
      const ch = cell.getChars();
      if (!ch || ch === ' ') { gap = true; continue; }
      const k = cell.isFgDefault() ? '' : `${cell.getFgColorMode()}:${cell.getFgColor()}`;
      if (!k) run = null;
      else if (!run || k !== key || y - run.chars[run.chars.length - 1].y > 1) {
        run = { chars: [] };
        runs.push(run);
      }
      key = k;
      if (run) run.chars.push({ ch, x: x + 1, x2: x + w, y: y + 1, gap });
      gap = false;
    }
  }
  return runs;
}

// Where `label` stands in the runs, as whole words: [{ start, end }] of their first and last characters. Blanks are not compared: the
// agent wraps a label where it likes.
function findLabel(runs, label) {
  const want = squash(label);
  const out = [];
  if (!want) return out;
  for (const { chars } of runs) {
    let text = '';
    const at = [];      // the character each UTF-16 unit of `text` is of
    chars.forEach((c, i) => { for (let k = 0; k < c.ch.length; k++) at.push(i); text += c.ch; });
    for (let i = text.indexOf(want); i >= 0; i = text.indexOf(want, i + want.length)) {
      const a = at[i];
      const b = at[i + want.length - 1];
      const startsWord = a === 0 || chars[a].gap || !WORD_RE.test(chars[a - 1].ch);
      const next = chars[b + 1];
      const endsWord = !next || next.gap || !WORD_RE.test(next.ch);
      if (startsWord && endsWord) out.push({ start: chars[a], end: chars[b] });
    }
  }
  return out;
}

/**
 * The links on row `line` (1-based) of a buffer: `links` are { label, target } as written, oldest first. A label written with several
 * targets (a table of "before" and "after") is told apart by its place: the last one on the screen is the last one written.
 * Returns [{ text, range }], the longest label first where two overlap.
 */
export function answerLinksAt(buf, line, links) {
  const y = line - 1;
  const near = colouredRuns(buf, Math.max(0, y - MAX_RUN_ROWS), Math.min(buf.length - 1, y + MAX_RUN_ROWS));
  const here = near.filter((r) => r.chars[0].y <= line && r.chars[r.chars.length - 1].y >= line);
  if (!here.length) return [];
  const targets = new Map();      // label -> its targets, oldest first
  for (const l of links) {
    const k = squash(l.label);
    if (!targets.has(k)) targets.set(k, []);
    targets.get(k).push(l.target);
  }
  const found = [];
  const linear = (p, x) => p.y * 10000 + x;
  let below = null;
  for (const label of [...targets.keys()].sort((a, b) => b.length - a.length)) {
    for (const { start, end } of findLabel(here, label)) {
      if (start.y > line || end.y < line) continue;
      const from = linear(start, start.x);
      const to = linear(end, end.x2);
      if (found.some((f) => from <= f.to && f.from <= to)) continue;
      const all = targets.get(label);
      let target = all[all.length - 1];
      if (all.some((x) => x !== target)) {
        below = below || colouredRuns(buf, Math.max(0, y - MAX_RUN_ROWS), buf.length - 1);
        const after = findLabel(below, label).filter((p) => linear(p.start, p.start.x) > from).length;
        target = all[all.length - 1 - after];
      }
      if (target) found.push({ from, to, text: target, range: { start: { x: start.x, y: start.y }, end: { x: end.x2, y: end.y } } });
    }
  }
  return found.map(({ text, range }) => ({ text, range }));
}

let cached = null;      // { address, at, links: Promise } of the tab last asked about

export function linksOfTab(address, maxAge = LINKS_TTL_MS) {
  if (!cached || cached.address !== address || Date.now() - cached.at > maxAge) {
    const links = boxNow(`/api/tabs/${encodeURIComponent(address)}/links`)
      .then((r) => (r.ok ? r.json() : null)).then((d) => (d && Array.isArray(d.links) ? d.links : [])).catch(() => []);
    cached = { address, at: Date.now(), links };
  }
  return cached.links;
}

export function createAnswerLinkProvider(term, address, open) {
  return {
    provideLinks(line, callback) {
      const buf = term.buffer.active;
      const tab = state.terminals.find((x) => x.address === address);
      const agent = tab && ((tab.labels && tab.labels['swarmbox.agent']) || tab.agent);
      // the box is asked only for a row with coloured words
      if (!agent || !colouredRuns(buf, line - 1, line - 1).length) return callback(undefined);
      linksOfTab(address).then((links) => {
        const found = answerLinksAt(term.buffer.active, line, links);
        callback(found.length ? found.map((l) => ({
          ...l,
          decorations: { pointerCursor: true, underline: true },
          activate(event, uri) {
            if (!term.hasSelection()) open(event, uri);
          },
        })) : undefined);
      }).catch(() => callback(undefined));
    },
  };
}
