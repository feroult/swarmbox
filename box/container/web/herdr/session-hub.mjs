// Resident event hub & session keeper: auto-pinning agent sessions, bus tab events,
// snapshot broadcasting, sysop/theme polling, and live goal event streaming (/ws/events).

import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import {
  HOME,
  buildPinsSnapshot,
  cleanSessionTitle,
  compactEvents,
  defaultTitleForPath,
  detectLiveAgent,
  activeTab,
  givenTabName,
  detectTerminalAgent,
  isHiddenTerminal,
  listInstalledAgents,
  makePinId,
  publishTabEvent,
  readPins,
  readSavedTheme,
  readSentinel,
  readSessionPrefs,
  readSummaries,
  readSysopSnapshot,
  readWorktreePrefs,
  releaseSysopLiveTail,
  syncPinsFromTerminals,
  sysopLiveTail,
  terminalCwd,
  writePins,
} from './hc-client.mjs';
import { enrichTerminalsWithRepo } from './repo-discovery.mjs';
import { statusSeen, stuckOf, stuckThresholdMs, transcriptMtimeMs } from './agents.mjs';
import { chatsOf } from './chat-link.mjs';
import { readStackLoading } from './stack-loading.mjs';

// stuckTerminals(terms, now, env) -> { address: { since_ms } } for the agents that say `working` and whose status (state, progress or
// message: statusSeen) and transcript have not moved for SWARMBOX_STUCK_MINUTES (docs/stuck-detector.md). Only `since_ms` goes to the
// pages (each one counts the minutes itself), so a quiet tab does not change the snapshot every tick. mtimeOf(address, env) reads a
// transcript's time (the hub caches it); seen (a Map) keeps each tab's status fingerprint between calls.
export function stuckTerminals(terms, now = Date.now(), env = process.env, mtimeOf = transcriptMtimeMs, seen = null) {
  const threshold = stuckThresholdMs(env);
  const out = {};
  if (!threshold) return out;
  for (const t of terms || []) {
    if (!t || !t.address || !t.status || t.status.state !== 'working') continue;
    const s = stuckOf(t.status, t.status_ms, mtimeOf(t.address, env), now, threshold, statusSeen(t.address, t.status, t.status_ms, now, env, seen));
    if (s) out[t.address] = { since_ms: s.since_ms };
  }
  return out;
}

const withAgent = (t) => ({ ...t, agent: detectTerminalAgent(t) || (t.labels && t.labels['swarmbox.agent']) || '' });

