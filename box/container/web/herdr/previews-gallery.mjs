// The previews gallery (docs/previews.md): one page of the Studio (/previews) listing the dev servers of the box, with their
// addresses and a live health check.
//
//   GET /api/previews   {"web_port": N, "domains": [...], "in_panel": true, "previews": [entry...]}
// (in_panel: the Studio, at the address it was reached at, may show a preview in its panel; else Open opens a browser tab)
//
// An entry is a port shared with swarmbox-preview (shared: true), or a port some program of a repository listens on that is
// not shared yet (shared: false: the page offers the command that shares it, since the Studio proxies registered ports only):
//   {"port": 3030, "name": "hello", "shared": true, "added": 1764500000,
//    "status": "up" | "listening" | "down", "http_status": 200, "latency_ms": 4, "title": "My app",
//    "repo": {"name": "app", "root": "/home/agent/app", "branch": "main", "is_worktree": false, "cwd": "..."} | null,
//    "command": "vite", "urls": {"public": [...], "local": [...]}}
// "up": an HTTP answer; "listening": the port accepts but answers no HTTP in time; "down": nothing accepts.
// The owner of a port is found in /proc (net/tcp and tcp6, then the fd links of the processes the box can read): no subprocess.

import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { PUBLIC_DIR, sendJson, serveFile } from './http-utils.mjs';
import { runCommand } from './sysop-store.mjs';
import { resolveGitRepoInfo } from './repo-discovery.mjs';
import { isAgent } from './agents.mjs';
import { NAME_LABEL_RE, createRegistryReader, studioMayFramePreviews } from './preview-proxy.mjs';

const PROBE_TIMEOUT_MS = 1500;
const TITLE_BYTES = 64 * 1024;

// The listening TCP sockets of /proc/net/tcp{,6} on the loopback or every address: Map(inode -> port).
export function listeningSockets(procRoot = '/proc') {
  const out = new Map();
  for (const file of ['tcp', 'tcp6']) {
    let text = '';
    try { text = fs.readFileSync(path.join(procRoot, 'net', file), 'utf8'); } catch (_) { continue; }
    for (const line of text.split('\n').slice(1)) {
      const f = line.trim().split(/\s+/);
      if (f.length < 10 || f[3] !== '0A') continue;               // 0A: LISTEN
      const [addr, portHex] = f[1].split(':');
      const local = /^0+$/.test(addr) || addr === '0100007F' || addr === '00000000000000000000000001000000'
        || addr === '0000000000000000FFFF00000100007F';
      if (!local) continue;
      const port = parseInt(portHex, 16);
      if (port > 0 && f[9] !== '0') out.set(f[9], port);
    }
  }
  return out;
}

// The agents' own servers and the box's own services: never a dev server of the user's, so "Detected, not shared" leaves them
// out. They are noise on the page (Antigravity alone listens on a few random ports that answer 404), and sharing one would
// expose an agent's or the box's internal endpoint through the tunnel. Matched on the owning process (argv and exe), not on
// port numbers, which are random.
// An agent is a program of the agent registry (agents.mjs: id, command or alias of an agent addon), run as itself or by an
// interpreter (node .../<agent>.js). The box's services are named here because they are the box's own, not agents.
const BOX_MODULES = new Set(['swarmbox_sysop', 'swarmbox_voice', 'swarmbox_models']);   // python3 -m <module>: Sysop, voice, local models
const BOX_FILES = /^\/usr\/local\/(share|lib)\/swarmbox\//;                            // the installed Web Studio (herdr-web/server.mjs)
const AGENT_HELPERS = /language[-_]?server|\blsp\b|\bmcp\b|[-_]mcp|mcp[-_]/i;          // what an agent starts for itself: LSP, MCP
const ANCESTORS = 8;

function isAgentCli(p) {
  return [p.exe, ...p.argv.slice(0, 2)].filter(Boolean).some((a) => isAgent(path.basename(a).replace(/\.[cm]?js$/, '')));
}

