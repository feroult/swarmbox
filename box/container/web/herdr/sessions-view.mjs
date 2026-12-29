// The sessions of the box that have no terminal now, as the Studio shows them under its tabs: a copy of what the core says of the parked ones. A tab
// itself is a terminal or a chat, and names its session in the label `swarmbox.session`.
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
  const view = {
    refresh: () => core.sessions().then((list) => { all = new Map(list.map((s) => [s.id, s])); show(); }, () => {}),
    told(e) {
      const { session } = e.data;
      const was = all.get(session.id);
      if (was && was.revision >= session.revision) return;
      if (session.state === 'closed') all.delete(session.id); else all.set(session.id, session);
      if ([was, session].some((s) => s && s.state === 'parked')) show();
    },
    get: (id) => all.get(id) || null,
    parked: () => [...all.values()].filter((s) => s.state === 'parked').map(parked),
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
