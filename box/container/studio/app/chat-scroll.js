// The scroll of one conversation of the Chat: it follows the end while the reader is there, lets go at the first pixel up, and never moves
// a reader who went up.
const NEAR_END = 32;            // pixels from the end that count as being there

/**
 * scroll: what scrolls; inner: what grows in it; root, foot: the pane and what stands under the conversation, whose wheel and page keys move
 * it too; down: the button that leads to the end. nearStart(): the reader is close to the first message; toldEnd(): they took the button.
 */
export function createChatScroll({ scroll, inner, root, foot, down }, { nearStart, toldEnd }) {
  let stuck = true;             // the reader is at the end
  let lastTop = 0;
  let unseen = false;           // something came while the reader was up
  const atEnd = () => scroll.scrollHeight - scroll.scrollTop - scroll.clientHeight <= NEAR_END;
  function sync() {
    if (stuck) { scroll.scrollTop = scroll.scrollHeight; lastTop = scroll.scrollTop; unseen = false; }
    down.hidden = stuck || atEnd();
    down.dataset.unseen = unseen ? '1' : '0';
    if (scroll.scrollTop < 500 && (!stuck || scroll.scrollHeight <= scroll.clientHeight + 200)) nearStart();
  }
  const toEnd = () => { stuck = true; sync(); };
  scroll.addEventListener('scroll', () => {
    const top = scroll.scrollTop;
    const left = scroll.scrollHeight - top - scroll.clientHeight;
    // A smooth wheel or a touchpad starts with a few pixels, still "at the end": the end holds the reader again only when they come back
    // down to it, or when the page grew shorter under them.
    if (Date.now() - wentUp < 400 && left > 0) stuck = false;
    else if (left <= 1 || (top > lastTop && atEnd())) stuck = true;
    else if (top < lastTop) stuck = false;
    lastTop = top;
    sync();
  }, { passive: true });
  // the wheel says it before the scroll does, so a line that comes at that moment does not pull the reader back
  let wentUp = 0;
  const readsBack = (e) => {
    wentUp = e.deltaY < 0 && scroll.scrollHeight > scroll.clientHeight ? Date.now() : 0;
    if (wentUp) stuck = false;
  };
  scroll.addEventListener('wheel', readsBack, { passive: true });
  // over the composer or a request it moves the conversation too, unless what is under the pointer has further to go itself
  const canScroll = (n, dy) => n.scrollHeight > n.clientHeight + 1 && /auto|scroll/.test(getComputedStyle(n).overflowY)
    && (dy < 0 ? n.scrollTop > 0 : n.scrollTop + n.clientHeight < n.scrollHeight - 1);
  foot.addEventListener('wheel', (e) => {
    if (!e.deltaY || e.ctrlKey || e.shiftKey) return;
    for (let n = e.target; n && n !== foot; n = n.parentElement) if (canScroll(n, e.deltaY)) return;
    readsBack(e);
    scroll.scrollTop += e.deltaY * (e.deltaMode === 1 ? 20 : e.deltaMode === 2 ? scroll.clientHeight : 1);
  }, { passive: true });
  // the writing box has the focus nearly always, and a page up in it would move nothing
  root.addEventListener('keydown', (e) => {
    const dir = e.key === 'PageUp' ? -1 : e.key === 'PageDown' ? 1 : 0;
    if (!dir || e.defaultPrevented || e.ctrlKey || e.altKey || e.metaKey || e.shiftKey) return;
    if (e.target !== scroll && canScroll(e.target, dir)) return;
    e.preventDefault();
    readsBack({ deltaY: dir });
    scroll.scrollTop += dir * scroll.clientHeight * 0.85;
  });
  down.addEventListener('click', () => { toEnd(); toldEnd(); });
  const sizes = typeof ResizeObserver === 'function' ? new ResizeObserver(() => { if (stuck) sync(); }) : null;
  if (sizes) { sizes.observe(scroll); sizes.observe(inner); }

  return {
    sync,
    toEnd,
    get stuck() { return stuck; },
    /** To the top of a message, and there it stays. */
    goTo(node) {
      stuck = false;
      scroll.scrollTop += node.getBoundingClientRect().top - scroll.getBoundingClientRect().top - 20;
      lastTop = scroll.scrollTop;
      sync();
    },
    /** Something was added at the end. */
    grew() { if (!stuck) unseen = true; },
    /** Draw older messages over the line the reader is on (`mine`), which stays where it is. */
    keep(mine, draw) {
      const was = mine ? mine.getBoundingClientRect().bottom : 0;
      const wasStuck = stuck;
      scroll.style.overflowAnchor = 'none';
      stuck = false;
      draw();
      if (wasStuck) toEnd();
      else if (mine && mine.isConnected) scroll.scrollTop += mine.getBoundingClientRect().bottom - was;
      lastTop = scroll.scrollTop;
      requestAnimationFrame(() => { scroll.style.overflowAnchor = ''; });
    },
    dispose() { if (sizes) sizes.disconnect(); },
  };
}
