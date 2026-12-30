#!/usr/bin/env node
// A tiny agent that speaks ACP, for the fast tests of the chat engine: no model, no network. What it is told picks what it does:
//   slow (a second of writing), slower (writes until told to stop), ask (a permission), form (a question), odd (a request no client knows), noisy (a command that prints all the time), tour (one step of each kind), work (a long job),
//   many N (N answers), die, bye, env (the names in its environment), servers (what it was given), write FILE (as who would escape); anything else is said back
// It runs as a program, or in the process of the test (memory_holder.mjs).
// FAKE_AGENT_DIR: it keeps its conversations there, and appends each prompt it hears to heard.txt.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

// work: a job as long as a real one: a look around, a wrong try, a test that fails, the fix, and an answer with a bit of everything
async function work({ step, said1, m, update, text, cwd }) {
  const at = (f) => `${cwd}/${f}`;
  const think = (n, t) => update({ sessionUpdate: 'agent_thought_chunk', messageId: `h${n}-${m}`, content: { type: 'text', text: t } });
  const read = (f) => step({ name: 'read', kind: 'read', title: at(f) }, said1('1  import json\n2  import logging\n3  \n4  from store import rows'));
  const edit = (f, oldText, newText) => step({ name: 'edit', kind: 'edit', title: at(f) }, { type: 'diff', path: at(f), oldText, newText });
  const run = (command, out, bad) => step({ name: 'run', kind: 'execute', title: command, rawInput: { command }, bad }, said1(out));
  think(1, 'The person says the export times out for big accounts. The query runs once per row, so I should look at how the rows are read before I touch the timeout.');
  text('I will look at how the export reads its rows before changing the timeout.', `a1-${m}`);
  for (const f of ['src/export/service.py', 'src/export/writer.py', 'src/store/accounts.py', 'src/store/session.py']) await read(f);
  await step({ name: 'grep', kind: 'search', title: 'fetch_rows\\(' }, said1('src/export/service.py:41\nsrc/store/accounts.py:88\ntests/test_export.py:12'));
  await read('tests/test_export.py');
  await run('git log --oneline -5 -- src/export', '9b16b91 export: a header per sheet\n1c0de42 export: stream the file');
  text('The export asks the database once **per row** (`src/export/service.py:41`), so 20,000 rows are 20,000 queries. I will read them in batches.', `a2-${m}`);
  await edit('src/store/accounts.py', 'def fetch_rows(session, account_id):\n    ids = session.scalars(row_ids(account_id))\n    return [session.get(Row, i) for i in ids]\n', 'def fetch_rows(session, account_id, batch=1000):\n    query = select(Row).where(Row.account_id == account_id).order_by(Row.id)\n    for rows in session.scalars(query).partitions(batch):\n        yield from rows\n');
  await edit('src/export/service.py', '    rows = fetch_rows(session, account.id)\n    writer.write(rows)\n    log.info("exported %d rows", len(rows))\n', '    count = 0\n    for row in fetch_rows(session, account.id):\n        writer.write_row(row)\n        count += 1\n    log.info("exported %d rows for the account %s in %.1f seconds", count, account.id, time.monotonic() - started)\n');
  await run('python3 -m pytest tests/test_export.py -q', "E   AttributeError: 'Writer' object has no attribute 'write_row'\n\ntests/test_export.py:31: AttributeError\n1 failed, 6 passed in 0.84s", true);
  think(2, 'The writer only takes a list. It needs a method for one row.');
  text('The writer only takes a whole list. It needs a way to take one row.', `a3-${m}`);
  await edit('src/export/writer.py', '    def write(self, rows):\n        for row in rows:\n            self.csv.writerow(row.cells())\n', '    def write(self, rows):\n        for row in rows:\n            self.write_row(row)\n\n    def write_row(self, row):\n        self.csv.writerow(row.cells())\n');
  await run('python3 -m pytest tests/test_export.py -q', '7 passed in 0.79s');
  await run('python3 scripts/bench_export.py --rows 20000', 'before: 61.8 s, 20001 queries\nafter:   1.9 s, 20 queries');
  update({ sessionUpdate: 'plan', entries: [{ content: 'Read the rows in batches', status: 'completed', priority: 'high' }, { content: 'Write one row at a time', status: 'completed', priority: 'high' }, { content: 'Add a test for a big account', status: 'in_progress', priority: 'low' }, { content: 'Update the changelog', status: 'pending', priority: 'low' }] });
  text(`The export no longer times out: an account with 20,000 rows takes **1.9 seconds** instead of 62.

## What was wrong

\`fetch_rows\` asked the database for the ids and then for each row by itself. The timeout was only the symptom, so I left it as it is.

## What changed

- \`src/store/accounts.py\` reads the rows in batches of 1,000 and gives them one by one, so the memory stays flat too
- \`src/export/service.py\` writes each row as it comes
- \`src/export/writer.py\` has a \`write_row\` for that

| Rows | Before | After | Queries |
| --- | ---: | ---: | ---: |
| 1,000 | 3.1 s | 0.2 s | 1,001 → 1 |
| 20,000 | 61.8 s | 1.9 s | 20,001 → 20 |

\`\`\`python
for rows in session.scalars(query).partitions(batch):
    yield from rows
\`\`\`

> One thing to decide: the old code gave a list, so \`len(rows)\` worked. Nothing else in the repository uses it, but a script outside it could.

The 7 tests of the export pass. Do you want me to add one with a big account?`, `a4-${m}`);
}

