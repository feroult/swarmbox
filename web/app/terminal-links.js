// Multi-line URL and file-path reassembly for xterm.js terminal buffers.
//
// xterm's WebLinksAddon (and naive isWrapped scans) only join lines that xterm itself
// soft-wrapped. Coding-agent TUIs (Antigravity, Claude Code, Codex, OpenCode) and
// herdr-core attach hydration emit explicit line breaks (\r\n or cursor moves) with
// left indentation, margins, box borders or table columns, leaving isWrapped === false
// on continuation rows.
//
// Zero DOM dependencies so Node tests can run this directly with @xterm/headless.

const MAX_SCAN_ROWS = 16;

// Horizontal box-drawing / rule lines never continue a URL or path.
const RULE_LINE_RE = /^[\s─━═\-–—_=~╭╮╰╯┌┐└┘├┤┬┴┼╔╗╚╝╠╣╦╩╬]+$/;

// Vertical box/table border characters (left and right gutters).
const LEFT_BORDER_RE = /[│┃║▎▏]/;
const RIGHT_BORDER_RE = /[│┃║▕]/;

// Line prefixes that start a new item / block rather than continuing a wrapped URL/path.
const NEW_BLOCK_RE = /^(?:[-*+•●◦▪▸►✓✔✗✘→➜❯›>»$#]\s|\d+[.)]\s|#{1,6}\s|>>>\s)/;
const SCHEME_START_RE = /^(?:https?|wss?|ftp|file|mailto):/i;
const PATH_ROOT_START_RE = /^(?:file:\/\/\/|~\/|\.\.?\/|\/(?:home|tmp|var\/tmp|root|users|workspace|work)\/)/i;

// Known web / file extensions (used to recognize complete URLs vs split extensions like `.ht` + `ml`).
const KNOWN_EXT_STR =
  'html?|xhtml|php|asp|aspx|jsp|pdf|png|jpe?g|gif|webp|svg|ico|avif|md|markdown|mdx|txt|log|json|jsonl|js|mjs|cjs|ts|tsx|jsx|css|scss|less|xml|ya?ml|toml|csv|tsv|zip|tar|gz|mp4|webm|mov|mp3|wav|ogg|py|sh|go|rs|rb|java|kt|sql|diff|patch';
const COMPLETE_EXT_RE = new RegExp(`\\.(?:${KNOWN_EXT_STR})$`, 'i');
const TAIL_HAS_EXT_RE = new RegExp(`\\.(?:${KNOWN_EXT_STR})(?:[?#]|$)`, 'i');
const TAIL_HAS_TLD_RE = /\.(?:com|org|net|io|dev|app|ai|co|me|gg|xyz|edu|gov|br|uk|de|fr|jp|ca|au|info|biz|site|cloud|page|run)(?:[:/?#]|$)/i;
const PARTIAL_EXT_RE = /\.[A-Za-z0-9]{1,6}$/;

// Common English & Portuguese prose connectors that follow a complete URL when a paragraph word-wraps.
const PROSE_STOPWORDS = new Set([
  'a', 'an', 'and', 'are', 'as', 'at', 'be', 'but', 'by', 'click', 'for', 'from',
  'if', 'in', 'into', 'is', 'it', 'of', 'on', 'open', 'or', 'see', 'so', 'that',
  'the', 'then', 'this', 'to', 'use', 'view', 'with',
  'abra', 'ao', 'aos', 'as', 'clique', 'com', 'da', 'das', 'de', 'do', 'dos', 'e',
  'em', 'na', 'nas', 'no', 'nos', 'o', 'os', 'ou', 'para', 'pela', 'pelo', 'por',
  'que', 'se', 'um', 'uma', 'veja',
]);

// Common prose slash pairs (not URL/file path tails).
const PROSE_SLASH_RE = /^(?:and|or|yes|no|on|off|in|out|up|down|true|false|read|write|sim|nao|não|ou|e)\/[A-Za-z]+$/i;

// Exclude whitespace, quotes, brackets, and Unicode box-drawing glyphs (\u2500-\u257F) from URL/path tokens.
const TOKEN_CHAR_EXCL = `\\s"'<>\`()[\\]{}\\u2500-\\u257F`;
const URL_RE = new RegExp(`https?:\\/\\/[^${TOKEN_CHAR_EXCL}]+`, 'gi');
const URL_OPEN_END_RE = new RegExp(`(https?:(?:\\/\\/[^${TOKEN_CHAR_EXCL}]*)?)$`, 'i');
const HEAD_TOKEN_RE = new RegExp(`^[^${TOKEN_CHAR_EXCL}]+`);
const TAIL_TOKEN_RE = new RegExp(`[^${TOKEN_CHAR_EXCL}]+$`);

function countLeadSpaces(s) {
  let n = 0;
  while (n < s.length && s[n] === ' ') n++;
  return n;
}

function isValidHttpUrl(url) {
  try {
    const parsed = new URL(url);
    return (parsed.protocol === 'http:' || parsed.protocol === 'https:') && Boolean(parsed.hostname);
  } catch (_) {
    return false;
  }
}

// Build a UTF-16 offset -> 1-based terminal cell column map for an xterm buffer line.
// Handles double-width (CJK / emoji) cells accurately; falls back to 1:1 on simple mocks.
function buildRowInfo(buf, y, cols, nullCell) {
  const line = buf.getLine(y);
  if (!line) return null;
  const raw = line.translateToString(false);
  const trimmed = line.translateToString(true);
  let startCol = null;
  let endCol = null;
  if (typeof line.getCell === 'function') {
    startCol = new Int32Array(raw.length);
    endCol = new Int32Array(raw.length);
    const cellCount = line.length || cols;
    let off = 0;
    for (let c = 0; c < cellCount && off < raw.length; c++) {
      const cell = line.getCell(c, nullCell);
      if (!cell) break;
      const w = typeof cell.getWidth === 'function' ? cell.getWidth() : 1;
      if (w === 0) continue;
      const ch = typeof cell.getChars === 'function' ? cell.getChars() : '';
      const len = ch ? ch.length : 1;
      for (let k = 0; k < len && off < raw.length; k++) {
        startCol[off] = c + 1;
        endCol[off] = c + w;
        off++;
      }
    }
    while (off < raw.length) {
      startCol[off] = off + 1;
      endCol[off] = off + 1;
      off++;
    }
  }
  return {
    y,
    row1: y + 1,
    isWrapped: Boolean(line.isWrapped),
    raw,
    trimmed,
    startCol,
    endCol,
  };
}

function colForRowChar(rowInfo, charIdx, isEnd) {
  const idx = Math.max(0, Math.min(charIdx, Math.max(0, rowInfo.raw.length - 1)));
  if (rowInfo.startCol && idx < rowInfo.startCol.length) {
    return isEnd ? rowInfo.endCol[idx] : rowInfo.startCol[idx];
  }
  return idx + 1;
}

// Find vertical box/table borders surrounding [anchorStartIdx, anchorEndIdx) on `rowInfo`.
// Scanning left from anchorStartIdx - 1 and right from anchorEndIdx ensures a right border
// is never mistaken for a left border, and supports multi-column tables (`│ col │ url │`).
function detectRowFrame(rowInfo, anchorStartIdx, anchorEndIdx) {
  const raw = rowInfo.raw;
  const len = raw.length;
  let frameStart = 0;
  let hasLeftBar = false;
  let frameEnd = len;
  let hasRightBar = false;

  const leftScan = Math.min(anchorStartIdx, len) - 1;
  for (let i = leftScan; i >= 0; i--) {
    if (LEFT_BORDER_RE.test(raw[i])) {
      frameStart = i + 1;
      hasLeftBar = true;
      break;
    }
  }

  const rightScan = Math.max(frameStart, Math.min(anchorEndIdx, len));
  for (let i = rightScan; i < len; i++) {
    if (RIGHT_BORDER_RE.test(raw[i])) {
      frameEnd = i;
      hasRightBar = true;
      break;
    }
  }

  return { frameStart, frameEnd, hasLeftBar, hasRightBar };
}

function rowMatchesFrame(rowInfo, frame) {
  const raw = rowInfo.raw;
  if (frame.hasLeftBar) {
    const barIdx = frame.frameStart - 1;
    if (barIdx < 0 || barIdx >= raw.length || !LEFT_BORDER_RE.test(raw[barIdx])) return false;
  }
  if (frame.hasRightBar) {
    const barIdx = frame.frameEnd;
    if (barIdx < 0 || barIdx >= raw.length || !RIGHT_BORDER_RE.test(raw[barIdx])) return false;
  }
  return true;
}

// Extract the framed slice of `rowInfo`, right-trimmed.
function framedSlice(rowInfo, frame) {
  const end = Math.min(frame.frameEnd, rowInfo.raw.length);
  const start = Math.min(frame.frameStart, end);
  return rowInfo.raw.slice(start, end).replace(/\s+$/, '');
}

// Estimate a TUI's right wrap boundary inside [frameStart, frameEnd) from nearby rows.
function detectNearbyWrapEnd(buf, centerY, frame, cols, nullCell) {
  const lo = Math.max(0, centerY - 12);
  const hi = Math.min(buf.length - 1, centerY + 12);
  const ends = [];
  let maxEnd = 0;
  for (let y = lo; y <= hi; y++) {
    const info = buildRowInfo(buf, y, cols, nullCell);
    if (!info || !rowMatchesFrame(info, frame)) continue;
    const slice = framedSlice(info, frame);
    if (!slice || RULE_LINE_RE.test(slice)) continue;
    const endIdx = frame.frameStart + slice.length;
    ends.push(endIdx);
    if (endIdx > maxEnd) maxEnd = endIdx;
  }
  const frameWidth = frame.frameEnd - frame.frameStart;
  if (maxEnd >= frame.frameStart + 40 && maxEnd < frame.frameEnd - 3) {
    const nearMax = ends.filter((n) => n >= maxEnd - 4).length;
    if (nearMax >= 2 && frameWidth > 48) return maxEnd;
  }
  return frame.frameEnd;
}

function isProseStopwordLine(lCore, lHead) {
  if (!/^\S+\s+\S/.test(lCore)) return false;
  const cleanHead = lHead.replace(/[.,;:!?]+$/, '');
  if (PROSE_STOPWORDS.has(cleanHead.toLowerCase())) return true;
  if (/^[A-ZÀ-Ý][a-zà-ý]{2,}$/.test(cleanHead)) return true;
  return false;
}

// Decide whether `lower` continues an open `activeUrl` that reached the end of `upper`.
function shouldJoinUrlContinuation(upper, lower, activeUrl, urlColInFrame, prevContIndent, frame, effectiveRight) {
  if (lower.isWrapped) return { join: true, soft: true, lLead: 0 };
  if (!rowMatchesFrame(lower, frame)) return { join: false };

  const uSlice = framedSlice(upper, frame);
  const lSlice = framedSlice(lower, frame);
  if (!uSlice || !lSlice || RULE_LINE_RE.test(uSlice) || RULE_LINE_RE.test(lSlice)) {
    return { join: false };
  }

  const uLead = countLeadSpaces(uSlice);
  const lLead = countLeadSpaces(lSlice);
  const lCore = lSlice.slice(lLead);
  if (!lCore) return { join: false };

  // Hard rejections: new URL, list/bullet/prompt/heading, closing delimiter.
  if (SCHEME_START_RE.test(lCore)) return { join: false };
  if (NEW_BLOCK_RE.test(lCore)) return { join: false };
  if (/^["'<>`()[\]{},;!?]/.test(lCore)) return { join: false };

  // Indentation must match either hard-wrap (0), paragraph/list indent, hanging URL indent, or prior wrap indent.
  const indentOk =
    lLead === 0 ||
    Math.abs(lLead - uLead) <= 4 ||
    (urlColInFrame >= 0 && lLead === urlColInFrame) ||
    (prevContIndent !== null && lLead === prevContIndent);
  if (!indentOk) return { join: false };

  const lHead = (lCore.match(HEAD_TOKEN_RE) || [''])[0];
  if (!lHead) return { join: false };

  const uEndIdx = frame.frameStart + uSlice.length;
  const uContentWidth = uSlice.length;
  const hitEdge = uEndIdx >= effectiveRight - 3;
  const hitExactEdge = uEndIdx >= effectiveRight - 1;
  const wouldOverflow = uEndIdx + lHead.length > effectiveRight;

  // Did the upper row end with a URL separator or split extension?
  const uEndsSep =
    /(?:\/\/|:|\/|\?|&|=|#|%|%[0-9A-Fa-f]|_)$/.test(activeUrl) ||
    /(?<!\s)-$/.test(activeUrl) ||
    (activeUrl.endsWith('.') && /^[A-Za-z0-9]/.test(lHead));
  const uEndsCompleteExt = COMPLETE_EXT_RE.test(activeUrl);
  const combined = activeUrl + lHead.replace(/[.,;:!?]+$/, '');
  const completesSplitExt = PARTIAL_EXT_RE.test(activeUrl) && !uEndsCompleteExt && COMPLETE_EXT_RE.test(combined);

  // Does the lower row start with unambiguous URL syntax?
  const inAuthority = /^https?:\/\/[^/?#]+$/i.test(activeUrl);
  const lStartsUrlPunct = /^(?:\/|\?|&|=|#|:\d+|%[0-9A-Fa-f]{2}|_|~|\+|-[A-Za-z0-9_.]|\.[A-Za-z0-9])/.test(lHead);
  const lLooksLikeUrlTail =
    lStartsUrlPunct ||
    TAIL_HAS_EXT_RE.test(lHead) ||
    (inAuthority && TAIL_HAS_TLD_RE.test(lHead)) ||
    (lHead.includes('/') && !PROSE_SLASH_RE.test(lHead)) ||
    /[?&=]|%[0-9A-Fa-f]{2}/.test(lHead);
  const proseStop = isProseStopwordLine(lCore, lHead);

  // 0. Scheme split right at `https:` + `//host` or `https://` + `host`.
  if (/^https?:$/i.test(activeUrl) && lHead.startsWith('//')) {
    return { join: true, soft: false, lLead };
  }
  if (/^https?:\/\/$/i.test(activeUrl) && /^[A-Za-z0-9.-]+/.test(lHead) && !proseStop) {
    return { join: true, soft: false, lLead };
  }

  // 1. Unambiguous URL continuation punctuation (.html, /path, ?q=1, &b=2, #sec, :8080, -part, _part, =val).
  if (lStartsUrlPunct && (hitEdge || wouldOverflow || uContentWidth >= 36)) {
    return { join: true, soft: false, lLead };
  }

  // 2. Split file extension across lines (e.g. `.../index.ht` + `ml`).
  if (completesSplitExt && (hitEdge || wouldOverflow || uContentWidth >= 40)) {
    return { join: true, soft: false, lLead };
  }

  // 3. Strong URL tail (`report.html`, `ort.html`, `flare.com`, `2026/index.html`, `a=1&b=2`).
  if (
    lLooksLikeUrlTail &&
    !uEndsCompleteExt &&
    (hitEdge || wouldOverflow || (uContentWidth >= 44 && (uEndsSep || !/^[A-Z]/.test(lHead))))
  ) {
    return { join: true, soft: false, lLead };
  }

  // 4. Upper row ended with a URL separator (`/`, `-`, `?`, `&`, `=`, `:`, `.`) and next token didn't fit
  //    (or stands alone as a single lowercase/identifier token after a long internal-width TUI line).
  if (
    uEndsSep &&
    !proseStop &&
    (hitEdge || wouldOverflow || (uContentWidth >= 48 && lCore === lHead && !/^[A-ZÀ-Ý][a-zà-ý]+$/.test(lHead)))
  ) {
    return { join: true, soft: false, lLead };
  }

  // 5. Mid-word character wrap right at the edge (zero or 1-col slack).
  if (hitExactEdge && !uEndsCompleteExt && !proseStop && !/^[A-ZÀ-Ý][a-zà-ý]+\s/.test(lCore)) {
    return { join: true, soft: false, lLead };
  }

  // 6. Isolated single-token continuation of a long query/hash/path wrapped at an internal TUI width.
  if (
    !uEndsCompleteExt &&
    uContentWidth >= 50 &&
    lCore === lHead &&
    !proseStop &&
    !/^[A-ZÀ-Ý][a-zà-ý]+$/.test(lHead) &&
    (/[?&=]/.test(activeUrl) || /[0-9/_~:?#&=+%-]/.test(lHead))
  ) {
    return { join: true, soft: false, lLead };
  }

  return { join: false };
}

function trailingOpenUrl(text) {
  const m = URL_OPEN_END_RE.exec(text);
  return m ? { url: m[1], index: m.index } : null;
}

function posForLogicalOffset(segs, offset, isEnd) {
  for (const seg of segs) {
    if (offset >= seg.start && offset < seg.end) {
      const rawIdx = seg.rawOffset + (offset - seg.start);
      return {
        x: colForRowChar(seg.rowInfo, rawIdx, isEnd),
        y: seg.rowInfo.row1,
      };
    }
  }
  const last = segs[segs.length - 1];
  const rawIdx = last ? last.rawOffset + Math.max(0, last.end - last.start - 1) : 0;
  return {
    x: last ? colForRowChar(last.rowInfo, rawIdx, true) : 1,
    y: last ? last.rowInfo.row1 : 1,
  };
}

function extractMultiRowUrls(logical, segs, bufferLineNumber, out, seen) {
  URL_RE.lastIndex = 0;
  let match;
  while ((match = URL_RE.exec(logical))) {
    let url = match[0];
    while (/[.,;:!?]+$/.test(url)) url = url.slice(0, -1);
    if (!url || !isValidHttpUrl(url)) continue;
    const start = match.index;
    const end = start + url.length;
    const startPos = posForLogicalOffset(segs, start, false);
    const endPos = posForLogicalOffset(segs, end - 1, true);
    if (startPos.y === endPos.y) continue;
    if (bufferLineNumber < startPos.y || bufferLineNumber > endPos.y) continue;
    const key = `${startPos.y}:${startPos.x}-${endPos.y}:${endPos.x}:${url}`;
    if (seen.has(key)) continue;
    seen.add(key);
    out.push({
      text: url,
      range: { start: startPos, end: endPos },
    });
  }
}

/**
 * Find all multi-line HTTP/HTTPS URLs touching `bufferLineNumber` (1-based).
 * Single-line URLs are intentionally left to WebLinksAddon.
 * Returns [{ text, range: { start: { x, y }, end: { x, y } } }].
 */
export function findWrappedUrlLinks(term, bufferLineNumber) {
  const buf = term && term.buffer && term.buffer.active;
  if (!buf) return [];
  const cols = term.cols || 80;
  const row0 = bufferLineNumber - 1;
  if (row0 < 0 || row0 >= buf.length) return [];

  const nullCell = typeof buf.getNullCell === 'function' ? buf.getNullCell() : undefined;
  const cache = new Map();
  const infoAt = (y) => {
    if (y < 0 || y >= buf.length) return null;
    if (!cache.has(y)) cache.set(y, buildRowInfo(buf, y, cols, nullCell));
    return cache.get(y);
  };

  if (!infoAt(row0)) return [];

  // Build a bounded window around row0 (up to MAX_SCAN_ROWS in each direction).
  let winStart = row0;
  while (winStart > 0 && row0 - winStart < MAX_SCAN_ROWS) {
    const prev = infoAt(winStart - 1);
    const cur = infoAt(winStart);
    if (!prev || !cur) break;
    if (!cur.isWrapped && (!prev.trimmed || RULE_LINE_RE.test(prev.trimmed))) break;
    winStart--;
  }
  let winEnd = row0;
  while (winEnd + 1 < buf.length && winEnd - row0 < MAX_SCAN_ROWS) {
    const next = infoAt(winEnd + 1);
    if (!next) break;
    if (!next.isWrapped && (!next.trimmed || RULE_LINE_RE.test(next.trimmed))) break;
    winEnd++;
  }

  const rowInfos = [];
  for (let y = winStart; y <= winEnd; y++) {
    const info = infoAt(y);
    if (info) rowInfos.push(info);
  }
  if (rowInfos.length < 2) return [];

  const links = [];
  const seen = new Set();

  let i = 0;
  while (i < rowInfos.length) {
    const startInfo = rowInfos[i];

    // Path 1: Native xterm soft-wrap run starting at startInfo.
    if (i + 1 < rowInfos.length && rowInfos[i + 1].isWrapped) {
      let j = i;
      while (j + 1 < rowInfos.length && rowInfos[j + 1].isWrapped) j++;
      if (startInfo.row1 <= bufferLineNumber && bufferLineNumber <= rowInfos[j].row1) {
        const segs = [];
        let logical = '';
        for (let k = i; k <= j; k++) {
          const rInfo = rowInfos[k];
          const text = k === j ? rInfo.trimmed : rInfo.raw;
          segs.push({ rowInfo: rInfo, rawOffset: 0, start: logical.length, end: logical.length + text.length });
          logical += text;
        }
        extractMultiRowUrls(logical, segs, bufferLineNumber, links, seen);
      }
      i = j + 1;
      continue;
    }

    // Path 2: Hard-wrapped / TUI-wrapped URL starting on startInfo.
    // Find the last http(s): token on startInfo (allowing `https:` or `https://` at end of frame).
    const openCandidates = new RegExp(`https?:(?:\\/\\/[^${TOKEN_CHAR_EXCL}]*)?`, 'gi');
    let lastMatch = null;
    let m;
    while ((m = openCandidates.exec(startInfo.raw))) {
      lastMatch = m;
    }
    if (!lastMatch) {
      i++;
      continue;
    }

    const frame = detectRowFrame(startInfo, lastMatch.index, lastMatch.index + lastMatch[0].length);
    const uSlice = framedSlice(startInfo, frame);
    const open = trailingOpenUrl(uSlice);
    if (!open) {
      i++;
      continue;
    }

    const effectiveRight = detectNearbyWrapEnd(buf, startInfo.y, frame, cols, nullCell);
    const urlColInFrame = open.index;
    const segs = [{
      rowInfo: startInfo,
      rawOffset: frame.frameStart,
      start: 0,
      end: uSlice.length,
    }];
    let logical = uSlice;
    let activeUrl = open.url;
    let prevContIndent = null;
    let curIdx = i;

    while (curIdx + 1 < rowInfos.length) {
      const upper = rowInfos[curIdx];
      const lower = rowInfos[curIdx + 1];
      const decision = shouldJoinUrlContinuation(
        upper,
        lower,
        activeUrl,
        urlColInFrame,
        prevContIndent,
        frame,
        effectiveRight,
      );
      if (!decision.join) break;

      if (decision.soft) {
        const fullUpperEnd = Math.min(frame.frameEnd, upper.raw.length);
        const curSeg = segs[segs.length - 1];
        const prevSliceLen = curSeg.end - curSeg.start;
        const rawUpper = upper.raw.slice(curSeg.rawOffset, fullUpperEnd);
        if (rawUpper.length > prevSliceLen) {
          logical += rawUpper.slice(prevSliceLen);
          curSeg.end = logical.length;
        }
        const nextText = framedSlice(lower, frame);
        segs.push({
          rowInfo: lower,
          rawOffset: frame.frameStart,
          start: logical.length,
          end: logical.length + nextText.length,
        });
        logical += nextText;
      } else {
        const lSlice = framedSlice(lower, frame);
        const lCore = lSlice.slice(decision.lLead);
        prevContIndent = decision.lLead;
        segs.push({
          rowInfo: lower,
          rawOffset: frame.frameStart + decision.lLead,
          start: logical.length,
          end: logical.length + lCore.length,
        });
        logical += lCore;
      }

      curIdx++;
      const nextOpen = trailingOpenUrl(logical);
      if (!nextOpen) break;
      activeUrl = nextOpen.url;
    }

    if (curIdx > i && startInfo.row1 <= bufferLineNumber && bufferLineNumber <= rowInfos[curIdx].row1) {
      extractMultiRowUrls(logical, segs, bufferLineNumber, links, seen);
    }

    i = curIdx + 1;
  }

  return links;
}

// Decide whether `lower` continues a wrapped local file path / `file:///` URI from `upper`.
function shouldJoinPathContinuation(upper, lower, upperAlreadyJoined, frame, effectiveRight) {
  if (lower.isWrapped) return { join: true, soft: true, lLead: 0 };
  if (!rowMatchesFrame(lower, frame)) return { join: false };

  const uSlice = framedSlice(upper, frame);
  const lSlice = framedSlice(lower, frame);
  if (!uSlice || !lSlice || RULE_LINE_RE.test(uSlice) || RULE_LINE_RE.test(lSlice)) {
    return { join: false };
  }

  const uLead = countLeadSpaces(uSlice);
  const lLead = countLeadSpaces(lSlice);
  const lCore = lSlice.slice(lLead);
  if (!lCore) return { join: false };

  if (SCHEME_START_RE.test(lCore) || PATH_ROOT_START_RE.test(lCore) || NEW_BLOCK_RE.test(lCore)) {
    return { join: false };
  }
  if (/^["'<>`()[\]{},;!?]/.test(lCore)) return { join: false };

  const uTail = (uSlice.match(TAIL_TOKEN_RE) || [''])[0];
  if (!uTail) return { join: false };
  if (!upperAlreadyJoined && !(uTail.includes('/') || uTail.startsWith('~') || /^file:/i.test(uTail))) {
    return { join: false };
  }
  // Do not join HTTP/HTTPS URLs here (handled by findWrappedUrlLinks).
  if (/^https?:\/\//i.test(uTail)) return { join: false };

  const indentOk = lLead === 0 || Math.abs(lLead - uLead) <= 4;
  if (!indentOk) return { join: false };

  const lHead = (lCore.match(HEAD_TOKEN_RE) || [''])[0];
  if (!lHead) return { join: false };

  const uEndIdx = frame.frameStart + uSlice.length;
  const uContentWidth = uSlice.length;
  const hitEdge = uEndIdx >= effectiveRight - 3;
  const hitExactEdge = uEndIdx >= effectiveRight - 1;
  const wouldOverflow = uEndIdx + lHead.length > effectiveRight;

  const uEndsCompleteExt = COMPLETE_EXT_RE.test(uTail);
  const uEndsSep = /[/_-]$/.test(uTail) || (uTail.endsWith('.') && /^[A-Za-z0-9]/.test(lHead));
  const combined = uTail + lHead.replace(/[.,;:!?]+$/, '');
  const completesSplitExt = PARTIAL_EXT_RE.test(uTail) && !uEndsCompleteExt && COMPLETE_EXT_RE.test(combined);
  const lStartsPathPunct = /^(?:\/|-[A-Za-z0-9_.]|_[A-Za-z0-9]|\.[A-Za-z0-9])/.test(lHead);
  const lLooksLikePathTail =
    lStartsPathPunct ||
    TAIL_HAS_EXT_RE.test(lHead) ||
    (lHead.includes('/') && !PROSE_SLASH_RE.test(lHead));
  const proseStop = isProseStopwordLine(lCore, lHead);

  if (lStartsPathPunct && (hitEdge || wouldOverflow || uContentWidth >= 36)) {
    return { join: true, soft: false, lLead };
  }
  if (completesSplitExt && (hitEdge || wouldOverflow || uContentWidth >= 40)) {
    return { join: true, soft: false, lLead };
  }
  if (lLooksLikePathTail && !uEndsCompleteExt && (hitEdge || wouldOverflow || (uContentWidth >= 44 && (uEndsSep || !/^[A-Z]/.test(lHead))))) {
    return { join: true, soft: false, lLead };
  }
  if (uEndsSep && !proseStop && (hitEdge || wouldOverflow)) {
    return { join: true, soft: false, lLead };
  }
  if (hitExactEdge && !uEndsCompleteExt && !proseStop && !/^[A-ZÀ-Ý][a-zà-ý]+\s/.test(lCore)) {
    return { join: true, soft: false, lLead };
  }
  return { join: false };
}

// Determine the content span of `rowInfo` excluding outer left/right box borders (if any).
function detectOuterFrame(rowInfo) {
  const trimmed = rowInfo.trimmed;
  if (!trimmed) return { frameStart: 0, frameEnd: rowInfo.raw.length, hasLeftBar: false, hasRightBar: false };
  let start = 0;
  let hasLeftBar = false;
  let end = rowInfo.raw.length;
  let hasRightBar = false;

  const lead = countLeadSpaces(trimmed);
  if (lead < trimmed.length && LEFT_BORDER_RE.test(trimmed[lead])) {
    start = lead + 1;
    hasLeftBar = true;
  }
  if (trimmed.length > start && RIGHT_BORDER_RE.test(trimmed[trimmed.length - 1])) {
    end = trimmed.length - 1;
    hasRightBar = true;
  }
  return { frameStart: start, frameEnd: end, hasLeftBar, hasRightBar };
}

/**
 * Expand a buffer row across soft-wrapped, hydration hard-wrapped, and TUI-wrapped path rows.
 * Returns { startRow, endRow, logical, posForOffset(offset, isEnd) } or null.
 */
export function buildWrappedPathRun(buf, row0, cols) {
  if (!buf || row0 < 0 || row0 >= buf.length) return null;
  const nullCell = typeof buf.getNullCell === 'function' ? buf.getNullCell() : undefined;
  const cache = new Map();
  const infoAt = (y) => {
    if (y < 0 || y >= buf.length) return null;
    if (!cache.has(y)) cache.set(y, buildRowInfo(buf, y, cols, nullCell));
    return cache.get(y);
  };
  const center = infoAt(row0);
  if (!center) return null;

  const frame = detectOuterFrame(center);
  const effectiveRight = detectNearbyWrapEnd(buf, row0, frame, cols, nullCell);

  // Walk upward across soft-wraps and TUI/hard path continuations.
  let startRow = row0;
  const joins = new Map(); // lowerY -> decision
  while (startRow > 0 && row0 - startRow < MAX_SCAN_ROWS) {
    const upper = infoAt(startRow - 1);
    const lower = infoAt(startRow);
    if (!upper || !lower) break;
    // Allow an intermediate line of a 3+ line path if a row above it also looks like a path.
    const aboveUpper = startRow - 2 >= 0 ? infoAt(startRow - 2) : null;
    const upperCouldBeMid = Boolean(aboveUpper && (upper.isWrapped || (framedSlice(aboveUpper, frame).includes('/'))));
    const dec = shouldJoinPathContinuation(upper, lower, upperCouldBeMid, frame, effectiveRight);
    if (!dec.join) break;
    joins.set(startRow, dec);
    startRow--;
  }

  // Walk downward across soft-wraps and TUI/hard path continuations.
  let endRow = row0;
  while (endRow + 1 < buf.length && endRow - row0 < MAX_SCAN_ROWS) {
    const upper = infoAt(endRow);
    const lower = infoAt(endRow + 1);
    if (!upper || !lower) break;
    const upperJoined = endRow > startRow && joins.has(endRow);
    const dec = shouldJoinPathContinuation(upper, lower, upperJoined, frame, effectiveRight);
    if (!dec.join) break;
    joins.set(endRow + 1, dec);
    endRow++;
  }

  const segs = [];
  let logical = '';
  for (let r = startRow; r <= endRow; r++) {
    const rInfo = infoAt(r);
    if (!rInfo) continue;
    const nextDec = joins.get(r + 1);
    const myDec = r > startRow ? joins.get(r) : null;
    const rawStart = myDec
      ? (myDec.soft ? 0 : frame.frameStart + myDec.lLead)
      : (nextDec?.soft ? 0 : frame.frameStart);
    const rawEnd = myDec?.soft || nextDec?.soft ? rInfo.raw.length : Math.min(frame.frameEnd, rInfo.raw.length);
    const keepTrailing = Boolean(nextDec && nextDec.soft);
    const slice = keepTrailing
      ? rInfo.raw.slice(rawStart, rawEnd)
      : rInfo.raw.slice(rawStart, rawEnd).replace(/\s+$/, '');
    segs.push({
      rowInfo: rInfo,
      rawOffset: rawStart,
      start: logical.length,
      end: logical.length + slice.length,
    });
    logical += slice;
  }

  return {
    startRow,
    endRow,
    logical,
    posForOffset(offset, isEnd) {
      const idx = isEnd ? Math.max(0, offset - 1) : offset;
      return posForLogicalOffset(segs, idx, isEnd);
    },
  };
}
