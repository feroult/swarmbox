// What the bots need of the box while it could sleep (docs/power.md): it stays awake while one of them works, and wakes for the next of their routines. The
// core is told, and told again before its patience is over, so that bots that died keep nothing awake.
const HOLD = 'bots:work';
const NEXT = 'bots:schedule';
const LASTS_S = 120;
const AGAIN_MS = 60000;
const ENDED = new Set(['done', 'stopped', 'failed']);

/** `now()`: [{ turns, routines }] of each bot. `core`: a Client of box-v1. */
export function createPower({ core, bots, now = Date.now, everyMs = 5000, log = () => {} }) {
  let held = null;  // when it was last said
  let next = null;  // { at, said }: the time asked for
  let timer = null;
  let busy = false;
  let lost = false;
  const act = (action, target, args = {}) => core.ask('/v1/power/actions', { action, target, args });
  const drop = (name) => act('release', name).catch((err) => { if (err.code !== 'not_found') throw err; });

  async function look() {
    if (busy) return;
    busy = true;
    try {
      const all = bots();
      const t = now();
      if (all.some((b) => b.turns.some((x) => !ENDED.has(x.state)))) {
        if (held === null || t - held >= AGAIN_MS) { await act('hold', HOLD, { for_s: LASTS_S, why: 'a bot works' }); held = t; }
      } else if (held !== null) { await drop(HOLD); held = null; }
      const times = all.flatMap((b) => b.routines).filter((r) => r.state === 'active' && r.next_at).map((r) => Date.parse(r.next_at));
      const at = times.length ? Math.min(...times) : null;
      if (at === null) { if (next) { await drop(NEXT); next = null; } } else if (!next || next.at !== at || t - next.said >= 10 * AGAIN_MS) {
        if (at > t) await act('wake', NEXT, { at: new Date(at).toISOString() }); // else it is due, and the box is awake for it
        next = { at, said: t };
      }
      lost = false;
    } catch (err) {
      held = null; // it is said again as soon as the core is there
      next = null;
      if (!lost) log(`the core does not hear what the bots need: ${err.message}`);
      lost = true;
    } finally { busy = false; }
  }
  return { look, start() { look(); timer = setInterval(look, everyMs); timer.unref(); }, stop() { clearInterval(timer); core.close(); } };
}
