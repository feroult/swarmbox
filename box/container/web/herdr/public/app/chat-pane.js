// One conversation of the Chat on the page (docs/chat-mode.md, "The page"): what is drawn, the requests that wait, and what a person does in
// it. Its connection is chat-socket.js, its scroll chat-scroll.js, what it knows chat-model.js; its place in the Studio is chat.js.
import { el, copyText } from './dom.js';
import { state, agentLabel, dismissBoot } from './state.js';
import { t, has, errorText } from './i18n.js';
import { boxFetch, boxNow } from './box-call.js';
import { statBoxPathCached, openFilePreview } from './file-preview.js';
import { renderMermaidBlocks, followThemeChanges } from '../viewer/mermaid.js';
import { KEEP_ITEMS, blocksOf, childrenOf, createModel, promptHistory } from './chat-model.js';
import { ICONS, askEl, drawFold, drawItem, foldEl, seconds, setKids } from './chat-cards.js';
import { createComposer } from './chat-composer.js';
import { createChatScroll } from './chat-scroll.js';
import { createChatSocket } from './chat-socket.js';

const PAGE = 120;               // items a window starts with, and asks for each time a reader goes up
const PATH = /^((?:~?\/|\.{0,2}\/)?[\w.@+-]+(?:\/[\w.@+ -]+)*(?:\.\w{1,10}|\/)?)(?::(\d+)(?::\d+)?)?$/;

