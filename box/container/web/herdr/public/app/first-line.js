// The first line of an agent's answer as plain words, for a card's one line: its Markdown marks are taken off, and a line that
// is only a mark (a fence, a rule) is passed over. Pure, so tests run it in Node.
export function firstLine(text) {
  for (const raw of String(text || '').split('\n')) {
    if (/^\s*(?:```|~~~|(?:[-*_]\s*){3,}$)/.test(raw)) continue;
    const line = raw
      .replace(/^\s*(?:>\s*)*(?:#{1,6}\s+|[-*+]\s+(?:\[[ xX]\]\s+)?)?/, '')
      .replace(/!?\[([^\]]+)\]\([^)]*\)/g, '$1')
      .replace(/\*\*([^*]+)\*\*/g, '$1')
      .replace(/(?<!\w)__([^_]+)__(?!\w)/g, '$1')
      .replace(/`([^`]+)`/g, '$1')
      .trim();
    if (line) return line;
  }
  return '';
}
