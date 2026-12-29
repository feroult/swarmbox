// The sessions of the box as the core says them, for what the Studio does not see in a tab: the parked ones, which have none, what an agent asks and
// since when it gives no sign of life. A tab is a terminal or a chat, and names its session in the label `swarmbox.session`.
import fs from 'node:fs';
import path from 'node:path';
import { HOME } from './tab-facts.mjs';

const NAMED_MS = 4000; // the core names a new terminal within one look at them

/** `core`: { sessions(), act(id, action) } (blocks.mjs); `labels(address)`: those of a tab, or null when it is gone. */
export function createSessionsView({ core, labels, show, home = HOME, waitMs = NAMED_MS }) {
  let all = new Map();
  const parked = (s) => {
    const cwd = path.join(s.folder.root === 'home' ? home : '/', s.folder.path);
    return { id: s.id, title: s.title, agent: s.agent || 'shell', cwd, worktree: s.worktree, missing_cwd: !fs.existsSync(cwd) };
  };
  const byTab = (tabs, of) => Object.fromEntries((tabs || []).map((t) => [t.address, of(all.get((t.labels || {})['swarmbox.session']))]).filter(([, v]) => v));
  const view = {
    refresh: () => core.sessions().then((list) => { all = new Map(list.map((s) => [s.id, s])); show(); }, () => {}),
    told(e) {
      const { session } = e.data;
      const was = all.get(session.id);
      if (was && was.revision >= session.revision) return;
      if (session.state === 'closed') all.delete(session.id); else all.set(session.id, session);
      const shown = (s) => JSON.stringify(s ? [s.state === 'parked' ? s : null, s.waits_for, s.stuck_since] : [null, null, null]);
      if (shown(was) !== shown(session)) show();
    },
    get: (id) => all.get(id) || null,
    parked: () => [...all.values()].filter((s) => s.state === 'parked').map(parked),
    /** { tab: what its agent asks } and { tab: { since_ms } } of the stuck ones (docs/stuck-detector.md). */
    asks: (tabs) => byTab(tabs, (s) => s && s.waits_for),
    stuck: (tabs) => byTab(tabs, (s) => s && s.stuck_since && { since_ms: Date.parse(s.stuck_since) }),
    /** The session of a tab: null when the tab is gone, '' when the core has not named it in time (it is away). */
    async of(address) {
      for (const until = Date.now() + waitMs; ; await new Promise((ok) => { setTimeout(ok, 50); })) {
        const l = labels(address);
        if (!l) return null;
        if (l['swarmbox.session']) return l['swarmbox.session'];
        if (Date.now() > until) return '';
      }
    },
    /** What it did is here with the answer, before the event of it. */
    async act(id, action) { const o = await core.act(id, action); view.told({ data: o }); return o; },
  };
  return view;
}
