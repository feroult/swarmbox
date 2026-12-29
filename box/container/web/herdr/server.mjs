#!/usr/bin/env node
// SwarmBox × herdr-core Web Gateway.
//
// Multiplexes a single framed binary JSON-RPC 2.0 connection (`hc connect`) to serve:
//   - Live xterm.js PTY streams (/ws/pty/:address) with CREDIT flow control & zero node-pty
//   - Live OSC 7501 terminal status + real swarmbox-sysop state events (/ws/events)
//   - Tab lifecycle, active-tab tracking, theme synchronization, and real Sysop controls (/api/*)
//
// Accepts `-p PORT` / `-i IFACE` so `swarmbox-voice front` can sit transparently in front
// of it when the voice addon is installed, handling /voice/* and proxying everything else.

import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import util from 'node:util';
import { fileURLToPath } from 'node:url';
import { WebSocketServer } from 'ws';
import { ChatLink } from './chat-link.mjs';
import { chatOfSocket, handleChatSocket } from './routes-chat.mjs';
import { HC_BIN, HerdrClient, SB_STATE_DIR, runWorktreeCmd, setActiveTabLog, writeActiveTab } from './hc-client.mjs';
import { createPromptStore } from './prompt-store.mjs';
import { createLayoutStore } from './layout-store.mjs';
import { createReplyReader } from './last-reply.mjs';
import { getAgent, resolveAgent } from './agents.mjs';
import { createStudioWatching, hasMobileDevicesOnDisk, isMobilePath } from './studio-watching.mjs';
import {
  checkSameOrigin,
  createHttpHandler,
  detectImageFormat,
  isLoopbackAddress,
  validateOpenUrl,
} from './http-routes.mjs';
import {
  discoverProjects,
  resolveGitRepoInfo,
} from './repo-discovery.mjs';
import {
  createPtyBridge,
  createSyncOutputCoalescer,
  createTermModeTracker,
  isTuiTerminal,
  tuiTimings,
} from './pty-bridge.mjs';
import { createSizeLog } from './size-log.mjs';
import { USAGE_BIN, USAGE_SWEEP_MS } from './routes-system.mjs';
import { runCommand } from './sysop-store.mjs';
import { createWorktreeHub } from './worktree-ops.mjs';
import { createSessionHub } from './session-hub.mjs';
import { createPreviewProxy } from './preview-proxy.mjs';
import { createPowerPresence } from './power-presence.mjs';
import { createPowerWakes } from './power-wakes.mjs';
import { startUpdateChecks } from './routes-box.mjs';
import { createPreviewsGallery } from './previews-gallery.mjs';
import { handleBrowserUpgrade, setBrowserSizeLog } from './routes-browser.mjs';
import { STUDIO_FRAME, WS_MAX_PAYLOAD } from './http-utils.mjs';
import { applyToEnv } from './box-settings.mjs';

// the settings chosen in the box over the host's (swarmbox-web run sources them already; a server started otherwise gets them here)
try { applyToEnv(process.env); } catch (_) {}

export {
  HerdrClient,
  checkSameOrigin,
  isLoopbackAddress,
  validateOpenUrl,
  detectImageFormat,
  resolveGitRepoInfo,
  discoverProjects,
  createSyncOutputCoalescer,
  createTermModeTracker,
  isTuiTerminal,
  tuiTimings,
};

export function parseCliArgs(argv) {
  let port = Number(process.env.SWARMBOX_WEB_PORT || 7681);
  let iface = process.env.SWARMBOX_WEB_IFACE || '0.0.0.0';
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if ((a === '-p' || a === '--port') && i + 1 < argv.length) {
      port = Number(argv[++i]);
    } else if (a.startsWith('--port=')) {
      port = Number(a.slice('--port='.length));
    } else if ((a === '-i' || a === '--interface') && i + 1 < argv.length) {
      iface = argv[++i];
    } else if (a.startsWith('--interface=')) {
      iface = a.slice('--interface='.length);
    }
  }
  if (iface === 'lo') iface = '127.0.0.1';
  if (!Number.isInteger(port) || port < 1 || port > 65535) port = 7681;
  return { port, iface };
}

