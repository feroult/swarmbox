// What the agent left running in the background, as a drawer that comes out from behind the composer: one line, whatever their number. One is
// its name and its stop; of several it says how many, and a press opens one line for each (box/docs/chat-mode.md, "The page").
import { el } from './dom.js';
import { t } from './i18n.js';
import { ICONS } from './chat-cards.js';

const SURE_MS = 3000;       // "Stop all" waits this long for its second press
const STOPPING_MS = 10000;  // one that still runs this long after its stop can be stopped again

/** stop(id): ends one; whether the box took it. `draw(list, can)`: the tasks now, and whether the agent can stop one. */
export function createTasks({ stop }) {
  let list = [];
  let can = false;
  let open = false;
  let sure = 0;
  let key = '';
  const stopping = new Map(); // id -> the timer that gives its button back
  const top = el('div', { class: 'c-drawer-top' });
  const rows = el('div', { class: 'c-drawer-rows' });
  const fold = el('div', { class: 'c-drawer-fold' }, el('div', {}, rows));
  const root = el('div', { class: 'c-drawer', role: 'group', 'aria-label': t('chat.tasks'), hidden: '' }, top, fold);

  const forget = (id) => { clearTimeout(stopping.get(id)); stopping.delete(id); };
  const unsure = () => { clearTimeout(sure); sure = 0; };
  async function end(ids) {
    unsure();
    for (const id of ids) stopping.set(id, setTimeout(() => { forget(id); render(); }, STOPPING_MS));
    render();
    await Promise.all(ids.map(async (id) => { if (!await stop(id)) forget(id); }));
    render();
  }

  // the ring goes on from where it was when its line is drawn again
  const mark = (dim, chevron) => {
    const e = el('span', { class: 'c-drawer-mark', 'aria-hidden': 'true' },
      el('i', { class: `agent-axis-run${dim ? ' is-dim' : ''}`, style: { animationDelay: `${-Math.round(performance.now())}ms` } }));
    if (chevron) { const c = el('span', { class: 'c-drawer-chev' }); c.innerHTML = ICONS.chevron; e.append(c); }
    return e;
  };
  const nameEl = (x) => el('span', { class: 'c-drawer-name', title: t('chat.background', { name: x.name }), text: x.name });
  const endEl = (x) => (stopping.has(x.id) ? el('span', { class: 'c-drawer-word', text: t('chat.act_stopping') })
    : can ? el('button', { type: 'button', class: 'c-drawer-stop', title: t('chat.stop'), 'aria-label': t('chat.stop_task', { name: x.name }), onClick: () => end([x.id]) }) : null);
  const lineOf = (x) => [mark(stopping.has(x.id)), nameEl(x), endEl(x)].filter(Boolean);

  function allEl() {
    const left = list.filter((x) => !stopping.has(x.id)).map((x) => x.id);
    if (!can || !open || left.length < 2) return null;
    return el('button', { type: 'button', class: `c-drawer-all${sure ? ' is-sure' : ''}`, text: sure ? t('chat.stop_all_sure', { n: left.length }) : t('chat.stop_all'),
      onClick: () => {
        if (sure) { end(left); return; }
        sure = setTimeout(() => { sure = 0; render(); }, SURE_MS);
        render();
      } });
  }

  function render() {
    const many = list.length > 1;
    if (!many) { open = false; unsure(); }
    root.hidden = !list.length;
    root.dataset.open = open ? '1' : '0';
    const had = top.contains(document.activeElement) ? document.activeElement.className.split(' ')[0] : '';
    if (many) {
      const head = el('button', { type: 'button', class: 'c-drawer-head', 'aria-expanded': open ? 'true' : 'false', onClick: () => { open = !open; unsure(); render(); } },
        mark(list.every((x) => stopping.has(x.id)), true), el('span', { class: 'c-drawer-n', text: t('chat.n_background', { n: list.length }) }),
        open ? null : el('span', { class: 'c-drawer-names', text: list.map((x) => x.name).join(', ') }));
      top.replaceChildren(...[head, allEl()].filter(Boolean));
    } else top.replaceChildren(...list.flatMap(lineOf));
    rows.replaceChildren(...(many ? list.map((x) => el('div', { class: 'c-drawer-row' }, lineOf(x))) : []));
    if (had) top.querySelector(`.${had}`)?.focus();
  }

  return {
    el: root,
    draw(now, canStop) {
      const next = JSON.stringify([now.map((x) => [x.id, x.name]), canStop]);
      if (next === key) return;
      key = next;
      list = now;
      can = canStop;
      for (const id of [...stopping.keys()]) if (!list.some((x) => x.id === id)) forget(id);
      unsure(); // what it would stop is not what was asked about
      render();
    },
    close() { for (const id of [...stopping.keys()]) forget(id); unsure(); },
  };
}
