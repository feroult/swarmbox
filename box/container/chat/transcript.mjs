// A conversation as plain text, for what reads a tab's screen (swarmbox session screen, the Sysop, its summaries): what was asked, what was
// answered, one line per tool with a little of its output, and the request that waits for the person, with its options numbered.
const OUTPUT_LINES = 12;

const clip = (text, n) => {
  const lines = String(text || '').replace(/\s+$/, '').split('\n');
  return lines.length > n ? [...lines.slice(0, n), `... (${lines.length - n} more lines)`] : lines;
};
const indent = (lines) => lines.map((l) => `    ${l}`);

export function diffText(diffs) {
  return (diffs || []).flatMap((d) => [d.path, ...d.hunks.flatMap((h) => h.lines)]);
}

export function itemText(it) {
  switch (it.type) {
    case 'user': return [`> ${it.text || ''}${it.images ? ` [${it.images.length} picture(s)]` : ''}`.replace(/\n/g, '\n  ')];
    case 'text': return [it.text || ''];
    case 'thought': return [];
    case 'plan': return (it.steps || []).map((s) => `[${s.status === 'completed' ? 'x' : s.status === 'in_progress' ? '~' : ' '}] ${s.text}`);
    case 'notice': return [`-- ${it.text}`];
    case 'tool': {
      const out = [`* ${it.name}: ${it.title || ''} (${it.status})`];
      if (it.answers) out.push(...indent(Object.entries(it.answers).map(([q, a]) => `${q} ${a}`)));
      else if (it.diffs) out.push(...indent(clip(diffText(it.diffs).join('\n'), OUTPUT_LINES)));
      else if (it.output) out.push(...indent(clip(it.output, OUTPUT_LINES)));
      return out;
    }
    default: return it.text ? [it.text] : [];
  }
}

// The choices of an ask, numbered from 1 in the order they are given: `answer` takes the number or the words.
export function choicesOf(ask) {
  return ask.kind === 'question' ? (ask.questions.length === 1 ? ask.questions[0].options : []) : ask.options;
}

export function askText(ask) {
  const out = [];
  if (ask.kind === 'question') {
    for (const [i, q] of ask.questions.entries()) {
      out.push(`${ask.questions.length > 1 ? `${i + 1}/${ask.questions.length} ` : ''}${q.text}${q.multi ? ' (more than one may be chosen)' : ''}`);
      q.options.forEach((o, k) => out.push(`  ${k + 1}. ${o.label}${o.about ? ` - ${o.about}` : ''}`));
      if (q.free) out.push('  or an answer in your own words');
    }
    return out;
  }
  if (ask.kind === 'plan') out.push('Do you approve this plan?', ...clip(ask.text, 60));
  else {
    out.push(`Do you allow ${ask.name}: ${ask.title}?`);
    if (ask.command) out.push(...indent(clip(ask.command, 40)));
    if (ask.diffs) out.push(...indent(clip(diffText(ask.diffs).join('\n'), 60)));
  }
  ask.options.forEach((o, k) => out.push(`  ${k + 1}. ${o.label}`));
  return out;
}

export function transcript(S, lines = 0) {
  const out = [];
  for (const it of S.items) {
    if (it.parent) continue; // a helper's own steps
    const text = itemText(it);
    if (text.length) out.push(...text.join('\n').split('\n'), '');
  }
  for (const w of S.wants.values()) out.push(`> ${w.text} (waiting to be sent)`, '');
  for (const a of S.asks.values()) out.push('[waiting for the user]', ...askText(a), '');
  if (S.info.turn && !S.asks.size) out.push('[working]');
  while (out.length && !out[out.length - 1]) out.pop();
  return (lines ? out.slice(-lines) : out).join('\n');
}