// ---------------------------------------------------------------------------
// Server factory (also exported for fast unit tests)
// ---------------------------------------------------------------------------
export function createGateway(options = {}) {
  const hc = options.hc || new HerdrClient(options.hcBin || HC_BIN);
  // The conversations of the Chat, beside the terminals (chat-link.mjs, docs/chat-mode.md)
  const chats = options.chats || (options.hc ? null : new ChatLink({ shown: () => process.env.SWARMBOX_CHAT_ENABLED === '1' }));
  if (chats && hc.setChats) { hc.setChats(chats); chats.start(); }
  const runWt = options.runWorktreeCmd || runWorktreeCmd;
  const eventClients = new Set();

  // Web UI PTY bridge (/ws/pty/:address)
  // options.sizeLogFile: where the terminal size log goes (size-log.mjs); none, no log (the tests).
  // Resident box worktree & session hubs
  let hub = null;
  // The prompts sent to each agent tab, for the Studio's last-prompt bar (prompt-store.mjs); options.promptsFile: '' keeps them in memory
  const promptStore = options.promptStore || createPromptStore({
    file: options.promptsFile !== undefined ? options.promptsFile : path.join(SB_STATE_DIR, 'prompts.json'),
  });
  const recordPrompt = (termId, text, src) => (hub ? hub.recordPrompt(termId, text, src) : false);
  // The order of the agent list (layout-store.mjs); options.layoutFile: '' keeps it in memory. The last answers (last-reply.mjs).
  const layoutStore = options.layoutStore || createLayoutStore({
    file: options.layoutFile !== undefined ? options.layoutFile : path.join(SB_STATE_DIR, 'layout.json'),
  });
  const replyReader = options.replyReader || createReplyReader({ agentOf: (name) => getAgent(resolveAgent(name)) });
  const sizeLog = createSizeLog(options.sizeLogFile);
  setActiveTabLog(sizeLog);
  const ptyBridge = createPtyBridge({ hc, eventClients, writeActiveTab, sizeLog, recordPrompt });

  const worktreeHub = createWorktreeHub({
    hc,
    runWt,
    eventClients,
    broadcast: (payload) => hub.broadcast(payload),
    buildSnapshot: (extra) => hub.buildSnapshot(extra),
    typePrompt: ptyBridge.typePrompt,
  });
  // The mobile API /m/v1 (routes-mobile.mjs) is lazy-loaded only when injected (tests), enabled with a paired/revoked
  // device on disk, or when the first /m/v1/* HTTP request or WS upgrade arrives. Web Studio's watching.json lifecycle
  // runs independently via studioWatching until mobile loads and takes over.
  const mobileEnabled = options.mobile ? Boolean(options.mobile.enabled) : process.env.SWARMBOX_MOBILE_ENABLED !== '0';
  let mobile = options.mobile || null;
  let mobileRoutesMod = null;
  let mobileEventsMod = null;
  let emitPulses = null;
  let loadMobilePromise = null;
  let stopped = false;
  const studioWatching = createStudioWatching();
  // What swarmbox-power reads: a client in the foreground, a preview visited (power-presence.mjs, docs/power.md)
  const power = options.power || createPowerPresence();

  function attachLoadedMobile(side, eventsMod) {
    mobile = side;
    mobile.power = power;
    emitPulses = eventsMod.createPulseBroadcaster(mobile);
    if (hub) mobile.attach(hub);
    for (const ws of studioWatching.handoff()) {
      mobile.watchStudio?.(ws);
    }
  }

  function ensureMobile() {
    if (stopped || !mobileEnabled) return Promise.resolve(null);
    if (mobile && mobileRoutesMod && mobileEventsMod) {
      return Promise.resolve({
        mobile,
        handleMobileRoutes: mobileRoutesMod.handleMobileRoutes,
        handleMobileUpgrade: mobileEventsMod.handleMobileUpgrade,
      });
    }
    if (!loadMobilePromise) {
      loadMobilePromise = Promise.all([
        import('./routes-mobile.mjs'),
        import('./mobile-events.mjs'),
      ]).then(([routesMod, eventsMod]) => {
        mobileRoutesMod = routesMod;
        mobileEventsMod = eventsMod;
        if (stopped) {
          if (mobile && !options.mobile) mobile.stop();
          return null;
        }
        if (!mobile) {
          const side = routesMod.createMobileSide();
          if (stopped) {
            side.stop();
            return null;
          }
          attachLoadedMobile(side, eventsMod);
        } else if (!emitPulses) {
          emitPulses = eventsMod.createPulseBroadcaster(mobile);
        }
        return {
          mobile,
          handleMobileRoutes: routesMod.handleMobileRoutes,
          handleMobileUpgrade: eventsMod.handleMobileUpgrade,
        };
      }).catch((err) => {
        loadMobilePromise = null;
        throw err;
      });
    }
    return loadMobilePromise;
  }

  hub = createSessionHub({
    hc,
    eventClients,
    worktreeHub,
    ptyBridge,
    options: {
      ...options,
      promptStore,
      layoutStore,
      replyReader,
      onBroadcast: () => mobile?.changed(),
      onPulse: (pulses) => emitPulses?.(pulses),
      watching: () => Boolean(mobile?.watching()),
      onStudioConnect: (ws) => {
        if (mobile) mobile.watchStudio?.(ws);
        else studioWatching.watch(ws);
      },
      onStudioPresence: (ws, info) => {
        power.set(ws, info);
        mobile?.attention?.setStudioPresence(ws, info);
      },
      onStudioDisconnect: (ws) => {
        power.remove(ws);
        if (mobile) {
          mobile.attention?.removeStudioSocket(ws);
          mobile.unwatchStudio?.(ws);
        } else {
          studioWatching.unwatch(ws);
        }
      },
    },
  });
  if (mobile) {
    mobile.power = power;
    mobile.attach(hub);
    if (mobileEnabled) ensureMobile().catch((err) => console.error('web: mobile init failed:', err));
  } else if (mobileEnabled && hasMobileDevicesOnDisk()) {
    ensureMobile().catch((err) => console.error('web: mobile init failed:', err));
  }

  async function handleMobile(req, res, url, pathname, ctx) {
    if (!mobileEnabled || !pathname.startsWith('/m/v1/') || /%2e|%2f|%5c|\\/i.test(req.url.split('?')[0])) {
      return false;
    }
    const loaded = await ensureMobile();
    if (!loaded) return false;
    return loaded.handleMobileRoutes(req, res, url, pathname, { ...ctx, mobile: loaded.mobile });
  }

  // Web UI HTTP gateway (/api/*, /agents*, /view, static & vendor assets)
  const reservedPorts = [7681, ...(options.reservedPorts || [])];
  // The previews gallery (/previews, /api/previews: previews-gallery.mjs)
  const previewsGallery = options.previewsGallery || createPreviewsGallery({ registryFile: options.previewRegistry, reservedPorts });
  const httpHandler = createHttpHandler({ hc, hub, worktreeHub, ptyBridge, runWt, previewsGallery, handleMobile });
  // Previews (<N>.localhost, <N>.<domain>, <name>.<domain>): a port of the box by its own name, checked before any route of the Studio
  const previews = options.previews || createPreviewProxy({ registryFile: options.previewRegistry, reservedPorts });
  const server = http.createServer((req, res) => {
    const m = previews.match(req);
    if (m) {
      power.traffic();
      return previews.handleRequest(req, res, m);
    }
    // Every answer of the Studio, whatever route gives it, may be framed by the Studio only (a route may set a stricter policy).
    for (const [k, v] of Object.entries(STUDIO_FRAME)) res.setHeader(k, v);
    return httpHandler(req, res);
  });
  const wss = new WebSocketServer({ noServer: true, maxPayload: WS_MAX_PAYLOAD });

  // WebSocket ping/pong keepalive (prevents tunnels/proxies from dropping idle PTY connections)
  const wsPingTimer = setInterval(() => {
    for (const client of wss.clients) {
      if (client.isAlive === false) {
        try { client.terminate(); } catch (_) {}
        continue;
      }
      client.isAlive = false;
      try { client.ping(); } catch (_) {}
    }
  }, 25000);
  if (wsPingTimer.unref) wsPingTimer.unref();

  server.on('upgrade', (req, socket, head) => {
    // A preview is chosen by its name first, as for HTTP: its own /m/... paths are its app's, never the mobile side's.
    const pm = previews.match(req);
    if (!pm && isMobilePath(req.url)) {
      // The mobile events socket has its own rules (no browser at all, a device's token): mobile-events.mjs.
      if (!mobileEnabled) {
        socket.write('HTTP/1.1 404 Not Found\r\nConnection: close\r\n\r\n');
        socket.destroy();
        return;
      }
      ensureMobile().then(
        (loaded) => {
          if (socket.destroyed) return;
          if (!loaded) {
            socket.write('HTTP/1.1 404 Not Found\r\nConnection: close\r\n\r\n');
            socket.destroy();
            return;
          }
          loaded.handleMobileUpgrade(req, socket, head, loaded.mobile, { ptyBridge, hub });
        },
        () => {
          if (!socket.destroyed) {
            socket.write('HTTP/1.1 500 Internal Server Error\r\nConnection: close\r\n\r\n');
            socket.destroy();
          }
        },
      );
      return;
    }
    if (!checkSameOrigin(req)) {
      socket.write('HTTP/1.1 403 Forbidden\r\nConnection: close\r\n\r\n');
      socket.destroy();
      return;
    }
    if (pm) {
      power.traffic();
      previews.handleUpgrade(req, socket, head, pm);
      return;
    }
    const url = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
    // The Browser page's screencast and input: piped to the box's Chromium (routes-browser.mjs)
    if (handleBrowserUpgrade(req, socket, head, url)) return;
    if (url.pathname === '/ws/events' || url.pathname.startsWith('/ws/pty/') || chatOfSocket(url.pathname)) {
      wss.handleUpgrade(req, socket, head, (ws) => {
        wss.emit('connection', ws, req, url);
      });
    } else {
      socket.destroy();
    }
  });

  wss.on('connection', async (ws, req, url) => {
    ws.isAlive = true;
    ws.on('pong', () => { ws.isAlive = true; });
    // A frame past maxPayload (or any broken frame) is an 'error' of that socket, which ws then closes (1009 for a large one): with
    // no listener it would be thrown and end the whole server.
    ws.on('error', () => {});

    if (url.pathname === '/ws/events') {
      hub.handleEventsConnection(ws, url);
      return;
    }
    const chat = chatOfSocket(url.pathname);
    if (chat) { handleChatSocket(ws, chat, url, { hc }); return; }
    await ptyBridge.handlePtyConnection(ws, url, req);
  });

  function shutdown() {
    stopped = true;
    studioWatching.stop();
    power.stop();
    if (mobile) mobile.stop();
    hub.stop();
    promptStore.flush();
    layoutStore.flush();
    clearInterval(wsPingTimer);
    wss.close();
    server.close();
    hc.close();
  }

  return { server, wss, hc, shutdown };
}