export function createPane(address, { openTerminal }) {
  const M = createModel();
  const nodes = new Map();      // item id -> its element
  const boxes = new Map();      // the key of a run of steps, or of a line of folded ones -> its element
  const unfolded = new Set();   // runs whose older steps the reader asked for
  const sending = new Map();    // messages of this page the box has not answered yet
  const sentHistory = [];       // prompts sent from this pane, so one stopped before echo stays recallable
  const askEls = new Map();
  let frame = 0;
  let loading = false;          // older items were asked for
  let turnAt = 0;
  let ticker = null;
  let litEl = null;
  let litTimer = 0;
  const clearLit = () => { clearTimeout(litTimer); litTimer = 0; if (litEl) { delete litEl.dataset.lit; litEl = null; } };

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
    else if (r.ok && !socket.lost) tell('');
    return r.ok || r.error === 'answered'; // answered from another window: its card is going
  }

  const composer = createComposer({
    id: address,
    info: () => M.info,
    call: ask,
    send,
    notice: (text) => tell(text),
    history: () => promptHistory({ items: M.items, wants: M.wants, sending, sent: sentHistory }),
    files: async (word) => {
      const r = await boxNow(`/api/chat/files?cwd=${encodeURIComponent(cwd())}&q=${encodeURIComponent(word)}`).catch(() => null);
      const d = r && r.ok ? await r.json().catch(() => null) : null;
      return (d && d.files) || [];
    },
  });
  const foot = el('div', { class: 'c-foot-area' }, down, el('div', { class: 'c-foot-in' }, asks, tasks, line, composer.el), live);
  const root = el('div', { class: 'chat-pane', 'data-chat': address }, scroll, older, foot);
  const reader = createChatScroll({ scroll, inner, root, foot, down }, {
    nearStart: () => { if (M.ready && M.before > 0 && !loading) loadOlder(); },
    toldEnd: () => { if (!matchMedia('(pointer: coarse)').matches) composer.focus(); },
  });
  const socket = createChatSocket(address, {
    query: () => ({ limit: String(PAGE), ...(M.n >= 0 ? { after: String(M.n), boot: M.boot } : {}) }),
    take: (o) => { M.apply(o); mark(); },
    lost: () => tell(t('chat.reconnecting'), el('span', { class: 'c-spin', 'aria-hidden': 'true' })),
    found: () => { tell(''); if (M.info.login) M.dirty.info = true; },
    gone: () => { M.gone = true; }, // its row leaves the list, and the Studio shows another
  });

  // The message shows in the conversation at once, by the name it will have there; the box may be away for a while (box-call.js waits)
  async function send(msg) {
    const id = crypto.randomUUID();
    if (msg.text && msg.text.trim()) sentHistory.push({ id, text: msg.text });
    sending.set(id, { id, text: msg.text, images: msg.images });
    M.dirty.wants = true;
    reader.toEnd();
    paint();
    const r = await call('prompt', { id, text: msg.text, ...(msg.images.length ? { images: msg.images.map(({ mime, data }) => ({ mime, data })) } : {}) });
    if (r.ok) { if (!socket.lost) tell(''); return; }
    sending.delete(id);
    const idx = sentHistory.findIndex((x) => x.id === id);
    if (idx >= 0) sentHistory.splice(idx, 1);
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
    settled: (md) => { if (md.querySelector('.sbv-md-mermaid[data-mermaid-state="pending"]')) { followThemeChanges(); renderMermaidBlocks(md).then(reader.sync); } },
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
        if (!open) return [line];
        const wrap = boxOf(`${r.fold}:kids`, () => el('div', { class: 'c-fold-kids' }));
        order(wrap, r.items.map(nodeOf));
        return [line, wrap];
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
    root.dataset.asking = askEls.size ? '1' : '0';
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
      if (reader.stuck && M.items.length > KEEP_ITEMS * 2 && M.shed()) mark();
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
      tell(t('chat.sign_in', { name: agentLabel(i.agent) }), el('button', { type: 'button', class: 'c-btn is-also', text: t('chat.open_terminal'), onClick: openTerminal }));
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
    if ((d.items.size || d.list) && feed.lastElementChild !== before) reader.grew();
    reader.sync();
  }

  // ---- older messages

  async function loadOlder(limit = PAGE) {
    const first = M.items[0];
    if (!first) return false;
    loading = true;
    older.hidden = false;
    let page = null;
    try {
      const r = await boxNow(url(`items?before=${encodeURIComponent(first.id)}&limit=${limit}`));
      page = r.ok ? await r.json() : null;
    } catch (_) { /* asked again at the next scroll */ }
    if (page && M.items[0] === first) {
      M.prepend(page);
      reader.keep(feed.firstElementChild, paint);
      loading = false; // only now: the page before this one is asked for from where the reader is
      older.hidden = true;
      return true;
    }
    setTimeout(() => { loading = false; older.hidden = true; reader.sync(); }, 3000);
    return false;
  }

  // To a message of the person (the last-prompt bar), through the older ones when the page let it go or never had it
  async function reveal(id) {
    clearLit();
    while (id && !root.hidden && !M.byId.has(id) && M.before > 0) {
      if (loading) await new Promise((r) => { setTimeout(r, 50); });
      else if (!await loadOlder(500)) break;
    }
    if (root.hidden) return false; // another tab was opened meanwhile
    paint();
    const e = nodes.get(id);
    if (!e || !e.isConnected) { tell(t('chat.failed')); return false; }
    reader.goTo(e);
    clearLit();
    litEl = e;
    e.dataset.lit = '1';
    litTimer = setTimeout(clearLit, 1600);
    return true;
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

  root.addEventListener('input', () => { state.lastTerminalKeyMs = Date.now(); }); // the person is at it (follow-tab.js)
  root.addEventListener('dragover', (e) => { if (e.dataTransfer && [...e.dataTransfer.types].includes('Files')) { e.preventDefault(); root.dataset.drop = '1'; } });
  root.addEventListener('dragleave', (e) => { if (!root.contains(e.relatedTarget)) delete root.dataset.drop; });
  root.addEventListener('drop', (e) => { delete root.dataset.drop; if (!e.dataTransfer || !e.dataTransfer.files.length) return; e.preventDefault(); composer.addPictures(e.dataTransfer.files); });

  return {
    address, root, composer, model: M,
    show() {
      root.hidden = false;
      socket.open();
      composer.grow();
      paint();
      reader.sync();
    },
    hide() { root.hidden = true; composer.closeMenu(); socket.close(); },
    reveal,
    revive: socket.revive,
    dispose() { socket.close(); reader.dispose(); clearInterval(ticker); clearLit(); root.remove(); },
    say: tell,
  };
}
