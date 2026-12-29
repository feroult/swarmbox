// A headless Chromium on T3 Code's own page, for tests/e2e/t3.mjs: it types and presses as a person does. The protocol is Chromium's own (CDP).
import { spawn } from 'node:child_process';
import { assert, fs, path, sleep, until } from '../api/kit.mjs';

const RUN = `(words) => [...document.querySelectorAll('button, [role=button], [role=radio], [role=option], label')].find((b) => b.offsetParent && ((b.getAttribute('aria-label') || '') === words || b.innerText.trim().split('\\n')[0] === words))`;

export class Page {
  static async open(url, { width = 1280, height = 860, mobile = false, dir, flags = [] } = {}) {
    const p = new Page();
    p.n = 0;
    p.waits = new Map();
    p.errors = [];
    fs.mkdirSync(dir, { recursive: true });
    p.proc = spawn('chromium', ['--headless=new', '--no-sandbox', '--disable-gpu', '--remote-debugging-port=0', `--user-data-dir=${dir}`, `--window-size=${width},${height}`, ...flags, 'about:blank'], { stdio: 'ignore' });
    const file = path.join(dir, 'DevToolsActivePort');
    const port = await until(() => fs.existsSync(file) && fs.readFileSync(file, 'utf8').split('\n')[0], 'the browser');
    const { webSocketDebuggerUrl: at } = await until(async () => (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === 'page'), 'its page');
    p.ws = new WebSocket(at);
    await new Promise((ok, no) => { p.ws.onopen = ok; p.ws.onerror = no; });
    p.ws.onmessage = ({ data }) => {
      const m = JSON.parse(data);
      if (m.method === 'Runtime.exceptionThrown') p.errors.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text);
      const w = p.waits.get(m.id);
      p.waits.delete(m.id);
      if (w) (m.error ? w.no(new Error(m.error.message)) : w.ok(m.result));
    };
    await p.call('Runtime.enable');
    await p.call('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: mobile ? 2 : 1, mobile });
    await p.go(url);
    return p;
  }

  call(method, params = {}) { this.n += 1; const { n } = this; this.ws.send(JSON.stringify({ id: n, method, params })); return new Promise((ok, no) => { this.waits.set(n, { ok, no }); }); }

  async eval(code) {
    const r = await this.call('Runtime.evaluate', { expression: code, awaitPromise: true, returnByValue: true });
    assert.equal(r.exceptionDetails, undefined, JSON.stringify(r.exceptionDetails || {}).slice(0, 400));
    return r.result.value;
  }

  async go(url) { await this.call('Page.navigate', { url }); }
  text() { return this.eval('document.body ? document.body.innerText : ""'); }
  sees(what, ms = 30000) { return until(async () => { const t = await this.text().catch(() => ''); return what.test(t) && t; }, `${what} on the page`, ms); }
  async press(words, ms = 15000) {
    const at = await until(() => this.eval(`(() => { const b = (${RUN})(${JSON.stringify(words)}); if (!b) return null; b.scrollIntoView({ block: 'nearest' }); const r = b.getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2]; })()`).catch(() => null), `the button ${words}`, ms);
    for (const type of ['mousePressed', 'mouseReleased']) await this.call('Input.dispatchMouseEvent', { type, x: at[0], y: at[1], button: 'left', clickCount: 1 });
  }

  has(words) { return this.eval(`Boolean((${RUN})(${JSON.stringify(words)}))`); }
  async key(key, more = {}) { for (const type of ['keyDown', 'keyUp']) await this.call('Input.dispatchKeyEvent', { type, key, code: key, windowsVirtualKeyCode: { Enter: 13, Escape: 27 }[key], ...(type === 'keyDown' && key === 'Enter' ? { text: '\r' } : {}), ...more }); }

  /** What a person writes in the box of the thread that is open. */
  async write(words, { enter = true } = {}) {
    await until(() => this.eval(`(() => { const e = document.querySelector('[data-testid="composer-editor"]'); if (!e) return false; e.focus(); return document.activeElement === e || e.contains(document.activeElement); })()`), 'the composer');
    await this.call('Input.insertText', { text: words });
    await sleep(150);
    // a page that has just opened keeps the words in its field: a person sees it and presses again
    if (enter) await until(async () => { await this.key('Enter'); await sleep(400); return !(await this.eval(`document.querySelector('[data-testid="composer-editor"]')?.innerText || ''`)).includes(words.slice(0, 20)); }, 'the words to leave the field', 20000);
  }

  async shot(file) { fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, Buffer.from((await this.call('Page.captureScreenshot', { format: 'png' })).data, 'base64')); }
  close() { this.ws.close(); this.proc.kill('SIGKILL'); }
}
