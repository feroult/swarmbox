/** Asking the box from outside: every call is signed, passes the login that stands before it, and is asked again when it is only the way that failed. */
import type { Access } from './access.ts';
import { BoxError } from './errors.ts';
import { type Me, newRequestId, type Random, sign } from './sign.ts';

const AGAIN_MS = [400, 1500];
const TIMEOUT_MS = 20000;
const BACKGROUND = 'X-SwarmBox-Background';

export interface Asked { confirmed?: boolean; background?: boolean; timeoutMs?: number; type?: string; signal?: AbortSignal }
export interface DoorOptions { base: string; me: Me | null; access?: Access | null; random: Random; fetch?: typeof fetch; now?: () => number; sleep?: (ms: number) => Promise<void> }

export class Door {
  base: string;
  me: Me | null;
  access: Access | null;
  /** How far the clock of the box is from ours. */
  skew = 0;
  private random: Random;
  private fetch: typeof fetch;
  private now: () => number;
  private sleep: (ms: number) => Promise<void>;

  constructor({ base, me, access = null, random, fetch: ask = (...a) => fetch(...a), now = Date.now, sleep = (ms) => new Promise((r) => { setTimeout(r, ms); }) }: DoorOptions) {
    this.base = base;
    this.me = me;
    this.access = access;
    this.random = random;
    this.fetch = ask;
    this.now = now;
    this.sleep = sleep;
  }

  get<T>(path: string, how?: Asked): Promise<T> { return this.call<T>('GET', path, undefined, how); }

  /** Something that changes the box. It has one name however often it is asked, so it is done once. */
  post<T>(path: string, body: object, how?: Asked): Promise<T> { return this.call<T>('POST', path, this.named(body), how); }
  patch<T>(path: string, body: object, how?: Asked): Promise<T> { return this.call<T>('PATCH', path, this.named(body), how); }
  named(body: object): object { return { request: { id: newRequestId(this.random, this.now()), author: { client: 'app', device: null, actor: null } }, ...body }; }

  async call<T>(method: string, path: string, body?: object | Uint8Array, how: Asked = {}): Promise<T> {
    const sent = body === undefined ? undefined : body instanceof Uint8Array ? body : JSON.stringify(body);
    let signed = false; // each of these is put right once
    let clock = false;
    for (let n = 0; ; ) {
      try {
        return await this.once<T>(method, `/device${path}`, sent, how);
      } catch (err) {
        if (!(err instanceof BoxError) || how.signal?.aborted) throw err;
        if (err.code === 'stale' && !clock) { clock = true; continue; }
        if (err.code === 'sign_in' && this.access && !signed) { signed = true; await this.access.renew(); continue; }
        if (!['offline', 'away'].includes(err.code) || n >= AGAIN_MS.length) throw err;
        await this.sleep(AGAIN_MS[n]!);
        n += 1;
      }
    }
  }

  private async once<T>(method: string, url: string, body: string | Uint8Array | undefined, { confirmed, background, timeoutMs = TIMEOUT_MS, type = 'application/json', signal }: Asked): Promise<T> {
    const headers: Record<string, string> = { ...(await this.access?.headers()), ...(body === undefined ? {} : { 'Content-Type': type }), ...(background ? { [BACKGROUND]: '1' } : {}) };
    if (this.me) headers['SwarmBox-Signature'] = sign(this.me, { method, url, body, ts: this.now() + this.skew, confirmed });
    const cut = new AbortController();
    const timer = setTimeout(() => cut.abort(), timeoutMs);
    const stop = () => cut.abort();
    signal?.addEventListener('abort', stop);
    let res: Response;
    let text: string;
    try {
      res = await this.fetch(this.base + url, { method, headers, body: body as BodyInit | undefined, signal: cut.signal, redirect: 'manual', credentials: 'omit' });
      text = await res.text();
    } catch (err) {
      if (signal?.aborted) throw new BoxError('stopped', 'nobody waits for it any more');
      throw new BoxError('offline', String((err as Error).message || err), { retryable: true });
    } finally {
      clearTimeout(timer);
      signal?.removeEventListener('abort', stop);
    }
    return this.read<T>(res, text);
  }

  private read<T>(res: Response, text: string): T {
    let o: any = null;
    try { o = JSON.parse(text); } catch { /* not the box's words */ }
    if (res.ok && o) return o as T;
    const at = Date.parse(res.headers.get('date') || '');
    if (o?.error?.code) {
      if (o.error.code === 'stale' && at) this.skew = at - this.now();
      throw new BoxError(o.error.code, o.error.message, { status: res.status, retryable: Boolean(o.error.retryable) });
    }
    // the login before the box answers for it: with where to sign in, or by sending a browser there
    if (this.access?.wants(res) || [301, 302, 303, 307, 401, 403].includes(res.status) || res.type === 'opaqueredirect') throw new BoxError('sign_in', 'the login before the box wants the person', { status: res.status });
    if (res.status >= 500 || res.status === 404) throw new BoxError('away', `the way to the box answered ${res.status}`, { status: res.status, retryable: true });
    throw new BoxError('unreadable', `not the words of a box (${res.status})`, { status: res.status });
  }

  /** The address of a WebSocket or of a picture, which cannot carry a header everywhere: signed in the address, for a minute. */
  signedUrl(path: string, { socket = false } = {}): string {
    const url = `/device${path}`;
    const signature = this.me ? `${url.includes('?') ? '&' : '?'}signature=${encodeURIComponent(sign(this.me, { method: 'GET', url, ts: this.now() + this.skew }))}` : '';
    return (socket ? this.base.replace(/^http/, 'ws') : this.base) + url + signature;
  }
}
