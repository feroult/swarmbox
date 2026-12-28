// The Markdown of the Chat, drawn while it is still being written (docs/chat-mode.md, "The page"). Three things keep it still:
//   - only what can be drawn is drawn: a table with no body yet, half a code fence or an open ** wait a moment, or are closed for now;
//   - the text is cut at its blank lines, and a piece that did not change is not touched, so a long answer costs its last piece;
//   - a piece that changed is changed in place, node by node: a selection, a scrolled code block or an open <details> stays as it was.
import { renderMarkdown } from '../viewer/markdown.js';

const FENCE = /^\s*(`{3,}|~{3,})(.*)$/;
const TABLE_SEP = /^\s*\|?\s*:?-{3,}:?\s*(?:\|\s*:?-{3,}:?\s*)*\|?\s*$/;

// Closes what is open at the end of a paragraph, so that its words are drawn as they will be and not first with their signs
function closeInline(p) {
  let s = p;
  const ticks = (s.match(/`/g) || []).length;
  if (ticks % 2) return /`$/.test(s) ? s.slice(0, -1) : `${s}\``;
  const bare = s.replace(/`[^`\n]*`/g, (m) => 'x'.repeat(m.length));
  const link = /!?\[([^\]\n]*)(?:\](?:\([^)\n]*)?)?$/.exec(bare);
  if (link) s = s.slice(0, link.index) + s.slice(link.index).replace(/^!?\[/, '').replace(/\](?:\([^)]*)?$/, '');
  for (const sign of ['**', '~~', '__']) {
    const n = s.replace(/`[^`\n]*`/g, '').split(sign).length - 1;
    if (n % 2) s = s.endsWith(sign) ? s.slice(0, -2) : s.replace(new RegExp(`(\\${sign[0]})$`), '') + sign;
  }
  if (/(^|[\s(])\*[^*\s][^*\n]*$/.test(s.replace(/\*\*/g, '  '))) s = s.replace(/\*?$/, '*');
  return s;
}

// whole(text): as much of a text still being written as can be drawn without changing its shape a moment later
export function whole(text) {
  const lines = String(text || '').split('\n');
  let fence = '';
  for (let i = 0; i < lines.length; i++) {
    const m = FENCE.exec(lines[i]);
    if (!m) continue;
    if (!fence) {
      if (i === lines.length - 1) { lines.pop(); return lines.join('\n'); } // its language is still being written
      fence = m[1];
    } else if (m[1].startsWith(fence) && !m[2].trim()) fence = '';
  }
  if (lines.length > 1 && !lines[lines.length - 1] && lines[lines.length - 2].trim() && !fence) lines.pop(); // the next line may go on with it
  const last = lines[lines.length - 1];
  if (fence) return /^\s*[`~]{1,2}$/.test(last) ? lines.slice(0, -1).join('\n') : lines.join('\n');
  // a sign with no words after it yet
  if (/^\s*(#{1,6}|[-*+•]|\d{1,3}[.)]?|>|[`~]{1,2}|[-*_=]{2,}|\|)\s*$/.test(last)) lines.pop();
  let start = lines.length;
  while (start > 0 && lines[start - 1].trim()) start--;
  const head = lines.slice(0, start);
  const tail = lines.slice(start);
  const row = tail.findIndex((l) => /^\s*\|/.test(l));
  if (row >= 0) {
    const table = tail.slice(row);
    if (table.length < 3 || !TABLE_SEP.test(table[1])) return [...head, ...tail.slice(0, row)].join('\n');
    if (!/\|\s*$/.test(table[table.length - 1])) tail.pop(); // a row comes whole
    return [...head, ...tail].join('\n');
  }
  const code = tail.findLastIndex((l) => FENCE.test(l)) + 1;
  if (code < tail.length) tail.splice(code, tail.length, closeInline(tail.slice(code).join('\n')));
  return [...head, ...tail].join('\n');
}

