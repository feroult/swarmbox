// The QR codes of the Studio (web/app/qr.js). What is expected was made by another encoder (npm qrcode 1.5, the same text as bytes, correction M), and a decoder
// (jsQR) read every length from 1 to 411 back when this was written.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { test } from 'node:test';
import { qrModules } from '../../app/qr.js';

const seen = (text) => { const m = qrModules(text); return [m.length, createHash('sha256').update(m.flat().map(Number).join('')).digest('hex').slice(0, 16)]; };

test('a short address and a long link are the codes another encoder gives; one too long has none', () => {
  assert.deepEqual(seen('https://t3.example.com/'), [25, '9772b599409f2115']);
  assert.deepEqual(seen(`https://t3.example.com/pair#token=${'Ab3-'.repeat(50)}`), [61, 'f88552f523b5aa60']);
  assert.equal(qrModules('a'.repeat(413)), null);
});