// isInternalServer({argv, exe}, [parent, grandparent, ...]) -> true for an agent, a box service, or a language/MCP server an
// agent started. A dev server an agent started (npm run dev, vite, python -m http.server) is the user's: false.
export function isInternalServer(proc, ancestors = []) {
  const p = { argv: proc.argv || [], exe: proc.exe || '' };
  if (isAgentCli(p)) return true;
  const m = p.argv.indexOf('-m');
  if (m >= 0 && BOX_MODULES.has(p.argv[m + 1])) return true;
  if ([p.exe, ...p.argv.slice(0, 2)].some((a) => BOX_FILES.test(a || ''))) return true;
  return AGENT_HELPERS.test(p.argv.join(' ')) && ancestors.some((a) => isAgentCli({ argv: a.argv || [], exe: a.exe || '' }));
}

// A process of the box's own test suite (tests/run.sh exports SWARMBOX_TEST_SUITE=1 to every test it runs): its servers are
// stubs that count the requests they get, so the gallery neither lists nor probes them (a probe made a test fail).
export function isTestSuiteProcess(procRoot, pid) {
  try {
    return fs.readFileSync(path.join(procRoot, String(pid), 'environ'), 'latin1').split('\0').includes('SWARMBOX_TEST_SUITE=1');
  } catch (_) {
    return false;
  }
}

// {argv, exe, ppid} of a process of /proc, or null when it is gone or not readable.
function procInfo(procRoot, pid) {
  try {
    const argv = fs.readFileSync(path.join(procRoot, String(pid), 'cmdline'), 'utf8').split('\0').filter(Boolean);
    let exe = '';
    let ppid = 0;
    try { exe = fs.readlinkSync(path.join(procRoot, String(pid), 'exe')); } catch (_) {}
    try {
      const stat = fs.readFileSync(path.join(procRoot, String(pid), 'stat'), 'utf8');
      ppid = Number(stat.slice(stat.lastIndexOf(')') + 2).split(' ')[1]) || 0;   // "pid (comm) S ppid ...": comm may hold ") "
    } catch (_) {}
    return { argv, exe, ppid };
  } catch (_) {
    return null;
  }
}

function ancestorsOf(procRoot, info) {
  const out = [];
  for (let pid = info.ppid; pid > 1 && out.length < ANCESTORS; ) {
    const a = procInfo(procRoot, pid);
    if (!a) break;
    out.push(a);
    pid = a.ppid;
  }
  return out;
}

// Map(port -> {pid, cwd, command, internal}) for the listening sockets owned by a process this user can read
// (internal: isInternalServer, or a process of the test suite: isTestSuiteProcess).
export function portOwners(procRoot = '/proc') {
  const sockets = listeningSockets(procRoot);
  const owners = new Map();
  if (!sockets.size) return owners;
  let pids = [];
  try { pids = fs.readdirSync(procRoot).filter((d) => /^\d+$/.test(d)); } catch (_) { return owners; }
  for (const pid of pids) {
    let fds = [];
    try { fds = fs.readdirSync(path.join(procRoot, pid, 'fd')); } catch (_) { continue; }
    let internal = null;
    for (const fd of fds) {
      let link = '';
      try { link = fs.readlinkSync(path.join(procRoot, pid, 'fd', fd)); } catch (_) { continue; }
      const m = /^socket:\[(\d+)\]$/.exec(link);
      if (!m || !sockets.has(m[1])) continue;
      const port = sockets.get(m[1]);
      if (owners.has(port)) continue;
      let cwd = '';
      try { cwd = fs.readlinkSync(path.join(procRoot, pid, 'cwd')); } catch (_) {}
      const info = procInfo(procRoot, pid) || { argv: [], exe: '', ppid: 0 };
      const command = info.argv.slice(0, 3).map((a, i) => (i === 0 ? path.basename(a) : a)).join(' ').slice(0, 120);
      if (internal === null) {
        internal = isTestSuiteProcess(procRoot, pid)
          || isInternalServer(info, AGENT_HELPERS.test(info.argv.join(' ')) ? ancestorsOf(procRoot, info) : []);
      }
      owners.set(port, { pid: Number(pid), cwd, command, internal });
    }
  }
  return owners;
}

