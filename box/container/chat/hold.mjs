// What the holder of one agent in program mode does (holder.mjs is its process): it owns the agent's stdin and stdout and writes down everything
// that passes, so the engine can stop, crash or be updated while the agent works. It understands nothing of what it carries.
//
//   hold(DIR, ...)             DIR/start.json: {cmd, args, cwd, env, clean, unset, resume, sock}
//
// DIR/log.jsonl grows by one line per message: {t, d, v[, w]}. d: "start", "i" (to the agent), "o" (from it), "e" (its stderr, or a line
// that is not JSON), "end", and whatever the engine asks it to write down. The socket speaks lines of JSON:
//   {"from": BYTE}            the log from that byte, then {"d":"live"}, then every new line as it is written
//   {"send": [{"v", "w"}]}    messages for the agent; w names one: a second message with the same w is dropped, so an engine that
//                             died while it sent (or two of them) can never make the agent hear a message twice
//   {"log": [{"d", "v"}]}     lines for the log only
//   {"stop": true}            end the agent: its input closes, then TERM, then KILL
import fs from 'node:fs';
import net from 'node:net';
import path from 'node:path';
import { lineReader, parseJson } from './lines.mjs';

const MAX_STRAY = 2000; // characters kept of a line that is not a message

/**
 * `spawn`: starts the agent, as node:child_process does; `env`: what the agent gets unless start.json says `clean`; `pid`: who holds, for the log;
 * `leave(server, fd)`: the agent has ended and all is written.
 */
export function hold(dir, { spawn, env: outer, pid, termMs, killMs, leave }) {
  const start = JSON.parse(fs.readFileSync(path.join(dir, 'start.json'), 'utf8'));
  fs.rmSync(path.join(dir, 'start.json'), { force: true }); // its env may hold a sign-in: it stays in the process alone
  const logFile = path.join(dir, 'log.jsonl');
  const sockFile = start.sock; // in the run folder: the state folder may be on a drive of the host that holds no socket
  const fd = fs.openSync(logFile, 'a+', 0o600);
  const clients = new Set();
  const sent = new Set();
  let ended = false;
  let stopping = false;
  let harder = []; // the timers of a stop

  function log(d, v, w) {
    const line = `${JSON.stringify({ t: Date.now(), d, v, ...(w ? { w } : {}) })}\n`;
    const buf = Buffer.from(line);
    // a short write (a full disk) must not leave half a line that the next one would continue
    for (let at = 0; at < buf.length;) at += fs.writeSync(fd, buf, at);
    for (const c of clients) c.write(buf);
  }

  const env = { ...(start.clean ? {} : outer), ...start.env }; // clean: what is not given is not there
  for (const k of start.unset || []) delete env[k];
  const child = spawn(start.cmd, start.args, { cwd: start.cwd, env, stdio: ['pipe', 'pipe', 'pipe'] });
  log('start', { pid: child.pid || null, holder: pid, args: start.args, resume: start.resume || null });

  child.stdin.on('error', () => {});
  child.stdout.on('data', lineReader((line) => {
    if (!line) return;
    const v = parseJson(line);
    if (v && typeof v === 'object') log('o', v);
    else log('e', line.slice(0, MAX_STRAY));
  }));
  child.stderr.on('data', lineReader((line) => { if (line) log('e', line.slice(0, MAX_STRAY)); }));

  function finish(code, signal) {
    if (ended) return;
    ended = true;
    harder.forEach(clearTimeout);
    try { fs.unlinkSync(sockFile); } catch (_) {}
    log('end', { code, signal, asked: stopping });
    for (const c of clients) c.end();
    leave(server, fd);
  }
  child.on('error', (err) => { log('e', err.message); finish(127, null); });
  child.on('close', finish);

  function stop() {
    if (stopping) return;
    stopping = true;
    child.stdin.end();
    harder = [
      setTimeout(() => child.kill('SIGTERM'), termMs).unref(),
      // a grandchild may keep the pipes open after the agent is gone: "close" would wait for it for ever
      setTimeout(() => { child.kill('SIGKILL'); setTimeout(() => finish(child.exitCode, child.signalCode || 'SIGKILL'), 200); }, killMs).unref(),
    ];
  }

  function replay(c, from) {
    const size = fs.fstatSync(fd).size;
    const buf = Buffer.alloc(1 << 20);
    for (let at = Math.max(0, from); at < size;) {
      const n = fs.readSync(fd, buf, 0, Math.min(buf.length, size - at), at);
      if (!n) break;
      c.write(Buffer.from(buf.subarray(0, n)));
      at += n;
    }
    c.write('{"d":"live"}\n');
    clients.add(c);
  }

  try { fs.unlinkSync(sockFile); } catch (_) {}
  const server = net.createServer((c) => {
    c.on('error', () => {});
    c.on('close', () => clients.delete(c));
    c.on('data', lineReader((line) => {
      const m = parseJson(line);
      if (!m) return;
      if (Number.isInteger(m.from)) replay(c, m.from);
      for (const x of m.log || []) log(x.d, x.v);
      for (const x of m.send || []) {
        if (ended || stopping || (x.w && sent.has(x.w))) continue;
        if (x.w) sent.add(x.w);
        log('i', x.v, x.w); // written before it is sent: what the agent may have heard is always on record
        child.stdin.write(`${JSON.stringify(x.v)}\n`);
      }
      if (m.stop) stop();
    }));
  });
  server.listen(sockFile);
  return { stop, server };
}