// The text cut at its blank lines, never inside a code block or a list
export function piecesOf(text) {
  const out = [];
  let cur = [];
  let fence = '';
  let list = false;
  const lines = String(text || '').split('\n');
  for (let i = 0; i < lines.length; i++) {
    const l = lines[i];
    const m = FENCE.exec(l);
    if (m) {
      if (!fence) fence = m[1];
      else if (m[1].startsWith(fence) && !m[2].trim()) fence = '';
    }
    const blank = !l.trim();
    if (!blank && !cur.length) list = /^\s*(?:[-*+•]|\d{1,9}[.)])\s/.test(l);
    if (blank && !fence && cur.length) {
      const next = lines.slice(i + 1).find((x) => x.trim());
      const goesOn = list && next !== undefined && /^(?:\s{2,}\S|\s*(?:[-*+•]|\d{1,9}[.)])\s)/.test(next);
      if (!goesOn) { out.push(cur.join('\n')); cur = []; continue; }
    }
    if (!blank || cur.length) cur.push(l);
  }
  if (cur.length) out.push(cur.join('\n'));
  return out;
}

// morph(a, b): the children of `a` become those of `b`, keeping every node that can stay
export function morph(a, b) {
  let x = a.firstChild;
  for (const y of [...b.childNodes]) {
    if (!x) { a.appendChild(y); continue; }
    const next = x.nextSibling;
    if (x.nodeName !== y.nodeName) a.replaceChild(y, x);
    else if (x.nodeType !== 1) {
      const now = x.nodeValue;
      if (now !== y.nodeValue) { if (y.nodeValue.startsWith(now)) x.appendData(y.nodeValue.slice(now.length)); else x.nodeValue = y.nodeValue; }
    } else {
      for (const { name, value } of [...y.attributes]) if (x.getAttribute(name) !== value) x.setAttribute(name, value);
      for (const { name } of [...x.attributes]) if (!y.hasAttribute(name) && !(name === 'open' && x.nodeName === 'DETAILS')) x.removeAttribute(name);
      morph(x, y);
    }
    x = next;
  }
  while (x) { const next = x.nextSibling; a.removeChild(x); x = next; }
}

// What an answer may not bring into the page: names that could stand for the page's own elements, and pictures from other sites (the
// page's policy blocks them, and asking for one would tell that site): those are links.
function tame(root) {
  for (const e of root.querySelectorAll('[id], [name]')) { e.removeAttribute('id'); e.removeAttribute('name'); }
  for (const img of root.querySelectorAll('img')) {
    const src = img.getAttribute('src') || '';
    if (!/^https?:/i.test(src)) continue;
    const a = document.createElement('a');
    Object.assign(a, { href: src, target: '_blank', rel: 'noopener noreferrer', textContent: img.getAttribute('alt') || src });
    (img.closest('.sbv-md-img-wrap') || img).replaceWith(a);
  }
}

// Draws `text` in `box`. live: it is still being written.
export function drawText(box, text, { cwd = '', live = false } = {}) {
  const pieces = piecesOf(live ? whole(text) : text);
  const known = box.__pieces || (box.__pieces = []);
  pieces.forEach((src, i) => {
    let at = known[i];
    if (at && at.src === src) return;
    if (!at) {
      at = known[i] = { node: document.createElement('div') };
      at.node.className = 'c-md-piece';
      box.appendChild(at.node);
    }
    at.src = src;
    const t = document.createElement('template');
    t.innerHTML = renderMarkdown(src, cwd);
    tame(t.content);
    morph(at.node, t.content);
  });
  for (const at of known.splice(pieces.length)) at.node.remove();
  // where the writing is: the last line of words, which has the mark (chat.css)
  for (const e of box.querySelectorAll('.is-writing')) e.classList.remove('is-writing');
  if (!live) return;
  let e = box;
  while (e.lastElementChild && /^(DIV|UL|OL|LI|P|H[1-6]|BLOCKQUOTE)$/.test(e.lastElementChild.nodeName)) e = e.lastElementChild;
  if (/^(LI|P|H[1-6])$/.test(e.nodeName)) e.classList.add('is-writing');
}
