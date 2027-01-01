// One conversation of the Chat as the page knows it (box/docs/chat-mode.md, "The page"): a fold of its conversation and of the numbered
// changes of it (contracts/box-v1: conversation, change), and what they are drawn as. Pure: no DOM and no words, so tests/fast/test_chat_page.py runs it under Node.

export const KEEP_ITEMS = 240;     // what stays in the page when a reader at the end lets it grow past twice this
export const STEPS_SHOWN = 4;      // the newest steps that stay in view while the agent works, the one that runs included
const FOLD_FROM = 3;               // quiet steps in a row that become one line once the work went on
const BUSY = new Set(['writing', 'pending', 'running']);

export function createModel() {
  const M = {
    items: [], byId: new Map(), asks: new Map(), queue: new Map(), live: {}, cursor: null, before: 0, ready: false, gone: false,
    // what changed since the page last drew: the items to draw again, whether the list itself moved, and the other parts
    dirty: { all: false, items: new Set(), list: false, live: false, asks: false, queue: false },
  };

  const put = (it) => { M.items.push(it); M.byId.set(it.id, it); };

  const whole = (c) => {
    const d = M.dirty;
    M.items = [];
    M.byId = new Map();
    for (const it of c.items) put(it);
    Object.assign(M, { cursor: c.cursor, before: c.older, live: c.live, ready: true });
    M.asks = new Map(c.asks.map((a) => [a.id, a]));
    M.queue = new Map(c.queue.map((w) => [w.message_id, w]));
    d.all = d.list = d.live = d.asks = d.queue = true;
  };

  function item(it) {
    const was = M.byId.get(it.id);
    if (was) {
      if (was.parent !== it.parent) M.dirty.list = true;
      Object.assign(was, it);
    } else if (M.before > 0 && M.items.length && it.at < M.items[0].at) return; // one from before those in the page
    else { put(it); M.dirty.list = true; }
    M.dirty.items.add(it.id);
  }

  function change(o) {
    const d = M.dirty;
    switch (o.op) {
      case 'item': item(o.item); break;
      case 'item_gone':
        if (!M.byId.delete(o.item_id)) break;
        M.items = M.items.filter((it) => it.id !== o.item_id);
        d.list = true;
        break;
      case 'append': {
        const it = M.byId.get(o.item_id);
        if (!it) break;
        it[o.field] = (it[o.field] || '') + o.text;
        d.items.add(o.item_id);
        break;
      }
      case 'live': M.live = o.live; d.live = true; break;
      case 'ask': M.asks.set(o.ask.id, o.ask); d.asks = true; break;
      case 'ask_gone': M.asks.delete(o.ask_id); d.asks = true; break;
      case 'queued': M.queue.set(o.queued.message_id, o.queued); d.queue = true; break;
      case 'unqueued': M.queue.delete(o.message_id); d.queue = true; break;
      case 'cleared':
        M.items = [];
        M.byId = new Map();
        M.before = 0;
        d.all = d.list = true;
        break;
      default: // a change this page does not know changes nothing in it
    }
    M.cursor = `${M.cursor.split(':')[0]}:${o.n}`;
  }

  /** What the box says on the channel: the whole conversation, or changes of it. */
  M.apply = (o) => {
    if (o.op === 'conversation') whole(o.conversation);
    if (o.op === 'changes' && M.ready) for (const c of o.changes) change(c);
  };

  /** Whether a message this page sent is there: in the conversation, or waiting its turn. */
  M.has = (request) => [...M.queue.values(), ...M.items].some((x) => x.request_id === request);

  M.take = () => {
    const d = M.dirty;
    M.dirty = { all: false, items: new Set(), list: false, live: false, asks: false, queue: false };
    return d;
  };

  // The page of items before the first one, asked by a reader who goes up
  M.prepend = ({ items, older: before }) => {
    const fresh = items.filter((it) => !M.byId.has(it.id));
    for (const it of fresh) M.byId.set(it.id, it);
    M.items = [...fresh, ...M.items];
    M.before = before;
    M.dirty.list = true;
    for (const it of fresh) M.dirty.items.add(it.id);
  };

  // Lets the oldest items go: they are asked for again when somebody goes up
  M.shed = (keep = KEEP_ITEMS) => {
    let cut = M.items.length - keep;
    while (cut > 0 && cut < M.items.length && M.items[cut].type !== 'user') cut++; // a cut at the start of a turn
    if (cut <= 0 || cut >= M.items.length) return false;
    for (const it of M.items.slice(0, cut)) M.byId.delete(it.id);
    M.items = M.items.slice(cut);
    M.before += cut;
    M.dirty.list = true;
    return true;
  };
  return M;
}

