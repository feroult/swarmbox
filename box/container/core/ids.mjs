// The names of box-v1. A message has one name in two spellings: the engine of the Chat knows it by a uuid, the world by msg_ and the same
// 128 bits, so neither has to be kept beside the other.
import { createHash, randomBytes } from 'node:crypto';

const ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/** 16 bytes as 26 characters. */
export function encode(bytes) {
  let n = BigInt(`0x${Buffer.from(bytes).toString('hex')}`);
  let out = '';
  for (let i = 0; i < 26; i++) { out = ALPHABET[Number(n & 31n)] + out; n >>= 5n; }
  return out;
}

function decode(text) {
  let n = 0n;
  for (const c of text) n = (n << 5n) | BigInt(ALPHABET.indexOf(c));
  return n >> 128n ? null : n.toString(16).padStart(32, '0');
}

export const newId = (prefix) => `${prefix}_${encode(randomBytes(16))}`;
const digest = (text) => createHash('sha256').update(text).digest();
/** Always the same name for the same words. */
export const idOf = (prefix, text) => `${prefix}_${encode(digest(text).subarray(0, 16))}`;
export const hashOf = (value) => digest(canonical(value)).toString('hex').slice(0, 32);

function canonical(v) {
  if (Array.isArray(v)) return `[${v.map(canonical).join(',')}]`;
  if (v && typeof v === 'object') return `{${Object.keys(v).sort().map((k) => `${JSON.stringify(k)}:${canonical(v[k])}`).join(',')}}`;
  return JSON.stringify(v) ?? 'null';
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
export const messageOf = (uuid) => (UUID.test(uuid || '') ? `msg_${encode(Buffer.from(uuid.replaceAll('-', ''), 'hex'))}` : null);
export function uuidOf(message) {
  const text = String(message).slice(4);
  const hex = text.length === 26 ? decode(text) : null;
  return hex && hex.replace(/^(.{8})(.{4})(.{4})(.{4})(.{12})$/, '$1-$2-$3-$4-$5');
}
export const SESSION = /^ses_[0-9A-HJKMNP-TV-Z]{10,26}$/;