// The log (web-terminal.log, where the web supervisor appends stdout and stderr): every line starts with the time, the component and
// the process, as serve.log and bus.log write theirs ("2026-12-04T18:20:01 web[42]: listening on ..."), so a crash can be dated and
// told from the voice front's lines. Local time, as theirs.
export function logStamp(component, date = new Date(), pid = process.pid) {
  const p = (n) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${p(date.getMonth() + 1)}-${p(date.getDate())}T${p(date.getHours())}:${p(date.getMinutes())}:${p(date.getSeconds())} ${component}[${pid}]:`;
}

// errorSummary: one line for an error nobody caught (its kind, the first line of its message and the first frame of our own code,
// not Node's or a package's), written before Node prints the whole stack, so `swarmbox doctor` and the supervisor can quote it.
export function errorSummary(err, origin = 'uncaughtException') {
  const kind = origin === 'unhandledRejection' ? 'unhandled rejection' : 'uncaught';
  const isErr = err instanceof Error;
  const name = isErr ? err.name : typeof err;
  const message = String(isErr ? err.message : util.inspect(err)).split('\n')[0].slice(0, 300);
  const frames = String((isErr && err.stack) || '').split('\n').filter((l) => /^\s+at /.test(l)).map((l) => l.trim().slice(3));
  const ours = frames.find((f) => !/\bnode:|node_modules/.test(f)) || frames[0];
  return `${kind} ${name}: ${message}${ours ? ` (at ${ours.replace('file://', '')})` : ''}`;
}

// installLogLines: every console line of this process (its modules' too) gets the stamp; an uncaught error gets its summary line
// (uncaughtExceptionMonitor: Node still prints the stack and exits 1 as before).
export function installLogLines(component) {
  for (const m of ['log', 'info', 'warn', 'error']) {
    const write = console[m].bind(console);
    console[m] = (...args) => write(`${logStamp(component)} ${util.format(...args)}`);
  }
  process.on('uncaughtExceptionMonitor', (err, origin) => console.error(errorSummary(err, origin)));
}

// Direct CLI entry point
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  installLogLines('web');
  const { port, iface } = parseCliArgs(process.argv.slice(2));
  const xdgState = process.env.XDG_STATE_HOME;
  const stateDir = path.join(xdgState && xdgState.startsWith('/') ? xdgState : path.join(process.env.HOME || os.homedir(), '.local', 'state'), 'swarmbox');
  const gw = createGateway({ reservedPorts: [port], sizeLogFile: path.join(stateDir, 'pty-size.log') });
  setBrowserSizeLog(path.join(stateDir, 'browser-size.log'));

  const onSignal = () => {
    gw.shutdown();
    process.exit(0);
  };
  process.on('SIGTERM', onSignal);
  process.on('SIGINT', onSignal);

  // The usage ledger (docs/usage.md): copy the agents' new requests into it every hour, so what an agent deletes after a while
  // (Claude Code's transcripts older than 30 days) stays counted even when nobody opens the Usage panel; the first a minute after start
  const sweepUsage = () => { runCommand(USAGE_BIN, ['--ingest'], null, 10 * 60000).catch(() => {}); };
  const usageFirst = setTimeout(sweepUsage, 60000);
  const usageTimer = setInterval(sweepUsage, USAGE_SWEEP_MS);
  usageFirst.unref();
  usageTimer.unref();

  // Is a newer SwarmBox out (routes-box.mjs): asked a minute after start and every hour, at most every 6 h on the network
  startUpdateChecks();

  // The wakes of swarmbox-power (power-wakes.mjs, docs/power.md): typed into their tabs at their time. Here, in the real gateway
  // only: a gateway a test makes must never type into the tabs of the box it runs in.
  createPowerWakes().start();

  // Wait for herdr-core before listening, but not past its hello timeout (or a failed spawn): the Studio then answers, shows its
  // terminals offline, and the client's reconnect backoff brings them in when hc comes up.
  const listen = () => gw.server.listen(port, iface, () => {
    console.log(`listening on http://${iface}:${port}`);
  });
  gw.hc
    .start()
    .then(listen, (err) => {
      console.error(`herdr-core is not ready (${err.message}); listening anyway and reconnecting`);
      listen();
    });
}
