// The box has one active tab for all its pages. When it moves elsewhere (the Sysop's focus_tab, `swarmbox session open --front`, the
// cockpit, another page) this page follows it, but another page's switch never takes the terminal from under the person's keys.
// The server says who moved it (`active_by`, hc-client.mjs activeTab): a page's id, 'studio' or 'mobile' for their requests, '' for
// a program of the box, which acts for the person and is followed at once.
//
// Pure, so tests run it in Node.

export const LOCAL_SWITCH_MS = 1200;   // after this page's own switch: the snapshot may still name the tab before it
export const TYPING_MS = 30_000;       // since the last key in this page's terminal: the person is still at it

// followsActive(...) -> whether the page goes to `active`:
//   active, by      the server's active tab and who made it so; last: the one it said before (null: none yet)
//   activeId, known the tab this page shows; whether it lists `active`
//   writing         a message is half written in the box that has the focus: whoever moved it, the page stays
//   switchedMs      when this page last switched by itself; typedMs: the last key in its terminal
export function followsActive({ active, by = '', last, activeId, known, writing = false, switchedMs = 0, typedMs = 0 }, now = Date.now()) {
  // only a CHANGE counts, so a snapshot sent before this page's own click (still naming the old tab) never pulls it back
  if (!active || last === null || active === last || active === activeId || !known) return false;
  if (writing) return false;
  if (now - switchedMs < LOCAL_SWITCH_MS) return false;
  return !by || now - typedMs >= TYPING_MS;
}
