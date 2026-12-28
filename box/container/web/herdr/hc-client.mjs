// Shared SwarmBox × herdr-core runtime client, active-tab tracker, and facade
// re-exporting themes, sysop store, box config, and pins/prefs helpers used by
// both server.mjs (Web UI) and cockpit.mjs (Terminal Cockpit).

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { EventEmitter } from 'node:events';
import { effectiveStatus } from './agents.mjs';
import { writeFileAtomic } from './state-file.mjs';

// Frame kinds from the herdr-core framed binary JSON-RPC 2.0 protocol
export const FRAME_DATA = 0;
export const FRAME_CREDIT = 1;
export const FRAME_CLOSE = 2;
export const FRAME_RESIZE = 3;
export const FRAME_FOCUS = 4;

export const HOME = process.env.HOME || os.homedir() || '/home/agent';
export const HC_BIN = process.env.SWARMBOX_TEST_HC_BIN || 'hc';
export const SYSOP_BIN = process.env.SWARMBOX_TEST_SYSOP_BIN || 'swarmbox-sysop';
export const SB_RUN_DIR = process.env.SB_RUN_DIR || process.env.SWARMBOX_TEST_RUN_DIR || '/tmp/swarmbox';
export const SB_STATE_DIR = resolveXdg(process.env.XDG_STATE_HOME, path.join(HOME, '.local', 'state'), 'swarmbox');
export const SB_DATA_DIR = resolveXdg(process.env.XDG_DATA_HOME, path.join(HOME, '.local', 'share'), 'swarmbox');
export const SB_CONFIG_DIR = resolveXdg(process.env.XDG_CONFIG_HOME, path.join(HOME, '.config'), 'swarmbox');
export const ADDON_BIN = process.env.SWARMBOX_TEST_ADDON_BIN || 'swarmbox-addon';
export const BUS_BIN = process.env.SWARMBOX_TEST_BUS_BIN || 'swarmbox-bus';
export const WORKTREE_BIN = process.env.SWARMBOX_TEST_WORKTREE_BIN || '';

export const HIDDEN_ROLES = new Set(['sysop']);

export function isAbs(p) {
  return typeof p === 'string' && p.startsWith('/');
}

export function resolveXdg(xdgVar, fallback, sub) {
  const base = isAbs(xdgVar) ? xdgVar.replace(/\/+$/, '') : fallback;
  return path.join(base, sub);
}

export function isHiddenTerminal(term) {
  if (!term || typeof term !== 'object') return false;
  const labels = term.labels;
  if (!labels || typeof labels !== 'object') return false;
  const role = labels['swarmbox.role'];
  return typeof role === 'string' && HIDDEN_ROLES.has(role);
}

export function sanitizeTabName(raw, prefix = 'tab') {
  const clean = String(raw || '')
    .toLowerCase()
    .replace(/[^a-z0-9._-]+/g, '-')
    .replace(/^[^a-z0-9]+/, '')
    .slice(0, 28);
  if (!clean || /^t\d+$/.test(clean)) {
    return `${prefix}-${Math.floor(Math.random() * 900 + 100)}`;
  }
  return clean;
}

export function uniqueTabName(raw, prefix = 'tab', existing = []) {
  const base = sanitizeTabName(raw || prefix, prefix);
  const used = new Set(
    (Array.isArray(existing) ? existing : [])
      .map((t) => String((t && t.name) || '').toLowerCase())
      .filter(Boolean),
  );
  if (!used.has(base)) return base;
  for (let n = 2; n < 1000; n++) {
    const cand = `${base.slice(0, 24)}-${n}`;
    if (!used.has(cand)) return cand;
  }
  return `${prefix}-${Math.floor(Math.random() * 9000 + 1000)}`;
}

