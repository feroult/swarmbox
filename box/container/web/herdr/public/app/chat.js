// The Chat in the Studio (docs/chat-mode.md, "The page"): a conversation in the place of the terminal, when the tab shown is a chat
// (its address is `cN` and its row's `kind` is "chat"). Each chat that was opened keeps its page, its scroll and what is being written,
// as a terminal keeps its pane; the socket of one is open only while it is shown, and goes on from the number of the last change it saw.
//
// The page follows the end while the reader is there, and never moves for a reader who went up (syncScroll).
import { el, copyText } from './dom.js';
import { state, dom, actions, agentLabel, dismissBoot } from './state.js';
import { t, has, errorText } from './i18n.js';
import { boxFetch, boxNow } from './box-call.js';
import { showTermToast } from './ui-chrome.js';
import { statBoxPathCached, openFilePreview } from './file-preview.js';
import { renderMermaidBlocks, followThemeChanges } from '../viewer/mermaid.js';
import { KEEP_ITEMS, blocksOf, childrenOf, createModel } from './chat-model.js';
import { ICONS, askEl, drawFold, drawItem, foldEl, icon, seconds, setKids } from './chat-cards.js';
import { createComposer, sweepDrafts } from './chat-composer.js';

const PAGE = 120;               // items a window starts with, and asks for each time a reader goes up
const PANES = 6;                // chats kept as they were left
const NEAR_END = 32;            // pixels from the end that count as being there
const RETRY_MS = [500, 1000, 2000, 4000, 8000, 15000];
const SILENT_MS = 20000;        // the gateway says something every 8 s (routes-chat.mjs): a connection silent for this long is dead
const SAY_LOST_MS = 1500;       // a connection lost for less than this is not told

const panes = new Map();        // address -> its pane
let shown = null;

export const isChatAddress = (address) => /^c\d+$/.test(address || '');
export const activeChat = () => (shown && !dom.chatViewEl.hidden ? shown : null);

// ---- one conversation

