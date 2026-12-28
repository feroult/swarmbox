// A scripted stand-in for the Gemini API (127.0.0.1:8198), so a real Antigravity CLI runs with no login and always the same way.
// GOOGLE_GEMINI_BASE_URL points agy here. The last user request picks the answer; see plan().
import http from 'node:http';
import fs from 'node:fs';

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const DUMP = process.env.DUMP;
export const STORY = Array.from({ length: 12 }, (_, i) => `${i + 1}. **Step ${i + 1}.** Read the code before changing it, then write the test that fails today.`).join('\n');

function plan(body) {
  const turns = body.contents || [];
  const last = turns.at(-1);
  const answered = (last?.parts || []).filter((p) => p.functionResponse);
  const asks = turns.flatMap((t) => (t.role === 'user' || !t.role ? (t.parts || []).map((p) => p.text || '') : [])).flatMap((t) => [...t.matchAll(/<USER_REQUEST>\n?([\s\S]*?)\n?<\/USER_REQUEST>/g)].map((m) => m[1].trim()));
  const said = asks.at(-1) || '';
  const dir = JSON.stringify(body).match(/\/home\/agent\/projects\/[\w-]+/)?.[0] || process.env.LAB;
  const has = (n) => (body.tools || []).some((t) => (t.functionDeclarations || []).some((f) => f.name === n));
  const pic = JSON.stringify(last || {}).includes('inlineData');
  if (!(body.tools || []).length) return [{ text: 'Scripted title' }];
  if (answered.length) {
    const r = JSON.stringify(answered.at(-1).functionResponse.response).slice(0, 160);
    if (/^edit/.test(said) && answered.at(-1).functionResponse.name === 'read_file') return [{ text: 'I will add a check to it.' }, { call: 'edit_file', args: { Path: `${dir}/calc.py`, Target: '    return a + b', Replacement: '    if a is None:\n        raise ValueError("a number, please")\n    return a + b' } }];
    return [{ text: `Done. The tool said: ${r}` }];
  }
  if (pic) return [{ text: 'I can see the picture you sent.' }];
  if (/^story/.test(said)) return [{ text: STORY, slow: true }];
  if (/^think/.test(said)) return [{ thought: 'First I look at what was asked, then I answer.' }, { text: 'I thought about it.' }];
  if (/^run /.test(said)) return [{ text: 'I will run it.' }, { call: 'run_command', args: { CommandLine: said.slice(4), WaitMsBeforeAsync: 5000, toolSummary: 'Run command' } }];
  if (/^edit/.test(said)) return [{ call: 'read_file', args: { Path: `${dir}/calc.py` } }];
  if (/^create/.test(said)) return [{ call: 'write_file', args: { Path: `${dir}/hello-${Date.now() % 100000}.py`, Content: 'def hello():\n    print("hello")\n' } }];
  if (/^ask/.test(said) && has('ask_question')) return [{ call: 'ask_question', args: { questions: [{ question: 'Which color should the button have?', options: ['Blue', 'Green'], is_multi_select: false }] } }];
  if (/^fail/.test(said)) return [{ status: 500 }];
  if (/^recall/.test(said)) return [{ text: `You asked before: ${asks.slice(0, -1).join(' | ')}` }];
  return [{ text: `You said: ${said.slice(0, 200)}` }];
}

http.createServer(async (req, res) => {
  let raw = '';
  for await (const c of req) raw += c;
  if (DUMP) fs.appendFileSync(DUMP, `${req.method} ${req.url} ${raw}\n`);
  if (!/enerateContent/.test(req.url)) { res.writeHead(200, { 'content-type': 'application/json' }); res.end(/countTokens/.test(req.url) ? '{"totalTokens":10}' : '{"models":[]}'); return; }
  const parts = plan(JSON.parse(raw));
  if (parts[0].status) { res.writeHead(400, { 'content-type': 'application/json' }); res.end(JSON.stringify({ error: { code: 400, message: 'the scripted model refused this', status: 'INVALID_ARGUMENT' } })); return; }
  const usageMetadata = { promptTokenCount: 120, candidatesTokenCount: 40, totalTokenCount: 160 };
  const chunk = (p, end) => ({ candidates: [{ content: { role: 'model', parts: [p] }, index: 0, ...(end ? { finishReason: 'STOP' } : {}) }], usageMetadata, modelVersion: 'scripted' });
  const out = [];
  for (const p of parts) {
    if (p.call) out.push([{ functionCall: { name: p.call, args: p.args }, thoughtSignature: 'c2ln' }, 10]);
    else for (const w of (p.text ?? p.thought).match(/\S+\s*/g)) out.push([{ text: w, ...(p.thought ? { thought: true } : {}) }, p.slow ? 25 : 8]);
  }
  if (!/stream/.test(req.url)) { res.writeHead(200, { 'content-type': 'application/json' }); res.end(JSON.stringify({ candidates: [{ content: { role: 'model', parts: out.map((o) => o[0]) }, finishReason: 'STOP', index: 0 }], usageMetadata })); return; }
  res.writeHead(200, { 'content-type': 'text/event-stream' });
  for (const [i, [p, ms]] of out.entries()) { res.write(`data: ${JSON.stringify(chunk(p, i === out.length - 1))}\r\n\r\n`); await sleep(ms); if (res.destroyed) return; }
  res.end();
}).listen(8198, '127.0.0.1');
