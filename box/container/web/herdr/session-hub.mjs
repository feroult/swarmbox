// Resident event hub: snapshot broadcasting, and the turns of the bot as they are written (/ws/events).

import { createHash } from 'node:crypto';
import {
  HOME,
  activeTab,
  detectTerminalAgent,
  listInstalledAgents,
  readSavedTheme,
  readWorktreePrefs,
} from './hc-client.mjs';
import { enrichTerminalsWithRepo } from './repo-discovery.mjs';
import { stuckThresholdMs } from './agents.mjs';
import { botsOf, joined } from './bots-link.mjs';
import { chatsOf } from './chat-link.mjs';
import { followSettings } from './settings-file.mjs';
import { readStackLoading } from './stack-loading.mjs';

const withAgent = (t) => ({ ...t, agent: detectTerminalAgent(t) || (t.labels && t.labels['swarmbox.agent']) || '' });

export function createSessionHub({ hc, eventClients = new Set(), worktrees, sessions, ptyBridge, options = {} }) {
  let currentTheme = readSavedTheme();
  let lastBroadcastHash = '';
  let lastSentHash = '';
  const pollMs = options.sysopPollMs || 600;
  // The prompts sent to each agent tab (prompt-store.mjs): the newest one of each in every snapshot, the list on request
  const promptStore = options.promptStore || null;
  // The order of the agent list (layout-store.mjs) and the last answer of each quiet agent (last-reply.mjs), in every snapshot
  const layoutStore = options.layoutStore || null;
  const replyReader = options.replyReader || null;

  // the newest message of every tab: a terminal's from its store, a chat's from the chat
  const lastPrompts = (terms) => ({ ...(promptStore ? promptStore.lastByTab(terms) : {}), ...chatsOf(hc).prompts() });

  function buildSnapshot(extra = {}) {
    const rawTerminals = hc.listSnapshot();
    const terminals = enrichTerminalsWithRepo(rawTerminals);
    const sysop = botsOf(hc).panel(rawTerminals);
    const parked = sessions.parked();
    const pending = worktrees.pending(rawTerminals);
    const worktree_prefs = readWorktreePrefs();
    const installed_agents = listInstalledAgents();
    const repo_statuses = worktrees.repositories();
    // The bot's line about each tab.
    const summaries = botsOf(hc).summaries();
    // the tabs whose shell is loading a project's environment (bashrc.sh's marks): the Studio's loader covers them
    const stack_loading = readStackLoading(rawTerminals);
    // the working agents that have been silent too long: a "possibly stuck" state, never an automatic action (docs/stuck-detector.md)
    const stuck = sessions.stuck(rawTerminals);
    // what each agent that waits asks, in one line
    const asks = sessions.asks(rawTerminals);
    const stuck_minutes = stuckThresholdMs() / 60000;
    // the agent tabs (a label is enough: a tab whose agent has not started yet keeps its place)
    const agentTabs = terminals.filter((t) => detectTerminalAgent(t) || (t.labels && t.labels['swarmbox.agent']));
    if (layoutStore) layoutStore.sync(agentTabs);
    const quietTabs = agentTabs
      .filter((t) => t.kind !== 'chat' && t.status && (t.status.state === 'done' || t.status.state === 'idle'))
      .map(withAgent);
    return {
      ...extra,
      terminals,
      ...activeTab(),
      sysop,
      theme: currentTheme,
      parked,
      worktrees: pending,
      repo_statuses,
      worktree_prefs,
      installed_agents,
      chat: chatsOf(hc).up,
      summaries,
      asks,
      stack_loading,
      stuck,
      stuck_minutes,
      prompts: lastPrompts(rawTerminals),
      layout: layoutStore ? layoutStore.get() : null,
      replies: { ...(replyReader ? replyReader.replies(quietTabs) : {}), ...chatsOf(hc).replies() },
      home: HOME,
    };
  }

  // The links of a tab's answers (last-reply.mjs), for the page to give back to a terminal whose replay lost them
  function answerLinks(address) {
    if (!replyReader || !replyReader.links) return [];
    return replyReader.links(address, hc.listSnapshot().filter((t) => t.state === 'live').map(withAgent).filter((t) => t.agent));
  }

  // A prompt the user sent to a tab (`src`: terminal, studio or sysop): kept for an agent tab only, and the newest of each tab goes to
  // every page at once. False when nothing was kept (no such tab, a shell, the same text again).
  function recordPrompt(termId, text, src = 'terminal') {
    if (!promptStore) return false;
    const t = hc.terminals.get(termId);
    // a chat keeps its own messages
    if (!t || t.kind === 'chat' || t.state !== 'live' || !detectTerminalAgent(t)) return false;
    if (!promptStore.add(t, text, src)) return false;
    broadcast({ type: 'prompts', prompts: lastPrompts(hc.listSnapshot()) });
    return true;
  }

  // A move, a fold or a preference of the agent list (PATCH /api/layout): every page gets the new layout at once
  function patchLayout(body) {
    if (!layoutStore) return null;
    if (layoutStore.patch(body)) broadcast({ type: 'layout', layout: layoutStore.get() });
    return layoutStore.get();
  }

  async function promptList(termId) {
    const t = hc.terminals.get(termId);
    if (t && t.kind === 'chat') return chatsOf(hc).promptList(termId);
    return t && promptStore ? promptStore.list(t) : [];
  }

  function broadcast(payload) {
    const raw = JSON.stringify(payload);
    for (const ws of eventClients) {
      if (ws.readyState === 1) ws.send(raw);
    }
  }

  function snapshotHash(snap) {
    const payload = JSON.stringify({
      sysop: snap.sysop,
      theme: snap.theme,
      active: snap.active,
      parked: snap.parked,
      worktrees: snap.worktrees,
      repo_statuses: snap.repo_statuses,
      chat: snap.chat,
      summaries: snap.summaries,
      stack_loading: snap.stack_loading,
      stuck: snap.stuck,
      asks: snap.asks,
    });
    return createHash('sha256').update(payload).digest('hex');
  }

  // all of a snapshot the pages and the journal read (its type and the event that brought it aside): equal means nothing to send
  function sentHash(snap) {
    const { type: _type, event: _event, ...rest } = snap;
    return createHash('sha256').update(JSON.stringify(rest)).digest('hex');
  }

  function sendSnapshot(snap) {
    lastBroadcastHash = snapshotHash(snap);
    lastSentHash = sentHash(snap);
    broadcast(snap);
  }

  hc.on('snapshot', () => {
    sendSnapshot(buildSnapshot({ type: 'snapshot' }));
  });

  // hc events come in bursts (a status tick of every agent, a resize, a tab opening): the pages get one
  // snapshot per burst, built BURST_MS after its last event, or BURST_MAX_MS after its first while a steady stream goes on, and
  // only when something they show changed
  const BURST_MS = options.burstMs || 75;
  const BURST_MAX_MS = options.burstMaxMs || 250;
  let burstTimer = null;
  let burstStart = 0;
  let burstEvent = null;

  function flushBurst() {
    if (burstTimer) { clearTimeout(burstTimer); burstTimer = null; }
    const event = burstEvent;
    burstEvent = null;
    burstStart = 0;
    const snap = buildSnapshot({ type: 'event', event });
    if (sentHash(snap) === lastSentHash) return;
    sendSnapshot(snap);
  }

  function queueBurst(event) {
    const now = Date.now();
    burstEvent = event;
    if (!burstStart) burstStart = now;
    if (burstTimer) clearTimeout(burstTimer);
    burstTimer = setTimeout(flushBurst, Math.max(0, Math.min(BURST_MS, burstStart + BURST_MAX_MS - now)));
  }

  hc.on('hc-event', ({ event }) => {
    if (ptyBridge && typeof ptyBridge.onSizeEvent === 'function') {
      ptyBridge.onSizeEvent(event);
    }
    queueBurst(event);
  });

  // The settings of the box and what only time changes; broadcast only on actual changes.
  // Every 4th tick (~2.4s) when a browser is open, also refresh live foreground cwd/metadata.
  let pollTick = 0;
  const sysopTimer = setInterval(() => {
    if (followSettings()) { chatsOf(hc).refresh(); } // the Chat comes or goes
    const diskTheme = readSavedTheme();
    const themeChanged = diskTheme !== currentTheme;
    if (themeChanged) currentTheme = diskTheme;
    if (eventClients.size === 0) return; // polled while someone looks
    pollTick = (pollTick + 1) % 8;
    if (pollTick % 4 === 0 && typeof hc.refreshTerminals === 'function') {
      hc.refreshTerminals();
    }
    if (pollTick === 0) {
      worktrees.refresh();
      worktrees.refreshRepositories(hc.listSnapshot());
    }
    const snap = buildSnapshot({ type: themeChanged ? 'theme' : 'sysop' });
    const h = snapshotHash(snap);
    if (h !== lastBroadcastHash) sendSnapshot(snap);
  }, pollMs);
  if (sysopTimer.unref) sysopTimer.unref();

  // What the bot does comes by itself (bots-link.mjs): a change of its view brings a snapshot, one for a burst of them; a turn being written goes to
  // every page as `sysop_events`, piece by piece, and a page that connects gets the turn so far (`replay`) after its snapshot.
  const LIVE_BACKLOG = 1 << 20;          // bytes a page may have queued before its events are held and joined
  const LIVE_HELD = 5000;
  const bots = botsOf(hc);
  let botTimer = null;

  bots.changed = () => {
    if (eventClients.size === 0 || botTimer) return;
    botTimer = setTimeout(() => {
      botTimer = null;
      const snap = buildSnapshot({ type: 'sysop' });
      if (snapshotHash(snap) !== lastBroadcastHash) sendSnapshot(snap);
    }, options.botBurstMs ?? 25);
  };
  bots.live = ({ turn, events, whole }) => { for (const ws of eventClients) sendLive(ws, turn, events, whole); };

  const sendTurn = (ws, gid, { events, replay }) => ws.send(JSON.stringify({ type: 'sysop_events', gid, events, ...(replay ? { replay } : {}) }));

  function sendLive(ws, gid, events, replay) {
    if (ws.readyState !== 1) return;
    if (!ws._held && ws.bufferedAmount <= LIVE_BACKLOG) { sendTurn(ws, gid, { events, replay }); return; }
    // a slow page: its events wait, joined, until its buffer drains (never block, never grow without bound)
    ws._held ||= new Map();
    const had = replay ? null : ws._held.get(gid);
    ws._held.set(gid, { events: joined([...(had ? had.events : []), ...events]).slice(-LIVE_HELD), replay: replay || Boolean(had && had.replay) });
    if (ws._drain) return;
    ws._drain = setInterval(() => {
      if (ws.readyState === 1 && ws.bufferedAmount > LIVE_BACKLOG) return;
      const held = ws._held;
      dropHeld(ws);
      if (ws.readyState === 1) for (const [id, turn] of held) sendTurn(ws, id, turn);
    }, 100);
    ws._drain.unref();
  }

  function dropHeld(ws) {
    clearInterval(ws._drain);
    ws._drain = null;
    ws._held = null;
  }

  function handleEventsConnection(ws, url) {
    ws._clientId = (url.searchParams.get('clientId') || '').slice(0, 64) || null;
    eventClients.add(ws);
    bots.watch(true);
    if (options.onStudioConnect) {
      try { options.onStudioConnect(ws); } catch (_) {}
    }
    ws.send(JSON.stringify(buildSnapshot({ type: 'snapshot' })));
    for (const { turn, events } of bots.begun()) sendTurn(ws, turn, { events, replay: true });
    if (typeof hc.refreshTerminals === 'function') hc.refreshTerminals();
    ws.on('message', (raw) => {
      let msg = null;
      try { msg = JSON.parse(String(raw)); } catch (_) { return; }
      if (!msg || typeof msg !== 'object') return;
      // the page asks whether the box answers, as it comes back into view (public/app/conn-probe.js): a pong, at once
      if (msg.type === 'ping') {
        const id = typeof msg.id === 'string' ? msg.id.slice(0, 32) : null;
        try { ws.send(JSON.stringify(id ? { type: 'pong', id } : { type: 'pong' })); } catch (_) {}
        return;
      }
      if (msg.type === 'presence' && (msg.state === 'foreground' || msg.state === 'background')) {
        if (options.onStudioPresence) {
          try {
            options.onStudioPresence(ws, {
              state: msg.state,
              agentId: typeof msg.agent_id === 'string' ? msg.agent_id : null,
              // a page whose socket came back by itself says where it is again: not a change a person made (presence.mjs)
              quiet: msg.quiet === true,
            });
          } catch (_) {}
        }
        return;
      }
      if (msg.type === 'focus') {
        const focused = msg.focused !== false;
        if (options.onStudioPresence) {
          try {
            options.onStudioPresence(ws, {
              state: focused ? 'foreground' : 'background',
              agentId: focused && typeof msg.agent_id === 'string' ? msg.agent_id : null,
            });
          } catch (_) {}
        }
      }
    });
    ws.on('close', () => {
      dropHeld(ws);
      eventClients.delete(ws);
      if (eventClients.size === 0) bots.watch(false);
      if (options.onStudioDisconnect) {
        try { options.onStudioDisconnect(ws); } catch (_) {}
      }
    });
  }

  function stop() {
    clearInterval(sysopTimer);
    if (burstTimer) { clearTimeout(burstTimer); burstTimer = null; }
    clearTimeout(botTimer);
    bots.changed = () => {};
    for (const ws of eventClients) {
      dropHeld(ws);
      if (options.onStudioDisconnect) {
        try { options.onStudioDisconnect(ws); } catch (_) {}
      }
      try { ws.close(); } catch (_) {}
    }
  }

  return {
    eventClients,
    getTheme: () => currentTheme,
    refreshTheme: () => { currentTheme = readSavedTheme(); return currentTheme; },
    buildSnapshot,
    broadcast,
    recordPrompt,
    answerLinks,
    promptList,
    patchLayout,
    handleEventsConnection,
    stop,
  };
}