export const isStep = (it) => it.type === 'thought' || (it.type === 'tool' && it.kind !== 'question' && it.kind !== 'plan');
export const isBusy = (it) => it.type === 'tool' && BUSY.has(it.status);
// A step nobody needs to see once it is over: it changed nothing. One that failed is as common as one that worked while an agent looks
// around; the line that stands for them says how many did.
const isQuiet = (it) => (it.type === 'thought' ? !it.live : (['done', 'failed'].includes(it.status) && it.kind !== 'edit' && it.kind !== 'agent'));
// A thought with no words is nothing to read: the line under the conversation says that it thinks
const isShown = (it) => (Boolean(it.looking) || !['thought', 'text'].includes(it.type) || Boolean((it.text || '').trim()));

/** What was given to a tool: { name: value }. The box says a command as itself, and the rest as JSON. */
export function inputOf(it) {
  if (!it || it.status === 'writing') return {};
  const s = String(it.input || '');
  if (s[0] === '{') { try { return JSON.parse(s); } catch (_) { /* a command may begin so */ } }
  return s && it.kind === 'execute' ? { command: s } : {};
}

// Words of a shell that run nothing by themselves, and programs that only run the one after them
const SHELL_WORDS = new Set(['if', 'then', 'else', 'elif', 'fi', 'do', 'done', 'while', 'until', 'esac', '!', '{', '}', 'time']);
const WRAPPERS = new Set(['sudo', 'env', 'command', 'exec', 'nohup', 'timeout', 'nice', 'xargs']);
const QUIET = new Set(['cd', 'set', 'export', 'unset', 'true', 'false', ':', 'echo', 'printf', 'sleep', 'pwd', 'source', '.', 'wait', 'exit', 'local', 'shift', 'trap', '[', '[[', 'test', 'break', 'continue']);
const MAX_PROGRAMS = 3;

