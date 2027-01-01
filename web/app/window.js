// The parts every window of the Studio is made of (a dialog over the page, a sheet from the bottom on a phone): a head that says what it is,
// a body of cards, each with its name, and a foot with what to do. openPopover (ui-chrome.js) shows one; its style is "Windows" in app.css.

import { el } from './dom.js';

const PATHS = {
  agent: '<rect x="3" y="11" width="18" height="10" rx="2"/><circle cx="12" cy="5" r="2"/><path d="M12 7v4M8 16h.01M16 16h.01"/>',
  alert: '<path d="M12 3 2.5 20h19Z"/><path d="M12 10v4M12 17h.01"/>',
  box: '<path d="M21 8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16Z"/><path d="m3.3 7 8.7 5 8.7-5M12 22V12"/>',
  branch: '<circle cx="6" cy="5" r="2.5"/><circle cx="6" cy="19" r="2.5"/><circle cx="18" cy="8" r="2.5"/><path d="M6 7.5v9M18 10.5c0 4-6 3.5-11 6.5"/>',
  chat: '<path d="M4 5h16v11H9l-5 4Z"/>',
  chart: '<path d="M4 20h16M6.5 16v-4M12 16V5M17.5 16V9"/>',
  check: '<path d="m5 13 4 4L19 7"/>',
  folder: '<path d="M3 7a2 2 0 0 1 2-2h4l2 2.5h8a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z"/>',
  globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18"/>',
  key: '<circle cx="8" cy="15" r="4"/><path d="m11 12 8-8M16 7l3 3"/>',
  merge: '<circle cx="6" cy="5" r="2.5"/><circle cx="6" cy="19" r="2.5"/><circle cx="18" cy="14" r="2.5"/><path d="M6 7.5v9M6 7.5c0 4 4 6.5 9.5 6.5"/>',
  pencil: '<path d="M4 20h4L19 9l-4-4L4 16Z"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  power: '<path d="M12 3v9"/><path d="M6.5 7a8 8 0 1 0 11 0"/>',
  text: '<path d="M5 6h14M5 12h14M5 18h9"/>',
  trash: '<path d="M4 7h16M9 7V4h6v3M6.5 7l1 13h9l1-13"/>',
};

/** winIcon(name): the sign of a window or of a row (a name of PATHS). */
export function winIcon(name) {
  const node = el('span', { class: 'win-svg', 'aria-hidden': 'true' });
  node.innerHTML = `<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">${PATHS[name] || ''}</svg>`;
  return node;
}

/** makeWindow({ lead, icon, tone, title, sub, aside, body, hint, actions, cls }) -> the window for openPopover.
 *  lead: a button before it all (the way back). icon: a name of PATHS or a node (an agent's face). tone: '' | 'bad' (something is lost) | 'warn' | 'ok'. sub: a sentence, or nodes.
 *  aside: a state, beside the close. body: the cards. hint: what goes at the left of the foot (keys, a count). actions: the buttons, the main
 *  one last. */
export function makeWindow({ lead = null, icon = null, tone = '', title, sub = null, aside = null, body = [], hint = null, actions = [], cls = '' }) {
  const buttons = [actions].flat(Infinity).filter(Boolean);
  return el('div', { class: `win${tone ? ` is-${tone}` : ''}${cls ? ` ${cls}` : ''}` }, [
    el('div', { class: 'spop-head win-head' }, [
      el('div', { class: 'win-id' }, [
        lead,
        icon ? el('span', { class: 'win-ico', 'aria-hidden': 'true' }, [typeof icon === 'string' ? winIcon(icon) : icon]) : null,
        el('div', { class: 'win-words' }, [
          el('h2', { class: 'win-title', text: title }),
          sub ? el('div', { class: 'win-sub' }, sub) : null,
        ]),
      ]),
      aside ? el('span', { class: 'spop-head-right' }, aside) : null,
    ]),
    el('div', { class: 'win-body' }, body),
    buttons.length || hint ? el('div', { class: 'win-foot' }, [el('span', { class: 'win-hint' }, hint), ...buttons]) : null,
  ]);
}

/** winGroup(title, content): a titled part of the body. winCard(rows): one card, a line between its rows. */
export const winGroup = (title, ...content) => el('section', { class: 'win-group' }, [el('h3', { class: 'win-group-title', text: title }), ...content]);
export const winCard = (...rows) => el('div', { class: 'win-card' }, rows);

/** winRow({ lead, title, desc, control, onClick, on }): a row of a card. lead: an icon name or a node. onClick: the whole row is a button (on: it is
 *  the chosen one). */
