#!/usr/bin/env node
// A tiny agent that speaks ACP, for the fast tests of the chat engine: no model, no network. What it is told picks what it does:
//   slow (writes until told to stop), ask (a permission), form (a question), odd (a request no client knows), die, bye; anything else is said back
// FAKE_AGENT_DIR: it keeps its conversations there, and appends each prompt it hears to heard.txt.
import fs from 'node:fs';
import path from 'node:path';
import readline from 'node:readline';

const dir = process.env.FAKE_AGENT_DIR;
if (fs.existsSync(path.join(dir, 'broken'))) { console.error('it is broken today'); process.exit(3); }
const say = (o) => process.stdout.write(`${JSON.stringify({ jsonrpc: '2.0', ...o })}\n`);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let sid = '';
let heard = [];
let stop = false;
let n = 0;
const waits = new Map();
const file = (id) => path.join(dir, `${id}.json`);
const update = (u) => say({ method: 'session/update', params: { sessionId: sid, update: u } });
const text = (t, messageId) => update({ sessionUpdate: 'agent_message_chunk', messageId, content: { type: 'text', text: t } });
const ask = (method, params) => new Promise((r) => { n += 1; waits.set(n, r); say({ id: n, method, params: { sessionId: sid, ...params } }); });
const settings = () => ({
  modes: { currentModeId: 'default', availableModes: [{ id: 'default', name: 'Default' }, { id: 'edits', name: 'Edits' }] },
  models: { currentModelId: 'm1', availableModels: [{ modelId: 'm1', name: 'One' }, { modelId: 'm2', name: 'Two' }] },
});

async function prompt(id, p) {
  const said = p.filter((b) => b.type === 'text').map((b) => b.text).join('');
  fs.appendFileSync(path.join(dir, 'heard.txt'), `${said}\n`);
  heard.push(said);
  fs.writeFileSync(file(sid), JSON.stringify(heard));
  const m = `${process.pid}-${heard.length}`;
  let stopReason = 'end_turn';
  stop = false;
  if (/^slow/.test(said)) {
    for (let i = 1; i <= 40 && !stop; i++) { text(`${i} `, m); await sleep(25); }
    if (stop) stopReason = 'cancelled'; else text('the end', m);
  } else if (/^ask/.test(said)) {
    const toolCall = { toolCallId: `t${m}`, name: 'run', kind: 'execute', title: 'make it', status: 'pending' };
    update({ sessionUpdate: 'tool_call', ...toolCall });
    const r = await ask('session/request_permission', { toolCall, options: [{ optionId: 'y', name: 'Allow', kind: 'allow_once' }, { optionId: 'n', name: 'Deny', kind: 'reject_once' }] });
    const ok = r.result.outcome.optionId === 'y';
    update({ sessionUpdate: 'tool_call_update', toolCallId: toolCall.toolCallId, status: ok ? 'completed' : 'failed', content: [{ type: 'content', content: { type: 'text', text: ok ? 'made' : 'no' } }] });
    if (r.result.outcome.outcome === 'cancelled') stopReason = 'cancelled'; else text(ok ? 'It is made.' : 'As you wish.', m);
  } else if (/^form/.test(said)) {
    const r = await ask('elicitation/create', { message: 'Choose', requestedSchema: { properties: { color: { title: 'Which color?', enum: ['blue', 'green'], type: 'string' }, color_other: { type: 'string' } } } });
    text(JSON.stringify(r.result), m);
  } else if (/^odd/.test(said)) {
    const r = await ask('fs/read_text_file', { path: '/x' });
    text(`refused: ${r.error.code}`, m);
  } else if (/^die/.test(said)) process.kill(process.pid, 'SIGKILL');
  else if (/^bye/.test(said)) process.exit(0);
  else if (/^recall/.test(said)) text(`before: ${heard.slice(0, -1).join(' | ')}`, m);
  else for (const w of `You said: ${said}`.match(/\S+\s*/g)) text(w, m);
  say({ id, result: { stopReason } });
}

readline.createInterface({ input: process.stdin }).on('line', (line) => {
  const m = JSON.parse(line);
  const p = m.params || {};
  if (!m.method) { waits.get(m.id)(m); waits.delete(m.id); return; }
  switch (m.method) {
    case 'initialize': say({ id: m.id, result: { protocolVersion: 1, authMethods: [] } }); break;
    case 'session/new': sid = `s-${process.pid}`; say({ id: m.id, result: { sessionId: sid, ...settings() } }); break;
    case 'session/resume': case 'session/load':
      sid = p.sessionId;
      heard = JSON.parse(fs.readFileSync(file(sid), 'utf8'));
      if (m.method === 'session/load') for (const h of heard) { update({ sessionUpdate: 'user_message_chunk', content: { type: 'text', text: h } }); text(`old answer to ${h}`, `old-${h}`); }
      say({ id: m.id, result: settings() });
      break;
    case 'session/set_mode': if (p.modeId === 'no') say({ id: m.id, error: { code: 1, message: 'no such mode' } }); else say({ id: m.id, result: {} }); break;
    case 'session/set_model': say({ id: m.id, result: {} }); break;
    case 'session/prompt': prompt(m.id, p.prompt); break;
    case 'session/cancel': stop = true; break;
    default: say({ id: m.id, error: { code: -32601, message: 'no' } });
  }
}).on('close', () => process.exit(0));
