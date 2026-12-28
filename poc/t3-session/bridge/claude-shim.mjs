#!/usr/bin/env node
// The "disguise" (spike): what T3's OWN Claude Code provider runs as `claude`. T3 believes it started a headless Claude Code; what starts is a
// normal tab of the box, by the box's own command, and this process tells T3 what happens in it in the CLI's stream-json. It never starts or
// resumes a `claude` of its own for a conversation. Any other use of the command (--version, one-shot questions) goes to the real program.
//
// The stream-json control protocol belongs to the Claude Agent SDK and is not documented for this use: it was read from a recording.
import { execFile, spawn } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import readline from 'node:readline';
import { Transcript, norm } from './transcript.mjs';

const HOME = os.homedir();
const REAL = process.env.SHIM_CLAUDE || `${HOME}/.local/bin/claude`;
const T3 = process.env.T3_BIN || `${HOME}/poc/t3/node_modules/.bin/t3`;
const STATE = `${HOME}/poc/shim-tabs.json`; // T3's session id -> tab. bridge.mjs leaves these tabs alone
const args = process.argv.slice(2);
const flag = (n) => args.find((a) => a.startsWith(`--${n}=`))?.slice(n.length + 3) ?? (args.includes(`--${n}`) ? args[args.indexOf(`--${n}`) + 1] : undefined);
const talk = flag('input-format') === 'stream-json' && !args.includes('--no-session-persistence') && process.env.T3CODE_THREAD_ID;

if (!talk) {
  const c = spawn(REAL, args, { stdio: 'inherit' });
  for (const s of ['SIGTERM', 'SIGINT']) process.on(s, () => c.kill(s));
  c.on('exit', (x) => process.exit(x ?? 1));
} else main();

