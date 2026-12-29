// The terminals of the box, as the core uses them: always the command swarmbox-tabs, which alone knows the multiplexer.
import { execFile, spawn } from 'node:child_process';
import { createInterface } from 'node:readline';

export class Tabs {
  constructor({ env = process.env, bin = env.SWARMBOX_CORE_TABS_CMD || 'swarmbox-tabs', log = () => {}, backoff = [200, 1000, 5000, 15000] }) {
    Object.assign(this, { env, bin, log, backoff, stopped: false, here: false });
  }

  run(args, stdin = '') {
    return new Promise((resolve, reject) => {
      const child = execFile(this.bin, args, { env: this.env, timeout: 60000, maxBuffer: 1 << 25 }, (err, out) => {
        let o = null;
        try { o = JSON.parse(out); } catch (_) {}
        if (o && !o.err) resolve(o);
        else if (o) reject(Object.assign(new Error(o.msg || o.err), { code: o.err }));
        else reject(Object.assign(new Error(`swarmbox-tabs gave no answer: ${(err && err.message) || 'nothing'}`), { away: true }));
      });
      child.stdin.on('error', () => {});
      child.stdin.end(stdin);
    });
  }

  /** { at, tabs } as they are now. */
  now() { return this.run(['watch', '--once']); }

  /** { at, tabs } now and at each change, for ever. */
  follow(told) {
    let tries = 0;
    const open = () => {
      if (this.stopped) return;
      const p = spawn(this.bin, ['watch'], { env: this.env, stdio: ['pipe', 'pipe', 'ignore'] }); // it ends with its input, so never outlives the core
      this.child = p;
      p.stdin.on('error', () => {});
      createInterface({ input: p.stdout }).on('line', (line) => {
        let o = null;
        try { o = JSON.parse(line); } catch (_) { return; }
        this.here = !o.err;
        if (o.err) { this.log(`the terminals are not followed: ${o.msg || o.err}`); return; }
        tries = 0;
        told(o);
      });
      p.on('error', (err) => { this.log(`the terminals cannot be followed: ${err.message}`); again(); });
      p.on('exit', () => again());
    };
    let due = false;
    const again = () => {
      if (due || this.stopped) return;
      due = true;
      this.here = false;
      if (!tries) this.log('the terminals are not followed for a moment');
      this.timer = setTimeout(() => { due = false; open(); }, this.backoff[Math.min(tries, this.backoff.length - 1)]);
      tries += 1;
    };
    open();
  }

  /** Resolved when nothing of it runs. */
  stop() {
    this.stopped = true;
    clearTimeout(this.timer);
    const p = this.child;
    if (!p || p.exitCode !== null || p.signalCode || !p.pid) return Promise.resolve();
    const gone = new Promise((resolve) => { p.once('exit', resolve); });
    p.stdin.end();
    p.kill();
    return gone;
  }
}
