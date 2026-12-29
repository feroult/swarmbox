#!/usr/bin/env node
// `hc connect` without herdr-core, for the core's own link: hello as a line, then frames. HC_FAKE is a JSON file: { terminals: { t1: { cols, rows, screen } },
// mute, refuses }. A terminal writes back what is typed; `!end` ends its stream, `!die` the program, `!big N` writes N bytes. What it was asked goes to HC_FAKE.log.
import fs from 'node:fs';

const o = JSON.parse(fs.readFileSync(process.env.HC_FAKE, 'utf8'));
const note = (x) => fs.appendFileSync(`${process.env.HC_FAKE}.log`, `${JSON.stringify(x)}\n`);
let framed = false;
let rest = Buffer.alloc(0);
let next = 1;
const streams = new Map();
const frame = (ch, kind, data) => { const h = Buffer.alloc(9); h.writeUInt32LE(ch, 0); h[4] = kind; h.writeUInt32LE(data.length, 5); process.stdout.write(Buffer.concat([h, data])); };
const say = (m) => { const s = JSON.stringify({ jsonrpc: '2.0', ...m }); if (framed) frame(0, 0, Buffer.from(s)); else process.stdout.write(`${s}\n`); };
const event = (params) => frame(1, 0, Buffer.from(`${JSON.stringify({ jsonrpc: '2.0', method: 'event', params })}\n`));

function asked({ id, method, params }) {
  note({ method, params });
  if (o.mute) return;
  if (method === 'hello') { say({ id, result: {} }); framed = true; return; }
  if (method === 'events.subscribe') { next = 2; say({ id, result: { channel: 1, terminals: Object.entries(o.terminals).map(([address, t]) => ({ address, cols: t.cols, rows: t.rows })) } }); return; }
  const t = o.terminals[params.terminal];
  if (!t) { say({ id, error: { code: -32000, message: 'not_found', data: { kind: 'not_found' } } }); return; }
  const ch = next++;
  streams.set(ch, params.terminal);
  say({ id, result: { channel: ch, terminal: params.terminal } });
  frame(ch, 0, Buffer.from(t.screen || ''));
  sized(params.terminal, params.cols, params.rows);
}
function sized(tab, cols, rows) { const t = o.terminals[tab]; if (t.cols === cols && t.rows === rows) return; Object.assign(t, { cols, rows }); event({ type: 'size', terminal: tab, data: { cols, rows } }); }
function heard(ch, kind, data) {
  if (ch === 0) { asked(JSON.parse(data)); return; }
  if (kind === 1) { note({ credit: data.readUInt32LE(0) }); return; }
  if (kind === 2) { note({ close: ch }); streams.delete(ch); return; }
  if (kind === 3) { note({ resize: [data.readUInt16LE(0), data.readUInt16LE(2)] }); sized(streams.get(ch), data.readUInt16LE(0), data.readUInt16LE(2)); return; }
  if (kind === 4) { note({ focus: data[0] }); return; }
  const text = data.toString();
  if (text === '!die') process.exit(1);
  if (text === '!end') { frame(ch, 2, Buffer.alloc(0)); streams.delete(ch); return; }
  if (text.startsWith('!big ')) { frame(ch, 0, Buffer.alloc(Number(text.slice(5)), 120)); return; }
  frame(ch, 0, data);
}
process.stdin.on('data', (d) => {
  rest = Buffer.concat([rest, d]);
  while (!framed) { const at = rest.indexOf(10); if (at < 0) return; const line = rest.subarray(0, at); rest = rest.subarray(at + 1); asked(JSON.parse(line)); }
  while (rest.length >= 9) { const n = 9 + rest.readUInt32LE(5); if (rest.length < n) return; const f = rest.subarray(0, n); rest = rest.subarray(n); heard(f.readUInt32LE(0), f[4], f.subarray(9)); }
});
process.stdin.on('end', () => process.exit(0));
