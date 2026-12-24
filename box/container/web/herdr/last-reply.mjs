// The last answer of each quiet agent, from its own transcript (docs/sidebar-order.md): the Studio's agent card shows it in one line
// when the turn is over, and the whole of it on a press. Read, never written; nothing is asked of the agent.
//
// Which agents have one, and where: the registry (agent.conf REPLY, REPLY_DIR, REPLY_DIR_ENV; docs/addons.md). A transcript is
// found through the session binding the statusline writes (<SB_RUN_DIR>/tabs/<tab>.session.json), else, for the `codex-rollout`
// format, as the newest rollout of REPLY_DIR (YYYY/MM/DD) made in the tab's folder since the tab started (left out when two tabs of that
// agent share the folder: it could be either). Only files inside an agent's REPLY_DIR are read, and only their last MAX_TAIL bytes.
//
// What the answer is: the last text the agent wrote after the user's last prompt. A prompt with no answer yet (a turn stopped) has none.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

export const MAX_TAIL = 512 * 1024;
export const MAX_CHARS = 4000; // enough for the answer read whole (a card shows one line of it)
export const LINKS_TAIL = 4 * 1024 * 1024; // the links reach further back than the last answer: the scrollback shows many answers
const MAX_LINKS = 500;
const RESOLVE_MS = 20000;
const TAB_ID_RE = /^[A-Za-z0-9_.:@-]{1,64}$/;

