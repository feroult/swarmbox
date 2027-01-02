// What a conversation of the Chat is drawn with (box/docs/chat-mode.md, "The page"): one element per item, drawn again only when its item
// changed, and the same cards for every agent. The page never asks which agent it is: a card follows the kind of the item (read, edit,
// execute, search, fetch, agent, mcp, other), its status and what it holds. /chat-catalog shows every card in every state.
import { showPicture } from './chat-picture.js';
import { el, copyText } from './dom.js';
import { t, has, locale } from './i18n.js';
import { pathOf } from './box-rows.js';
import { childrenOf, countDiff, inputOf, isBusy, programsOf, shortPath, typedOf } from './chat-model.js';
import { drawText } from './chat-text.js';
import { highlightCode, highlightLines } from '../viewer/highlight.js';
import { escHtml } from '../viewer/utils.js';

const svg = (d, size = 14) => `<svg viewBox="0 0 16 16" width="${size}" height="${size}" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
export const ICONS = {
  read: svg('<path d="M4 1.8h5.2L12.5 5v9.2H4z"/><path d="M9 2v3.2h3.4M6.3 8.2h4M6.3 10.8h4"/>'),
  edit: svg('<path d="M10.8 2.6l2.6 2.6-7.7 7.7-3.2.6.6-3.2z"/><path d="M9.3 4.1l2.6 2.6"/>'),
  execute: svg('<path d="M2.8 4.2L6.6 8l-3.8 3.8M8.4 12h4.8"/>'),
  search: svg('<circle cx="7" cy="7" r="4.2"/><path d="M10.2 10.2l3.3 3.3"/>'),
  fetch: svg('<circle cx="8" cy="8" r="5.8"/><path d="M2.3 8h11.4M8 2.2c2 1.8 2.8 3.7 2.8 5.8S10 12 8 13.8C6 12 5.2 10.1 5.2 8S6 4 8 2.2z"/>'),
  agent: svg('<rect x="3" y="5.2" width="10" height="7.6" rx="2.2"/><path d="M8 5.2V2.6M6 8.6v1M10 8.6v1"/>'),
  mcp: svg('<path d="M6 2.5v3M10 2.5v3M4 5.5h8v2.2a4 4 0 0 1-8 0zM8 11.7v2.1"/>'),
  other: svg('<circle cx="8" cy="8" r="2.2"/><path d="M8 2.2v2M8 11.8v2M2.2 8h2M11.8 8h2M3.9 3.9l1.4 1.4M10.7 10.7l1.4 1.4M12.1 3.9l-1.4 1.4M5.3 10.7l-1.4 1.4"/>'),
  thought: svg('<path d="M8 2.2a4.3 4.3 0 0 0-2.4 7.8c.5.4.7.8.7 1.4h3.4c0-.6.2-1 .7-1.4A4.3 4.3 0 0 0 8 2.2zM6.6 13.6h2.8"/>'),
  question: svg('<circle cx="8" cy="8" r="5.8"/><path d="M6.3 6.5a1.75 1.75 0 1 1 2.4 1.65c-.5.25-.7.6-.7 1.15M8 11.3v.01"/>'),
  plan: svg('<path d="M6.2 4.2h7M6.2 8h7M6.2 11.8h7M2.6 4.2l.7.7 1.2-1.4M2.6 8l.7.7 1.2-1.4M2.6 11.8l.7.7 1.2-1.4"/>'),
  steps: svg('<path d="M3 4.2h10M3 8h10M3 11.8h6"/>'),
  open: svg('<path d="M6.5 3.5H4A1.5 1.5 0 0 0 2.5 5v7A1.5 1.5 0 0 0 4 13.5h7a1.5 1.5 0 0 0 1.5-1.5V9.5M9.5 2.5h4v4M13.2 2.8L7.5 8.5"/>', 13),
  chevron: svg('<path d="M6 4l4 4-4 4"/>', 12),
  copy: svg('<rect x="5.5" y="5.5" width="8" height="8" rx="1.6"/><path d="M10.5 3.2A1.3 1.3 0 0 0 9.2 2.5H4A1.5 1.5 0 0 0 2.5 4v5.2c0 .6.3 1 .7 1.3"/>', 13),
  check: svg('<path d="M3.5 8.5l3 3 6-7"/>', 13),
  given: svg('<path d="M8 2.8v8.4M4.6 8L8 11.4 11.4 8M3.4 13.6h9.2"/>', 13),
  steered: svg('<path d="M10.2 3.4l3 3-3 3M13 6.4H6.2a3.4 3.4 0 0 0 0 6.8h2"/>', 13),
  lost: svg('<circle cx="8" cy="8" r="5.8"/><path d="M4 12L12 4"/>', 13),
  close: svg('<path d="M4.2 4.2l7.6 7.6M11.8 4.2l-7.6 7.6"/>', 12),
};
export const icon = (name, cls = 'c-ico') => { const s = el('span', { class: cls, 'aria-hidden': 'true' }); s.innerHTML = ICONS[name] || ICONS.other; return s; };

const ANSI = /\u001b(?:\[[0-9;?]*[ -/]*[@-~]|\][^\u0007]*(?:\u0007|\u001b\\))/g;
const plain = (s) => String(s || '').replace(ANSI, '').replace(/\r\n?/g, '\n').replace(/\s+$/, '');
const DIFF_LINES = 16;       // of a diff before "Show all"
const NEW_LINES = 10;        // of a file that did not exist: all of it is new
const MAX_DIFF_LINES = 1500; // drawn at all
const MAX_TEXT = 40000;      // characters of a tool's output drawn at once

// The words of a code the engine or an agent sent, else its own English
const worded = (key, vars, fallback) => (has(key) ? t(key, vars) : fallback);

export const verbOf = (it) => {
  const kind = ICONS[it.kind] ? it.kind : 'other';
  if (it.created) return t('chat.created_file');
  if (it.status === 'writing' && kind === 'execute') return t('chat.writing_command');
  if (it.status === 'writing' && kind === 'edit') return t('chat.writing_file');
  if (it.status === 'done' || (it.status === 'failed' && kind === 'execute')) return t(`chat.did_${kind}`); // a command that failed did run
  return isBusy(it) && it.status !== 'pending' ? t(`chat.doing_${kind}`) : t(`chat.to_${kind}`); // it did not happen, or not yet
};

// "mcp__notes__add" is `notes · add`
const nameOf = (it) => { const m = /^mcp__(.+?)__(.+)$/.exec(it.name || ''); return m ? `${m[1].replace(/^claude_ai_/, '')} · ${m[2]}` : it.name || ''; };

const fileOf = (d, ctx) => pathOf(d.file, ctx.home, ctx.cwd);

export function targetOf(it, ctx) {
  const input = inputOf(it);
  if (it.kind === 'mcp') return nameOf(it);
  if ((it.diffs || []).length) return it.diffs.map((d) => shortPath(fileOf(d, ctx), ctx.cwd, ctx.home)).join(', ');
  if (it.kind === 'execute' && it.status !== 'writing') return programsOf(input.command || input.CommandLine || it.title); // all of it is under the row
  const title = it.title && it.title !== it.name ? it.title : '';
  if (!title && it.status === 'writing') { const w = typedOf(it.input); return it.kind === 'agent' ? w.about : shortPath(w.path, ctx.cwd, ctx.home); }
  if (it.kind === 'other' || !it.kind) return title ? `${nameOf(it)} · ${title}` : nameOf(it);
  return shortPath(title, ctx.cwd, ctx.home) || nameOf(it);
}

export const seconds = (s) => (s < 60 ? t('chat.secs', { n: s }) : t('chat.mins', { m: Math.floor(s / 60), s: String(s % 60).padStart(2, '0') }));

function countEl(diffs) {
  const { added, removed } = countDiff(diffs);
  return el('span', { class: 'c-count', 'aria-label': t('chat.diff_count', { added, removed }) },
    added ? el('span', { class: 'c-add', text: `+${added}` }) : null, removed ? el('span', { class: 'c-del', text: `−${removed}` }) : null);
}

function copyButton(text, label = t('chat.copy')) {
  const b = el('button', { type: 'button', class: 'c-icon-btn c-copy', title: label, 'aria-label': label });
  b.innerHTML = ICONS.copy;
  b.addEventListener('click', async (e) => {
    e.stopPropagation();
    if (!await copyText(typeof text === 'function' ? text() : text)) return;
    b.innerHTML = ICONS.check;
    setTimeout(() => { b.innerHTML = ICONS.copy; }, 1400);
  });
  return b;
}

// A block of plain text that scrolls inside itself, with its copy button
function outputEl(text, { cls = '', label = '' } = {}) {
  const all = plain(text);
  const pre = el('pre', { class: 'c-pre', tabindex: '0', ...(label ? { 'aria-label': label } : {}) });
  const cut = all.length > MAX_TEXT ? `${all.slice(0, MAX_TEXT)}\n…` : all;
  pre.textContent = cut;
  return el('div', { class: `c-out ${cls}` }, pre, copyButton(all));
}

// What an agent is writing, piece by piece: only the lines that changed are drawn again, and it shows the last one until its reader scrolls up
function typingEl() {
  let all = '';
  let stuck = true;
  const drawn = [];
  const pre = el('pre', { class: 'c-pre', tabindex: '0' });
  pre.addEventListener('scroll', () => { stuck = pre.scrollHeight - pre.scrollTop - pre.clientHeight < 8; }, { passive: true });
  return {
    el: el('div', { class: 'c-out is-typing' }, pre, copyButton(() => all)),
    draw({ text, lang }) {
      all = plain(text);
      const lines = highlightLines(all, all.length > MAX_TEXT ? '' : lang); // escaped by it
      while (pre.children.length > lines.length) { pre.lastChild.remove(); drawn.pop(); }
      lines.forEach((html, i) => {
        if (drawn[i] === html) return;
        drawn[i] = html;
        (pre.children[i] || pre.appendChild(el('span', { class: 'c-typed' }))).innerHTML = `${html}\n`;
      });
      if (stuck) pre.scrollTop = pre.scrollHeight;
    },
  };
}

// One terminal frame holding a command ($ ...) and its output together
function termEl(command, output, { bad = false, noOutput = false } = {}) {
  const parts = [];
  if (command) {
    const cmdText = plain(command);
    const code = el('code', { 'aria-label': t('chat.command') });
    const cut = cmdText.length > MAX_TEXT ? `${cmdText.slice(0, MAX_TEXT)}\n…` : cmdText;
    code.innerHTML = highlightCode(cut, 'bash'); // escaped by it
    parts.push(el('div', { class: 'c-term-cmd' }, el('span', { class: 'c-term-prompt', 'aria-hidden': 'true', text: '$' }), code, copyButton(cmdText)));
  }
  if (output) parts.push(outputEl(output, { cls: bad ? 'is-bad' : '', label: t('chat.output') }));
  else if (noOutput) parts.push(el('p', { class: 'c-about c-term-empty', text: t('chat.no_output') }));
  return el('div', { class: `c-term${bad ? ' is-bad' : ''}` }, parts);
}

const codeEl = (html, text) => { const c = el('span', { class: 'c-code' }); if (html) c.innerHTML = html; else c.textContent = text || ' '; return c; };

// A file as the agent read it, with the numbers of its lines beside them; null when the text is not that
const NUMBERED = /^\s*(\d+)[\t→](.*)$/;
function readEl(text, path, ctx) {
  const rows = plain(text).slice(0, MAX_TEXT).split('\n').map((l) => NUMBERED.exec(l));
  while (rows.length && !rows[rows.length - 1]) rows.pop();
  if (!rows.length || rows.some((x) => !x)) return null;
  const raw = rows.map((x) => x[2]).join('\n');
  const code = highlightLines(raw, path);
  const firstNo = rows[0][1];
  const lastNo = rows[rows.length - 1][1];
  const range = firstNo === lastNo ? `L${firstNo}` : `L${firstNo}-${lastNo}`;
  const head = el('div', { class: 'c-diff-head' },
    path ? el('button', { type: 'button', class: 'c-link c-diff-name', text: shortPath(path, ctx.cwd, ctx.home), title: path, onClick: () => ctx.open(path) }) : el('span', { class: 'c-diff-name' }),
    el('span', { class: 'c-diff-acts' }, el('span', { class: 'c-meta', text: range }), copyButton(raw), path ? openButton(path, ctx) : null));
  return el('div', { class: 'c-diff' }, head, el('div', { class: 'c-diff-lines', tabindex: '0', role: 'group', 'aria-label': t('chat.output') },
    el('div', { class: 'c-diff-in' }, rows.map((x, i) => el('div', { class: 'c-ln' }, el('span', { class: 'c-no', 'aria-hidden': 'true', text: x[1] }), codeEl(code[i], x[2]))))));
}

// Inline token-level diff ranges for a pair of removed/added lines, applied safely over syntax-highlighted HTML
const WORD_TOK = /[A-Za-z0-9_]+|\s+|(?:>=|<=|==|!=|===|!==|=>|->|\+\+|--|\|\||&&)|[^\w\s]/g;
function wordDiff(a, b) {
  if (!a || !b || a === b || a.length > 500 || b.length > 500) return null;
  const ta = a.match(WORD_TOK) || [];
  const tb = b.match(WORD_TOK) || [];
  let p = 0;
  while (p < ta.length && p < tb.length && ta[p] === tb[p]) p++;
  let s = 0;
  while (s < ta.length - p && s < tb.length - p && ta[ta.length - 1 - s] === tb[tb.length - 1 - s]) s++;
  const pre = ta.slice(0, p).join('');
  const suf = s ? ta.slice(ta.length - s).join('') : '';
  if (!pre.trim() && !suf.trim()) return null;
  return { del: [pre.length, a.length - suf.length], add: [pre.length, b.length - suf.length] };
}

function markHtml(html, from, to, cls) {
  if (from >= to) return html;
  let pos = 0;
  let open = false;
  let out = '';
  const parts = html.match(/<[^>]+>|&[^;]+;|[\s\S]/g) || [];
  for (let i = 0; i < parts.length; i++) {
    const part = parts[i];
    if (part[0] === '<') {
      if (open) { out += '</span>'; open = false; }
      out += part;
      continue;
    }
    const want = pos >= from && pos < to;
    if (want && !open) { out += `<span class="${cls}">`; open = true; }
    else if (!want && open) { out += '</span>'; open = false; }
    out += part;
    pos += 1;
  }
  if (open) out += '</span>';
  return out;
}

// What an option would look like: code in its fence is shown as that code
function previewEl(text) {
  const fence = /^\s*```([\w+-]*)[^\n]*\n([\s\S]*?)\n?```\s*$/.exec(text);
  const pre = el('pre', { class: 'c-choice-preview' });
  if (fence && fence[1]) pre.innerHTML = highlightCode(fence[2], fence[1]); else pre.textContent = fence ? fence[2] : text; // escaped by it
  return pre;
}

// Words with `code` in them, where a whole Markdown is too much
const wordsEl = (tag, text) => el(tag, {}, String(text).split(/(`[^`\n]+`)/).filter(Boolean).map((x) => (/^`.+`$/.test(x) ? el('code', { text: x.slice(1, -1) }) : document.createTextNode(x))));

