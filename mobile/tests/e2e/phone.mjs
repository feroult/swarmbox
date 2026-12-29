// The app in a headless Chromium of the size of a telephone, used as a person does: what is on the screen is pressed and written in.
import { Page } from '../../../box/tests/support/t3/page.mjs';
import { sleep, until } from '../../../box/tests/support/api/kit.mjs';

const FIND = `(words, field) => [...document.querySelectorAll(field ? 'input, textarea' : '[role=button], [role=switch], [role=tab], [role=link], button, a')].filter((b) => {
  const label = b.getAttribute('aria-label') || b.placeholder || '';
  if (![label, b.innerText.trim().split('\\n')[0]].includes(words) && !label.startsWith(words + ',')) return false;
  const r = b.getBoundingClientRect();
  if (!r.width || !r.height) return false;
  b.scrollIntoView({ block: 'nearest' });
  const q = b.getBoundingClientRect();
  const top = document.elementFromPoint(q.x + q.width / 2, q.y + q.height / 2);
  return top && (b.contains(top) || top.contains(b));
}).pop()`;

export class Phone extends Page {
  static async open(url, more) {
    const p = await Page.open('about:blank', { width: 390, height: 844, mobile: true, ...more });
    Object.setPrototypeOf(p, Phone.prototype);
    await p.go(url);
    return p;
  }

  where(words, field = false) { return this.eval(`(() => { const b = (${FIND})(${JSON.stringify(words)}, ${field}); if (!b) return null; const r = b.getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2]; })()`); }
  async tap(words, ms = 15000) {
    await until(() => this.where(words), `${words} to press`, ms);
    await sleep(350); // a screen that slides in
    const [x, y] = await until(() => this.where(words), `${words} to press`, ms);
    for (const type of ['mousePressed', 'mouseReleased']) await this.call('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 });
  }

  async fill(field, words) {
    await until(() => this.where(field, true), `the field ${field}`);
    await sleep(350);
    await this.eval(`(() => { const b = (${FIND})(${JSON.stringify(field)}, true); b.focus(); b.select(); })()`);
    await this.call('Input.insertText', { text: words });
    await sleep(100);
  }

  has(words) { return this.where(words).then(Boolean); }

  /** What can be seen now, not what a screen below still holds. */
  text() { return this.eval(`[...document.querySelectorAll('*')].filter((e) => [...e.childNodes].some((n) => n.nodeType === 3 && n.data.trim()) && e.checkVisibility({ visibilityProperty: true })).map((e) => e.textContent).join('\\n')`); }
}