function main() {
  const sid = flag('session-id') || flag('resume') || crypto.randomUUID();
  const thread = process.env.T3CODE_THREAD_ID;
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const json = (s) => { try { return JSON.parse(s); } catch { return null; } };
  const log = (what, o = {}) => fs.appendFileSync(`${HOME}/poc/shim.log`, `${new Date().toISOString()} ${sid.slice(0, 6)} ${what} ${JSON.stringify(o)}\n`, { mode: 0o600 });
  const run = (bin, a, input, timeout = 60000) => new Promise((r) => { const p = execFile(bin, a, { timeout, maxBuffer: 1 << 24 }, (e, out, err) => r({ ok: !e, out, err })); p.stdin.on('error', () => {}); p.stdin.end(input || ''); });
  const tabs = async (a, input) => json((await run('swarmbox-tabs', a, input)).out);
  const out = (m) => process.stdout.write(`${JSON.stringify({ session_id: sid, uuid: crypto.randomUUID(), ...m })}\n`);
  const reply = (id, response = {}) => out({ type: 'control_response', response: { subtype: 'success', request_id: id, response } });
  const known = () => json(fs.existsSync(STATE) ? fs.readFileSync(STATE, 'utf8') : '') || {};
  const asked = new Map();
  const ask = (request) => { const id = crypto.randomUUID(); out({ type: 'control_request', request_id: id, request }); return new Promise((r) => asked.set(id, r)); };

  let tab = known()[sid];
  let tr = null;
  let back = !!tab;
  let raw = 0;
  let open = null; // the exchange T3 has a turn for
  let sending = Promise.resolve();
  const typed = []; // what this process typed: its appearance in the transcript is not news
  const toT3 = []; // what was typed in the Studio and went to T3 by its command: it comes back as a prompt, and is not typed
  let started = 0;

  const begin = () => { if (!started) { started = Date.now(); out({ type: 'system', subtype: 'session_state_changed', state: 'running', sdk_host_only: true }); out({ type: 'system', subtype: 'init', cwd: process.cwd(), tools: ['Bash', 'Read', 'Edit', 'Write', 'AskUserQuestion'], mcp_servers: [], model: flag('model') || 'default', permissionMode: flag('permission-mode') || 'default', slash_commands: [], apiKeySource: 'none', claude_code_version: '2.1.358', output_style: 'default', agents: [], skills: [], plugins: [] }); } };
  const end = (how) => {
    if (!started) return;
    out({ type: 'result', subtype: how === 'cancelled' ? 'error_during_execution' : 'success', is_error: how === 'cancelled', duration_ms: Date.now() - started, duration_api_ms: 0, num_turns: 1, result: '', stop_reason: 'end_turn', total_cost_usd: 0, usage: { input_tokens: 0, output_tokens: 0, cache_creation_input_tokens: 0, cache_read_input_tokens: 0 }, modelUsage: {}, permission_denials: [], ...(how === 'cancelled' ? { errors: ['interrupted'] } : {}) });
    out({ type: 'system', subtype: 'session_state_changed', state: 'idle', sdk_host_only: true });
    started = 0; open = null;
  };

  async function ready() {
    if (tab) return;
    const r = await tabs(['open', '--name', 'From T3', '--cwd', process.cwd(), '--agent', 'claude']);
    if (!r?.tab) throw new Error(`no tab: ${r?.msg}`);
    tab = r.tab;
    fs.writeFileSync(STATE, JSON.stringify({ ...known(), [sid]: tab }), { mode: 0o600 });
    log('opened', { tab });
    for (let k = 0; k < 60; k += 1) { await sleep(400); const s = (await tabs(['screen', tab, '--lines', '60']))?.text || ''; if (/^─{6}[\s\S]*^❯/m.test(s)) break; }
  }

  async function prompt(content) {
    const said = (typeof content === 'string' ? content : content.filter((b) => b.type === 'text').map((b) => b.text).join('\n')).replace(/^\[T3 Code: [^\n]*\]\n\n/, '');
    begin();
    const i = toT3.findIndex((x) => norm(x.text) === norm(said));
    if (i >= 0) { [open] = toT3.splice(i, 1); log('back', {}); return; }
    await ready();
    typed.push(said);
    const r = await run('hc', ['send', tab, '--', said], '', 4000);
    if (!r.ok) await tabs(['send', tab, '--run', '-', '--queue'], said);
    log('typed', { tab, ok: r.ok });
  }

  readline.createInterface({ input: process.stdin }).on('line', (ln) => {
    const m = json(ln);
    if (!m) return;
    if (m.type === 'control_response') { asked.get(m.response.request_id)?.(m.response.response || {}); asked.delete(m.response.request_id); return; }
    if (m.type === 'user') { sending = sending.then(() => prompt(m.message.content)).catch((e) => { log('failed', { e: String(e) }); end('cancelled'); }); return; }
    if (m.type !== 'control_request') return;
    const q = m.request;
    log('control', { subtype: q.subtype });
    if (q.subtype === 'initialize') reply(m.request_id, { commands: [], agents: [], output_style: 'default', available_output_styles: ['default'], models: [], account: {}, pid: process.pid, claude_code_version: '2.1.358', current_permission_mode: flag('permission-mode') || 'default', hooks_applied: true, session_state: 'idle', capabilities: [] });
    else if (q.subtype === 'mcp_set_servers') reply(m.request_id, { added: Object.keys(q.servers || {}), removed: [], errors: {} });
    else if (q.subtype === 'interrupt') { reply(m.request_id); if (tab) run('hc', ['keys', tab, 'esc'], '', 8000); } else reply(m.request_id);
  }).on('close', () => { log('left'); process.exit(0); }); // T3 let go: the tab stays

  // a question of the agent: T3's own card, by the CLI's own permission request; the answer is a key in the terminal
  async function question(b) {
    const r = await ask({ subtype: 'can_use_tool', tool_name: b.name, input: b.input, tool_use_id: b.id });
    const a = Object.values(r.updatedInput?.answers || {})[0];
    const k = b.input.questions[0].options.findIndex((o) => o.label === a);
    log('answer', { behavior: r.behavior, k });
    if (tab) run('hc', ['keys', tab, k >= 0 ? String(k + 1) : 'esc'], '', 8000);
  }

  function look() {
    if (!tab) return;
    const f = json(fs.existsSync(`/tmp/swarmbox/tabs/${tab}.session.json`) ? fs.readFileSync(`/tmp/swarmbox/tabs/${tab}.session.json`, 'utf8') : '')?.transcript_path;
    if (f && fs.existsSync(f) && tr?.file !== f) {
      tr = new Transcript(f); tr.poll();
      const old = back; // T3 let go and came back: what the tab already had is not news
      back = false;
      if (old) { for (const x of tr.exchanges) x.seen = true; raw = fs.statSync(f).size; } else raw = 0;
    }
    if (!tr) return;
    tr.poll();
    for (const x of tr.exchanges) {
      if (x.seen) continue;
      x.seen = true;
      const i = typed.findIndex((t) => norm(t) === norm(x.text));
      if (i >= 0) { typed.splice(i, 1); open = x; begin(); continue; }
      log('from-studio', {});
      if (fs.existsSync(`${HOME}/poc/shim-replay`)) { // experiment: the message as the CLI's own replay, with no command of T3
        out({ type: 'user', message: { role: 'user', content: x.text }, parent_tool_use_id: null, isReplay: true, uuid: x.id }); open = x; begin(); continue;
      }
      toT3.push(x);
      run(T3, ['thread', 'send', thread, '-'], x.text).then((r) => log('sent-to-t3', { ok: r.ok }));
    }
    if (!open) return; // nothing is shown before T3 has the turn
    const size = fs.statSync(tr.file).size;
    if (size > raw) {
      const b = Buffer.alloc(size - raw); const fd = fs.openSync(tr.file, 'r'); fs.readSync(fd, b, 0, b.length, raw); fs.closeSync(fd);
      const n = b.lastIndexOf(10) + 1;
      raw += n;
      for (const ln of b.subarray(0, n).toString('utf8').split('\n')) {
        const m = json(ln);
        if (!m || m.isSidechain) continue;
        const blocks = Array.isArray(m.message?.content) ? m.message.content : [];
        if (m.type === 'assistant') {
          out({ type: 'assistant', message: m.message, parent_tool_use_id: null, uuid: m.uuid });
          for (const c of blocks) if (c.type === 'tool_use' && c.name === 'AskUserQuestion') question(c);
        } else if (m.type === 'user' && blocks.some((c) => c.type === 'tool_result')) out({ type: 'user', message: m.message, parent_tool_use_id: null, uuid: m.uuid, tool_use_result: m.toolUseResult });
      }
    }
    if (open.done) { log('end', { how: open.done }); end(open.done); }
  }
  look(); // before any prompt is typed
  setInterval(() => { try { look(); } catch (e) { log('look-failed', { e: String(e.stack) }); } }, 80);
  log('start', { resume: !!flag('resume'), tab });
}