/** One agent. `self`: its env, cwd and pid, out(text) and err(text), exit(code), die() by a SIGKILL, and gone(). -> { hear(line), end() }: its input. */
export function agent(self) {
  const { env, cwd, pid } = self;
  const dir = env.FAKE_AGENT_DIR;
  if (fs.existsSync(path.join(dir, 'broken'))) { self.err('it is broken today\n'); self.exit(3); return { hear() {}, end() {} }; }
  const holdFile = env.SWARMBOX_TEST_FAKE_HOLD_FILE || path.join(dir, 'hold');
  const msOf = (keys, def) => {
    for (const k of keys) if (env[k] !== undefined && env[k] !== '') return Number(env[k]);
    return def;
  };
  const slowMs = msOf(['SWARMBOX_TEST_FAKE_SLOW_MS', 'SWARMBOX_FAKE_SLOW_MS'], 25);
  const tourStepMs = msOf(['SWARMBOX_TEST_FAKE_TOUR_MS', 'SWARMBOX_FAKE_TOUR_MS'], 30);
  const tourWordMs = msOf(['SWARMBOX_TEST_FAKE_TOUR_WORD_MS', 'SWARMBOX_FAKE_TOUR_WORD_MS', 'SWARMBOX_TEST_FAKE_TOUR_MS', 'SWARMBOX_FAKE_TOUR_MS'], 8);
  const say = (o) => self.out(`${JSON.stringify({ jsonrpc: '2.0', ...o })}\n`);
  const sleep = (ms) => new Promise((r) => setTimeout(() => { if (!self.gone()) r(); }, ms).unref());
  let sid = '';
  let heard = [];
  let servers = [];
  let stops = 0; // a stop is of the turns that were there when it came
  let n = 0;
  const waits = new Map();
  const file = (id) => path.join(dir, `${id}.json`);
  const update = (u) => say({ method: 'session/update', params: { sessionId: sid, update: u } });
  const text = (t, messageId) => update({ sessionUpdate: 'agent_message_chunk', messageId, content: { type: 'text', text: t } });
  const ask = (method, params) => new Promise((r) => { n += 1; waits.set(n, r); say({ id: n, method, params: { sessionId: sid, ...params } }); });
  let effort = null;
  const settings = () => ({
    configOptions: [{ id: 'effort', name: 'Effort', category: 'thought_level', type: 'select', currentValue: effort, options: [{ value: 'low', name: 'Low' }, { value: 'high', name: 'High' }] }],
    modes: { currentModeId: 'default', availableModes: [{ id: 'default', name: 'Default' }, { id: 'edits', name: 'Edits' }] },
    models: { currentModelId: 'm1', availableModels: [{ modelId: 'm1', name: 'One' }, { modelId: 'm2', name: 'Two' }] },
  });

  async function prompt(id, p) {
    const said = p.filter((b) => b.type === 'text').map((b) => b.text).join('');
    fs.appendFileSync(path.join(dir, 'heard.txt'), `${said}\n`);
    heard.push(said);
    fs.writeFileSync(file(sid), JSON.stringify(heard));
    const m = `${pid}-${heard.length}`;
    let stopReason = 'end_turn';
    const from = stops;
    if (/^slow/.test(said)) {
      const isSlower = /^slower/.test(said);
      for (let i = 1; i <= (isSlower ? 1200 : 40) && stops === from; i++) {
        text(`${i} `, m);
        if (i === 3) while (stops === from && fs.existsSync(holdFile)) await sleep(5);
        const wait = isSlower ? (i < 3 ? 0 : Math.min(slowMs || 10, 10)) : slowMs;
        if (wait > 0) await sleep(wait);
      }
      if (stops !== from) stopReason = 'cancelled'; else text('the end', m);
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
    } else if (/^noisy/.test(said)) {
      const u = (o) => update({ toolCallId: `t${m}`, ...o });
      u({ sessionUpdate: 'tool_call', name: 'run', kind: 'execute', title: 'make', status: 'in_progress', rawInput: { command: 'make' } });
      for (let i = 1; i <= 100; i++) { await sleep(50); u({ sessionUpdate: 'tool_call_update', status: 'in_progress', content: [{ type: 'content', content: { type: 'text', text: 'line '.repeat(i) } }] }); }
      u({ sessionUpdate: 'tool_call_update', status: 'completed' });
    } else if (/^odd/.test(said)) {
      const r = await ask('fs/read_text_file', { path: '/x' });
      text(`refused: ${r.error.code}`, m);
    } else if (/^(tour|work)/.test(said)) {
      let k = 0;
      const step = async (o, out) => {
        const id = `s${k += 1}-${m}`;
        update({ sessionUpdate: 'tool_call', toolCallId: id, status: 'in_progress', ...o });
        const wait = /^work/.test(said) ? 5 : tourStepMs;
        if (wait > 0) await sleep(wait);
        update({ sessionUpdate: 'tool_call_update', toolCallId: id, status: o.bad ? 'failed' : 'completed', content: [].concat(out) });
      };
      const said1 = (t) => ({ type: 'content', content: { type: 'text', text: t } });
      if (/^work/.test(said)) await work({ step, said1, m, update, text, cwd });
      else {
      update({ sessionUpdate: 'agent_thought_chunk', messageId: `h${m}`, content: { type: 'text', text: 'The handler lets a KeyError out. I will look at it first.' } });
      text('I will look at the handler and its tests first.', `a${m}`);
      await step({ name: 'read', kind: 'read', title: `${cwd}/src/api.py` }, said1('1  import json\n2  from store import rows'));
      await step({ name: 'grep', kind: 'search', title: 'NotFound' }, said1('src/api.py:15\nsrc/errors.py:3'));
      await step({ name: 'edit', kind: 'edit', title: 'src/api.py' }, { type: 'diff', path: `${cwd}/src/api.py`, oldText: 'def get(self, key):\n    return self.rows[key]\n', newText: 'def get(self, key):\n    row = self.rows.get(key)\n    if row is None:\n        raise NotFound(key)\n    return row\n' });
      await step({ name: 'run', kind: 'execute', title: 'python3 -m pytest -q', rawInput: { command: 'python3 -m pytest -q' } }, said1('14 passed in 0.42s'));
      update({ sessionUpdate: 'plan', entries: [{ content: 'Fix the lookup', status: 'completed', priority: 'high' }, { content: 'Update the changelog', status: 'in_progress', priority: 'low' }] });
      for (const w of 'The endpoint now answers **404** for a key that is not there.\n\n- `src/api.py` raises `NotFound`\n- the handler turns it into a response\n  - with the key in the message\n\n```python\ndef get(self, key):\n    return self.rows.get(key)\n```\n\n| case | before | after |\n| --- | --- | --- |\n| known key | 200 | 200 |\n| unknown key | 500 | 404 |\n\nAll **14 tests** pass.'.match(/\S+\s*/g)) { text(w, m); if (tourWordMs > 0) await sleep(tourWordMs); }
      }
    } else if (/^many/.test(said)) {
      for (let i = 1; i <= Number(said.slice(5)); i++) text(`Answer ${i}: ${'some words of it '.repeat(6)}`, `${m}-${i}`);
    } else if (/^env/.test(said)) text(Object.keys(env).sort().join(' '), m);
    else if (/^servers/.test(said)) text(JSON.stringify(servers), m);
    else if (/^write /.test(said)) {
      let done = 'written';
      try { fs.writeFileSync(said.slice(6), 'x'); } catch (e) { done = e.code; }
      text(done, m);
    } else if (/^die/.test(said)) self.die();
    else if (/^bye/.test(said)) self.exit(0);
    else if (/^recall/.test(said)) text(`before: ${heard.slice(0, -1).join(' | ')}`, m);
    else for (const w of `You said: ${said}`.match(/\S+\s*/g)) text(w, m);
    say({ id, result: { stopReason } });
  }

  function hear(line) {
    const m = JSON.parse(line);
    const p = m.params || {};
    if (p.mcpServers) servers = p.mcpServers;
    if (!m.method) { waits.get(m.id)(m); waits.delete(m.id); return; }
    switch (m.method) {
      case 'initialize': say({ id: m.id, result: { protocolVersion: 1, authMethods: [] } }); break;
      case 'session/new':
        sid = `s-${pid}`;
        say({ id: m.id, result: { sessionId: sid, ...settings() } });
        update({ sessionUpdate: 'available_commands_update', availableCommands: [{ name: 'init', description: 'Write the notes' }, { name: 'review', description: 'Read the change' }] });
        break;
      case 'session/resume': case 'session/load':
        sid = p.sessionId;
        heard = JSON.parse(fs.readFileSync(file(sid), 'utf8'));
        if (m.method === 'session/load') for (const h of heard) { update({ sessionUpdate: 'user_message_chunk', content: { type: 'text', text: h } }); text(`old answer to ${h}`, `old-${h}`); }
        say({ id: m.id, result: settings() });
        break;
      case 'session/set_mode': if (p.modeId === 'no') say({ id: m.id, error: { code: 1, message: 'no such mode' } }); else say({ id: m.id, result: {} }); break;
      case 'session/set_config_option': effort = p.value; say({ id: m.id, result: { configOptions: settings().configOptions } }); break;
      case 'session/set_model': say({ id: m.id, result: {} }); break;
      case 'session/prompt': prompt(m.id, p.prompt); break;
      case 'session/cancel': stops += 1; break;
      default: say({ id: m.id, error: { code: -32601, message: 'no' } });
    }
  }
  return { hear, end: () => self.exit(0) };
}

if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const { hear, end } = agent({
    env: process.env, cwd: process.cwd(), pid: process.pid, gone: () => false,
    out: (t) => process.stdout.write(t), err: (t) => process.stderr.write(t), exit: (code) => process.exit(code), die: () => process.kill(process.pid, 'SIGKILL'),
  });
  // not readline: it ends a line at U+2028 too, which may be inside a message
  let rest = '';
  process.stdin.setEncoding('utf8');
  process.stdin.on('data', (d) => { const lines = (rest + d).split('\n'); rest = lines.pop(); lines.forEach(hear); });
  process.stdin.on('end', end);
}