// ---------------------------------------------------------------------------
// Active tab tracking (consumed by swarmbox-tabs active and swarmbox-sysop)
// ---------------------------------------------------------------------------
// The last tab this server named or saw named, and who did it: a page's id, 'studio' or 'mobile' for their requests, '' for a
// program of the box (it writes the file itself: swarmbox-tabs, the cockpit). The pages decide by it whether to follow
// (public/app/follow-tab.js), and the size log says every change (`active`).
const activeSeen = { addr: null, by: '' };
let activeLog = () => {};
export function setActiveTabLog(log) { activeLog = log || (() => {}); }

export function writeActiveTab(addr, { by = '', client = '', reason = '' } = {}) {
  if (!addr || typeof addr !== 'string') return;
  const from = activeTab().active;
  try {
    writeFileAtomic(path.join(SB_RUN_DIR, 'herdr-active-tab'), addr + '\n', { mode: 0o644, dirMode: 0o755 });
  } catch (_) { return; }
  if (from === addr) return;
  activeSeen.addr = addr;
  activeSeen.by = by;
  activeLog('active', { from: from || '-', to: addr, by: client || by, reason });
}

/** The active tab and who made it so: { active, active_by }. */
export function activeTab() {
  const addr = readActiveTab();
  if (addr !== activeSeen.addr) {
    if (activeSeen.addr !== null) activeLog('active', { from: activeSeen.addr, to: addr || '-', by: 'box', reason: 'file' });
    activeSeen.addr = addr;
    activeSeen.by = '';
  }
  return { active: addr, active_by: activeSeen.by };
}

export function readActiveTab() {
  try {
    return fs.readFileSync(path.join(SB_RUN_DIR, 'herdr-active-tab'), 'utf8').trim() || null;
  } catch (_) {
    return null;
  }
}

// ---------------------------------------------------------------------------
// Framed JSON-RPC 2.0 client over `hc connect`
// ---------------------------------------------------------------------------
// How long `hc connect` may take to answer hello (and the subscribe after it) before that process is given up and the
// reconnect backoff tries again; the tests shorten it (SWARMBOX_TEST_HC_HELLO_MS or the helloTimeoutMs option).
export const HELLO_TIMEOUT_MS = Number(process.env.SWARMBOX_TEST_HC_HELLO_MS) || 10_000;
// Before framing starts hc speaks lines: one longer than this without a newline is not hc, and the connection is dropped.
export const MAX_LINE_BYTES = 1024 * 1024;
// While herdr-core stays out of reach, one log line a minute at most (HerdrClient._logDown).
const DOWN_LOG_EVERY_MS = 60_000;

// The terminals by address; `dirty` says the set or an order key (created_ms, by _put) changed since listSnapshot last sorted.
// A chat (chat-link.mjs) is found by its address like a terminal, and is not in the map: what lists the map lists herdr-core's own.
class TerminalMap extends Map {
  get(k) { return super.get(k) || (this.chats ? this.chats.get(k) : undefined); }
  has(k) { return super.has(k) || Boolean(this.chats && this.chats.get(k)); }
  set(k, v) { this.dirty = true; return super.set(k, v); }
  delete(k) { this.dirty = true; return super.delete(k); }
  clear() { this.dirty = true; super.clear(); }
}

export class HerdrClient extends EventEmitter {
  constructor(hcBin = HC_BIN, options = {}) {
    super();
    this.hcBin = hcBin;
    this.quiet = Boolean(options.quiet);
    this.helloTimeoutMs = Number(options.helloTimeoutMs) || HELLO_TIMEOUT_MS;
    this.maxLineBytes = Number(options.maxLineBytes) || MAX_LINE_BYTES;
    this.proc = null;
    this.framed = false;
    this.closing = false;
    this.nextId = 1;
    this.pending = new Map();
    this.channels = new Map();
    this.inChunks = [];
    this.inLen = 0;
    this.readyPromise = null;
    this.terminals = new TerminalMap();
    this.sorted = [];
    this.getting = new Set();
    this.reconnectBaseMs = Number(options.reconnectMs) || 500;
    this.reconnectDelay = this.reconnectBaseMs;
    this.reconnectTimer = null;
  }

