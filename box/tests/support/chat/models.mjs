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
/** `calls [...]`: one step for each request, by how many were answered already. */
const scripted = (said, answered) => { const m = /^calls (\[[\s\S]*\])/.exec(said); return m && [JSON.parse(m[1])[answered] || { text: 'That is all.' }]; };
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
  if (/^calls /.test(said)) {
    const from = body.messages.findLastIndex((m) => m.role === 'user' && JSON.stringify(m.content).includes('calls ['));
    return scripted(said, body.messages.slice(from + 1).flatMap((m) => (Array.isArray(m.content) ? m.content : [])).filter((b) => b.type === 'tool_result').length);
  }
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
  if (/^calls /.test(said)) {
    const from = turns.findLastIndex((t) => JSON.stringify(t).includes('<USER_REQUEST>'));
    return scripted(said, turns.slice(from + 1).flatMap((t) => t.parts || []).filter((p) => p.functionResponse).length);
  }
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

// ---- OpenAI Responses API (Codex) & Chat Completions API (Copilot, Grok, OpenCode)
const OPENAI_MODELS = [
  { id: 'grok-4.6', object: 'model', created: 1700000000, owned_by: 'xai', context_window: 500000, supports_reasoning_effort: true, reasoning_efforts: ['low', 'medium', 'high'] },
  { id: 'grok-4.5', object: 'model', created: 1700000000, owned_by: 'xai', context_window: 500000, supports_reasoning_effort: false },
];
const toolSpec = (tools, names) => {
  for (const name of names) {
    const t = (tools || []).find((x) => (x.function ? x.function.name : x.name) === name);
    if (t) {
      const fn = t.function || t;
      return { name, type: t.type, props: Object.keys((fn.parameters && fn.parameters.properties) || {}) };
    }
  }
  return null;
};
const pickKey = (props, candidates) => candidates.find((k) => props.includes(k)) || candidates[0];
const cleanUser = (t) => {
  const uq = t.match(/<user_query>\s*([\s\S]*?)\s*<\/user_query>/);
  const s = (uq ? uq[1] : t).replace(/<(?:system-reminder|current_datetime|environment_context|permissions|collaboration_mode|app-context|INSTRUCTIONS|user_instructions)[\s\S]*?<\/[a-zA-Z_-]+>/g, '').trim();
  return s;
};
const labDirOf = (body) => (JSON.stringify(body).match(/[^"\s\\]*\/lab\/g\d/g) || ['/tmp']).at(-1);

function responsesPlan(body) {
  const input = body.input || [];
  const dir = labDirOf(body);
  const asks = input.filter((m) => m.type === 'message' && m.role === 'user')
    .flatMap((m) => (typeof m.content === 'string' ? [m.content] : (m.content || []).filter((b) => b.type === 'input_text' || b.type === 'text').map((b) => b.text)))
    .map(cleanUser).filter((t) => t && !/^(#+ AGENTS|<|\[Request)/.test(t));
  const said = asks.at(-1) || '';
  const last = input.at(-1) || {};
  if (last.type === 'function_call_output' || last.type === 'custom_tool_call_output') {
    return [{ text: `Done. The tool said: ${String(last.output || '').slice(0, 160)}` }];
  }
  if (last.type === 'message' && Array.isArray(last.content) && last.content.some((b) => b.type === 'input_image')) {
    return [{ text: 'I can see the picture you sent.' }];
  }
  if (/^both/.test(said)) {
    const sh = toolSpec(body.tools, ['bash', 'run_terminal_command', 'shell', 'exec_command']);
    if (sh) {
      const k = pickKey(sh.props, ['command', 'cmd']);
      const desc = (d) => (sh.props.includes('description') ? { description: d } : {});
      return [{ text: 'Two at once.' }, { tool: sh.name, input: { [k]: 'echo one', ...desc('One') } }, { tool: sh.name, input: { [k]: 'echo two', ...desc('Two') } }];
    }
  }
  if (/^run /.test(said)) {
    const sh = toolSpec(body.tools, ['exec_command', 'shell_command', 'shell']) || { name: 'exec_command', props: ['cmd', 'workdir'] };
    const args = { [pickKey(sh.props, ['cmd', 'command'])]: said.slice(4) };
    if (sh.props.includes('workdir')) args.workdir = dir;
    return [{ text: 'I will run it.' }, { tool: sh.name, input: args }];
  }
  if (/^edit/.test(said)) {
    const patch = `*** Begin Patch\n*** Update File: ${dir}/calc.py\n@@\n def add(a, b):\n-${BEFORE}\n+${AFTER.split('\n').join('\n+')}\n*** End Patch\n`;
    const ap = toolSpec(body.tools, ['apply_patch']);
    return [{ text: 'I will add a check to it.' }, ap && ap.type === 'function' ? { tool: 'apply_patch', input: { input: patch } } : { customTool: 'apply_patch', input: patch }];
  }
  if (/^create/.test(said)) {
    const patch = `*** Begin Patch\n*** Add File: ${dir}/hello-${stamp()}.py\n+${REPORT.trimEnd().split('\n').join('\n+')}\n*** End Patch\n`;
    const ap = toolSpec(body.tools, ['apply_patch']);
    return [ap && ap.type === 'function' ? { tool: 'apply_patch', input: { input: patch } } : { customTool: 'apply_patch', input: patch }];
  }
  if (/^ask/.test(said)) {
    return [{ tool: 'request_user_input', input: { questions: [{ id: 'color', header: 'Color', question: QUESTION, options: [{ label: 'Blue', description: 'Matches the logo' }, { label: 'Green', description: 'Says go' }] }] } }];
  }
  return words(said, asks) || back(said);
}

async function responsesAnswer(body, res) {
  const parts = responsesPlan(body);
  if (parts[0].status) {
    res.writeHead(400, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ error: { message: 'the scripted model refused this', type: 'invalid_request_error', code: 'invalid_request_error' } }));
    return;
  }
  const rid = `resp_${Date.now()}${Math.floor(Math.random() * 1000)}`;
  const model = body.model || 'gpt-6.3-astra';
  const usage = { input_tokens: 120, input_tokens_details: { cached_tokens: 0 }, output_tokens: 40, output_tokens_details: { reasoning_tokens: 0 }, total_tokens: 160 };
  const output = [];
  res.writeHead(200, { 'content-type': 'text/event-stream' });
  const ev = (type, o) => res.write(`event: ${type}\ndata: ${JSON.stringify({ type, ...o })}\n\n`);
  ev('response.created', { response: { id: rid, object: 'response', status: 'in_progress', model, output: [] } });
  for (const [idx, p] of parts.entries()) {
    if (p.thinking) {
      const id = `rs_${rid}_${idx}`;
      ev('response.output_item.added', { output_index: idx, item: { id, type: 'reasoning', summary: [] } });
      ev('response.reasoning_summary_part.added', { item_id: id, output_index: idx, summary_index: 0, part: { type: 'summary_text', text: '' } });
      for (const w of p.thinking.match(/\S+\s*/g)) {
        ev('response.reasoning_summary_text.delta', { item_id: id, output_index: idx, summary_index: 0, delta: w });
        await sleep(5);
        if (res.destroyed) return;
      }
      ev('response.reasoning_summary_text.done', { item_id: id, output_index: idx, summary_index: 0, text: p.thinking });
      const item = { id, type: 'reasoning', summary: [{ type: 'summary_text', text: p.thinking }] };
      output.push(item);
      ev('response.output_item.done', { output_index: idx, item });
    } else if (p.tool) {
      const id = `fc_${rid}_${idx}`;
      const call_id = `call_${rid}_${idx}`;
      const args = JSON.stringify(p.input);
      ev('response.output_item.added', { output_index: idx, item: { id, type: 'function_call', call_id, name: p.tool, arguments: '', status: 'in_progress' } });
      ev('response.function_call_arguments.delta', { item_id: id, output_index: idx, delta: args });
      const item = { id, type: 'function_call', call_id, name: p.tool, arguments: args, status: 'completed' };
      output.push(item);
      ev('response.output_item.done', { output_index: idx, item });
    } else if (p.customTool) {
      const id = `ctc_${rid}_${idx}`;
      const call_id = `call_${rid}_${idx}`;
      ev('response.output_item.added', { output_index: idx, item: { id, type: 'custom_tool_call', call_id, name: p.customTool, input: '', status: 'in_progress' } });
      ev('response.custom_tool_call_input.delta', { item_id: id, output_index: idx, delta: p.input });
      const item = { id, type: 'custom_tool_call', call_id, name: p.customTool, input: p.input, status: 'completed' };
      output.push(item);
      ev('response.output_item.done', { output_index: idx, item });
    } else {
      const id = `msg_${rid}_${idx}`;
      ev('response.output_item.added', { output_index: idx, item: { id, type: 'message', role: 'assistant', status: 'in_progress', content: [] } });
      ev('response.content_part.added', { item_id: id, output_index: idx, content_index: 0, part: { type: 'output_text', text: '', annotations: [] } });
      for (const w of p.text.match(/\S+\s*/g)) {
        ev('response.output_text.delta', { item_id: id, output_index: idx, content_index: 0, delta: w });
        await sleep(p.slow ? 25 : 5);
        if (res.destroyed) return;
      }
      ev('response.output_text.done', { item_id: id, output_index: idx, content_index: 0, text: p.text });
      const item = { id, type: 'message', role: 'assistant', status: 'completed', content: [{ type: 'output_text', text: p.text, annotations: [] }] };
      output.push(item);
      ev('response.output_item.done', { output_index: idx, item });
    }
  }
  ev('response.completed', { response: { id: rid, object: 'response', status: 'completed', model, output, usage } });
  res.end();
}

function chatCompletionsPlan(body) {
  const msgs = body.messages || [];
  const last = msgs.at(-1) || {};
  const dir = labDirOf(body);
  const asks = msgs.filter((m) => m.role === 'user')
    .flatMap((m) => (typeof m.content === 'string' ? [m.content] : (m.content || []).filter((b) => b.type === 'text').map((b) => b.text)))
    .map(cleanUser).filter((t) => t && !/^(#+ |<|\[Request)/.test(t));
  const said = asks.at(-1) || '';
  if (!(body.tools || []).length) return [{ text: 'Scripted title' }];
  if (last.role === 'user' && /<subagent_result>|background subagent completed/.test(JSON.stringify(last.content))) {
    return [{ text: 'I heard that the helper finished.' }];
  }
  if (last.role === 'tool') {
    const prevAsst = msgs.findLast((m) => m.role === 'assistant' && m.tool_calls && m.tool_calls.length);
    const call = prevAsst && prevAsst.tool_calls.at(-1);
    const cname = call && call.function && call.function.name;
    if (/^edit/.test(said) && /^(view|read_file|read)$/.test(cname || '')) {
      const ed = toolSpec(body.tools, ['edit', 'search_replace', 'str_replace_editor']);
      if (ed) {
        const input = {
          [pickKey(ed.props, ['path', 'file_path', 'filePath'])]: `${dir}/calc.py`,
          [pickKey(ed.props, ['old_str', 'old_string', 'oldString'])]: BEFORE,
          [pickKey(ed.props, ['new_str', 'new_string', 'newString'])]: AFTER,
        };
        return [{ text: 'I will add a check to it.' }, { tool: ed.name, input }];
      }
    }
    if (/^plan/.test(said) && /^(write|write_file|create)$/.test(cname || '')) {
      const pl = toolSpec(body.tools, ['exit_plan_mode']);
      if (pl) return [{ tool: pl.name, input: {} }];
    }
    const content = typeof last.content === 'string' ? last.content : JSON.stringify(last.content);
    return [{ text: `Done. The tool said: ${content.slice(0, 160)}` }];
  }
  if (last.role === 'user' && Array.isArray(last.content) && last.content.some((b) => b.type === 'image_url' || b.type === 'image')) {
    return [{ text: 'I can see the picture you sent.' }];
  }
  if (/^sub: /.test(said)) {
    const sh = toolSpec(body.tools, ['bash', 'run_terminal_command', 'shell', 'exec_command']);
    if (sh) return [{ text: 'I am the helper.' }, { tool: sh.name, input: { [pickKey(sh.props, ['command', 'cmd'])]: 'echo from the helper' } }];
    return [{ text: 'The helper is done.' }];
  }
  if (/^both/.test(said)) {
    const sh = toolSpec(body.tools, ['bash', 'run_terminal_command', 'shell', 'exec_command']);
    if (sh) {
      const k = pickKey(sh.props, ['command', 'cmd']);
      const desc = (d) => (sh.props.includes('description') ? { description: d } : {});
      return [{ text: 'Two at once.' }, { tool: sh.name, input: { [k]: 'echo one', ...desc('One') } }, { tool: sh.name, input: { [k]: 'echo two', ...desc('Two') } }];
    }
  }
  if (/^run /.test(said)) {
    const sh = toolSpec(body.tools, ['bash', 'run_terminal_command', 'shell', 'exec_command']);
    if (sh) {
      const input = { [pickKey(sh.props, ['command', 'cmd'])]: said.slice(4) };
      if (sh.props.includes('description')) input.description = 'Run what was asked';
      return [{ text: 'I will run it.' }, { tool: sh.name, input }];
    }
  }
  if (/^edit/.test(said)) {
    const rd = toolSpec(body.tools, ['view', 'read_file', 'read']);
    if (rd) return [{ tool: rd.name, input: { [pickKey(rd.props, ['path', 'file_path', 'filePath'])]: `${dir}/calc.py` } }];
  }
  if (/^create/.test(said)) {
    const wr = toolSpec(body.tools, ['create', 'write', 'write_file']);
    if (wr) {
      const input = {
        [pickKey(wr.props, ['path', 'file_path', 'filePath'])]: `${dir}/hello-${stamp()}.py`,
        [pickKey(wr.props, ['file_text', 'content'])]: REPORT,
      };
      return [{ tool: wr.name, input }];
    }
  }
  if (/^ask/.test(said)) {
    const q = toolSpec(body.tools, ['ask_user', 'ask_user_question', 'question']);
    if (q && q.name === 'ask_user') {
      if (q.props.includes('requestedSchema')) {
        return [{ tool: 'ask_user', input: { message: QUESTION, requestedSchema: { type: 'object', properties: { color: { title: QUESTION, type: 'string', enum: ['Blue', 'Green'] }, color_other: { type: 'string' } }, required: ['color'] } } }];
      }
      return [{ tool: 'ask_user', input: { question: QUESTION, choices: ['Blue', 'Green'], allow_freeform: true } }];
    }
    if (q && q.name === 'question') {
      return [{ tool: q.name, input: { questions: [{ question: QUESTION, header: 'Color', multiple: false, options: [{ label: 'Blue', description: 'Matches the logo' }, { label: 'Green', description: 'Says go' }] }] } }];
    }
    if (q) {
      return [{ tool: q.name, input: { questions: [{ question: QUESTION, header: 'Color', multiSelect: false, options: [{ label: 'Blue', description: 'Matches the logo' }, { label: 'Green', description: 'Says go' }] }] } }];
    }
  }
  if (/^plan/.test(said)) {
    const pl = toolSpec(body.tools, ['exit_plan_mode']);
    const planPath = (JSON.stringify(body).match(/\/[^"\\\s]*\/plan\.md/) || [])[0];
    const wr = planPath && toolSpec(body.tools, ['write', 'write_file', 'create']);
    if (wr) {
      return [{ tool: wr.name, input: { [pickKey(wr.props, ['file_path', 'path', 'filePath'])]: planPath, [pickKey(wr.props, ['content', 'file_text'])]: '# The plan\n\n1. Read `calc.py`.\n2. Add a check.\n3. Run the tests.\n' } }];
    }
    if (pl) {
      const key = pickKey(pl.props, ['plan', 'planContent', 'plan_content']);
      return [{ tool: pl.name, input: { [key]: '# The plan\n\n1. Read `calc.py`.\n2. Add a check.\n3. Run the tests.' } }];
    }
  }
  if (/^helper/.test(said)) {
    const sp = toolSpec(body.tools, ['spawn_subagent', 'task']);
    if (sp) {
      const input = { [pickKey(sp.props, ['prompt', 'task', 'instructions'])]: 'sub: say hello' };
      if (sp.props.includes('description')) input.description = 'A helper';
      return [{ tool: sp.name, input }];
    }
  }
  return words(said, asks) || back(said);
}

async function chatCompletionsAnswer(body, res) {
  const parts = chatCompletionsPlan(body);
  if (parts[0].status) {
    res.writeHead(400, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ error: { message: 'the scripted model refused this', type: 'invalid_request_error' } }));
    return;
  }
  const id = `chatcmpl_${Date.now()}${Math.floor(Math.random() * 1000)}`;
  const model = body.model || 'scripted';
  const created = Math.floor(Date.now() / 1000);
  const usage = { prompt_tokens: 120, completion_tokens: 40, total_tokens: 160 };
  const tools = parts.filter((p) => p.tool);
  const finish = tools.length ? 'tool_calls' : 'stop';
  if (!body.stream) {
    const text = parts.filter((p) => p.text).map((p) => p.text).join('');
    const reasoning = parts.filter((p) => p.thinking).map((p) => p.thinking).join('');
    const message = {
      role: 'assistant', content: text || null, ...(reasoning ? { reasoning_content: reasoning } : {}),
      ...(tools.length ? { tool_calls: tools.map((p, i) => ({ id: `call_${id}_${i}`, type: 'function', function: { name: p.tool, arguments: JSON.stringify(p.input) } })) } : {}),
    };
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ id, object: 'chat.completion', created, model, choices: [{ index: 0, message, finish_reason: finish }], usage }));
    return;
  }
  res.writeHead(200, { 'content-type': 'text/event-stream' });
  const send = (delta, finish_reason = null, extra = {}) => {
    res.write(`data: ${JSON.stringify({ id, object: 'chat.completion.chunk', created, model, choices: delta ? [{ index: 0, delta, finish_reason }] : [], ...extra })}\n\n`);
  };
  send({ role: 'assistant', content: '' });
  let toolIdx = 0;
  for (const p of parts) {
    if (p.thinking) {
      for (const w of p.thinking.match(/\S+\s*/g)) { send({ reasoning_content: w }); await sleep(5); if (res.destroyed) return; }
    } else if (p.text) {
      for (const w of p.text.match(/\S+\s*/g)) { send({ content: w }); await sleep(p.slow ? 25 : 5); if (res.destroyed) return; }
    } else if (p.tool) {
      const idx = toolIdx++;
      send({ tool_calls: [{ index: idx, id: `call_${id}_${idx}`, type: 'function', function: { name: p.tool, arguments: JSON.stringify(p.input) } }] });
      await sleep(5);
      if (res.destroyed) return;
    }
  }
  send({}, finish, { usage });
  res.write('data: [DONE]\n\n');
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
const openai = await serve(process.argv[5], async (req, raw, res) => {
  if (/\/responses(\?|$)/.test(req.url)) { await responsesAnswer(JSON.parse(raw), res); return; }
  if (/\/chat\/completions(\?|$)/.test(req.url)) { await chatCompletionsAnswer(JSON.parse(raw), res); return; }
  if (/\/models(\?|$)/.test(req.url)) { res.writeHead(200, { 'content-type': 'application/json' }); res.end(JSON.stringify({ object: 'list', data: OPENAI_MODELS })); return; }
  res.writeHead(200, { 'content-type': 'application/json' });
  res.end('{}');
});
const file = path.join(process.argv[2], 'ports.json');
fs.writeFileSync(`${file}.tmp`, JSON.stringify({ claude, gemini, openai }));
fs.renameSync(`${file}.tmp`, file);
