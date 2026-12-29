/* Lightweight, XSS-safe GitHub Flavored Markdown renderer, with GitHub's allowlist of raw HTML. */

import {
  escHtml,
  isExternalUrl,
  resolveRelativePath,
} from './utils.js';
import { highlightCode } from './highlight.js';
import { rawUrl } from '../app/box-files.js';
import { t } from '../app/i18n.js';

// Raw HTML, as GitHub allows it in Markdown: these tags and attributes only, with every URL checked.
// Anything else (script, style, iframe, on* handlers, style=, javascript: URLs) is shown escaped or dropped;
// id and name are dropped too, so a document cannot clobber the Web Studio's own elements.
const HTML_TAGS = new Set([
  'a', 'abbr', 'b', 'bdi', 'bdo', 'blockquote', 'br', 'caption', 'center', 'cite', 'code', 'col', 'colgroup',
  'dd', 'del', 'details', 'dfn', 'div', 'dl', 'dt', 'em', 'figcaption', 'figure', 'h1', 'h2', 'h3', 'h4', 'h5',
  'h6', 'hr', 'i', 'img', 'ins', 'kbd', 'li', 'mark', 'ol', 'p', 'picture', 'pre', 'q', 'rp', 'rt', 'ruby', 's',
  'samp', 'small', 'source', 'span', 'strike', 'strong', 'sub', 'summary', 'sup', 'table', 'tbody', 'td', 'tfoot',
  'th', 'thead', 'time', 'tr', 'tt', 'u', 'ul', 'var', 'wbr',
]);
const HTML_VOID = new Set(['br', 'col', 'hr', 'img', 'source', 'wbr']);
const HTML_ATTRS = new Set([
  'abbr', 'align', 'alt', 'cite', 'colspan', 'datetime', 'dir', 'headers', 'height', 'hspace', 'lang',
  'media', 'open', 'reversed', 'rowspan', 'scope', 'sizes', 'span', 'start', 'summary', 'title', 'type',
  'valign', 'vspace', 'width',
]);
// Tags that open an HTML block when a line starts with them (CommonMark's block-level list, trimmed to the allowlist).
const HTML_BLOCK_TAGS = new Set([
  'blockquote', 'caption', 'center', 'col', 'colgroup', 'dd', 'details', 'div', 'dl', 'dt', 'figcaption', 'figure',
  'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'hr', 'li', 'ol', 'p', 'picture', 'pre', 'summary', 'table', 'tbody', 'td',
  'tfoot', 'th', 'thead', 'tr', 'ul',
]);
const HTML_TAG_RE = /<(\/?)([a-zA-Z][a-zA-Z0-9-]*)((?:\s+[^\s"'>\/=]+(?:\s*=\s*(?:"[^"]*"|'[^']*'|[^\s"'=<>`]+))?)*)\s*(\/?)>/g;
const HTML_ATTR_RE = /([^\s"'>\/=]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+)))?/g;
const ENTITY_RE = /&(?:#\d{1,7}|#x[0-9a-fA-F]{1,6}|[a-zA-Z][a-zA-Z0-9]{1,31});/g;

function decodeAttr(v) {
  return String(v)
    .replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&lt;/g, '<').replace(/&gt;/g, '>')
    .replace(/&amp;/g, '&');
}

// A URL is kept when it is http(s), mailto/tel, an anchor, a data image (src only) or a scheme-less path.
function safeUrl(raw, forSrc) {
  const v = String(raw || '').replace(/[\u0000-\u0020]+/g, '');
  if (!v) return null;
  if (isExternalUrl(v)) return { kind: 'external', url: v };
  if (forSrc && /^data:image\//i.test(v)) return { kind: 'external', url: v };
  if (/^[a-z][a-z0-9+.-]*:/i.test(v) && !/^file:\/\//i.test(v)) return null;
  if (v.startsWith('#')) return { kind: 'anchor', url: v };
  return { kind: 'local', url: v };
}

function sanitizeTag(close, name, rawAttrs, baseDir) {
  const tag = name.toLowerCase();
  if (!HTML_TAGS.has(tag)) return null;
  if (close) return HTML_VOID.has(tag) ? '' : '</' + tag + '>';
  let attrs = '';
  HTML_ATTR_RE.lastIndex = 0;
  let m;
  while ((m = HTML_ATTR_RE.exec(rawAttrs || ''))) {
    const key = m[1].toLowerCase();
    const val = decodeAttr(m[2] ?? m[3] ?? m[4] ?? '');
    if (key === 'href' && tag === 'a') {
      const u = safeUrl(val, false);
      if (!u) continue;
      if (u.kind === 'external') attrs += ' href="' + escHtml(u.url) + '" target="_blank" rel="noopener noreferrer"';
      else if (u.kind === 'anchor') attrs += ' href="' + escHtml(u.url) + '"';
      else attrs += ' href="#" class="sbv-md-local-link" data-local-path="' + escHtml(resolveRelativePath(baseDir, u.url)) + '"';
    } else if (key === 'src' && (tag === 'img' || tag === 'source')) {
      const u = safeUrl(val, true);
      if (!u || u.kind === 'anchor') continue;
      attrs += ' src="' + escHtml(u.kind === 'external' ? u.url : rawUrl(resolveRelativePath(baseDir, u.url))) + '"';
    } else if (key === 'srcset' && (tag === 'img' || tag === 'source')) {
      const parts = val.split(',').map((c) => c.trim()).filter(Boolean).map((c) => {
        const [url, ...desc] = c.split(/\s+/);
        const u = safeUrl(url, true);
        if (!u || u.kind === 'anchor') return null;
        return [u.kind === 'external' ? u.url : rawUrl(resolveRelativePath(baseDir, u.url))].concat(desc).join(' ');
      });
      if (parts.length && parts.every(Boolean)) attrs += ' srcset="' + escHtml(parts.join(', ')) + '"';
    } else if (HTML_ATTRS.has(key)) {
      attrs += ' ' + key + '="' + escHtml(val) + '"';
    }
  }
  if (tag === 'img') attrs += ' loading="lazy"';
  return '<' + tag + attrs + '>';
}

// Escapes text for HTML while keeping character references such as &nbsp; or &copy; as written.
function escText(text) {
  const parts = String(text || '').split(ENTITY_RE);
  const ents = String(text || '').match(ENTITY_RE) || [];
  return parts.map((p, i) => escHtml(p) + (ents[i] || '')).join('');
}

function stripComments(text) {
  return String(text || '').replace(/<!--[\s\S]*?-->/g, '');
}

// An HTML block: allowed tags are kept, every other character is text (no Markdown inside, as on GitHub).
export function renderHtmlBlock(text, baseDir) {
  const s = stripComments(text);
  let out = '';
  let last = 0;
  HTML_TAG_RE.lastIndex = 0;
  let m;
  while ((m = HTML_TAG_RE.exec(s))) {
    const safe = sanitizeTag(m[1], m[2], m[3], baseDir);
    if (safe === null) continue;
    out += escText(s.slice(last, m.index)) + safe;
    last = m.index + m[0].length;
  }
  return out + escText(s.slice(last));
}

let stashSeq = 0;

export function renderInlineMd(text, baseDir) {
  // Placeholders carry ids unique across nested calls, so a label rendered on its own keeps its parent's.
  const tokens = new Map();
  const stash = (html) => {
    const id = ++stashSeq;
    tokens.set(String(id), html);
    return '\u0000T' + id + '\u0000';
  };

  let s = stripComments(text);

  // Inline code spans first so contents are never parsed as markdown
  s = s.replace(/`([^`\n]+)`/g, (_, code) => stash('<code>' + escHtml(code) + '</code>'));

  // Allowed raw HTML tags; any other tag stays text and is escaped below
  s = s.replace(HTML_TAG_RE, (all, close, name, attrs) => {
    const safe = sanitizeTag(close, name, attrs, baseDir);
    return safe === null ? all : stash(safe);
  });

  // Character references (&nbsp;, &copy;) are kept as written
  s = s.replace(ENTITY_RE, (ent) => stash(ent));

  // Images: ![alt](src "title")
  s = s.replace(/!\[([^\]]*)\]\(([^)\s]+)(?:\s+"([^"]*)")?\)/g, (_, alt, src, title) => {
    const rawSrc = src.trim();
    let imgUrl = '';
    let resolvedPath = '';
    if (isExternalUrl(rawSrc) || rawSrc.startsWith('data:image/')) {
      imgUrl = rawSrc;
    } else {
      resolvedPath = resolveRelativePath(baseDir, rawSrc);
      imgUrl = rawUrl(resolvedPath);
    }
    const attrs = resolvedPath ? ' data-preview-path="' + escHtml(resolvedPath) + '"' : '';
    const titleAttr = title ? ' title="' + escHtml(title) + '"' : '';
    return stash(
      '<span class="sbv-md-img-wrap">' +
      '<img class="sbv-md-img" src="' + escHtml(imgUrl) + '" alt="' + escHtml(alt) + '"' + titleAttr + attrs + ' loading="lazy">' +
      (alt ? '<span class="sbv-md-img-cap">' + escHtml(alt) + '</span>' : '') +
      '</span>'
    );
  });

  // Links: [label](href)
  s = s.replace(/\[([^\]]+)\]\(([^)\s]+)(?:\s+"([^"]*)")?\)/g, (_, label, href, title) => {
    const rawHref = href.trim();
    const titleAttr = title ? ' title="' + escHtml(title) + '"' : '';
    if (isExternalUrl(rawHref)) {
      return stash('<a href="' + escHtml(rawHref) + '" target="_blank" rel="noopener noreferrer"' + titleAttr + '>' + renderInlineMd(label, baseDir) + '</a>');
    }
    if (rawHref.startsWith('#')) {
      return stash('<a href="' + escHtml(rawHref) + '"' + titleAttr + '>' + renderInlineMd(label, baseDir) + '</a>');
    }
    const resolved = resolveRelativePath(baseDir, rawHref);
    return stash('<a href="#" class="sbv-md-local-link" data-local-path="' + escHtml(resolved) + '"' + titleAttr + '>' + renderInlineMd(label, baseDir) + '</a>');
  });

  // Escape remaining HTML
  s = escHtml(s);

  // Bold, italic, strikethrough
  s = s.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');
  s = s.replace(/(?<!\w)__([^_]+)__(?!\w)/g, /* not inside a word: mcp__a__b */ '<strong>$1</strong>');
  s = s.replace(/~~([^~]+)~~/g, '<del>$1</del>');
  s = s.replace(/(^|[\s(])\*([^*\n]+)\*(?=[\s).,;:!?]|$)/g, '$1<em>$2</em>');

  // Bare https:// autolinks
  // (in bold too; the full stop of the sentence is not part of the address)
  s = s.replace(/(^|[\s(>])(https?:\/\/[^\s<)\u0000]*[^\s<)\u0000.,:!?])/g, '$1<a href="$2" target="_blank" rel="noopener noreferrer">$2</a>');

  let prev;
  do {
    prev = s;
    s = s.replace(/\u0000T(\d+)\u0000/g, (all, id) => (tokens.has(id) ? tokens.get(id) : all));
  } while (s !== prev);
  return s;
}

