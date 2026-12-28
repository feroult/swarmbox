// Talks to `agy acp` by hand and prints every line, to learn what it really says. Usage: node acp-probe.mjs [step ...]
import { spawn } from 'node:child_process';
import readline from 'node:readline';
const cwd = process.env.LAB; const p = spawn(process.env.HOME + '/.local/bin/agy', ['acp', ...(process.env.ARGS || '').split(' ').filter(Boolean)], { cwd, stdio: ['pipe', 'pipe', 'inherit'] });
let n = 0; const wait = new Map(); const cut = (o) => JSON.stringify(o).slice(0, +process.env.CUT || 900);
const send = (o) => p.stdin.write(JSON.stringify({ jsonrpc: '2.0', ...o }) + '\n');
const call = (method, params) => new Promise((r) => { const id = ++n; wait.set(id, r); console.log('>>', method, cut(params)); send({ id, method, params }); setTimeout(() => { if (wait.delete(id)) { console.log('!! no answer', method); r({}); } }, 12000); });
let onPerm = (m) => m.params.options?.[0]?.optionId;
readline.createInterface({ input: p.stdout }).on('line', (l) => { const m = JSON.parse(l); if (m.id && !m.method) { console.log('<<', cut(m)); wait.get(m.id)?.(m); wait.delete(m.id); return; } console.log('  ', cut(m)); if (m.method === 'session/request_permission') { const o = onPerm(m); send({ id: m.id, result: { outcome: o ? { outcome: 'selected', optionId: o } : { outcome: 'cancelled' } } }); } else if (m.id) send({ id: m.id, error: { code: -32601, message: 'no' } }); });
await call('initialize', { protocolVersion: 1, clientCapabilities: { fs: { readTextFile: false, writeTextFile: false }, terminal: false, elicitation: { form: {} } } });
await call('authenticate', { methodId: 'gemini-api-key' });
const s = await call('session/new', { cwd, mcpServers: [] }); const sessionId = s.result?.sessionId; console.log('SESSION', sessionId);
for (const step of process.argv.slice(2)) { console.log('#####', step); const pr = call('session/prompt', { sessionId, prompt: [{ type: 'text', text: step }] }); if (step.startsWith('story')) { setTimeout(() => { console.log('-- cancel'); send({ method: 'session/cancel', params: { sessionId } }); }, 900); } await pr; }
p.kill(); process.exit(0);