function extractTitle(html) {
  const m = /<title[^>]*>([\s\S]*?)<\/title>/i.exec(html);
  if (!m) return '';
  return m[1].replace(/\s+/g, ' ').trim()
    .replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;/g, "'")
    .slice(0, 160);
}

// probePort(3030) -> {status, http_status, latency_ms, title}: a GET / on 127.0.0.1, as the proxy would send it.
export function probePort(port, timeoutMs = PROBE_TIMEOUT_MS) {
  return new Promise((resolve) => {
    const started = Date.now();
    let connected = false;
    let done = false;
    const finish = (v) => { if (!done) { done = true; resolve({ latency_ms: Date.now() - started, ...v }); } };
    const req = http.request({
      host: '127.0.0.1', port, method: 'GET', path: '/',
      headers: { host: `127.0.0.1:${port}`, accept: 'text/html,*/*', 'user-agent': 'swarmbox-previews' },
    });
    const timer = setTimeout(() => {
      req.destroy();
      finish({ status: connected ? 'listening' : 'down', http_status: null, title: '' });
    }, timeoutMs);
    req.on('socket', (s) => s.on('connect', () => { connected = true; }));
    req.on('response', (res) => {
      const isHtml = /html/i.test(String(res.headers['content-type'] || ''));
      let body = '';
      const end = () => {
        clearTimeout(timer);
        req.destroy();
        finish({ status: 'up', http_status: res.statusCode, title: isHtml ? extractTitle(body) : '' });
      };
      if (!isHtml) return end();
      res.setEncoding('utf8');
      res.on('data', (d) => {
        body += d;
        if (body.length >= TITLE_BYTES || /<\/title>/i.test(body)) end();
      });
      res.on('end', end);
      res.on('error', end);
    });
    req.on('error', () => {
      clearTimeout(timer);
      finish({ status: connected ? 'listening' : 'down', http_status: null, title: '' });
    });
    req.end();
  });
}

// The addresses of a shared port, as swarmbox-preview prints them: by name before by number; the flat ones (<label>-<studio label>.
// <parent>, for each flat Studio host) before the nested ones (<label>.<domain>).
export function previewUrls(port, name, domains, webPort, flat = []) {
  const labels = (NAME_LABEL_RE.test(name || '') && !/^port\d+$/.test(name) ? [name] : []).concat(String(port));
  const flatUrls = flat.flatMap((h) => {
    const dot = h.indexOf('.');
    return labels.map((l) => `https://${l}-${h.slice(0, dot)}.${h.slice(dot + 1)}/`);
  });
  return {
    public: flatUrls.concat(domains.flatMap((d) => labels.map((l) => `https://${l}.${d}/`))),
    local: labels.map((l) => `http://${l}.localhost:${webPort}/`),
  };
}

// createPreviewsGallery({registryFile, procRoot, reservedPorts, webPort, probe, owners}).list() -> the body of /api/previews.
export function createPreviewsGallery(options = {}) {
  const readRegistry = options.readRegistry || createRegistryReader(options.registryFile);
  const procRoot = options.procRoot || '/proc';
  const reserved = new Set((options.reservedPorts || []).map(Number));
  const probe = options.probe || probePort;
  const owners = options.owners || (() => portOwners(procRoot));

  async function list({ webPort = options.webPort || 7681, host = '' } = {}) {
    const reg = readRegistry();
    const domains = [...reg.domains].filter((d) => d !== 'localhost');   // the registry's and previews-host.json's
    const flat = reg.flat ? [...reg.flat.keys()] : [];                     // previews-host.json's "flat", SWARMBOX_PREVIEWS_FLAT
    const owned = owners();
    const ports = new Set(reg.ports.keys());
    // A port not shared is a dev server when the program that listens on it runs in a repository and is not an agent's or the
    // box's own (isInternalServer). A shared port is listed whatever owns it.
    const repos = new Map();
    for (const [port, o] of owned) {
      if (reserved.has(port) || port === webPort) continue;
      const repo = o.cwd ? resolveGitRepoInfo(o.cwd) : null;
      repos.set(port, repo);
      if (repo && !o.internal) ports.add(port);
    }
    const entries = await Promise.all([...ports].sort((a, b) => a - b).map(async (port) => {
      const shared = reg.ports.has(port);
      const entry = shared ? reg.ports.get(port) : {};
      const name = typeof entry.name === 'string' ? entry.name : '';
      const o = owned.get(port) || null;
      const repo = repos.get(port) || null;
      const health = await probe(port);
      return {
        port,
        name,
        shared,
        added: Number.isFinite(entry.added) ? entry.added : null,
        ...health,
        repo: repo ? { name: repo.name, root: repo.root, branch: repo.branch || '', is_worktree: Boolean(repo.is_worktree), cwd: o.cwd } : null,
        command: o ? o.command : '',
        urls: shared ? previewUrls(port, name, domains, webPort, flat) : { public: [], local: [] },
      };
    }));
    // in_panel: whether the Studio, at the host it was reached at, may frame its previews (preview-proxy.mjs, studioFrameOrigins)
    return { web_port: webPort, domains, in_panel: studioMayFramePreviews(host, reg), previews: entries };
  }

  return { list };
}

