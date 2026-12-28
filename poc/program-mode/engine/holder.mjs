// Holds one agent process and writes down everything that passes, so the engine can stop, crash or be updated while the agent works.
// node holder.mjs DIR   DIR/start.json {cmd, args, cwd, env}. DIR/log.jsonl grows by one line per message: {t, d, v}
// d: "i" to the agent, "o" from it, "e" its stderr, "start", "end". DIR/sock: a client says {from: BYTE}, gets the log from there, the word
// {"d":"live"}, and then every new line; it may say {send: [messages]} and {stop: true}.
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import net from 'node:net';
import readline from 'node:readline';

const dir = process.argv[2];
const start = JSON.parse(fs.readFileSync(`${dir}/start.json`, 'utf8'));
const file = `${dir}/log.jsonl`;
const fd = fs.openSync(file, 'a', 0o600);
const live = new Set();
function log(d, v) { const l = `${JSON.stringify({ t: Date.now(), d, v })}\n`; fs.writeSync(fd, l); for (const c of live) c.write(l); }

const child = spawn(start.cmd, start.args, { cwd: start.cwd, env: { ...process.env, ...start.env }, stdio: ['pipe', 'pipe', 'pipe'] });
log('start', { pid: child.pid, args: start.args, resume: start.resume || null });
child.stdin.on('error', () => {});
readline.createInterface({ input: child.stdout }).on('line', (l) => { let v; try { v = JSON.parse(l); } catch { log('e', l.slice(0, 2000)); return; } log('o', v); });
readline.createInterface({ input: child.stderr }).on('line', (l) => log('e', l.slice(0, 2000)));
child.on('error', (e) => log('e', e.message));
child.on('close', (code, signal) => { log('end', { code, signal }); try { fs.unlinkSync(`${dir}/sock`); } catch {} for (const c of live) c.end(); setTimeout(() => process.exit(0), 100); });
function stop() { child.stdin.end(); setTimeout(() => child.kill('SIGTERM'), 400); setTimeout(() => child.kill('SIGKILL'), 3000); }

try { fs.unlinkSync(`${dir}/sock`); } catch {}
net.createServer((c) => {
  c.on('error', () => {}); c.on('close', () => live.delete(c));
  readline.createInterface({ input: c }).on('error', () => {}).on('line', (l) => {
    const m = JSON.parse(l);
    if (m.from !== undefined) { c.write(fs.readFileSync(file).subarray(m.from)); c.write('{"d":"live"}\n'); live.add(c); }
    for (const v of m.send || []) { log('i', v); child.stdin.write(`${JSON.stringify(v)}\n`); }
    if (m.stop) stop();
  });
}).listen(`${dir}/sock`, () => fs.chmodSync(`${dir}/sock`, 0o600));
process.on('SIGHUP', () => {}); process.on('SIGTERM', stop);