// The change of one file: its lines with their numbers and signs. ctx.open: a click on its name opens the file.
// bare: without a head, where the row over it has the name already.
export function diffEl(d, ctx, bare = false, created = false) {
  const path = fileOf(d, ctx);
  const shown = shortPath(path, ctx.cwd, ctx.home);
  const name = el('button', { type: 'button', class: 'c-link c-diff-name', text: shown, title: path, onClick: () => ctx.open(path) });
  const body = el('div', { class: 'c-diff-lines', tabindex: '0', role: 'group', 'aria-label': t('chat.diff_of', { path: shown }) });
  const inner = el('div', { class: 'c-diff-in' });
  body.append(inner);
  const rows = [];
  const unnumbered = !d.hunks.some((h) => h.old_start || h.new_start);
  d.hunks.forEach((h, i) => {
    if (i) rows.push(['gap']);
    let old = h.old_start || 0;
    let now = h.new_start || 0;
    const code = highlightLines(h.lines.map((l) => l.slice(1)).join('\n'), path); // escaped by it
    const hunkRows = [];
    h.lines.forEach((l, k) => {
      const sign = l[0];
      hunkRows.push([sign === '+' ? 'add' : sign === '-' ? 'del' : 'same', sign === '-' ? old : now, h.lines.length === code.length ? code[k] : null, Boolean(h.old_start || h.new_start), l.slice(1)]);
      if (sign !== '+') old++;
      if (sign !== '-') now++;
    });
    if (!created) {
      let idx = 0;
      while (idx < hunkRows.length) {
        if (hunkRows[idx][0] !== 'del') { idx++; continue; }
        const dStart = idx;
        while (idx < hunkRows.length && hunkRows[idx][0] === 'del') idx++;
        const aStart = idx;
        while (idx < hunkRows.length && hunkRows[idx][0] === 'add') idx++;
        const dLen = aStart - dStart;
        const aLen = idx - aStart;
        const pairs = dLen > 0 && dLen === aLen && dLen <= 12
          ? Array.from({ length: dLen }, (_, j) => [dStart + j, aStart + j])
          : dLen > 0 && aLen > 0 ? [[dStart + dLen - 1, aStart]] : [];
        for (const [di, ai] of pairs) {
          const dr = hunkRows[di];
          const ar = hunkRows[ai];
          const wd = wordDiff(dr[4], ar[4]);
          if (!wd) continue;
          dr[2] = markHtml(dr[2] ?? escHtml(dr[4]), wd.del[0], wd.del[1], 'c-wd-del');
          ar[2] = markHtml(ar[2] ?? escHtml(ar[4]), wd.add[0], wd.add[1], 'c-wd-add');
        }
      }
    }
    rows.push(...hunkRows);
  });
  const rowEl = ([kind, n, html, numbered, text]) => (kind === 'gap' ? el('div', { class: 'c-ln c-gap', text: '⋯' })
    : el('div', { class: `c-ln c-ln-${kind}` }, el('span', { class: 'c-no', 'aria-hidden': 'true', text: numbered ? n : '' }),
      el('span', { class: 'c-sign', text: kind === 'add' ? '+' : kind === 'del' ? '−' : ' ' }), codeEl(html, text)));
  const draw = (n) => inner.replaceChildren(...rows.slice(0, n).map(rowEl));
  const box = el('div', { class: `c-diff${created ? ' is-new' : ''}${unnumbered ? ' is-unnumbered' : ''}` }, bare ? null : el('div', { class: 'c-diff-head' }, name, countEl([d])), body);
  const first = created ? NEW_LINES : DIFF_LINES;
  if (rows.length > first + 4) {
    draw(first);
    const more = el('button', { type: 'button', class: 'c-more', text: t('chat.show_all_lines', { n: rows.length }) });
    more.addEventListener('click', () => {
      draw(MAX_DIFF_LINES);
      if (rows.length > MAX_DIFF_LINES) inner.append(el('div', { class: 'c-ln c-gap', text: t('chat.more_lines', { n: rows.length - MAX_DIFF_LINES }) }));
      more.remove();
    });
    box.append(more);
  } else draw(rows.length);
  return bare ? el('div', { class: 'c-change' }, openButton(path, ctx), box) : box;
}

