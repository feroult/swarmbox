/**
 * The login that stands before the box when it is reached through a tunnel (box/docs/cloudflare.md, "The phone app"): Cloudflare Access with Managed OAuth.
 * It answers 401 and says where to sign in; the person does that in the system's browser, and what comes back is renewed here with nobody asked again.
 */
import { BoxError } from './errors.ts';
import { base64url, type Random, utf8 } from './sign.ts';
import { sha256 } from '@noble/hashes/sha2.js';

export const REDIRECT = 'dev.swarmbox.app:/oauth/callback';
const EARLY_MS = 60000;

export interface Grant { authorize: string; token: string; revoke: string | null; client: string; resource: string; refresh: string | null }
export interface AccessOptions {
  random: Random;
  /** Opens an address in the system's browser and gives the one it was sent back to; null when the person closed it. */
  browser: (url: string, back: string) => Promise<string | null>;
  /** Kept with the key of the telephone. */
  keep: (g: Grant) => void | Promise<void>;
  fetch?: typeof fetch;
  now?: () => number;
}

/** Where the login says how to sign in (RFC 9728), or null: this answer is not its. */
export function metadataOf(res: Response): string | null {
  const m = res.status === 401 ? /^bearer\b.*\bresource_metadata="([^"]+)"/i.exec(res.headers.get('www-authenticate') || '') : null;
  return m ? m[1]! : null;
}

export class Access {
  grant: Grant | null;
  private token: string | null = null;
  private ends = 0;
  private renewing: Promise<void> | null = null;
  private o: Required<AccessOptions>;

  constructor(grant: Grant | null, o: AccessOptions) {
    this.grant = grant;
    this.o = { fetch: (...a) => fetch(...a), now: Date.now, ...o };
  }

  wants(res: Response): boolean { return metadataOf(res) !== null; }

  async headers(): Promise<Record<string, string>> {
    if (!this.grant) return {};
    if (!this.token || this.o.now() > this.ends - EARLY_MS) await this.renew();
    return { 'cf-access-token': this.token! };
  }

  /** A new token from the one that renews. Many may ask at once: it is done once. */
  renew(): Promise<void> {
    this.renewing ??= (async () => {
      const g = this.grant;
      if (!g?.refresh) throw new BoxError('sign_in', 'not signed in');
      await this.take({ grant_type: 'refresh_token', refresh_token: g.refresh, client_id: g.client, resource: g.resource });
    })().finally(() => { this.renewing = null; });
    return this.renewing;
  }

  /** Signs in with the person: `metadata`, what the 401 named. False: they gave up. */
  async signIn(metadata: string, resource: string): Promise<boolean> {
    const g = this.grant ?? await this.learn(metadata, resource);
    const verifier = base64url(this.o.random(48));
    const state = base64url(this.o.random(16));
    const back = await this.o.browser(`${g.authorize}${g.authorize.includes('?') ? '&' : '?'}${new URLSearchParams({
      response_type: 'code', client_id: g.client, redirect_uri: REDIRECT, state, resource, code_challenge: base64url(sha256(utf8(verifier))), code_challenge_method: 'S256',
    })}`, REDIRECT);
    if (!back) return false;
    const said = new URLSearchParams(back.split('?')[1]?.split('#')[0] ?? '');
    if (said.get('state') !== state) throw new BoxError('sign_in', 'the answer of the browser is of another sign-in');
    const code = said.get('code');
    if (!code) throw new BoxError('sign_in', said.get('error_description') || said.get('error') || 'the login gave no code');
    this.grant = g;
    await this.take({ grant_type: 'authorization_code', code, redirect_uri: REDIRECT, client_id: g.client, code_verifier: verifier, resource });
    return true;
  }

  /** The login server, and this app as one of its clients (RFC 8414, RFC 7591). */
  private async learn(metadata: string, resource: string): Promise<Grant> {
    const issuer = (await this.json(metadata)).authorization_servers?.[0];
    if (typeof issuer !== 'string') throw new BoxError('unreadable', 'the login names no server');
    const u = new URL(issuer);
    const server = await this.json(`${u.origin}${u.pathname.replace(/\/$/, '')}/.well-known/oauth-authorization-server`);
    if (!server.registration_endpoint || !server.code_challenge_methods_supported?.includes('S256')) throw new BoxError('unreadable', 'the login takes no app');
    const client = await this.json(server.registration_endpoint, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({
      client_name: 'SwarmBox', redirect_uris: [REDIRECT], grant_types: ['authorization_code', 'refresh_token'], response_types: ['code'], token_endpoint_auth_method: 'none',
    }) });
    return { authorize: server.authorization_endpoint, token: server.token_endpoint, revoke: server.revocation_endpoint ?? null, client: client.client_id, resource, refresh: null };
  }

  private async json(url: string, how: RequestInit = {}): Promise<any> {
    let res: Response;
    try { res = await this.o.fetch(url, how); } catch (err) { throw new BoxError('offline', String(err), { retryable: true }); }
    const o = await res.json().catch(() => null);
    if (!res.ok || !o) throw new BoxError(res.status >= 500 ? 'away' : 'unreadable', `the login answered ${res.status}`, { status: res.status });
    return o;
  }

  private async take(form: Record<string, string>): Promise<void> {
    const g = this.grant!;
    let res: Response;
    try { res = await this.o.fetch(g.token, { method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body: new URLSearchParams(form).toString() }); } catch (err) { throw new BoxError('offline', String(err), { retryable: true }); }
    const o: any = await res.json().catch(() => null);
    if (res.status >= 500) throw new BoxError('away', `the login answered ${res.status}`, { status: res.status, retryable: true });
    if (!res.ok || typeof o?.access_token !== 'string') {
      this.token = null;
      this.grant = { ...g, refresh: null };
      await this.o.keep(this.grant);
      throw new BoxError('sign_in', o?.error || 'the login refused');
    }
    this.token = o.access_token;
    this.ends = this.o.now() + (Number(o.expires_in) || 900) * 1000;
    if (o.refresh_token && o.refresh_token !== g.refresh) { this.grant = { ...g, refresh: o.refresh_token }; await this.o.keep(this.grant); }
  }

  async signOut(): Promise<void> {
    const g = this.grant;
    this.grant = null;
    this.token = null;
    if (g?.refresh && g.revoke) await this.o.fetch(g.revoke, { method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body: new URLSearchParams({ token: g.refresh, client_id: g.client }).toString() }).catch(() => {});
  }
}
