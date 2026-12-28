// Web UI PTY bridge (/ws/pty/:address): viewport ownership, DEC 2026 synchronized output
// coalescing, terminal mode tracking, SIGWINCH resize masking, and direct prompt typing.

import { TERM_DEFAULTS, getAgent } from './agents.mjs';
import { detectTerminalAgent } from './hc-client.mjs';
import { clientOrigin } from './size-log.mjs';

// Terminal protocol replies & mouse-tracking motion/hover reports that xterm.js emits
// automatically (not user keystrokes) — these must never abort an active resize mask, nor claim the PTY or the active tab: every
// page attached to a terminal answers its program's queries, the background panes too. In order: the mouse, focus, cursor position
// (CPR), device attributes (DA1-3), status (DSR), modes (DECRPM), the kitty keyboard's flags (its keys, `ESC [ 13 ; 2 u`, have no
// `?`), window reports, colours (OSC 4, 10-19), and DCS strings (DECRQSS, XTVERSION, XTGETTCAP).
const NON_TYPING_INPUT_RE = /^(?:\x1b\[<[0-9;]+[Mm]|\x1b\[M[\s\S]{3}|\x1b\[[IO]|\x1b\[\??[0-9;]*R|\x1b\[[?>=][0-9;]*c|\x1b\[\??[0-9;]*n|\x1b\[\??[0-9;]*\$y|\x1b\[\?[0-9;]*u|\x1b\[[0-9;]*t|\x1b\](?:4|1[0-9]);[^\x07\x1b]*(?:\x07|\x1b\\)|\x1bP[^\x1b]*\x1b\\)+$/;

// DEC Mode 2026 Synchronized Output markers (\x1b[?2026h begin, \x1b[?2026l end).
// xterm.js 5.5.0 ignores DEC 2026, so TUIs (Antigravity was measured) that clear and redraw inside
// synchronized frames split across multiple PTY chunks would otherwise flash/reflow
// intermediate partial frames. Coalescing at the gateway makes every DEC 2026 frame atomic.
const SYNC_BEGIN_BUF = Buffer.from('\x1b[?2026h');
const SYNC_END_BUF = Buffer.from('\x1b[?2026l');
const CLEAR_SCREEN_BUF = Buffer.from('\x1b[2J');
const CLEAR_SCROLLBACK_BUF = Buffer.from('\x1b[3J');
const MAX_SYNC_FRAME_BYTES = 512 * 1024;
const MAX_SYNC_FRAME_MS = 120;

/** @xterm/headless's Terminal, loaded once; null when the module is not there. */
let headlessTerminal;
async function loadHeadless() {
  if (headlessTerminal === undefined) {
    try {
      const m = await import('@xterm/headless');
      headlessTerminal = m.Terminal || m.default?.Terminal || null;
    } catch (_) {
      headlessTerminal = null;
    }
  }
  return headlessTerminal;
}

/** One cell's style as one SGR sequence, from a reset: what swarmbox-tabs redact-styled reads back. */
export function cellSgr(cell) {
  const p = [0];
  if (cell.isBold()) p.push(1);
  if (cell.isDim()) p.push(2);
  if (cell.isItalic()) p.push(3);
  if (cell.isUnderline()) p.push(4);
  if (cell.isInverse()) p.push(7);
  for (const [rgb, palette, color, base] of [
    [cell.isFgRGB(), cell.isFgPalette(), cell.getFgColor(), 38],
    [cell.isBgRGB(), cell.isBgPalette(), cell.getBgColor(), 48],
  ]) {
    if (rgb) p.push(base, 2, (color >> 16) & 255, (color >> 8) & 255, color & 255);
    else if (palette) p.push(base, 5, color);
  }
  return `\x1b[${p.join(';')}m`;
}

export function createSyncOutputCoalescer(onEmit, opts = {}) {
  const maxMs = Number(opts.maxMs) || MAX_SYNC_FRAME_MS;
  const maxBytes = Number(opts.maxBytes) || MAX_SYNC_FRAME_BYTES;
  let inSync = false;
  let chunks = [];
  let totalBytes = 0;
  let timer = null;

  const flush = () => {
    if (timer) { clearTimeout(timer); timer = null; }
    inSync = false;
    if (!chunks.length) return;
    const merged = chunks.length === 1 ? chunks[0] : Buffer.concat(chunks, totalBytes);
    chunks = [];
    totalBytes = 0;
    onEmit(merged);
  };

  // Hold only the frame still open: a chunk that closes one frame and opens the next (a TUI that draws a frame per key or per
  // spinner tick, read mid-frame) sends what is complete at once and holds the rest. Holding the whole chunk until one ends closed
  // held every frame up to maxMs and then sent half of the next one: typing stuttered and flickered (measured with an agent that does).
  const push = (rawBuf) => {
    const buf = Buffer.isBuffer(rawBuf) ? rawBuf : Buffer.from(rawBuf);
    if (!buf.length) return;
    const lastBegin = buf.lastIndexOf(SYNC_BEGIN_BUF);
    const lastEnd = buf.lastIndexOf(SYNC_END_BUF);

    if (lastBegin !== -1 && lastBegin > lastEnd) {
      // A frame opens in this chunk and does not close in it: what comes before it goes now, the frame waits for its end.
      // Copied before buffering so deferred chunks never pin a larger stdout slab until \x1b[?2026l arrives.
      if (lastBegin > 0) {
        chunks.push(buf.subarray(0, lastBegin));
        totalBytes += lastBegin;
      }
      flush();
      inSync = true;
      const open = Buffer.from(buf.subarray(lastBegin));
      chunks = [open];
      totalBytes = open.length;
      timer = setTimeout(flush, maxMs);
      if (timer.unref) timer.unref();
      if (totalBytes >= maxBytes) flush();
      return;
    }

    if (!inSync) {
      // Complete or non-synchronized chunk: pass straight through with 0ms latency
      onEmit(buf);
      return;
    }

    chunks.push(Buffer.from(buf));
    totalBytes += buf.length;
    if (lastEnd !== -1 || totalBytes >= maxBytes) {
      flush();
    }
  };

  const reset = () => {
    if (timer) { clearTimeout(timer); timer = null; }
    inSync = false;
    chunks = [];
    totalBytes = 0;
  };

  return {
    push,
    flush,
    reset,
    isBuffering: () => inSync,
  };
}

// The modes a program set in its PTY stream, which say it is a full-screen TUI (docs/addons.md, "Agent addons"): the alternate screen
// (DECSET 47, 1047, 1049) and mouse reporting (9, 1000, 1001, 1002, 1003; 1005/1006/1015 only pick an encoding). A full reset (ESC c)
// clears both. A sequence split across two chunks is completed with the next one. The gateway feeds every chunk of a terminal to
// its tracker, the hydration replay included.
const MODE_SEQ_RE = /\x1b\[\?([0-9;]*)([hl])|\x1bc/g;
const ALT_MODES = new Set([47, 1047, 1049]);
const MOUSE_MODES = new Set([9, 1000, 1001, 1002, 1003]);

export function createTermModeTracker() {
  let alt = false;
  const mouse = new Set();
  let tail = '';
  return {
    push(chunk) {
      const s = tail + (Buffer.isBuffer(chunk) ? chunk.toString('latin1') : String(chunk || ''));
      tail = '';
      MODE_SEQ_RE.lastIndex = 0;
      let m;
      while ((m = MODE_SEQ_RE.exec(s))) {
        if (m[0] === '\x1bc') { alt = false; mouse.clear(); continue; }
        const on = m[2] === 'h';
        for (const p of m[1].split(';')) {
          const n = Number(p);
          if (ALT_MODES.has(n)) alt = on;
          else if (MOUSE_MODES.has(n)) { if (on) mouse.add(n); else mouse.delete(n); }
        }
      }
      // an escape sequence cut at the end of the chunk: keep it for the next one
      const esc = s.lastIndexOf('\x1b');
      if (esc !== -1 && s.length - esc < 32 && /^\x1b(?:\[\??[0-9;]*)?$/.test(s.slice(esc))) tail = s.slice(esc);
    },
    state() {
      return { alt, mouse: mouse.size > 0 };
    },
  };
}

// The timings of a plain terminal (a shell, a command printing lines): short masks, nothing to wait for.
const PLAIN_TIMINGS = Object.freeze({
  resize_quiet_ms: 110, resize_cap_ms: 350, resize_client_fallback_ms: 600, hydrate_flush_ms: 75, hydrate_initial_ms: 110,
  hydrate_cap_ms: 350, settle_ms: 85,
});

// isTuiTerminal(term, modes): a full-screen program by the terminal's own signals: the alternate screen or mouse reporting in its
// stream, or a status it reports with OSC 7501 (the coding agents). Never by its name or a label.
export function isTuiTerminal(term, modes) {
  if (modes && (modes.alt || modes.mouse)) return true;
  const app = term && term.status && term.status.app;
  return typeof app === 'string' && app.trim() !== '';
}

// tuiTimings(term): the core's TUI profile, with the TERM_* keys of the agent the terminal runs (its agent.conf) over it.
export function tuiTimings(term) {
  const id = detectTerminalAgent(term);
  const a = id ? getAgent(id) : null;
  return a ? a.term : TERM_DEFAULTS;
}

const PROMPT_ENTER_GAP_MS = 150;
// How long the size of a PTY whose owner's socket closed waits for that owner to come back before another window takes it.
const HANDOFF_GRACE_MS = 2500;

// Backpressure: when a browser socket holds more than this unsent (a slow phone), its hc stream gets no more credit until the socket
// drains below half, checked every WS_DRAIN_POLL_MS. Each socket has its own stream, so one slow reader never slows another.
// History lines a Studio attach asks herdr-core for: the page's scrollback setting (?history=), at most the largest one it
// offers. Without it hc-client's default replayed 500 lines, so every reconnect (a phone waking, a reload) cut the scrollback
// to 500 lines whatever the setting said.
export const PTY_HISTORY_DEFAULT = 3000;
export const PTY_HISTORY_MAX = 10000;
export function clampHistory(h) {
  const n = Math.floor(Number(h));
  if (h === null || h === undefined || h === '' || !Number.isFinite(n)) return PTY_HISTORY_DEFAULT;
  return Math.max(0, Math.min(PTY_HISTORY_MAX, n));
}

export const WS_HIGH_WATER_BYTES = 2 * 1024 * 1024;
const WS_DRAIN_POLL_MS = 50;
// Input a socket sends while its attach is in flight is replayed after it, up to the page's own cap (terminal.js pendingInput).
const ATTACH_INPUT_MAX = 64;

/**
 * One line of a headless xterm buffer as text with SGR sequences only (colours, bold, dim, italic, underline, reverse; no
 * cursor move). With `trim`, the default-style spaces at its end are dropped and it ends reset.
 */
export function sgrLine(line, cell, { trim = false } = {}) {
  let row = '';
  let last = '\x1b[0m';
  let keep = 0; // the length of `row` up to its last cell that shows something
  let keepSgr = last; // the style in force there
  if (line) {
    for (let x = 0; x < line.length; x++) {
      line.getCell(x, cell);
      if (cell.getWidth() === 0) continue;
      let ch = cell.getChars() || ' ';
      if (cell.isInvisible() || ch.charCodeAt(0) < 0x20) ch = ' ';
      const sgr = cellSgr(cell);
      if (sgr !== last) {
        row += sgr;
        last = sgr;
      }
      row += ch;
      if (ch !== ' ' || sgr !== '\x1b[0m') {
        keep = row.length;
        keepSgr = sgr;
      }
    }
  }
  if (!trim) return row;
  row = row.slice(0, keep);
  return keepSgr === '\x1b[0m' ? row : `${row}\x1b[0m`;
}

/**
 * A headless xterm as one repaint for a fresh terminal of its size: the normal buffer's history and screen, then (a
 * full-screen program on) the alternate screen, then the cursor where it is. What the app's live terminal starts from.
 */
export function replayOf(xterm) {
  const normal = xterm.buffer.normal;
  const active = xterm.buffer.active;
  const cell = normal.getNullCell();
  const rowsOf = (buf, from, to) => {
    const out = [];
    for (let y = from; y < to; y++) out.push(sgrLine(buf.getLine(y), cell, { trim: true }));
    return out.join('\r\n');
  };
  let text = `\x1b[0m${rowsOf(normal, 0, normal.baseY + xterm.rows)}`;
  const alt = active.type === 'alternate';
  if (alt) text += `\x1b[?1049h\x1b[H\x1b[2J${rowsOf(active, 0, xterm.rows)}`;
  text += `\x1b[0m\x1b[${active.cursorY + 1};${active.cursorX + 1}H`;
  return { text, alt };
}

// recordPrompt(termId, text, src): keeps a prompt the user sent to an agent tab (session-hub.mjs); the page sends what was typed in a
// terminal as {type: 'prompt', text} on its socket, and typePrompt records the prompt of a Studio button.
export function createPtyBridge({ hc, eventClients, writeActiveTab, sizeLog = () => {}, recordPrompt = () => false }) {
  // Per-terminal viewport ownership + global last-active client tracking so only the last
  // channel with real user activity (keyboard/pointer/wheel/explicit tab action) sizes the PTY.
  const ptyRooms = new Map();
  let lastActiveClientId = null;

  function hasLiveClientWithId(cid) {
    if (!cid) return false;
    for (const ws of eventClients) {
      if (ws && ws._clientId === cid && ws.readyState === 1) return true;
    }
    for (const room of ptyRooms.values()) {
      for (const c of room.clients) {
        if (c && c.clientId === cid && c.ws && c.ws.readyState === 1) return true;
      }
    }
    return false;
  }

  // The size log (size-log.mjs): every change of a PTY's size or owner, said once, with who made it and why.
  let connSeq = 0;
  const sz = (c, r) => (c > 0 && r > 0 ? `${c}x${r}` : '?');
  function noteRoom(room, rec, reason) {
    const size = sz(room.ptyCols, room.ptyRows);
    const owner = room.owner ? room.owner.tag : '-';
    const termId = rec ? rec.termId : room.termId;
    if (size !== room.loggedSize && room.ptyCols > 0) {
      sizeLog('size', { term: termId, from: room.loggedSize || '?', to: size, by: rec ? rec.tag : 'hc', reason, owner, clients: room.clients.size });
      room.loggedSize = size;
    }
    if (owner !== room.loggedOwner) {
      if (room.loggedOwner !== undefined) sizeLog('owner', { term: termId, from: room.loggedOwner, to: owner, reason, size });
      room.loggedOwner = owner;
    }
  }

  // this page's tab becomes the box's active one, by a person's act there
  function nameActive(rec, reason) {
    writeActiveTab(rec.termId, { by: rec.clientId || 'studio', client: rec.tag, reason });
  }

  function clampCols(c) {
    return Math.max(20, Math.min(400, Number(c) || 100));
  }
  function clampRows(r) {
    return Math.max(6, Math.min(200, Number(r) || 30));
  }
  function getPtyRoom(termId) {
    let room = ptyRooms.get(termId);
    if (!room) {
      room = { termId, clients: new Set(), owner: null, ptyCols: 0, ptyRows: 0 };
      ptyRooms.set(termId, room);
    }
    return room;
  }
  function getCurrentPtySize(termId, fallbackCols, fallbackRows) {
    const room = ptyRooms.get(termId);
    if (room && room.owner && room.owner.streamCols > 0 && room.owner.streamRows > 0) {
      return { cols: room.owner.streamCols, rows: room.owner.streamRows };
    }
    if (room && room.ptyCols > 0 && room.ptyRows > 0) {
      return { cols: room.ptyCols, rows: room.ptyRows };
    }
    const t = hc.terminals.get(termId);
    if (t && Number(t.cols) > 0 && Number(t.rows) > 0) {
      return { cols: clampCols(t.cols), rows: clampRows(t.rows) };
    }
    return { cols: clampCols(fallbackCols), rows: clampRows(fallbackRows) };
  }
  // herdr-core sizes a PTY from its attached streams: an attach or a resize frame applies that stream's size,
  // and so does focus(true) (it re-applies the size that stream last sent), closing a stream applies a remaining
  // one's, and so does ANY write on a stream that is not focus(false): a key, but also a mouse or focus report or
  // the reply to a query that a page's xterm sends on its own (measured with hc 0.1.21). So a stream left at
  // another size than the PTY (a window that joined at another size, or owned the PTY before another device took
  // it) resized the PTY behind the gateway's back as soon as its page reported a mouse move: the program redrew for
  // that size, and again for the owner's at its next key, unmasked (the agents that turn on mouse and focus reporting
  // flickered and re-framed; the size log showed 127x28 <-> 200x120 every few seconds). Every stream of
  // a room is kept at the PTY's size (alignRoomStreams): those writes, focuses and closes change nothing, and the
  // size changes only where the gateway decides it (a claiming attach, a resize, a claim, a hand-off).
  function sendStreamSize(rec) {
    if (!rec.stream) return;
    rec.stream.resize(rec.wantCols, rec.wantRows);
    rec.streamCols = rec.wantCols;
    rec.streamRows = rec.wantRows;
    const room = ptyRooms.get(rec.termId);
    if (room) {
      room.ptyCols = rec.wantCols;
      room.ptyRows = rec.wantRows;
      alignRoomStreams(room, rec.wantCols, rec.wantRows);
    }
    const t = hc.terminals.get(rec.termId);
    if (t) {
      t.cols = rec.wantCols;
      t.rows = rec.wantRows;
    }
  }
  // The other streams of the room told hc the PTY's size: same size, so hc changes nothing now, and nothing later.
  function alignRoomStreams(room, cols, rows) {
    for (const peer of room.clients) {
      if (!peer.stream || (peer.streamCols === cols && peer.streamRows === rows)) continue;
      peer.stream.resize(cols, rows);
      peer.streamCols = cols;
      peer.streamRows = rows;
    }
  }
  // The owner went (its window closed, the phone gave its hold back): the PTY takes the size of the window that shows
  // this terminal and was active last, masked, and that window owns it. hc would apply a remaining stream's size by
  // itself, but every stream has the PTY's size (alignRoomStreams), so nothing moves unless the gateway moves it.
  function handOff(room, reason) {
    let next = null;
    for (const c of room.clients) {
      if (c.ws && c.ws.readyState === 1 && c.stream && c.focused && (!next || (c.lastActiveMs || 0) > (next.lastActiveMs || 0))) next = c;
    }
    if (!next || (next.wantCols === room.ptyCols && next.wantRows === room.ptyRows)) return;
    if (typeof next.onPeerResize === 'function') next.onPeerResize();
    claimPtyOwnership(room, next, { reason });
    next.stream.focus(true);
  }
  // An owner's socket that closed may be a drop it comes back from (a phone on a poor link reconnects in well under this):
  // the hand-off waits, and a claim meanwhile (the reconnect of the active device) makes it moot. Until then nothing moves.
  function handOffLater(room) {
    if (room.handOffTimer) clearTimeout(room.handOffTimer);
    room.handOffTimer = setTimeout(() => {
      room.handOffTimer = null;
      if (!room.owner && ptyRooms.get(room.termId) === room) handOff(room, 'handoff');
    }, HANDOFF_GRACE_MS);
    if (room.handOffTimer.unref) room.handOffTimer.unref();
  }
  // A PTY resize redraws the program for EVERY client attached to it, not only the one that asked: mask the
  // redraw on the others too, so a second window or device never paints the reflow without the loader.
  function maskRoomPeers(room, rec) {
    for (const peer of room.clients) {
      if (peer !== rec && typeof peer.onPeerResize === 'function') peer.onPeerResize();
    }
  }
  // The modes each terminal's program set (createTermModeTracker), fed by the attach streams of this gateway.
  const termModes = new Map();
  function modesOf(termId) {
    let tr = termModes.get(termId);
    if (!tr) { tr = createTermModeTracker(); termModes.set(termId, tr); }
    return tr;
  }
  // a terminal's modes go with the terminal: when nobody here is attached to it and hc no longer has it
  function pruneModes(termId) {
    if (!ptyRooms.has(termId) && !hc.terminals.has(termId)) termModes.delete(termId);
  }
  function isTuiTerm(termId) {
    const tr = termModes.get(termId);
    return isTuiTerminal(hc.terminals.get(termId), tr ? tr.state() : null);
  }
  function claimPtyOwnership(room, rec, opts = {}) {
    const changed = claimPtyOwnershipQuiet(room, rec, opts);
    noteRoom(room, rec, opts.reason || 'claim');
    return changed;
  }
  function claimPtyOwnershipQuiet(room, rec, opts) {
    if (opts.cols && opts.rows) {
      rec.wantCols = clampCols(opts.cols);
      rec.wantRows = clampRows(opts.rows);
    }
    const cur = getCurrentPtySize(rec.termId, room.ptyCols || rec.wantCols, room.ptyRows || rec.wantRows);
    room.owner = rec;
    if (rec.clientId) lastActiveClientId = rec.clientId;
    rec.lastActiveMs = Date.now();
    if (opts.syncSize === false || !rec.stream) return false;
    if (cur.cols !== rec.wantCols || cur.rows !== rec.wantRows) {
      room.ptyCols = rec.wantCols;
      room.ptyRows = rec.wantRows;
      maskRoomPeers(room, rec);
      sendStreamSize(rec);
      return true;
    }
    // The PTY already has this size (another stream set it): still refresh this stream's size in hc,
    // which changes nothing now (same size, no SIGWINCH) but keeps a later focus(true) from going stale.
    if (rec.streamCols !== rec.wantCols || rec.streamRows !== rec.wantRows) sendStreamSize(rec);
    room.ptyCols = cur.cols;
    room.ptyRows = cur.rows;
    return false;
  }

  // A button of the Studio (Ask to commit, Resolve, Commit main, a verify hand-off) types its prompt straight into the
  // agent's PTY through an attach stream, not with hc's terminal.send: that one holds a delivery while a person was
  // active in the terminal (about 3 s after a mouse report, which xterm emits as the pointer crosses the terminal on its
  // way to the button, and up to `draft_wait`, 60 s, with text in the input box). The click is the person, so it must
  // not wait. The text goes first and the Enter as its own write after a pause: text and Enter in one burst reach a TUI
  // as a paste and the Enter becomes a line break (docs/addons.md, "Typing into a tab": 50 ms was the smallest passing pause, 150 ms chosen).
  async function typePrompt(termId, text) {
    recordPrompt(termId, text, 'studio');
    const room = ptyRooms.get(termId);
    const live = room ? [room.owner, ...room.clients].find((c) => c && c.stream) : null;
    let own = null;
    try {
      if (!live) {
        // No browser is on this terminal: attach at its current size (an attach applies its size in herdr-core).
        const size = getCurrentPtySize(termId, 100, 30);
        own = await hc.attach(termId, size.cols, size.rows, {}, 0);
      }
    } catch (_) {
      own = null;
    }
    const stream = live ? live.stream : own;
    if (!stream) {
      // Attach failed: the queued delivery of hc is still better than nothing.
      return hc.call('terminal.send', { terminal: termId, text, force: true });
    }
    try {
      stream.write(Buffer.from(text, 'utf8'));
      await new Promise((r) => setTimeout(r, PROMPT_ENTER_GAP_MS));
      stream.write(Buffer.from('\r'));
    } finally {
      if (own) setTimeout(() => own.close(), 300);
    }
    return { ok: true, typed: true };
  }

  // The app's full-screen terminal (mobile /m/v1 PUT /agents/{id}/size): a device with no socket that owns the PTY
  // like a Studio window typed in. Its own attach stream carries its size to herdr-core (focused: the size applied);
  // held for SIZE_HOLD_MS, renewed by the next hold, given back by releaseSize (or the hold running out): the stream
  // closes and herdr-core applies a remaining one's size. A Studio window joins at the phone's size until typed in.
  const SIZE_HOLD_MS = 60_000;
  const holders = new Map(); // `${termId}\n${holder}` -> rec
  // What the held stream paints goes into a headless xterm of the PTY's size (and HELD_HISTORY lines above it): the
  // app's screen in colour (heldScreen). None when @xterm/headless is not there: the app reads the plain screen.
  const HELD_HISTORY = 200;
  async function holdSize(termId, holder, cols, rows, { holdMs = SIZE_HOLD_MS } = {}) {
    const id = `${termId}\n${holder}`;
    const room = getPtyRoom(termId);
    let rec = holders.get(id);
    if (!rec) {
      rec = { ws: null, clientId: null, holder, tag: holder, termId, wantCols: clampCols(cols), wantRows: clampRows(rows), stream: null,
        focused: true, lastActiveMs: Date.now(), timer: null };
      sizeLog('hold', { term: termId, client: holder, want: sz(rec.wantCols, rec.wantRows), pty: sz(room.ptyCols, room.ptyRows), clients: room.clients.size + 1 });
      holders.set(id, rec);
      room.clients.add(rec);
      try {
        const before = getCurrentPtySize(termId, rec.wantCols, rec.wantRows);
        if (before.cols !== rec.wantCols || before.rows !== rec.wantRows) maskRoomPeers(room, rec);
        const Term = await loadHeadless();
        if (Term) rec.xterm = new Term({ cols: rec.wantCols, rows: rec.wantRows, scrollback: HELD_HISTORY, allowProposedApi: true });
        const onData = (buf) => {
          if (rec.xterm) {
            rec.xterm.write(buf);
            rec.painted = true;
          }
          for (const w of watchersOf(id)) {
            if (w.live) w.onData(buf);
            else if (w.pending) w.pending.push(buf);
          }
        };
        rec.stream = await hc.attach(termId, rec.wantCols, rec.wantRows, { onData }, rec.xterm ? HELD_HISTORY : 0);
      } catch (err) {
        disposeHeadless(rec);
        holders.delete(id);
        room.clients.delete(rec);
        if (room.clients.size === 0) ptyRooms.delete(termId);
        sizeLog('hold-failed', { term: termId, client: holder, error: err && err.message });
        throw err;
      }
      if (holders.get(id) !== rec) { // released while attaching
        disposeHeadless(rec);
        rec.stream.close();
        return { cols: rec.wantCols, rows: rec.wantRows };
      }
      rec.streamCols = rec.wantCols;
      rec.streamRows = rec.wantRows;
      for (const w of watchersOf(id)) startWatcher(rec, room, w);
    }
    const wasOwner = room.owner === rec;
    claimPtyOwnership(room, rec, { cols, rows, reason: 'mobile-hold' });
    if (!wasOwner && rec.stream) rec.stream.focus(true);
    fitHeadless(rec, room);
    if (rec.timer) clearTimeout(rec.timer);
    rec.timer = setTimeout(() => releaseSize(termId, holder, 'expired'), holdMs);
    if (rec.timer.unref) rec.timer.unref();
    return { cols: room.ptyCols || rec.wantCols, rows: room.ptyRows || rec.wantRows };
  }
  function releaseSize(termId, holder, why = 'released') {
    const id = `${termId}\n${holder}`;
    const rec = holders.get(id);
    if (!rec) return false;
    sizeLog('release', { term: termId, client: holder, why });
    holders.delete(id);
    if (rec.timer) clearTimeout(rec.timer);
    const room = ptyRooms.get(termId);
    if (room) {
      room.clients.delete(rec);
      const wasOwner = room.owner === rec;
      if (wasOwner) room.owner = null;
      if (room.clients.size === 0) ptyRooms.delete(termId);
      else if (wasOwner) handOff(room, 'release');
      noteRoom(room, rec, 'release');
    }
    if (rec.stream) {
      rec.stream.close();
      rec.stream = null;
    }
    disposeHeadless(rec);
    // its watchers wait for the next hold, which starts them again with a replay
    for (const w of watchersOf(id)) {
      w.live = false;
      w.pending = null;
    }
    return true;
  }

  function fitHeadless(rec, room) {
    const cols = room.ptyCols || rec.wantCols;
    const rows = room.ptyRows || rec.wantRows;
    if (rec.xterm && (rec.xterm.cols !== cols || rec.xterm.rows !== rows)) {
      try { rec.xterm.resize(cols, rows); } catch (_) {}
    }
    if (rec.holder && (rec.shownCols !== cols || rec.shownRows !== rows)) {
      rec.shownCols = cols;
      rec.shownRows = rows;
      for (const w of watchersOf(`${rec.termId}\n${rec.holder}`)) if (w.live) w.onSize(cols, rows);
    }
  }

  // The app's live terminal (mobile WS /m/v1/agents/{id}/terminal/ws, m-v1 1.13): a watcher of what a holder's stream
  // paints. It attaches nothing (the hold's stream is the one), so it never sizes the PTY; each hold starts it with a
  // replay (the headless xterm's history and screen as one repaint) and then the live bytes, in order.
  const watchers = new Map(); // `${termId}\n${holder}` -> Set of { onReplay, onData, onSize, live, pending }
  function watchersOf(id) {
    return watchers.get(id) || [];
  }
  function startWatcher(rec, room, w) {
    if (w.live || w.pending) return;
    const cols = room.ptyCols || rec.wantCols;
    const rows = room.ptyRows || rec.wantRows;
    rec.shownCols = cols;
    rec.shownRows = rows;
    if (!rec.xterm) { // no picture of the tab here: the live bytes alone
      w.live = true;
      w.onReplay({ cols, rows, alt: false, bytes: null });
      return;
    }
    // What the stream gave before now is in the replay once the headless xterm has parsed it (its write callback); what
    // it gives meanwhile waits in `pending` and follows the replay.
    w.pending = [];
    const xterm = rec.xterm;
    xterm.write('', () => {
      if (!w.pending || rec.xterm !== xterm) return; // released or unwatched meanwhile
      const pending = w.pending;
      w.pending = null;
      w.live = true;
      const r = replayOf(xterm);
      w.onReplay({ cols: xterm.cols, rows: xterm.rows, alt: r.alt, bytes: Buffer.from(r.text, 'utf8') });
      for (const buf of pending) w.onData(buf);
    });
  }
  /**
   * Watches what `holder`'s stream of the tab paints: `onReplay({cols, rows, alt, bytes})` at each hold (bytes: the
   * repaint, or null when there is no picture of the tab here), then `onData(buf)` live, `onSize(cols, rows)` when the
   * PTY takes another size. Quiet while the holder holds nothing. Returns the function that stops it.
   */
  function watchHeld(termId, holder, { onReplay, onData, onSize }) {
    const id = `${termId}\n${holder}`;
    const w = { onReplay, onData, onSize, live: false, pending: null };
    let set = watchers.get(id);
    if (!set) watchers.set(id, (set = new Set()));
    set.add(w);
    const rec = holders.get(id);
    const room = ptyRooms.get(termId);
    if (rec && rec.stream && room) startWatcher(rec, room, w);
    return () => {
      w.live = false;
      w.pending = null;
      set.delete(w);
      if (set.size === 0 && watchers.get(id) === set) watchers.delete(id);
    };
  }

  function disposeHeadless(rec) {
    if (!rec.xterm) return;
    try { rec.xterm.dispose(); } catch (_) {}
    rec.xterm = null;
  }

  /**
   * The screen `holder` holds (holdSize), as its stream painted it: the last `n` lines down to the screen's foot, as text
   * with SGR sequences only (colours, bold, dim, italic, underline, reverse; no cursor move), for swarmbox-tabs
   * redact-styled. Null when it holds no stream of the tab, or nothing was painted yet (the app reads the plain screen).
   */
  function heldScreen(termId, holder, n = 80) {
    const rec = holders.get(`${termId}\n${holder}`);
    if (!rec || !rec.xterm || !rec.painted) return null;
    const buf = rec.xterm.buffer.active;
    const end = buf.baseY + rec.xterm.rows;
    const cell = buf.getNullCell();
    const out = [];
    for (let y = Math.max(0, end - n); y < end; y++) out.push(sgrLine(buf.getLine(y), cell));
    return { text: out.join('\n'), alt: buf.type === 'alternate' };
  }

  function onSizeEvent(event) {
    if (event && event.type === 'size' && event.terminal && event.data) {
      const room = ptyRooms.get(event.terminal);
      if (room) {
        if (Number(event.data.cols) > 0) room.ptyCols = clampCols(event.data.cols);
        if (Number(event.data.rows) > 0) room.ptyRows = clampRows(event.data.rows);
        for (const rec of room.clients) if (rec.xterm) fitHeadless(rec, room);
        noteRoom(room, null, 'hc');
      }
    }
    if (event && event.type === 'removed' && event.terminal) pruneModes(event.terminal);
  }

  async function handlePtyConnection(ws, url, req = null) {
    const termId = decodeURIComponent(url.pathname.slice('/ws/pty/'.length));
    // A page loaded before the Chat was there takes a chat for a terminal, and tries again without end: refused before it can name it the
    // box's active tab, which pulled every other page to it. `closed`: that page's own word for a terminal not to try again.
    if (hc.chats && hc.chats.get(termId)) {
      ws.send(JSON.stringify({ type: 'closed', reason: 'chat' }));
      ws.close();
      return;
    }
    const cols = clampCols(url.searchParams.get('cols') || 100);
    const rows = clampRows(url.searchParams.get('rows') || 30);
    const history = clampHistory(url.searchParams.get('history'));
    const clientId = (url.searchParams.get('clientId') || '').slice(0, 64) || null;
    const isReconnect = url.searchParams.get('reconnect') === '1';
    const isPassiveAttach = isReconnect || url.searchParams.get('focused') === '0';
    const modes = modesOf(termId);
    // TUI-ness is decided by the terminal's signals as they arrive (the replay of the attach carries the modes the program set)
    const tuiNow = () => isTuiTerm(termId);
    const timingsNow = () => (tuiNow() ? tuiTimings(hc.terminals.get(termId)) : PLAIN_TIMINGS);

    const room = getPtyRoom(termId);
    connSeq += 1;
    const clientRec = {
      ws,
      clientId,
      tag: `${clientId ? clientId.slice(0, 8) : 'anon'}#${connSeq}`,
      termId,
      wantCols: cols,
      wantRows: rows,
      stream: null,
      focused: !isPassiveAttach,
      lastActiveMs: isPassiveAttach ? 0 : Date.now(),
    };
    room.clients.add(clientRec);
    const hasOtherOwner = Boolean(room.owner && room.owner !== clientRec && room.clients.has(room.owner));
    const sameActiveChannel = Boolean(clientId && lastActiveClientId && clientId === lastActiveClientId);
    const otherActiveChannel = Boolean(lastActiveClientId && clientId !== lastActiveClientId && hasLiveClientWithId(lastActiveClientId));
    const claimOnAttach = !isPassiveAttach
      || (isReconnect && sameActiveChannel)
      || (!hasOtherOwner && !otherActiveChannel);
    // The size the PTY has right now. The owner's stream is exact (this gateway set it); hc's cached
    // size can lag a resize by a refresh, and attaching at a stale size would resize the PTY itself.
    const ownerRec = hasOtherOwner ? room.owner : null;
    const ptyNow = ownerRec && ownerRec.streamCols
      ? { cols: ownerRec.streamCols, rows: ownerRec.streamRows }
      : getCurrentPtySize(termId, cols, rows);
    let attachCols = cols;
    let attachRows = rows;
    if (claimOnAttach) {
      room.owner = clientRec;
      if (clientId) lastActiveClientId = clientId;
      room.ptyCols = cols;
      room.ptyRows = rows;
      // A background pane (focused=0) or a reconnect may size a room nobody owns, as after a server restart when every cached pane
      // reattaches, but it never names itself the active tab: nobody chose it, and the other pages would follow it
      if (!isPassiveAttach) nameActive(clientRec, 'attach');
    } else {
      // A passive attach (a background window, a reconnect) must never change the PTY: join at its current size.
      attachCols = ptyNow.cols;
      attachRows = ptyNow.rows;
    }
    // In herdr-core an attach applies its size: when that changes the PTY, the program redraws for every
    // client. Mask it for the others now, and for this one right after its hydration (the SIGWINCH redraw
    // of a TUI tends to land after the replay that hydration releases).
    const attachResizesPty = clampCols(attachCols) !== ptyNow.cols || clampRows(attachRows) !== ptyNow.rows;
    const origin = clientOrigin(req);
    sizeLog('attach', {
      term: termId, client: clientRec.tag, mode: isReconnect ? 'reconnect' : isPassiveAttach ? 'passive' : 'active',
      want: sz(cols, rows), pty: `${sz(ptyNow.cols, ptyNow.rows)}->${sz(clampCols(attachCols), clampRows(attachRows))}`,
      claim: claimOnAttach ? 'yes' : 'no', owner: hasOtherOwner ? room.owner.tag : '-', clients: room.clients.size,
      view: (url.searchParams.get('view') || '').slice(0, 40), via: origin.via, ip: origin.ip, ua: origin.ua,
    });
    if (attachResizesPty) maskRoomPeers(room, clientRec);
    if (typeof hc.refreshTerminals === 'function') hc.refreshTerminals();

    let stream = null;
    let hydrating = true;
    const attachStartMs = Date.now();
    let initLastChunkMs = 0;
    let initPostReplayBytes = 0;
    let initSawPostReplay = false;
    let initChunks = [];
    let hydrateCapIsTui = false;
    let flushTimer = null;
    let capTimer = null;
    let resizing = false;
    let resizeSeq = 0;
    let resizeBytes = 0;
    let resizeIsTui = false;
    let resizeTimings = PLAIN_TIMINGS;
    let lastResizeAtMs = 0;
    let lateRedrawCaught = false;
    let resizeChunks = [];
    let resizeQuietTimer = null;
    let resizeCapTimer = null;
    const syncCoalescer = createSyncOutputCoalescer((frame) => {
      if (ws.readyState !== 1) return;
      ws.send(frame);
      checkPressure();
    });

    // Registered before the attach: a socket that closes while hc.attach is in flight leaves no client (and no owner) behind, and
    // its stream is closed as soon as it arrives.
    let closed = false;
    let queued = [];
    let queueRefused = false;
    let paused = false;
    let drainTimer = null;
    const checkPressure = () => {
      if (paused || closed || !stream || typeof stream.pause !== 'function') return;
      if (!(ws.bufferedAmount > WS_HIGH_WATER_BYTES)) return;
      paused = true;
      stream.pause();
      sizeLog('backpressure', { term: termId, client: clientRec.tag, buffered: ws.bufferedAmount });
      drainTimer = setInterval(() => {
        if (closed || ws.readyState !== 1) return;
        if (ws.bufferedAmount < WS_HIGH_WATER_BYTES / 2) {
          clearInterval(drainTimer);
          drainTimer = null;
          paused = false;
          if (stream) stream.resume();
        }
      }, WS_DRAIN_POLL_MS);
      if (drainTimer.unref) drainTimer.unref();
    };
    ws.on('message', (data, isBinary) => {
      if (closed) return;
      // the page asks whether this socket is alive (public/app/terminal.js probeTerminal): at once, also while attaching
      if (!isBinary && data.length < 64 && String(data) === '{"type":"ping"}') {
        if (ws.readyState === 1) ws.send('{"type":"pong"}');
        return;
      }
      if (stream) {
        onMessage(data, isBinary);
        return;
      }
      if (queued.length < ATTACH_INPUT_MAX) {
        queued.push([data, isBinary]);
      } else if (!queueRefused) {
        queueRefused = true;
        if (ws.readyState === 1) ws.send(JSON.stringify({ type: 'error', message: 'input refused: the terminal is still attaching' }));
      }
    });
    ws.on('close', () => onClose());
    ws.on('error', () => onClose());

    const clearHydrationTimers = () => {
      if (flushTimer) { clearTimeout(flushTimer); flushTimer = null; }
      if (capTimer) { clearTimeout(capTimer); capTimer = null; }
    };

    const clearResizeTimers = () => {
      if (resizeQuietTimer) { clearTimeout(resizeQuietTimer); resizeQuietTimer = null; }
      if (resizeCapTimer) { clearTimeout(resizeCapTimer); resizeCapTimer = null; }
    };

    const startResizeMask = (seqVal, opts = {}) => {
      if (hydrating) return;
      syncCoalescer.flush();
      clearResizeTimers();
      resizing = true;
      if (opts.isLateRedraw) {
        lateRedrawCaught = true;
      } else {
        lastResizeAtMs = Date.now();
        lateRedrawCaught = false;
      }
      resizeSeq = Number(seqVal) || (resizeSeq + 1);
      resizeBytes = 0;
      resizeIsTui = tuiNow();
      resizeTimings = timingsNow();
      // A TUI re-lays out after SIGWINCH and may stream a long history (Antigravity: ~600-850 ms before its clear+redraw burst, up to
      // 2-3 s for the history): the profile's quiet window and cap (an agent may tune them in its agent.conf). A plain terminal
      // is released shortly after its burst.
      resizeQuietTimer = setTimeout(flushResize, resizeTimings.resize_quiet_ms);
      resizeCapTimer = setTimeout(flushResize, resizeTimings.resize_cap_ms);
    };
    // what the page needs to know of this terminal for its own resize fallback (it never guesses TUI-ness by a name)
    const tuiInfo = () => ({ tui: resizeIsTui || tuiNow(), fallback_ms: (resizeIsTui || tuiNow() ? timingsNow() : PLAIN_TIMINGS).resize_client_fallback_ms });

    const flushInitial = () => {
      if (!hydrating) return;
      hydrating = false;
      clearHydrationTimers();
      if (ws.readyState !== 1) {
        initChunks = [];
        return;
      }
      if (initChunks.length > 0) {
        const merged = initChunks.length === 1 ? initChunks[0] : Buffer.concat(initChunks);
        initChunks = [];
        ws.send(merged);
        checkPressure();
      }
      const isOwner = room.owner === clientRec;
      ws.send(JSON.stringify({
        type: 'hydrated',
        cols: room.ptyCols || clampCols(attachCols),
        rows: room.ptyRows || clampRows(attachRows),
        owner: isOwner,
        ...tuiInfo(),
      }));
      if (attachResizesPty && tuiNow()) {
        startResizeMask(0);
        ws.send(JSON.stringify({ type: 'resizing', seq: resizeSeq, owner: isOwner, ...tuiInfo() }));
      }
    };

    const flushResize = () => {
      if (!resizing) return;
      resizing = false;
      const doneSeq = resizeSeq;
      clearResizeTimers();
      if (ws.readyState !== 1) {
        resizeChunks = [];
        return;
      }
      if (resizeChunks.length > 0) {
        const merged = resizeChunks.length === 1 ? resizeChunks[0] : Buffer.concat(resizeChunks);
        resizeChunks = [];
        ws.send(merged);
        checkPressure();
      }
      ws.send(JSON.stringify({ type: 'resized', seq: doneSeq, cols: room.ptyCols || clientRec.streamCols || clientRec.wantCols, rows: room.ptyRows || clientRec.streamRows || clientRec.wantRows, owner: room.owner === clientRec }));
    };

    try {
      const attached = await hc.attach(termId, attachCols, attachRows, {
        onData: (buf) => {
          if (closed) return;
          modes.push(buf);
          if (hydrating) {
            const now = Date.now();
            initChunks.push(Buffer.from(buf));
            if (tuiNow()) {
              const tm = timingsNow();
              if (!hydrateCapIsTui) {
                // the replay showed a TUI: give the hydration the TUI cap, counted from the attach
                hydrateCapIsTui = true;
                if (capTimer) clearTimeout(capTimer);
                capTimer = setTimeout(flushInitial, Math.max(0, tm.hydrate_cap_ms - (now - attachStartMs)));
              }
              const elapsed = now - attachStartMs;
              const gap = initLastChunkMs > 0 ? now - initLastChunkMs : 0;
              // Distinguish the initial history replay from the post-attach SIGWINCH TUI redraw:
              // require an actual inter-burst pause (not just a large replay taking >65ms) and
              // substantial redraw bytes so a tiny spinner/status tick never ends hydration early.
              if (gap >= tm.hydrate_gap_ms || (elapsed >= 160 && gap >= 40)) {
                initPostReplayBytes += buf.length;
                if (initPostReplayBytes >= tm.hydrate_min_bytes) initSawPostReplay = true;
              }
              initLastChunkMs = now;
              if (flushTimer) clearTimeout(flushTimer);
              flushTimer = setTimeout(flushInitial, initSawPostReplay ? 160 : tm.hydrate_flush_ms);
            } else {
              initLastChunkMs = now;
              if (flushTimer) clearTimeout(flushTimer);
              flushTimer = setTimeout(flushInitial, PLAIN_TIMINGS.hydrate_flush_ms);
            }
            return;
          }
          if (!resizing && !lateRedrawCaught && lastResizeAtMs > 0 && (Date.now() - lastResizeAtMs) <= resizeTimings.late_redraw_ms) {
            // Catch at most ONE late full-screen/scrollback clear+redraw pass from heavy TUIs (e.g. Antigravity
            // re-rendering a long conversation >900ms after SIGWINCH) BEFORE the clear hits xterm.
            // Never reset lastResizeAtMs here so periodic TUI redraws cannot loop the loading mask.
            const hasFullClear = buf.includes(CLEAR_SCROLLBACK_BUF) || buf.includes(CLEAR_SCREEN_BUF);
            if (hasFullClear && (resizeIsTui || tuiNow())) {
              startResizeMask(0, { isLateRedraw: true });
              if (ws.readyState === 1) ws.send(JSON.stringify({ type: 'resizing', seq: resizeSeq, owner: room.owner === clientRec, ...tuiInfo() }));
            }
          }
          if (resizing) {
            resizeChunks.push(Buffer.from(buf));
            resizeBytes += buf.length;
            if (resizeQuietTimer) clearTimeout(resizeQuietTimer);
            // If the TUI opened a DEC 2026 synchronized frame that has not closed yet,
            // give it extra breathing room before declaring the redraw settled.
            const lb = buf.lastIndexOf(SYNC_BEGIN_BUF);
            const le = buf.lastIndexOf(SYNC_END_BUF);
            const openSync = lb !== -1 && lb > le;
            const quietMs = openSync
              ? 420
              : ((resizeIsTui && resizeBytes < 512) ? resizeTimings.settle_ms : (resizeIsTui ? 320 : PLAIN_TIMINGS.settle_ms));
            resizeQuietTimer = setTimeout(flushResize, quietMs);
            return;
          }
          syncCoalescer.push(buf);
        },
        onClose: (info) => {
          if (closed) return;
          flushInitial();
          flushResize();
          syncCoalescer.flush();
          if (ws.readyState === 1) {
            ws.send(JSON.stringify({ type: 'closed', info }));
            ws.close();
          }
        },
      }, history);
      if (closed) { // the socket went while attaching: its stream goes too
        attached.close();
        return;
      }
      stream = attached;
      clientRec.stream = stream;
      clientRec.streamCols = clampCols(attachCols);
      clientRec.streamRows = clampRows(attachRows);
      if (room.owner === clientRec) {
        // a claiming attach gave the PTY its size: the others' streams follow (alignRoomStreams)
        alignRoomStreams(room, clientRec.streamCols, clientRec.streamRows);
      } else if (room.ptyCols > 0 && room.ptyRows > 0 && (clientRec.streamCols !== room.ptyCols || clientRec.streamRows !== room.ptyRows)) {
        // the PTY took another size while this attach was in flight, and the attach gave it back the size it asked: the room's again
        maskRoomPeers(room, clientRec);
        stream.resize(room.ptyCols, room.ptyRows);
        clientRec.streamCols = room.ptyCols;
        clientRec.streamRows = room.ptyRows;
      }
      noteRoom(room, clientRec, 'attach');
      clientRec.onPeerResize = () => {
        if (hydrating || ws.readyState !== 1) return;
        startResizeMask(0);
        ws.send(JSON.stringify({ type: 'resizing', seq: resizeSeq, owner: false, ...tuiInfo() }));
      };
    } catch (err) {
      if (closed) return;
      sizeLog('attach-failed', { term: termId, client: clientRec.tag, error: err && err.message });
      clearHydrationTimers();
      clearResizeTimers();
      room.clients.delete(clientRec);
      if (room.owner === clientRec) room.owner = null;
      if (room.clients.size === 0 && ptyRooms.get(termId) === room) ptyRooms.delete(termId);
      pruneModes(termId);
      if (ws.readyState === 1) {
        ws.send(JSON.stringify({ type: 'error', message: err.message }));
        ws.close();
      }
      return;
    }

    // Coalesce initial replay + post-attach TUI SIGWINCH redraw into one atomic hydrated frame.
    if (hydrating) {
      const tui0 = tuiNow();
      hydrateCapIsTui = tui0;
      const tm0 = tui0 ? timingsNow() : PLAIN_TIMINGS;
      if (!flushTimer) flushTimer = setTimeout(flushInitial, tui0 ? tm0.hydrate_flush_ms : PLAIN_TIMINGS.hydrate_initial_ms);
      if (!capTimer) capTimer = setTimeout(flushInitial, tm0.hydrate_cap_ms);
    }

    // what was sent during the attach, in order
    const early = queued;
    queued = [];
    for (const [data, isBinary] of early) onMessage(data, isBinary);

    function onMessage(data, isBinary) {
      if (isBinary) {
        const buf = Buffer.from(data);
        if (!NON_TYPING_INPUT_RE.test(buf.toString('utf8'))) {
          if (room.owner !== clientRec) {
            claimPtyOwnership(room, clientRec, { reason: 'input' });
            nameActive(clientRec, 'input');
            stream.focus(true);
          } else {
            claimPtyOwnership(room, clientRec, { reason: 'input' });
          }
        }
        stream.write(buf);
        return;
      }
      const text = data.toString('utf8');
      if (text.startsWith('{')) {
        try {
          const msg = JSON.parse(text);
          if (msg.type === 'resize') {
            clientRec.wantCols = clampCols(msg.cols);
            clientRec.wantRows = clampRows(msg.rows);
            const canResize = !room.owner || room.owner === clientRec || Boolean(msg.claim);
            const view = typeof msg.view === 'string' ? msg.view.slice(0, 40) : '';
            if (!canResize) {
              // This client's window has another size than the PTY, which another client holds: said once per size it asks.
              const asked = sz(clientRec.wantCols, clientRec.wantRows);
              if (clientRec.loggedDenied !== asked) {
                clientRec.loggedDenied = asked;
                sizeLog('resize-denied', { term: termId, client: clientRec.tag, want: asked, pty: sz(room.ptyCols, room.ptyRows), owner: room.owner.tag, view });
              }
              if (ws.readyState === 1) {
                ws.send(JSON.stringify({
                  type: 'resized',
                  seq: Number(msg.seq) || 0,
                  cols: room.ptyCols || clientRec.streamCols || clientRec.wantCols,
                  rows: room.ptyRows || clientRec.streamRows || clientRec.wantRows,
                  owner: false,
                }));
              }
              return;
            }
            const before = getCurrentPtySize(termId, room.ptyCols || clientRec.wantCols, room.ptyRows || clientRec.wantRows);
            room.owner = clientRec;
            if (clientId) lastActiveClientId = clientId;
            room.ptyCols = clientRec.wantCols;
            room.ptyRows = clientRec.wantRows;
            clientRec.lastActiveMs = Date.now();
            clientRec.loggedDenied = null;
            const sizeChanged = before.cols !== clientRec.wantCols || before.rows !== clientRec.wantRows;
            noteRoom(room, clientRec, view ? `resize view=${view}` : 'resize');
            if (!sizeChanged) {
              if (clientRec.streamCols !== clientRec.wantCols || clientRec.streamRows !== clientRec.wantRows) {
                sendStreamSize(clientRec);
              }
              if (!hydrating && !resizing && ws.readyState === 1) {
                ws.send(JSON.stringify({
                  type: 'resized',
                  seq: Number(msg.seq) || 0,
                  cols: room.ptyCols,
                  rows: room.ptyRows,
                  owner: true,
                }));
              }
              return;
            }
            // Coalesce SIGWINCH full-screen TUI repaint bursts into one atomic frame
            // (covering debounced & multi-pass TUIs such as OpenCode, Claude, AGY, and Gemini).
            startResizeMask(msg.seq);
            maskRoomPeers(room, clientRec);
            sendStreamSize(clientRec);
            return;
          }
          if (msg.type === 'focus') {
            if (msg.cols && msg.rows) {
              clientRec.wantCols = clampCols(msg.cols);
              clientRec.wantRows = clampRows(msg.rows);
            }
            if (msg.focused) {
              const wasOwner = room.owner === clientRec;
              const wasFocused = Boolean(clientRec.focused);
              const shouldClaim = Boolean(msg.claim) || !room.owner || wasOwner;
              if (shouldClaim) {
                const cur = getCurrentPtySize(termId, room.ptyCols || clientRec.wantCols, room.ptyRows || clientRec.wantRows);
                const willResize = cur.cols !== clientRec.wantCols || cur.rows !== clientRec.wantRows;
                if (willResize && !hydrating) {
                  startResizeMask(0);
                  if (ws.readyState === 1) ws.send(JSON.stringify({ type: 'resizing', seq: resizeSeq, owner: true, ...tuiInfo() }));
                }
                claimPtyOwnership(room, clientRec, { cols: msg.cols, rows: msg.rows, reason: msg.claim ? 'focus-claim' : 'focus' });
                clientRec.focused = true;
                if (!wasOwner || !wasFocused) {
                  nameActive(clientRec, msg.claim ? 'focus-claim' : 'focus');
                  stream.focus(true);
                }
                if (!willResize && !hydrating && !resizing && ws.readyState === 1) {
                  ws.send(JSON.stringify({
                    type: 'resized',
                    seq: 0,
                    cols: room.ptyCols || clientRec.wantCols,
                    rows: room.ptyRows || clientRec.wantRows,
                    owner: true,
                  }));
                }
              }
            } else {
              clientRec.focused = false;
              stream.focus(false);
            }
            return;
          }
          if (msg.type === 'prompt' && typeof msg.text === 'string') {
            recordPrompt(termId, msg.text.slice(0, 20000), 'terminal');
            return;
          }
          if (msg.type === 'input' && typeof msg.data === 'string') {
            const isRealInput = !NON_TYPING_INPUT_RE.test(msg.data);
            if (isRealInput) {
              if (resizing) flushResize();
              const wasOwner = room.owner === clientRec;
              claimPtyOwnership(room, clientRec, { reason: 'input' });
              if (!wasOwner) {
                nameActive(clientRec, 'input');
                stream.focus(true);
              }
            }
            stream.write(Buffer.from(msg.data, 'utf8'));
            return;
          }
        } catch (_) {}
      }
      if (resizing) flushResize();
      if (!NON_TYPING_INPUT_RE.test(text)) {
        const wasOwner = room.owner === clientRec;
        claimPtyOwnership(room, clientRec, { reason: 'input' });
        if (!wasOwner) {
          nameActive(clientRec, 'input');
          stream.focus(true);
        }
      }
      stream.write(Buffer.from(text, 'utf8'));
    }

    function onClose() {
      if (closed) return;
      closed = true;
      queued = [];
      if (drainTimer) { clearInterval(drainTimer); drainTimer = null; }
      clearHydrationTimers();
      clearResizeTimers();
      syncCoalescer.reset();
      initChunks = [];
      resizeChunks = [];
      hydrating = false;
      resizing = false;
      room.clients.delete(clientRec);
      const wasOwner = room.owner === clientRec;
      if (wasOwner) room.owner = null;
      sizeLog('detach', { term: termId, client: clientRec.tag, clients: room.clients.size, owner: room.owner ? room.owner.tag : '-' });
      if (room.clients.size === 0) {
        if (ptyRooms.get(termId) === room) ptyRooms.delete(termId);
        pruneModes(termId);
      } else if (wasOwner) {
        handOffLater(room);
      }
      // Closing this stream makes herdr-core apply a remaining stream's size; they all have the PTY's (alignRoomStreams), but
      // should one not, the program redraws for the clients still attached: mask it for them.
      if ([...room.clients].some((c) => c.stream && (c.streamCols !== room.ptyCols || c.streamRows !== room.ptyRows))) {
        maskRoomPeers(room, clientRec);
      }
      clientRec.onPeerResize = null;
      clientRec.stream = null;
      if (stream) {
        stream.close();
        stream = null;
      }
    }
  }

  return {
    typePrompt,
    holdSize,
    releaseSize,
    heldScreen,
    watchHeld,
    onSizeEvent,
    handlePtyConnection,
    termModeCount: () => termModes.size,
  };
}
