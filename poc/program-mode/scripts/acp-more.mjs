// The rest of agy's ACP: modes, models, resume in a new process, list, fork, a picture, a message during a turn.
import { spawn } from 'node:child_process';
import readline from 'node:readline';
const cwd = process.env.LAB; const cut = (o, k = 500) => JSON.stringify(o).slice(0, k);
function open(args = []) { const p = spawn(process.env.HOME + '/.local/bin/agy', ['acp', ...args], { cwd, stdio: ['pipe', 'pipe', 'inherit'] }); let n = 0; const wait = new Map(); const seen = [];
  const send = (o) => p.stdin.write(JSON.stringify({ jsonrpc: '2.0', ...o }) + '\n');
  readline.createInterface({ input: p.stdout }).on('line', (l) => { const m = JSON.parse(l); if (m.id && !m.method) { wait.get(m.id)?.(m); wait.delete(m.id); return; } seen.push(m); if (m.id) send({ id: m.id, result: { outcome: { outcome: 'selected', optionId: 'allow' } } }); });
  return { p, seen, send, call: (method, params) => new Promise((r) => { const id = ++n; wait.set(id, r); send({ id, method, params }); setTimeout(() => { if (wait.delete(id)) r({ timeout: method }); }, 9000); }) }; }
const text = (s) => s.map((m) => m.params?.update).filter((u) => /message_chunk/.test(u?.sessionUpdate)).map((u) => `${u.sessionUpdate[0]}:${u.content.text}`).join('');
const say = (a, sessionId, t, more = []) => a.call('session/prompt', { sessionId, prompt: [{ type: 'text', text: t }, ...more] });
const a = open(); const cap = { protocolVersion: 1, clientCapabilities: { elicitation: { form: {} } } };
await a.call('initialize', cap); const s = await a.call('session/new', { cwd, mcpServers: [] }); const id = s.result.sessionId;
console.log('NEW keys', Object.keys(s.result), cut({ modes: s.result.modes, current: s.result.models?.currentModelId, config: s.result.configOptions }, 1800));
for (const modeId of (s.result.modes?.availableModes || []).map((m) => m.id)) console.log('MODE', modeId, cut(await a.call('session/set_mode', { sessionId: id, modeId })));
console.log('MODEL', cut(await a.call('session/set_model', { sessionId: id, modelId: 'gemini-4-hydrogen-low' })));
a.seen.length = 0; const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
console.log('PICTURE', cut((await say(a, id, 'look', [{ type: 'image', mimeType: 'image/png', data: png }]))), text(a.seen)); a.seen.length = 0;
const first = say(a, id, 'story one'); await new Promise((r) => setTimeout(r, 700)); const second = say(a, id, 'hello during'); console.log('DURING second', cut(await second), '| first', cut(await first), text(a.seen).slice(-160)); a.seen.length = 0;
console.log('LIST', cut(await a.call('session/list', { cwd }), 700)); const f = await a.call('session/fork', { sessionId: id, cwd, mcpServers: [] }); console.log('FORK', cut(f, 200));
const t0 = Date.now(); a.p.kill(); const b = open(['--dangerously-skip-permissions']); await b.call('initialize', cap); console.log('LOAD', cut(await b.call('session/load', { sessionId: id, cwd, mcpServers: [] }), 200), `${Date.now() - t0} ms`); console.log('REPLAY', b.seen.map((m) => m.params.update.sessionUpdate).join(' ').slice(0, 500)); console.log(cut(b.seen[1], 400)); b.seen.length = 0;
await say(b, id, 'recall'); console.log('AFTER', text(b.seen)); b.seen.length = 0; await say(b, id, 'run echo yolo'); console.log('YOLO asks', b.seen.filter((m) => m.id).length, 'modes'); console.log('ID', id); b.p.kill(); process.exit(0);