export function createSessionHub({ hc, eventClients = new Set(), worktreeHub, ptyBridge, options = {} }) {
  let currentTheme = readSavedTheme();
  let lastBroadcastHash = '';
  let lastSentHash = '';
  const lastTabCwd = new Map();
  const lastTabState = new Map();
  const pollMs = options.sysopPollMs || 600;
  // The prompts sent to each agent tab (prompt-store.mjs): the newest one of each in every snapshot, the list on request
  const promptStore = options.promptStore || null;
  // The order of the agent list (layout-store.mjs) and the last answer of each quiet agent (last-reply.mjs), in every snapshot
  const layoutStore = options.layoutStore || null;
  const replyReader = options.replyReader || null;

  // The stuck check reads each working tab's transcript time (a session file and a stat): kept per tab for about a poll interval, so a
  // burst of events or a poll right after one reads it once
  const mtimeCache = new Map();
  const seenCache = new Map();
  function cachedTranscriptMtime(address, env) {
    const chat = chatsOf(hc).chat(address);
    if (chat) return chat.last_ms || 0;
    const now = Date.now();
    const hit = mtimeCache.get(address);
    if (hit && now - hit.at < pollMs) return hit.value;
    const value = transcriptMtimeMs(address, env);
    mtimeCache.set(address, { at: now, value });
    return value;
  }
  // With the caches go the last cwd and state seen per tab: a tab that is gone keeps no entry in any of the four.
  function pruneMtimeCache(terms) {
    if (mtimeCache.size === 0 && seenCache.size === 0 && lastTabCwd.size === 0 && lastTabState.size === 0) return;
    const live = new Set((terms || []).map((t) => t && t.address));
    for (const map of [mtimeCache, seenCache, lastTabCwd, lastTabState]) {
      for (const k of map.keys()) if (!live.has(k)) map.delete(k);
    }
  }

  // the newest message of every tab: a terminal's from its store, a chat's from the chat
  const lastPrompts = (terms) => ({ ...(promptStore ? promptStore.lastByTab(terms) : {}), ...chatsOf(hc).prompts() });

  function buildSnapshot(extra = {}) {
    const rawTerminals = hc.listSnapshot();
    const terminals = enrichTerminalsWithRepo(rawTerminals);
    const sysop = readSysopSnapshot(rawTerminals);
    const pins = buildPinsSnapshot(rawTerminals);
    const worktrees = worktreeHub.pendingWorktreesFor(rawTerminals, pins);
    const worktree_prefs = readWorktreePrefs();
    const session_prefs = readSessionPrefs();
    const installed_agents = listInstalledAgents();
    const repo_statuses = worktreeHub.buildRepoStatusesSnapshot(rawTerminals);
    // The sysop's summary of each tab (N2) and sentinel state (dialogs, stalled, pulses).
    const summaries = readSummaries();
    const sentinel = readSentinel();
    // the tabs whose shell is loading a project's environment (bashrc.sh's marks): the Studio's loader covers them
    const stack_loading = readStackLoading(rawTerminals);
    // the working agents that have been silent too long: a "possibly stuck" state, never an automatic action (docs/stuck-detector.md)
    const stuck = stuckTerminals(rawTerminals, Date.now(), process.env, cachedTranscriptMtime, seenCache);
    pruneMtimeCache(rawTerminals);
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
      pins,
      worktrees,
      repo_statuses,
      worktree_prefs,
      session_prefs,
      installed_agents,
      chat: chatsOf(hc).up,
      summaries,
      sentinel,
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

  // A prompt the user sent to a tab (`src`: terminal, studio, mobile or sysop): kept for an agent tab only, and the newest of each tab goes to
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
    // The mobile side's journal follows the same changes (routes-mobile.mjs); it never breaks a broadcast.
    if (options.onBroadcast) {
      try { options.onBroadcast(payload); } catch (_) {}
    }
  }

  function emitBusTabEvents(ev, terminals) {
    const type = ev && ev.type;
    const addr = ev && ev.terminal;
    if (addr) {
      const t = (terminals || []).find((x) => x.address === addr);
      if (!t) return;
      const lbls = (t && t.labels) || {};
      const st = (t.status && t.status.state) || 'idle';
      const prevSt = lastTabState.get(addr) || '';
      lastTabState.set(addr, st);
      const cwd = terminalCwd(t);
      lastTabCwd.set(addr, cwd);
      const isTurn = type === 'turn';
      const isFinishedWork = type === 'status' && prevSt === 'working' && (st === 'done' || st === 'idle');
      // A tab that starts working is the user who just sent a request: the auto-namer names it a few seconds later
      // (when the request was not cancelled), instead of at the end of a turn that may take minutes.
      const isStart = type === 'status' && st === 'working' && prevSt !== 'working';
      // A tab that goes to blocked waits on its own dialog: the sysop sums up what it asks (box/docs/sysop-design.md,
      // "Tab summaries"). Once per transition; autoname takes only start, turn, status and cwd, so it ignores this one.
      const isBlocked = st === 'blocked' && prevSt !== 'blocked';
      if (isBlocked) {
        publishTabEvent({
          event: 'blocked',
          tab: addr,
          cwd,
          agent: detectTerminalAgent(t) || 'shell',
          state: st,
          title: lbls['swarmbox.title'] || '',
          title_source: lbls['swarmbox.title_source'] || '',
        });
      }
      // A Commit & merge waits for the end of the agent's turn (worktree-ops.mjs queueMergeAfterCommit).
      if ((isTurn || isFinishedWork) && worktreeHub.onAgentTurnEnded) {
        worktreeHub.onAgentTurnEnded(addr).catch(() => {});
      }
      if (isTurn || isFinishedWork || isStart) {
        publishTabEvent({
          event: isTurn ? 'turn' : isStart ? 'start' : 'status',
          tab: addr,
          cwd,
          agent: detectTerminalAgent(t) || 'shell',
          state: st,
          title: lbls['swarmbox.title'] || '',
          title_source: lbls['swarmbox.title_source'] || '',
        });
      }
      return;
    }
    for (const t of terminals || []) {
      const cwd = terminalCwd(t);
      const prevCwd = lastTabCwd.get(t.address);
      lastTabCwd.set(t.address, cwd);
      if (prevCwd && prevCwd !== cwd) {
        const lbls = (t && t.labels) || {};
        publishTabEvent({
          event: 'cwd',
          tab: t.address,
          cwd,
          agent: detectTerminalAgent(t) || 'shell',
          state: (t.status && t.status.state) || 'idle',
          title: lbls['swarmbox.title'] || '',
          title_source: lbls['swarmbox.title_source'] || '',
        });
      }
    }
  }

  // Every agent session persists until its tab is closed, however it was started: an agent typed into a
  // shell tab (the usual way into a folder without a repo), a cockpit or Sysop tab, a worktree opened from
  // its badge. The first time a terminal without a pin is seen running a known agent it gets an `auto` pin,
  // exactly like an agent tab opened with POST /api/tabs. `swarmbox.persist=off` (persist: false) opts out.
  const autoPinPending = new Set();
  // the agent terminal t would be pinned as, or '' (pinned, opted out, a pin on its way, not an agent)
  function autoPinAgentOf(t) {
    // a chat needs no pin: its engine keeps it until it is closed
    if (!t || !t.address || t.kind === 'chat' || (t.state && t.state !== 'live') || isHiddenTerminal(t)) return '';
    const lbls = t.labels || {};
    if (lbls['swarmbox.pin_id'] || lbls['swarmbox.persist'] === 'off' || autoPinPending.has(t.address)) return '';
    return detectLiveAgent(t) || '';
  }
  function autoPinAgentTerminals(terms) {
    let pins = null;
    const added = [];
    for (const t of terms || []) {
      const agent = autoPinAgentOf(t);
      if (!agent) continue;
      const lbls = t.labels || {};
      if (!pins) pins = readPins();
      const cwd = terminalCwd(t);
      const nowSec = Math.floor(Date.now() / 1000);
      const labelTitle = cleanSessionTitle(lbls['swarmbox.title']);
      const labelSource = lbls['swarmbox.title_source'] === 'user' || lbls['swarmbox.title_source'] === 'auto' ? lbls['swarmbox.title_source'] : '';
      // a tab opened with a name keeps it as its title (one name everywhere), else its folder's
      const given = labelTitle ? '' : givenTabName(t, agent);
      const rec = {
        id: makePinId(pins),
        title: labelTitle || given || defaultTitleForPath(cwd, agent),
        title_source: labelTitle ? labelSource : (given ? 'user' : ''),
        agent,
        cwd,
        resume: 'continue',
        autostart: readSessionPrefs().boot_mode === 'autostart',
        auto: true,
        created_at: nowSec,
        updated_at: nowSec,
      };
      if (lbls['swarmbox.worktree']) {
        rec.worktree = {
          path: String(lbls['swarmbox.worktree']),
          branch: String(lbls['swarmbox.branch'] || ''),
          base: String(lbls['swarmbox.base'] || ''),
          repo: String(lbls['swarmbox.repo'] || ''),
        };
      }
      pins.push(rec);
      added.push({ term: t, rec });
    }
    if (added.length === 0) return false;
    try { writePins(pins); } catch (_) { return false; }
    for (const { term, rec } of added) {
      const newLabels = { 'swarmbox.pin_id': rec.id, 'swarmbox.agent': rec.agent };
      if (!(term.labels && term.labels['swarmbox.title'])) newLabels['swarmbox.title'] = rec.title;
      term.labels = { ...(term.labels || {}), ...newLabels };
      autoPinPending.add(term.address);
      hc.call('terminal.label', { terminal: term.address, labels: newLabels })
        .catch(() => {
          // The label did not stick: drop the pin so the next snapshot can try again instead of leaving an orphan.
          try { writePins(readPins().filter((p) => p.id !== rec.id)); } catch (_) {}
          if (term.labels) delete term.labels['swarmbox.pin_id'];
        })
        .finally(() => autoPinPending.delete(term.address));
    }
    return true;
  }

  function snapshotHash(snap) {
    const payload = JSON.stringify({
      sysop: snap.sysop,
      theme: snap.theme,
      active: snap.active,
      pins: snap.pins,
      worktrees: snap.worktrees,
      repo_statuses: snap.repo_statuses,
      session_prefs: snap.session_prefs,
      chat: snap.chat,
      summaries: snap.summaries,
      stack_loading: snap.stack_loading,
      stuck: snap.stuck,
      // Only dialogs and stalled affect the snapshot/journal; pulses are ephemeral ControlFrames.
      sentinel: snap.sentinel
        ? { dialogs: snap.sentinel.dialogs || {}, stalled: snap.sentinel.stalled || {} }
        : { dialogs: {}, stalled: {} },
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
    const terms = hc.listSnapshot();
    autoPinAgentTerminals(terms);
    syncPinsFromTerminals(terms);
    emitBusTabEvents(null, terms);
    sendSnapshot(buildSnapshot({ type: 'snapshot' }));
  });

  // hc events come in bursts (a status tick of every agent, a resize, a tab opening): the bus hears each one at once, the pages get one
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
    const terms = hc.listSnapshot();
    autoPinAgentTerminals(terms);
    syncPinsFromTerminals(terms);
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
    const terms = hc.listSnapshot();
    // a terminal seen running an agent for the first time is pinned before its bus event, so that event carries the pin's title
    // as it always did; every other pin check waits for the burst's end
    if (!event || !event.terminal) autoPinAgentTerminals(terms);
    else {
      const t = terms.find((x) => x && x.address === event.terminal);
      if (t && autoPinAgentOf(t)) autoPinAgentTerminals([t]);
    }
    emitBusTabEvents(event, terms);
    queueBurst(event);
  });

  // Poll real swarmbox-sysop state files & shared theme file; broadcast only on actual changes.
  // Every 4th tick (~2.4s) when a browser is open, also refresh live foreground cwd/metadata.
  let pollTick = 0;
  const sysopTimer = setInterval(() => {
    const diskTheme = readSavedTheme();
    const themeChanged = diskTheme !== currentTheme;
    if (themeChanged) currentTheme = diskTheme;
    // Polled while someone looks: a Studio page, or a phone on /m/v1/events/ws (options.watching).
    if (eventClients.size === 0 && !(options.watching && options.watching())) return;
    pollTick = (pollTick + 1) % 8;
    if (pollTick % 4 === 0 && typeof hc.refreshTerminals === 'function') {
      hc.refreshTerminals();
    }
    if (pollTick === 0) {
      worktreeHub.refreshPendingWorktrees();
      worktreeHub.refreshAllRepoStatuses(hc.listSnapshot(), readPins());
    }
    const snap = buildSnapshot({ type: themeChanged ? 'theme' : 'sysop' });
    if (options.onPulse && snap.sentinel && snap.sentinel.pulses) {
      try { options.onPulse(snap.sentinel.pulses); } catch (_) {}
    }
    const h = snapshotHash(snap);
    if (h !== lastBroadcastHash) sendSnapshot(snap);
  }, pollMs);
  if (sysopTimer.unref) sysopTimer.unref();

  // The sysop's live events (docs/sysop-design.md, "Streaming"): the goal's events.jsonl is the broker. inotify (fs.watch) wakes the pump the
  // moment the service appends a line; a slow timer is the fallback where inotify does not fire, and notices a new goal. Each new batch
  // goes to every page as one `sysop_events` message; a page that connects gets the goal's events so far (compacted) after its snapshot.
  // An event that changes what the snapshot shows (a state, an approval, the end of a call, a say, done) brings the snapshot at once.
  const LIVE_BACKLOG = 1 << 20;          // bytes a page may have queued before its events are held and coalesced
  let liveWatcher = null;
  let liveWatchGid = '';
  let liveSnapTimer = null;
  const SNAP_TYPES = new Set(['state', 'approval', 'call.end', 'say', 'done', 'call']);

  function sendLive(ws, msg) {
    if (ws.readyState !== 1) return;
    if (ws.bufferedAmount > LIVE_BACKLOG || (ws._livePending && ws._livePending.length)) {
      // a slow page: hold its events and send them coalesced when its buffer drains (never block, never grow without bound)
      ws._livePending = compactEvents([...(ws._livePending || []), ...msg.events]).slice(-5000);
      ws._liveGid = msg.gid;
      if (!ws._liveRetry) {
        ws._liveRetry = setInterval(() => {
          if (ws.readyState !== 1) { clearInterval(ws._liveRetry); ws._liveRetry = null; return; }
          if (ws.bufferedAmount > LIVE_BACKLOG) return;
          const events = ws._livePending;
          ws._livePending = null;
          clearInterval(ws._liveRetry);
          ws._liveRetry = null;
          if (events && events.length) ws.send(JSON.stringify({ type: 'sysop_events', gid: ws._liveGid, events }));
        }, 100);
        if (ws._liveRetry.unref) ws._liveRetry.unref();
      }
      return;
    }
    ws.send(JSON.stringify(msg));
  }

  function unwatchLive() {
    if (liveWatcher) { try { liveWatcher.close(); } catch (_) {} liveWatcher = null; }
    liveWatchGid = '';
  }

  function pumpLive(force = false) {
    if (eventClients.size === 0 && !force) {
      // No clients connected: still release an idle tail/watcher once its goal finishes.
      if (liveWatchGid) {
        let tail = null;
        try { tail = sysopLiveTail(); } catch (_) { tail = null; }
        if (!tail || tail.idle) {
          unwatchLive();
          releaseSysopLiveTail();
        }
      }
      return;
    }
    let tail = null;
    try { tail = sysopLiveTail(); } catch (_) { tail = null; }
    if (!tail) {
      unwatchLive();
      return;
    }
    if (tail.gid !== liveWatchGid) watchLive(tail);
    const fresh = tail.poll();
    if (!fresh.length) {
      // Sysop is idle and the trailing poll returned no new events: release tail & watcher.
      if (tail.idle) {
        unwatchLive();
        releaseSysopLiveTail();
      }
      return;
    }
    const msg = { type: 'sysop_events', gid: tail.gid, events: fresh };
    for (const ws of eventClients) sendLive(ws, msg);
    if (fresh.some((e) => SNAP_TYPES.has(e.type)) && !liveSnapTimer) {
      liveSnapTimer = setTimeout(() => {
        liveSnapTimer = null;
        const snap = buildSnapshot({ type: 'sysop' });
        if (snapshotHash(snap) !== lastBroadcastHash) sendSnapshot(snap);
      }, 25);
    }
  }

  function watchLive(tail) {
    if (liveWatcher) { try { liveWatcher.close(); } catch (_) {} liveWatcher = null; }
    liveWatchGid = tail.gid;
    const dir = path.dirname(tail.file);
    try {
      // the folder, not the file: the file may not exist yet when the goal starts
      liveWatcher = fs.watch(dir, { persistent: false }, (_ev, name) => {
        if (!name || name === 'events.jsonl') setImmediate(pumpLive);
      });
      liveWatcher.on('error', () => { try { liveWatcher.close(); } catch (_) {} liveWatcher = null; });
    } catch (_) {
      liveWatcher = null;
    }
  }

  const liveTimer = setInterval(pumpLive, options.liveFallbackMs || 1000);
  if (liveTimer.unref) liveTimer.unref();

  function handleEventsConnection(ws, url) {
    ws._clientId = (url.searchParams.get('clientId') || '').slice(0, 64) || null;
    try { pumpLive(true); } catch (_) {}     // what arrived since the last pump goes to the other pages; this one gets it in its replay
    eventClients.add(ws);
    if (options.onStudioConnect) {
      try { options.onStudioConnect(ws); } catch (_) {}
    }
    ws.send(JSON.stringify(buildSnapshot({ type: 'snapshot' })));
    try {
      const tail = sysopLiveTail();
      if (tail) {
        const events = tail.replay(0);
        if (events.length) ws.send(JSON.stringify({ type: 'sysop_events', gid: tail.gid, events, replay: true }));
      }
    } catch (_) {}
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
              // a page whose socket came back by itself says where it is again: not a change a person made (power-presence.mjs)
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
      if (ws._liveRetry) { clearInterval(ws._liveRetry); ws._liveRetry = null; }
      ws._livePending = null;
      eventClients.delete(ws);
      if (options.onStudioDisconnect) {
        try { options.onStudioDisconnect(ws); } catch (_) {}
      }
    });
  }

  function stop() {
    clearInterval(sysopTimer);
    clearInterval(liveTimer);
    if (burstTimer) { clearTimeout(burstTimer); burstTimer = null; }
    if (liveSnapTimer) { clearTimeout(liveSnapTimer); liveSnapTimer = null; }
    unwatchLive();
    for (const ws of eventClients) {
      if (ws._liveRetry) { clearInterval(ws._liveRetry); ws._liveRetry = null; }
      ws._livePending = null;
      if (options.onStudioDisconnect) {
        try { options.onStudioDisconnect(ws); } catch (_) {}
      }
      try { ws.close(); } catch (_) {}
    }
  }

  return {
    eventClients,
    getTheme: () => currentTheme,
    setTheme: (name) => { currentTheme = name; },
    refreshTheme: () => { currentTheme = readSavedTheme(); return currentTheme; },
    buildSnapshot,
    broadcast,
    recordPrompt,
    answerLinks,
    promptList,
    patchLayout,
    handleEventsConnection,
    stop,
    // how many tabs the per-tab maps hold (test_long_session.py: they follow the live tabs)
    tabMemory: () => ({ mtime: mtimeCache.size, cwd: lastTabCwd.size, state: lastTabState.size }),
  };
}
