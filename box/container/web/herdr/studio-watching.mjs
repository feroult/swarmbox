// While a Web Studio is open, $SB_RUN_DIR/sysop/watching.json says so: the sysop writes its summaries of the tabs only for somebody who reads
// them (swarmbox_sysop/summary.py).

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

/** While a client watches, `watching.json` says so until this many seconds from now. */
export const WATCHING_SECONDS = 30;
export const WATCHING_RENEW_MS = 20_000;

/** Keeps the file alive while any `/ws/events` client is connected. */
export function createStudioWatching({
  env = process.env,
  watchRenewMs = WATCHING_RENEW_MS,
  log = console.log,
} = {}) {
  const runDir = env.SB_RUN_DIR || env.SWARMBOX_TEST_RUN_DIR || '/tmp/swarmbox';
  const watchingFile = path.join(runDir, 'sysop', 'watching.json');
  const sockets = new Set();
  let renew = null;

  const writeWatching = () => {
    try {
      const dir = path.dirname(watchingFile);
      fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
      fs.chmodSync(dir, 0o700);
      const tmp = `${watchingFile}.${process.pid}.tmp`;
      fs.writeFileSync(tmp, `${JSON.stringify({ until: Math.floor(Date.now() / 1000) + WATCHING_SECONDS })}\n`, { mode: 0o600 });
      fs.renameSync(tmp, watchingFile);
    } catch (err) {
      log(`studio: watching.json not written: ${err && err.message ? err.message : err}`);
    }
  };

  const ensureWatching = () => {
    if (renew) return;
    writeWatching();
    renew = setInterval(writeWatching, watchRenewMs);
    if (renew.unref) renew.unref();
  };

  const clearWatching = () => {
    if (renew) clearInterval(renew);
    renew = null;
    try {
      fs.rmSync(watchingFile, { force: true });
    } catch (_) {}
  };

  return {
    watchingFile,
    watch(ws) {
      sockets.add(ws);
      ensureWatching();
    },
    unwatch(ws) {
      sockets.delete(ws);
      if (sockets.size === 0) clearWatching();
    },
    stop() {
      const had = sockets.size > 0 || renew !== null;
      sockets.clear();
      if (had) clearWatching();
    },
  };
}