function createPane(address) {
  const M = createModel();
  const nodes = new Map();      // item id -> its element
  const boxes = new Map();      // the key of a run of steps, or of a line of folded ones -> its element
  const unfolded = new Set();   // runs whose older steps the reader asked for
  const sending = new Map();    // messages of this page the box has not answered yet
  const askEls = new Map();
  let ws = null;
  let tries = 0;
  let retryTimer = null;
  let lostTimer = null;
  let frame = 0;
  let stuck = true;             // the reader is at the end
  let lastTop = 0;
  let loading = false;          // older items were asked for
  let turnAt = 0;
  let ticker = null;
  let lost = false;
  let unseen = false;           // something came while the reader was up

  const feed = el('div', { class: 'c-feed' });
  const older = el('div', { class: 'c-older', hidden: '' }, el('span', { class: 'c-spin', 'aria-hidden': 'true' }), el('span', { text: t('chat.loading_older') }));
  const empty = el('div', { class: 'c-empty', hidden: '' });
  const wants = el('div', { class: 'c-wants' });
  const working = el('div', { class: 'c-working', hidden: '' }, el('span', { class: 'c-pulse', 'aria-hidden': 'true' }), el('span', { class: 'c-working-text' }), el('span', { class: 'c-working-time' }));
  const inner = el('div', { class: 'c-inner' }, empty, feed, wants, working);
  const scroll = el('div', { class: 'c-scroll', tabindex: '-1', role: 'log', 'aria-live': 'off', 'aria-label': t('chat.conversation') }, inner);
  const down = el('button', { type: 'button', class: 'c-down', hidden: '', title: t('chat.to_end'), 'aria-label': t('chat.to_end') });
  down.innerHTML = ICONS.chevron;
  const asks = el('div', { class: 'c-asks', hidden: '' });
  const tasks = el('div', { class: 'c-tasks', hidden: '' });
  const line = el('div', { class: 'c-line', role: 'status', hidden: '' });
  const live = el('div', { class: 'sr-only', role: 'status', 'aria-live': 'polite' });

  const cwd = () => M.info.cwd || '';
  const url = (what) => `/api/chat/chats/${address}/${what}`;

  // One call to the engine: whether it took it. A refusal is told in the line over the composer.
  async function call(what, body = {}) {
    let r;
    let data = {};
    try {
      r = await boxFetch(url(what), { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
      data = await r.json().catch(() => ({}));
    } catch (_) { return { ok: false, error: '', reason: t('chat.failed') }; }
    if (r.ok) return { ok: true, data };
    return { ok: false, error: data.error || '', reason: errorText(data, t('chat.failed')) };
  }
  const tell = (text, act = null) => {
    line.hidden = !text;
    line.replaceChildren(...(text ? [el('span', { text }), act, act ? null : closeOf()].filter(Boolean) : []));
  };
  const closeOf = () => { const b = el('button', { type: 'button', class: 'c-icon-btn', title: t('chat.dismiss'), 'aria-label': t('chat.dismiss'), onClick: () => tell('') }); b.innerHTML = ICONS.close; return b; };
  async function ask(what, body) {
    const r = await call(what, body);
    if (!r.ok && !['answered', 'sent'].includes(r.error)) tell(r.reason);
    else if (r.ok && !lost) tell('');
    return r.ok || r.error === 'answered'; // answered from another window: its card is going
  }

  const composer = createComposer({
    id: address,
    info: () => M.info,
    call: ask,
    send,
    notice: (text) => tell(text),
    files: async (word) => {
      const r = await boxNow(`/api/chat/files?cwd=${encodeURIComponent(cwd())}&q=${encodeURIComponent(word)}`).catch(() => null);
      const d = r && r.ok ? await r.json().catch(() => null) : null;
      return (d && d.files) || [];
    },
  });
  const foot = el('div', { class: 'c-foot-area' }, down, el('div', { class: 'c-foot-in' }, asks, tasks, line, composer.el), live);
  const root = el('div', { class: 'chat-pane', 'data-chat': address }, scroll, older, foot);

  // The message shows in the conversation at once, by the name it will have there; the box may be away for a while (box-call.js waits)
  async function send(msg) {
    const id = crypto.randomUUID();
    sending.set(id, { id, text: msg.text, images: msg.images });
    M.dirty.wants = true;
    toEnd();
    paint();
    const r = await call('prompt', { id, text: msg.text, ...(msg.images.length ? { images: msg.images.map(({ mime, data }) => ({ mime, data })) } : {}) });
    if (r.ok) { if (!lost) tell(''); return; }
    sending.delete(id);
    M.dirty.wants = true;
    composer.restore(msg);
    tell(`${t('chat.not_sent')} · ${r.reason}`);
    mark();
  }

  // ---- drawing, once a frame

  // A frame and a timer have numbers of their own: one given to the other's cancel ends somebody else's timer
  let late = 0;
  const mark = () => {
    if (frame || late) return;
    if (document.hidden) late = setTimeout(paint, 200); else frame = requestAnimationFrame(paint);
  };
  const ctx = {
    get cwd() { return cwd(); },
    get home() { return state.serverHomeDir || ''; },
    get denyWords() { return Boolean(M.info.can && M.info.can.deny_words); },
    picture: (id) => url(`images/${id}`),
    open: (path, extra = {}) => openFilePreview(path, { cwd: cwd(), ...extra }),
    redraw: (id) => { M.dirty.items.add(id); paint(); },
    settled: (md) => { if (md.querySelector('.sbv-md-mermaid[data-mermaid-state="pending"]')) { followThemeChanges(); renderMermaidBlocks(md).then(syncScroll); } },
  };

  function nodeOf(it) {
    let e = nodes.get(it.id);
    if (!e) { e = document.createElement('div'); nodes.set(it.id, e); drawItem(e, it, ctx); }
    return e;
  }
  const order = (host, list) => {
    list.forEach((x, i) => { if (host.children[i] !== x) host.insertBefore(x, host.children[i] || null); });
    while (host.children.length > list.length) host.lastChild.remove();
  };

  function layList() {
    const kids = childrenOf(M.items);
    for (const [parent, list] of kids) {
      const it = M.byId.get(parent);
      if (!it) continue;
      const e = nodeOf(it);
      const n = e.__kids ? e.__kids.children.length : 0;
      setKids(e, list.map(nodeOf));
      if (n !== list.length) drawItem(e, it, ctx);
    }
    const blocks = blocksOf(M.items, { turn: Boolean(M.info.turn) });
    const keep = new Set(M.byId.keys());
    for (const id of [...nodes.keys()]) if (!keep.has(id)) nodes.delete(id);
    const seen = new Set();
    const boxOf = (key, make) => { seen.add(key); if (!boxes.has(key)) boxes.set(key, make()); return boxes.get(key); };
    order(feed, blocks.map((b) => {
      if (!b.steps) {
        const e = nodeOf(b.items[0]);
        e.dataset.end = b.end ? '1' : '0';
        return e;
      }
      const list = boxOf(b.key, () => el('div', { class: 'c-steps' }));
      order(list, b.rows.flatMap((r) => {
        if (r.it) return [nodeOf(r.it)];
        const line = boxOf(r.fold, () => foldEl(() => {
          if (unfolded.has(r.fold)) unfolded.delete(r.fold); else unfolded.add(r.fold);
          M.dirty.list = true;
          paint();
        }));
        const open = unfolded.has(r.fold);
        drawFold(line, r.items, open);
        return [line, ...(open ? r.items.map(nodeOf) : [])];
      }));
      return list;
    }));
    for (const k of [...boxes.keys()]) if (!seen.has(k)) boxes.delete(k);
  }

  function drawWants() {
    for (const id of [...sending.keys()]) if (M.wants.has(id) || M.byId.has(id)) sending.delete(id);
    const row = (w, kept) => {
      const e = el('div', { class: 'c-user is-want' });
      drawItem(e, { id: w.id, type: 'user', text: w.text, images: w.images && w.images.length ? w.images : undefined, waiting: false }, ctx);
      const tag = el('span', { class: 'c-tag', text: t(kept ? 'chat.queued' : 'chat.sending') });
      if (kept) {
        tag.append(el('button', {
          type: 'button', class: 'c-link', text: t('chat.take_back'), onClick: async () => { if (await ask('unwant', { id: w.id })) { composer.restore({ text: w.text }); composer.focus(); } },
        }));
      }
      e.append(tag);
      return e;
    };
    wants.replaceChildren(...[...M.wants.values()].map((w) => row(w, true)), ...[...sending.values()].map((w) => row(w, false)));
  }

  function drawAsks() {
    for (const [id, e] of askEls) {
      if (M.asks.has(id)) continue;
      // answered here by a key or a click (its buttons are off then, so nothing has the focus): the person goes on writing. Not on a
      // phone, where that would bring the keyboard up.
      const had = e.contains(document.activeElement) || (e.dataset.sent && document.activeElement === document.body);
      e.remove();
      askEls.delete(id);
      if (had && !matchMedia('(pointer: coarse)').matches) composer.focus();
    }
    for (const a of M.asks.values()) {
      if (askEls.has(a.id)) continue; // one card per request, never made again: a finger may be on it
      const e = askEl(a, ctx, (body) => ask('answer', body));
      askEls.set(a.id, e);
      asks.append(e);
      live.textContent = `${t('chat.status_pending')}: ${e.querySelector('h3').textContent}`;
    }
    asks.hidden = !askEls.size;
    asks.dataset.more = askEls.size > 1 ? '1' : '0';
  }

  // The one line of what it is doing: `thinking`, `writing`, `tool:NAME`, `retry:N`, `stopping`, `compacting`
  function activityWords() {
    const a = M.info.activity || '';
    if (a.startsWith('tool:')) return t('chat.working'); // the step over it says which
    if (a.startsWith('retry:')) return t('chat.retrying', { n: a.slice(6) });
    return has(`chat.act_${a}`) ? t(`chat.act_${a}`) : t('chat.working');
  }
  const tick = () => { const s = Math.max(0, Math.round((Date.now() - turnAt) / 1000)); working.lastChild.textContent = s >= 3 ? seconds(s) : ''; };

  let wasTurn = false;
  function drawInfo() {
    const i = M.info;
    const turn = Boolean(i.turn) && !M.asks.size;
    if (i.turn && !wasTurn) turnAt = i.since && Date.now() - i.since > 0 && Date.now() - i.since < 86400000 ? i.since : Date.now();
    if (wasTurn && !i.turn) {
      live.textContent = t('chat.turn_over');
      if (stuck && M.items.length > KEEP_ITEMS * 2 && M.shed()) mark();
    }
    if (Boolean(i.turn) !== wasTurn) M.dirty.list = true;
    wasTurn = Boolean(i.turn);
    working.hidden = !turn;
    if (turn) { working.children[1].textContent = activityWords(); tick(); ticker ||= setInterval(tick, 1000); } else if (ticker) { clearInterval(ticker); ticker = null; }
    root.dataset.place = i.place || 'chat';
    tasks.hidden = !(i.tasks || []).length;
    const key = JSON.stringify(i.tasks || []);
    if (tasks.dataset.key !== key) {
      tasks.dataset.key = key;
      tasks.replaceChildren(...(i.tasks || []).map((x) => el('div', { class: 'c-task' }, el('span', { class: 'c-spin', 'aria-hidden': 'true' }), el('span', { class: 'c-task-name', text: t('chat.background', { name: x.name }), title: x.name }),
        i.can && i.can.tasks ? el('button', { type: 'button', class: 'c-link', text: t('chat.stop'), onClick: () => ask('task', { task: x.id }) }) : null)));
    }
    if (i.login) {
      tell(t('chat.sign_in', { name: agentLabel(i.agent) }), el('button', { type: 'button', class: 'c-btn is-also', text: t('chat.open_terminal'), onClick: () => openTerminal(address) }));
      line.dataset.login = '1';
    } else if (line.dataset.login) { delete line.dataset.login; tell(''); }
    composer.sync();
  }

  function drawEmpty() {
    const bare = M.ready && !M.items.length && !M.wants.size && !sending.size && !M.info.turn;
    empty.hidden = !bare;
    if (bare && !empty.firstChild) {
      empty.append(el('h2', { text: t('chat.empty_title', { name: agentLabel(M.info.agent) }) }), el('p', { text: t('chat.empty_text') }));
    }
  }

  function paint() {
    cancelAnimationFrame(frame);
    clearTimeout(late);
    frame = late = 0;
    if (!M.ready) return;
    const before = feed.lastElementChild;
    if (M.dirty.info || M.dirty.asks) drawInfo(); // it may ask for the list
    const d = M.take();
    if (d.all) { nodes.clear(); boxes.clear(); feed.replaceChildren(); }
    for (const id of d.items) { const e = nodes.get(id); const it = M.byId.get(id); if (e && it) drawItem(e, it, ctx); }
    // an item with no words yet has no place until its first ones; a step that ended may go behind "earlier steps"
    if (d.all || d.list || [...d.items].some((id) => { const it = M.byId.get(id); return it && (!nodes.has(id) || it.type === 'tool'); })) layList();
    if (d.wants || d.list || d.all) drawWants();
    if (d.asks || d.all) drawAsks();
    drawEmpty();
    if (d.all) dismissBoot();
    if (!stuck && (d.items.size || d.list) && feed.lastElementChild !== before) unseen = true;
    syncScroll();
  }

  // ---- the scroll

  const atEnd = () => scroll.scrollHeight - scroll.scrollTop - scroll.clientHeight <= NEAR_END;
  function syncScroll() {
    if (stuck) { scroll.scrollTop = scroll.scrollHeight; lastTop = scroll.scrollTop; unseen = false; }
    down.hidden = stuck || atEnd();
    down.dataset.unseen = unseen ? '1' : '0';
    older.hidden = !loading;
    if (M.ready && M.before > 0 && !loading && scroll.scrollTop < 500 && (!stuck || scroll.scrollHeight <= scroll.clientHeight + 200)) loadOlder();
  }
  const toEnd = () => { stuck = true; syncScroll(); };
  scroll.addEventListener('scroll', () => {
    const top = scroll.scrollTop;
    const left = scroll.scrollHeight - top - scroll.clientHeight;
    // A smooth wheel or a touchpad starts with a few pixels, still "at the end": the end holds the reader again only when they come back
    // down to it, or when the page grew shorter under them.
    if (Date.now() - wentUp < 400 && left > 0) stuck = false;
    else if (left <= 1 || (top > lastTop && atEnd())) stuck = true;
    else if (top < lastTop) stuck = false;
    lastTop = top;
    syncScroll();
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
  down.addEventListener('click', () => { toEnd(); if (!matchMedia('(pointer: coarse)').matches) composer.focus(); });
  const sizes = typeof ResizeObserver === 'function' ? new ResizeObserver(() => { if (stuck) syncScroll(); }) : null;
  if (sizes) { sizes.observe(scroll); sizes.observe(inner); }

  async function loadOlder() {
    const first = M.items[0];
    if (!first) return;
    loading = true;
    older.hidden = false;
    let page = null;
    try {
      const r = await boxNow(url(`items?before=${encodeURIComponent(first.id)}&limit=${PAGE}`));
      page = r.ok ? await r.json() : null;
    } catch (_) { /* asked again at the next scroll */ }
    if (page && M.items[0] === first) {
      M.prepend(page);
      // the line the reader is on stays where it is
      const mine = feed.firstElementChild;
      const was = mine ? mine.getBoundingClientRect().bottom : 0;
      scroll.style.overflowAnchor = 'none';
      const wasStuck = stuck;
      stuck = false;
      paint();
      if (wasStuck) toEnd();
      else if (mine && mine.isConnected) scroll.scrollTop += mine.getBoundingClientRect().bottom - was;
      lastTop = scroll.scrollTop;
      requestAnimationFrame(() => { scroll.style.overflowAnchor = ''; });
      loading = false; // only now: the page before this one is asked for from where the reader is
      older.hidden = true;
    } else setTimeout(() => { loading = false; syncScroll(); }, 3000);
  }

  // ---- the connection

  let heardAt = 0;
  let watch = null;
  function open() {
    clearTimeout(retryTimer);
    if (ws || M.gone) return;
    const q = new URLSearchParams({ limit: String(PAGE), ...(M.n >= 0 ? { after: String(M.n), boot: M.boot } : {}) });
    const s = new WebSocket(`${location.protocol === 'https:' ? 'wss:' : 'ws:'}//${location.host}/ws/chat/${address}?${q}`);
    ws = s;
    heardAt = Date.now();
    watch ||= setInterval(notHeard, 2000);
    s.onmessage = (e) => {
      if (ws !== s) return;
      heardAt = Date.now();
      let o;
      try { o = JSON.parse(e.data); } catch (_) { return; }
      if (o.op === 'beat') return;
      M.apply(o);
      if (o.op === 'hello') { tries = 0; found(); }
      mark();
    };
    s.onclose = (e) => {
      if (ws !== s) return;
      ws = null;
      if (e.code === 4404) { M.gone = true; return; } // its row leaves the list, and the Studio shows another
      if (shown === pane) again();
    };
  }
  function again() {
    lostTimer ||= setTimeout(() => { lost = true; tell(t('chat.reconnecting'), el('span', { class: 'c-spin', 'aria-hidden': 'true' })); }, SAY_LOST_MS);
    retryTimer = setTimeout(open, RETRY_MS[Math.min(tries++, RETRY_MS.length - 1)]);
  }
  // A phone that changes network leaves a connection open that carries nothing, and the browser may not say so for minutes
  function notHeard() {
    if (!ws || document.hidden || Date.now() - heardAt < SILENT_MS) return;
    const s = ws;
    ws = null;
    s.onmessage = s.onclose = null;
    s.close();
    again();
  }
  function found() {
    clearTimeout(lostTimer);
    lostTimer = null;
    if (lost) { lost = false; tell(''); if (M.info.login) M.dirty.info = true; }
  }
  function close() {
    clearTimeout(retryTimer);
    clearInterval(watch);
    watch = null;
    found();
    if (!ws) return;
    const s = ws;
    ws = null;
    s.onmessage = s.onclose = null;
    s.close();
  }

  // ---- clicks on what an answer holds

  scroll.addEventListener('click', async (e) => {
    const copy = e.target.closest('.sbv-copy-code');
    if (copy) {
      const pre = copy.closest('.sbv-md-codeblock')?.querySelector('pre');
      if (pre && await copyText(pre.textContent)) { const was = copy.textContent; copy.textContent = '✓'; setTimeout(() => { copy.textContent = was; }, 1400); }
      return;
    }
    const link = e.target.closest('a[href^="#"]');
    if (link) {
      e.preventDefault();
      const m = /^(.*?)(?:[:#]L?(\d+)(?:[-:].*)?)?$/.exec(link.dataset.localPath || '');
      if (m && m[1]) ctx.open(m[1], m[2] ? { line: Number(m[2]) } : {});
      return;
    }
    // `src/api.py:12` in an answer: the file, when there is one
    const code = e.target.closest('code');
    if (!code || code.closest('pre, a, button') || String(getSelection() || '')) return;
    const m = PATH.exec(code.textContent.trim());
    if (!m) return;
    const st = await statBoxPathCached(m[1], cwd(), '');
    if (st) ctx.open(m[1], m[2] ? { line: Number(m[2]) } : {});
  });
  scroll.addEventListener('mouseover', async (e) => {
    const code = e.target.closest('code');
    if (!code || code.dataset.path || code.closest('pre, a, button')) return;
    code.dataset.path = '0';
    const m = PATH.exec(code.textContent.trim());
    if (m && await statBoxPathCached(m[1], cwd(), '')) { code.dataset.path = '1'; code.title = t('chat.open_file'); }
  });

  const pane = {
    address, root, composer, model: M,
    show() {
      root.hidden = false;
      open();
      composer.grow();
      paint();
      syncScroll();
    },
    hide() { root.hidden = true; composer.closeMenu(); close(); },
    // back from the background: the socket may be dead without a word, and going on from a number costs nothing
    revive() { close(); tries = 0; open(); },
    dispose() { close(); if (sizes) sizes.disconnect(); clearInterval(ticker); root.remove(); },
    say: tell,
  };
  root.addEventListener('input', () => { state.lastTerminalKeyMs = Date.now(); }); // the person is at it (follow-tab.js)
  root.addEventListener('dragover', (e) => { if (e.dataTransfer && [...e.dataTransfer.types].includes('Files')) { e.preventDefault(); root.dataset.drop = '1'; } });
  root.addEventListener('dragleave', (e) => { if (!root.contains(e.relatedTarget)) delete root.dataset.drop; });
  root.addEventListener('drop', (e) => { delete root.dataset.drop; if (!e.dataTransfer || !e.dataTransfer.files.length) return; e.preventDefault(); composer.addPictures(e.dataTransfer.files); });
  return pane;
}
const PATH = /^((?:~?\/|\.{0,2}\/)?[\w.@+-]+(?:\/[\w.@+ -]+)*(?:\.\w{1,10}|\/)?)(?::(\d+)(?::\d+)?)?$/;

// ---- the Studio's side: which one is shown

export function showChat(address) {
  let pane = panes.get(address);
  if (shown && shown !== pane) shown.hide();
  if (!pane) {
    pane = createPane(address);
    dom.chatViewEl.append(pane.root);
  }
  panes.delete(address);
  panes.set(address, pane); // the newest last
  for (const [a, p] of panes) { if (panes.size <= PANES) break; if (p !== pane) { p.dispose(); panes.delete(a); } }
  shown = pane;
  dom.chatViewEl.hidden = false;
  dom.termWrapEl.hidden = true;
  dom.appEl.dataset.view = 'chat';
  state.ptyConnected = true; // no terminal is waited for: a chat says itself when its connection is lost
  pane.show();
  syncChatButton();
}

export function hideChat() {
  if (shown) shown.hide();
  shown = null;
  if (!dom.chatViewEl || dom.chatViewEl.hidden) { syncChatButton(); return; }
  dom.chatViewEl.hidden = true;
  dom.termWrapEl.hidden = false;
  dom.appEl.dataset.view = 'terminal';
  syncChatButton();
}

export function focusChat() {
  const pane = activeChat();
  if (pane) pane.composer.focus();
  return Boolean(pane);
}

// The rows of the box changed: what is gone goes, drafts too
export function chatRowsChanged() {
  if (!state.chatOn) { syncChatButton(); return; } // the engine is away: its chats are not gone, and the one shown says it is reconnecting
  const live = new Set(state.terminals.map((x) => x.address));
  for (const x of state.terminals) if (x.labels && x.labels['swarmbox.chat']) live.add(x.labels['swarmbox.chat']);
  for (const [a, p] of panes) if (!live.has(a)) { if (p === shown) shown = null; p.dispose(); panes.delete(a); }
  sweepDrafts(live);
  syncChatButton();
}

// The other view of a tab that is no longer there: a chat that went to a terminal, or the terminal it came back from
export function otherView(address) {
  if (isChatAddress(address)) return (state.terminals.find((x) => x.labels && x.labels['swarmbox.chat'] === address) || {}).address || '';
  const chat = lastOf.get(address);
  return chat && state.terminals.some((x) => x.address === chat) ? chat : '';
}
const lastOf = new Map(); // a terminal's address -> the chat it is

// A terminal of an agent with a Chat goes on in it, with its conversation
async function adopt(row) {
  dom.btnChatPlace.disabled = true;
  try {
    const argv = (row.foreground && row.foreground.argv) || [];
    const r = await boxFetch('/api/chat/chats/adopt', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ tab: row.address, argv }) });
    const d = await r.json().catch(() => ({}));
    if (!r.ok) { showTermToast(errorText(d, t('chat.failed')), 'error', 6000); return; }
    lastOf.set(row.address, d.id); // the Studio goes there when the list has it (app.js, otherView)
    if (state.terminals.some((x) => x.address === d.id)) actions.connectPty(d.id);
  } catch (_) {
    showTermToast(t('chat.failed'), 'error', 6000);
  } finally { dom.btnChatPlace.disabled = false; }
}

async function move(address, what) {
  dom.btnChatPlace.disabled = true;
  try {
    const r = await boxFetch(`/api/chat/chats/${address}/${what}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' });
    const d = await r.json().catch(() => ({}));
    if (!r.ok) { showTermToast(errorText(d, t('chat.failed')), 'error', 6000); return; }
    // its other view may be listed already; else the Studio goes there when it is (app.js, otherView)
    const to = what === 'chat' ? address : d.tab;
    if (to && state.terminals.some((x) => x.address === to)) actions.connectPty(to);
  } catch (_) {
    showTermToast(t('chat.failed'), 'error', 6000);
  } finally { dom.btnChatPlace.disabled = false; }
}
export const openTerminal = (address) => move(address, 'terminal');

// The button of the top bar: "Terminal" over a chat, "Chat" over the terminal of one
export function syncChatButton() {
  const b = dom.btnChatPlace;
  if (!b) return;
  for (const x of state.terminals) if (x.labels && x.labels['swarmbox.chat']) lastOf.set(x.address, x.labels['swarmbox.chat']);
  const row = state.terminals.find((x) => x.address === state.activeId);
  const chat = row && row.labels && row.labels['swarmbox.chat'];
  const here = isChatAddress(state.activeId);
  // any terminal of an agent that has a Chat can go there
  const kind = row && !here && row.labels && row.labels['swarmbox.agent'];
  if (kind && !known) chatAgents().then((l) => { if (l.length) syncChatButton(); });
  b.hidden = !(here || chat || (state.chatOn && kind && (known || []).some((a) => a.id === kind)));
  if (b.hidden) return;
  const words = t(here ? 'chat.open_terminal' : 'chat.back_to_chat');
  b.dataset.to = here ? 'terminal' : 'chat';
  b.title = t(here ? 'chat.open_terminal_title' : 'chat.back_to_chat_title');
  b.setAttribute('aria-label', words);
  b.lastElementChild.textContent = t(here ? 'chat.view_terminal' : 'chat.view_chat');
}

export function initChat() {
  if (!dom.btnChatPlace) return;
  dom.btnChatPlace.addEventListener('click', () => {
    if (isChatAddress(state.activeId)) { openTerminal(state.activeId); return; }
    const chat = lastOf.get(state.activeId);
    if (chat && state.terminals.some((x) => x.address === state.activeId && x.labels && x.labels['swarmbox.chat'])) { move(chat, 'chat'); return; }
    const row = state.terminals.find((x) => x.address === state.activeId);
    if (row) adopt(row);
  });
  let hiddenAt = 0;
  const back = () => { if (shown && hiddenAt && Date.now() - hiddenAt > 4000) shown.revive(); hiddenAt = 0; };
  document.addEventListener('visibilitychange', () => { if (document.hidden) hiddenAt = Date.now(); else back(); });
  // back in the window with nothing focused (an Alt+Tab, a panel that closed): the keys are the chat's
  window.addEventListener('focus', () => {
    if (shown && !dom.chatViewEl.hidden && (!document.activeElement || document.activeElement === document.body) && !matchMedia('(pointer: coarse)').matches) shown.composer.focus();
  });
  window.addEventListener('online', () => { if (shown) shown.revive(); });
}

// ---- the agents with a chat, for the New agent box

let known = null;
export async function chatAgents() {
  if (!state.chatOn) return [];
  if (known) return known;
  const r = await boxNow('/api/chat/agents').catch(() => null);
  const d = r && r.ok ? await r.json().catch(() => null) : null;
  if (d && Array.isArray(d.agents)) known = d.agents;
  return known || [];
}
export async function pastChats(agent, cwd) {
  const r = await boxNow(`/api/chat/past?agent=${encodeURIComponent(agent)}&cwd=${encodeURIComponent(cwd)}`).catch(() => null);
  const d = r && r.ok ? await r.json().catch(() => null) : null;
  return (d && d.past) || [];
}
const VIEW_KEY = 'swarmbox-herdr-agent-view';
export const preferredView = () => { try { return localStorage.getItem(VIEW_KEY) === 'chat' ? 'chat' : 'terminal'; } catch (_) { return 'terminal'; } };
export const rememberView = (v) => { try { localStorage.setItem(VIEW_KEY, v); } catch (_) { /* a private window */ } };