function openButton(path, ctx) {
  const b = el('button', { type: 'button', class: 'c-icon-btn c-open', title: t('chat.open_file'), 'aria-label': t('chat.open_file'), onClick: () => ctx.open(path) });
  b.innerHTML = ICONS.open;
  return b;
}

// The words given to a tool that has no card of its own: a line for each
function inputEl(input) {
  const rows = Object.entries(input || {}).filter(([, v]) => v !== undefined && v !== null && v !== '');
  if (!rows.length) return null;
  return el('dl', { class: 'c-input' }, rows.map(([k, v]) => [el('dt', { text: k }), el('dd', { text: typeof v === 'string' ? v : JSON.stringify(v, null, 1) })]));
}

const picturesEl = (images, ctx) => el('div', { class: 'c-pics' }, images.map((i) => {
  const img = el('img', { src: i.src || ctx.picture(i.id), alt: t('chat.picture'), loading: 'lazy' });
  const a = el('a', { class: 'c-pic', href: img.getAttribute('src'), target: '_blank', rel: 'noopener' }, img);
  a.addEventListener('click', (e) => {
    if (e.ctrlKey || e.metaKey || e.shiftKey) return; // asked for a window of its own
    e.preventDefault();
    showPicture(img.src, ICONS.close);
  });
  return a;
}));

