// One conversation of the Chat on the page (box/docs/chat-mode.md, "The page"): what is drawn, the requests that wait, and what a person does in
// it. Its connection is chat-socket.js, its scroll chat-scroll.js, what it knows chat-model.js; its place in the Studio is chat.js.
import { el, copyText } from './dom.js';
import { state, actions, agentLabel, dismissBoot } from './state.js';
import { t } from './i18n.js';
import { pixelIconHtml } from './icons.js';
import { api, newRequest } from './box-api.js';
import { findFiles } from './box-files.js';
import { pathOf } from './box-rows.js';
import { change } from './box-tabs.js';
import { theFeed } from './feed.js';
import { statBoxPathCached, openFilePreview } from './file-preview.js';
import { renderMermaidBlocks, followThemeChanges } from '../viewer/mermaid.js';
import { KEEP_ITEMS, blocksOf, childrenOf, createModel, promptHistory } from './chat-model.js';
import { ICONS, askEl, drawFold, drawItem, foldEl, seconds, setKids, shineEl } from './chat-cards.js';
import { createComposer } from './chat-composer.js';
import { createChatScroll } from './chat-scroll.js';
import { createTurns } from './chat-turns.js';
import { createChatSocket } from './chat-socket.js';

const PATH = /^((?:~?\/|\.{0,2}\/)?[\w.@+-]+(?:\/[\w.@+ -]+)*(?:\.\w{1,10}|\/)?)(?::(\d+)(?::\d+)?)?$/;

