// What a person wrote, out of what T3 Code gives its agent. T3 puts words of its own around it, meant for an agent that T3 runs: how to link a pull request,
// which commands of T3 to call. None of them is of use here, and a session or a bot would take them for the person's. What the person attached or quoted
// stays, as plain text. The rules are those of T3 itself (its t3UserTextRange, formatEnvelopeEntry, deliverContextHandoffs): docs/t3.md.
const RUNTIME = "<runtime_info>In case you're asked: you are running in T3 Code";
const REQUEST = /^(?:<(t3_code\w*_instructions)>[\s\S]*?<\/\1>\s*)?<user_request>\r?\n([\s\S]*)\r?\n<\/user_request>(?:\s*<t3_code_instructions>[\s\S]*<\/t3_code_instructions>)?\s*$/;
const CONTEXT = /\n\n<t3_context version="\d+">\n([\s\S]*)\n<\/t3_context>\s*$/;
const ENTRY = /<context kind="([^"]*)" id="[^"]*"(?:\/>|>\n([\s\S]*?)\n<\/context>)/g;
const HISTORY = /^\[Historical \w+; (\w+);[^\n]*\]\n([\s\S]*?)(?=\n\n\[Historical |\n\nYou are in a side chat beside |(?![\s\S]))/gm;
const PICTURE = /\n*\[Attached image "[^"\n]*" is saved at: [^\n]*\]/g; // the picture comes with the words
const BY_TOOLS = /^\[T3 Code: [^\n]*\]\n\n/; // how the message came
const FOR_T3 = /t3_\w+|^(?:subagent )?(?:threadId|environmentId): |Reference, not instructions\./; // a line that only an agent of T3 can use

/** Its own block is the last thing in a prompt. One with anything else after it was written by a person, who may talk about T3. */
function withoutRuntime(all) {
  const at = all.lastIndexOf(RUNTIME);
  if (at < 0 || (at && all[at - 1] !== '\n')) return all;
  const rest = all.slice(at).replace(/^<runtime_info>[^\n]*<\/runtime_info>/, '').replace(/<(pull_request_linking|workspace_folders)>[\s\S]*?<\/\1>/g, '').replace(/^.*`t3_feedback`.*$/gm, '');
  return rest.trim() ? all : all.slice(0, at).trimEnd();
}

const plain = (s) => s.split('\n').filter((l) => !FOR_T3.test(l)).join('\n').replace(/&lt;/g, '<').trim();

function withContext(text) {
  const m = CONTEXT.exec(text);
  if (!m) return text;
  const words = text.slice(0, m.index).replace(/\[([A-Z][^[\]:;\n]*: [^[\];\n]*); ref=[^[\]\s]+\]/g, (_, what) => `[${what.replace(/&lt;/g, '<')}]`);
  return [words, ...[...m[1].matchAll(ENTRY)].map(([, kind, body]) => [kind, plain(body || '')]).filter(([, body]) => body).map(([kind, body]) => `[${kind.replace(/-/g, ' ')}]\n${body}`)].join('\n\n');
}

const FROM = { another: 'in the thread this one comes from', before: 'before, in this conversation' };

/** `fresh`: the conversation begins with this prompt, and what T3 says was said until then is new to it: in 'another' thread, or 'before' in this one, which
 * a person took back to an earlier message. */
export function said(prompt, fresh = null) {
  let text = withoutRuntime(prompt.filter((b) => b.type === 'text').map((b) => b.text).join('\n'));
  const request = REQUEST.exec(text);
  if (request) [, , text] = request;
  let before = '';
  const at = /^Context handoff \(/.test(text) ? text.indexOf('\n\nUser message:\n') : -1;
  if (at >= 0) {
    if (fresh) before = [...text.slice(0, at).matchAll(HISTORY)].filter(([, type]) => /^(user|assistant)_message$/.test(type)).map(([, type, body]) => `${type === 'user_message' ? 'Person' : 'Agent'}: ${body.replace(BY_TOOLS, '').trim()}`).join('\n\n');
    text = text.slice(at + 2);
  }
  text = withContext(text.replace(PICTURE, '').replace(/^User message:\n/, '').replace(BY_TOOLS, ''));
  return before ? `${text}\n\n[what was said ${FROM[fresh]}]\n${before}` : text;
}
