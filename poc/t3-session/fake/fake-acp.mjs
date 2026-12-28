#!/usr/bin/env node
// A fake ACP agent for one question: what does T3 Code show of work the agent starts by itself, outside any prompt?
//   fake-acp.mjs --v1 | --v2      speaks that protocol version only (T3 offers v2 and accepts v1)
// It lists one session with a small history. FAKE_LOG is the wire log. Writing a line to FAKE_CTL (a file) acts on the live session:
//   studio TEXT    a user message and its answer, unprompted (what a message typed in the Web Studio would be)
//   answer TEXT    only the answer        ask TEXT   a permission request, unprompted        pin | unpin   background work on or off
import fs from 'node:fs';
import readline from 'node:readline';

const v2 = process.argv.includes('--v2');
const LOG = process.env.FAKE_LOG || '/tmp/fake-acp.log';
const CTL = process.env.FAKE_CTL || '/tmp/fake-acp.ctl';
const log = (d, m) => fs.appendFileSync(LOG, `${new Date().toISOString()} ${process.pid} ${d} ${JSON.stringify(m)}\n`);
const write = (m) => { log('>', m); process.stdout.write(`${JSON.stringify({ jsonrpc: '2.0', ...m })}\n`); };
const text = (t) => ({ type: 'text', text: t });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let sid = '';
let n = 0;
let pinned = false;
const waiting = new Map();

const update = (u, s = sid) => write({ method: 'session/update', params: { sessionId: s, update: u } });
const ask = (method, params) => new Promise((r) => { const id = `f${(n += 1)}`; waiting.set(id, r); write({ id, method, params }); });
const state = (s, extra = {}) => { if (v2) update({ sessionUpdate: 'state_update', state: s, ...extra, ...(pinned ? { background: [{ type: 'swarmbox_tab', id: 't1' }] } : {}) }); };

async function answer(t) {
  const messageId = `a${(n += 1)}-${Date.now()}`;
  for (const w of t.match(/\S+\s*/g) || []) {
    update({ sessionUpdate: 'agent_message_chunk', ...(v2 ? { messageId } : {}), content: text(w) });
    await sleep(120);
  }
}
const user = (t) => (v2
  ? update({ sessionUpdate: 'user_message', messageId: `u${(n += 1)}-${Date.now()}`, content: [text(t)] })
  : update({ sessionUpdate: 'user_message_chunk', content: text(t) }));

async function history(s) {
  for (const [q, a] of [['First question, from the terminal', 'First answer, **with markdown**.'], ['Second question', 'Second answer.']]) {
    if (v2) {
      update({ sessionUpdate: 'user_message', messageId: `h${(n += 1)}`, content: [text(q)] }, s);
      update({ sessionUpdate: 'tool_call_update', toolCallId: `ht${n}`, title: 'Read calc.py', kind: 'read', status: 'completed' }, s);
      update({ sessionUpdate: 'agent_message', messageId: `h${(n += 1)}`, content: [text(a)] }, s);
    } else {
      update({ sessionUpdate: 'user_message_chunk', content: text(q) }, s);
      update({ sessionUpdate: 'tool_call', toolCallId: `ht${(n += 1)}`, title: 'Read calc.py', kind: 'read', status: 'completed' }, s);
      update({ sessionUpdate: 'agent_message_chunk', content: text(a) }, s);
    }
  }
}

const handlers = {
  initialize: () => (v2
    ? { protocolVersion: 2, info: { name: 'fake', version: '0' }, capabilities: { session: { prompt: {} } } }
    : { protocolVersion: 1, agentInfo: { name: 'fake', version: '0' }, agentCapabilities: { loadSession: true, sessionCapabilities: { list: {}, resume: {} } } }),
  'session/new': () => { sid = `fake-new-${Date.now()}`; return { sessionId: sid }; },
  'session/list': (p) => ({ sessions: [{ sessionId: 'fake-tab-1', cwd: p.cwd || '/home/agent/projects/demo', title: 'Fake tab', updatedAt: new Date().toISOString() }] }),
  'session/load': async (p) => { sid = p.sessionId; await history(sid); return {}; },
  'session/resume': async (p) => { sid = p.sessionId; if (p.replayFrom) await history(sid); return {}; },
  'session/prompt': async (p) => {
    const t = p.prompt.map((b) => b.text || `[${b.type}]`).join('\n');
    if (!v2) { await answer(`Echo of ${t.length} characters.`); return { stopReason: 'end_turn' }; }
    setTimeout(async () => {
      user(t); state('running');
      await answer(`Echo of ${t.length} characters.`);
      state('idle', { stopReason: 'end_turn' });
    }, 10);
    return {};
  },
  'session/close': () => ({}),
};

readline.createInterface({ input: process.stdin }).on('line', async (ln) => {
  let m; try { m = JSON.parse(ln); } catch { return; }
  log('<', m);
  if (m.method && m.id !== undefined) {
    const h = handlers[m.method];
    if (!h) return write({ id: m.id, error: { code: -32601, message: `no ${m.method}` } });
    write({ id: m.id, result: await h(m.params || {}) });
  } else if (m.id !== undefined && waiting.has(m.id)) { waiting.get(m.id)(m); waiting.delete(m.id); }
}).on('close', () => { log('!', 'stdin closed'); process.exit(0); });

let seen = fs.existsSync(CTL) ? fs.statSync(CTL).size : 0;
setInterval(async () => {
  if (!sid || !fs.existsSync(CTL)) return;
  const all = fs.readFileSync(CTL, 'utf8');
  const lines = all.slice(seen).split('\n').filter(Boolean);
  seen = all.length;
  for (const ln of lines) {
    const [cmd, ...rest] = ln.split(' ');
    const t = rest.join(' ');
    log('ctl', ln);
    if (cmd === 'pin') { pinned = true; state('idle'); }
    if (cmd === 'unpin') { pinned = false; state('idle', { background: [] }); }
    if (cmd === 'studio') user(t);
    if (cmd === 'studio' || cmd === 'answer') { state('running'); await answer(`Unprompted answer to: ${t}`); state('idle', { stopReason: 'end_turn' }); }
    if (cmd === 'form') {
      state('running');
      const r = await ask('elicitation/create', { mode: 'form', sessionId: sid, message: t, requestedSchema: { type: 'object', required: ['choice'], properties: {
        choice: { type: 'string', title: 'Which one?', oneOf: [{ const: '1', title: 'Yes' }, { const: '2', title: 'Yes, and do not ask again' }, { const: '3', title: 'No' }] } } } });
      await answer(`Form outcome: ${JSON.stringify(r.result || r.error)}`);
      state('idle', { stopReason: 'end_turn' });
    }
    if (cmd === 'ask') {
      state('running');
      const tc = { toolCallId: `p${(n += 1)}`, title: t, kind: 'execute', status: 'pending' };
      const options = [{ optionId: 'yes', name: 'Yes', kind: 'allow_once' }, { optionId: 'no', name: 'No', kind: 'reject_once' }];
      const r = await ask('session/request_permission', v2 ? { sessionId: sid, title: t, subject: { type: 'tool_call', toolCall: tc }, options } : { sessionId: sid, toolCall: tc, options });
      await answer(`Permission outcome: ${JSON.stringify(r.result || r.error)}`);
      state('idle', { stopReason: 'end_turn' });
    }
  }
}, 100);
