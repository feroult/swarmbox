// A disclosure's glyph says what its aria-expanded says, and nothing else sets it: ▸ closed, ▾ open. A button that opens something holds a
// .disc-glyph span (from glyph()), and every change of its state goes through setExpanded(), so the two can never disagree.
export function glyph(open, cls = '') {
  const g = document.createElement('span');
  g.className = `disc-glyph${cls ? ` ${cls}` : ''}`;
  g.setAttribute('aria-hidden', 'true');
  g.textContent = open ? '▾' : '▸';
  return g;
}

export function setExpanded(btn, open) {
  btn.setAttribute('aria-expanded', String(Boolean(open)));
  const g = btn.querySelector('.disc-glyph');
  if (g) g.textContent = open ? '▾' : '▸';
}
