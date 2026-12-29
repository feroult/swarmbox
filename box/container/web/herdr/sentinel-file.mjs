import fs from 'node:fs';
import path from 'node:path';
import { readJsonSafe } from './state-file.mjs';

const SB_RUN_DIR = process.env.SB_RUN_DIR || process.env.SWARMBOX_TEST_RUN_DIR || '/tmp/swarmbox';

// The sentinel's live state (<SB_RUN_DIR>/sysop/sentinel.json): open dialogs, stalled tabs, and throttled pulses.
// Cached by mtime/size/ino; a missing or broken file is empty state.
const EMPTY_SENTINEL = Object.freeze({ dialogs: {}, stalled: {}, pulses: {} });
let sentinelCache = { key: '', data: EMPTY_SENTINEL };

export function readSentinel(file = path.join(SB_RUN_DIR, 'sysop', 'sentinel.json')) {
  let st;
  try {
    st = fs.statSync(file);
  } catch (_) {
    sentinelCache = { key: '', data: EMPTY_SENTINEL };
    return sentinelCache.data;
  }
  const key = `${file}:${st.mtimeMs}:${st.size}:${st.ino}`;
  if (key === sentinelCache.key) return sentinelCache.data;
  const d = st.size <= 4 * 1024 * 1024 ? readJsonSafe(file) : null;
  const isObj = (v) => Boolean(v && typeof v === 'object' && !Array.isArray(v));
  const data = d && typeof d === 'object' && d.schema === 1
    ? {
        dialogs: isObj(d.dialogs) ? d.dialogs : {},
        stalled: isObj(d.stalled) ? d.stalled : {},
        pulses: isObj(d.pulses) ? d.pulses : {},
      }
    : EMPTY_SENTINEL;
  sentinelCache = { key, data };
  return data;
}
