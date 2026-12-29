/** The key of this telephone and what it signs (contracts/gateway-v1, "The signature"). */
import { p256 } from '@noble/curves/nist.js';
import { sha256 } from '@noble/hashes/sha2.js';

const B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
const CROCKFORD = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const HEX = '0123456789abcdef';
// what stands before the 65 bytes of a P-256 point in SPKI DER
const SPKI = [0x30, 0x59, 0x30, 0x13, 0x06, 0x07, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01, 0x06, 0x08, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07, 0x03, 0x42, 0x00];

export type Random = (n: number) => Uint8Array;

export function base64url(bytes: Uint8Array): string {
  let out = '';
  for (let i = 0; i < bytes.length; i += 3) {
    const n = ((bytes[i] ?? 0) << 16) | ((bytes[i + 1] ?? 0) << 8) | (bytes[i + 2] ?? 0);
    out += B64[(n >> 18) & 63]! + B64[(n >> 12) & 63]!;
    if (i + 1 < bytes.length) out += B64[(n >> 6) & 63]!;
    if (i + 2 < bytes.length) out += B64[n & 63]!;
  }
  return out;
}
export const hex = (bytes: Uint8Array): string => Array.from(bytes, (b) => HEX[b >> 4]! + HEX[b & 15]!).join('');
export const unhex = (text: string): Uint8Array => Uint8Array.from(text.match(/../g) ?? [], (b) => Number.parseInt(b, 16));
export const utf8 = (text: string): Uint8Array => new TextEncoder().encode(text);

export function newKey(random: Random): { secret: string; publicKey: string } {
  const secret = p256.utils.randomSecretKey(random(48));
  return { secret: hex(secret), publicKey: publicKeyOf(hex(secret)) };
}
export const publicKeyOf = (secret: string): string => base64url(Uint8Array.from([...SPKI, ...p256.getPublicKey(unhex(secret), false)]));

/** The name of a request, never used again: the same one again is the same request, done once. */
export function newRequestId(random: Random, now = Date.now()): string {
  let time = '';
  for (let i = 0, t = now; i < 10; i += 1, t = Math.floor(t / 32)) time = CROCKFORD[t % 32]! + time;
  return `req_${time}${Array.from(random(16), (b) => CROCKFORD[b % 32]!).join('')}`;
}

export interface Me { device: string; box: string; secret: string }

/** `url`: the path and the question as they are sent, from /device on. */
export function sign({ device, box, secret }: Me, { method, url, body = '', ts, confirmed = false }: { method: string; url: string; body?: string | Uint8Array; ts: number; confirmed?: boolean }): string {
  const bytes = typeof body === 'string' ? utf8(body) : body;
  const text = ['swarmbox-v1', method, url, hex(sha256(bytes)), ts, device, box, confirmed ? 1 : 0].join('\n');
  return `v1 device=${device} ts=${ts}${confirmed ? ' confirmed=1' : ''} sig=${base64url(p256.sign(utf8(text), unhex(secret)))}`;
}
