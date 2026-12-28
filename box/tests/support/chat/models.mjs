// Scripted stand-ins for the models' APIs, so the real agents run with no login and always the same way. The last thing the person said
// picks the answer: story, think, run COMMAND, edit, create, ask, fail, recall, long, markdown; and for Claude Code also plan, helper,
// background, both. Anything else is said back.
//   node models.mjs DIR [PORT PORT]   listens on two ports of 127.0.0.1 (free ones, unless named) and writes DIR/ports.json {claude, gemini}
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const STEPS = ['Read the code before changing it, and look for the function everybody calls.', 'Write the test that fails today.',
  'Make the smallest change that turns it green, then read the whole diff.', 'Run everything again, and only then say that it is done.'];
const STORY = `Here is a longer answer, written slowly so that you can watch it grow.\n\n## What I would do\n\n${STEPS.map((s, i) => `${i + 1}. **Step ${i + 1}.** ${s}`).join('\n')}\n\nThat is all: four steps.`;
const LONG = Array.from({ length: 40 }, (_, i) => `Paragraph ${i + 1}. ${STEPS[i % 4]} ${STEPS[(i + 1) % 4]}`).join('\n\n');
const MARKDOWN = '# Report\n\nThe **sum** of `calc.py` is used in *three* places, see [the docs](https://example.com/docs).\n\n## Where\n\n| File | Line | Use |\n|---|---|---|\n| calc.py | 2 | the function |\n| api.py | 14 | the route |\n\n- first point\n- second point with `code`\n\n```python\ndef add(a, b):\n    # two numbers\n    return a + b\n```\n\n> A quote to end.\n\n## \n\nDone.';
const REPORT = 'def hello():\n    print("hello")\n';
const BEFORE = '    return a + b';
const AFTER = '    if a is None or b is None:\n        raise ValueError("two numbers, please")\n    return a + b';
const QUESTION = 'Which color should the button have?';
const stamp = () => Date.now() % 100000;

function words(said, asks) {
  if (/^story/.test(said)) return [{ text: STORY, slow: true }];
  if (/^long/.test(said)) return [{ text: LONG, slow: true }];
  if (/^markdown/.test(said)) return [{ text: MARKDOWN, slow: true }];
  if (/^think/.test(said)) return [{ thinking: 'First I look at what was asked, then I answer.' }, { text: 'I thought about it.' }];
  if (/^fail/.test(said)) return [{ status: 400 }];
  if (/^recall/.test(said)) return [{ text: `You asked before: ${asks.slice(0, -1).join(' | ')}` }];
  return null;
}
const back = (said) => [{ text: `You said: ${said.slice(0, 200)}` }];

