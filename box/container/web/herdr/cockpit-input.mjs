// Input handling for the SwarmBox Terminal Cockpit:
// Ctrl+A prefix, Alt shortcuts, Goal editor, SGR 1006 and X10 mouse & wheel, and PTY forwarding.

import { graphemes } from './cockpit-ansi.mjs';

export const SGR_MOUSE_RE = /^\x1b\[<(\d+);(\d+);(\d+)([Mm])/;

// The wheel (two fingers on a trackpad). A program that asked for the mouse, or that runs on the alternate screen (Claude Code in
// fullscreen, vim, less), has no history in this buffer and handles scrolling itself: give it the wheel, as a mouse event when it
// asked for the mouse, as arrow keys otherwise (what a terminal does). Anything else scrolls the history kept here.
// dir: 1 = up, -1 = down.
export function handleWheel(ctx, dir, btn, x, y) {
  const term = ctx.xterm;
  if (term && ctx.stream && ctx.focus === 'terminal') {
    const mouse = term.modes && term.modes.mouseTrackingMode && term.modes.mouseTrackingMode !== 'none';
    const alt = term.buffer.active.type === 'alternate';
    if (mouse || alt) {
      const P = ctx.layout().pane;
      const px = x - (P.x + P.pad);
      const py = y - P.y;
      if (px < 0 || py < 0 || px >= P.innerW || py >= P.h) return; // over the sidebar or the Sysop panel: not for the program
      if (mouse) {
        const core = term._core && term._core.coreMouseService;
        const enc = core && core.activeEncoding;
        if (enc && enc !== 'SGR') {
          // an old program without SGR (1006): the classic X10 encoding, one byte per value, offset 32
          if (px + 33 > 255 || py + 33 > 255) return;
          ctx.stream.write(Buffer.from([0x1b, 0x5b, 0x4d, 32 + btn, 33 + px, 33 + py]));
        } else {
          ctx.stream.write(`\x1b[<${btn};${px + 1};${py + 1}M`);
        }
      } else {
        const app = term.modes && term.modes.applicationCursorKeysMode;
        const key = `\x1b${app ? 'O' : '['}${dir > 0 ? 'A' : 'B'}`;
        ctx.stream.write(key.repeat(3));
      }
      return;
    }
  }
  ctx._scroll(dir * 3);
}

export function scrollBuffer(ctx, delta) {
  if (!ctx.xterm) return;
  const maxScroll = ctx.xterm.buffer.active.baseY;
  ctx.scrollOffset = Math.max(0, Math.min(maxScroll, ctx.scrollOffset + delta));
  ctx.scheduleRender();
}

// Length of the escape sequence that starts at `i` of a latin1 string: CSI (ESC [ … final), SS3 (ESC O x), or ESC plus one byte (an
// Alt key). 1 for a lone ESC at the end. 0 when `i` is not an ESC.
export function escapeSeqLength(str, i = 0) {
  if (str.charCodeAt(i) !== 0x1b) return 0;
  if (i + 1 >= str.length) return 1;
  const c1 = str[i + 1];
  if (c1 === '[') {
    let j = i + 2;
    while (j < str.length && str.charCodeAt(j) >= 0x20 && str.charCodeAt(j) <= 0x3f) j++;
    if (j < str.length && str.charCodeAt(j) >= 0x40 && str.charCodeAt(j) <= 0x7e) return j - i + 1;
    return j - i;
  }
  if (c1 === 'O') return Math.min(3, str.length - i);
  return 2;
}

const SGR_ANYWHERE_RE = /\x1b\[<(\d+);(\d+);(\d+)([Mm])/y;
const SGR_PARTIAL_RE = /^\x1b\[<[\d;]*$/;

// Split one read into runs of plain bytes and mouse events (SGR 1006 and classic X10), in order, wherever they sit in the read. A
// mouse sequence cut by the end of the read is returned as `carry`, to be glued to the start of the next read.
export function splitMouse(buf) {
  const str = buf.toString('latin1');
  const parts = [];
  let runStart = 0;
  let i = 0;
  let carry = Buffer.alloc(0);
  while (i < str.length) {
    const at = str.indexOf('\x1b[', i);
    if (at < 0) break;
    if (str[at + 2] === '<') {
      SGR_ANYWHERE_RE.lastIndex = at;
      const m = SGR_ANYWHERE_RE.exec(str);
      if (m) {
        if (at > runStart) parts.push({ bytes: buf.subarray(runStart, at) });
        parts.push({ mouse: [Number(m[1]), Number(m[2]) - 1, Number(m[3]) - 1, m[4] === 'M'] });
        i = runStart = at + m[0].length;
        continue;
      }
      if (SGR_PARTIAL_RE.test(str.slice(at))) {
        carry = buf.subarray(at);
        if (at > runStart) parts.push({ bytes: buf.subarray(runStart, at) });
        return { parts, carry };
      }
    } else if (str[at + 2] === 'M') {
      if (at + 6 <= str.length) {
        const b = buf[at + 3] - 32;
        if (at > runStart) parts.push({ bytes: buf.subarray(runStart, at) });
        parts.push({ mouse: [b, buf[at + 4] - 33, buf[at + 5] - 33, (b & 3) !== 3 || (b & 64) !== 0] });
        i = runStart = at + 6;
        continue;
      }
      carry = buf.subarray(at);
      if (at > runStart) parts.push({ bytes: buf.subarray(runStart, at) });
      return { parts, carry };
    }
    i = at + 2;
  }
  if (runStart < buf.length) parts.push({ bytes: buf.subarray(runStart) });
  return { parts, carry };
}

export function handleStdin(ctx, chunk) {
  if (ctx.closed) return;
  let buf = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
  if (ctx.stdinCarry && ctx.stdinCarry.length) {
    buf = Buffer.concat([ctx.stdinCarry, buf]);
  }
  const { parts, carry } = splitMouse(buf);
  ctx.stdinCarry = carry;
  for (const part of parts) {
    if (ctx.closed) return;
    if (part.mouse) {
      ctx._handleMouse(...part.mouse);
      continue;
    }
    if (handleKeys(ctx, part.bytes) === false) return;
  }
}

// Keys of one read with no mouse sequence in them. Returns false when the rest of the read is to be dropped.
function handleKeys(ctx, input) {
  let buf = input;
  while (buf.length > 0) {
    const str = buf.toString('latin1');

    if (ctx.helpOpen) {
      ctx.helpOpen = false;
      ctx.prevRows = [];
      ctx.scheduleRender(true);
      return false;
    }

    if (ctx.focus === 'goal') {
      ctx._handleGoalKey(buf);
      return true;
    }

    if (ctx.prefixMode) {
      ctx._clearPrefix();
      if (buf[0] === 0x1b) {
        // Ctrl+A then an arrow, Home, an F-key or an Alt key: the whole sequence goes, never its tail as text
        buf = buf.subarray(escapeSeqLength(str, 0));
        ctx._handlePrefixKey(0x1b);
        continue;
      }
      const byte = buf[0];
      buf = buf.subarray(1);
      ctx._handlePrefixKey(byte);
      continue;
    }

    if (str.startsWith('\x1b[5;2~')) {
      ctx._scroll(Math.max(3, Math.floor(ctx.layout().pane.h / 2)));
      buf = buf.subarray(6);
      continue;
    }
    if (str.startsWith('\x1b[6;2~')) {
      ctx._scroll(-Math.max(3, Math.floor(ctx.layout().pane.h / 2)));
      buf = buf.subarray(6);
      continue;
    }

    if (buf.length === 2 && buf[0] === 0x1b) {
      const ch = String.fromCharCode(buf[1]);
      if (ctx._handleAltKey(ch)) return true;
    }

    if (buf[0] === 0x01) {
      ctx._enterPrefix();
      buf = buf.subarray(1);
      continue;
    }

    // Everything up to the next Ctrl+A goes to the program
    const cut = buf.indexOf(0x01);
    const out = cut > 0 ? buf.subarray(0, cut) : buf;
    if (ctx.scrollOffset > 0) {
      ctx.scrollOffset = 0;
      ctx.scheduleRender();
    }
    if (ctx.stream) {
      ctx.stream.write(out);
    }
    buf = buf.subarray(out.length);
  }
  return true;
}

export function enterPrefix(ctx) {
  ctx.prefixMode = true;
  if (ctx.prefixTimer) clearTimeout(ctx.prefixTimer);
  ctx.prefixTimer = setTimeout(() => {
    ctx.prefixMode = false;
    ctx.prefixTimer = null;
    ctx.scheduleRender();
  }, 3000);
  if (ctx.prefixTimer.unref) ctx.prefixTimer.unref();
  ctx.scheduleRender();
}

export function clearPrefix(ctx) {
  ctx.prefixMode = false;
  if (ctx.prefixTimer) {
    clearTimeout(ctx.prefixTimer);
    ctx.prefixTimer = null;
  }
}

export function handlePrefixKey(ctx, byte) {
  if (byte === 0x01) {
    if (ctx.stream) ctx.stream.write(Buffer.from([0x01]));
    ctx.scheduleRender();
    return;
  }
  if (byte === 0x1b) {
    ctx.scheduleRender();
    return;
  }
  const ch = String.fromCharCode(byte);
  if (ch >= '1' && ch <= '9') {
    ctx._switchIndex(Number(ch) - 1);
  } else if (ch === 'n') {
    ctx._cycleTab(1);
  } else if (ch === 'p') {
    ctx._cycleTab(-1);
  } else if (ch === 'c') {
    ctx._createTab('shell');
  } else if (ch === 'C') {
    ctx._createTab('agent');
  } else if (ch === 'x') {
    ctx._closeActiveTab();
  } else if (ch === 'b') {
    ctx._toggleSidebar();
  } else if (ch === 's') {
    ctx._toggleSysop();
  } else if (ch === 'g') {
    ctx._focusGoal();
  } else if (ch === 'a') {
    ctx._sysopAction('approve');
  } else if (ch === 'v') {
    ctx._sysopAction('veto');
  } else if (ch === 'X') {
    ctx._sysopAction('stop');
  } else if (ch === 't') {
    ctx._cycleTheme();
  } else if (ch === 'd' || ch === 'q') {
    ctx.shutdown(0);
  } else if (ch === '?') {
    ctx.helpOpen = true;
    ctx.prevRows = [];
    ctx.scheduleRender(true);
  } else {
    ctx.scheduleRender();
  }
}

export function handleAltKey(ctx, ch) {
  if (ch >= '1' && ch <= '9') {
    ctx._switchIndex(Number(ch) - 1);
    return true;
  }
  const low = ch.toLowerCase();
  if (low === 'n') { ctx._createTab('shell'); return true; }
  if (low === 'b') { ctx._toggleSidebar(); return true; }
  if (low === 's') { ctx._toggleSysop(); return true; }
  if (low === 'g') { ctx._focusGoal(); return true; }
  if (low === 't') { ctx._cycleTheme(); return true; }
  return false;
}

// Code-point offsets where a grapheme starts in `text`, plus its end: the cursor and Backspace move between these, so a decomposed
// é or a ZWJ family emoji goes in one press. (goalCursor counts code points, as the renderer reads it.)
export function graphemeStops(text) {
  const stops = [0];
  let n = 0;
  for (const g of graphemes(text)) {
    n += Array.from(g).length;
    stops.push(n);
  }
  return stops;
}

// What typed or pasted text puts in the one-line goal: escape sequences and control bytes go, and the lines of a pasted
// multi-line text join with one space. (The cockpit does not turn on bracketed paste, so a paste arrives as plain text.)
export function goalPrintable(s) {
  let out = '';
  for (let i = 0; i < s.length;) {
    if (s.charCodeAt(i) === 0x1b) {
      i += Math.max(1, escapeSeqLength(s, i));
      continue;
    }
    out += s[i];
    i += 1;
  }
  return out
    .replace(/^[\r\n]+|[\r\n]+$/g, '')
    .replace(/[ \t]*[\r\n]+[ \t]*/g, ' ')
    .replace(/[\x00-\x1f\x7f]/g, '');
}

export function handleGoalKey(ctx, buf) {
  const s = buf.toString('utf8');
  const chars = Array.from(ctx.goalDraft);
  const stops = graphemeStops(ctx.goalDraft);
  ctx.goalCursor = Math.max(0, Math.min(chars.length, ctx.goalCursor));
  if (!stops.includes(ctx.goalCursor)) ctx.goalCursor = stops.find((x) => x > ctx.goalCursor) ?? chars.length;
  const prevStop = () => { let p = 0; for (const x of stops) if (x < ctx.goalCursor) p = x; return p; };
  const nextStop = () => stops.find((x) => x > ctx.goalCursor) ?? chars.length;

  if (s === '\x1b' || s === '\x03') {
    ctx.focus = 'terminal';
    ctx.scheduleRender();
    return;
  }
  if (s === '\r' || s === '\n') {
    ctx._submitGoal();
    return;
  }
  if (s === '\x1b[D') { // Left arrow
    ctx.goalCursor = prevStop();
    ctx.scheduleRender();
    return;
  }
  if (s === '\x1b[C') { // Right arrow
    ctx.goalCursor = nextStop();
    ctx.scheduleRender();
    return;
  }
  if (s === '\x1b[H' || s === '\x01') { // Home / Ctrl+A
    ctx.goalCursor = 0;
    ctx.scheduleRender();
    return;
  }
  if (s === '\x1b[F' || s === '\x05') { // End / Ctrl+E
    ctx.goalCursor = chars.length;
    ctx.scheduleRender();
    return;
  }
  if (s === '\x7f' || s === '\x08') { // Backspace
    if (ctx.goalCursor > 0) {
      const from = prevStop();
      chars.splice(from, ctx.goalCursor - from);
      ctx.goalDraft = chars.join('');
      ctx.goalCursor = from;
      ctx.scheduleRender();
    }
    return;
  }
  if (s === '\x1b[3~') { // Delete
    if (ctx.goalCursor < chars.length) {
      chars.splice(ctx.goalCursor, nextStop() - ctx.goalCursor);
      ctx.goalDraft = chars.join('');
      ctx.scheduleRender();
    }
    return;
  }
  if (s === '\x15') { // Ctrl+U
    ctx.goalDraft = '';
    ctx.goalCursor = 0;
    ctx.scheduleRender();
    return;
  }
  const printable = goalPrintable(s);
  if (printable) {
    const ins = Array.from(printable);
    chars.splice(ctx.goalCursor, 0, ...ins);
    ctx.goalDraft = chars.join('');
    ctx.goalCursor += ins.length;
    ctx.scheduleRender();
  }
}

export function handleMouse(ctx, btn, x, y, press) {
  if (!press) return;
  if ((btn & 64) && !(btn & 32) && (btn & 3) < 2) { ctx._wheel((btn & 3) === 0 ? 1 : -1, btn, x, y); return; }
  if (btn !== 0) return;

  for (const hb of ctx.hitboxes) {
    if (y >= hb.y1 && y <= hb.y2 && x >= hb.x1 && x <= hb.x2) {
      hb.onClick();
      return;
    }
  }

  const L = ctx.layout();
  if (x >= L.pane.x && x < L.pane.x + L.pane.w && y >= L.pane.y && y < L.pane.y + L.pane.h) {
    if (ctx.focus !== 'terminal') {
      ctx.focus = 'terminal';
      ctx.scheduleRender();
    }
  }
}
