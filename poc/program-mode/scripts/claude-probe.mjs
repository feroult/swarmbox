// Drives the unmodified claude binary in program mode and prints every line. Usage: node claude-probe.mjs [step ...]
import { spawn } from 'node:child_process';
import readline from 'node:readline';
const cwd = process.env.DEMO; const cut = (o) => JSON.stringify(o).slice(0, +process.env.CUT || 700);
const p = spawn(process.env.HOME + '/.local/bin/claude', ['-p', '--input-format', 'stream-json', '--output-format', 'stream-json', '--verbose', '--include-partial-messages', '--replay-user-messages', '--permission-prompt-tool', 'stdio', '--permission-mode', process.env.MODE || 'default', ...(process.env.ARGS || '').split(' ').filter(Boolean)], { cwd, stdio: ['pipe', 'pipe', 'inherit'] });
let n = 0; const wait = new Map(); let done = () => {};
const w = (o) => p.stdin.write(JSON.stringify(o) + '\n');
const ctl = (request) => new Promise((r) => { const id = `c${++n}`; wait.set(id, r); console.log('>>', cut(request)); w({ type: 'control_request', request_id: id, request }); setTimeout(() => { if (wait.delete(id)) { console.log('!! no answer', request.subtype); r({}); } }, 6000); });
readline.createInterface({ input: p.stdout }).on('line', (l) => { const m = JSON.parse(l); if (m.type === 'stream_event' && m.event.type === 'content_block_delta') return; console.log(m.type === 'control_response' ? '<<' : '  ', cut(m));
  if (m.type === 'control_response') { wait.get(m.response.request_id)?.(m.response); wait.delete(m.response.request_id); }
  if (m.type === 'control_request') { const q = m.request.input; const updatedInput = q.questions ? { ...q, answers: { [q.questions[0].question]: 'Green' } } : q; w({ type: 'control_response', response: { subtype: 'success', request_id: m.request_id, response: { behavior: 'allow', updatedInput } } }); }
  if (m.type === 'result') done(); });
await ctl({ subtype: 'initialize' });
for (const s of ['get_context_usage', 'mcp_status', 'list_models', 'get_settings', 'get_usage', 'get_binary_version', 'get_session_cost']) await ctl({ subtype: s });
for (const step of process.argv.slice(2)) { console.log('#####', step); if (step.startsWith('mode:')) { await ctl({ subtype: 'set_permission_mode', mode: step.slice(5) }); continue; } if (step.startsWith('model:')) { await ctl({ subtype: 'set_model', model: step.slice(6) }); continue; } const f = new Promise((r) => { done = r; setTimeout(r, 12000); }); w({ type: 'user', message: { role: 'user', content: step }, parent_tool_use_id: null, uuid: crypto.randomUUID() }); if (step.startsWith('story')) setTimeout(() => ctl({ subtype: 'interrupt' }), 1200); await f; }
p.stdin.end(); setTimeout(() => process.exit(0), 800);
