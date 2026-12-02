// The tabs whose shell is loading the environment of a project with a stack (docs/stacks-design.md, section 7.1). bashrc.sh leaves
// $SB_RUN_DIR/stack-loading/<tab> ("<project>\t<start, epoch s>") while a first load (devenv evaluating a folder it has never seen,
// such as a new worktree) takes more than a second, and removes it when the load ends. The Studio covers that tab's terminal with its
// loader meanwhile.

import fs from 'node:fs';
import path from 'node:path';
import { SB_RUN_DIR } from './hc-client.mjs';

// a mark older than this is a shell that died without removing it (a load that long is announced by direnv itself)
export const STACK_LOADING_MAX_MS = 10 * 60 * 1000;

// readStackLoading(terminals) -> { <tab address>: { project, at (ms) } } for the live tabs that have a mark
export function readStackLoading(terminals, dir = path.join(SB_RUN_DIR, 'stack-loading'), now = Date.now()) {
  let names;
  try {
    names = fs.readdirSync(dir);
  } catch (_) {
    return {};
  }
  if (names.length === 0) return {};
  const live = new Set((terminals || []).map((t) => t && t.address).filter(Boolean));
  const out = {};
  for (const name of names) {
    if (!live.has(name)) continue;
    let text;
    try {
      text = fs.readFileSync(path.join(dir, name), 'utf8');
    } catch (_) {
      continue;
    }
    const [project, start] = text.split('\n', 1)[0].split('\t');
    const at = Number(start) * 1000;
    if (!project || !Number.isFinite(at) || now - at > STACK_LOADING_MAX_MS) continue;
    out[name] = { project: project.replace(/[\u0000-\u001f\u007f]/g, '').slice(0, 120), at };
  }
  return out;
}