// ---- a step: one line, and what it did under it when it is open

// How far a long file is, while it is written
const linesOf = (it) => { const n = it.kind === 'edit' ? typedOf(it.input).text.split('\n').length : 0; return n > 3 ? t('chat.n_lines', { n }) : null; };

// Words with a light that goes over them and back: what is happening now. A step is redrawn at each piece of its output, faster than the light
// goes over it: new words go on from where the light of the ones they replace was. One light goes over the whole line, what it does and on what
const shining = (tag, cls, more, kids = []) => el(tag, { ...more, class: `${cls} c-shine`.trim(), style: { animationDelay: `${-Math.round(performance.now())}ms` } }, kids);
export const shineEl = (text, cls = '') => shining('span', cls, { text });
const isLive = (it) => (it.type === 'thought' ? Boolean(it.live) : it.status === 'writing' || it.status === 'running');

function stepMeta(it) {
  if (it.type === 'thought') return null;
  switch (it.status) {
    case 'writing': case 'running': {
      const words = [it.background ? t('chat.in_background') : null, it.status === 'writing' ? linesOf(it) : null, it.seconds ? seconds(it.seconds) : null].filter(Boolean);
      return words.length ? el('span', { class: 'c-meta' }, words) : null;
    }
    case 'pending': return el('span', { class: 'c-meta is-ask', text: t('chat.status_pending') });
    case 'failed': return el('span', { class: 'c-meta is-bad', text: it.exit_code ? t('chat.exit_code', { n: it.exit_code }) : t('chat.status_failed') });
    case 'denied': return el('span', { class: 'c-meta is-off', text: t('chat.status_denied') });
    case 'stopped': return el('span', { class: 'c-meta is-off', text: t('chat.status_stopped') });
    default:
      if ((it.diffs || []).length) return countEl(it.diffs);
      if (it.kind === 'execute' && it.status === 'done') return el('span', { class: 'c-meta is-ok', text: it.seconds ? `${t('chat.status_ok')} · ${seconds(it.seconds)}` : t('chat.status_ok') });
      return null;
  }
}

function stepBody(it, ctx) {
  if (it.type === 'thought') {
    const md = el('div', { class: 'sbv-md c-md c-thought' });
    drawText(md, it.text || '', { cwd: ctx.cwd, live: it.live });
    return [md];
  }
  const out = [];
  const input = inputOf(it);
  const diffs = it.diffs || [];
  const links = it.links || [];
  const images = it.images || [];
  if (it.about && it.about !== it.title && it.kind !== 'execute') out.push(el('p', { class: 'c-about', text: it.about }));
  const command = it.kind === 'execute' ? input.command || input.CommandLine || it.title || '' : '';
  if (it.kind === 'execute') {
    const hasOut = Boolean(it.output);
    const noOut = !hasOut && it.status === 'done' && !it.background;
    if (command || hasOut || noOut) out.push(termEl(command, hasOut ? it.output : '', { bad: it.status === 'failed', noOutput: noOut }));
  } else if (diffs.length) out.push(...diffs.map((d) => diffEl(d, ctx, diffs.length === 1, it.created)));
  else if (it.kind === 'agent') { if (input.prompt) out.push(el('p', { class: 'c-about', text: input.prompt })); }
  else if (!['read', 'search', 'fetch'].includes(it.kind)) {
    const box = inputEl(input) || (typeof it.input === 'string' && it.input ? el('p', { class: 'c-about', text: it.input }) : null);
    if (box) out.push(box);
  }
  if (links.length) out.push(el('ul', { class: 'c-links' }, links.map((l) => el('li', {}, el('a', { href: l.url, target: '_blank', rel: 'noopener noreferrer', text: l.title }), el('span', { text: hostOf(l.url) })))));
  if (it.kind !== 'execute' && it.output && !(diffs.length && it.status === 'done')) {
    if (it.kind === 'agent') {
      const md = el('div', { class: 'sbv-md c-md' });
      drawText(md, it.output, { cwd: ctx.cwd });
      out.push(md);
    } else {
      const readPath = it.title || input.file_path || input.Path || '';
      out.push((it.kind === 'read' && it.status === 'done' && readEl(it.output, readPath, ctx)) || outputEl(it.output, { cls: it.status === 'failed' ? 'is-bad' : '', label: t('chat.output') }));
    }
  }
  if (images.length) out.push(picturesEl(images, ctx));
  return out;
}

