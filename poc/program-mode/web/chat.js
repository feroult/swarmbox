// The page: one stream from the engine, folded the same way for every agent. Nothing here knows which agent it shows, but its letter.
import { renderMarkdown as studioMarkdown } from '/viewer/markdown.js';

// The Studio's reader never ends on a heading with no words yet ("## "), which every streamed answer has for a moment.
const renderMarkdown = (t, dir) => studioMarkdown(t.replace(/^#{1,6}[ \t]*$/gm, ''), dir);
document.addEventListener('click', (e) => { const b = e.target.closest('.sbv-copy-code'); if (b) navigator.clipboard?.writeText(b.closest('.sbv-md-codeblock').querySelector('pre').textContent).then(() => { b.textContent = '✓'; }); });

const $ = (id) => document.getElementById(id); const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };
let chats = new Map(); let agents = {}; let cur = sessionStorage.chat || localStorage.chat || null; let boot = ''; let n = -1; let es; let items = new Map(); let asks = new Map(); let info = {}; let pics = [];
const nodes = new Map(); const dirty = new Set(); let frame = 0; let stuck = true;
const toast = (t) => { $('toast').textContent = t; $('toast').hidden = false; clearTimeout(toast.t); toast.t = setTimeout(() => { $('toast').hidden = true; }, 5000); };
async function post(path, body = {}) { try { const r = await fetch(`/api/${path}`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) }); const o = await r.json(); if (!r.ok) throw new Error(o.error); return o; } catch (e) { toast(e.message); return null; } }
const call = (what, body) => post(`${what}/${cur}`, body);

function connect() {
  clearTimeout(connect.t); if (es) { es.onclose = es.onmessage = null; es.close(); }
  const w = new WebSocket(`${location.protocol === 'https:' ? 'wss' : 'ws'}://${location.host}/api/stream?s=${cur || ''}&after=${n}&boot=${boot}`); es = w;
  w.onopen = () => { $('conn').textContent = ''; $('conn').className = ''; }; w.onmessage = (m) => got(JSON.parse(m.data));
  w.onclose = () => { $('conn').textContent = 'Reconnecting…'; $('conn').className = 'bad'; connect.t = setTimeout(connect, 1000); };
}
document.addEventListener('visibilitychange', () => { if (!document.hidden && es?.readyState !== 1) connect(); });
function show(id) { if (id !== cur) keepDraft(); cur = id; sessionStorage.chat = localStorage.chat = id || ''; n = -1; stuck = true; items = new Map(); asks = new Map(); info = {}; for (const e of nodes.values()) e.remove(); nodes.clear(); $('talk').textContent = ''; $('asks').textContent = ''; document.body.classList.remove('drawer'); $('text').value = localStorage[`draft:${id}`] || ''; grow(); side(); connect(); }
const keepDraft = () => { if (cur) localStorage[`draft:${cur}`] = $('text').value; };

function got(o) {
  if (o.n) n = o.n;
  switch (o.op) {
    case 'chats': chats = new Map(o.chats.map((c) => [c.id, c])); agents = o.agents; boot = o.boot; if (!chats.has(cur)) { const first = [...chats.keys()][0]; if (first) { show(first); return; } cur = null; head(); } side(); break;
    case 'chat': if (o.chat.gone) { chats.delete(o.chat.id); if (o.chat.id === cur) { const f = [...chats.keys()][0] || null; show(f); } } else chats.set(o.chat.id, o.chat); side(); break;
    case 'all': n = o.n; for (const e of nodes.values()) e.remove(); nodes.clear(); $('talk').textContent = ''; items = new Map(o.items.map((i) => [i.id, i])); asks = new Map(o.asks.map((a) => [a.id, a])); info = o.info; for (const i of items.keys()) dirty.add(i); paint(); head(); drawAsks(); break;
    case 'set': { const i = items.get(o.id); if (i) Object.assign(i, o.patch); else items.set(o.id, { id: o.id, at: o.at, ...o.patch }); mark(o.id); break; }
    case 'append': { const i = items.get(o.id); if (i) { i[o.field] = (i[o.field] || '') + o.text; mark(o.id); } break; }
    case 'info': Object.assign(info, o.patch); head(); break;
    case 'ask': asks.set(o.ask.id, o.ask); drawAsks(); break;
    case 'unask': asks.delete(o.id); drawAsks(); break;
    case 'wipe': items = new Map(); for (const e of nodes.values()) e.remove(); nodes.clear(); break;
    default:
  }
}
const mark = (id) => { dirty.add(id); frame ||= document.hidden ? setTimeout(paint, 120) : requestAnimationFrame(paint); }; document.addEventListener('visibilitychange', () => { if (frame) paint(); });

