// addons-status.mjs: what the Web Studio knows of the installs of WITH at box start. serve step 12 (`swarmbox-addon startup`) keeps a
// record of them in <SB_RUN_DIR>/addons.json (docs/design.md, "Step 12 and its record"): per addon queued, installing, installed or
// failed. An agent of WITH that is still on its way is shown as such ("Queued", "Installing…"), never as absent.
import fs from 'node:fs';
import path from 'node:path';

import { listAgents } from './agents.mjs';

const PENDING = new Set(['queued', 'installing', 'failed']);

export function addonsStatusFile(env = process.env) {
  return path.join(env.SB_RUN_DIR || env.SWARMBOX_TEST_RUN_DIR || '/tmp/swarmbox', 'addons.json');
}

// readAddonsStatus(env) -> the record, or null when there is none (an older image, or a box before step 11) or it cannot be read.
export function readAddonsStatus(env = process.env) {
  try {
    const d = JSON.parse(fs.readFileSync(addonsStatusFile(env), 'utf8'));
    return d && typeof d === 'object' && Array.isArray(d.addons) ? d : null;
  } catch (_) {
    return null;
  }
}

// installStates(env, agents) -> Map agent id -> 'queued' | 'installing' | 'failed', for the agents whose addon is not installed and
// whose install at box start has not ended well. An installed agent is never in it (its install may have been done by hand).
export function installStates(env = process.env, agents = null) {
  const out = new Map();
  const rec = readAddonsStatus(env);
  if (!rec) return out;
  const byAddon = new Map();
  for (const a of rec.addons) {
    if (a && typeof a.name === 'string' && PENDING.has(a.state)) byAddon.set(a.name, a.state);
  }
  if (!byAddon.size) return out;
  for (const ag of agents || listAgents(env)) {
    if (ag.installed) continue;
    const st = byAddon.get(ag.addon);
    if (st) out.set(ag.id, st);
  }
  return out;
}
