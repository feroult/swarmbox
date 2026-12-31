// What the pages of Settings about the box itself share (Storage, Containers, Packages, Stacks, Devices, System), beside the rows and
// groups of settings.js: a card that says one thing, how an action ended, and a button that asks twice.

import { el } from './dom.js';
import { t } from './i18n.js';

// `code` spans of a text become <code>; the rest stays text (never HTML)
export const withCode = (text) => String(text || '').split('`').map((part, i) => (i % 2 ? el('code', { text: part }) : part)).filter((p) => p !== '');

// makeEmpty({ title, desc, id, action }): the place of a list with nothing in it: what is not there, and what to do about it
export function makeEmpty({ title, desc = '', id = null, action = null, failed = false }) {
  return el('div', { id, class: 's-block s-empty', role: failed ? 'alert' : null, 'data-tone': failed ? 'error' : null }, [
    el('b', { text: title }),
    desc ? el('p', null, withCode(desc)) : null,
    action,
  ]);
}

// A page that has only that to say: it could not be read (with the way to ask again), or this box has no such thing
export const makeEmptyCard = (what) => el('div', { class: 's-card' }, [makeEmpty(what)]);
export const makeUnread = (title, error, again) => makeEmptyCard({
  title, desc: error, failed: true, action: el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.retry'), onClick: again }),
});

// makeOutcome(msg): how the last action ended, the last row of its card; read out (polite) as it shows. msg: { tone, text } or null.
export function makeOutcome(msg) {
  if (!msg) return null;
  return el('div', { class: 's-row s-outcome', role: 'status', 'aria-live': 'polite' }, [
    el('span', { class: 'status-dot', 'data-state': { ok: 'done', error: 'error' }[msg.tone] || 'stopped', 'aria-hidden': 'true' }),
    el('div', { class: 's-row-desc', 'data-tone': msg.tone }, withCode(msg.text)),
  ]);
}

// makeArming(redraw) -> button(key, label, onConfirm, opts): the first press arms it (Confirm, red), the second runs onConfirm; it
// forgets after 4 s. One per page: a page keeps which of its buttons is armed.
const ARM_MS = 4000;
export function makeArming(redraw) {
  const armed = new Map();   // key -> timer
  return (key, label, onConfirm, { cls = 'sbtn-ghost', disabled = false, id = null, title = null, confirm = null } = {}) => el('button', {
    type: 'button',
    id,
    class: armed.has(key) ? 'sbtn-ghost sbtn-danger' : cls,
    text: armed.has(key) ? confirm || t('settings.confirm') : label,
    title,
    disabled: disabled ? 'disabled' : null,
    onClick: () => {
      if (armed.has(key)) {
        clearTimeout(armed.get(key));
        armed.delete(key);
        onConfirm();
        return;
      }
      armed.set(key, setTimeout(() => { armed.delete(key); redraw(); }, ARM_MS));
      redraw();
    },
  });
}

// The words under a row's title: what it does, or the last line of its job while that runs
export const makeRowWords = (desc, progress) => el('div', { class: progress ? 's-row-desc job-progress' : 's-row-desc' }, progress ? [progress] : withCode(desc));
