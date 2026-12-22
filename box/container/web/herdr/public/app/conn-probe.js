// Is the box answering, now that someone is back? (docs/power.md, "What the person sees while the front door holds")
//
// A socket can be open and still carry nothing: a host's front door may hold the connections of a VM that sleeps while it wakes it
// (7.3 s measured on a hosted box), and a frozen or dropped connection is open to the page until TCP gives up, minutes later. The
// page then showed nothing: no banner, no echo of the keys. So when the page comes back into view, gets the focus, or gets its first
// key or click after QUIET_MS without input, it sends a ping on the events socket. The gateway answers it with a pong (session-hub.mjs);
// any message from the socket ends the probe. Without one after a second the connection card shows (connection.js), neutral:
// the page cannot know why the box is slow. After GIVE_UP_MS the socket is closed and opened again (app.js's reconnect).
//
// The terminal is not marked offline meanwhile: what is typed goes on into its open socket, which the browser keeps and sends when
// the connection moves again (terminal.js sendPtyInput), so no key is lost.

export const QUIET_MS = 60000;
export const GIVE_UP_MS = 30000;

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
