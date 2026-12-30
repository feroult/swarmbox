// The marks at the left of a conversation of the Chat (box/docs/chat-mode.md, "The page"): one for each message of the person the page
// has, the one being read longer. The pointer on a mark, or the focus, shows its words; a press leads to it. They stand where the
// last-prompt bar would (ask-bar.js), which a chat on a desk does not show; a narrow pane has no room for them (chat.css).
import { el } from './dom.js';
import { t, locale } from './i18n.js';
import { agoText } from './ago.js';

const clock = (at) => { try { return new Date(at).toLocaleTimeString(locale(), { hour: '2-digit', minute: '2-digit' }); } catch (_) { return ''; } };

/** The message being read: the last one that began above the reading line; the first when none did. `tops`: where each begins. */
export function turnRead(tops, line) {
  let at = 0;
  tops.forEach((top, i) => { if (top <= line) at = i; });
  return at;
}

/** scroll: what scrolls; nodeOf(id): the element of a message; atEnd(): the reader is at the end; go(id): lead to it. */
export function createTurns({ scroll, nodeOf, atEnd, go }) {
  const tip = el('div', { class: 'c-turn-tip', hidden: '', 'aria-hidden': 'true' });
  const list = el('div', { class: 'c-turn-list' });
  const root = el('nav', { class: 'c-turns', 'aria-label': t('chat.turns'), hidden: '' }, list, tip);
  let turns = [];
  let key = '';
  let at = -1;
  let frame = 0;

  const words = (it) => (it.text || '').trim() || t('chat.picture');
  const hideTip = () => { tip.hidden = true; };
  function showTip(mark) {
    const it = turns[[...list.children].indexOf(mark)];
    if (!it) { hideTip(); return; }
    tip.replaceChildren(el('p', { text: words(it).slice(0, 400) }), it.at ? el('span', { text: `${clock(it.at)} · ${agoText(new Date(it.at).getTime())}` }) : '');
    const r = mark.getBoundingClientRect();
    tip.style.top = `${r.top + r.height / 2 - root.getBoundingClientRect().top}px`;
    tip.hidden = false;
  }
  function sync() {
    frame = 0;
    if (root.hidden) return;
    const box = scroll.getBoundingClientRect();
    const now = atEnd() ? turns.length - 1 : turnRead(turns.map((it) => { const e = nodeOf(it.id); return e && e.isConnected ? e.getBoundingClientRect().top : Infinity; }), box.top + box.height * 0.4);
    if (now === at) return;
    at = now;
    [...list.children].forEach((m, i) => {
      if (i === at) m.setAttribute('aria-current', 'true'); else m.removeAttribute('aria-current');
      m.tabIndex = i === at ? 0 : -1;
    });
  }
  const later = () => { frame ||= requestAnimationFrame(sync); };
  scroll.addEventListener('scroll', later, { passive: true });
  list.addEventListener('pointerover', (e) => { const m = e.target.closest('.c-turn'); if (m) showTip(m); });
  list.addEventListener('pointerleave', hideTip);
  list.addEventListener('focusin', (e) => { if (e.target.matches(':focus-visible')) showTip(e.target); });
  list.addEventListener('focusout', hideTip);
  list.addEventListener('click', (e) => {
    const m = e.target.closest('.c-turn');
    const it = m && turns[[...list.children].indexOf(m)];
    if (it) go(it.id);
  });
  list.addEventListener('keydown', (e) => {
    const step = { ArrowUp: -1, ArrowDown: 1 }[e.key];
    const next = step && list.children[[...list.children].indexOf(e.target) + step];
    if (!step) return;
    e.preventDefault();
    if (next) next.focus();
  });

  return {
    root,
    /** The messages of the conversation changed. */
    draw(items) {
      turns = items.filter((it) => it.type === 'user' && !it.parent);
      root.hidden = turns.length < 2; // one message needs no way to it
      const k = turns.map((it) => it.id).join(' ');
      if (k !== key) {
        key = k;
        at = -1;
        hideTip();
        list.replaceChildren(...turns.map((it) => el('button', { type: 'button', class: 'c-turn', 'aria-label': words(it).slice(0, 120) })));
      }
      later();
    },
    dispose() { cancelAnimationFrame(frame); },
  };
}
