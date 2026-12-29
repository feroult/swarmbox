// Who listens in the box, read from /proc: no program runs for it.
import fs from 'node:fs';
import path from 'node:path';

const LOCAL = /^(?:0+|0100007F|00000000000000000000000001000000|0000000000000000FFFF00000100007F)$/; // the loopback, or every address
const LISTEN = '0A';
const HELPER = /language[-_]?server|\blsp\b|\bmcp\b|[-_]mcp|mcp[-_]/i; // what an agent starts for itself
const BOX_FILE = /^\/usr\/local\/(?:share|lib)\/swarmbox\//;
const ANCESTORS = 8;
const SHOWN = 120;

/** `agents`: the names and commands of the agents. `modules`: the folders where the addons keep their Python packages. */
export function portsOf({ proc = '/proc', agents = [], modules = [] } = {}) {
  const text = (...p) => { try { return fs.readFileSync(path.join(proc, ...p), 'latin1'); } catch (_) { return ''; } };
  const link = (...p) => { try { return fs.readlinkSync(path.join(proc, ...p)); } catch (_) { return ''; } };
  const names = new Set(agents);

  const sockets = new Map(); // inode -> port
  for (const line of ['tcp', 'tcp6'].flatMap((f) => text('net', f).split('\n').slice(1))) {
    const f = line.trim().split(/\s+/);
    const [addr = '', port = ''] = (f[1] || '').split(':');
    if (f[3] === LISTEN && LOCAL.test(addr) && f[9] !== '0') sockets.set(f[9], parseInt(port, 16));
  }

  const of = (pid) => ({
    argv: Buffer.from(text(pid, 'cmdline'), 'latin1').toString('utf8').split('\0').filter(Boolean), exe: link(pid, 'exe'),
    parent: Number(text(pid, 'stat').split(') ').at(-1).split(' ')[1]) || 0, // "pid (name) S parent": a name may hold ") "
  });
  const files = (p) => [p.exe, ...p.argv.slice(0, 2)].filter(Boolean);
  const isAgent = (p) => files(p).some((f) => names.has(path.basename(f).replace(/\.[cm]?js$/, '')));
  const isAddon = ({ argv }) => { const m = argv[argv.indexOf('-m') + 1]; return argv.includes('-m') && /^\w+$/.test(m || '') && modules.some((d) => fs.existsSync(path.join(d, m))); };
  function* above(p) { for (let pid = p.parent, n = 0; pid > 1 && n < ANCESTORS; n += 1) { const a = of(String(pid)); yield a; pid = a.parent; } }
  /** Not a server of the person's: an agent, a part of the box, what an agent started for itself, or a stand-in of the box's own tests, which counts who asks it. */
  const inner = (pid, p) => isAgent(p) || isAddon(p) || files(p).some((f) => BOX_FILE.test(f)) || text(pid, 'environ').split('\0').includes('SWARMBOX_TEST_SUITE=1')
    || (HELPER.test(p.argv.join(' ')) && [...above(p)].some(isAgent));

  const found = new Map(); // port -> { pid, cwd, command, inner }
  if (!sockets.size) return found;
  for (const pid of fs.readdirSync(proc).filter((d) => /^\d+$/.test(d))) {
    let fds = [];
    try { fds = fs.readdirSync(path.join(proc, pid, 'fd')); } catch (_) { continue; }
    let owner = null;
    for (const fd of fds) {
      const port = sockets.get((/^socket:\[(\d+)\]$/.exec(link(pid, 'fd', fd)) || [])[1]);
      if (!port || found.has(port)) continue;
      if (!owner) {
        const p = of(pid);
        owner = { pid: Number(pid), cwd: link(pid, 'cwd'), command: [path.basename(p.argv[0] || ''), ...p.argv.slice(1, 3)].join(' ').slice(0, SHOWN), inner: inner(pid, p) };
      }
      found.set(port, owner);
    }
  }
  return found;
}