export function winRow({ lead = null, title, desc = null, control = null, onClick = null, on = null, cls = '' }) {
  return el(onClick ? 'button' : 'div', {
    type: onClick ? 'button' : null, class: `win-row${cls ? ` ${cls}` : ''}`, onClick, 'aria-pressed': on === null ? null : String(Boolean(on)),
  }, [
    lead ? el('span', { class: 'row-face', 'aria-hidden': 'true' }, [typeof lead === 'string' ? winIcon(lead) : lead]) : null,
    el('span', { class: 'win-row-words' }, [el('span', { class: 'win-row-title' }, title), desc ? el('span', { class: 'win-row-desc' }, desc) : null]),
    control,
  ]);
}

/** winButton(label, { kind, onClick, ...attrs }): kind '' | 'primary' (one a window, and the focus starts there) | 'danger' (what destroys) | 'quiet'. */
export function winButton(label, { kind = '', onClick = null, ...attrs } = {}) {
  const cls = { primary: 'sbtn-primary', danger: 'sbtn-ghost sbtn-danger', quiet: 'sbtn-ghost s-quiet' }[kind] || 'sbtn-ghost';
  return el('button', { type: 'button', class: cls, 'data-main': kind === 'primary' ? '' : null, text: label, onClick, ...attrs });
}

/** winStep(n, title, { desc, control, field }): a numbered row of an `ol.win-card`: what to do there at the right (control) or under its words (field). */
export const winStep = (n, title, { desc = null, control = null, field = null } = {}) => el('li', { class: 'win-row win-step' }, [
  el('span', { class: 'win-num', 'aria-hidden': 'true', text: n }),
  el('div', { class: 'win-row-words' }, [el('span', { class: 'win-row-title' }, title), desc ? el('span', { class: 'win-row-desc' }, desc) : null, field]),
  control,
]);

/** setWindow(win, parts): what a window that stays open says now; a part left out stays. tone: as makeWindow. body, actions: their nodes. */
export function setWindow(win, { icon, tone, title, sub, body, hint, actions }) {
  const at = (cls) => win.querySelector(`.${cls}`);
  if (tone !== undefined) for (const x of ['bad', 'warn', 'ok']) win.classList.toggle(`is-${x}`, x === tone);
  if (icon) at('win-ico').replaceChildren(typeof icon === 'string' ? winIcon(icon) : icon);
  if (title !== undefined) at('win-title').textContent = title;
  if (sub !== undefined) at('win-sub').textContent = sub;
  if (body) {
    const parts = [body].flat(Infinity).filter(Boolean);
    at('win-body').replaceChildren(...parts);
    at('win-body').hidden = !parts.length;
  }
  if (actions) {
    const buttons = [actions].flat(Infinity).filter(Boolean);
    at('win-foot').replaceChildren(el('span', { class: 'win-hint' }, hint), ...buttons);
    at('win-foot').hidden = !buttons.length && !hint;
  }
}

/** winVeil(win, id, onClose): a window that is a dialog of its own, not the popover: its dimmed page, closed by a press outside and by Esc. */
export function winVeil(win, id, onClose) {
  win.querySelector('.win-title').id = `${id}-title`;
  const veil = el('div', { class: 'win-veil', id, role: 'dialog', 'aria-modal': 'true', 'aria-labelledby': `${id}-title` }, el('div', { class: 'win-shell' }, win));
  veil.addEventListener('mousedown', (e) => { if (e.target === veil) onClose(); });
  veil.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); onClose(); }
  });
  document.body.appendChild(veil);
  return veil;
}

/** winLead(node, others): of the buttons of a window, the one that leads now. */
export function winLead(node, ...others) {
  for (const b of [node, ...others]) {
    b.classList.toggle('sbtn-primary', b === node);
    b.classList.toggle('sbtn-ghost', b !== node);
  }
}

/** pageNote({ icon, tone, title, text, actions }): what takes the place of a page or of a list with nothing to show: what it is and what to do. */
export function pageNote({ icon, tone = '', title, text = null, actions = null }) {
  return el('div', { class: `page-note${tone ? ` is-${tone}` : ''}` }, [
    el('span', { class: 'win-ico', 'aria-hidden': 'true' }, [winIcon(icon)]),
    el('h2', { class: 'page-note-title', text: title }),
    text ? el('p', { class: 'page-note-text' }, text) : null,
    actions ? el('div', { class: 'page-note-acts' }, actions) : null,
  ]);
}

/** winKeys(['↵', 'start'], …): keys of the foot and what each does. */
export const winKeys = (...pairs) => pairs.map(([key, what]) => el('span', { class: 'win-key' }, [el('kbd', { class: 'key', text: key }), what]));