// ---- Claude Code
const clean = (t) => t.replace(/<system-reminder>[\s\S]*?<\/system-reminder>/g, '').trim();
function claudePlan(body) {
  const last = body.messages.findLast((m) => m.role === 'user' || m.role === 'assistant');
  let blocks = Array.isArray(last.content) ? last.content : [{ type: 'text', text: last.content }];
  if (/<task-notification>/.test(JSON.stringify(blocks))) return [{ text: 'I heard that the job ended.' }];
  const end = blocks.at(-1);
  if (end && end.type === 'text' && clean(end.text)) blocks = blocks.filter((b) => b.type !== 'tool_result'); // a new message after a stopped tool
  const all = JSON.stringify(body);
  const dir = (all.match(/Primary working directory: ([^\\"\s]+)/) || [])[1] || '/tmp';
  const asks = body.messages.filter((m) => m.role === 'user')
    .flatMap((m) => (typeof m.content === 'string' ? [m.content] : m.content.filter((b) => b.type === 'text').map((b) => b.text)))
    .map(clean).filter((t) => t && !/^(#+ |<|\[Request)/.test(t));
  const said = asks.at(-1) || '';
  if (!body.tools || !body.tools.length) return [{ text: 'Scripted title' }];
  const result = blocks.find((b) => b.type === 'tool_result');
  if (/^sub: /.test(said)) return result ? [{ text: 'The helper is done.' }] : [{ text: 'I am the helper.' }, { tool: 'Bash', input: { command: 'echo from the helper', description: 'Say it' } }];
  const uses = (body.messages.findLast((m) => m.role === 'assistant') || {}).content;
  const call = result && Array.isArray(uses) && uses.find((b) => b.type === 'tool_use');
  if (call && call.name === 'Read' && /^edit/.test(said)) return [{ text: 'I will add a check to it.' }, { tool: 'Edit', input: { file_path: call.input.file_path, old_string: BEFORE, new_string: AFTER } }];
  if (call && call.name === 'Write' && /^plan/.test(said)) return [{ tool: 'ExitPlanMode', input: {} }];
  if (result) return [{ text: `Done. The tool said: ${JSON.stringify(result.content).slice(0, 120)}` }];
  if (blocks.some((b) => b.type === 'image')) return [{ text: 'I can see the picture you sent.' }];
  if (/^both/.test(said)) return [{ text: 'Two at once.' }, { tool: 'Bash', input: { command: 'echo one', description: 'One' } }, { tool: 'Bash', input: { command: 'echo two', description: 'Two' } }];
  if (/^background/.test(said)) return [{ tool: 'Bash', input: { command: 'sleep 2; echo finished', description: 'A slow job', run_in_background: true } }];
  if (/^helper/.test(said)) return [{ tool: body.tools.some((t) => t.name === 'Agent') ? 'Agent' : 'Task', input: { description: 'A helper', prompt: 'sub: say hello', subagent_type: 'general-purpose' } }];
  if (/^plan/.test(said)) return [{ tool: 'Write', input: { file_path: (all.match(/\/[^"\\\s]*\/plans\/[\w-]+\.md/) || [])[0], content: '# The plan\n\n1. Read `calc.py`.\n2. Add a check.\n3. Run the tests.' } }];
  if (/^run /.test(said)) return [{ text: 'I will run it.' }, { tool: 'Bash', input: { command: said.slice(4), description: 'Run what was asked' } }];
  if (/^edit/.test(said)) return [{ tool: 'Read', input: { file_path: `${dir}/calc.py` } }];
  if (/^create/.test(said)) return [{ tool: 'Write', input: { file_path: `${dir}/hello-${stamp()}.py`, content: REPORT } }];
  if (/^ask/.test(said)) return [{ tool: 'AskUserQuestion', input: { questions: [{ question: QUESTION, header: 'Color', multiSelect: false, options: [{ label: 'Blue', description: 'Matches the logo' }, { label: 'Green', description: 'Says go' }] }] } }];
  return words(said, asks) || back(said);
}

async function claudeAnswer(body, res) {
  const parts = claudePlan(body);
  if (parts[0].status) {
    res.writeHead(400, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ type: 'error', error: { type: 'invalid_request_error', message: 'the scripted model refused this' } }));
    return;
  }
  const stop = parts.some((p) => p.tool) ? 'tool_use' : 'end_turn';
  const id = `msg_${Date.now()}${Math.floor(Math.random() * 1000)}`;
  const usage = { input_tokens: 100, output_tokens: 1, cache_creation_input_tokens: 0, cache_read_input_tokens: 0 };
  const content = parts.map((p, i) => (p.tool ? { type: 'tool_use', id: `toolu_${id}_${i}`, name: p.tool, input: p.input }
    : p.thinking ? { type: 'thinking', thinking: p.thinking, signature: 'c2ln' } : { type: 'text', text: p.text }));
  const base = { id, type: 'message', role: 'assistant', model: body.model };
  if (!body.stream) {
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ ...base, content, stop_reason: stop, stop_sequence: null, usage }));
    return;
  }
  res.writeHead(200, { 'content-type': 'text/event-stream' });
  const ev = (type, o) => res.write(`event: ${type}\ndata: ${JSON.stringify({ type, ...o })}\n\n`);
  ev('message_start', { message: { ...base, content: [], stop_reason: null, stop_sequence: null, usage } });
  for (const [index, b] of content.entries()) {
    const empty = b.type === 'text' ? { type: 'text', text: '' } : b.type === 'thinking' ? { type: 'thinking', thinking: '', signature: '' } : { ...b, input: {} };
    ev('content_block_start', { index, content_block: empty });
    if (b.type === 'thinking') {
      ev('content_block_delta', { index, delta: { type: 'thinking_delta', thinking: b.thinking } });
      ev('content_block_delta', { index, delta: { type: 'signature_delta', signature: b.signature } });
    } else {
      for (const w of (b.type === 'text' ? b.text : JSON.stringify(b.input)).match(/\S+\s*/g)) {
        ev('content_block_delta', { index, delta: b.type === 'text' ? { type: 'text_delta', text: w } : { type: 'input_json_delta', partial_json: w } });
        await sleep(parts[index].slow ? 25 : 5);
        if (res.destroyed) return;
      }
    }
    ev('content_block_stop', { index });
  }
  ev('message_delta', { delta: { stop_reason: stop, stop_sequence: null }, usage: { output_tokens: 50 } });
  ev('message_stop', {});
  res.end();
}

// ---- Antigravity (the Gemini API)
function geminiPlan(body) {
  const turns = body.contents || [];
  const last = turns.at(-1) || {};
  const done = (last.parts || []).filter((p) => p.functionResponse).at(-1);
  const asks = turns.filter((t) => t.role === 'user' || !t.role).flatMap((t) => (t.parts || []).map((p) => p.text || ''))
    .flatMap((t) => [...t.matchAll(/<USER_REQUEST>\n?([\s\S]*?)\n?<\/USER_REQUEST>/g)].map((m) => m[1].trim()));
  const said = asks.at(-1) || '';
  const dir = (JSON.stringify(body).match(/[^"\s\\]*\/lab\/g\d/g) || ['/tmp']).at(-1);
  if (!(body.tools || []).length) return [{ text: 'Scripted title' }];
  if (done) {
    const f = done.functionResponse;
    if (/^edit/.test(said) && f.name === 'read_file') return [{ text: 'I will add a check to it.' }, { tool: 'edit_file', input: { Path: `${dir}/calc.py`, Target: BEFORE, Replacement: AFTER } }];
    return [{ text: `Done. The tool said: ${JSON.stringify(f.response).slice(0, 160)}` }];
  }
  if (JSON.stringify(last).includes('inlineData')) return [{ text: 'I can see the picture you sent.' }];
  if (/^run /.test(said)) return [{ text: 'I will run it.' }, { tool: 'run_command', input: { CommandLine: said.slice(4), WaitMsBeforeAsync: 5000, toolSummary: 'Run command' } }];
  if (/^edit/.test(said)) return [{ tool: 'read_file', input: { Path: `${dir}/calc.py` } }];
  if (/^create/.test(said)) return [{ tool: 'write_file', input: { Path: `${dir}/hello-${stamp()}.py`, Content: REPORT } }];
  if (/^ask/.test(said)) return [{ tool: 'ask_question', input: { questions: [{ question: QUESTION, options: ['Blue', 'Green'], is_multi_select: false }] } }];
  return words(said, asks) || back(said);
}

async function geminiAnswer(req, body, res) {
  const parts = geminiPlan(body);
  if (parts[0].status) {
    res.writeHead(400, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ error: { code: 400, message: 'the scripted model refused this', status: 'INVALID_ARGUMENT' } }));
    return;
  }
  const usageMetadata = { promptTokenCount: 120, candidatesTokenCount: 40, totalTokenCount: 160 };
  const out = parts.flatMap((p) => (p.tool ? [[{ functionCall: { name: p.tool, args: p.input }, thoughtSignature: 'c2ln' }, 5]]
    : (p.text ?? p.thinking).match(/\S+\s*/g).map((w) => [{ text: w, ...(p.thinking ? { thought: true } : {}) }, p.slow ? 25 : 5])));
  if (!/stream/.test(req.url)) {
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ candidates: [{ content: { role: 'model', parts: out.map((o) => o[0]) }, finishReason: 'STOP', index: 0 }], usageMetadata }));
    return;
  }
  res.writeHead(200, { 'content-type': 'text/event-stream' });
  for (const [i, [part, ms]] of out.entries()) {
    const end = i === out.length - 1 ? { finishReason: 'STOP' } : {};
    res.write(`data: ${JSON.stringify({ candidates: [{ content: { role: 'model', parts: [part] }, index: 0, ...end }], usageMetadata, modelVersion: 'scripted' })}\r\n\r\n`);
    await sleep(ms);
    if (res.destroyed) return;
  }
  res.end();
}

const serve = (port, answer) => new Promise((ok) => {
  const s = http.createServer(async (req, res) => {
    let raw = '';
    for await (const c of req) raw += c;
    if (process.env.MODELS_DUMP) fs.appendFileSync(process.env.MODELS_DUMP, `${req.method} ${req.url} ${raw}\n`);
    await answer(req, raw, res);
  }).listen(Number(port) || 0, '127.0.0.1', () => ok(s.address().port));
});
const claude = await serve(process.argv[3], async (req, raw, res) => {
  if (!/\/v1\/messages(\?|$)/.test(req.url)) { res.writeHead(200, { 'content-type': 'application/json' }); res.end('{"input_tokens":10}'); return; }
  await claudeAnswer(JSON.parse(raw), res);
});
const gemini = await serve(process.argv[4], async (req, raw, res) => {
  if (!/enerateContent/.test(req.url)) { res.writeHead(200, { 'content-type': 'application/json' }); res.end(/countTokens/.test(req.url) ? '{"totalTokens":10}' : '{"models":[]}'); return; }
  await geminiAnswer(req, JSON.parse(raw), res);
});
const file = path.join(process.argv[2], 'ports.json');
fs.writeFileSync(`${file}.tmp`, JSON.stringify({ claude, gemini }));
fs.renameSync(`${file}.tmp`, file);