// The conversation: a node per item, painted again only when its item changed, once a frame.
function paint() {
  frame = 0; if (items.size) $('talk').querySelector('.empty')?.remove();
  for (const id of dirty) {
    const i = items.get(id); if (!i) continue; let e = nodes.get(id);
    if (!e) { e = el(i.type === 'tool' || i.type === 'thought' ? 'details' : 'div'); nodes.set(id, e); const host = i.parent && nodes.get(i.parent); if (host) { let k = host.querySelector(':scope > .kids'); if (!k) { k = el('div', 'kids'); host.append(k); host.open = true; } k.append(e); } else $('talk').append(e); }
    (DRAW[i.type] || DRAW.notice)(e, i);
  }
  dirty.clear(); if (stuck) $('scroll').scrollTop = 1e9; else $('down').hidden = false;
  if (!items.size && !$('talk').firstChild) $('talk').append(el('p', 'empty', cur ? 'Say what you need.' : 'No agent yet. Start one.'));
}
const VERB = { read: 'Read', edit: 'Edit', execute: 'Run', search: 'Search', fetch: 'Fetch', agent: 'Helper', question: 'Question', plan: 'Plan', mcp: 'Tool' };
const WORD = { running: 'running', writing: 'writing', pending: 'waiting for you', denied: 'denied', failed: 'failed', stopped: 'stopped' };
const short = (p) => (p || '').replace(`${info.cwd}/`, '');
const DRAW = {
  user(e, i) { e.className = `user${i.waiting ? ' wait' : ''}`; e.textContent = ''; for (const p of i.images || []) { const g = el('img'); g.src = p; g.alt = 'Picture sent'; e.append(g); } e.append(i.text || ''); if (i.waiting) e.append(el('span', 'q', 'Queued')); },
  text(e, i) { e.className = `md${i.live ? ' live' : ''}`; e.innerHTML = renderMarkdown(i.text || '', info.cwd); },
  thought(e, i) { e.className = 'thought'; e.innerHTML = ''; const s = el('summary', '', i.live ? 'Thinking…' : 'Thought'); const d = el('div', 'md'); d.innerHTML = renderMarkdown(i.text || '', info.cwd); e.append(s, d); },
  plan(e, i) { e.className = ''; const l = el('ul', 'steps'); for (const s of i.steps) l.append(el('li', s.status, s.text)); e.replaceChildren(l); },
  notice(e, i) { e.className = `notice ${i.level || ''}`; e.textContent = i.text; },
  tool(e, i) {
    const kids = e.querySelector(':scope > .kids'); e.className = `tool ${i.status}`; const s = el('summary'); s.append(el('span', 'what', VERB[i.kind] || i.name)); if (i.title && i.title !== i.name) s.append(el('code', '', short(i.title)));
    const r = el('span', `r ${i.status}`, WORD[i.status] ? `${WORD[i.status]}${i.seconds ? ` ${Math.round(i.seconds)} s` : ''}` : ''); if (i.diffs && i.status === 'done') r.innerHTML = count(i.diffs); s.append(r); const body = [s];
    if (i.status === 'pending') { if (kids) body.push(kids); e.replaceChildren(...body); return; } // the card below shows it
    if (i.answers) for (const [q, a] of Object.entries(i.answers)) body.push(el('div', 'out', `${q}\n→ ${a}`)); else if (i.kind === 'plan') { const d = el('div', 'md out'); d.innerHTML = renderMarkdown(i.input?.plan || i.output || '', ''); body.push(d); } else if (i.diffs) { body.push(...i.diffs.map(diff)); if (i.status === 'failed' && i.output) body.push(el('div', 'out', i.output)); } else { if (i.status === 'writing' && i.typing) body.push(el('div', 'out', i.typing.slice(-1500))); else if (i.kind !== 'execute' && i.input && !['read', 'search', 'agent'].includes(i.kind)) body.push(el('div', 'out', JSON.stringify(i.input, null, 1))); if (i.kind === 'execute' && i.input) body.push(el('div', 'out', `$ ${i.input.command || i.input.CommandLine || i.title}`)); if (i.output) body.push(el('div', 'out', i.output)); }
    for (const p of i.images || []) { const g = el('img'); g.src = p; g.alt = ''; body.push(g); }
    if (kids) body.push(kids); e.replaceChildren(...body); if (!e.dataset.set && (i.diffs || i.answers)) { e.open = true; e.dataset.set = 1; }
  },
};
const count = (ds) => { let p = 0; let m = 0; for (const d of ds) for (const h of d.hunks) for (const l of h.lines) { if (l[0] === '+') p += 1; else if (l[0] === '-') m += 1; } return `<span class="add">+${p}</span> <span class="del">−${m}</span>`; };
function diff(d) {
  const e = el('div', 'diff'); const h = el('header'); h.append(el('span', '', short(d.path))); const c = el('i'); c.innerHTML = count([d]); h.append(c); const box = el('div', 'lines'); const w = el('div'); box.append(w); let left = 600;
  d.hunks.forEach((k, j) => { if (j) w.append(el('div', 'gap', '⋯')); let o = k.oldStart; let a = k.newStart; for (const l of k.lines) { if ((left -= 1) < 0) return; const r = el('div', `ln ${l[0] === '+' ? 'p' : l[0] === '-' ? 'm' : ''}`); r.append(el('u', '', k.oldStart || k.newStart ? (l[0] === '-' ? o : a) : ''), l); w.append(r); if (l[0] !== '+') o += 1; if (l[0] !== '-') a += 1; } }); if (left < 0) w.append(el('div', 'gap', `${-left} lines more`)); e.append(h, box); return e;
}