// cleanReply(text) -> the words of an answer as a line of a card reads them: no Markdown marks, no blank lines, clipped
export function cleanReply(text) {
  let s = String(text ?? '').replace(/\r\n?/g, '\n');
  s = s.replace(/```[^\n]*\n?/g, '').replace(/`([^`]*)`/g, '$1');
  s = s.replace(/\*\*([^*]+)\*\*/g, '$1').replace(/__([^_]+)__/g, '$1');
  s = s.replace(/^\s{0,3}#{1,6}\s+/gm, '').replace(/^\s*[-*+]\s+/gm, '• ').replace(/\[([^\]]+)\]\([^)]+\)/g, '$1');
  s = s.replace(/[\x00-\x08\x0b-\x1f\x7f]/g, '').replace(/[ \t]+/g, ' ').replace(/ *\n */g, '\n').replace(/\n{2,}/g, '\n').trim();
  if (s.length > MAX_CHARS) s = s.slice(0, MAX_CHARS - 1).trimEnd() + '…';
  return s;
}

const textOf = (content, kinds) => (Array.isArray(content)
  ? content.filter((b) => b && kinds.includes(b.type) && typeof b.text === 'string').map((b) => b.text).join('\n')
  : (typeof content === 'string' ? content : ''));

const atOf = (rec) => {
  const ms = Date.parse(rec && rec.timestamp);
  return Number.isFinite(ms) ? ms : 0;
};

// lastReply(lines) -> { text, at } of the last answer in a transcript's lines (oldest first), or null. Both formats are read:
// `claude-jsonl` records (assistant text after the last user prompt; the results of the commands it ran and meta records are not prompts) and a
// `codex-rollout` (the turn's last_agent_message, else its last assistant message)
export function lastReply(lines) {
  for (let i = (lines || []).length - 1; i >= 0; i -= 1) {
    const ln = lines[i];
    if (!ln || ln[0] !== '{') continue;
    let rec;
    try { rec = JSON.parse(ln); } catch (_) { continue; }
    if (!rec || typeof rec !== 'object' || rec.isSidechain) continue;
    const p = rec.payload && typeof rec.payload === 'object' ? rec.payload : null;
    if (rec.type === 'event_msg' && p && p.type === 'task_complete' && typeof p.last_agent_message === 'string') {
      const text = cleanReply(p.last_agent_message);
      if (text) return { text, at: atOf(rec) };
      continue;
    }
    if (rec.type === 'response_item' && p && p.type === 'message') {
      // a prompt ends the search (its answer has not come); the context Codex sends as the user (<environment_context>...) is no prompt
      if (p.role === 'user' && !textOf(p.content, ['input_text', 'text']).trim().startsWith('<')) return null;
      if (p.role === 'assistant') {
        const text = cleanReply(textOf(p.content, ['output_text', 'text']));
        if (text) return { text, at: atOf(rec) };
      }
      continue;
    }
    const msg = rec.message && typeof rec.message === 'object' ? rec.message : null;
    if (rec.type === 'assistant' && msg) {
      const text = cleanReply(textOf(msg.content, ['text']));
      if (text) return { text, at: atOf(rec) };
      continue;
    }
    if (rec.type === 'user' && msg && !rec.isMeta) {
      const prompt = textOf(msg.content, ['text']).trim();
      if (prompt && !prompt.startsWith('<')) return null;
    }
  }
  return null;
}

const LINK_RE = /(!?)\[([^\[\]\n]+)\]\(<?((?:[^()\s<>]|\([^()\s]*\))+)>?(?:\s+"[^"\n]*")?\)/g;
const TARGET_RE = /^(?:https?:\/\/|file:\/\/\/|~\/|\/(?!\/))/i;

// linksOf(lines) -> [{ label, target }], the Markdown links of the answers in a transcript's lines, oldest first, a repeated one each time
// it was written. The Studio's page gives them back to a terminal: herdr-core's replay (a reload, a phone waking) keeps a link's words and
// their colour and drops where it goes (public/app/answer-links.js). Code is no link, nor is an image.
export function linksOf(lines) {
  const out = [];
  for (const ln of lines || []) {
    if (!ln || ln[0] !== '{' || !ln.includes('](')) continue;
    let rec;
    try { rec = JSON.parse(ln); } catch (_) { continue; }
    if (!rec || typeof rec !== 'object' || rec.isSidechain) continue;
    let text = '';
    if (rec.type === 'assistant' && rec.message) text = textOf(rec.message.content, ['text']);
    else if (rec.type === 'response_item' && rec.payload && rec.payload.type === 'message' && rec.payload.role === 'assistant') {
      text = textOf(rec.payload.content, ['output_text', 'text']);
    }
    text = text.replace(/^[ \t]*```[\s\S]*?^[ \t]*```/gm, '').replace(/`[^`\n]*\]\([^`\n]*`/g, '');
    for (const m of text.matchAll(LINK_RE)) {
      const label = m[2].replace(/\*\*|__|`/g, '').trim();
      if (!m[1] && label && TARGET_RE.test(m[3])) out.push({ label, target: m[3] });
    }
  }
  return out.slice(-MAX_LINKS);
}

function readTail(file, max = MAX_TAIL) {
  const fd = fs.openSync(file, 'r');
  try {
    const size = fs.fstatSync(fd).size;
    const start = Math.max(0, size - max);
    const buf = Buffer.alloc(size - start);
    fs.readSync(fd, buf, 0, buf.length, start);
    const lines = buf.toString('utf8').split('\n');
    if (start > 0) lines.shift(); // a line cut by the start of the tail
    return lines;
  } catch (_) {
    return [];
  } finally {
    fs.closeSync(fd);
  }
}

// replyDir(agent, env, home) -> the folder an agent's transcripts are in (its REPLY_DIR under the home; REPLY_DIR_ENV, when set, is the
// folder that stands for the first one of it), or '' when it names none
export function replyDir(agent, env = process.env, home = os.homedir()) {
  const r = agent && agent.reply;
  if (!r || !r.format || !r.dir) return '';
  const parts = String(r.dir).split('/').filter(Boolean);
  if (!parts.length || parts.includes('..')) return '';
  if (r.dir_env && env[r.dir_env] && String(env[r.dir_env]).startsWith('/')) return path.join(env[r.dir_env], ...parts.slice(1));
  return path.join(home, ...parts);
}

// insideRoots(file, roots) -> the file's real path when it is a .jsonl file inside one of the roots, else ''
function insideRoots(file, roots) {
  if (typeof file !== 'string' || !file.startsWith('/') || !file.endsWith('.jsonl')) return '';
  let real;
  try { real = fs.realpathSync(file); } catch (_) { return ''; }
  if (!real.endsWith('.jsonl')) return '';
  try { if (!fs.statSync(real).isFile()) return ''; } catch (_) { return ''; }
  for (const r of roots) {
    let rr;
    try { rr = fs.realpathSync(r); } catch (_) { continue; }
    if (real.startsWith(rr + path.sep)) return real;
  }
  return '';
}

const tabCwd = (t) => String((t && t.foreground && t.foreground.cwd) || (t && t.cwd) || '').replace(/\/+$/, '');

// The day folders of a rollout folder (YYYY/MM/DD) from the day a tab started to today, at most 3
function dayDirs(base, fromMs, nowMs) {
  const out = [];
  const day = 86400000;
  for (let ms = Math.max(fromMs, nowMs - 2 * day); ms <= nowMs + day && out.length < 3; ms += day) {
    const d = new Date(ms);
    const dir = path.join(base, String(d.getFullYear()), String(d.getMonth() + 1).padStart(2, '0'), String(d.getDate()).padStart(2, '0'));
    if (!out.includes(dir)) out.push(dir);
  }
  return out;
}

function rolloutCwd(file) {
  try {
    const fd = fs.openSync(file, 'r');
    try {
      const buf = Buffer.alloc(64 * 1024);
      const n = fs.readSync(fd, buf, 0, buf.length, 0);
      const first = buf.subarray(0, n).toString('utf8').split('\n')[0];
      const rec = JSON.parse(first);
      return rec && rec.type === 'session_meta' && rec.payload ? String(rec.payload.cwd || '').replace(/\/+$/, '') : '';
    } finally {
      fs.closeSync(fd);
    }
  } catch (_) {
    return '';
  }
}

// createReplyReader({ env, home, now, agentOf }) -> { replies(tabs), links(address, tabs) }: tabs are the quiet agent tabs ({ address, created_ms, cwd,
// agent }); agentOf(id) is the agent's registry entry. The answer of each one whose transcript is found, by address. A transcript is
// found again at most every RESOLVE_MS, and read again only when it changed. links: the links of one tab's answers (linksOf), [] when its
// transcript is not found; `tabs` are all the agent tabs.
export function createReplyReader({ env = process.env, home = os.homedir(), now = () => Date.now(), agentOf = () => null } = {}) {
  const runDir = env.SB_RUN_DIR || '/tmp/swarmbox';
  const found = new Map(); // address -> { created, file, at }
  const read = new Map(); // file -> { mtime, size, reply }
  let lastLinks = null; // { file, mtime, size, links } of the tab last asked about

  function bound(addr, root) {
    if (!TAB_ID_RE.test(String(addr))) return '';
    try {
      const d = JSON.parse(fs.readFileSync(path.join(runDir, 'tabs', `${addr}.session.json`), 'utf8'));
      return insideRoots(d && d.transcript_path, [root]);
    } catch (_) {
      return '';
    }
  }

  function rollout(t, cwd, base) {
    const created = Number(t.created_ms) || 0;
    let best = '';
    let bestMs = 0;
    for (const dir of dayDirs(base, created || now(), now())) {
      let names;
      try { names = fs.readdirSync(dir); } catch (_) { continue; }
      for (const name of names) {
        if (!name.endsWith('.jsonl')) continue;
        const f = path.join(dir, name);
        let st;
        try { st = fs.statSync(f); } catch (_) { continue; }
        if (st.mtimeMs + 5000 < created || st.mtimeMs <= bestMs) continue;
        if (rolloutCwd(f) !== cwd) continue;
        best = f;
        bestMs = st.mtimeMs;
      }
    }
    return best ? insideRoots(best, [base]) : '';
  }

  function resolve(t, shared) {
    const hit = found.get(t.address);
    const created = Number(t.created_ms) || 0;
    if (hit && hit.created === created && now() - hit.at < RESOLVE_MS) return hit.file;
    const a = agentOf(t.agent);
    const root = replyDir(a, env, home);
    let file = root ? bound(t.address, root) : '';
    if (!file && root && a.reply.format === 'codex-rollout') {
      const cwd = tabCwd(t);
      if (cwd && !shared.has(`${t.agent}\0${cwd}`)) file = rollout(t, cwd, root);
    }
    found.set(t.address, { created, file, at: now() });
    return file;
  }

  function replyOf(file) {
    let st;
    try { st = fs.statSync(file); } catch (_) { return null; }
    const hit = read.get(file);
    if (hit && hit.mtime === st.mtimeMs && hit.size === st.size) return hit.reply;
    const reply = lastReply(readTail(file));
    read.set(file, { mtime: st.mtimeMs, size: st.size, reply });
    return reply;
  }

  // the folders two tabs of one agent share: which rollout is whose cannot be told
  function sharedOf(list) {
    const per = new Map();
    for (const t of list) {
      const k = `${t.agent}\0${tabCwd(t)}`;
      per.set(k, (per.get(k) || 0) + 1);
    }
    return new Set([...per].filter(([, n]) => n > 1).map(([k]) => k));
  }

  function links(address, tabs) {
    const list = (tabs || []).filter((t) => t && t.address);
    const tab = list.find((t) => t.address === address);
    const file = tab ? resolve(tab, sharedOf(list)) : '';
    if (!file) return [];
    let st;
    try { st = fs.statSync(file); } catch (_) { return []; }
    if (!lastLinks || lastLinks.file !== file || lastLinks.mtime !== st.mtimeMs || lastLinks.size !== st.size) {
      lastLinks = { file, mtime: st.mtimeMs, size: st.size, links: linksOf(readTail(file, LINKS_TAIL)) };
    }
    return lastLinks.links;
  }

  function replies(tabs) {
    const out = {};
    const list = (tabs || []).filter((t) => t && t.address);
    const shared = sharedOf(list);
    const files = new Set();
    for (const t of list) {
      const file = resolve(t, shared);
      if (!file) continue;
      files.add(file);
      const r = replyOf(file);
      if (r) out[t.address] = r;
    }
    const live = new Set(list.map((t) => t.address));
    for (const k of found.keys()) if (!live.has(k)) found.delete(k);
    for (const k of read.keys()) if (!files.has(k)) read.delete(k);
    return out;
  }

  return { replies, links };
}
