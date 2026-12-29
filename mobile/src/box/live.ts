/**
 * What the box tells, as it happens: one WebSocket for each block, opened while the app is before the person. Who listens gives its place, and after a cut
 * hears what it missed; when the box cannot say it any more (`reset`), it is told to begin again.
 */
import type { Door } from './door.ts';

const BACK_MS = [500, 1000, 2000, 5000, 10000, 20000];
const PROBE_MS = 20000;
const LOST_MS = 8000;

export type Told = { op: string; id: string } & Record<string, any>;
export interface Listener { /** The message that asks for it, from where it stands now. */ ask: () => Record<string, unknown>; told: (m: Told) => void }
export type Line = 'closed' | 'joining' | 'open' | 'lost';
interface Socket { send(text: string): void; close(): void; onopen: any; onmessage: any; onclose: any; onerror: any }

export class Live {
  line: Line = 'closed';
  /** It was refused as a whole (this telephone was put out, the login ended): it is not asked again by itself. */
  stopped = false;
  private on = new Map<string, Listener>();
  private ws: Socket | null = null;
  private wanted = false;
  private tries = 0;
  private n = 0;
  private timer: ReturnType<typeof setTimeout> | null = null;
  private probe: ReturnType<typeof setInterval> | null = null;
  private lost: ReturnType<typeof setTimeout> | null = null;
  private door: Door;
  private path: string;
  private changed: (line: Line) => void;
  private why: () => Promise<boolean>;
  private open: (url: string, headers: Record<string, string>) => Socket;

  /** `why()`: a line that could not be opened: asks the box; false when there is no use in trying again. */
  constructor({ door, block, changed = () => {}, why = async () => true, open }: { door: Door; block: 'box' | 'bots'; changed?: (line: Line) => void; why?: () => Promise<boolean>; open?: (url: string, headers: Record<string, string>) => Socket }) {
    this.door = door;
    this.path = `/${block}/v1/listen`;
    this.changed = changed;
    this.why = why;
    // React Native's WebSocket takes headers; a browser's does not, and needs none: there is no login before a page of the box itself
    this.open = open ?? ((url, headers) => (Object.keys(headers).length ? new (WebSocket as any)(url, undefined, { headers }) : new WebSocket(url)));
  }

  /** Listens until what it gives is called. */
  listen(l: Listener): () => void {
    this.n += 1;
    const id = `l${this.n}`;
    this.on.set(id, l);
    if (this.line === 'open') this.say({ op: 'listen', id, ...l.ask() });
    return () => { this.on.delete(id); if (this.line === 'open') this.say({ op: 'unlisten', id }); };
  }

  /** `person`: somebody did something, so it is tried now, and the box may be woken for it. */
  start({ person = true } = {}): void {
    this.wanted = true;
    if (person) { this.stopped = false; this.tries = 0; }
    if (this.ws && this.line === 'open') { this.check(); return; }
    if (this.ws && !person) return;
    this.join(!person);
  }

  stop(): void {
    this.wanted = false;
    this.drop();
    this.is('closed');
  }

  say(o: object): void { try { this.ws?.send(JSON.stringify(o)); } catch { /* it closes: onclose follows */ } }

  private is(line: Line): void { if (this.line !== line) { this.line = line; this.changed(line); } }

  private drop(): void {
    for (const t of [this.timer, this.lost]) if (t) clearTimeout(t);
    if (this.probe) clearInterval(this.probe);
    this.timer = null; this.lost = null; this.probe = null;
    const { ws } = this;
    this.ws = null;
    if (ws) { ws.onopen = null; ws.onmessage = null; ws.onclose = null; ws.onerror = () => {}; ws.close(); }
  }

  private async join(background: boolean): Promise<void> {
    this.drop();
    this.is(this.line === 'closed' ? 'joining' : 'lost');
    let headers: Record<string, string>;
    const mine = {} as Socket; // holds the place while the login answers
    this.ws = Object.assign(mine, { close() {}, send() {} });
    try { headers = (await this.door.access?.headers()) ?? {}; } catch { if (this.ws === mine) { this.ws = null; await this.failed(); } return; }
    if (this.ws !== mine) return;
    if (background && Object.keys(headers).length) headers['X-SwarmBox-Background'] = '1';
    const ws = this.open(this.door.signedUrl(this.path, { socket: true }), headers);
    this.ws = ws;
    let was = false;
    this.lost = setTimeout(() => { if (!was) this.ended(ws, false); }, LOST_MS * 2);
    ws.onopen = () => {
      was = true;
      if (this.lost) clearTimeout(this.lost);
      this.tries = 0;
      this.is('open');
      for (const [id, l] of this.on) this.say({ op: 'listen', id, ...l.ask() });
      this.probe = setInterval(() => this.check(), PROBE_MS);
    };
    ws.onmessage = ({ data }: { data: string }) => {
      if (this.lost) { clearTimeout(this.lost); this.lost = null; }
      let m: Told;
      try { m = JSON.parse(data); } catch { return; }
      const l = this.on.get(m.id);
      l?.told(m);
      // it cannot be said from where it stood: `told` has moved the place, so it is asked again
      if (l && m.op === 'reset' && this.on.get(m.id) === l) this.say({ op: 'listen', id: m.id, ...l.ask() });
    };
    ws.onerror = () => {};
    ws.onclose = () => this.ended(ws, was);
  }

  /** Whether it is still there: a socket on a telephone can be dead for minutes with nobody told. */
  private check(): void {
    const { ws } = this;
    if (this.lost) return;
    this.say({ op: 'unlisten', id: 'there' });
    this.lost = setTimeout(() => { this.lost = null; if (ws) this.ended(ws, true); }, LOST_MS);
  }

  private ended(ws: Socket, was: boolean): void {
    if (this.ws !== ws) return;
    this.drop();
    if (this.wanted) { this.is('lost'); if (was) this.again(); else this.failed(); }
  }

  private async failed(): Promise<void> {
    this.is('lost');
    const use = await this.why().catch(() => true);
    if (!this.wanted || this.ws) return;
    if (!use) { this.stopped = true; return; }
    this.again();
  }

  private again(): void {
    const ms = BACK_MS[Math.min(this.tries, BACK_MS.length - 1)]!;
    this.tries += 1;
    if (this.timer) clearTimeout(this.timer);
    this.timer = setTimeout(() => { if (this.wanted && !this.stopped) this.join(true); }, ms);
  }
}
