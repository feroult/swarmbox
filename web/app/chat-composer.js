// The composer of a chat (box/docs/chat-mode.md, "The page"): what the person writes, with `/` for the agent's commands and `@` for files,
// pictures, and the agent's settings: the model with its effort in the box, and under it where the agent works and what it may do.
//   - what is typed is kept in the browser at each key, per chat, and comes back after a reload; pictures only while the page is open;
//   - a message leaves the box at once and shows in the conversation; one the box refused comes back into it, with the reason;
//   - while the agent works a message waits its turn: the engine keeps it, not the page.
import { el } from './dom.js';
import { t, has } from './i18n.js';
import { ICO_BRANCH_SVG, ICO_FOLDER_SVG, ICO_SEARCH_SVG } from './icons.js';
import { scrollWithin } from './ui-chrome.js';
import { askedMenu, matchCommands, stepHistory } from './chat-model.js';

const DRAFT = 'swarmbox-chat-draft:';
const MAX_SIDE = 2000;            // pixels of a picture's longer side: more is only slower to send
const MAX_PICTURES = 10;
const CTX_COLORS = [
  'var(--info, #89b4fa)',
  'var(--accent, #cba6f7)',
  'var(--warn, #f9e2af)',
  'var(--ok, #7ee09b)',
  'var(--error, #f57c96)',
  'var(--accent-bright, #e5c8ff)',
];
const svg = (d, size = 16) => `<svg viewBox="0 0 16 16" width="${size}" height="${size}" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
const ICO = {
  attach: svg('<path d="M13.4 7.4l-5.6 5.6a3.4 3.4 0 0 1-4.8-4.8l5.9-5.9a2.2 2.2 0 0 1 3.2 3.2L6.3 11.3a1.1 1.1 0 0 1-1.6-1.6l5-5"/>'), send: svg('<path d="M8 13V3.3M3.8 7.3L8 3l4.2 4.3"/>'),
  stop: '<svg viewBox="0 0 16 16" width="14" height="14" fill="currentColor" aria-hidden="true"><rect x="3.5" y="3.5" width="9" height="9" rx="2"/></svg>',
  chev: svg('<path d="M4.5 6.3L8 9.7l3.5-3.4"/>', 11), close: svg('<path d="M4.5 4.5l7 7M11.5 4.5l-7 7"/>', 12),
  file: svg('<path d="M4 1.8h5.2L12.5 5v9.2H4z"/><path d="M9 2v3.2h3.4"/>', 13),
  expand: svg('<path d="M9.5 2.5h4v4M6.5 13.5h-4v-4M13.5 2.5L9 7M2.5 13.5L7 9"/>', 13),
  collapse: svg('<path d="M9.5 6.5h4M9.5 6.5v-4M9.5 6.5l4-4M6.5 9.5h-4M6.5 9.5v4M6.5 9.5l-4 4"/>', 13),
};
const store = {
  get(id) { try { return localStorage.getItem(DRAFT + id) || ''; } catch (_) { return ''; } },
  set(id, v) { try { if (v) localStorage.setItem(DRAFT + id, v); else localStorage.removeItem(DRAFT + id); } catch (_) { /* a private window */ } },
};

// Drafts of chats that are gone
export function sweepDrafts(live) {
  try {
    for (const k of Object.keys(localStorage)) if (k.startsWith(DRAFT) && !live.has(k.slice(DRAFT.length))) localStorage.removeItem(k);
  } catch (_) { /* a private window */ }
}

const words = (key, fallback) => (has(key) ? t(key) : fallback);
export const modeName = (m) => (m ? words(`chat.mode_${m.role}`, m.name) : '');
const modeAbout = (m) => words(`chat.about_${m.role}`, m.about || '');
const effortName = (e) => words(`chat.effort_${e}`, e);

// A picture as the agents take them, made smaller when it is large
async function readPicture(file) {
  const url = await new Promise((resolve, reject) => {
    const r = new FileReader();
    r.onload = () => resolve(r.result);
    r.onerror = reject;
    r.readAsDataURL(file);
  });
  const img = new Image();
  img.src = url;
  await img.decode();
  const k = MAX_SIDE / Math.max(img.naturalWidth, img.naturalHeight);
  let out = url;
  if (k < 1 || !/^image\/(png|jpeg|gif|webp)$/.test(file.type)) {
    const c = document.createElement('canvas');
    c.width = Math.round(img.naturalWidth * Math.min(1, k));
    c.height = Math.round(img.naturalHeight * Math.min(1, k));
    c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
    out = c.toDataURL(file.type === 'image/png' ? 'image/png' : 'image/jpeg', 0.9);
  }
  return {
    mime: /^data:([^;]+)/.exec(out)[1],
    data: out.slice(out.indexOf(',') + 1),
    src: out,
    name: file.name || 'image.png',
    size: file.size || 0,
  };
}

function formatSize(bytes) {
  const n = Number(bytes);
  if (!Number.isFinite(n) || n <= 0) return '';
  if (n < 1024) return `${n} B`;
  if (n < 1024 * 1024) return `${Math.max(1, Math.round(n / 1024))} KB`;
  return `${(n / (1024 * 1024)).toFixed(1)} MB`;
}

// matchModels(models, words) -> the models whose name, id or description has every word
export function matchModels(models, text) {
  const asked = String(text || '').toLowerCase().split(/\s+/).filter(Boolean);
  return models.filter((m) => { const all = `${m.label} ${m.id} ${m.about || ''}`.toLowerCase(); return asked.every((w) => all.includes(w)); });
}

// createComposer({ id, info(), place() -> { text, title, open? }, set({ mode | model | effort }), stop(), send({ text, images }), files(word), notice(text), history() })
// -> { el, input, focus, sync, restore(text, images), isEmpty }
export function createComposer({ id, info, place = () => null, set, stop, send, files, notice, history = () => [] }) {
  const input = el('textarea', { class: 'c-input-box', rows: '2', 'data-chat-input': '1', 'aria-label': t('chat.message'), autocomplete: 'off', enterkeyhint: 'enter' });
  const shots = el('div', { class: 'c-shots', hidden: '' });
  const pick = el('input', { type: 'file', accept: 'image/*', multiple: '', hidden: '', tabindex: '-1', 'aria-hidden': 'true' });
  const button = (cls, html, label) => { const b = el('button', { type: 'button', class: cls, title: label, 'aria-label': label }); b.innerHTML = html; return b; };
  const expandLabel = (expanded) => (expanded ? words('chat.collapse', 'Collapse') : words('chat.expand', 'Expand'));
  const expandBtn = button('c-expand', ICO.expand, expandLabel(false));
  expandBtn.setAttribute('aria-pressed', 'false');
  const taWrap = el('div', { class: 'c-ta-wrap' }, input, expandBtn);
  const attach = button('c-icon-btn c-attach', ICO.attach, t('chat.attach'));
  const sendBtn = button('c-send', ICO.send, t('chat.send'));
  const stopBtn = button('c-stop', ICO.stop, t('chat.stop'));
  const chips = el('div', { class: 'c-chips' });
  const where = el('button', { type: 'button', class: 'c-where', hidden: '' });
  const under = el('div', { class: 'c-under' }, where, el('span', { class: 'c-gap' }));
  const context = el('button', { type: 'button', class: 'c-ctx', hidden: '' });
  const pop = el('div', { class: 'c-pop', hidden: '' });
  const box = el('div', { class: 'c-box' }, shots, taWrap, el('div', { class: 'c-bar' }, attach, el('span', { class: 'c-gap' }), chips, context, stopBtn, sendBtn), pick);
  const root = el('div', { class: 'c-composer' }, pop, box, under);
  let pictures = [];

  // ---- the menu over the composer: commands, files, or the choices of a setting

  let menu = null; // { items: [{ label, about, ico, on, run }], at, from: the control that opened it or null, kind?: 'command' | 'file' }
  function closeMenu(back = false) {
    if (!menu) return;
    const { from } = menu;
    menu = null;
    pop.hidden = true;
    delete pop.dataset.align;
    delete pop.dataset.menu;
    pop.replaceChildren();
    input.removeAttribute('aria-activedescendant');
    if (from) {
      from.setAttribute('aria-expanded', 'false');
      if (back === 'input') {
        if (!touch.matches) input.focus({ preventScroll: true });
        else if (typeof from.blur === 'function') from.blur();
      } else if (back === true || back === 'from') {
        from.focus({ preventScroll: true });
      }
    }
  }
  function drawMenu() {
    if (!menu || !menu.items.length) { closeMenu(); return; }
    pop.dataset.align = 'left';
    if (menu.kind) pop.dataset.menu = menu.kind;
    else delete pop.dataset.menu;
    const list = el('div', { class: 'c-menu', role: 'listbox', 'aria-label': menu.label }, menu.items.map((m, i) => {
      const ico = m.ico ? el('span', { class: 'c-menu-ico', 'aria-hidden': 'true' }) : null;
      if (ico) ico.innerHTML = m.ico;
      const o = el('div', { class: 'c-menu-item', role: 'option', id: `c-opt-${id}-${i}`, 'aria-selected': i === menu.at ? 'true' : 'false', 'data-on': m.on ? '1' : null },
        ico, el('span', { class: 'c-menu-l', text: m.label }), m.about ? el('span', { class: 'c-menu-a', text: m.about }) : null);
      o.addEventListener('pointerdown', (e) => { if (e.pointerType === 'mouse') e.preventDefault(); }); // the focus stays where it is
      o.addEventListener('click', () => m.run('pointer'));
      return o;
    }));
    pop.replaceChildren(...[menu.head ? el('div', { class: 'c-menu-head', text: menu.head }) : null, list].filter(Boolean));
    pop.hidden = false;
    if (!menu.from) input.setAttribute('aria-activedescendant', `c-opt-${id}-${menu.at}`);
    const on = list.children[menu.at];
    if (on) scrollWithin(list, on);
  }
  const move = (d) => { menu.at = (menu.at + d + menu.items.length) % menu.items.length; drawMenu(); };
  function menuKey(e) {
    if (!menu || !menu.items.length) return false;
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') move(e.key === 'ArrowDown' ? 1 : -1);
    else if (e.key === 'Enter' || e.key === 'Tab') menu.items[menu.at].run('keyboard');
    else if (e.key === 'Escape') closeMenu('from');
    else return false;
    e.preventDefault();
    e.stopPropagation();
    return true;
  }

  const take = (from, put) => {
    const at = input.selectionStart;
    input.value = `${input.value.slice(0, from)}${put} ${input.value.slice(at)}`;
    const end = from + put.length + 1;
    input.setSelectionRange(end, end);
    closeMenu();
    edited();
    input.focus();
  };
  let asked = 0;
  async function lookForMenu() {
    const want = askedMenu(input.value, input.selectionStart);
    const mine = ++asked;
    if (!want) { if (menu && !menu.from) closeMenu(); return; }
    let items;
    if (want.kind === 'command') {
      items = matchCommands(info().commands, want.word).map((c) => ({ label: `/${c.name}`, about: c.about || '', run: () => take(0, `/${c.name}`) }));
    } else {
      const found = await files(want.word);
      if (mine !== asked || document.activeElement !== input) return;
      items = found.map((f) => ({ ico: ICO.file, label: f.split('/').pop(), about: f, run: () => take(want.from, `@${f}`) }));
    }
    if (!items.length) { closeMenu(); return; }
    const label = t(want.kind === 'command' ? 'chat.commands' : 'chat.files');
    menu = { items, at: 0, from: null, kind: want.kind, label, head: label };
    drawMenu();
  }

  function choose(from, label, options, current, run, via = 'pointer') {
    if (menu && menu.from === from) { closeMenu(via === 'keyboard' ? 'from' : 'input'); return; }
    closeMenu();
    const items = options.map((o) => ({
      ...o,
      on: o.id === current,
      // Pointer selection returns focus to the composer textarea so Alt+Tab never leaves focus trapped on a chip.
      run: (how = 'pointer') => { closeMenu(how === 'keyboard' ? 'from' : 'input'); if (o.id !== current) run(o.id); },
    }));
    menu = { items, at: Math.max(0, items.findIndex((i) => i.on)), from, label, head: label };
    from.setAttribute('aria-expanded', 'true');
    drawMenu();
  }

  // ---- the settings of the agent

  const chip = (host, key, name, open) => {
    // not seen, and only its place kept, until the agent's state says what it has: a press before that did nothing
    const b = el('button', { type: 'button', class: 'c-chip', style: { visibility: 'hidden' }, 'data-chip': key, 'aria-haspopup': 'listbox', 'aria-expanded': 'false', title: name });
    b.addEventListener('click', (e) => open(e.detail === 0 ? 'keyboard' : 'pointer'));
    b.addEventListener('keydown', menuKey);
    host.append(b);
    return { b, set: (text, tone = '', more = '') => {
      b.style.visibility = '';
      b.hidden = !text;
      if (b.dataset.text === text && b.dataset.tone === tone && b.dataset.more === more) return; // not made again under a finger
      Object.assign(b.dataset, { text, tone, more });
      b.setAttribute('aria-label', `${name}: ${[text, more].filter(Boolean).join(', ')}`);
      b.innerHTML = `<span></span>${more ? '<span class="c-chip-more"></span>' : ''}${ICO.chev}`;
      b.children[0].textContent = text;
      if (more) b.children[1].textContent = `· ${more}`;
    } };
  };
  const mode = chip(under, 'mode', t('chat.permissions'), (via) => choose(mode.b, t('chat.permissions'), (info().modes || []).map((m) => ({ id: m.id, label: modeName(m), about: modeAbout(m) })), info().mode, (v) => set({ mode: v }), via));
  const model = chip(chips, 'model', t('chat.model_and_effort'), openModels);
  // under the box on a desk; on a phone in it, where the line under it would take the height of a line of the conversation
  const narrow = () => typeof window !== 'undefined' && window.innerWidth <= 860;
  function placeMode() {
    if (narrow()) { if (mode.b.parentElement !== chips) chips.prepend(mode.b); } else if (mode.b.parentElement !== under) under.append(mode.b);
  }

  // The model and its effort, side by side, with a search over the models. The focus is in the search (on a phone in the panel, or the
  // keyboard would come up): up and down go through a column, left and right (or Tab) to the other one, Enter chooses.
  function openModels(via = 'pointer') {
    if (menu && menu.from === model.b) { closeMenu(via === 'keyboard' ? 'from' : 'input'); return; }
    closeMenu();
    const i = info();
    const cols = [
      { key: 'model', label: t('chat.model'), all: (i.models || []).map((m) => ({ id: m.id, label: m.name || m.id, about: m.about || '' })), current: i.model || 'default' },
      { key: 'effort', label: t('chat.effort'), all: (i.efforts || []).map((e) => ({ id: e, label: effortName(e) })), current: i.effort },
    ].filter((c) => c.all.length);
    if (!cols.length) return;
    let col = 0;
    const search = cols[0].key === 'model' ? el('input', { type: 'text', class: 'c-models-q', role: 'combobox', 'aria-expanded': 'true', 'aria-controls': `c-models-${id}-model`, 'aria-autocomplete': 'list', placeholder: t('chat.model_search'), 'aria-label': t('chat.model_search'), autocomplete: 'off', spellcheck: 'false' }) : null;
    for (const c of cols) {
      c.shown = c.all;
      c.at = Math.max(0, c.all.findIndex((o) => o.id === c.current));
      c.list = el('div', { class: 'c-menu', role: 'listbox', id: `c-models-${id}-${c.key}`, 'aria-label': c.label });
    }
    const pickOne = (c, o, how) => { closeMenu(how === 'keyboard' ? 'from' : 'input'); if (o.id !== c.current) set({ [c.key]: o.id }); };
    const panel = el('div', { class: 'c-models', tabindex: '-1', 'data-cols': String(cols.length) }, cols.map((c) => {
      const head = c.key === 'model' ? el('label', { class: 'c-models-search' }) : el('div', { class: 'c-models-head', text: c.label });
      if (c.key === 'model') { head.innerHTML = ICO_SEARCH_SVG; head.append(search); }
      return el('div', { class: 'c-models-col', 'data-col': c.key }, head, c.list);
    }));
    function draw() {
      cols.forEach((c, n) => {
        c.list.replaceChildren(...c.shown.map((o, k) => {
          const on = n === col && k === c.at;
          const e = el('div', { class: 'c-menu-item', role: 'option', id: `c-models-${id}-${c.key}-${k}`, 'aria-selected': on ? 'true' : 'false', 'data-on': o.id === c.current ? '1' : null, title: o.about || o.label },
            el('span', { class: 'c-menu-l', text: o.label }), o.about ? el('span', { class: 'c-menu-a', text: o.about }) : null);
          e.addEventListener('pointerdown', (ev) => { if (ev.pointerType === 'mouse') ev.preventDefault(); });
          e.addEventListener('click', () => pickOne(c, o, 'pointer'));
          return e;
        }));
        if (!c.shown.length) c.list.append(el('p', { class: 'c-models-none', text: t('chat.model_none') }));
      });
      const c = cols[col];
      const on = c.list.children[c.at];
      if (on && c.shown.length) { scrollWithin(c.list, on); (search || panel).setAttribute('aria-activedescendant', on.id || ''); } else (search || panel).removeAttribute('aria-activedescendant');
    }
    if (search) {
      search.addEventListener('input', () => { col = 0; cols[0].shown = matchModels(cols[0].all, search.value); cols[0].at = 0; draw(); });
    }
    panel.addEventListener('keydown', (e) => {
      if (e.isComposing) return;
      const c = cols[col];
      const n = c.shown.length;
      const side = e.key === 'Tab' || ((e.key === 'ArrowLeft' || e.key === 'ArrowRight') && !(search && search.value));
      if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { if (n) c.at = (c.at + (e.key === 'ArrowDown' ? 1 : -1) + n) % n; } else if (side) col = (col + 1) % cols.length;
      else if (e.key === 'Enter') { if (n) pickOne(c, c.shown[c.at], 'keyboard'); } else if (e.key === 'Escape') closeMenu('from');
      else return;
      e.preventDefault();
      e.stopPropagation();
      if (menu) draw();
    });
    pop.dataset.align = 'right';
    pop.dataset.menu = 'models';
    pop.replaceChildren(panel);
    pop.hidden = false;
    menu = { items: [], at: 0, from: model.b };
    model.b.setAttribute('aria-expanded', 'true');
    draw();
    (search && !touch.matches ? search : panel).focus({ preventScroll: true });
  }

  let whereOpen = null;
  where.addEventListener('click', () => { if (whereOpen) whereOpen(); });
  function drawWhere() {
    const p = place();
    where.hidden = !(p && p.text);
    if (where.hidden) return;
    whereOpen = p.open || null;
    where.disabled = !whereOpen;
    where.title = p.title || '';
    if (where.dataset.text === p.text) return;
    where.dataset.text = p.text;
    where.innerHTML = `${whereOpen ? ICO_BRANCH_SVG : ICO_FOLDER_SVG}<span></span>`;
    where.lastChild.textContent = p.text;
  }

  context.addEventListener('click', (e) => {
    if (menu && menu.from === context) { closeMenu(e.detail === 0 ? 'from' : 'input'); return; }
    closeMenu();
    const c = info().context;
    if (!c) return;
    const n = (x) => Number(x || 0).toLocaleString();
    const { parts } = c;
    const partTotal = parts.reduce((sum, p) => sum + Number(p.tokens), 0);
    const usedPct = c.size ? Math.min(100, Math.round((c.used / c.size) * 100)) : 0;
    const bar = parts.length
      ? el('div', { class: 'c-ctx-bar', 'aria-hidden': 'true' },
          parts.map((p, idx) => el('i', { style: { width: `${((Number(p.tokens) / partTotal) * 100).toFixed(2)}%`, background: CTX_COLORS[idx % CTX_COLORS.length] } })))
      : (c.size > 0
        ? el('div', { class: 'c-ctx-bar', 'aria-hidden': 'true' },
            el('i', { style: { width: `${usedPct}%`, background: CTX_COLORS[1] } }))
        : null);
    pop.dataset.align = 'right';
    delete pop.dataset.menu;
    pop.replaceChildren(el('div', { class: 'c-menu-head', text: t('chat.context') }), el('div', { class: 'c-ctx-card' },
      el('p', { text: t('chat.context_of', { used: n(c.used), size: n(c.size) }) }),
      bar,
      ...parts.map((p, idx) => el('div', { class: 'c-ctx-row' },
        el('span', { class: 'c-ctx-label' },
          el('i', { class: 'c-ctx-dot', style: { background: CTX_COLORS[idx % CTX_COLORS.length] }, 'aria-hidden': 'true' }),
          p.name),
        el('span', { text: n(p.tokens) }))),
      info().cost_usd ? el('div', { class: 'c-ctx-row is-cost' }, el('span', { text: t('chat.cost') }), el('span', { text: `$${info().cost_usd.toFixed(2)}` })) : null));
    pop.hidden = false;
    menu = { items: [], at: 0, from: context };
    context.setAttribute('aria-expanded', 'true');
  });
  context.addEventListener('keydown', (e) => { if (e.key === 'Escape' && menu) { e.stopPropagation(); closeMenu(true); } });

  // ---- pictures

  function drawPictures() {
    shots.hidden = !pictures.length;
    shots.replaceChildren(...pictures.map((p) => {
      const b = button('c-shot-x', ICO.close, t('chat.remove_picture'));
      b.addEventListener('click', () => {
        pictures = pictures.filter((x) => x !== p);
        drawPictures();
        grow();
        sync();
        requestAnimationFrame(grow);
        input.focus();
      });
      const name = p.name || t('chat.picture');
      const sizeText = formatSize(p.size);
      const src = p.src || (p.mime && p.data ? `data:${p.mime};base64,${p.data}` : '');
      return el('span', { class: 'c-shot' },
        el('img', { src, alt: name, width: '32', height: '32' }),
        el('span', { class: 'c-shot-meta' }, el('b', { text: name, title: name }), sizeText ? el('s', { text: sizeText }) : null),
        b);
    }));
  }
  async function addPictures(list) {
    const images = [...(list || [])].filter((f) => /^image\//.test(f.type));
    if (!images.length) return false;
    for (const f of images) {
      if (pictures.length >= MAX_PICTURES) { notice(t('chat.too_many_pictures', { n: MAX_PICTURES })); break; }
      try { pictures.push(await readPicture(f)); } catch (_) { notice(t('chat.bad_picture', { name: f.name || '' })); }
    }
    drawPictures();
    grow();
    sync();
    requestAnimationFrame(grow);
    return true;
  }
  attach.addEventListener('click', () => pick.click());
  pick.addEventListener('change', () => { addPictures(pick.files); pick.value = ''; });
  input.addEventListener('paste', (e) => { if ([...(e.clipboardData?.files || [])].some((f) => /^image\//.test(f.type))) { e.preventDefault(); addPictures(e.clipboardData.files); } });

  // ---- typing and sending

  function grow() {
    if (!input.isConnected) return;
    const prevTop = input.scrollTop;
    const cs = getComputedStyle(input);
    const narrow = typeof window !== 'undefined' && window.innerWidth <= 860;
    const expanded = box.classList.contains('is-expanded');
    const vh = typeof window !== 'undefined' ? window.innerHeight : 860;
    const parsedMin = parseFloat(cs.minHeight);
    const parsedMax = parseFloat(cs.maxHeight);
    const minH = Number.isFinite(parsedMin) && parsedMin > 0 ? parsedMin : (expanded ? 180 : (narrow ? 44 : 50));
    const maxH = Number.isFinite(parsedMax) && parsedMax > 0 ? parsedMax : (expanded ? Math.min(vh * 0.62, 520) : (narrow ? Math.min(vh * 0.32, 180) : Math.min(vh * 0.44, 340)));
    // The text is measured in a box made small for it, and nothing around may see that: the conversation above would grow for a moment, and
    // the browser then moves its scroll and leaves it there (Safari always, Chrome when all of it fits for that moment).
    const frame = input.parentElement;
    frame.style.height = `${frame.getBoundingClientRect().height}px`;
    input.style.overflowY = 'hidden';
    input.style.height = 'auto';
    const needed = Math.max(minH, input.scrollHeight);
    const clamped = Math.min(needed, maxH);
    input.style.height = `${Math.ceil(clamped)}px`;
    frame.style.height = '';
    const scrolling = needed > maxH + 2;
    input.style.overflowY = scrolling ? 'auto' : 'hidden';
    if (scrolling && prevTop) input.scrollTop = prevTop;
  }
  function setExpanded(on) {
    box.classList.toggle('is-expanded', on);
    expandBtn.setAttribute('aria-pressed', on ? 'true' : 'false');
    const label = expandLabel(on);
    expandBtn.title = label;
    expandBtn.setAttribute('aria-label', label);
    expandBtn.innerHTML = on ? ICO.collapse : ICO.expand;
  }
  expandBtn.addEventListener('click', () => {
    setExpanded(!box.classList.contains('is-expanded'));
    grow();
    input.focus({ preventScroll: true });
  });
  let mounted = false;
  let lastBoxW = 0;
  let lastWinH = typeof window !== 'undefined' ? window.innerHeight : 0;
  let growFrame = 0;
  function cleanupResize() {
    if (boxObserver) boxObserver.disconnect();
    if (typeof window !== 'undefined') window.removeEventListener('resize', onWindowResize);
  }
  const scheduleGrow = () => {
    if (growFrame) return;
    growFrame = requestAnimationFrame(() => {
      growFrame = 0;
      if (mounted && !root.isConnected) { cleanupResize(); return; }
      grow();
    });
  };
  const onWindowResize = () => {
    if (mounted && !root.isConnected) { cleanupResize(); return; }
    placeMode();
    scheduleGrow();
  };
  const boxObserver = typeof ResizeObserver === 'function' ? new ResizeObserver((entries) => {
    if (root.isConnected) mounted = true;
    else if (mounted) { cleanupResize(); return; }
    const w = entries[0] ? Math.round(entries[0].contentRect.width) : 0;
    const vh = typeof window !== 'undefined' ? window.innerHeight : 0;
    if (w > 0 && (w !== lastBoxW || vh !== lastWinH)) {
      lastBoxW = w;
      lastWinH = vh;
      scheduleGrow();
    }
  }) : null;
  if (boxObserver) boxObserver.observe(box);
  if (typeof window !== 'undefined') window.addEventListener('resize', onWindowResize, { passive: true });

  const isEmpty = () => !input.value.trim() && !pictures.length;
  let hist = { list: [], at: -1, draft: '', cycling: false };
  const resetHistory = () => { hist = { list: [], at: -1, draft: '', cycling: false }; };
  function edited() { store.set(id, input.value); grow(); sync(); }
  function submit() {
    if (isEmpty() || input.disabled) return;
    const msg = { text: input.value, images: pictures };
    resetHistory();
    input.value = '';
    pictures = [];
    if (box.classList.contains('is-expanded')) setExpanded(false);
    drawPictures();
    closeMenu();
    edited();
    send(msg);
  }
  input.addEventListener('input', () => { resetHistory(); edited(); lookForMenu(); });
  input.addEventListener('pointerdown', () => { hist.cycling = false; });
  input.addEventListener('blur', () => setTimeout(() => { if (menu && !menu.from && document.activeElement !== input) closeMenu(); }, 120));
  const touch = typeof matchMedia === 'function' ? matchMedia('(pointer: coarse)') : { matches: false };
  input.addEventListener('keydown', (e) => {
    if (e.isComposing || e.keyCode === 229) return;
    if (menu && !menu.from && menuKey(e)) return;
    if ((e.key === 'ArrowUp' || e.key === 'ArrowDown') && !e.altKey && !e.ctrlKey && !e.metaKey && !e.shiftKey) {
      const res = stepHistory(hist, e.key === 'ArrowUp' ? -1 : 1, {
        value: input.value, start: input.selectionStart, end: input.selectionEnd, list: history,
      });
      if (res.handled) {
        e.preventDefault();
        hist = res.st;
        input.value = res.value;
        closeMenu();
        edited();
        input.setSelectionRange(res.caret, res.caret);
        input.scrollTop = res.caret === 0 ? 0 : input.scrollHeight;
        return;
      }
    }
    hist.cycling = false;
    // on a phone's keyboard Enter is a new line, and the button sends
    if (e.key === 'Enter' && !e.shiftKey && !e.altKey && (!touch.matches || e.ctrlKey || e.metaKey)) { e.preventDefault(); submit(); return; }
    if (e.key === 'Escape' && info().turn) { e.preventDefault(); stop(); }
  });
  sendBtn.addEventListener('click', () => { submit(); if (!touch.matches) input.focus(); });
  stopBtn.addEventListener('click', () => stop());
  // a tap on the box is a tap on its text
  box.addEventListener('click', (e) => { if (e.target === box || e.target === taWrap || e.target.classList.contains('c-bar') || e.target.classList.contains('c-gap')) input.focus(); });
  // a click anywhere but the menu and the button that opened it closes it, the message box too
  root.addEventListener('pointerdown', (e) => { if (menu && menu.from && !pop.contains(e.target) && !menu.from.contains(e.target)) closeMenu(); });
  root.addEventListener('focusout', () => setTimeout(() => { if (menu && menu.from && !root.contains(document.activeElement)) closeMenu(); }, 120));

  // What the agent's state changes here
  function sync() {
    const i = info();
    mode.set(modeName((i.modes || []).find((m) => m.id === i.mode)) || i.mode || '', ((i.modes || []).find((m) => m.id === i.mode) || {}).role || '');
    const m = (i.models || []).find((x) => x.id === (i.model || 'default'));
    const modelText = (i.models || []).length ? (m ? (/^default\b/i.test(m.name || m.id) ? t('chat.model_default') : m.name || m.id) : i.model || '') : '';
    const effortText = (i.efforts || []).length ? (i.effort ? effortName(i.effort) : t('chat.effort')) : '';
    model.set(modelText || effortText, '', modelText ? effortText : '');
    placeMode();
    drawWhere();
    const c = i.context;
    context.hidden = !(c && c.size);
    if (c && c.size) {
      const pct = Math.min(100, Math.round((c.used / c.size) * 100));
      context.style.setProperty('--used', `${pct}%`);
      context.dataset.tone = pct >= 90 ? 'high' : pct >= 70 ? 'mid' : '';
      context.setAttribute('aria-label', t('chat.context_used', { pct }));
      context.title = t('chat.context_used', { pct });
      if (context.dataset.pct !== String(pct)) { context.dataset.pct = String(pct); context.innerHTML = '<i></i><span></span>'; context.lastChild.textContent = `${pct}%`; }
    }
    attach.hidden = !i.can.has('images');
    stopBtn.hidden = !i.turn;
    stopBtn.classList.toggle('is-stopping', i.activity === 'stopping');
    // with the agent at work and nothing written, the one button is Stop
    sendBtn.hidden = Boolean(i.turn) && isEmpty();
    sendBtn.disabled = isEmpty();
    sendBtn.title = t(!i.turn ? 'chat.send' : i.can.has('steer') ? 'chat.send_mid' : 'chat.queue_it');
    input.placeholder = t(i.turn ? 'chat.placeholder_busy' : 'chat.placeholder');
  }

  input.value = store.get(id);
  requestAnimationFrame(grow);
  return {
    el: root, input, sync, isEmpty, grow, addPictures,
    focus: () => input.focus({ preventScroll: true }),
    closeMenu,
    // a message that did not leave, or one taken back from the queue; never over what was written since
    restore({ text, images = [] }) {
      resetHistory();
      input.value = input.value.trim() ? `${text}\n\n${input.value}` : text;
      pictures = [...images.filter((i) => i && i.data), ...pictures];
      drawPictures();
      edited();
      requestAnimationFrame(grow);
    },
  };
}
