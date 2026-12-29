// Who is at the Studio, for the power of the box (docs/power.md): whether a page is in the foreground, and that a preview was visited. The core is told on the
// socket this server listens on (core-link.mjs), and forgets it with that socket. Nothing says which page, device, agent or preview.
const TRAFFIC_EVERY_MS = 10000;

/** `say({ what, state, quiet })`: to the core, lost while it is away. */
export function createPresence({ say, now = Date.now, trafficEveryMs = TRAFFIC_EVERY_MS }) {
  const pages = new Map(); // ws -> whether it is in the foreground
  let told = false;
  let visited = -Infinity;
  /** `quiet`: nobody did anything, this is only how it is. */
  function tell(quiet) {
    const there = [...pages.values()].includes(true);
    if (quiet && there === told) return;
    told = there;
    say({ what: 'client', state: there ? 'foreground' : 'background', quiet });
  }
  return {
    /** quiet: a page whose socket came back by itself says where it is again: one left open does not keep the box awake each time it reconnects. */
    set(ws, { state, quiet = false }) { pages.set(ws, state === 'foreground'); tell(quiet || state !== 'foreground'); },
    remove(ws) { if (pages.delete(ws)) tell(true); },
    /** The core is back and knows of nobody. */
    again() { told = false; tell(true); },
    /** A request reached a preview. */
    traffic() {
      if (now() - visited < trafficEveryMs) return;
      visited = now();
      say({ what: 'preview', state: 'foreground', quiet: false });
    },
  };
}
