/** What the microphone gives, as the recording the box takes: WAV, 16 kHz, one voice, 16 bits (contracts/voice-v1). */
export const RATE = 16000;

/** Down to 16 kHz: each new sample is the mean of those it stands for, which also takes away what 16 kHz cannot hold. */
export function resampled(all: Float32Array, rate: number): Int16Array {
  const step = rate / RATE;
  const out = new Int16Array(Math.floor(all.length / step));
  for (let i = 0; i < out.length; i += 1) {
    const from = Math.floor(i * step);
    const to = Math.max(from + 1, Math.min(all.length, Math.floor((i + 1) * step)));
    let sum = 0;
    for (let k = from; k < to; k += 1) sum += all[k]!;
    out[i] = Math.max(-1, Math.min(1, sum / (to - from))) * 32767;
  }
  return out;
}

export function wav(samples: Int16Array): Uint8Array {
  const out = new Uint8Array(44 + samples.length * 2);
  const v = new DataView(out.buffer);
  const word = (at: number, s: string) => { for (let i = 0; i < s.length; i += 1) v.setUint8(at + i, s.charCodeAt(i)); };
  word(0, 'RIFF'); v.setUint32(4, 36 + samples.length * 2, true); word(8, 'WAVEfmt '); v.setUint32(16, 16, true); v.setUint16(20, 1, true); v.setUint16(22, 1, true);
  v.setUint32(24, RATE, true); v.setUint32(28, RATE * 2, true); v.setUint16(32, 2, true); v.setUint16(34, 16, true); word(36, 'data'); v.setUint32(40, samples.length * 2, true);
  samples.forEach((s, i) => v.setInt16(44 + i * 2, s, true));
  return out;
}
/** How loud, from 0 to 1, for the person to see that they are heard. */
export function loudness(some: Float32Array): number { let sum = 0; for (const s of some) sum += s * s; return Math.min(1, Math.sqrt(sum / Math.max(1, some.length)) * 6); }
export function joined(parts: Float32Array[]): Float32Array { const out = new Float32Array(parts.reduce((n, p) => n + p.length, 0)); let at = 0; for (const p of parts) { out.set(p, at); at += p.length; } return out; }