// What waits for the person.
function drawAsks() {
  const host = $('asks'); for (const e of [...host.children]) if (!asks.has(e.dataset.id)) e.remove();
  for (const a of asks.values()) {
    if ([...host.children].some((e) => e.dataset.id === a.id)) continue; const e = el('div', 'ask'); e.dataset.id = a.id; const opts = el('div', 'opts'); const answer = (b) => { for (const x of opts.children) x.disabled = true; call('answer', { ask: a.id, ...b }).then((r) => { if (!r) for (const x of opts.children) x.disabled = false; }); };
    if (a.kind === 'question') {
      const picked = {}; const free = {}; const ok = el('button', 'yes', 'Answer'); ok.disabled = true; const ready = () => { ok.disabled = !a.questions.every((q) => picked[q.id]?.length || free[q.id]?.value.trim()); };
      for (const q of a.questions) { e.append(el('h4', '', q.text)); picked[q.id] = []; const list = el('div'); list.setAttribute('role', q.multi ? 'group' : 'radiogroup'); for (const o of q.options) { const b = el('button', 'choice'); b.type = 'button'; b.setAttribute('role', q.multi ? 'checkbox' : 'radio'); b.setAttribute('aria-checked', 'false'); const t = el('span', '', o.label); if (o.about) t.append(el('small', '', o.about)); b.append(t); b.onclick = () => { const on = picked[q.id].includes(o.id); picked[q.id] = q.multi ? (on ? picked[q.id].filter((x) => x !== o.id) : [...picked[q.id], o.id]) : [o.id]; [...list.children].forEach((c, j) => c.setAttribute('aria-checked', picked[q.id].includes(q.options[j].id))); ready(); }; list.append(b); } e.append(list); if (q.free) { const f = el('input'); f.placeholder = q.options.length ? 'Or in your own words' : 'Your answer'; f.setAttribute('aria-label', f.placeholder); f.oninput = ready; f.onkeydown = (k) => { if (k.key === 'Enter') { k.preventDefault(); if (!ok.disabled) ok.click(); } }; free[q.id] = f; e.append(f); } }
      ok.onclick = () => answer({ answers: Object.fromEntries(a.questions.map((q) => { const w = free[q.id]?.value.trim(); return [q.id, w ? (q.multi ? [...picked[q.id], w] : w) : q.multi ? picked[q.id] : picked[q.id][0]]; })) }); const no = el('button', '', 'Skip'); no.onclick = () => answer({ option: 'cancel' }); opts.append(ok, no);
    } else {
      e.append(el('h4', '', a.kind === 'plan' ? 'Go on with this plan?' : a.command ? 'Run this command?' : a.diffs ? 'Change this file?' : `Use ${a.name}?`)); if (a.why) e.append(el('small', '', a.why)); if (a.command) e.append(el('pre', '', a.command)); else if (a.diffs) e.append(...a.diffs.map(diff)); else if (a.kind === 'plan') { const d = el('div', 'md'); d.innerHTML = renderMarkdown(a.text, ''); e.append(d); } else e.append(el('pre', '', a.title));
      for (const o of a.options) { const b = el('button', o.id === 'deny' || o.bad ? '' : 'yes', o.label); b.onclick = () => answer({ option: o.id }); opts.append(b); }
    }
    e.append(opts); host.append(e);
  }
  if (stuck) $('scroll').scrollTop = 1e9;
}

