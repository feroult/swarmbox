// What one client is shown of a terminal, so that it never sees a picture half drawn: the history and the screen in one piece when it comes, and after a
// change of size nothing until the program has drawn again. How long that is depends on the program (output.mjs).
import { PLAIN, Pictures, clears, leftOpen } from './output.mjs';

const OPEN_MS = 420;      // a picture still open when its last bytes came
const DRAWN_MS = 320;     // after a good part of a redraw
const LITTLE = 512;       // bytes: a clock or a spinner, not the redraw
const REPLAYED_MS = 160;  // after a redraw that followed the history

export class Picture {
  /** `show(bytes)`, `tell(words)`. `size()`: { cols, rows, owner }. `whole()`: the program draws the whole screen; `timings()`: for such a one. */
  constructor({ show, tell, size, whole, timings, now = Date.now }) {
    Object.assign(this, { show, tell, size, whole, timings, now, state: 'coming', chunks: [], timer: null, cap: null, seq: 0, from: now(), lastAt: 0, after: 0, drawn: false, resizedAt: 0, late: false, bytes: 0, tui: false, t: PLAIN });
    this.pictures = new Pictures(show);
  }

  /** The stream is there. `resizes`: it changed the size, so a program that draws the whole screen draws again after the history. */
  begins({ resizes }) {
    this.resizes = resizes;
    if (this.state !== 'coming') return;
    const t = this.whole() ? this.timings() : PLAIN;
    if (!this.timer) this.wait(this.whole() ? t.hydrate_flush_ms : PLAIN.hydrate_initial_ms);
    if (!this.cap) this.most(t.hydrate_cap_ms);
  }

  wait(ms) { clearTimeout(this.timer); this.timer = setTimeout(() => this.settle(), ms); }
  most(ms) { clearTimeout(this.cap); this.cap = setTimeout(() => this.settle(), Math.max(0, ms)); }

  push(b) {
    if (this.state === 'coming') { this.chunks.push(b); this.history(b); return; }
    if (this.state === 'live' && !this.late && this.resizedAt && this.now() - this.resizedAt <= this.t.late_redraw_ms && clears(b) && (this.tui || this.whole())) {
      this.mask({ late: true }); // one more redraw, of a long conversation: once, or a program that clears often would hide for ever
      this.telling();
    }
    if (this.state !== 'masked') { this.pictures.push(b); return; }
    this.chunks.push(b);
    this.bytes += b.length;
    this.wait(leftOpen(b) ? OPEN_MS : !this.tui ? PLAIN.settle_ms : this.bytes < LITTLE ? this.t.settle_ms : DRAWN_MS);
  }

  history(b) {
    const now = this.now();
    const gap = this.lastAt ? now - this.lastAt : 0;
    this.lastAt = now;
    if (!this.whole()) { this.wait(PLAIN.hydrate_flush_ms); return; }
    const t = this.timings();
    if (!this.long) { this.long = true; this.most(t.hydrate_cap_ms - (now - this.from)); }
    // the history comes in one burst: what follows a pause is the redraw, once it is more than a spinner
    if (gap >= t.hydrate_gap_ms || (now - this.from >= 160 && gap >= 40)) { this.after += b.length; if (this.after >= t.hydrate_min_bytes) this.drawn = true; }
    this.wait(this.drawn ? REPLAYED_MS : t.hydrate_flush_ms);
  }

  /** The size changes: nothing is shown until `settle`. */
  mask({ seq = 0, late = false } = {}) {
    if (this.state === 'coming') return false;
    this.pictures.flush();
    this.state = 'masked';
    this.late = late;
    if (!late) this.resizedAt = this.now();
    this.seq = seq || this.seq + 1;
    this.bytes = 0;
    this.tui = this.whole();
    this.t = this.tui ? this.timings() : PLAIN;
    this.wait(this.t.resize_quiet_ms);
    this.most(this.t.resize_cap_ms);
    return true;
  }

  program() { const tui = this.whole() || (this.state === 'masked' && this.tui); return { tui, fallback_ms: (tui ? this.timings() : PLAIN).resize_client_fallback_ms }; }
  telling() { this.tell({ type: 'resizing', seq: this.seq, owner: this.size().owner, ...this.program() }); }
  resized(seq = 0) { this.tell({ type: 'resized', seq, ...this.size() }); }

  /** Shows what was held. */
  settle() {
    const was = this.state;
    if (was === 'live') return;
    this.state = 'live';
    clearTimeout(this.timer);
    clearTimeout(this.cap);
    const all = this.chunks;
    this.chunks = [];
    if (all.length) this.show(all.length === 1 ? all[0] : Buffer.concat(all));
    if (was === 'masked') { this.resized(this.seq); return; }
    this.tell({ type: 'hydrated', ...this.size(), ...this.program() });
    if (this.resizes && this.whole()) { this.mask(); this.telling(); }
  }

  /** The stream ended: all of it is shown. */
  ends() { this.resizes = false; this.settle(); this.pictures.flush(); }
  stop() { this.state = 'live'; clearTimeout(this.timer); clearTimeout(this.cap); this.pictures.drop(); this.chunks = []; }
}