  // The conversations of the Chat, beside the terminals: in the snapshot, by address, and in call() (chat-link.mjs).
  setChats(chats) {
    this.chats = chats;
    this.terminals.chats = chats;
    chats.changed = (event) => {
      const terminals = this.listSnapshot();
      if (event) this.emit('hc-event', { event, terminals });
      else this.emit('snapshot', terminals);
    };
  }

  async start() {
    if (this.readyPromise) return this.readyPromise;
    this.readyPromise = this._connect();
    return this.readyPromise;
  }

  close() {
    this.closing = true;
    if (this.chats) this.chats.close();
    if (this.reconnectTimer) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = null;
    }
    if (this.proc) {
      try { this.proc.kill('SIGTERM'); } catch (_) {}
      this.proc = null;
    }
  }

  // The one reconnect scheduler: an exit, a spawn error, a dead stdin, a failed hello or subscribe all come here, once.
  _scheduleReconnect() {
    if (this.closing || this.reconnectTimer) return;
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = null;
      this.start().catch(() => {}); // _lost said why, and scheduled the next try
    }, this.reconnectDelay);
    this.reconnectDelay = Math.min(this.reconnectDelay * 1.5, 3000);
  }

  // `proc` is gone (or given up): its calls are rejected, its streams closed, the process killed, and a reconnect scheduled.
  // Whatever says so first wins (exit, spawn error, stdin error, a timeout); the others find it done.
  _lost(proc, err) {
    if (proc.lost) return;
    proc.lost = true;
    try { proc.kill('SIGTERM'); } catch (_) {}
    const current = this.proc === proc || this.proc === null;
    if (this.proc === proc) {
      this.proc = null;
      this.readyPromise = null;
      this.inChunks = [];
      this.inLen = 0;
    }
    if (current) {
      for (const [, p] of this.pending) p.reject(new Error('hc disconnected'));
      this.pending.clear();
      for (const [, ch] of this.channels) ch.onClose?.({ reason: 'core_disconnected' });
      this.channels.clear();
    }
    proc.fail?.(err);
    if (current && !this.closing) {
      this._logDown(err);
      this._scheduleReconnect();
    }
  }

  // While herdr-core is out of reach the client tries again every few seconds: the log says so once when the link is lost, then at
  // most once a minute with the count of failed tries, and once when it is back (_logUp), so a core that is down for a day writes a
  // few hundred lines, not tens of thousands.
  _logDown(err) {
    const now = Date.now();
    const d = this.down;
    if (!d) {
      this.down = { since: now, failures: 1, loggedAt: now };
      if (!this.quiet) console.error(`[herdr-client] lost the link to herdr-core: ${err.message}; reconnecting`);
      return;
    }
    d.failures += 1;
    if (now - d.loggedAt < DOWN_LOG_EVERY_MS) return;
    d.loggedAt = now;
    if (!this.quiet) {
      console.error(`[herdr-client] herdr-core still out of reach after ${d.failures} failed tries in ${Math.round((now - d.since) / 1000)}s; `
        + `last: ${err.message}`);
    }
  }

  _logUp() {
    const d = this.down;
    if (!d) return;
    this.down = null;
    if (!this.quiet) {
      console.error(`[herdr-client] the link to herdr-core is back after ${d.failures} failed tries in ${Math.round((Date.now() - d.since) / 1000)}s`);
    }
  }

  _connect() {
    return new Promise((resolve, reject) => {
      const proc = spawn(this.hcBin, ['connect'], {
        stdio: ['pipe', 'pipe', 'pipe'],
        env: process.env,
      });
      this.proc = proc;
      this.framed = false;
      this.inChunks = [];
      this.inLen = 0;
      let settled = false;
      const helloTimer = setTimeout(() => {
        this._lost(proc, new Error(`hc connect was not ready (hello, events.subscribe) in ${this.helloTimeoutMs}ms`));
      }, this.helloTimeoutMs);
      proc.fail = (err) => {
        if (settled) return;
        settled = true;
        clearTimeout(helloTimer);
        reject(err);
      };

      proc.on('error', (err) => this._lost(proc, new Error(`hc connect failed: ${err.message}`)));
      // An EPIPE while hc goes away: the exit path, said once, never an uncaught error.
      proc.stdin.on('error', (err) => this._lost(proc, new Error(`hc connect stdin: ${err.code || err.message}`)));
      proc.on('exit', (code, sig) => this._lost(proc, new Error(`hc connect exited (code=${code} sig=${sig})`)));

      proc.stderr.on('data', (chunk) => {
        if (this.quiet) return;
        const msg = chunk.toString().trim();
        if (msg) console.error('[hc]', msg);
      });

      proc.stdout.on('data', (chunk) => {
        if (this.proc === proc) this._onStdout(chunk);
      });

      const id = this.nextId++;
      this.pending.set(id, {
        resolve: async (res) => {
          this.framed = true;
          try {
            const sub = await this.call('events.subscribe', {});
            if (this.proc !== proc) throw new Error('hc disconnected');
            this.terminals.clear();
            for (const t of sub.terminals || []) {
              this._put(t.address, t);
            }
            if (typeof sub.channel === 'number' && sub.channel > 0) {
              this.channels.set(sub.channel, {
                onData: (payload) => {
                  const raw = payload.toString('utf8');
                  for (const line of raw.split('\n')) {
                    const trimmed = line.trim();
                    if (trimmed) this._handleRpc(trimmed);
                  }
                },
                onClose: () => {},
              });
            }
            settled = true;
            clearTimeout(helloTimer);
            this.reconnectDelay = this.reconnectBaseMs;
            this._logUp();
            this.emit('snapshot', this.listSnapshot());
            resolve(res);
          } catch (err) {
            // a cached rejected readyPromise would stop every later start(): give this process up and try again
            this._lost(proc, new Error(`events.subscribe failed: ${err.message}`));
          }
        },
        reject: (err) => this._lost(proc, new Error(`hello failed: ${err.message}`)),
      });

      const hello = JSON.stringify({
        jsonrpc: '2.0',
        id,
        method: 'hello',
        params: { framed: true, generation: 1 },
      }) + '\n';
      proc.stdin.write(hello);
    });
  }

  // The bytes read and not parsed yet are kept as a list of chunks, joined only when a line or a frame needs them whole.
  _merge() {
    if (this.inChunks.length > 1) this.inChunks = [Buffer.concat(this.inChunks, this.inLen)];
  }

  _consume(n) {
    const head = this.inChunks[0];
    if (head.length === n) this.inChunks.shift();
    else this.inChunks[0] = head.subarray(n);
    this.inLen -= n;
  }

  _onStdout(chunk) {
    if (!chunk.length) return;
    this.inChunks.push(chunk);
    this.inLen += chunk.length;
    if (!this.framed) {
      if (chunk.indexOf(0x0a) !== -1) {
        this._merge();
        let nl;
        while (!this.framed && this.inLen > 0 && (nl = this.inChunks[0].indexOf(0x0a)) !== -1) {
          const line = this.inChunks[0].subarray(0, nl).toString('utf8');
          this._consume(nl + 1);
          this._handleRpc(line);
        }
      }
      if (!this.framed) {
        if (this.inLen > this.maxLineBytes && this.proc) {
          this._lost(this.proc, new Error(`hc connect sent ${this.inLen} bytes without a newline before framing`));
        }
        return;
      }
    }

    while (this.inLen >= 9) {
      if (this.inChunks[0].length < 9) this._merge();
      const len = this.inChunks[0].readUInt32LE(5);
      if (this.inLen < 9 + len) break;
      if (this.inChunks[0].length < 9 + len) this._merge();
      const head = this.inChunks[0];
      const channel = head.readUInt32LE(0);
      const kind = head.readUInt8(4);
      const payload = head.subarray(9, 9 + len);
      this._consume(9 + len);
      this._handleFrame(channel, kind, payload);
    }
  }

  _handleFrame(channel, kind, payload) {
    if (channel === 0 && kind === FRAME_DATA) {
      this._handleRpc(payload.toString('utf8'));
      return;
    }
    const ch = this.channels.get(channel);
    if (!ch) return;

    if (kind === FRAME_DATA) {
      ch.onData?.(payload);
      if (payload.length > 0) {
        // a paused stream (its reader is slow: pty-bridge's backpressure) keeps the credit until it resumes
        if (ch.paused) ch.owed = (ch.owed || 0) + payload.length;
        else this._sendCredit(channel, payload.length);
      }
    } else if (kind === FRAME_CLOSE) {
      let info = {};
      try {
        if (payload.length) info = JSON.parse(payload.toString('utf8'));
      } catch (_) {}
      this.channels.delete(channel);
      ch.onClose?.(info);
    }
  }

  _sendCredit(channel, n) {
    if (!this.proc || !this.proc.stdin.writable) return;
    const frame = Buffer.allocUnsafe(13);
    frame.writeUInt32LE(channel, 0);
    frame.writeUInt8(FRAME_CREDIT, 4);
    frame.writeUInt32LE(4, 5);
    frame.writeUInt32LE(n, 9);
    this.proc.stdin.write(frame);
  }

  _handleRpc(text) {
    let msg;
    try {
      msg = JSON.parse(text);
    } catch (_) {
      return;
    }

    if (msg.id !== undefined && this.pending.has(msg.id)) {
      const p = this.pending.get(msg.id);
      this.pending.delete(msg.id);
      if (msg.error) {
        const e = new Error(msg.error.message || 'rpc error');
        e.data = msg.error.data;
        p.reject(e);
      } else {
        p.resolve(msg.result);
      }
      return;
    }

    if (msg.method === 'event' && msg.params) {
      this._applyEvent(msg.params);
      return;
    }
    if (msg.type && (msg.seq !== undefined || msg.terminal !== undefined)) {
      this._applyEvent(msg);
    }
  }

  _applyEvent(ev) {
    const type = ev.type;
    const addr = ev.terminal;
    const data = ev.data;

    if (type === 'created' && data) {
      this._put(data.address || addr, data);
    } else if (type === 'removed' && addr) {
      this.terminals.delete(addr);
    } else if (type === 'missed') {
      this.call('terminal.list', { all: false })
        .then((res) => {
          this.terminals.clear();
          for (const t of res.terminals || []) this._put(t.address, t);
          this.emit('snapshot', this.listSnapshot());
        })
        .catch(() => {});
      return;
    } else if (addr) {
      const t = this.terminals.get(addr);
      if (t) {
        if (type === 'status') {
          const prevState = t.status && t.status.state;
          if (data && typeof data === 'object' && Object.prototype.hasOwnProperty.call(data, 'status')) {
            t.status = effectiveStatus(data.status);
          } else {
            t.status = effectiveStatus(data ?? null);
          }
          // status_ms is when the state changed, as herdr-core keeps it (it reports every OSC 7501, a repeat or a new progress too): the
          // stuck detector goes by the status fingerprint (agents.mjs statusSeen), not by this
          if ((prevState || null) !== ((t.status && t.status.state) || null)) t.status_ms = Date.now();
          t.reported = Boolean(t.status);
        } else if (type === 'title') {
          t.title = typeof data === 'string' ? data : (data?.title ?? t.title);
        } else if (type === 'turn') {
          t.turn = data?.turn ?? ((t.turn || 0) + 1);
        } else if (type === 'size' && data) {
          if (data.cols) t.cols = data.cols;
          if (data.rows) t.rows = data.rows;
        } else if (type === 'labels' && data) {
          t.labels = data.labels ?? data;
        } else if (type === 'finished') {
          t.state = 'finished';
          t.exit_code = data?.exit_code ?? null;
          t.status = null;
        } else if (type === 'restarted' && data) {
          this._put(addr, { ...t, ...data, state: 'live' });
        }
      } else if (!this.getting.has(addr)) {
        // one terminal.get per unknown address while it is in flight, however many events it sends meanwhile
        this.getting.add(addr);
        this.call('terminal.get', { terminal: addr })
          .then((res) => {
            if (res) {
              this._put(res.address, res);
              this.emit('snapshot', this.listSnapshot());
            }
          })
          .catch(() => {})
          .finally(() => this.getting.delete(addr));
      }
    }

    this.emit('hc-event', { event: ev, terminals: this.listSnapshot() });
  }

  // every terminal is kept with the status the box reads (agents.mjs effectiveStatus: an agent whose turn is over but that left a shell
  // running says `working`; it is idle)
  _put(addr, t) {
    if (t && typeof t === 'object' && t.status) t.status = effectiveStatus(t.status);
    this.terminals.set(addr, t);
  }

  // The live, visible terminals by creation: sorted again only when the map changed (filtered each time: a status or label
  // event changes a terminal in place).
  listSnapshot() {
    if (this.terminals.dirty) {
      this.sorted = Array.from(this.terminals.values()).sort((a, b) => (a.created_ms || 0) - (b.created_ms || 0));
      this.terminals.dirty = false;
    }
    const live = this.sorted.filter((t) => t.state === 'live' && !isHiddenTerminal(t));
    const chats = this.chats ? this.chats.rows() : [];
    return chats.length ? [...live, ...chats].sort((a, b) => (a.created_ms || 0) - (b.created_ms || 0)) : live;
  }

  _snapshotFingerprint(list) {
    return list
      .map((t) => [
        t.address,
        t.name || '',
        t.title || '',
        (t.foreground && t.foreground.name) || '',
        (t.foreground && t.foreground.cwd) || t.cwd || '',
        (t.status && t.status.app) || '',
        (t.status && t.status.state) || '',
        (t.status && t.status.msg) || '',
        (t.status && t.status.progress) ?? '',
        (t.labels && t.labels['swarmbox.title']) || '',
        (t.labels && t.labels['swarmbox.title_source']) || '',
        (t.labels && t.labels['swarmbox.past_titles']) || '',
        (t.labels && t.labels['swarmbox.pin_id']) || '',
        (t.labels && t.labels['swarmbox.worktree']) || '',
        (t.labels && t.labels['swarmbox.branch']) || '',
      ].join('\x1f'))
      .join('\x1e');
  }

  refreshTerminals() {
    if (this._refreshing || !this.proc || !this.proc.stdin.writable) return Promise.resolve(false);
    this._refreshing = true;
    const before = this._snapshotFingerprint(this.listSnapshot());
    return this.call('terminal.list', { all: false })
      .then((res) => {
        if (!res || !Array.isArray(res.terminals)) return false;
        this.terminals.clear();
        for (const t of res.terminals) this._put(t.address, t);
        const list = this.listSnapshot();
        if (this._snapshotFingerprint(list) !== before) {
          this.emit('snapshot', list);
          return true;
        }
        return false;
      })
      .catch(() => false)
      .finally(() => {
        this._refreshing = false;
      });
  }

  sendFrame(channel, kind, payload = Buffer.alloc(0)) {
    if (!this.proc || !this.proc.stdin.writable) return;
    const len = payload.length;
    const frame = Buffer.allocUnsafe(9 + len);
    frame.writeUInt32LE(channel, 0);
    frame.writeUInt8(kind, 4);
    frame.writeUInt32LE(len, 5);
    if (len > 0) payload.copy(frame, 9);
    this.proc.stdin.write(frame);
  }

  call(method, params = {}) {
    if (this.chats && this.chats.get(params.terminal)) return this.chats.call(method, params);
    return new Promise((resolve, reject) => {
      // before hello is answered hc reads lines: a call written then (a reconnect in progress) would wedge its framing
      if (!this.proc || !this.proc.stdin.writable || !this.framed) {
        reject(new Error('herdr-core is not connected'));
        return;
      }
      const id = this.nextId++;
      this.pending.set(id, { resolve, reject });
      const payload = Buffer.from(JSON.stringify({ jsonrpc: '2.0', id, method, params }), 'utf8');
      this.sendFrame(0, FRAME_DATA, payload);
    });
  }

  attach(terminal, cols, rows, handlers, history = 500) {
    if (this.chats && this.chats.get(terminal)) return Promise.reject(new Error(`${terminal} is a chat, not a terminal`));
    return new Promise((resolve, reject) => {
      if (!this.proc || !this.proc.stdin.writable) {
        reject(new Error('herdr-core is not connected'));
        return;
      }
      const id = this.nextId++;
      this.pending.set(id, {
        resolve: (res) => {
          const channel = res.channel;
          const entry = {
            onData: (payload) => handlers.onData?.(payload),
            onClose: (info) => handlers.onClose?.(info),
            paused: false,
            owed: 0,
          };
          // Register synchronously inside _onStdout before the next frame is parsed.
          this.channels.set(channel, entry);
          resolve({
            channel,
            terminal: res.terminal,
            write: (buf) => this.sendFrame(channel, FRAME_DATA, Buffer.isBuffer(buf) ? buf : Buffer.from(buf)),
            resize: (c, r) => {
              const b = Buffer.alloc(4);
              b.writeUInt16LE(Math.max(20, Math.min(400, Number(c) || 100)), 0);
              b.writeUInt16LE(Math.max(6, Math.min(200, Number(r) || 30)), 2);
              this.sendFrame(channel, FRAME_RESIZE, b);
            },
            focus: (focused) => {
              this.sendFrame(channel, FRAME_FOCUS, Buffer.from([focused ? 1 : 0]));
            },
            // backpressure: while paused hc gets no credit for what this stream read, so it stops sending past its window
            pause: () => {
              entry.paused = true;
            },
            resume: () => {
              if (!entry.paused) return;
              entry.paused = false;
              const owed = entry.owed;
              entry.owed = 0;
              if (owed > 0 && this.channels.get(channel) === entry) this._sendCredit(channel, owed);
            },
            close: () => {
              if (this.channels.has(channel)) {
                this.channels.delete(channel);
                this.sendFrame(channel, FRAME_CLOSE);
              }
            },
          });
        },
        reject,
      });

      const payload = Buffer.from(
        JSON.stringify({
          jsonrpc: '2.0',
          id,
          method: 'terminal.attach',
          params: {
            terminal,
            cols: Math.max(20, Math.min(400, Number(cols) || 100)),
            rows: Math.max(6, Math.min(200, Number(rows) || 30)),
            history,
          },
        }),
        'utf8',
      );
      this.sendFrame(0, FRAME_DATA, payload);
    });
  }
}