const cards = new Map(); // a card is made again only when it changed: a finger may be on it
function card(c) {
  const a = c.asks[0]; const on = c.id === cur; const line = a ? (a.kind === 'question' ? a.questions[0].text : a.kind === 'plan' ? 'A plan to approve' : a.title.replace(`${c.cwd}/`, '')) : c.status === 'terminal' ? 'In the terminal' : c.status === 'working' ? c.activity || 'Working' : c.last;
  const key = JSON.stringify([on, c.status, c.title, line, a?.id]); const old = cards.get(c.id); if (old?.key === key) return old.e;
  const e = el('div', `chat ${on ? 'on' : ''} ${c.status}`); e.dataset.id = c.id; e.tabIndex = 0; e.setAttribute('role', 'button'); const l = el('div', 'l1'); l.append(el('span', `face ${c.agent}`, c.agent === 'claude' ? 'C' : 'A'), el('b', '', c.title), el('span', `st ${c.status}`)); e.append(l, el('p', '', line));
  e.onclick = () => { if (c.id !== cur) show(c.id); else document.body.classList.remove('drawer'); }; e.onkeydown = (k) => { if (k.key === 'Enter' && k.target === e) e.click(); };
  if (a?.kind === 'permission' && !on) { const q = el('div', 'quick'); for (const o of a.options.filter((x) => /^(allow|deny)$/.test(x.id))) { const b = el('button', o.id === 'allow' ? 'yes' : '', o.label); b.onclick = (v) => { v.stopPropagation(); post(`answer/${c.id}`, { ask: a.id, option: o.id }); }; q.append(b); } e.append(q); }
  cards.set(c.id, { key, e }); return e;
}
function side() {
  const host = $('chats'); const by = new Map(); for (const c of chats.values()) by.set(c.cwd, [...(by.get(c.cwd) || []), c]); const need = [...chats.values()].filter((c) => c.status === 'needs'); const out = [];
  $('needs').hidden = !need.length; $('needs').textContent = `${need.length} need${need.length > 1 ? '' : 's'} you`; $('dot').hidden = !need.some((c) => c.id !== cur); document.title = `${need.length ? `(${need.length}) ` : ''}${chats.get(cur)?.title || 'SwarmBox chat'}`;
  for (const [cwd, list] of by) { if (!cards.has(cwd)) cards.set(cwd, { e: el('h3', '', cwd.split('/').at(-1)) }); out.push(cards.get(cwd).e, ...list.map(card)); }
  if (out.length !== host.children.length || out.some((e, j) => host.children[j] !== e)) { const keep = new Set(out); for (const e of [...host.children]) if (!keep.has(e)) e.remove(); out.forEach((e, j) => { if (host.children[j] !== e) host.insertBefore(e, host.children[j] || null); }); }
  if (cur && chats.has(cur)) { $('title').textContent = chats.get(cur).title; const s = chats.get(cur).status; $('state').className = s; $('state').textContent = { needs: 'Needs you', working: info.activity || 'Working', terminal: 'In the terminal', login: 'Sign in needed', error: 'Error' }[s] || (info.proc === false ? 'Asleep' : 'Ready'); }
}
const fill = (sel, list, value) => { const key = JSON.stringify([list, value]); if (sel.dataset.key === key) return; sel.dataset.key = key; sel.replaceChildren(...list.map((o) => { const e = el('option', '', o.name); e.value = o.id; e.title = o.about || ''; return e; })); if (value && !list.some((o) => o.id === value)) { const e = el('option', '', value); e.value = value; sel.prepend(e); } sel.value = value || ''; sel.hidden = !list.length; };
function head() {
  $('foot').hidden = !cur; $('place').hidden = !cur; $('shutchat').hidden = !cur; if (!cur) { $('title').textContent = 'SwarmBox'; $('where').textContent = ''; paint(); return; } const term = info.place === 'terminal';
  $('where').textContent = `${agents[info.agent]?.label || ''} · ${(info.cwd || '').replace(/^\/home\/[^/]+/, '~')}`; $('place').textContent = term ? 'Back to chat' : 'Open in terminal'; $('box').classList.toggle('off', term); $('text').disabled = term; $('text').placeholder = term ? `Open in the terminal (tab ${info.tab})` : 'Message, / for commands, @ for files';
  fill($('mode'), info.modes || [], info.mode); fill($('model'), info.models || [], info.model); const ef = info.efforts?.length ? info.efforts : (info.models || []).find((m) => m.id === info.model)?.efforts || []; fill($('effort'), ef.length ? [...(info.effort ? [] : [{ id: '', name: 'Effort' }]), ...ef.map((x) => ({ id: x, name: x }))] : [], info.effort);
  $('ctx').hidden = !info.context; if (info.context) { $('ctx').textContent = `${Math.round((info.context.used / info.context.size) * 100)}%`; $('ctx').title = `Context: ${info.context.used.toLocaleString()} of ${info.context.size.toLocaleString()} tokens${info.cost != null ? `. Cost: $${info.cost.toFixed(3)}` : ''}\n${(info.context.parts || []).map((p) => `${p.name}: ${p.tokens}`).join('\n')}`; }
  $('stop').hidden = !info.turn; $('tasks').replaceChildren(...(info.tasks || []).map((t) => { const d = el('div', '', `In the background: ${t.name}`); const b = el('button', 'ghost', 'Stop'); b.onclick = () => call('task', { task: t.id }); d.append(b); return d; })); side();
}

