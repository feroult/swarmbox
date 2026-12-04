// The small DOM helpers the Studio's pages share (Settings, the Previews and Usage pages): building an element and copying text.
// The terminal keeps its own copy for xterm's selection (app/terminal.js).

// el(tag, attrs, ...kids): an element with its attributes and children. In attrs, `class` sets the class, `text` the text, `style`
// (an object) the inline style, `on<event>` (a function) a listener (onClick and onclick alike); null, undefined and false leave an
// attribute out, anything else is set as a string. Kids are nodes or strings, arrays of them flattened; null, undefined, false and ''
// are left out.
export function el(tag, attrs = null, ...kids) {
  const node = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs || {})) {
    if (v === null || v === undefined || v === false) continue;
    if (k === 'class') node.className = v;
    else if (k === 'text') node.textContent = String(v);
    else if (k === 'style' && typeof v === 'object') Object.assign(node.style, v);
    else if (k.startsWith('on') && typeof v === 'function') node.addEventListener(k.slice(2).toLowerCase(), v);
    else node.setAttribute(k, String(v));
  }
  for (const c of kids.flat(Infinity)) if (c !== null && c !== undefined && c !== false && c !== '') node.append(c);
  return node;
}

// Copy text to the clipboard: the Clipboard API, else (a page outside a secure context, a refused permission) a hidden textarea
// and execCommand('copy'). Whether it worked.
export async function copyText(text) {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch (_) {
    const ta = document.createElement('textarea');
    ta.value = text;
    ta.style.position = 'fixed';
    ta.style.opacity = '0';
    document.body.append(ta);
    ta.select();
    let ok = false;
    try { ok = document.execCommand('copy'); } catch (_e) {}
    ta.remove();
    return ok;
  }
}