const hostOf = (u) => { try { return new URL(u).hostname.replace(/^www\./, ''); } catch (_) { return ''; } };
const hasBody = (it) => (it.type === 'thought' ? Boolean((it.text || '').trim())
  : it.status === 'writing' ? Boolean(typedOf(it.input).text) : Boolean(it.output || (it.links || []).length || (it.diffs || []).length || (it.images || []).length || it.kind === 'execute' || it.kind === 'agent' || (it.input && !['read', 'search', 'fetch'].includes(it.kind))));
// Open without being asked: what the person will want to see. Closed by hand, it stays closed.
const opensItself = (it) => it.type === 'tool' && it.kind === 'edit' && (it.diffs || []).length > 0 && ['running', 'done', 'failed'].includes(it.status);

function drawStep(e, it, ctx) {
  const kids = e.__kids; // a helper's own steps, kept through the redraws
  const open = e.dataset.by === 'hand' ? e.dataset.open === '1' : opensItself(it);
  const can = hasBody(it) || Boolean(kids);
  e.className = 'c-step';
  e.dataset.status = it.type === 'thought' ? (it.live ? 'running' : 'done') : it.status;
  e.dataset.kind = it.type === 'thought' ? 'thought' : it.kind || 'other';
  e.dataset.open = open && can ? '1' : '0';
  const target = it.type === 'thought' ? '' : targetOf(it, ctx);
  const peek = it.type === 'thought' && !it.live && !(open && can) ? (it.text || '').trim().split('\n')[0].replace(/[*_`#]/g, '') : '';
  // a command that comes with what it is for is told by that, with its programs after it
  const about = it.kind === 'execute' ? it.about || '' : '';
  const verb = it.type === 'thought' ? t(it.live ? 'chat.thinking' : 'chat.thought') : about || verbOf(it);
  let head = e.__head;
  if (!head) {
    head = e.__head = el('button', { type: 'button', class: 'c-step-head' });
    head.addEventListener('click', () => {
      if (head.getAttribute('aria-disabled') === 'true') return;
      e.dataset.by = 'hand';
      e.dataset.open = e.dataset.open === '1' ? '0' : '1';
      ctx.redraw(it.id);
    });
    e.__body = el('div', { class: 'c-step-body' });
    e.replaceChildren(head, e.__body);
  }
  // the line keeps its nodes when only its words changed: a finger may be on it
  const n = kids ? kids.children.length : 0;
  const right = [n ? el('span', { class: 'c-meta', text: t('chat.steps', { n }) }) : null, stepMeta(it), can ? icon('chevron', 'c-chev') : null].filter(Boolean);
  const words = [el('span', { class: 'c-verb', text: verb }), target ? el('code', { class: `c-target${about ? ' is-more' : ''}`, text: target.split('\n')[0] }) : null].filter(Boolean);
  if (target) head.title = target; else head.removeAttribute('title'); // (its parts take no pointer: chat.css)
  head.replaceChildren(...[icon(e.dataset.kind), ...(isLive(it) ? [shining('span', 'c-lit', {}, words)] : words), peek ? el('span', { class: 'c-peek', text: peek }) : null,
    right.length ? el('span', { class: 'c-step-right' }, right) : null].filter(Boolean));
  if (can) { head.removeAttribute('aria-disabled'); head.setAttribute('aria-expanded', open ? 'true' : 'false'); } else { head.setAttribute('aria-disabled', 'true'); head.removeAttribute('aria-expanded'); }
  if (!(open && can)) { e.__body.replaceChildren(); e.__sig = ''; e.__typing = null; return; }
  if (it.type === 'thought') {
    const md = e.__body.firstChild || e.__body.appendChild(el('div', { class: 'sbv-md c-md c-thought' }));
    drawText(md, it.text || '', { cwd: ctx.cwd, live: it.live });
    if (!it.live && ctx.settled) ctx.settled(md);
    return;
  }
  if (it.status === 'writing') {
    if (!e.__typing) { e.__typing = typingEl(); e.__body.replaceChildren(e.__typing.el); }
    e.__typing.draw(typedOf(it.input));
    return;
  }
  e.__typing = null;
  // the same body is not made twice: it may be scrolled, or have text selected
  const sig = JSON.stringify([it.status, it.output, it.links, it.created, it.diffs, it.input, it.about, (it.images || []).length, Boolean(kids)]);
  if (e.__sig === sig) return;
  e.__sig = sig;
  const body = stepBody(it, ctx);
  if (kids) body.splice(it.kind === 'agent' && it.output ? body.length - 1 : body.length, 0, kids);
  e.__body.replaceChildren(...body);
}

// Quiet steps as one line: what they were, counted
export function foldEl(toggle) {
  const b = el('button', { type: 'button', class: 'c-step-head c-fold' });
  b.addEventListener('click', toggle);
  return b;
}
const FOLDED = ['read', 'search', 'execute', 'fetch', 'used', 'edit']; // i18n-keys: n_read n_search n_execute n_fetch n_used n_edit
export function drawFold(b, items, open) {
  const by = {};
  const failed = items.filter((it) => it.status === 'failed').length;
  for (const it of items) if (it.type !== 'thought') { const k = FOLDED.includes(it.kind) ? it.kind : 'used'; by[k] = (by[k] || 0) + 1; }
  const words = FOLDED.filter((k) => by[k]).map((k) => t(`chat.n_${k}`, { n: by[k] })).join(' · ') || t('chat.thought');
  b.setAttribute('aria-expanded', open ? 'true' : 'false');
  b.replaceChildren(icon('steps'), el('span', { class: 'c-verb', text: words }),
    el('span', { class: 'c-step-right' }, failed ? el('span', { class: 'c-meta is-bad', text: t('chat.n_failed', { n: failed }) }) : null, icon('chevron', 'c-chev')));
}

// ---- the other items

// Safe inline @path/to/file mentions inside a user bubble: keeps exact textContent and whitespace
const MENTION_SCAN = /(^|[\s(\[{])(@[^\s@]+)/g;
const MENTION_PATH = /^(?:~?\/|\.{1,2}\/)?[\w.+-][\w./+-]*$/;
function bubbleNodes(text, ctx) {
  if (!text.includes('@')) return [document.createTextNode(text)];
  const nodes = [];
  let last = 0;
  for (const m of text.matchAll(MENTION_SCAN)) {
    const start = m.index + m[1].length;
    const raw = m[2];
    const body = raw.slice(1);
    const trimmed = body.replace(/[.,;:!?)\]}]+$/, '');
    const trail = body.slice(trimmed.length);
    const lm = /^(.+?)(?::(\d+)(?::\d+)?)?$/.exec(trimmed);
    const path = lm ? lm[1] : '';
    const line = lm && lm[2] ? Number(lm[2]) : 0;
    const isFile = Boolean(path) && path !== '.' && path !== '..' && MENTION_PATH.test(path) && (path.includes('/') || /\.[A-Za-z0-9]{1,10}$/.test(path));
    if (!isFile) continue;
    if (start > last) nodes.push(document.createTextNode(text.slice(last, start)));
    nodes.push(el('button', {
      type: 'button', class: 'c-mention', text: `@${trimmed}`, title: path,
      onClick: () => ctx.open(path, ...(line ? [{ line }] : [])),
    }));
    if (trail) nodes.push(document.createTextNode(trail));
    last = start + raw.length;
  }
  if (last < text.length) nodes.push(document.createTextNode(text.slice(last)));
  return nodes;
}

const longText = (e, box, max = 330) => { // a long message of the person, or a plan that was answered, shows its beginning
  if (box.scrollHeight <= max || e.dataset.whole) return;
  box.classList.add('is-cut');
  box.after(el('button', { type: 'button', class: 'c-more', text: t('chat.show_all'), onClick: (ev) => { e.dataset.whole = '1'; box.classList.remove('is-cut'); ev.target.remove(); } }));
};

// How far a message given in the middle of a turn got (contracts/box-v1: item, `delivery`). One that began its turn says nothing.
function deliveryEl(it, ctx) {
  const how = { sent: 'given', later: 'later', lost: 'lost' }[it.delivery] || (it.steered ? 'steered' : '');
  if (!how) return null;
  // i18n-keys: given later lost steered
  const e = el('div', { class: 'c-tag c-how' }, icon(how === 'later' ? 'given' : how, 'c-how-ico'), el('span', { text: t(`chat.${how}`) }));
  if (it.delivery === 'lost' && it.text && ctx.again) e.append(el('button', { type: 'button', class: 'c-link', text: t('chat.send_again'), onClick: () => ctx.again(it) }));
  return e;
}

const DRAW = {
  user(e, it, ctx) {
    e.className = 'c-user';
    const images = it.images || [];
    const box = it.text ? el('div', { class: 'c-bubble' }, bubbleNodes(it.text, ctx)) : null;
    e.replaceChildren(...[images.length ? picturesEl(images, ctx) : null, box].filter(Boolean));
    e.dataset.delivery = it.delivery || 'read';
    const how = deliveryEl(it, ctx);
    if (how) e.append(how);
    if (box && it.at) { e.append(el('div', { class: 'c-foot' }, copyButton(it.text), timeEl(it.at))); requestAnimationFrame(() => longText(e, box)); }
  },
  text(e, it, ctx) {
    e.className = 'c-answer';
    if (it.looking) { // the answer to a command, on its way
      e.replaceChildren(el('div', { class: 'c-looking', role: 'status' }, shineEl(t('chat.looking'))));
      return;
    }
    if (!e.__md) {
      e.__md = el('div', { class: 'sbv-md c-md' });
      e.replaceChildren(e.__md, el('div', { class: 'c-foot' }, copyButton(() => e.__text), timeEl(it.at)));
    }
    // stopped in the middle of a list: a number with nothing after it
    const text = it.live ? it.text || '' : (it.text || '').replace(/\n\s*(?:[-*+]|\d+[.)])\s*$/, '');
    e.__text = text;
    e.dataset.live = it.live ? '1' : '0';
    drawText(e.__md, text, { cwd: ctx.cwd, live: it.live });
    const images = it.images || [];
    if (images.length && e.__picN !== images.length) {
      const pics = picturesEl(images, ctx);
      if (e.__pics) e.__pics.replaceWith(pics); else e.__md.after(pics);
      e.__pics = pics;
      e.__picN = images.length;
    }
    if (!it.live && ctx.settled) ctx.settled(e.__md);
  },
  thought: drawStep,
  tool(e, it, ctx) {
    if (it.kind === 'question') drawQuestion(e, it);
    else if (it.kind === 'plan') drawPlan(e, it, ctx);
    else drawStep(e, it, ctx);
  },
  // the agent's own list of what it is doing
  plan(e, it) {
    e.className = 'c-card c-todo';
    const { steps } = it;
    const done = steps.filter((s) => s.status === 'done').length;
    e.replaceChildren(el('div', { class: 'c-card-head' }, icon('plan'), el('span', { text: t('chat.todo') }), el('span', { class: 'c-meta', text: `${done}/${steps.length}` })),
      el('ul', { class: 'c-todo-list' }, steps.map((s) => el('li', { 'data-status': s.status }, el('span', { class: 'c-tick', 'aria-hidden': 'true', text: s.status === 'done' ? '✓' : '' }),
        el('span', { text: s.text }), el('span', { class: 'sr-only', text: worded(`chat.todo_${s.status}`, {}, s.status) })))));
  },
  notice(e, it, ctx) {
    const bad = it.level === 'error';
    e.className = `c-notice${bad ? ' is-bad' : ''}`;
    const args = it.args || {};
    const key = it.code === 'task' ? `chat.notice_task_${args.status}` : `chat.notice_${it.code}`;
    const text = worded(key, args, it.text);
    // an agent's own words stay whole under ours
    const why = bad && args.why && has(key) && !t(key, { why: '' }).includes(args.why) && !text.includes(args.why) ? el('div', { class: 'c-why', text: args.why }) : null;
    if (!bad && !has(key) && (text.length > 160 || text.includes('\n'))) { // the answer of a command, as long as it likes
      const md = el('div', { class: 'sbv-md c-md' });
      drawText(md, text, { cwd: ctx.cwd });
      e.className = 'c-card c-said';
      e.replaceChildren(md);
      return;
    }
    e.replaceChildren(el('span', { text }), ...(why ? [why] : []));
  },
};
const timeEl = (at) => {
  const d = new Date(at || Date.now());
  if (Number.isNaN(d.getTime())) return null;
  return el('time', { datetime: d.toISOString(), title: d.toLocaleString(locale()), text: d.toLocaleTimeString(locale(), { hour: '2-digit', minute: '2-digit' }) });
};

function drawQuestion(e, it) {
  e.hidden = it.status === 'pending'; // the request itself is on the page, with its options
  e.className = 'c-card c-qa';
  const none = it.status === 'denied' || it.status === 'stopped' ? t('chat.not_answered') : '';
  e.replaceChildren(el('div', { class: 'c-card-head' }, icon('question'), el('span', { text: verbOf(it) }), none ? el('span', { class: 'c-meta', text: none }) : null),
    ...(it.answers || []).map(({ question: q, answer: a }) => el('div', { class: 'c-qa-row' }, el('div', { class: 'c-q', text: q }), a ? el('div', { class: 'c-a', text: a }) : null)));
}

function drawPlan(e, it, ctx) {
  const inp = inputOf(it);
  const raw = typeof it.input === 'string' && !it.input.trimStart().startsWith('{') ? it.input : '';
  const text = String(inp.plan ?? raw);
  e.className = 'c-card c-plan';
  e.hidden = it.status === 'pending'; // as a question
  const st = it.status === 'done' ? 'plan_approved' : it.status === 'denied' ? 'plan_refused' : '';
  // i18n-keys: plan_approved plan_refused
  const md = el('div', { class: 'sbv-md c-md' });
  drawText(md, text, { cwd: ctx.cwd });
  e.replaceChildren(el('div', { class: 'c-card-head' }, icon('plan'), el('span', { text: t('chat.plan') }), st ? el('span', { class: 'c-meta', text: t(`chat.${st}`) }) : null), ...(text ? [md] : []));
  if (st) requestAnimationFrame(() => longText(e, md, 300));
}

// ctx: { cwd, home, open(path), picture(id) -> url, redraw(id), settled(element of an answer that is whole) }
export function drawItem(e, it, ctx) {
  e.dataset.id = it.id;
  (DRAW[it.type] || DRAW.notice)(e, it, ctx);
}

// The steps of a helper, under its card
export function setKids(e, nodes) {
  if (!nodes.length) { e.__kids = null; return; }
  if (!e.__kids) { e.__kids = el('div', { class: 'c-kids' }); e.__sig = ''; }
  const box = e.__kids;
  nodes.forEach((x, i) => { if (box.children[i] !== x) box.insertBefore(x, box.children[i] || null); });
  while (box.children.length > nodes.length) box.lastChild.remove();
}
export { childrenOf };

// ---- what waits for the person

function optionWords(o, options) {
  if (o.code && options.filter((x) => x.code === o.code).length > 1) return o.label;
  if (o.code === 'always' && !o.what) {
    return o.label && !/^always\s+allow$/i.test(o.label.trim()) ? o.label : worded('chat.opt_always', { what: '' }, o.label).trim();
  }
  return worded(`chat.opt_${o.code}`, { what: (o.what || '').split(', ').map((name) => nameOf({ name })).join(', ') }, o.label);
}
const isNo = (o) => o.role === 'deny' || o.role === 'keep_planning';

// askEl(ask, ctx, answer): a card with its buttons. answer(body) -> a promise of whether the box took it; the buttons wait for it.
export function askEl(ask, ctx, answer) {
  const e = el('section', { class: `c-ask is-${ask.kind}`, 'data-id': ask.id, tabindex: '-1' });
  const opts = el('div', { class: 'c-ask-opts' });
  const give = async (body) => {
    const all = [...e.querySelectorAll('button, input')];
    const were = all.map((b) => b.disabled);
    for (const b of all) b.disabled = true;
    e.dataset.sent = '1';
    if (await answer({ ask_id: ask.id, option: null, answers: null, note: null, ...body })) return;
    delete e.dataset.sent;
    all.forEach((b, i) => { b.disabled = were[i]; });
  };
  const head = (kind, title) => el('div', { class: 'c-ask-head' }, icon(kind), el('h3', { id: `ask-${ask.id}`, text: title }));
  e.setAttribute('aria-labelledby', `ask-${ask.id}`);
  if (ask.kind === 'question') questionBody(e, ask, opts, head, give);
  else {
    const command = ask.command || '';
    const diffs = ask.diffs || [];
    const kind = ask.kind === 'plan' ? 'plan' : command ? 'execute' : diffs.length ? 'edit' : /^mcp__/.test(ask.name || '') ? 'mcp' : 'other';
    e.append(head(kind, t(ask.kind === 'plan' ? 'chat.ask_plan' : command ? 'chat.ask_run' : diffs.length ? 'chat.ask_edit' : 'chat.ask_use', { name: nameOf(ask) })));
    if (ask.text && ask.kind !== 'plan') e.append(el('p', { class: 'c-about', text: ask.text }));
    const body = el('div', { class: 'c-ask-body' });
    if (ask.kind === 'plan') {
      const md = el('div', { class: 'sbv-md c-md' });
      drawText(md, ask.text || '', { cwd: ctx.cwd });
      body.append(md);
    } else if (command) body.append(termEl(command, ''));
    else if (diffs.length) body.append(...diffs.map((d) => diffEl(d, ctx)));
    else { // its name is in the question already
      const said = inputEl(inputOf(ask))
        || (typeof ask.input === 'string' && ask.input ? el('p', { class: 'c-about', text: ask.input }) : null)
        || (ask.title && ask.title !== ask.name ? el('p', { class: 'c-about', text: ask.title }) : null);
      if (said) body.append(said);
    }
    if (body.childNodes.length) e.append(body);
    let words = null;
    if (ctx.denyWords) {
      words = el('input', { type: 'text', class: 'c-ask-words', placeholder: t(ask.kind === 'plan' ? 'chat.what_to_change' : 'chat.what_instead'), 'aria-label': t(ask.kind === 'plan' ? 'chat.what_to_change' : 'chat.what_instead'), maxlength: '4000' });
      words.addEventListener('keydown', (k) => {
        if (k.key !== 'Enter' || k.isComposing || !words.value.trim()) return;
        k.preventDefault();
        const no = ask.options.find(isNo);
        if (no) give({ option: no.id, note: words.value.trim() });
      });
    }
    ask.options.forEach((o, i) => opts.append(el('button', {
      type: 'button', class: `c-btn${isNo(o) ? '' : i === 0 ? ' is-yes' : ''}`, 'data-role': o.code || o.role, text: optionWords(o, ask.options),
      onClick: () => give({ option: o.id, ...(isNo(o) && words && words.value.trim() ? { note: words.value.trim() } : {}) }),
    })));
    e.append(el('div', { class: 'c-ask-foot' }, opts, words ? el('div', { class: 'c-deny-row' }, words, el('span', { class: 'c-deny-hint', 'aria-hidden': 'true', text: 'Enter ↵' })) : null));
    return e;
  }
  e.append(el('div', { class: 'c-ask-foot' }, opts));
  return e;
}

function questionBody(e, ask, opts, head, give) {
  const picked = {};
  const free = {};
  const ok = el('button', { type: 'button', class: 'c-btn is-yes', text: t('chat.answer'), disabled: '' });
  const ready = () => { ok.disabled = !ask.questions.every((q) => (picked[q.id] || []).length || (free[q.id] && free[q.id].value.trim())); };
  e.append(head('question', ask.questions.length > 1 ? t('chat.ask_questions', { n: ask.questions.length }) : ask.questions[0].text));
  const body = el('div', { class: 'c-ask-body' });
  ask.questions.forEach((q, qi) => {
    picked[q.id] = [];
    const title = `ask-${ask.id}-${qi}`;
    if (ask.questions.length > 1) body.append(el('h4', { id: title, text: q.text }));
    const list = el('div', { class: 'c-choices', role: q.many ? 'group' : 'radiogroup', 'aria-labelledby': ask.questions.length > 1 ? title : `ask-${ask.id}` });
    const sync = () => {
      [...list.children].forEach((b, i) => b.setAttribute('aria-checked', picked[q.id].includes(q.options[i].label) ? 'true' : 'false'));
      ready();
    };
    for (const o of q.options) {
      const b = el('button', { type: 'button', class: 'c-choice', role: q.many ? 'checkbox' : 'radio', 'aria-checked': 'false' }, el('span', { class: 'c-mark', 'aria-hidden': 'true' }),
        el('span', { class: 'c-choice-text' }, el('span', { text: o.label }), o.about ? wordsEl('small', o.about) : null, o.preview ? previewEl(o.preview) : null));
      b.addEventListener('click', () => {
        const on = picked[q.id].includes(o.label);
        if (q.many) picked[q.id] = on ? picked[q.id].filter((x) => x !== o.label) : [...picked[q.id], o.label];
        else {
          picked[q.id] = [o.label];
          if (free[q.id]) free[q.id].value = ''; // one answer: the choice, or your own words
        }
        sync();
      });
      list.append(b);
    }
    if (!q.many) list.addEventListener('keydown', (k) => {
      const d = { ArrowDown: 1, ArrowRight: 1, ArrowUp: -1, ArrowLeft: -1 }[k.key];
      const at = [...list.children].indexOf(document.activeElement);
      if (!d || at < 0) return;
      k.preventDefault();
      const next = list.children[(at + d + list.children.length) % list.children.length];
      next.focus();
      next.click();
    });
    body.append(list);
    if (q.many && q.options.length) body.append(el('p', { class: 'c-about', text: t('chat.more_than_one') }));
    if (q.free) {
      const words = t(q.options.length ? 'chat.own_words' : 'chat.your_answer');
      const f = el('input', { type: 'text', class: 'c-ask-words', placeholder: words, 'aria-label': words, maxlength: '4000' });
      f.addEventListener('input', () => { if (!q.many && f.value.trim()) picked[q.id] = []; sync(); });
      f.addEventListener('keydown', (k) => { if (k.key === 'Enter' && !k.isComposing) { k.preventDefault(); if (!ok.disabled) ok.click(); } });
      free[q.id] = f;
      body.append(f);
    }
  });
  e.append(body);
  ok.addEventListener('click', () => give({
    answers: Object.fromEntries(ask.questions.map((q) => {
      const own = free[q.id] ? free[q.id].value.trim() : '';
      if (q.many) return [q.id, [...picked[q.id], ...(own ? [own] : [])]];
      return [q.id, own ? [own] : picked[q.id]];
    })),
  }));
  opts.append(ok, el('button', { type: 'button', class: 'c-btn', text: t('chat.skip'), onClick: () => give({ option: 'cancel' }) }));
}