/** The programs a command runs, without what is given to them: `cd /w; git log | tail -1; ls` is `git · ls`. A pipe is told by its first one. */
export function programsOf(command) {
  // the text of a heredoc is no command
  const s = String(command || '').replace(/<<-?\s*(['"]?)([\w.-]+)\1([^\n]*)\n[\s\S]*?(?:\n[ \t]*\2(?=\n|$)|$)/g, '$3\n').replace(/\\\r?\n/g, ' ');
  const parts = [[]];
  let word = '';
  let piped = false; // what comes after a | only filters
  const endWord = () => { if (word && !piped) parts[parts.length - 1].push(word); word = ''; };
  for (let i = 0; i < s.length; i++) {
    const c = s[i];
    if (c === '\\') word += s[++i] || '';
    else if (c === "'" || c === '"') {
      for (i++; i < s.length && s[i] !== c; i++) { if (c === '"' && s[i] === '\\') i++; word += s[i] || ''; }
    } else if (c === '$' && s[i + 1] === '(') { // one word, whatever it runs
      let deep = 0;
      for (i++; i < s.length; i++) { if (s[i] === '(') deep++; else if (s[i] === ')' && --deep === 0) break; }
      word += '$';
    } else if (c === '#' && !word) { while (i + 1 < s.length && s[i + 1] !== '\n') i++; }
    else if (c === '&' && (/[<>]$/.test(word) || s[i + 1] === '>')) word += c; // 2>&1, &>
    else if (';&|\n()'.includes(c)) {
      endWord();
      const pipe = c === '|' && s[i + 1] !== '|';
      if (c === s[i + 1]) i++;
      piped = pipe;
      if (!pipe) parts.push([]);
    } else if (/\s/.test(c)) endWord();
    else word += c;
  }
  endWord();
  const names = [];
  const quiet = [];
  for (const words of parts) {
    if (['for', 'case', 'select', 'function'].includes(words[0])) continue;
    let wrapped = false;
    const name = words.find((w) => {
      if (SHELL_WORDS.has(w) || /^\w+\+?=/.test(w) || /^\d*[<>]/.test(w)) return false;
      if (WRAPPERS.has(w)) { wrapped = true; return false; }
      return !(wrapped && /^(?:-|\d)/.test(w)); // the options of sudo, the seconds of timeout
    });
    const short = name && name.replace(/\/+$/, '').split('/').pop();
    if (!short || short.includes('$')) continue;
    const to = QUIET.has(short) ? quiet : names;
    if (!to.includes(short)) to.push(short);
  }
  const all = names.length ? names : quiet.slice(0, 1);
  return all.slice(0, MAX_PROGRAMS).join(' · ') + (all.length > MAX_PROGRAMS ? ' …' : '');
}

// The blocks of the conversation, in order: { key, items, steps, end, rows }. Steps (tools and thoughts) that follow each other are one
// block. `rows` is how it is read: a step by itself ({ it }), or quiet ones in a row as one line that says what they were ({ fold, items }).
// While the agent is at it the newest ones stay in view. `end` marks the last words of a turn. A helper's own steps: childrenOf.
export function blocksOf(items, { turn = false } = {}) {
  const out = [];
  for (const it of items) {
    if (it.parent || !isShown(it)) continue;
    const steps = isStep(it);
    const last = out[out.length - 1];
    if (steps && last && last.steps) last.items.push(it);
    else out.push({ key: `${steps ? 's' : 'i'}:${it.id}`, items: [it], steps, end: false, rows: [] });
  }
  let end = !turn; // is what comes after this block a new turn, or the end of the conversation at rest?
  for (let i = out.length - 1; i >= 0; i--) {
    const it = out[i].items[0];
    if (it.type === 'user') end = true;
    else if (it.type === 'text' && end) { out[i].end = true; end = false; }
    if (out[i].steps) out[i].rows = rowsOf(out[i].items, turn && i === out.length - 1);
  }
  return out;
}

// One that is still at it and will be quiet once it is over
const isSettling = (it) => (it.type === 'thought' ? Boolean(it.live) : isBusy(it) && it.kind !== 'edit' && it.kind !== 'agent');

// At work, the quiet steps at the end and the one that runs after them are one run: were it apart, its start would fold all the others
// and its end would bring the newest back, at every step. So a step that went behind the line stays there.
function rowsOf(items, working) {
  const rows = [];
  const add = (run, n) => {
    if (n) rows.push({ fold: `f:${run[0].id}`, items: run.slice(0, n) });
    for (const it of run.slice(n)) rows.push({ it });
  };
  let tail = items.length;
  while (working && tail > 0 && (isQuiet(items[tail - 1]) || isSettling(items[tail - 1]))) tail--;
  let run = [];
  const flush = () => { add(run, run.length >= FOLD_FROM ? run.length : 0); run = []; };
  for (const it of items.slice(0, tail)) {
    if (isQuiet(it)) { run.push(it); continue; }
    flush();
    rows.push({ it });
  }
  flush();
  const last = items.slice(tail);
  const busy = last.findIndex((it) => !isQuiet(it)); // one that runs is never behind the line
  const n = Math.min(last.length - STEPS_SHOWN, busy < 0 ? last.length : busy);
  add(last, n >= 2 ? n : 0);
  return rows;
}

// parent id -> its helper's items, in order
export function childrenOf(items) {
  const by = new Map();
  for (const it of items) {
    if (!it.parent || !isShown(it)) continue;
    if (!by.has(it.parent)) by.set(it.parent, []);
    by.get(it.parent).push(it);
  }
  return by;
}

export function countDiff(diffs) {
  let added = 0;
  let removed = 0;
  for (const d of diffs || []) for (const h of d.hunks) for (const l of h.lines) { if (l[0] === '+') added++; else if (l[0] === '-') removed++; }
  return { added, removed };
}

// What an agent wrote of a tool's input so far, a JSON that is not closed yet: { about, path, text, lang }. Never the JSON itself.
export function typedOf(raw) {
  const got = {};
  for (const m of String(raw || '').matchAll(/"(\w+)"\s*:\s*"((?:[^"\\]|\\.)*)("?)/g)) {
    let v = m[2].replace(/\\u[0-9a-fA-F]{0,3}$/, '');
    try { v = JSON.parse(`"${v}"`); } catch (_) { v = v.replace(/\\n/g, '\n').replace(/\\(.)/g, '$1'); }
    if (got[m[1]] === undefined) got[m[1]] = v;
    if (m[3]) got[`${m[1]}!`] = true; // it is whole
  }
  const path = got['file_path!'] ? got.file_path : '';
  const text = got.command ?? got.content ?? got.new_string ?? got.prompt ?? '';
  return { about: got['description!'] ? got.description : '', path, text, lang: got.command !== undefined ? 'bash' : path };
}

// A path as it is read: inside the folder of the chat without it, else with ~ for the home
export function shortPath(p, cwd = '', home = '') {
  const s = String(p || '');
  if (cwd && s === cwd) return '.';
  if (cwd && s.startsWith(`${cwd}/`)) return s.slice(cwd.length + 1);
  if (home && s.startsWith(`${home}/`)) return `~${s.slice(home.length)}`;
  return s;
}

// What the letters before the cursor ask for: { kind: 'command' | 'file', word, from } or null
export function askedMenu(text, at) {
  const before = text.slice(0, at);
  const cmd = /^\/(\S*)$/.exec(before);
  if (cmd) return { kind: 'command', word: cmd[1], from: 0 };
  const file = /(^|[\s(])@([^\s@]*)$/.exec(before);
  return file ? { kind: 'file', word: file[2], from: at - file[2].length - 1 } : null;
}

// The commands that match, the ones that start with the letters first
export function matchCommands(commands, word, max = 40) {
  const w = word.toLowerCase();
  const rank = (c) => { const n = c.name.toLowerCase(); return n.startsWith(w) ? 0 : n.includes(w) ? 1 : 2; };
  return (commands || []).map((c) => ({ c, r: rank(c) })).filter((x) => x.r < 2).sort((a, b) => a.r - b.r).slice(0, max).map((x) => x.c);
}

// Chronological list of non-empty user prompts for composer ArrowUp/ArrowDown recall:
// merges the conversation's items, those that wait their turn, in-flight sends, and per-pane sent history (so even
// a prompt stopped before the engine echoes it stays recallable), collapsing consecutive duplicates.
export function promptHistory({ items = [], queue = [], sending = [], sent = [] } = {}) {
  const iter = (xs) => (xs && typeof xs.values === 'function' ? [...xs.values()] : [...(xs || [])]);
  const live = [];
  const liveIds = new Set();
  const addLive = (it) => {
    if (!it) return;
    if (it.id && liveIds.has(it.id)) return;
    if (it.id) liveIds.add(it.id);
    live.push(it);
  };
  // a message this page sent has the name of its request here, there and in the queue
  const own = (x) => (x && x.request_id ? { ...x, id: x.request_id } : x);
  for (const it of items) if (it && it.type === 'user' && !it.parent) addLive(own(it));
  for (const w of iter(queue)) addLive(own(w));
  for (const s of iter(sending)) addLive(s);

  const sentList = iter(sent);
  const sentIndex = new Map();
  sentList.forEach((s, i) => { if (s && s.id && !sentIndex.has(s.id)) sentIndex.set(s.id, i); });

  const out = [];
  const emittedIds = new Set();
  const pushText = (raw, id) => {
    if (id) emittedIds.add(id);
    const text = typeof raw === 'string' ? raw : '';
    if (!text.trim()) return;
    if (!out.length || out[out.length - 1] !== text) out.push(text);
  };
  let si = 0;
  const flushSentUntil = (end) => {
    for (; si < end; si++) {
      const s = sentList[si];
      if (!s) continue;
      if (s.id && (emittedIds.has(s.id) || liveIds.has(s.id))) continue;
      pushText(s.text, s.id);
    }
  };

  for (const it of live) {
    if (it.id && sentIndex.has(it.id)) {
      const pos = sentIndex.get(it.id);
      if (pos >= si) {
        flushSentUntil(pos);
        si = pos + 1;
      }
    }
    pushText(it.text, it.id);
  }
  flushSentUntil(sentList.length);
  return out;
}

// Pure shell-style ArrowUp (-1) / ArrowDown (+1) step for composer prompt history.
// st: { list: string[], at: number, draft: string, cycling: boolean }
export function stepHistory(st, dir, { value, start, end, list }) {
  if (start !== end) return { handled: false, st };
  const onFirst = !value.slice(0, start).includes('\n');
  const onLast = !value.slice(end).includes('\n');
  if (dir < 0) {
    if (st.at < 0) {
      if (!onFirst) return { handled: false, st };
      const entries = list();
      if (!entries.length) return { handled: false, st };
      const nextAt = entries.length - 1;
      const nextVal = entries[nextAt];
      return { handled: true, value: nextVal, caret: nextVal.includes('\n') ? 0 : nextVal.length, st: { list: entries, at: nextAt, draft: value, cycling: true } };
    }
    if (!st.cycling && !onFirst) return { handled: false, st };
    const nextAt = Math.max(0, st.at - 1);
    const nextVal = st.list[nextAt];
    return { handled: true, value: nextVal, caret: nextVal.includes('\n') ? 0 : nextVal.length, st: { ...st, at: nextAt, cycling: true } };
  }
  if (dir > 0) {
    if (st.at < 0) return { handled: false, st };
    if (!st.cycling && !onLast) return { handled: false, st };
    const nextAt = st.at + 1;
    if (nextAt >= st.list.length) {
      return { handled: true, value: st.draft, caret: st.draft.length, st: { list: [], at: -1, draft: '', cycling: false } };
    }
    const nextVal = st.list[nextAt];
    return { handled: true, value: nextVal, caret: nextVal.length, st: { ...st, at: nextAt, cycling: true } };
  }
  return { handled: false, st };
}
