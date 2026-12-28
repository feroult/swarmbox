// A picture of the conversation, seen large in the page itself: a new window would take a phone out of the installed app. A click on
// it goes between the whole picture and its real size; one beside it, the button or Esc closes it. The browser's own modal dialog
// keeps the focus inside and gives it back.
import { t } from './i18n.js';
import { el } from './dom.js';

export function showPicture(src, closeIcon) {
  const img = el('img', { src, alt: t('chat.picture') });
  const close = el('button', { type: 'button', class: 'c-view-x', title: t('chat.close_picture'), 'aria-label': t('chat.close_picture') });
  close.innerHTML = closeIcon;
  const box = el('dialog', { class: 'c-view', 'aria-label': t('chat.picture') }, el('div', { class: 'c-view-in' }, img), close);
  box.addEventListener('click', (e) => {
    if (e.target !== img) { box.close(); return; }
    const larger = img.naturalWidth > img.clientWidth + 1;
    const r = img.getBoundingClientRect();
    const at = [(e.clientX - r.left) / r.width, (e.clientY - r.top) / r.height];
    if (!larger && !box.classList.contains('is-real')) return;
    box.classList.toggle('is-real');
    const pan = img.parentElement; // what was under the finger stays in view
    pan.scrollTo(img.clientWidth * at[0] - pan.clientWidth / 2, img.clientHeight * at[1] - pan.clientHeight / 2);
  });
  box.addEventListener('keydown', (e) => e.stopPropagation()); // the page's shortcuts are not for a picture
  box.addEventListener('close', () => box.remove());
  document.body.append(box);
  box.showModal();
}
