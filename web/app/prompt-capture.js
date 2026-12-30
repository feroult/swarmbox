// What the user sends to an agent from its terminal, and where it sits in the terminal's history (box/docs/last-prompt.md).
//
// The same for every agent, from two things the page has: the keys it sends to the terminal and the terminal's own screen.
//   - The keys: printable text and pastes are the prompt as typed; Backspace takes a character off, Ctrl+U the whole line, `\` then
//     Enter, Alt+Enter (ESC CR) and Ctrl+J add a line break, Ctrl+C starts over. Any other key (Esc, an arrow, Home, Tab, a recalled prompt)
//     makes the typed text unsure.
//   - The screen, when the typed text is unsure: at Enter the cursor is in the agent's input box, so its line (and the lines of the same
//     box above it) is the prompt, once the box's frame and the prompt mark are taken off. Measured with Claude Code, Codex, OpenCode,
//     Antigravity, Grok and Copilot (the PoC of box/docs/last-prompt.md): `❯ text`, `› text`, `┃  text`, `> text`, `│ ❯ text │`, `┃ text`.
// Nothing typed since the last Enter (a menu answered with the arrows, an empty Enter) is no prompt, nor is a slash command, a `!`
// shell line or a one-character answer ("1", "y").
//
// The place: the line of the cursor at Enter (a marker the terminal moves with its history). An agent prints the prompt back near it
// (Claude Code one line above, once its input box is gone), and may print the whole conversation again (Claude Code after a resize),
// so a jump looks for the prompt's words next to the marker first, then anywhere in the history, newest first.
//
// No imports: the tests run it in Node with @xterm/headless.