// The composer.
const text = $('text'); const grow = () => { text.style.height = 'auto'; text.style.height = `${text.scrollHeight}px`; $('send').disabled = !text.value.trim() && !pics.length; };
let menu = []; let at = 0; const closeMenu = () => { menu = []; $('menu2').hidden = true; };
const drawMenu = () => { $('menu2').hidden = !menu.length; $('menu2').replaceChildren(...menu.map((m, j) => { const b = el('button', j === at ? 'on' : ''); b.type = 'button'; b.setAttribute('role', 'option'); b.setAttribute('aria-selected', j === at); b.append(el('b', '', m.show), el('small', '', m.about || '')); b.onpointerdown = (e) => { e.preventDefault(); take(m); }; return b; })); $('menu2').children[at]?.scrollIntoView({ block: 'nearest' }); };
const take = (m) => { const p = text.selectionStart; const a = text.value.slice(0, p).replace(/(^\/\S*|@\S*)$/, `${m.put} `); text.value = a + text.value.slice(p); text.setSelectionRange(a.length, a.length); closeMenu(); grow(); text.focus(); };
text.addEventListener('input', async () => { grow(); keepDraft(); const before = text.value.slice(0, text.selectionStart); const cmd = before.match(/^\/(\S*)$/); const file = before.match(/(?:^|\s)@(\S*)$/); at = 0; if (cmd) menu = (info.commands || []).filter((c) => c.name.toLowerCase().includes(cmd[1].toLowerCase())).sort((a, b) => b.name.startsWith(cmd[1]) - a.name.startsWith(cmd[1])).slice(0, 40).map((c) => ({ show: `/${c.name}`, put: `/${c.name}`, about: c.about })); else if (file) { const r = await fetch(`/api/files?s=${cur}&q=${encodeURIComponent(file[1])}`); menu = (await r.json()).map((f) => ({ show: f, put: `@${f}` })); } else menu = []; drawMenu(); });
const touch = matchMedia('(pointer: coarse)');
text.addEventListener('keydown', (e) => { if (e.isComposing) return; if (menu.length) { if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); at = (at + (e.key === 'ArrowDown' ? 1 : menu.length - 1)) % menu.length; drawMenu(); return; } if (e.key === 'Enter' || e.key === 'Tab') { e.preventDefault(); take(menu[at]); return; } if (e.key === 'Escape') { closeMenu(); return; } } if (e.key === 'Enter' && !e.shiftKey && !touch.matches) { e.preventDefault(); $('box').requestSubmit(); } else if (e.key === 'Escape' && info.turn) call('stop'); });
$('box').onsubmit = async (e) => { e.preventDefault(); const t = text.value; const p = pics; if (!t.trim() && !p.length) return; text.value = ''; pics = []; drawPics(); keepDraft(); closeMenu(); grow(); stuck = true; if (!(await call('prompt', { text: t, images: p }))) { text.value = t; pics = p; drawPics(); grow(); } };
const addPics = (files) => { for (const f of files) if (/^image\//.test(f.type)) { const r = new FileReader(); r.onload = () => { pics.push({ mime: f.type, data: r.result.split(',')[1] }); drawPics(); grow(); }; r.readAsDataURL(f); } };
const drawPics = () => $('pics').replaceChildren(...pics.map((p, j) => { const b = el('button'); b.type = 'button'; b.setAttribute('aria-label', 'Remove this picture'); const g = el('img'); g.src = `data:${p.mime};base64,${p.data}`; g.alt = ''; b.append(g); b.onclick = () => { pics.splice(j, 1); drawPics(); grow(); }; return b; }));
$('clip').onclick = () => $('file').click(); $('file').onchange = () => { addPics($('file').files); $('file').value = ''; }; text.addEventListener('paste', (e) => addPics(e.clipboardData.files)); document.addEventListener('dragover', (e) => e.preventDefault()); document.addEventListener('drop', (e) => { e.preventDefault(); addPics(e.dataTransfer.files); });
$('stop').onclick = () => call('stop'); $('mode').onchange = async (e) => { if (!(await call('mode', { mode: e.target.value }))) { e.target.dataset.key = ''; head(); } }; $('model').onchange = (e) => call('model', { model: e.target.value }); $('effort').onchange = (e) => e.target.value && call('effort', { effort: e.target.value });
$('place').onclick = async () => { $('place').disabled = true; await call(info.place === 'terminal' ? 'chat' : 'terminal'); $('place').disabled = false; }; $('shutchat').onclick = () => { if (confirm('Close this chat? The conversation stays in the agent\'s history.')) call('close'); };
$('scroll').addEventListener('scroll', () => { const s = $('scroll'); stuck = s.scrollHeight - s.scrollTop - s.clientHeight < 60; if (stuck) $('down').hidden = true; }); $('down').onclick = () => { stuck = true; $('down').hidden = true; $('scroll').scrollTop = 1e9; }; new ResizeObserver(() => { if (stuck) $('scroll').scrollTop = 1e9; }).observe($('scroll'));
$('menu').onclick = () => document.body.classList.add('drawer'); $('shut').onclick = $('veil').onclick = () => document.body.classList.remove('drawer');

// A new agent.
let kind = 'claude'; const past = async () => { const l = await (await fetch(`/api/past?agent=${kind}&cwd=${encodeURIComponent($('cwd').value)}`)).json().catch(() => []); $('past').replaceChildren(new Option('A new one', ''), ...(Array.isArray(l) ? l : []).map((p) => new Option(`${p.title} · ${new Date(p.at).toLocaleString()}`, p.id))); };
const pick = () => { $('pick').replaceChildren(...Object.entries(agents).map(([id, a]) => { const b = el('button', 'choice'); b.type = 'button'; b.setAttribute('role', 'radio'); b.setAttribute('aria-checked', id === kind); b.append(el('span', `face ${id}`, id === 'claude' ? 'C' : 'A'), a.label); b.onclick = () => { kind = id; pick(); past(); }; return b; })); };
$('new').onclick = () => { $('cwd').value ||= chats.get(cur)?.cwd || '~/projects/claude-lab'; $('dirs').replaceChildren(...[...new Set([...chats.values()].map((c) => c.cwd))].map((d) => new Option(d))); pick(); past(); $('dlg').showModal(); }; $('cwd').onchange = past;
$('dlg').onclose = async () => { if ($('dlg').returnValue !== 'go') return; const r = await post('new', { agent: kind, cwd: $('cwd').value, mode: $('nmode').value === 'bypass' ? agents[kind].bypass : 'default', resume: $('past').value || undefined }); if (r) { show(r.id); text.focus(); } };
text.value = localStorage[`draft:${cur}`] || ''; grow(); connect();
