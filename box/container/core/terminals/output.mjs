// What the bytes of a terminal say, as they pass: where a picture begins and ends, whether the program draws the whole screen, and which of the bytes that
// come from a client nobody typed.

const BEGIN = Buffer.from('\x1b[?2026h');   // DEC 2026: what is between the two is one picture
const END = Buffer.from('\x1b[?2026l');
const CLEARS = [Buffer.from('\x1b[2J'), Buffer.from('\x1b[3J')];
const PICTURE_BYTES = 512 * 1024;
const PICTURE_MS = 120;

/** A picture is left open at the end of these bytes. */
export const leftOpen = (b) => b.lastIndexOf(BEGIN) > b.lastIndexOf(END);
export const clears = (b) => CLEARS.some((c) => b.includes(c));

/** Gives each picture whole: the terminal of a browser does not know the marks, and half of one flashes. Only the open one is held, and not for long. */
export class Pictures {
  constructor(give, { ms = PICTURE_MS, bytes = PICTURE_BYTES } = {}) { Object.assign(this, { give, ms, bytes, held: [], size: 0, open: false, timer: null }); }

  push(b) {
    if (leftOpen(b)) {
      const at = b.lastIndexOf(BEGIN);
      if (at > 0) this.hold(b.subarray(0, at)); // what is complete goes at once: held with the next one, typing stutters
      this.flush();
      this.open = true;
      this.hold(b.subarray(at));
      this.timer = setTimeout(() => this.flush(), this.ms);
    } else if (this.open) this.hold(b);
    else { this.give(b); return; }
    if (b.includes(END) && !leftOpen(b) || this.size >= this.bytes) this.flush();
  }

  hold(b) { this.held.push(b); this.size += b.length; }

  flush() {
    const all = this.held;
    this.drop();
    if (all.length) this.give(all.length === 1 ? all[0] : Buffer.concat(all));
  }

  drop() { clearTimeout(this.timer); Object.assign(this, { held: [], size: 0, open: false, timer: null }); }
}

const MODE = /\x1b\[\?([0-9;]*)([hl])|\x1bc/g;
const ALTERNATE = new Set([47, 1047, 1049]);
const MOUSE = new Set([9, 1000, 1001, 1002, 1003]);

/** Whether the program took the whole screen or the mouse. A mark cut in two is read with the next bytes. */
export class Modes {
  constructor() { this.alternate = false; this.mouse = new Set(); this.rest = ''; }

  push(b) {
    const s = this.rest + b.toString('latin1');
    for (const m of s.matchAll(MODE)) {
      if (m[0] === '\x1bc') { this.alternate = false; this.mouse.clear(); continue; }
      const on = m[2] === 'h';
      for (const n of m[1].split(';').map(Number)) {
        if (ALTERNATE.has(n)) this.alternate = on;
        else if (MOUSE.has(n)) { if (on) this.mouse.add(n); else this.mouse.delete(n); }
      }
    }
    const at = s.lastIndexOf('\x1b');
    this.rest = at >= 0 && s.length - at < 32 && /^\x1b(?:\[\??[0-9;]*)?$/.test(s.slice(at)) ? s.slice(at) : '';
  }

  get whole() { return this.alternate || this.mouse.size > 0; }
}

// How long a picture is waited for, in ms. An agent says its own in its agent.conf (TERM_*, docs/addons.md); these are for a plain terminal, and for
// another program that draws the whole screen.
export const PLAIN = { resize_quiet_ms: 110, resize_cap_ms: 350, resize_client_fallback_ms: 600, hydrate_flush_ms: 75, hydrate_initial_ms: 110, hydrate_cap_ms: 350, settle_ms: 85 };
export const WHOLE = { resize_quiet_ms: 900, resize_cap_ms: 3500, resize_client_fallback_ms: 4200, hydrate_gap_ms: 60, hydrate_min_bytes: 256, hydrate_flush_ms: 460, hydrate_cap_ms: 1400, late_redraw_ms: 2500, settle_ms: 650 };

// What the terminal of a client answers by itself, and nobody typed: the mouse, the focus, the place of the cursor, what it is (DA), its state (DSR), its
// modes (DECRPM), the flags of the kitty keyboard (its keys have no `?`), the window, the colours (OSC 4, 10 to 19), and strings (DCS). Every client that
// shows a terminal answers its program's questions, so none of these says where the person is.
const UNTYPED = /^(?:\x1b\[<[0-9;]+[Mm]|\x1b\[M[\s\S]{3}|\x1b\[[IO]|\x1b\[\??[0-9;]*R|\x1b\[[?>=][0-9;]*c|\x1b\[\??[0-9;]*n|\x1b\[\??[0-9;]*\$y|\x1b\[\?[0-9;]*u|\x1b\[[0-9;]*t|\x1b\](?:4|1[0-9]);[^\x07\x1b]*(?:\x07|\x1b\\)|\x1bP[^\x1b]*\x1b\\)+$/;
export const typed = (b) => !UNTYPED.test(b.toString('latin1'));
