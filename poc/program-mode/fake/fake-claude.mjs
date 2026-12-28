// A scripted stand-in for the Claude API (127.0.0.1:8197), so a real Claude Code runs with no login and always the same way. The last thing
// the user said picks the answer: see plan().
import http from 'node:http';

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const STORY = `Here is a longer answer, written slowly so that you can watch it grow.\n\n## What I would do\n\n${['Read the code before changing it, and look for the function that everybody calls and nobody documents.', 'Write the test that fails today for the reason you believe, not for another one.', 'Make the smallest change that turns it green, then read the whole diff once as if somebody else had written it.', 'Run everything again and only then tell the others that it is done.'].map((s, i) => `${i + 1}. **Step ${i + 1}.** ${s}`).join('\n')}\n\nThat is all: four steps, and \`calc.py\` stays as small as it is now.`;

const userTexts = (body) => body.messages.flatMap((m) => (m.role !== 'user' ? [] : typeof m.content === 'string' ? [m.content] : m.content.filter((b) => b.type === 'text').map((b) => b.text))).map((t) => t.replace(/<system-reminder>[\s\S]*?<\/system-reminder>/g, '').trim()).filter((t) => t && !/^(#+ |<|\[Request)/.test(t));
const lastText = (b) => (b.at(-1)?.type === 'text' ? b.at(-1).text.replace(/<system-reminder>[\s\S]*?<\/system-reminder>/g, '').trim() : '');
function plan(body) {
  const last = body.messages.findLast((m) => m.role === 'user' || m.role === 'assistant');
  let blocks = Array.isArray(last.content) ? last.content : [{ type: 'text', text: last.content }];
  if (/<task-notification>/.test(JSON.stringify(blocks))) return [{ text: 'I heard that the job ended.' }];
  if (lastText(blocks)) blocks = blocks.filter((b) => b.type !== 'tool_result'); // a new message after an interrupted tool
  const dir = JSON.stringify(body).match(/Primary working directory: ([^\\"\s]+)/)?.[1] || process.env.DEMO;
  const asks = userTexts(body); const said = asks.at(-1) || '';
  if (!body.tools?.length) return [{ text: 'Scripted title' }];
  if (/^sub: /.test(said)) return blocks.some((b) => b.type === 'tool_result') ? [{ text: 'The helper is done.' }] : [{ text: 'I am the helper.' }, { tool: 'Bash', input: { command: 'echo from the helper', description: 'Say it' } }];
  const uses = body.messages.filter((m) => m.role === 'assistant').at(-1)?.content; const call = blocks.some((b) => b.type === 'tool_result') && Array.isArray(uses) && uses.find((b) => b.type === 'tool_use');
  if (call?.name === 'Read' && /^edit/.test(said)) return [{ text: 'I will add a check to it.' }, { tool: 'Edit', input: { file_path: call.input.file_path, old_string: '    return a + b', new_string: '    if a is None or b is None:\n        raise ValueError("two numbers, please")\n    return a + b' } }];
  if (call?.name === 'Write' && /^plan/.test(said)) return [{ tool: 'ExitPlanMode', input: {} }];
  if (blocks.some((b) => b.type === 'tool_result')) return [{ text: `Done. The tool said: ${JSON.stringify(blocks.find((b) => b.type === 'tool_result').content).slice(0, 120)}` }];
  if (blocks.some((b) => b.type === 'image')) return [{ text: 'I can see the picture you sent.' }];
  if (/^fail/.test(said)) return [{ status: 400 }];
  if (/^recall/.test(said)) return [{ text: `You asked before: ${asks.slice(0, -1).join(' | ')}` }];
  if (/^think/.test(said)) return [{ thinking: 'First I look at what was asked, then I answer.' }, { text: 'I thought about it.' }];
  if (/^story/.test(said)) return [{ text: STORY, slow: true }];
  if (/^both/.test(said)) return [{ text: 'Two at once.' }, { tool: 'Bash', input: { command: 'echo one', description: 'One' } }, { tool: 'Bash', input: { command: 'echo two', description: 'Two' } }];
  if (/^background/.test(said)) return [{ tool: 'Bash', input: { command: 'sleep 3; echo finished', description: 'A slow job', run_in_background: true } }];
  if (/^helper/.test(said)) return [{ tool: body.tools.some((t) => t.name === 'Agent') ? 'Agent' : 'Task', input: { description: 'A helper', prompt: 'sub: say hello', subagent_type: 'general-purpose' } }];
  if (/^plan/.test(said)) return [{ tool: 'Write', input: { file_path: JSON.stringify(body).match(/\/home\/[^\"\\\s]*\/plans\/[\w-]+\.md/)?.[0], content: '# The plan\n\n1. Read `calc.py`.\n2. Add a check.\n3. Run the tests.' } }];
  if (/^run /.test(said)) return [{ text: 'I will run it.' }, { tool: 'Bash', input: { command: said.slice(4), description: 'Run what was asked' } }];
  if (/^edit/.test(said)) return [{ tool: 'Read', input: { file_path: `${dir}/calc.py` } }];
  if (/^create/.test(said)) return [{ tool: 'Write', input: { file_path: `${dir}/hello-${Date.now() % 100000}.py`, content: 'def hello():\n    print("hello")\n' } }];
  if (/^ask/.test(said)) return [{ tool: 'AskUserQuestion', input: { questions: [{ question: 'Which color should the button have?', header: 'Color', multiSelect: false, options: [{ label: 'Blue', description: 'Matches the logo' }, { label: 'Green', description: 'Says go' }] }] } }];
  return [{ text: `You said: ${said.slice(0, 200)}` }];
}

http.createServer(async (req, res) => {
  let raw = '';
  for await (const c of req) raw += c;
  if (!req.url.startsWith('/v1/messages') || req.url.includes('count_tokens')) { res.writeHead(200, { 'content-type': 'application/json' }); res.end(JSON.stringify({ input_tokens: 10, data: [] })); return; }
  const body = JSON.parse(raw);
  const parts = plan(body);
  if (parts[0].status) { res.writeHead(400, { 'content-type': 'application/json' }); res.end(JSON.stringify({ type: 'error', error: { type: 'invalid_request_error', message: 'the scripted model refused this' } })); return; }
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
      for (const w of b.text.match(/\S+\s*/g)) { ev('content_block_delta', { index, delta: { type: 'text_delta', text: w } }); await sleep(parts[index].slow ? 30 : 12); if (res.destroyed) return; }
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
}).listen(8197, '127.0.0.1');
