// What T3 Code asks an agent to write for T3 itself, in a session of no thread: the name of a branch, a commit message. The box writes those from what T3
// gives, at once and with no model. The rest T3 does without, as it does with no agent for it: a title comes from the box, which names its sessions.
const WORDS = 6;
const LONGEST = 40;

const between = (text, head, ...ends) => {
  const at = text.indexOf(`\n\n${head}\n`);
  if (at < 0) return '';
  const rest = text.slice(at + head.length + 3);
  return rest.slice(0, Math.min(rest.length, ...ends.map((e) => rest.indexOf(`\n\n${e}`)).filter((i) => i >= 0))).trim();
};

/** The first words of a message as a part of the name of a branch. */
export function branchOf(message) {
  const words = message.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase().match(/[a-z0-9]+/g) || [];
  let name = '';
  for (const w of words.slice(0, WORDS)) { if (name.length + w.length >= LONGEST) break; name += `${name && '-'}${w}`; }
  return name || 'new-work';
}

const pathIn = (line) => line.trim().split('\t').at(-1).trim();
function subject(summary) {
  const files = summary.split('\n').filter((l) => l.trim()).map(pathIn);
  const [first] = files;
  return first ? `Update ${first.length > LONGEST ? first.split('/').at(-1).slice(0, LONGEST) : first}${files.length > 1 ? ` and ${files.length - 1} more` : ''}` : 'Update the files';
}

/** The answer to one of these prompts; null for what the box does not write. */
export function written(prompt) {
  if (/^You generate concise git branch names\./.test(prompt)) {
    const branch = branchOf(between(prompt, 'User message:', 'Attachment metadata:', 'Additional instructions:'));
    return JSON.stringify({ branch: /^- Return the complete branch name/m.test(prompt) ? `sb/${branch}` : branch });
  }
  if (/^You write concise git commit messages\./.test(prompt)) {
    const text = subject(between(prompt, 'Staged files:', 'Staged patch:'));
    return JSON.stringify({ subject: text, body: '', branch: branchOf(text) });
  }
  return null;
}
