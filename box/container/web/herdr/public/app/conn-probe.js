// Is the box answering, now that someone is back? (docs/power.md, "What the person sees while the front door holds")
//
// A socket can be open and still carry nothing: a host's front door may hold the connections of a VM that sleeps while it wakes it
// (7.3 s measured on a hosted box), and a frozen or dropped connection is open to the page until TCP gives up, minutes later. The
// page then showed nothing: no banner, no echo of the keys. So when the page comes back into view, gets the focus, or gets its first
// key or click after QUIET_MS without input, it sends a ping on the events socket. The gateway answers it with a pong (session-hub.mjs);
// any message from the socket ends the probe. Without one the connection card shows after a while (connection.js), neutral: the page
// cannot know why the box is slow. After GIVE_UP_MS the socket is closed and opened again (app.js's reconnect): nothing is lost with it.
//
// A terminal's socket is another matter: what is typed goes on into it while it is open, and the browser keeps and sends it when the
// connection moves again (terminal.js sendPtyInput). So it is let go early only when the box is heard elsewhere and this one stays
// silent (socketStalled): with the whole box silent (a VM that wakes, 15 to 30 s) it waits, and no key is lost.

export const QUIET_MS = 60000;
export const GIVE_UP_MS = 4000;
export const CONNECT_MS = 12000;   // a socket that does not open: the browser alone would wait for minutes
export const HOLD_MS = 30000;      // an open terminal socket, with the whole box silent
const ELSEWHERE_MS = 1500;         // the box heard elsewhere: what it held for this socket is given this long to come

// socketStalled(w, now): is this socket to be let go and opened again? w: { since, boxAt, opening, fresh }: waited for since `since`;
// boxAt: when the box was first heard on another connection meanwhile, or null; opening: it is not open yet; fresh: open, and nothing
// came on it so far (its first message may be a long history over a slow network)
export function socketStalled({ since, boxAt = null, opening = false, fresh = false }, now) {
  const waited = now - since;
  if (waited >= (opening ? CONNECT_MS : HOLD_MS)) return true;
  return !fresh && boxAt !== null && waited >= GIVE_UP_MS && now - boxAt >= ELSEWHERE_MS;
}

// createConnProbe({ socket, onStart, onEnd, onGiveUp, now, setTimer, clearTimer }):
//   socket()       the events socket, or null
//   onStart(at)    a probe started at `at` (ms): connection.js setConnProbe(at)
//   onEnd()        it ended (an answer came, or it gave up): setConnProbe(null)
//   onGiveUp(ws)   no answer in GIVE_UP_MS: close that socket (before onEnd, so the silence is one, from the probe on)
// -> { probe(), heard(), drop(), pending() }
export function createConnProbe({
  socket,
  onStart = () => {},
  onEnd = () => {},
  onGiveUp = () => {},
  now = () => Date.now(),
  setTimer = (fn, ms) => setTimeout(fn, ms),
  clearTimer = (t) => clearTimeout(t),
} = {}) {
  let current = null;   // { ws, timer }
  let seq = 0;

  function end() {
    if (!current) return;
    clearTimer(current.timer);
    current = null;
    onEnd();
  }

  return {
    /** Sends a ping and waits for any message; nothing when the socket is not open (its own reconnect speaks) or a probe waits. */
    probe() {
      const ws = socket();
      if (!ws || ws.readyState !== 1 || current) return false;
      seq += 1;
      try {
        ws.send(JSON.stringify({ type: 'ping', id: `p${seq}` }));
      } catch (_) {
        return false;
      }
      const timer = setTimer(() => {
        if (!current || current.ws !== ws) return;
        onGiveUp(ws);
        end();
      }, GIVE_UP_MS);
      current = { ws, timer };
      onStart(now());
      return true;
    },
    /** A message came from the events socket: the box answers. */
    heard() {
      end();
    },
    /** The socket closed: its reconnect speaks from now on. */
    drop() {
      end();
    },
    pending: () => Boolean(current),
  };
}

// A probe is worth sending for an input only after a quiet spell: gapMs is the time since the input before it
export function inputWorthAProbe(gapMs) {
  return gapMs >= QUIET_MS;
}