function isHtmlBlockStart(line) {
  if (/^ {0,3}<!--/.test(line)) return true;
  const m = line.match(/^ {0,3}<\/?([a-zA-Z][a-zA-Z0-9-]*)(?=[\s/>]|$)/);
  return !!m && HTML_BLOCK_TAGS.has(m[1].toLowerCase());
}

// A line that opens an item of a list: { ul, indent, body (the column its words start at), number, text }, or null
function listMark(line) {
  const m = /^(\s*)(?:([-*+•])|(\d{1,9})[.)])(\s+)(.*)$/.exec(line);
  if (!m) return null;
  const indent = m[1].length;
  const mark = line.length - indent - m[4].length - m[5].length;
  return { ul: Boolean(m[2]), indent, body: indent + mark + (m[4].length > 4 ? 1 : m[4].length), number: Number(m[3] || 0), text: m[5] };
}
const indentOf = (line) => /^\s*/.exec(line)[0].length;

// The list that starts at line `at`. What is indented under an item belongs to it: more of its words, another list, a code block, a
// second paragraph. Blank lines between items do not end the list. Returns { html, next: the line after it }.
function readList(lines, at, baseDir) {
  const first = listMark(lines[at]);
  const items = [];
  let i = at;
  while (i < lines.length) {
    const m = listMark(lines[i]);
    if (!m || m.ul !== first.ul || m.indent > first.indent + 1 || m.indent < first.indent) break;
    i++;
    const under = [];
    while (i < lines.length) {
      let k = i;
      while (k < lines.length && /^\s*$/.test(lines[k])) k++;
      if (k >= lines.length || indentOf(lines[k]) < first.indent + 2) break;
      while (i <= k) { under.push(lines[i].slice(Math.min(indentOf(lines[i]), m.body))); i++; }
    }
    // its own words end at a blank line or at the start of another block
    let words = m.text;
    let n = 0;
    if (!/^(?:`{3,}|~{3,})/.test(words)) {
      while (n < under.length && !/^\s*(?:$|`{3,}|~{3,}|#{1,6}\s|>|\|)/.test(under[n]) && !listMark(under[n])) words += ' ' + under[n++].trim();
    } else {
      under.unshift(words);
      words = '';
    }
    const rest = under.slice(n).join('\n');
    const inner = rest.trim() ? renderMarkdown(rest, baseDir) : '';
    const task = words.match(/^\[([ xX])\]\s+(.*)$/);
    if (task) {
      const checked = task[1].toLowerCase() === 'x';
      items.push('<li class="sbv-task"><input type="checkbox" disabled' + (checked ? ' checked' : '') + '> <span>' + renderInlineMd(task[2], baseDir) + '</span>' + inner + '</li>');
    } else {
      items.push('<li>' + renderInlineMd(words, baseDir) + inner + '</li>');
    }
    let k = i;
    while (k < lines.length && /^\s*$/.test(lines[k])) k++;
    const more = k < lines.length ? listMark(lines[k]) : null;
    if (more && more.ul === first.ul && more.indent >= first.indent && more.indent <= first.indent + 1) i = k;
  }
  const tag = first.ul ? 'ul' : 'ol';
  const start = !first.ul && first.number !== 1 ? ' start="' + first.number + '"' : '';
  return { html: '<' + tag + start + '>' + items.join('') + '</' + tag + '>', next: i };
}

export function renderMarkdown(mdText, baseDir) {
  const lines = String(mdText || '').replace(/\r\n/g, '\n').split('\n');
  const out = [];
  let i = 0;

  const isTableSep = (line) => /^\s*\|?\s*:?-+:?\s*(?:\|\s*:?-+:?\s*)+\|?\s*$/.test(line);
  const splitRow = (line) => {
    let t = line.trim();
    if (t.startsWith('|')) t = t.slice(1);
    if (t.endsWith('|')) t = t.slice(0, -1);
    return t.split(/(?<!\\)\|/).map((c) => c.replace(/\\\|/g, '|').trim()); // `\|` is a bar of the text
  };

  while (i < lines.length) {
    const line = lines[i];

    // Blank line
    if (/^\s*$/.test(line)) {
      i++;
      continue;
    }

    // Fenced code block (``` or ````)
    const fence = line.match(/^(`{3,}|~{3,})\s*([^\s`~]*)/);
    if (fence) {
      const delim = fence[1];
      const lang = fence[2] || '';
      const buf = [];
      i++;
      while (i < lines.length && !lines[i].startsWith(delim)) {
        buf.push(lines[i]);
        i++;
      }
      if (i < lines.length) i++;
      const codeStr = buf.join('\n');
      if (lang.toLowerCase() === 'mermaid') {
        // Drawn in the browser by viewer/mermaid.js; until then (or if it cannot be drawn) the source shows as code.
        out.push(
          '<div class="sbv-md-codeblock sbv-md-mermaid" data-mermaid-state="pending">' +
          '<div class="sbv-md-codehead">' +
          '<span>mermaid</span>' +
          '<button type="button" class="sbv-mini-btn sbv-copy-code">' + escHtml(t('viewer.copy')) + '</button>' +
          '</div>' +
          '<pre class="sbv-md-mermaid-src"><code>' + escHtml(codeStr) + '</code></pre>' +
          '</div>'
        );
        continue;
      }
      const highlighted = highlightCode(codeStr, lang);
      const langAttr = lang ? ' data-lang="' + escHtml(lang) + '"' : '';
      out.push(
        '<div class="sbv-md-codeblock">' +
        '<div class="sbv-md-codehead">' +
        '<span' + (lang ? '' : ' class="is-plain"') + '>' + escHtml(lang || 'code') + '</span>' +
        '<button type="button" class="sbv-mini-btn sbv-copy-code">' + escHtml(t('viewer.copy')) + '</button>' +
        '</div>' +
        '<pre><code' + langAttr + '>' + highlighted + '</code></pre>' +
        '</div>'
      );
      continue;
    }

    // Headings (one with no words yet, as while an answer is being written, is an empty heading)
    const h = line.match(/^(#{1,6})\s+(.*?)\s*#*$/);
    if (h) {
      const lvl = h[1].length;
      const slug = h[2].toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
      out.push('<h' + lvl + ' id="' + escHtml(slug) + '">' + renderInlineMd(h[2], baseDir) + '</h' + lvl + '>');
      i++;
      continue;
    }

    // Horizontal rule
    if (/^\s*(?:---+|\*\*\*+|___+)\s*$/.test(line)) {
      out.push('<hr>');
      i++;
      continue;
    }

    // Blockquote / GitHub Alert
    if (/^\s*>\s?/.test(line)) {
      const qLines = [];
      while (i < lines.length && /^\s*>\s?/.test(lines[i])) {
        qLines.push(lines[i].replace(/^\s*>\s?/, ''));
        i++;
      }
      const alertMatch = qLines[0] && qLines[0].match(/^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]\s*(.*)$/i);
      if (alertMatch) {
        const kind = alertMatch[1].toLowerCase();
        const rest = [alertMatch[2]].concat(qLines.slice(1)).filter(Boolean).join('\n');
        out.push(
          '<div class="sbv-md-alert sbv-md-alert-' + kind + '">' +
          '<div class="sbv-md-alert-title">' + escHtml(alertMatch[1].toUpperCase()) + '</div>' +
          '<div class="sbv-md-alert-body">' + renderMarkdown(rest, baseDir) + '</div>' +
          '</div>'
        );
      } else {
        out.push('<blockquote>' + renderMarkdown(qLines.join('\n'), baseDir) + '</blockquote>');
      }
      continue;
    }

    // GFM Table
    if (line.includes('|') && i + 1 < lines.length && isTableSep(lines[i + 1])) {
      const headers = splitRow(line);
      const sides = splitRow(lines[i + 1]).map((c) => (/^:-*:$/.test(c.trim()) ? ' align="center"' : /-:$/.test(c.trim()) ? ' align="right"' : ''));
      i += 2;
      const rows = [];
      while (i < lines.length && lines[i].includes('|') && !/^\s*$/.test(lines[i])) {
        rows.push(splitRow(lines[i]));
        i++;
      }
      let html = '<div class="sbv-md-table-wrap"><table><thead><tr>';
      headers.forEach((c, ci) => { html += `<th${sides[ci] || ''}>` + renderInlineMd(c, baseDir) + '</th>'; });
      html += '</tr></thead><tbody>';
      for (const r of rows) {
        html += '<tr>';
        for (let ci = 0; ci < headers.length; ci++) {
          html += `<td${sides[ci] || ''}>` + renderInlineMd(r[ci] || '', baseDir) + '</td>';
        }
        html += '</tr>';
      }
      html += '</tbody></table></div>';
      out.push(html);
      continue;
    }

    // Lists (unordered & ordered)
    if (listMark(line)) {
      const list = readList(lines, i, baseDir);
      out.push(list.html);
      i = list.next;
      continue;
    }

    // HTML block: a comment, or a line that starts with a block-level tag, up to the next blank line
    if (isHtmlBlockStart(line)) {
      const buf = [];
      if (/^ {0,3}<!--/.test(line)) {
        while (i < lines.length) {
          buf.push(lines[i]);
          i++;
          if (buf[buf.length - 1].includes('-->')) break;
        }
      }
      while (i < lines.length && !/^\s*$/.test(lines[i])) {
        buf.push(lines[i]);
        i++;
      }
      const html = renderHtmlBlock(buf.join('\n'), baseDir);
      if (html.trim()) out.push(html);
      continue;
    }

    // Paragraph. No rule above took this line, so it is taken here whatever it looks like: the loop must always move on.
    const pLines = [line];
    i++;
    while (
      i < lines.length &&
      !/^\s*$/.test(lines[i]) &&
      !/^(?:`{3,}|~{3,}|#{1,6}\s|\s*>\s?|\s*(?:---+|\*\*\*+|___+)\s*$|\s*[-*+•]\s+|\s*\d+[.)]\s+)/.test(lines[i])
    ) {
      if (lines[i].includes('|') && i + 1 < lines.length && isTableSep(lines[i + 1])) break;
      if (isHtmlBlockStart(lines[i])) break;
      pLines.push(lines[i]);
      i++;
    }
    out.push('<p>' + renderInlineMd(pLines.join(' '), baseDir) + '</p>');
  }

  return out.join('\n');
}
