/** The Markdown an agent writes, in the pieces a telephone draws. What is not closed yet (it is still being written) is text. */
export type Span = { text: string; bold?: boolean; italic?: boolean; code?: boolean; strike?: boolean; href?: string };
export type Block =
  | { type: 'text'; spans: Span[] }
  | { type: 'heading'; level: number; spans: Span[] }
  | { type: 'item'; depth: number; mark: string; spans: Span[] }
  | { type: 'quote'; blocks: Block[] }
  | { type: 'code'; language: string; text: string }
  | { type: 'table'; head: Span[][]; rows: Span[][][] }
  | { type: 'rule' };

const INLINE = /(`+)([\s\S]*?[^`])\1(?!`)|\*\*([\s\S]+?)\*\*|__([\s\S]+?)__|\*([^\s*][^*]*?)\*|(?<![\w])_([^\s_][^_]*?)_(?![\w])|~~([\s\S]+?)~~|!?\[([^\]]*)\]\(<?([^)\s>]+)>?(?:\s+"[^"]*")?\)|(https?:\/\/(?:[^\s<>()]|\([^\s<>()]*\))+(?<![.,;:!?'"*_]))/;

export function spans(text: string, style: Omit<Span, 'text'> = {}): Span[] {
  const out: Span[] = [];
  let rest = text;
  const plain = (s: string) => { if (s) out.push({ text: s.replace(/\\([\\`*_{}[\]()#+\-.!~|>])/g, '$1'), ...style }); };
  for (let m = INLINE.exec(rest); m; m = INLINE.exec(rest)) {
    if (m.index && rest[m.index - 1] === '\\') { plain(rest.slice(0, m.index + 1)); rest = rest.slice(m.index + 1); continue; }
    plain(rest.slice(0, m.index));
    if (m[2] !== undefined) out.push({ text: m[2].trim() || m[2], ...style, code: true });
    else if (m[3] ?? m[4]) out.push(...spans((m[3] ?? m[4])!, { ...style, bold: true }));
    else if (m[5] ?? m[6]) out.push(...spans((m[5] ?? m[6])!, { ...style, italic: true }));
    else if (m[7]) out.push(...spans(m[7], { ...style, strike: true }));
    else if (m[9]) out.push(...spans(m[8] || m[9], { ...style, href: m[9] }));
    else if (m[10]) out.push({ text: m[10], ...style, href: m[10] });
    rest = rest.slice(m.index + m[0].length);
  }
  plain(rest);
  return out;
}

const cells = (line: string): string[] => line.trim().replace(/^\||\|$/g, '').split(/(?<!\\)\|/).map((c) => c.trim());
const FENCE = /^(\s*)(`{3,}|~{3,})\s*([^`\s]*)/;
const ITEM = /^(\s*)([-*+]|\d{1,9}[.)])\s+(?:\[([ xX])\]\s+)?(.*)$/;

export function blocks(text: string): Block[] {
  const lines = text.replace(/\r\n?/g, '\n').split('\n');
  const out: Block[] = [];
  let run: string[] = [];
  const flush = () => { if (run.length) out.push({ type: 'text', spans: spans(run.join('\n')) }); run = []; };
  for (let i = 0; i < lines.length; i += 1) {
    const line = lines[i]!;
    const fence = FENCE.exec(line);
    if (fence) {
      flush();
      const body: string[] = [];
      const end = new RegExp(`^\\s*${fence[2]![0]}{${fence[2]!.length},}\\s*$`);
      for (i += 1; i < lines.length && !end.test(lines[i]!); i += 1) body.push(lines[i]!.startsWith(fence[1]!) ? lines[i]!.slice(fence[1]!.length) : lines[i]!);
      out.push({ type: 'code', language: fence[3] ?? '', text: body.join('\n') });
      continue;
    }
    const heading = /^(#{1,6})\s+(.*?)\s*#*$/.exec(line);
    if (heading) { flush(); out.push({ type: 'heading', level: heading[1]!.length, spans: spans(heading[2]!) }); continue; }
    if (/^\s*([-*_])(\s*\1){2,}\s*$/.test(line)) { flush(); out.push({ type: 'rule' }); continue; }
    if (/^\s*>/.test(line)) {
      flush();
      const body: string[] = [];
      for (; i < lines.length && /^\s*>/.test(lines[i]!); i += 1) body.push(lines[i]!.replace(/^\s*> ?/, ''));
      i -= 1;
      out.push({ type: 'quote', blocks: blocks(body.join('\n')) });
      continue;
    }
    if (line.includes('|') && /^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?\s*$/.test(lines[i + 1] ?? '') && (lines[i + 1] ?? '').includes('-')) {
      flush();
      const head = cells(line).map((c) => spans(c));
      const rows: Span[][][] = [];
      for (i += 2; i < lines.length && lines[i]!.includes('|'); i += 1) rows.push(cells(lines[i]!).map((c) => spans(c)));
      i -= 1;
      out.push({ type: 'table', head, rows });
      continue;
    }
    const item = ITEM.exec(line);
    if (item) {
      flush();
      let words = item[4]!;
      const indent = item[1]!.length;
      while (i + 1 < lines.length && lines[i + 1]!.trim() && !ITEM.test(lines[i + 1]!) && !FENCE.test(lines[i + 1]!) && /^\s{2,}/.test(lines[i + 1]!)) { i += 1; words += `\n${lines[i]!.trim()}`; }
      const mark = item[3] !== undefined ? (item[3] === ' ' ? '☐' : '☑') : /\d/.test(item[2]!) ? item[2]!.replace(')', '.') : '•';
      out.push({ type: 'item', depth: Math.min(4, Math.floor(indent / 2)), mark, spans: spans(words) });
      continue;
    }
    if (!line.trim()) { flush(); continue; }
    run.push(line);
  }
  flush();
  return out;
}

/** The words alone, on one line: for a list. */
export const plain = (text: string): string => text.replace(/!?\[([^\]]*)\]\([^)\s]*\)/g, '$1').replace(/```\w*/g, ' ').replace(/(\*\*|__|`|~~)/g, '').replace(/(^|\s)[*_]([^*_\s][^*_]*)[*_](?=\W|$)/g, '$1$2').replace(/^\s*(#+|[-*>])\s+/gm, '').replace(/\s+/g, ' ').trim();