let defaultGallery = null;

// Sharing and stopping a share go through swarmbox-preview, the one writer of the registry (it holds the registry's lock):
//   POST /api/previews/<port>     share that port (a server the list detected) -> {"ok": true, "shared": port, "urls": [...]}
//   DELETE /api/previews/<port>   stop sharing that port                     -> {"ok": true, "removed": [port]}
//   POST /api/previews/prune      stop sharing every port nothing listens on -> {"ok": true, "removed": [ports]}
// (the same-origin rule of every mutating /api/ route applies: http-routes.mjs)
export const PREVIEW_BIN = process.env.SWARMBOX_TEST_PREVIEW_BIN || 'swarmbox-preview';

// Runs `swarmbox-preview <args> --json` and answers its JSON (with ok: true), or its message: 400 when it refused (exit 2).
export async function runPreview(res, args) {
  const r = await runCommand(PREVIEW_BIN, [...args, '--json'], null, 15000);
  let out = null;
  try { out = r.ok ? JSON.parse(r.stdout) : null; } catch (_) { out = null; }
  if (!out || typeof out !== 'object') {
    const message = String(r.stderr || '').replace(/^swarmbox-preview:\s*/, '') || `swarmbox-preview ${args[0]} failed`;
    sendJson(res, r.code === 2 ? 400 : 500, { ok: false, error: `preview_${args[0]}_failed`, message });
    return;
  }
  sendJson(res, 200, { ok: true, ...out });
}

// GET /api/previews; GET /previews (the page); the two above. ctx.previewsGallery: the gateway's (server.mjs), else one on the
// default registry.
export async function handlePreviewsRoutes(req, res, pathname, ctx = {}) {
  const one = /^\/api\/previews\/(\d{1,5})$/.exec(pathname);
  if (one && req.method === 'POST') {
    await runPreview(res, ['add', one[1]]);
    return true;
  }
  if (one && req.method === 'DELETE') {
    await runPreview(res, ['rm', one[1]]);
    return true;
  }
  if (pathname === '/api/previews/prune' && req.method === 'POST') {
    await runPreview(res, ['rm', '--down']);
    return true;
  }
  if (req.method !== 'GET' && req.method !== 'HEAD') return false;
  if (pathname === '/previews') {
    serveFile(res, path.join(PUBLIC_DIR, 'previews.html'), false);
    return true;
  }
  if (pathname !== '/api/previews') return false;
  const g = ctx.previewsGallery || (defaultGallery ||= createPreviewsGallery({ reservedPorts: [7681] }));
  // The local address keeps the port the page was reached at (the web port, or the voice front before it).
  const m = /:(\d+)$/.exec(String(req.headers.host || ''));
  const webPort = m ? Number(m[1]) : Number(process.env.SWARMBOX_WEB_PORT || 7681);
  sendJson(res, 200, await g.list({ webPort, host: req.headers.host }));
  return true;
}
