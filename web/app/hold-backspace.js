// Backspace held on the phone's keyboard keeps deleting, faster the longer it is held (box/docs/web-terminal.md, "The phone's keyboard").
//
// iOS repeats a held Backspace only while the focused field has text before the caret, and xterm.js keeps its hidden textarea empty:
// one character went and the hold stopped. So on iOS the textarea holds a filler no one sees, the key deletes from it as in any field,
// and each deletion the system makes (by character, then by word) goes to the terminal as DELs. Nothing here runs on a timer: the
// deleting stops with the key. Elsewhere the key repeats by itself, and on a touch device only the speed is added.

const DEL = '\x7f';
// A zero-width space is no word to the keyboard (no suggestion, no autocorrection of it) and never reaches the terminal.
const FILLER = '\u200b'.repeat(256);

const REPEAT_GAP_MS = 160;    // the system's repeat comes about every 100 ms; taps of a finger are slower
const REPEATS_TO_HOLD = 4;    // so many in a row are a hold, not taps
const KEY_MS = 1000;          // a deletion so long after the key and its last repeat is not the key's
const HOLD_GAP_MS = 450;      // a hold goes on across the slower repeat by word
const RAMP_FROM_MS = 1000;    // held so long, it starts to go faster
const RAMP_MS = 3000;         // and is at full speed so much later
const SLOW = 10;              // characters a second
const FAST = 70;
const MAX_STEP = 24;

// How many characters each Backspace takes: one, until the key is known to be held; then what the speed at that moment gives for the
// time since the last one, whatever the pace of the system's repeat.
export function createHold() {
  let first = 0;
  let last = -Infinity;
  let quick = 0;
  return {
    step(now, repeat = false) {
      const gap = now - last;
      const held = quick >= REPEATS_TO_HOLD;
      last = now;
      if (gap === Infinity || (!repeat && gap > (held ? HOLD_GAP_MS : REPEAT_GAP_MS))) {
        first = now;
        quick = 0;
        return 1;
      }
      quick += 1;
      const over = now - first - RAMP_FROM_MS;
      if (quick < REPEATS_TO_HOLD || over <= 0) return 1;
      const speed = SLOW + (FAST - SLOW) * Math.min(1, over / RAMP_MS);
      return Math.max(1, Math.min(MAX_STEP, Math.round((gap * speed) / 1000)));
    },
    reset() { last = -Infinity; quick = 0; },
  };
}

export function isIOS(nav = navigator) {
  return /iP(hone|ad|od)/.test(nav.userAgent || '') || (/Mac/.test(nav.platform || '') && nav.maxTouchPoints > 1);
}

function plainBackspace(ev) {
  return ev.key === 'Backspace' && ev.keyCode !== 229 && !ev.isComposing && !ev.ctrlKey && !ev.altKey && !ev.metaKey && !ev.shiftKey;
}

// Returns the keydown hook for the terminal's custom key handler: true when the key is taken here and xterm.js must leave it alone.
export function attachHoldBackspace(term, { ios = isIOS(), touch = navigator.maxTouchPoints > 0, now = () => performance.now() } = {}) {
  const ta = term.textarea;
  if (!ta || !(ios || touch)) return () => false;
  const hold = createHold();
  if (!ios) {
    return (ev) => {
      if (!plainBackspace(ev)) { hold.reset(); return false; }
      const more = hold.step(now(), ev.repeat) - 1;
      if (more > 0) term.input(DEL.repeat(more));
      return false;   // xterm.js sends the key's own DEL
    };
  }

  // until when a deletion is the key's, not the system rewriting its own text (dictation, an accent picked)
  let keyUntil = 0;
  const fill = () => {
    if (ta.value.length >= FILLER.length / 2) return;
    ta.value = FILLER;
    ta.setSelectionRange(FILLER.length, FILLER.length);
  };
  ta.addEventListener('focus', fill);
  // Enter, ^C and a paste empty the textarea (xterm.js). Only then: a refill amid an IME's text would be read as typed.
  ta.addEventListener('keyup', (ev) => { if (!ev.isComposing && ta.value === '') fill(); });
  ta.addEventListener('blur', () => { keyUntil = 0; hold.reset(); });
  ta.addEventListener('beforeinput', (ev) => {
    const at = now();
    if (at > keyUntil || ev.isComposing || !/^delete\w*Backward$/.test(ev.inputType || '')) return;
    keyUntil = at + KEY_MS;
    term.input(DEL.repeat(hold.step(at)));
  });
  ta.addEventListener('input', (ev) => { if (now() <= keyUntil && !ev.isComposing) fill(); });
  return (ev) => {
    if (!plainBackspace(ev)) { keyUntil = 0; hold.reset(); return false; }
    keyUntil = now() + KEY_MS;
    fill();
    // the caret at the end, or there would be nothing before it to delete
    if (ta.selectionStart !== ta.value.length) ta.setSelectionRange(ta.value.length, ta.value.length);
    return true;
  };
}
