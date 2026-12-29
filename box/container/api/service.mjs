// A block with an API as a process of the box: one at a time on its socket, its log lines, and how it leaves.
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';

const p = (n) => String(n).padStart(2, '0');
/** The lines of a log, with the time and who says it, as the other services write theirs. */
export const logger = (name) => (line) => {
  const d = new Date();
  console.log(`${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())} ${name}[${process.pid}]: ${line}`);
};

/** `make({ log, crash })` -> (or a promise of) { server, start, stop, about }. Exit 3: another one is running, and two on one journal would give two events one number. */
export async function serve({ name, sock, make, crashAt = '' }) {
  const log = logger(name);
  process.umask(0o077);
  fs.mkdirSync(path.dirname(sock), { recursive: true, mode: 0o700 });
  const answers = await new Promise((resolve) => {
    const req = http.get({ socketPath: sock, path: '/v1/events', timeout: 2000 }, (res) => { res.resume(); resolve(true); });
    req.on('error', () => resolve(false));
    req.on('timeout', () => { req.destroy(); resolve(true); }); // somebody holds it, however slow
  });
  if (answers) { log(`another ${name} is running`); process.exit(3); }

  // Test only: die like a crash at a named place (begun, done, ended)
  const crash = (where) => { if (crashAt === where) process.kill(process.pid, 'SIGKILL'); };
  const { server, start, stop, about } = await make({ log, crash });
  fs.rmSync(sock, { force: true });
  server.listen(sock, () => {
    fs.chmodSync(sock, 0o600);
    start();
    log(`listening on ${sock}, ${about()}`);
  });

  let stopping = false;
  for (const s of ['SIGTERM', 'SIGINT']) {
    process.on(s, () => {
      if (stopping) return;
      stopping = true;
      const gone = stop();
      fs.rmSync(sock, { force: true });
      const leave = () => process.exit(0);
      setTimeout(leave, 1000);
      Promise.resolve(gone).then(leave);
    });
  }
  // one line before the stack that Node writes: what the supervisor says of a fall (sup_last_error in container/entrypoint.sh)
  process.on('uncaughtExceptionMonitor', (err) => {
    const at = String((err && err.stack) || '').split('\n').find((l) => /^\s+at /.test(l) && !/node:/.test(l));
    log(`uncaught ${(err && err.name) || 'Error'}: ${String((err && err.message) || err).split('\n')[0]}${at ? ` (${at.trim()})` : ''}`);
  });
  process.on('unhandledRejection', (err) => log(`unhandled: ${(err && err.stack) || err}`));
}
