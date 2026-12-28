// What the bridge reads on Claude Code's screen (plain text, from `swarmbox-tabs screen`). Three things only: the words being written
// (the transcript has them when the block is complete), an open dialog, and a draft somebody left in the input box.
const RULE = /^─{6}/;
const rows = (text) => String(text || '').replace(/\u00a0/g, ' ').split('\n');

// draft(text) -> what is typed in the input box and not sent, '' when it is empty or not there
export function draft(text) {
  const rs = rows(text);
  const rules = rs.flatMap((r, i) => (RULE.test(r) ? [i] : []));
  if (rules.length < 2) return '';
  return rs.slice(rules.at(-2) + 1, rules.at(-1)).map((r) => r.replace(/^❯/, '').trim()).join('\n').trim();
}

// writing(text) -> the last block of words the agent is writing now, or ''. A tool call's block has the same bullet: it is told by its
// `Name(` head or its ⎿ result.
export function writing(text) {
  const rs = rows(text);
  const rules = rs.flatMap((r, i) => (RULE.test(r) ? [i] : []));
  const end = rules.length >= 2 ? rules.at(-2) : rs.length;
  let start = -1;
  for (let i = end - 1; i >= 0; i -= 1) {
    if (/^❯ /.test(rs[i])) return '';
    if (/^[●⏺] /.test(rs[i])) { start = i; break; }
  }
  if (start < 0) return '';
  const out = [rs[start].slice(2)];
  for (let i = start + 1; i < end; i += 1) {
    if (/^\S/.test(rs[i])) break; // the spinner line, or the next thing
    out.push(rs[i].replace(/^ {2}/, ''));
  }
  const s = out.join('\n').trimEnd();
  if (/^\w[\w -]*\(/.test(s) || /^\s*⎿/m.test(s) || /^(Running|Reading|Searching|Listing|Read|Searched|Update|Write|Ran)\b.*(…|file|pattern|command|\()/.test(s)) return '';
  return join(s);
}

// lines the terminal wrapped, joined again; lists, headings, tables and code keep theirs
function join(s) {
  const ls = s.split('\n');
  const long = Math.max(...ls.map((l) => l.length)) * 0.75;
  let out = '';
  ls.forEach((l, i) => {
    const prev = ls[i - 1];
    if (i === 0) out = l;
    else if (prev.length >= long && l.trim() && !/^\s*([-*•│├┌└]|\d+\.|\s{4})/.test(l)) out += ` ${l.trim()}`;
    else out += `\n${l}`;
  });
  return out;
}

// dialog(text) -> { title, body, options: [{ key, label, about }] } of the numbered dialog at the bottom of the screen, or null
export function dialog(text) {
  const rs = rows(text).filter((r) => r.trim());
  const opt = /^[\s│]*(?:❯\s*)?(\d+)\.\s+(.*?)[\s│]*$/;
  let end = rs.length - 1;
  while (end >= 0 && !opt.test(rs[end])) end -= 1;
  if (end < 0 || rs.length - end > 7) return null;
  let start = end;
  const options = [];
  let about = [];
  for (let i = end; i >= 0; i -= 1) {
    const m = rs[i].match(opt);
    if (m) {
      options.unshift({ key: m[1], label: m[2].replace(/^\[.\]\s*/, ''), about: about.join(' ') });
      about = [];
      start = i;
      if (m[1] === '1') break;
    } else if (/^\s{4,}\S/.test(rs[i])) about.unshift(rs[i].trim());
    else if (!/^[─╌]/.test(rs[i])) return null;
  }
  if (options[0]?.key !== '1' || options.length < 2) return null;
  const body = [];
  for (let i = start - 1; i >= 0 && body.length < 30; i -= 1) {
    if (RULE.test(rs[i])) break;
    body.unshift(/^[╌]/.test(rs[i]) ? '' : rs[i].replace(/[│]/g, '').trimEnd());
  }
  const words = body.map((l) => l.trim()).filter(Boolean);
  return { title: words[0] || 'Waiting for you', body: words.slice(1).join('\n'), options };
}

// tailOf(text) -> the last things on the screen, for a dialog this file does not know
export function tailOf(text) {
  const rs = rows(text).filter((r) => r.trim());
  const from = rs.findLastIndex((r) => RULE.test(r));
  return rs.slice(Math.max(from + 1, rs.length - 14)).map((r) => r.trim()).join('\n');
}