export const RESERVED = ['/', '!'];
const MAX_TYPED = 20000;
const INPUT_UP_LINES = 30;
// a line of the frame: only box-drawing and block characters (and spaces)
const FRAME_RE = /^[\s─-▟]+$/;
// the frame and the prompt mark at the start of an input line, and the frame at its end
const LEAD_RE = /^[\s─-▟]*(?:[❯›>»❱➜$]\s)?\s*/;
const MARK_RE = /^[\s─-▟]*[❯›>»❱➜$](?:\s|$)/;
const TRAIL_RE = /[\s─-▟]+$/;
// Not typing: mouse reports, focus in/out, cursor position and device attribute replies, colour answers
const NON_TYPING_RE = /^(?:\x1b\[<[0-9;]+[Mm]|\x1b\[M[\s\S]{3}|\x1b\[[IO]|\x1b\[[0-9;]*R|\x1b\[\?[0-9;]*c|\x1b\](?:10|11);[^\x07\x1b]*(?:\x07|\x1b\\))+$/;

export function createCapture() {
  return { typed: '', unsure: false, pasting: false };
}

function reset(cap) {
  cap.typed = '';
  cap.unsure = false;
  cap.pasting = false;
}

// Feed what the page sends to the terminal. Returns the sends it held, in order: [{ typed, unsure }] (one per Enter with something
// typed before it), most often [].
export function feedInput(cap, data) {
  const out = [];
  if (typeof data !== 'string' || !data || NON_TYPING_RE.test(data)) return out;
  let i = 0;
  while (i < data.length) {
    if (cap.pasting) {
      const end = data.indexOf('\x1b[201~', i);
      const chunk = end < 0 ? data.slice(i) : data.slice(i, end);
      cap.typed += chunk.replace(/\r\n?/g, '\n');
      if (end < 0) break;
      cap.pasting = false;
      i = end + 6;
      continue;
    }
    const ch = data[i];
    if (ch === '\x1b') {
      if (data.startsWith('\x1b[200~', i)) { cap.pasting = true; i += 6; continue; }
      if (data[i + 1] === '\r') { cap.typed += '\n'; i += 2; continue; }   // Shift+Enter in the Studio, Alt+Enter
      // Esc (an agent may clear its box with it, or not), a CSI or SS3 sequence (arrows, Home, F-keys), Alt+key: no longer sure
      const m = /^\x1b(?:\[[0-9;?]*[ -/]*[@-~]|O[@-~]|[\s\S])/.exec(data.slice(i));
      cap.unsure = true;
      i += m ? m[0].length : 1;
      continue;
    }
    if (ch === '\r') {
      // `\` then Enter is a line break in the agents' input boxes (xterm sends a plain CR for Shift+Enter)
      if (cap.typed.endsWith('\\')) { cap.typed = cap.typed.slice(0, -1) + '\n'; i += 1; continue; }
      if (cap.typed.trim()) out.push({ typed: cap.typed, unsure: cap.unsure });
      reset(cap);
      i += 1;
      continue;
    }
    if (ch === '\n') { cap.typed += '\n'; i += 1; continue; }             // Ctrl+J
    if (ch === '\x7f' || ch === '\b') { cap.typed = Array.from(cap.typed).slice(0, -1).join(''); i += 1; continue; }
    if (ch === '\x15') { cap.typed = ''; i += 1; continue; }              // Ctrl+U
    if (ch === '\x03' || ch === '\x04') { reset(cap); i += 1; continue; } // Ctrl+C, Ctrl+D
    if (ch < ' ') { cap.unsure = true; i += 1; continue; }                // Tab, Ctrl+R, Ctrl+W...
    cap.typed += ch;
    i += 1;
  }
  if (cap.typed.length > MAX_TYPED) cap.typed = cap.typed.slice(-MAX_TYPED);
  return out;
}

function lineText(buf, y) {
  const l = buf.getLine(y);
  return l ? l.translateToString(true) : '';
}

function inputLine(s) {
  return s.replace(LEAD_RE, '').replace(TRAIL_RE, '');
}

// The text of the agent's input box on the screen: the cursor's line and the lines above it in the same box, up to the line with the
// prompt mark, a line of the frame or an empty line. '' when the cursor's line is empty or a frame.
export function screenInput(term) {
  const buf = term && term.buffer && term.buffer.active;
  if (!buf) return '';
  const y = buf.baseY + buf.cursorY;
  const first = lineText(buf, y);
  if (!first.trim() || FRAME_RE.test(first)) return '';
  const lines = [first];
  if (!MARK_RE.test(first)) {
    for (let k = 1; k <= INPUT_UP_LINES && y - k >= 0; k++) {
      const s = lineText(buf, y - k);
      if (!s.trim() || FRAME_RE.test(s)) break;
      lines.unshift(s);
      if (MARK_RE.test(s)) break;
    }
  }
  return lines.map(inputLine).join('\n').trim();
}

// The prompt of one held send: the typed text, or the screen's when the typed text is unsure and the screen has one.
export function promptText(send, term) {
  if (!send) return '';
  if (send.unsure) {
    const s = screenInput(term);
    if (s) return s;
  }
  return send.typed;
}

// Worth keeping as the user's prompt: some words, and not a slash command or a shell line.
export function isPrompt(text, reserved = RESERVED) {
  const s = String(text || '').trim();
  if (Array.from(s).length < 2) return false;
  return !reserved.some((p) => p && s.startsWith(p));
}

// For matching a prompt against the screen: no frame, no prompt mark, one space between words.
export function normalizeForMatch(s) {
  return String(s || '').replace(/[─-▟]/g, ' ').replace(/\s+/g, ' ').trim();
}

// The head of a prompt that a line of the history must contain: its first words, up to 40 characters (a long prompt wraps).
export function promptHead(text) {
  const n = normalizeForMatch(String(text || '').split('\n').find((l) => l.trim()) || '');
  return Array.from(n).slice(0, 40).join('');
}

function lineMatches(buf, y, head, marked) {
  const l = buf.getLine(y);
  if (!l || l.isWrapped) return false;   // the rest of a wrapped line is not where a prompt starts
  const raw = l.translateToString(true);
  if (marked && !MARK_RE.test(raw)) return false;
  // the line and the next one, as one text: the head may wrap
  const a = normalizeForMatch(inputLine(raw));
  if (!a) return false;
  if (a.startsWith(head)) return true;
  const l2 = buf.getLine(y + 1);
  if (l2 && l2.isWrapped) return normalizeForMatch(a + lineText(buf, y + 1)).startsWith(head);
  return a.length < head.length && head.startsWith(a) && y + 1 < buf.length
    && normalizeForMatch(a + ' ' + inputLine(lineText(buf, y + 1))).startsWith(head);
}

// How many rows of the history the prompt printed back at line `y` takes: a long prompt wraps, a multi-line one goes on in lines of its
// own (Claude Code indents them). Its words are followed down, spaces, frame and prompt marks aside, while the lines are still its
// start; the first line that is not (the agent's answer) ends it. At least 1, at most MAX_SPAN.
const MAX_SPAN = 200;
const squash = (s) => normalizeForMatch(s).replace(/ /g, '');

export function promptRows(term, text, y) {
  const buf = term && term.buffer && term.buffer.normal;
  const want = squash(text);
  if (!buf || y < 0 || y >= buf.length || !want) return 1;
  let got = '';
  let rows = 0;
  for (let k = 0; k < MAX_SPAN && y + k < buf.length; k++) {
    const l = buf.getLine(y + k);
    const raw = l ? l.translateToString(true) : '';
    const next = got + squash(k && l && l.isWrapped ? raw : inputLine(raw));
    if (!want.startsWith(next)) break;
    if (next.length > got.length) rows = k + 1;   // a blank line counts only inside the prompt, never at its end
    got = next;
    if (got.length >= want.length) break;
  }
  return Math.max(1, rows);
}

// The line of the normal buffer where the prompt was printed: near `near` (within `span` lines) when given, else the newest one in the
// whole history. A line that starts with a prompt mark (`❯ `, `> `) wins over one that only has the words (an answer quoting them).
// -1 when it is not there (it left the history, or the agent draws a full screen).
export function findPromptLine(term, text, near = -1, span = 6) {
  const buf = term && term.buffer && term.buffer.normal;
  const head = promptHead(text);
  if (!buf || !head) return -1;
  for (const marked of [true, false]) {
    if (near >= 0) {
      for (let d = 0; d <= span; d++) {
        for (const y of d ? [near - d, near + d] : [near]) {
          if (y >= 0 && y < buf.length && lineMatches(buf, y, head, marked)) return y;
        }
      }
      continue;
    }
    for (let y = buf.length - 1; y >= 0; y--) {
      if (lineMatches(buf, y, head, marked)) return y;
    }
  }
  return -1;
}
