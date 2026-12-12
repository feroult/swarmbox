// What swarmbox-power reads from the gateway (box/docs/power.md): whether a person looks at the box, and whether a preview is visited.
//
//   <SB_RUN_DIR>/power/presence.json  {"until": S, "active_at": S}  while a Web Studio (/ws/events) or app (/m/v1/events/ws) client is
//                                     in the foreground: renewed every RENEW_MS, so a gateway that stops leaves it stale within
//                                     UNTIL_S; active_at is when a foreground client last changed its presence (shown, focused, an
//                                     agent opened; not a socket that reconnected by itself). Removed when no client is in the
//                                     foreground.
//   <SB_RUN_DIR>/power/traffic.json   {"at": S}  the last request to a preview, written at most once every TRAFFIC_EVERY_MS.
//
// Times are epoch seconds. Nothing else is written: no client, device, agent or path.

import fs from 'node:fs';
import path from 'node:path';

export const UNTIL_S = 30;
export const RENEW_MS = 20_000;
export const TRAFFIC_EVERY_MS = 10_000;

export function createPowerPresence({
  env = process.env,
  now = () => Date.now(),
  renewMs = RENEW_MS,
  trafficEveryMs = TRAFFIC_EVERY_MS,
  log = console.log,
} = {}) {
  const dir = path.join(env.SB_RUN_DIR || env.SWARMBOX_TEST_RUN_DIR || '/tmp/swarmbox', 'power');
  const presenceFile = path.join(dir, 'presence.json');
  const trafficFile = path.join(dir, 'traffic.json');
  const clients = new Map(); // ws -> 'foreground' | 'background'
  let activeAt = null; // ms: the last change of a foreground client
  let renew = null;
  let lastTraffic = -Infinity;

  const write = (file, obj) => {
    try {
      fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
      const tmp = `${file}.${process.pid}.tmp`;
      fs.writeFileSync(tmp, `${JSON.stringify(obj)}\n`, { mode: 0o600 });
      fs.renameSync(tmp, file);
    } catch (err) {
      log(`power: ${path.basename(file)} not written: ${err && err.message ? err.message : err}`);
    }
  };
  const seconds = (ms) => Math.floor(ms / 1000);
  const writePresence = () => write(presenceFile, { until: seconds(now()) + UNTIL_S, active_at: seconds(activeAt) });
  const anyForeground = () => [...clients.values()].includes('foreground');

  function sync() {
    if (anyForeground()) {
      writePresence();
      if (!renew) {
        renew = setInterval(writePresence, renewMs);
        if (renew.unref) renew.unref();
      }
      return;
    }
    if (renew) clearInterval(renew);
    renew = null;
    try {
      fs.rmSync(presenceFile, { force: true });
    } catch (_) {}
  }

  return {
    presenceFile,
    trafficFile,
    /** A client said where it is: 'foreground' or 'background'. quiet: it only says it again (its socket came back by itself, after
     *  the box slept or the network blinked), which keeps it in the foreground without counting as a change: a page left open does not
     *  keep the box awake each time it reconnects. */
    set(ws, { state, quiet = false } = {}) {
      const st = state === 'foreground' ? 'foreground' : 'background';
      clients.set(ws, st);
      if (st === 'foreground' && !quiet) activeAt = now();
      sync();
    },
    remove(ws) {
      if (!clients.delete(ws)) return;
      sync();
    },
    /** A request reached a preview. */
    traffic() {
      const t = now();
      if (t - lastTraffic < trafficEveryMs) return;
      lastTraffic = t;
      write(trafficFile, { at: seconds(t) });
    },
    stop() {
      if (renew) clearInterval(renew);
      renew = null;
      clients.clear();
      try {
        fs.rmSync(presenceFile, { force: true });
      } catch (_) {}
    },
  };
}