/** `session`: its id; openTerminal(): the person wants it in its terminal. */
export function createPane(session, { openTerminal }) {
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
  const older = el('div', { class: 'c-older', hidden: '' }, shineEl(t('chat.loading_older')));
  const empty = el('div', { class: 'c-empty', hidden: '' });
  const wants = el('div', { class: 'c-wants' });
  const working = el('div', { class: 'c-working' });           // under the message that began the turn, for how long
  const doing = el('div', { class: 'c-doing', hidden: '' }, shineEl('')); // at the end, only what no step says
  const inner = el('div', { class: 'c-inner' }, empty, feed, wants, doing);
  const scroll = el('div', { class: 'c-scroll', tabindex: '-1', role: 'log', 'aria-live': 'off', 'aria-label': t('chat.conversation') }, inner);
  const down = el('button', { type: 'button', class: 'c-down', hidden: '', title: t('chat.to_end'), 'aria-label': t('chat.to_end') });
  down.innerHTML = ICONS.chevron;
  const asks = el('div', { class: 'c-asks', hidden: '' });
  const tasks = el('div', { class: 'c-tasks', hidden: '' });
  const line = el('div', { class: 'c-line', role: 'status', hidden: '' });
  const live = el('div', { class: 'sr-only', role: 'status', 'aria-live': 'polite' });

  const about = () => theFeed().facts.sessions.get(session) || {};
  const cwd = () => (about().folder ? pathOf(about().folder, state.serverHomeDir) : '');
  // what the composer and the lines read: the live state of the conversation, and what its agent can do
  const info = () => {
    const { agent = '', state: st = '' } = about();
    const { can = [], modes = [] } = state.agentReg.byId.get(agent) || {};
    return { ...M.live, agent, modes, can: new Set(can), login: st === 'login_needed' };
  };

  // where the agent works, for the line under the composer: its worktree (a press opens its state) or its folder and branch
  const place = () => {
    const row = (state.terminals || []).find((x) => x.session === session);
    const { labels = {}, repo = null } = row || {};
    if (labels['swarmbox.worktree']) {
      const name = (labels['swarmbox.branch'] || 'worktree').replace(/^sb\//, '');
      return { text: t('chat.where_worktree', { name }), title: cwd(), open: () => actions.openWorktreePopover?.(row.address) };
    }
    return { text: [cwd().split('/').filter(Boolean).pop(), repo && repo.branch].filter(Boolean).join(' · '), title: cwd() };
  };

  // One call to the box: whether it took it. A refusal is told in the line over the composer.
  async function call(method, where, body) {
    try { return { ok: true, data: await change(method, `/${session}${where}`, body) }; } catch (err) {
      const { error = '' } = err.data || {};
      return { ok: false, error, reason: (error && err.message) || t('chat.failed') };
    }
  }
  const tell = (text, act = null, live = false) => {
    line.hidden = !text;
    line.replaceChildren(...(text ? [live ? el('span', {}, shineEl(text)) : el('span', { text }), act, act || live ? null : closeOf()].filter(Boolean) : []));
  };
  const closeOf = () => { const b = el('button', { type: 'button', class: 'c-icon-btn', title: t('chat.dismiss'), 'aria-label': t('chat.dismiss'), onClick: () => tell('') }); b.innerHTML = ICONS.close; return b; };
  async function ask(method, where, body) {
    const r = await call(method, where, body);
    if (!r.ok && !['already_answered', 'sent'].includes(r.error)) tell(r.reason);
    else if (r.ok && !socket.lost) tell('');
    return r.ok || r.error === 'already_answered'; // answered from another window: its card is going
  }
  const act = (action, more = {}) => ask('POST', '/actions', { action, ...more });

  const composer = createComposer({
    id: session,
    info,
    place,
    set: (values) => ask('PATCH', '', values),
    stop: () => act('stop'),
    send,
    notice: (text) => tell(text),
    history: () => promptHistory({ items: M.items, queue: M.queue, sending, sent: sentHistory }),
    files: (word) => findFiles(cwd(), word).catch(() => []),
  });
  const foot = el('div', { class: 'c-foot-area' }, down, el('div', { class: 'c-foot-in' }, asks, tasks, line, composer.el), live);
  const root = el('div', { class: 'chat-pane', 'data-chat': session }, scroll, older, foot);
  const reader = createChatScroll({ scroll, inner, root, foot, down }, {
    nearStart: () => { if (M.ready && M.before > 0 && !loading) loadOlder(); },
    toldEnd: () => { if (!matchMedia('(pointer: coarse)').matches) composer.focus(); },
  });
  const turns = createTurns({ scroll, nodeOf: (id) => nodes.get(id), atEnd: () => reader.stuck, go: (id) => { reveal(id); } });
  scroll.after(turns.root);
  const socket = createChatSocket(session, {
    after: () => M.cursor,
    take: (o) => { M.apply(o); mark(); },
    lost: () => tell(t('chat.reconnecting'), null, true),
    found: () => { tell(''); M.dirty.live = true; mark(); },
    gone: () => { M.gone = true; }, // its row leaves the list, and the Studio shows another
  });

  // The message shows in the conversation at once, by the name it will have there; the box may be away for a while (box-call.js waits)
  async function send(msg) {
    const request = newRequest();
    const { id } = request;
    if (msg.text && msg.text.trim()) sentHistory.push({ id, text: msg.text });
    sending.set(id, { id, text: msg.text, images: msg.images });
    M.dirty.queue = true;
    reader.toEnd();
    paint();
    const r = await call('POST', '/messages', { request, content: { text: msg.text, images: msg.images.map(({ mime, data }) => ({ mime, data })) }, when: 'now' });
    if (r.ok) { if (!socket.lost) tell(''); return; }
    sending.delete(id);
    const idx = sentHistory.findIndex((x) => x.id === id);
    if (idx >= 0) sentHistory.splice(idx, 1);
    M.dirty.queue = true;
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
    get denyWords() { return info().can.has('deny_words'); },
    picture: (id) => `/box/v1/sessions/${session}/images/${id}`,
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
    // what goes, goes first: the ones that stay are not moved, so a press on one is not lost
    const stay = new Set(list);
    for (const x of [...host.children]) if (!stay.has(x)) x.remove();
    list.forEach((x, i) => { if (host.children[i] !== x) host.insertBefore(x, host.children[i] || null); });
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
    const blocks = blocksOf(M.items, { turn: Boolean(M.live.turn) });
    const keep = new Set(M.byId.keys());
    for (const id of [...nodes.keys()]) if (!keep.has(id)) nodes.delete(id);
    const seen = new Set();
    const boxOf = (key, make) => { seen.add(key); if (!boxes.has(key)) boxes.set(key, make()); return boxes.get(key); };
    const rows = blocks.map((b) => {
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
    });
    if (M.live.turn) rows.splice(blocks.findLastIndex((b) => !b.steps && b.items[0].type === 'user') + 1, 0, working);
    order(feed, rows);
    for (const k of [...boxes.keys()]) if (!seen.has(k)) boxes.delete(k);
  }

  function drawWants() {
    for (const id of [...sending.keys()]) if (M.has(id)) sending.delete(id);
    const row = (w, kept) => {
      const e = el('div');
      drawItem(e, { id: w.message_id || w.id, type: 'user', text: w.text, images: w.images || [] }, ctx);
      e.classList.add('is-want');
      const tag = el('span', { class: 'c-tag', text: t(kept ? 'chat.queued' : 'chat.sending') });
      if (kept) {
        tag.append(el('button', {
          type: 'button', class: 'c-link', text: t('chat.take_back'), onClick: async () => { if (await act('unqueue', { message_id: w.message_id })) { composer.restore({ text: w.text }); composer.focus(); } },
        }));
      }
      e.append(tag);
      return e;
    };
    wants.replaceChildren(...[...M.queue.values()].map((w) => row(w, true)), ...[...sending.values()].map((w) => row(w, false)));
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
      const e = askEl(a, ctx, (body) => ask('POST', '/answers', body));
      askEls.set(a.id, e);
      asks.append(e);
      live.textContent = `${t('chat.status_pending')}: ${e.querySelector('h3').textContent}`;
    }
    asks.hidden = !askEls.size;
    asks.dataset.more = askEls.size > 1 ? '1' : '0';
    root.dataset.asking = askEls.size ? '1' : '0';
  }

  // What it does that shows nowhere else: `retry:N`, `stopping`, `compacting`; '' for the rest (`thinking`, `writing`, `tool:NAME`)
  function doingWords() {
    const a = M.live.activity || '';
    if (a.startsWith('retry:')) return t('chat.retrying', { n: a.slice(6) });
    return a === 'stopping' ? t('chat.act_stopping') : a === 'compacting' ? t('chat.act_compacting') : '';
  }
  const tick = () => { const s = Math.max(0, Math.round((Date.now() - turnAt) / 1000)); working.textContent = s ? t('chat.working_for', { time: seconds(s) }) : t('chat.working'); };

  let wasTurn = false;
  function drawInfo() {
    const i = info();
    const turn = Boolean(i.turn);
    const since = Date.now() - Date.parse(i.since || '');
    if (i.turn && !wasTurn) turnAt = since > 0 && since < 86400000 ? Date.now() - since : Date.now();
    if (wasTurn && !i.turn) {
      live.textContent = t('chat.turn_over');
      if (reader.stuck && M.items.length > KEEP_ITEMS * 2 && M.shed()) mark();
    }
    if (Boolean(i.turn) !== wasTurn) M.dirty.list = true;
    wasTurn = Boolean(i.turn);
    const words = turn && !M.asks.size ? doingWords() : '';
    doing.hidden = !words;
    doing.firstChild.textContent = words;
    if (turn) { tick(); ticker ||= setInterval(tick, 1000); } else if (ticker) { clearInterval(ticker); ticker = null; }
    tasks.hidden = !(i.tasks || []).length;
    const key = JSON.stringify(i.tasks || []);
    if (tasks.dataset.key !== key) {
      tasks.dataset.key = key;
      tasks.replaceChildren(...(i.tasks || []).map((x) => el('div', { class: 'c-task' }, el('span', { class: 'c-task-name', title: x.name }, shineEl(t('chat.background', { name: x.name }))),
        i.can.has('tasks') ? el('button', { type: 'button', class: 'c-link', text: t('chat.stop'), onClick: () => act('stop_task', { task_id: x.id }) }) : null)));
    }
    if (i.login) {
      tell(t('chat.sign_in', { name: agentLabel(i.agent) }), el('button', { type: 'button', class: 'c-btn', text: t('chat.open_terminal'), onClick: openTerminal }));
      line.dataset.login = '1';
    } else if (line.dataset.login) { delete line.dataset.login; tell(''); }
    composer.sync();
  }

  function drawEmpty() {
    const bare = M.ready && !M.items.length && !M.queue.size && !sending.size && !M.live.turn;
    empty.hidden = !bare;
    const name = agentLabel(about().agent);
    if (bare && empty.dataset.agent !== name) {
      empty.dataset.agent = name;
      const face = el('span', { class: 'win-ico', 'aria-hidden': 'true' });
      face.innerHTML = pixelIconHtml(about().agent);
      empty.replaceChildren(face, el('h2', { text: t('chat.empty_title', { name }) }), el('p', { text: t('chat.empty_text') }));
    }
  }

  function paint() {
    cancelAnimationFrame(frame);
    clearTimeout(late);
    frame = late = 0;
    if (!M.ready) return;
    const before = feed.lastElementChild;
    if (M.dirty.live || M.dirty.asks) drawInfo(); // it may ask for the list
    const d = M.take();
    if (d.all) { nodes.clear(); boxes.clear(); feed.replaceChildren(); }
    for (const id of d.items) { const e = nodes.get(id); const it = M.byId.get(id); if (e && it) drawItem(e, it, ctx); }
    // an item with no words yet has no place until its first ones; a step that ended may go behind "earlier steps"
    if (d.all || d.list || [...d.items].some((id) => { const it = M.byId.get(id); return it && (!nodes.has(id) || it.type === 'tool' || it.type === 'thought'); })) layList();
    if (d.queue || d.list || d.all) drawWants();
    if (d.asks || d.all) drawAsks();
    drawEmpty();
    if (d.all || d.list) turns.draw(M.items);
    if (d.all) dismissBoot();
    if ((d.items.size || d.list) && feed.lastElementChild !== before) reader.grew();
    reader.sync();
  }

  // ---- older messages

  async function loadOlder() {
    const first = M.items[0];
    if (!first) return false;
    loading = true;
    older.hidden = false;
    let page = null;
    try { page = await api('GET', `/box/v1/sessions/${session}/conversation?before=${encodeURIComponent(first.id)}`, undefined, { now: true }); } catch (_) { /* asked again at the next scroll */ }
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

  // To a message of the person (the list of earlier prompts), through the older ones when the page let it go or never had it
  async function reveal(id) {
    clearLit();
    while (id && !root.hidden && !M.byId.has(id) && M.before > 0) {
      if (loading) await new Promise((r) => { setTimeout(r, 50); });
      else if (!await loadOlder()) break;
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
    session, root, composer, model: M,
    /** The box says something new of the session: its folder, or that its agent has to log in. */
    renew() { M.dirty.live = true; mark(); },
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
    dispose() { socket.close(); reader.dispose(); turns.dispose(); clearInterval(ticker); clearLit(); root.remove(); },
    say: tell,
  };
}
