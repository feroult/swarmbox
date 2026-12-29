// The signature of a paired device (contracts/gateway-v1, "The signature"): how it is written, what it is over, whether it holds.
import { createHash, webcrypto } from 'node:crypto';

const { subtle } = webcrypto;
const EC = { name: 'ECDSA', namedCurve: 'P-256' };
const WRITTEN = /^v1 device=(dev_[0-9A-HJKMNP-TV-Z]{10,26}) ts=(0|[1-9][0-9]{0,15})( confirmed=1)? sig=([A-Za-z0-9_-]{86})$/;
export const PARAMETER = 'signature';

/** { device, ts, confirmed, sig }, or null when it is not written as the contract says. */
export function read(text) {
  const m = WRITTEN.exec(text || '');
  return m && { device: m[1], ts: Number(m[2]), confirmed: Boolean(m[3]), sig: m[4] };
}

/** What a signature is known by once it was taken: the first of its two numbers. The same one can be written in several ways (the spare bits of its last
 *  letter; n - s for s), and all of them hold. */
export const onceOf = (sig) => Buffer.from(sig, 'base64url').subarray(0, 32).toString('base64url');

/** An address without the signature in it: [what is signed, the signature]. What stays is not written again in another way. */
export function parted(url) {
  const at = url.indexOf('?');
  if (at < 0) return [url, null];
  let found = null;
  const rest = url.slice(at + 1).split('&').filter((p) => {
    if (!p.startsWith(`${PARAMETER}=`)) return true;
    try { found = decodeURIComponent(p.slice(PARAMETER.length + 1).replaceAll('+', ' ')); } catch (_) { found = ''; }
    return false;
  });
  return [url.slice(0, at) + (rest.length ? `?${rest.join('&')}` : ''), found];
}

export function signedText({ method, url, body, ts, device, box, confirmed }) {
  const hash = createHash('sha256').update(body || Buffer.alloc(0)).digest('hex');
  return ['swarmbox-v1', method, url, hash, ts, device, box, confirmed ? 1 : 0].join('\n');
}

const keyOf = (text) => subtle.importKey('spki', Buffer.from(text, 'base64url'), EC, false, ['verify']);
export const isKey = (text) => keyOf(text).then(() => true, () => false);

export async function holds(publicKey, text, sig) {
  try { return await subtle.verify({ name: 'ECDSA', hash: 'SHA-256' }, await keyOf(publicKey), Buffer.from(sig, 'base64url'), Buffer.from(text)); } catch (_) { return false; }
}