// ---------------------------------------------------------------------------
// Re-exports from split sibling modules (what the other modules and the tests import from here)
// ---------------------------------------------------------------------------
export {
  DEFAULT_THEME,
  THEME_ORDER,
  HERDR_THEMES,
  readSavedTheme,
  saveTheme,
} from './themes.mjs';

export {
  compactEvents,
  GoalEventsTail,
  releaseSysopLiveTail,
  sysopLiveTail,
  startNewConversation,
  readContextRepos,
  readContextState,
  readContextText,
  contextRepoTop,
  readSysopSnapshot,
  readSummaries,
  readSentinel,
  requireAudit,
  writeSysopConfig,
  AUTONOMY_LEVELS,
  runCommand,
  runCommandEnv,
} from './sysop-store.mjs';

export { readBoxConfigSnapshot } from './box-config.mjs';

export {
  normalizeAgentName,
  resolveDefaultAgent,
  cleanSessionTitle,
  defaultTitleForPath,
  givenTabName,
  terminalCwd,
  detectTerminalAgent,
  detectLiveAgent,
  readRecentDirs,
  noteRecentDir,
  buildAgentArgv,
  readPins,
  writePins,
  makePinId,
  syncPinsFromTerminals,
  buildPinsSnapshot,
  listInstalledAgents,
  readSessionPrefs,
  writeSessionPrefs,
  readWorktreePrefs,
  writeWorktreePrefs,
  runWorktreeCmd,
  publishTabEvent,
} from './pins-store.mjs';
