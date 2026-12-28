// A scripted stand-in for the model's API, so a real Claude Code can be driven with no login and always the same way.
// 127.0.0.1:8199. The last user text picks the answer: "story" (a long text, streamed slowly), "run CMD", "edit", "create", "ask", else a short answer.
// It is also the Sysop's brain (sysopPlan): "run CMD", "tell TAB TEXT", "ask", "ask free", "wait", "story", else a look at the box.
import http from 'node:http';

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const STORY = `Here is a longer answer, written slowly so that you can watch it grow.\n\n## What I would do\n\n${['Read the code before changing it, and look for the function that everybody calls and nobody documents.', 'Write the test that fails today for the reason you believe, not for another one.', 'Make the smallest change that turns it green, then read the whole diff once as if somebody else had written it.', 'Run everything again and only then tell the others that it is done.'].map((s, i) => `${i + 1}. **Step ${i + 1}.** ${s}`).join('\n')}\n\nThat is all: four steps, and \`calc.py\` stays as small as it is now.`;

function sysopPlan(body) {
  const tool = (n, input) => ({ tool: `mcp__sysop__${n}`, input });
  const all = body.messages.flatMap((m, i) => (typeof m.content === 'string' ? [{ type: 'text', text: m.content }] : m.content).map((b) => ({ ...b, i, role: m.role })));
  const g = all.findLast((b) => b.role === 'user' && b.type === 'text' && /The goal now \([a-z]+\):\n/.test(b.text));
  const said = (g?.text.split(/The goal now \([a-z]+\):\n/).at(-1) || '').trim();
  const since = all.slice(all.indexOf(g) + 1);
  const results = since.filter((b) => b.type === 'tool_result').map((b) => (typeof b.content === 'string' ? b.content : (b.content || []).map((c) => c.text || '').join('')));
  const n = results.length;
  const last = results.at(-1) || '';
  if (since.some((b) => b.type === 'tool_use' && b.name === 'mcp__sysop__done')) return [{ text: 'ok' }];
  const done = (summary, slow) => [{ ...tool('done', { summary }), slow }];
  const extra = results.join('\n').match(/(?:message|wrote|user)[^\n]*:\s*\n?.*?"?(no,[^"\n]*)/i)?.[1];
  let m;
  if ((m = said.match(/^run (.*)/s))) return n === 0 ? [{ ...tool('say', { text: `I will run it in the shell tab: ${m[1]}` }), slow: true }] : n === 1 ? [tool('run', { tab: 't1', command: m[1] })] : done(/^error/.test(last) ? `It was not run. ${last.slice(0, 200)}` : `Done: \`${m[1]}\` ran in the shell tab.`);
  if ((m = said.match(/^tell (\S+) (.*)/s))) return n === 0 ? [tool('run', { tab: m[1], command: m[2] })] : n === 1 ? [tool('wait', { tab: m[1], seconds: 3 })] : done(`I passed it to the agent in ${m[1]} and it answered.`);
  if (/^ask free/.test(said)) return n === 0 ? [tool('ask', { question: 'What should the branch be called?' })] : done(`Understood: ${last}`);
  if (/^ask/.test(said)) return n === 0 ? [tool('ask', { question: 'Two tabs are free. Which one should I use?', options: ['The shell', 'The mock project'] })] : done(`Understood: ${last}`);
  if (/^wait/.test(said)) return n === 0 ? [{ ...tool('say', { text: 'I will watch the tab for a while.' }) }] : n < 5 && !extra ? [tool('wait', { tab: 't1', seconds: 5 })] : done(extra ? `I changed course: ${extra}` : 'I watched it and nothing happened.');
  if (/^schedule/.test(said)) return n === 0 ? [tool('schedule', { action: 'create', every: '1m', max_runs: 3, name: 'Tab watch', about: 'Looks at the tabs every minute', prompt: 'watch the tabs' })] : done(/^error/.test(last) ? last.slice(0, 300) : 'I will look at the tabs every minute, three times.');
  if (/watch the tabs/.test(said)) return n === 0 ? [tool('box_state', {})] : [tool('done', { summary: 'Nothing new.', quiet: !/run 2\b|#2\b/i.test(said) })];
  if (/^story/.test(said)) return done(STORY, true);
  return n === 0 ? [{ thinking: 'The person wants to know what is open. I will look at the box first.' }, tool('box_state', {})] : done(`Two tabs are open: a shell and a Claude Code one. You said: ${said.slice(0, 200)}`);
}

function plan(body) {
  if (body.tools?.some((t) => t.name === 'mcp__sysop__done')) return sysopPlan(body);
  const last = body.messages.at(-1);
  const blocks = Array.isArray(last.content) ? last.content : [{ type: 'text', text: last.content }];
  const dir = JSON.stringify(body).match(/Primary working directory: ([^\\"\s]+)/)?.[1] || process.env.DEMO;
  const call = blocks.some((b) => b.type === 'tool_result') && body.messages.at(-2)?.content?.find?.((b) => b.type === 'tool_use');
  if (call?.name === 'Read') return [{ text: 'I will add a check to it.' }, { tool: 'Edit', input: { file_path: call.input.file_path, old_string: '    return a + b', new_string: '    if a is None or b is None:\n        raise ValueError("two numbers, please")\n    return a + b' } }];
  if (blocks.some((b) => b.type === 'tool_result')) return [{ text: 'Done. The tool finished and this is the closing sentence.' }];
  const texts = body.messages.flatMap((m) => (m.role === 'assistant' ? [] : typeof m.content === 'string' ? [m.content] : m.content.filter((b) => b.type === 'text').map((b) => b.text)));
  const said = texts.map((t) => t.trim()).filter((t) => t && !/^(<system-reminder>|#+ )/.test(t)).at(-1) || '';
  if (!body.tools?.length) return [{ text: 'Demo title' }];
  if (/^story/.test(said)) return [{ text: STORY, slow: true }];
  if (/^run /.test(said)) return [{ text: 'I will run it.' }, { tool: 'Bash', input: { command: said.slice(4), description: 'Run what was asked' } }];
  if (/^edit/.test(said)) return [{ tool: 'Read', input: { file_path: `${dir}/calc.py` } }];
  if (/^create/.test(said)) return [{ tool: 'Write', input: { file_path: `${dir}/hello-${Date.now() % 1000}.py`, content: 'def hello():\n    print("hello")\n' } }];
  if (/^ask/.test(said)) return [{ tool: 'AskUserQuestion', input: { questions: [{ question: 'Which color should the button have?', header: 'Color', multiSelect: false, options: [{ label: 'Blue', description: 'Matches the logo' }, { label: 'Green', description: 'Says go' }] }] } }];
  return [{ text: `You said: ${said.slice(0, 200)}` }];
}

http.createServer(async (req, res) => {
  let raw = '';
  for await (const c of req) raw += c;
  if (!req.url.startsWith('/v1/messages') || req.url.includes('count_tokens')) { res.writeHead(200, { 'content-type': 'application/json' }); res.end(JSON.stringify({ input_tokens: 10, data: [] })); return; }
  const body = JSON.parse(raw);
  const parts = plan(body);
  const stop = parts.some((p) => p.tool) ? 'tool_use' : 'end_turn';
  const id = `msg_${Date.now()}`;
  const usage = { input_tokens: 100, output_tokens: 1, cache_creation_input_tokens: 0, cache_read_input_tokens: 0 };
  const content = parts.map((p, i) => (p.tool ? { type: 'tool_use', id: `toolu_${Date.now()}_${i}`, name: p.tool, input: p.input } : p.thinking ? { type: 'thinking', thinking: p.thinking, signature: 'c2ln' } : { type: 'text', text: p.text }));
  if (!body.stream) { res.writeHead(200, { 'content-type': 'application/json' }); res.end(JSON.stringify({ id, type: 'message', role: 'assistant', model: body.model, content, stop_reason: stop, stop_sequence: null, usage })); return; }
  res.writeHead(200, { 'content-type': 'text/event-stream' });
  const ev = (type, o) => res.write(`event: ${type}\ndata: ${JSON.stringify({ type, ...o })}\n\n`);
  ev('message_start', { message: { id, type: 'message', role: 'assistant', model: body.model, content: [], stop_reason: null, stop_sequence: null, usage } });
  for (const [index, b] of content.entries()) {
    if (b.type === 'text') {
      ev('content_block_start', { index, content_block: { type: 'text', text: '' } });
      for (const w of b.text.match(/\S+\s*/g)) { ev('content_block_delta', { index, delta: { type: 'text_delta', text: w } }); await sleep(parts[index].slow ? 90 : 20); if (res.destroyed) return; }
    } else if (b.type === 'thinking') {
      ev('content_block_start', { index, content_block: { type: 'thinking', thinking: '', signature: '' } });
      ev('content_block_delta', { index, delta: { type: 'thinking_delta', thinking: b.thinking } });
      ev('content_block_delta', { index, delta: { type: 'signature_delta', signature: b.signature } });
    } else {
      ev('content_block_start', { index, content_block: { ...b, input: {} } });
      for (const w of JSON.stringify(b.input).match(/\S+\s*/g)) { ev('content_block_delta', { index, delta: { type: 'input_json_delta', partial_json: w } }); if (parts[index].slow) await sleep(60); if (res.destroyed) return; }
    }
    ev('content_block_stop', { index });
  }
  ev('message_delta', { delta: { stop_reason: stop, stop_sequence: null }, usage: { output_tokens: 50 } });
  ev('message_stop', {});
  res.end();
}).listen(8199, '127.0.0.1');
