// The wakes of swarmbox-power (box/docs/power.md): at its time, by the wall clock, a wake's text is typed into its tab.
//
// `swarmbox power wake --in 20m TEXT` writes <SB_RUN_DIR>/power/wakes/<id>.json {"id", "made", "at", "tab", "text"} (epoch seconds).
// An agent's own timers count only the time the VM is awake, so they stop while it sleeps; the host wakes the VM for next_wake_at,
// which counts the wakes, and this gateway, which runs as long as the box does, types the text for it:
//
//   * every EVERY_MS, each wake whose time has come is sent with `swarmbox-tabs send TAB --run TEXT` (--slash when the text starts
//     with "/" or "!": the agent asked for it in its own tab);
//   * sent, or its tab gone (no_such_tab): the file is removed;
//   * the agent busy, a dialog open, any other failure: it is tried again at the next tick, until MISS_AFTER_MS after its time,
//     when it is dropped.
//
// The text and the tab never leave the box: the log names the wake's id only.

import fs from 'node:fs';
import path from 'node:path';
import { execFile } from 'node:child_process';

export const EVERY_MS = 10_000;
export const MISS_AFTER_MS = 3_600_000;
const ID_RE = /^w[0-9a-f]{8}$/;
const TAB_RE = /^(?:t[0-9a-z]+|c[0-9]+)$/;

/** Runs `swarmbox-tabs ARGS`; resolves {ok: true} or {err: code}. */
export function runTabsSend(args, { env = process.env, timeoutMs = 30_000 } = {}) {
  return new Promise((resolve) => {
    execFile(env.SWARMBOX_POWER_TABS_CMD || 'swarmbox-tabs', args, { env, timeout: timeoutMs, maxBuffer: 1 << 20 }, (err, stdout) => {
      let out = null;
      try {
        out = JSON.parse(String(stdout || ''));
      } catch (_) {}
      if (!err && out && out.ok) resolve({ ok: true });
      else resolve({ err: (out && out.err) || 'failed' });
    });
  });
}

export function createPowerWakes({
  env = process.env,
  now = () => Date.now(),
  send = (args) => runTabsSend(args, { env }),
  everyMs = EVERY_MS,
  missAfterMs = MISS_AFTER_MS,
  log = console.log,
} = {}) {
  const dir = path.join(env.SB_RUN_DIR || env.SWARMBOX_TEST_RUN_DIR || '/tmp/swarmbox', 'power', 'wakes');
  const busy = new Set(); // ids being sent
  let timer = null;

  const drop = (file) => {
    try {
      fs.rmSync(file, { force: true });
    } catch (_) {}
  };

  /** One look: sends the wakes whose time has come. Resolves when they were all tried. */
  async function tick() {
    let names = [];
    try {
      names = fs.readdirSync(dir).filter((n) => n.endsWith('.json'));
    } catch (_) {
      return;
    }
    const t = now();
    const jobs = [];
    for (const name of names) {
      const file = path.join(dir, name);
      const id = name.slice(0, -'.json'.length);
      if (!ID_RE.test(id) || busy.has(id)) continue;
      let w = null;
      try {
        w = JSON.parse(fs.readFileSync(file, 'utf8'));
      } catch (_) {
        continue; // being written
      }
      const atMs = Number(w && w.at) * 1000;
      if (!Number.isFinite(atMs) || typeof w.text !== 'string' || !w.text || !TAB_RE.test(String(w.tab || ''))) {
        drop(file);
        continue;
      }
      if (atMs > t) continue;
      if (t - atMs > missAfterMs) {
        log(`power: wake ${id} dropped: not delivered within an hour of its time`);
        drop(file);
        continue;
      }
      busy.add(id);
      const args = ['send', w.tab, '--run', w.text];
      if (/^[/!]/.test(w.text)) args.push('--slash');
      jobs.push(
        Promise.resolve(send(args))
          .then((r) => {
            if (r && r.ok) {
              drop(file);
            } else if (r && r.err === 'no_such_tab') {
              log(`power: wake ${id} dropped: its tab is gone`);
              drop(file);
            }
          })
          .catch(() => {})
          .finally(() => busy.delete(id)),
      );
    }
    await Promise.all(jobs);
  }

  return {
    dir,
    tick,
    start() {
      if (timer) return;
      timer = setInterval(() => {
        tick().catch(() => {});
      }, everyMs);
      if (timer.unref) timer.unref();
    },
    stop() {
      if (timer) clearInterval(timer);
      timer = null;
    },
  };
}
