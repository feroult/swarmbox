// A model with a script, behind the API of OpenAI that OpenCode takes for a server of one's own (LOCAL_LLM_URL): the agent is the real one, its answers do not
// depend on what a free model has left for today. It knows what the end-to-end tests ask, and remembers only what the conversation holds.
//   node tests/support/scripted_model.mjs PORT

import http from 'node:http';

const wordsOf = (c) => (typeof c === 'string' ? c : (c || []).map((p) => p.text || '').join('\n'));
const some = (n, about) => Array.from({ length: n }, (_, i) => (i % 12 === 11 ? `${about}.` : about)).join(' ');
const FRUIT = /favourite fruit is the (\w+)/i;

/** { text, ms between two words } or { run: a command }. */
function answer(messages) {
  const last = messages.at(-1);
  if (last.role === 'tool') return { text: 'Done.' };
  const asked = wordsOf(last.content);
  const of = (re) => asked.match(re);
  const run = of(/Run this shell command, then say done: (.+)/);
  if (run) return { run: run[1].trim() };
  if (of(/Write the word (\w+) in capital/i)) return { text: of(/Write the word (\w+) in capital/i)[1].toUpperCase() };
  if (of(/Say ok/i)) return { text: 'ok' };
  if (of(/Say only: (.+)/)) return { text: of(/Say only: (.+)/)[1] };
  if (of(/favourite fruit/i)) {
    const fruit = messages.map((m) => wordsOf(m.content).match(FRUIT)).find(Boolean);
    if (!fruit) return { text: 'You did not tell me.' };
    return { text: of(/capital/i) ? fruit[1].toUpperCase() : `Your favourite fruit is the ${fruit[1]}.` };
  }
  if (of(/Count from 1 to (\d+)/)) return { text: Array.from({ length: Number(of(/Count from 1 to (\d+)/)[1]) }, (_, i) => i + 1).join('\n') };
  const long = of(/(\d+) words about (?:a )?(\w+)/);
  if (long) return { text: `${some(Number(long[1]), long[2])}${of(/New Zealand/) ? ' Kiwi.' : ''}`, ms: 25 };
  if (of(/letters MAN/)) return { text: 'Mango' };
  if (of(/letters PAP/)) return { text: 'Papaya' };
  const capital = Object.entries({ France: 'Paris', Italy: 'Rome', Portugal: 'Lisbon' }).find(([land]) => asked.includes(land));
  if (capital) return { text: capital[1] };
  if (of(/6 times 7/)) return { text: '42' };
  return { text: 'ok' };
}

const server = http.createServer(async (req, res) => {
  let body = '';
  for await (const part of req) body += part;
  if (!req.url.endsWith('/chat/completions')) { res.setHeader('content-type', 'application/json'); res.end(JSON.stringify({ object: 'list', data: [{ id: 'scripted', object: 'model' }] })); return; }
  const o = JSON.parse(body);
  const a = answer(o.messages);
  const shell = (o.tools || []).map((t) => t.function).find((f) => f.parameters?.properties?.command);
  const call = a.run && shell && [{ index: 0, id: `call_${o.messages.length}`, type: 'function', function: { name: shell.name, arguments: JSON.stringify({ command: a.run, description: 'What was asked' }) } }];
  const usage = { prompt_tokens: 10, completion_tokens: 10, total_tokens: 20 };
  const base = { id: 'c1', created: 1, model: 'scripted' };
  if (!o.stream) {
    res.setHeader('content-type', 'application/json');
    res.end(JSON.stringify({ ...base, object: 'chat.completion', choices: [{ index: 0, message: { role: 'assistant', content: a.text || '', ...(call ? { tool_calls: call } : {}) }, finish_reason: call ? 'tool_calls' : 'stop' }], usage }));
    return;
  }
  res.writeHead(200, { 'content-type': 'text/event-stream' });
  const send = (delta, end = null) => res.write(`data: ${JSON.stringify({ ...base, object: 'chat.completion.chunk', choices: [{ index: 0, delta, finish_reason: end }], ...(end ? { usage } : {}) })}\n\n`);
  send({ role: 'assistant', content: '' });
  if (call) send({ tool_calls: call });
  else for (const w of a.text.split(/(?<=\s)/)) {
    if (res.destroyed) return;
    send({ content: w });
    if (a.ms) await new Promise((ok) => { setTimeout(ok, a.ms); });
  }
  send({}, call ? 'tool_calls' : 'stop');
  res.end('data: [DONE]\n\n');
});
server.listen(Number(process.argv[2]), '127.0.0.1');
