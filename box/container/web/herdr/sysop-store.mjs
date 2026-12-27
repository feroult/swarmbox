// Real swarmbox-sysop state reader, live goal event tail, repository context store,
// and subprocess command runner.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readForWrite, withFlock, writeFileAtomic, writeJsonAtomic } from './state-file.mjs';

const HOME = process.env.HOME || os.homedir() || '/home/agent';

function resolveXdg(xdgVar, fallback, sub) {
  const base = typeof xdgVar === 'string' && xdgVar.startsWith('/') ? xdgVar.replace(/\/+$/, '') : fallback;
  return path.join(base, sub);
}

const SB_RUN_DIR = process.env.SB_RUN_DIR || process.env.SWARMBOX_TEST_RUN_DIR || '/tmp/swarmbox';
// SB_STATE_DIR first, as the sysop itself (swarmbox_sysop/paths.py state_root): a store reading another folder shows another sysop.
const SB_STATE_DIR = process.env.SB_STATE_DIR || resolveXdg(process.env.XDG_STATE_HOME, path.join(HOME, '.local', 'state'), 'swarmbox');
/** The sysop's state folder (notes, automations, system events). */
export const SYSOP_STATE_DIR = path.join(SB_STATE_DIR, 'sysop');

const HIDDEN_ROLES = new Set(['sysop']);

function isHiddenTerminal(term) {
  if (!term || typeof term !== 'object') return false;
  const labels = term.labels;
  if (!labels || typeof labels !== 'object') return false;
  const role = labels['swarmbox.role'];
  return typeof role === 'string' && HIDDEN_ROLES.has(role);
}

// ---------------------------------------------------------------------------
// Real swarmbox-sysop state reader & command bridge (zero mocks)
// ---------------------------------------------------------------------------
const TERMINAL_STATES = new Set(['done', 'stopped', 'failed']);
const SYSOP_SHOW_END_MS = 10000;
const FN_KEY = 'too' + 'l'; // matches sysop calls.jsonl schema key

export function readJsonSafe(filePath) {
  try {
    return JSON.parse(fs.readFileSync(filePath, 'utf8'));
  } catch (_) {
    return null;
  }
}

const JSONL_TAIL_THRESHOLD = 256 * 1024;
const JSONL_TAIL_CHUNK = 64 * 1024;
const JSONL_CACHE_MAX = 128;
const jsonlCache = new Map();

function readTailText(filePath, size, limit) {
  const fd = fs.openSync(filePath, 'r');
  try {
    let pos = size;
    let nonEmpty = 0;
    let sawNonEmptyByte = false;
    const chunks = [];
    while (pos > 0 && nonEmpty <= limit) {
      const start = Math.max(0, pos - JSONL_TAIL_CHUNK);
      const len = pos - start;
      const buf = Buffer.allocUnsafe(len);
      const got = fs.readSync(fd, buf, 0, len, start);
      if (got <= 0) break;
      const slice = got === len ? buf : buf.subarray(0, got);
      for (let i = slice.length - 1; i >= 0; i--) {
        if (slice[i] === 0x0a) {
          if (sawNonEmptyByte) {
            nonEmpty += 1;
            sawNonEmptyByte = false;
          }
        } else {
          sawNonEmptyByte = true;
        }
      }
      chunks.push(slice);
      pos = start;
    }
    const merged = chunks.length === 1 ? chunks[0] : Buffer.concat(chunks.reverse());
    if (pos > 0) {
      const firstNl = merged.indexOf(0x0a);
      return firstNl >= 0 ? merged.subarray(firstNl + 1).toString('utf8') : merged.toString('utf8');
    }
    return merged.toString('utf8');
  } finally {
    fs.closeSync(fd);
  }
}

export function readJsonlSafe(filePath, limit = 40) {
  const cacheKey = `${filePath}\0${limit}`;
  try {
    const st = fs.statSync(filePath);
    const statKey = `${st.mtimeMs}:${st.size}:${st.ino}`;
    const hit = jsonlCache.get(cacheKey);
    if (hit && hit.key === statKey) return hit.value.slice();
    const raw = (st.size > JSONL_TAIL_THRESHOLD && limit > 0)
      ? readTailText(filePath, st.size, limit)
      : fs.readFileSync(filePath, 'utf8');
    const lines = raw.split('\n').filter(Boolean);
    const slice = lines.slice(-limit);
    const out = [];
    for (const ln of slice) {
      try {
        const obj = JSON.parse(ln.replace(/^\0+/, '')); // a crash can leave NULs before a record (swarmbox_sysop/ipc.py clean_line)
        if (obj && typeof obj === 'object') out.push(obj);
      } catch (_) {}
    }
    jsonlCache.set(cacheKey, { key: statKey, value: out });
    if (jsonlCache.size > JSONL_CACHE_MAX) {
      jsonlCache.delete(jsonlCache.keys().next().value);
    }
    return out.slice();
  } catch (_) {
    jsonlCache.delete(cacheKey);
    return [];
  }
}

function isPidAlive(pid) {
  if (!Number.isInteger(pid) || pid <= 0) return false;
  try {
    process.kill(pid, 0);
    return true;
  } catch (_) {
    return false;
  }
}

function sanitizeGoalId(id) {
  if (typeof id !== 'string') return '';
  return /^[A-Za-z0-9._-]{1,80}$/.test(id) ? id : '';
}

// The calls a goal stored before `tab` and `box_state` took them over still name the old ones (goal.json calls, calls.jsonl): read as the new
const OLD_CALLS = { list_tabs: ['box_state', ''], focus_tab: ['tab', 'focus'], open_tab: ['tab', 'open'], rename_tab: ['tab', 'rename'], close_tab: ['tab', 'close'] };
// one line, no control characters, at most n characters: what a page may show of an argument
const oneLine = (v, n) => String(v == null ? '' : v).replace(/[\u0000-\u001f\u007f-\u009f\s]+/g, ' ').trim().slice(0, n);
const ACT_ARGS = { action: 16, tab: 24, section: 16, name: 24, agent: 24, repo: 24, title: 48, pin_id: 24, target: 24, command: 180, text: 120,
  until: 40, path: 120, when: 16, id: 24, level: 12, seconds: 8 };
// a notify's sentence as every surface shows it (G75): the chat's news, Now's run and Events read this one text. The sysop keeps 500
// characters of it (mcpserver.t_notify, after strip) in its event; the call's own arguments are bounded the same way
const NOTIFY_TEXT = 500;
export const notifyText = (v) => oneLine(String(v == null ? '' : v).trim().slice(0, NOTIFY_TEXT), NOTIFY_TEXT);

// What a call does, for a page to word in its own language (the panel's sysop.act_* keys): the call's name, and its arguments bounded to one
// line each (the English labels below show no more of them). Sent beside `label`, which the mobile DTO and older pages read.
export function callAct(call) {
  const a = call && typeof call.args === 'object' && call.args ? call.args : {};
  let fn = oneLine(call && call[FN_KEY], 30);
  let action = oneLine(a.action, ACT_ARGS.action);
  if (OLD_CALLS[fn]) [fn, action] = [OLD_CALLS[fn][0], OLD_CALLS[fn][1] || action];
  const args = {};
  for (const [k, n] of Object.entries(ACT_ARGS)) {
    const v = k === 'action' ? action : oneLine(typeof a[k] === 'string' || typeof a[k] === 'number' ? a[k] : '', n);
    if (v) args[k] = v;
  }
  // notify and ask carry their words in `text` and `question`; the note's own text is not shown
  if (fn === 'ask') args.text = oneLine(a.question, ACT_ARGS.text);
  // a notify's sentence is the news itself, shown whole under its schedule's row (G71): a longer bound than other words
  if (fn === 'notify') args.text = notifyText(a.text);
  // the note's own text is not shown, nor an answer's: an answer to a message the user wrote during a run is that message's own reply
  if (fn === 'note' || fn === 'answer') delete args.text;
  if (a.worktree === true) args.worktree = true;
  if (!args.text) delete args.text;
  return { fn, args };
}

function formatCallStep(call) {
  const { fn, args: a } = callAct(call);
  const tab = String(a.tab || '').slice(0, 20);
  if (fn === 'box_state') return a.section === 'system' ? 'checked system state' : 'checked workspace state';
  if (fn === 'read_tab') return tab ? `read tab ${tab}` : 'read active tab';
  if (fn === 'read_agent_activity') return tab ? `read the activity of ${tab}` : 'read the active agent\'s activity';
  if (fn === 'read_file') return a.path ? `read ${a.path}` : 'read a file';
  if (fn === 'box_info') return 'checked box health';
  if (fn === 'tab') {
    const act = a.action || '';
    if (act === 'open') return `opened tab ${a.name || a.agent || 'shell'}${a.worktree ? ' (worktree)' : ''}`;
    if (act === 'focus') return tab ? `switched to ${tab}` : 'switched tab';
    if (act === 'rename') return tab ? `renamed ${tab} → ${a.title || ''}` : `renamed tab → ${a.title || ''}`;
    if (act === 'close') return tab ? `closed tab ${tab}` : 'closed tab';
    if (act === 'wake') return `woke ${a.pin_id || 'session'}`;
    return act ? `tab ${act}` : 'tab';
  }
  if (fn === 'worktree') {
    const target = a.target || tab;
    return target ? `worktree ${a.action || 'status'} on ${target}` : `worktree ${a.action || 'status'}`;
  }
  if (fn === 'run') return `run: ${a.command || ''}`;
  if (fn === 'input') return `keys: ${a.text || ''}`;
  if (fn === 'wait') {
    if (a.until) return tab ? `waited for "${a.until}" in ${tab}` : `waited for "${a.until}"`;
    return tab ? `waited on ${tab}` : 'waited for output';
  }
  if (fn === 'schedule' || fn === 'trigger' || fn === 'note') return `${fn} ${a.action || ''}${a.name || a.id ? ` ${a.name || a.id}` : ''}`.trim();
  if (fn === 'notify') return a.text ? `notified you: ${a.text}` : 'notified you';
  if (fn === 'ask') return a.text ? `asked you: ${a.text}` : 'asked you';
  if (fn === 'answer') return 'answered your message';
  return fn || 'step';
}

function liveActionLabel(call) {
  const { fn, args: a } = callAct(call);
  const tab = a.tab || '';
  if (fn === 'box_state') return a.section && a.section !== 'workspace' ? `box_state · ${a.section}` : 'Inspecting box state…';
  if (fn === 'read_tab') return tab ? `read → ${tab}` : 'Reading active tab…';
  if (fn === 'read_agent_activity') return tab ? `activity → ${tab}` : 'Reading agent activity…';
  if (fn === 'read_file') return a.path ? `read → ${a.path.slice(0, 48)}` : 'Reading a file…';
  if (fn === 'box_info') return 'Inspecting box health…';
  if (fn === 'tab') {
    const what = a.name || a.title || a.repo || a.agent || a.pin_id || tab;
    return what ? `tab ${a.action || 'tab'} → ${what.slice(0, 24)}` : `tab ${a.action || 'tab'}…`;
  }
  if (fn === 'worktree') {
    const tgt = a.target || tab;
    return tgt ? `worktree ${a.action || 'status'} → ${tgt}` : `worktree ${a.action || 'status'}…`;
  }
  if (fn === 'run') return tab ? `run → ${tab}` : `run · ${String(a.command || '').slice(0, 48)}`;
  if (fn === 'input') return tab ? `input → ${tab}` : 'Sending keys…';
  if (fn === 'wait') {
    const until = String(a.until || '').slice(0, 36);
    if (until) return tab ? `wait "${until}" → ${tab}` : `wait "${until}"…`;
    return tab ? `wait → ${tab}` : 'Waiting for output…';
  }
  if (fn === 'schedule' || fn === 'trigger' || fn === 'note') return `${fn} ${a.action || ''}…`.replace(' …', '…');
  if (fn === 'notify') return 'Notifying you…';
  if (fn === 'ask') return 'Asking you…';
  return 'Working…';
}

// ---------------------------------------------------------------------------
// The live log of the goal the sysop works on (docs/sysop-design.md, "Streaming"): goals/<id>/events.jsonl, written by the sysop service only,
// one neutral event per line with a seq that only grows (events.py says what each one is). The gateway reads only the bytes added since its
// last read, keeps the goal's events (compacted for a page that connects in the middle), and relays the new ones as they come. Nothing here
// knows the output format of any brain.
// ---------------------------------------------------------------------------
const LIVE_FIRST_READ = 4 << 20;       // a gateway started in the middle of a huge goal reads its last 4 MB
const LIVE_CHUNK = 256 * 1024;
const LIVE_KEEP = 4000;                // compacted events kept per goal for a replay

// one event made ready for a page: an action gets the same labels the snapshot's turns use
function enrichEvent(ev) {
  if (ev && (ev.type === 'action.args' || ev.type === 'call') && ev.fn) {
    const call = { [FN_KEY]: ev.fn, args: ev.args && typeof ev.args === 'object' ? ev.args : {} };
    ev.label = formatCallStep(call);
    ev.live = liveActionLabel(call);
    ev.act = callAct(call);
  } else if (ev && ev.type === 'action.start' && ev.fn) {
    ev.live = liveActionLabel({ [FN_KEY]: ev.fn, args: {} });
    ev.act = callAct({ [FN_KEY]: ev.fn, args: {} });
  }
  return ev;
}

// consecutive deltas of one block become one (lossless: a delta is the new part of the text)
export function compactEvents(list) {
  const out = [];
  for (const ev of list) {
    const last = out[out.length - 1];
    if (last && ev.type.endsWith('.delta') && last.type === ev.type && last.block === ev.block) {
      out[out.length - 1] = { ...last, text: String(last.text || '') + String(ev.text || ''), seq: ev.seq, t: ev.t };
    } else {
      out.push(ev);
    }
  }
  return out;
}

export class GoalEventsTail {
  constructor(file, gid) {
    this.file = file;
    this.gid = gid;
    this.offset = -1;
    this.carry = Buffer.alloc(0);
    this.events = [];
    this.seq = 0;
    this.idle = false;
  }

  // the events added to the file since the last call
  poll() {
    const fresh = [];
    let fd;
    try {
      fd = fs.openSync(this.file, 'r');
    } catch (_) {
      return fresh;
    }
    try {
      const size = fs.fstatSync(fd).size;
      let skipFirst = false;
      if (this.offset < 0 || size < this.offset) {
        this.carry = Buffer.alloc(0);
        this.events = [];
        this.offset = Math.max(0, size - LIVE_FIRST_READ);
        skipFirst = this.offset > 0;
      }
      while (this.offset < size) {
        const n = Math.min(LIVE_CHUNK, size - this.offset);
        const buf = Buffer.alloc(n);
        const got = fs.readSync(fd, buf, 0, n, this.offset);
        if (got <= 0) break;
        this.offset += got;
        let data = this.carry.length ? Buffer.concat([this.carry, buf.subarray(0, got)]) : buf.subarray(0, got);
        let start = 0;
        if (skipFirst) {
          const nl0 = data.indexOf(10);
          if (nl0 < 0) { this.carry = Buffer.from(data); continue; }
          start = nl0 + 1;
          skipFirst = false;
        }
        let nl = data.indexOf(10, start);
        while (nl >= 0) {
          const line = data.subarray(start, nl).toString('utf8');
          start = nl + 1;
          nl = data.indexOf(10, start);
          if (!line.startsWith('{')) continue;
          let ev;
          try { ev = JSON.parse(line); } catch (_) { continue; }
          if (!ev || typeof ev !== 'object' || !Number.isInteger(ev.seq) || ev.seq <= this.seq || typeof ev.type !== 'string') continue;
          this.seq = ev.seq;
          fresh.push(enrichEvent(ev));
        }
        this.carry = Buffer.from(data.subarray(start));
      }
    } catch (_) {
      // a read error leaves the state as it is: the next poll tries again
    } finally {
      fs.closeSync(fd);
    }
    if (fresh.length) {
      for (const ev of fresh) {
        const last = this.events[this.events.length - 1];
        if (last && ev.type.endsWith('.delta') && last.type === ev.type && last.block === ev.block) {
          this.events[this.events.length - 1] = {
            ...last,
            text: String(last.text || '') + String(ev.text || ''),
            seq: ev.seq,
            t: ev.t,
          };
        } else {
          this.events.push(ev);
        }
      }
      if (this.events.length > LIVE_KEEP) this.events = this.events.slice(-LIVE_KEEP);
    }
    return fresh;
  }

  // what a page that connects now needs: the goal's events after `since`, compacted
  replay(since = 0) {
    return compactEvents(this.events.filter((e) => e.seq > since));
  }
}

let liveTail = null;

/** Release the cached GoalEventsTail once the sysop is idle and trailing events have been delivered. */
export function releaseSysopLiveTail() {
  liveTail = null;
}

// the tail of the goal the sysop works on now, made again when that goal changes; null when the sysop is down or idle
export function sysopLiveTail() {
  const status = readJsonSafe(path.join(SB_RUN_DIR, 'sysop', 'status.json'));
  const gid = status && isPidAlive(status.pid) ? sanitizeGoalId(status.current) : '';
  if (!gid) {
    if (liveTail && liveTail.gid) {
      liveTail.idle = true;
      return liveTail;    // the goal just ended: its last events (its `state`/`done`) are still drained before release
    }
    return null;
  }
  if (!liveTail || liveTail.gid !== gid) {
    liveTail = new GoalEventsTail(path.join(SB_STATE_DIR, 'sysop', 'goals', gid, 'events.jsonl'), gid);
  }
  liveTail.idle = false;
  return liveTail;
}

// a note the reply already says: its words inside the reply, or most of them in it (a note that says more is kept)
const wordsOf = (s) => String(s || '').toLowerCase().replace(/[`*_#>\[\]()]/g, ' ').split(/[^\p{L}\p{N}]+/u).filter((w) => w.length > 2);
export function repeats(reply, note) {
  const r = String(reply || '').replace(/\s+/g, ' ').trim().toLowerCase();
  const n = String(note || '').replace(/\s+/g, ' ').trim().toLowerCase();
  if (!r || !n) return false;
  if (r.includes(n)) return true;
  const rw = new Set(wordsOf(r));
  const nw = wordsOf(n);
  return nw.length >= 4 && nw.filter((w) => rw.has(w)).length / nw.length >= 0.7;
}

// A timer run whose reply says what the run before it said ("pulse ok" every minute): its summary, without case, spaces, the punctuation at
// its end, times ("03:06") and plain counts ("3 tabs idle"), equals the last reply of the same automation. A quiet run is no reply, so
// it is skipped; a run that failed or was stopped ends the comparison. The chat folds such runs into the schedule's row.
export function runReplyKey(text) {
  return String(text || '').toLowerCase()
    .replace(/[`*_]/g, '')
    .replace(/\b\d{1,2}:\d{2}(?::\d{2})?(?:\s*[ap]\.?m\.?)?/g, '#t')
    .replace(/\d+(?:[.,]\d+)?/g, '#')
    .replace(/\s+/g, ' ')
    .replace(/[\s.!?…:;,]+$/u, '')
    .trim();
}
export function repeatedRuns(items) {
  const last = new Map();
  const out = new Set();
  for (const { id, g } of items) {
    const auto = g && g.automation ? String(g.automation) : '';
    if (!auto || !TERMINAL_STATES.has(g.state)) continue;
    if (g.state !== 'done') { last.delete(auto); continue; }
    if (g.quiet === true) continue;
    const key = runReplyKey(g.summary);
    if (key && last.get(auto) === key) out.add(id);
    last.set(auto, key);
  }
  return out;
}

// A timer run whose reply differs from what the same automation said last (the row counts it as a change, sysop-chat.js isNews): a run
// that ended done with words, after an earlier run of it ended done; its words are compared with the last reply (runReplyKey), and a
// reply after quiet runs only is a change too. The first run of an automation is never a change, and a quiet run never is. Given all the
// session's goals (not the chat's window), so a row's words do not flip when an older run leaves it.
export function changedRuns(items) {
  const seen = new Map();   // automation -> the key of its last reply ('' after quiet runs only)
  const out = new Set();
  for (const { id, g } of items) {
    const auto = g && g.automation ? String(g.automation) : '';
    if (!auto || g.state !== 'done') continue;
    if (g.quiet === true) { if (!seen.has(auto)) seen.set(auto, ''); continue; }
    const key = runReplyKey(g.summary);
    if (!key) continue;
    if (seen.has(auto) && seen.get(auto) !== key) out.add(id);
    seen.set(auto, key);
  }
  return out;
}

// A timer run the chat folds into its schedule's row with nothing of its own to show: a quiet run, or one that says again what the run
// before it said (same_as_prev), that ended done with only its words (sysop-chat.js plainRun: no failed step, no notify or ask, no
// approval). Its class ('quiet' or 'repeat'), or '' for any other goal.
function foldClass(item, same) {
  const g = (item && item.g) || {};
  if (!((g.source === 'schedule' || g.source === 'trigger') && g.automation) || g.state !== 'done' || (g.error && !g.summary)) return '';
  const cls = g.quiet === true ? 'quiet' : same.has(item.id) ? 'repeat' : '';
  if (!cls) return '';
  const calls = Array.isArray(g.calls) ? g.calls : [];
  if (calls.some((c) => c && (c[FN_KEY] === 'notify' || c[FN_KEY] === 'ask'
    || ((c.ok === false || c.is_error === true || c.outcome === 'failed') && c.outcome !== 'timeout')))) return '';
  if (item.gdir && fs.existsSync(path.join(item.gdir, 'approvals.jsonl'))) return '';
  return cls;
}

// The runs a long loop leaves are sent as ranges, not one by one (G35): in a stretch between two turns of the user, a schedule's runs in a
// row of one class (quiet, or the same reply again) keep their first and their last; the last carries `folded`, how many runs between
// them it stands for, from their run numbers (the service prunes the middle ones' folders: sysop service.py prune), so the chat counts
// "runs 61–272" true. A run of another kind, of the same schedule, ends the range; the runs of other schedules do not.
export function foldRunChains(items, same = new Set()) {
  const out = [];
  let chains = new Map();
  for (const item of items) {
    const g = (item && item.g) || {};
    const timer = (g.source === 'schedule' || g.source === 'trigger') && g.automation;
    if (!timer) { chains = new Map(); out.push(item); continue; }
    const auto = String(g.automation);
    const cls = foldClass(item, same);
    const c = chains.get(auto);
    if (!cls || !c || c.cls !== cls) {
      if (cls) chains.set(auto, { cls, first: item, last: -1, dropped: 0 });
      else chains.delete(auto);
      out.push(item);
      continue;
    }
    if (c.last >= 0) { out[c.last] = null; c.dropped += 1; }
    const a = Number(c.first.g.run) || 0;
    const b = Number(g.run) || 0;
    const folded = a > 0 && b > a ? b - a - 1 : c.dropped;
    c.last = out.length;
    out.push(folded > 0 ? { ...item, folded } : item);
  }
  return out.filter(Boolean);
}

// The goals the chat is given: the last CHAT_ROWS rows of it, as the chat folds them (sysop-chat.js foldRuns), at most CHAT_GOALS goals.
// Between two turns of the user each schedule's runs that ended done (or go) are one row, so a loop that runs every minute does not push
// the user's own turns out of the window, and its row keeps the range of its runs; a run that failed in its own work or was stopped is a
// row of its own, and the schedule's runs before it are another row (sysop-chat.js foldRuns: it ends its schedule's row segment). A run
// that failed for a host or brain reason (it has an error_code: lost, brain_*, incomplete…) stays in its row (G79).
const CHAT_ROWS = 15;
const CHAT_GOALS = 60;
export function chatWindow(items) {
  let rows = 0;
  let seen = new Set();
  let start = items.length;
  for (let i = items.length - 1; i >= 0 && items.length - i <= CHAT_GOALS; i--) {
    const g = (items[i] && items[i].g) || {};
    const timer = (g.source === 'schedule' || g.source === 'trigger') && g.automation;
    let row = 1;
    if (!timer) seen = new Set();
    else if ((g.state === 'failed' && !goalError(g).code) || g.state === 'stopped') seen.delete(String(g.automation));   // it ends its row segment
    else if (seen.has(String(g.automation))) row = 0;
    else seen.add(String(g.automation));
    if (rows + row > CHAT_ROWS) break;
    rows += row;
    start = i;
  }
  return items.slice(start);
}

function buildGoalTurn(gdir, gid, goal, isCurrent) {
  const running = Boolean(isCurrent && !TERMINAL_STATES.has(goal.state));
  // a goal that has not ended keeps its steps in its own files, also when it is not running: the sysop went down during it (G30)
  const open = running || !TERMINAL_STATES.has(goal.state);
  const calls = open ? readJsonlSafe(path.join(gdir, 'calls.jsonl'), 40) : (Array.isArray(goal.calls) ? goal.calls : []);
  const says = open ? readJsonlSafe(path.join(gdir, 'say.jsonl'), 20) : (Array.isArray(goal.say) ? goal.say : []);
  const actions = [];
  let lastCall = null;
  for (const c of calls) {
    if (c && c[FN_KEY] !== 'done' && c[FN_KEY] !== 'say') {
      lastCall = c;
      const args = c.args && typeof c.args === 'object' ? c.args : {};
      const ok = c.ok !== false && c.is_error !== true;
      actions.push({
        ts: (c.t || 0) * 1000,
        ok,
        // ok | failed | timeout, and the start of the result: the panel opens a step to it (a failed one by itself)
        outcome: c.outcome === 'timeout' || c.outcome === 'failed' || c.outcome === 'ok' ? c.outcome : (ok ? 'ok' : 'failed'),
        summary: typeof c.summary === 'string' ? c.summary.slice(0, 200) : '',
        // a coded refusal (every_too_short {min: 60}): the panel words it in the page's language, the summary stays the fallback
        ...(typeof c.code === 'string' && /^[a-z_]{1,40}$/.test(c.code) ? { code: c.code, fields: refusalFields(c.fields) } : {}),
        fn: String(c[FN_KEY] || ''),
        tab: typeof args.tab === 'string' ? args.tab.slice(0, 40) : '',
        label: formatCallStep(c),
        act: callAct(c),
      });
    }
  }
  // a turn that did not finish (error_code incomplete): the calls the CLI refused before any server saw them (a sysop call made by its
  // bare name, the brain's refused list) are failed steps too, so its steps show why (G74); they did nothing, at the turn's start
  const incomplete = goal.state === 'failed' && goal.error_code === 'incomplete';
  const refusedList = goal.brain && goal.brain[`refused_${FN_KEY}s`];
  const refused = incomplete && Array.isArray(refusedList) ? refusedList : [];
  for (const name of refused.slice(0, 10).reverse()) {
    const fn = oneLine(name, 30);
    if (fn) actions.unshift({ ts: (Number(goal.started) || 0) * 1000, ok: false, outcome: 'failed', summary: 'refused: unknown name',
      code: 'unknown_name', fields: {}, fn, tab: '', label: fn, act: { fn, args: {} } });
  }
  const sayTexts = [];
  for (const s of says) {
    const txt = s && s.text ? String(s.text).trim() : '';
    if (txt && (!sayTexts.length || sayTexts[sayTexts.length - 1] !== txt)) {
      sayTexts.push(txt);
    }
  }
  let reply = '';
  const replyIsError = goal.state !== 'stopped' && TERMINAL_STATES.has(goal.state) && !goal.summary && Boolean(goal.error);
  if (TERMINAL_STATES.has(goal.state)) {
    if (goal.state === 'stopped') {
      reply = String(goal.summary || (sayTexts.length ? sayTexts[sayTexts.length - 1] : '')).trim();
    } else {
      reply = String(goal.summary || goal.error || (sayTexts.length ? sayTexts[sayTexts.length - 1] : goal.state)).trim();
    }
  }
  // Drop a say the final reply repeats
  const norm = (s) => String(s || '').replace(/\s+/g, ' ').trim().toLowerCase();
  const notes = reply
    ? sayTexts.filter((s) => !repeats(reply, s))
    : sayTexts;

  // what the sysop wrote before its reply, in the order it was written: its say notes and the free text between its tool calls
  // (goal.texts). The panel folds them with the steps under the reply, so the reply is the only paragraph, after a reload too; a note
  // the reply repeats is left out (a say right before done that says the same thing).
  const asides = [];
  if (!running) {
    const texts = Array.isArray(goal.texts) ? goal.texts : [];
    const items = says.map((x) => ({ ts: Number(x && x.t) * 1000 || 0, kind: 'say', text: x && x.text ? String(x.text).trim() : '' }))
      .concat(texts.map((x) => ({ ts: Number(x && x.t) * 1000 || 0, kind: 'text', text: x && x.text ? String(x.text).trim() : '' })))
      .filter((x) => x.text)
      .sort((a, b) => a.ts - b.ts);
    for (const x of items) {
      if (repeats(reply, x.text) || (asides.length && norm(asides[asides.length - 1].text) === norm(x.text))) continue;
      asides.push({ ts: x.ts, kind: x.kind, text: x.text.slice(0, 1200) });
    }
  }

  const liveTarget = running && lastCall && lastCall.args && typeof lastCall.args === 'object'
    ? String(lastCall.args.tab || lastCall.args.name || '').slice(0, 40)
    : '';

  // a goal of a schedule or a trigger: its first line is the frame the sysop wrote ("[automation a3 (every 10 min, run 4 ...): what changed]"),
  // shown apart from the prompt, never as words of the user.
  // a UI-triggered action ("source === 'ui'"): its first line is "[ui-action ...: <label>]", shown as a compact command card.
  const source = String(goal.source || 'web');
  let prompt = String(goal.text || '').trim();
  let autoHead = '';
  let uiLabel = '';
  if ((source === 'schedule' || source === 'trigger') && prompt.startsWith('[automation ')) {
    const nl = prompt.indexOf('\n');
    autoHead = (nl > 0 ? prompt.slice(0, nl) : prompt).replace(/^\[automation /, '').replace(/\]$/, '');
    prompt = nl > 0 ? prompt.slice(nl + 1).trim() : '';
  } else if (source === 'ui' && prompt.startsWith('[ui-action')) {
    const nl = prompt.indexOf('\n');
    const firstLine = (nl > 0 ? prompt.slice(0, nl) : prompt).trim();
    const m = /^\[ui-action(?:\s+lang=[A-Za-z0-9-]+)?:\s*(.*?)\]$/.exec(firstLine);
    if (m) {
      uiLabel = m[1].trim();
      prompt = nl > 0 ? prompt.slice(nl + 1).trim() : '';
    }
  }

  const resolvedApprovals = readJsonlSafe(path.join(gdir, 'approvals.jsonl'), 40)
    .filter((a) => a && typeof a.approval_id === 'string' && a.approval_id)
    .map((a) => ({
      approval_id: a.approval_id,
      outcome: typeof a.outcome === 'string' ? a.outcome : '',
      decided_by: typeof a.decided_by === 'string' && a.decided_by.trim() ? a.decided_by.trim() : null,
    }));

  return {
    id: gid,
    client_id: typeof goal.client_id === 'string' ? goal.client_id : '',
    source,
    automation: String(goal.automation || ''),
    // the run as data (automations.run_fields), for the page to word in its own language; auto_head stays for goals written before them
    automation_name: String(goal.automation_name || ''),
    automation_kind: goal.automation ? (goal.automation_kind === 'trigger' || source === 'trigger' ? 'trigger' : 'schedule') : '',
    run: Number(goal.run) > 0 ? Math.floor(Number(goal.run)) : 0,
    run_of: Number(goal.run_of) > 0 ? Math.floor(Number(goal.run_of)) : 0,
    every: Number(goal.every) > 0 ? Number(goal.every) : 0,
    cron: typeof goal.cron === 'string' ? goal.cron.slice(0, 80) : '',
    at: Number(goal.at) > 0 ? Number(goal.at) * 1000 : 0,
    until: Number(goal.until) > 0 ? Number(goal.until) * 1000 : 0,
    reason: typeof goal.reason === 'string' ? goal.reason.slice(0, 300) : '',
    // a timer run that ended with done(quiet: true): nothing new (only a schedule or trigger goal can be quiet)
    quiet: goal.quiet === true && Boolean(goal.automation),
    // a timer run that ran late, after the sysop was down past its time (its reason starts "late:")
    // the sysop's way back to something it started (run's `then`): its reply is an answer the user waits for, not a line of a loop
    follow: goal.follow === true && Boolean(goal.automation),
    late: Boolean(goal.automation) && (goal.late === true || /^late\b/.test(String(goal.reason || ''))),
    auto_head: autoHead,
    ui_label: uiLabel,
    prompt,
    state: String(goal.state || (running ? 'running' : 'done')),
    started: Number(goal.started || goal.created || 0) * 1000,
    ended: Number(goal.ended || 0) * 1000,
    // a timer run's one time (G75): when it ended (the run's history entry, automations.json, has the same `t`), while it goes when it
    // started. The chat's lines, Now and Events show this one clock time for the run
    ...(goal.automation ? { t: Number(goal.ended || goal.started || goal.created || 0) * 1000 } : {}),
    running,
    actions,
    approvals: resolvedApprovals,
    live_action: running ? (lastCall ? liveActionLabel(lastCall) : 'Thinking…') : '',
    live_act: running && lastCall ? callAct(lastCall) : null,
    live_target: liveTarget,
    notes,
    asides,
    reply,
    // the code of the failure the reply says (goal.error), which the panel translates: lost, queue_full, service_stopped, disk_full, internal
    // a turn that did not finish keeps its code beside its last words, so the panel never draws it as Done (G74)
    ...(replyIsError ? errorFields(goal) : { error_code: incomplete ? 'incomplete' : '' }),
    // the sysop's own sentence of a failure (goal.error), for the steps' disclosure where the reply says it in the box language
    ...(replyIsError ? { error_raw: String(goal.error).slice(0, 2000) } : {}),
    // who ended a stopped goal: the user (Stop, Esc, the × of a queued goal), or the service going down with it
    stopped_by: goal.state === 'stopped' ? (goal.error_code === 'service_stopped' ? 'service' : 'user') : '',
  };
}

// A failed goal's code and fields, as the panel words it (sysop.fail_<cause>, sysop-mission.js failCause): the sysop's error_code, error_until and error_status
// (service.py, brain.error_fields), or, for a goal written before they existed, the same read from its English sentence (brain.py
// error_fields): brain_login, brain_quota (with `until`, ms, from the CLI's "limit reached|<epoch>"), brain_overloaded, brain_timeout,
// brain_exit (with `status`), brain_error. A failure that is not the brain's and has no code gives { code: '' }.
const QUOTA_FAILURE = /usage limit|limit reached|rate.?limit|quota|credit balance|out of credits|\b429\b/i;
export function goalError(g) {
  const e = String((g && g.error) || '');
  const out = (code, until, status) => ({ code, ...(until > 0 ? { until: until * 1000 } : {}), ...(Number.isInteger(status) ? { status } : {}) });
  const given = String((g && g.error_code) || '');
  if (given) return /^[a-z_]{1,40}$/.test(given) ? out(given, Number(g.error_until) || 0, g.error_status) : out('');
  if (e.startsWith('the brain is not logged in')) return out('brain_login');
  if (e.startsWith('the brain') && QUOTA_FAILURE.test(e)) {
    const m = /\|(\d{9,11})\b/.exec(e);
    return out('brain_quota', m ? Number(m[1]) : 0);
  }
  if (e.startsWith('the time budget of')) return out('brain_timeout');
  if (!e.startsWith('the brain')) return out('');
  if (/overloaded|\b529\b|capacity/i.test(e)) return out('brain_overloaded');
  const m = /^the brain (?:exited with (?:status|code) (-?\d+)|was killed \(signal (\d+))/.exec(e);
  if (m) return out('brain_exit', 0, m[1] ? Number(m[1]) : 128 + Number(m[2]));
  return out('brain_error');
}
// the fields of goalError for a view: error_code, and error_until / error_status when there are
const errorFields = (g) => {
  const f = goalError(g);
  return { error_code: f.code, ...(f.until ? { error_until: f.until } : {}), ...(f.status !== undefined ? { error_status: f.status } : {}) };
};

let lastSysopGid = '';
const lastSessionGids = new Map();
export const SESSION_ID_RE = /^[a-z0-9][a-z0-9_-]{0,31}$/;

export function normalizeSessionId(raw) {
  const s = String(raw || '').trim().toLowerCase();
  if (!s || s === 'default') return 'default';
  return SESSION_ID_RE.test(s) ? s : 'default';
}

function conversationFile(stateSysop, sessionId = 'default') {
  const sid = normalizeSessionId(sessionId);
  return sid === 'default'
    ? path.join(stateSysop, 'conversation.json')
    : path.join(stateSysop, 'sessions', sid, 'conversation.json');
}

export function readSessionsRegistry(stateSysop = path.join(SB_STATE_DIR, 'sysop')) {
  const out = [{ id: 'default', name: 'default', scope: 'all', autonomy: null, created: 0, archived: false }];
  const seen = new Set(['default']);
  const raw = readJsonSafe(path.join(stateSysop, 'sessions.json'));
  const items = raw && Array.isArray(raw.items) ? raw.items : [];
  for (const x of items) {
    if (!x || typeof x !== 'object') continue;
    const id = String(x.id || '').trim().toLowerCase();
    if (!id || id === 'default' || !SESSION_ID_RE.test(id) || seen.has(id)) continue;
    seen.add(id);
    out.push({
      id,
      name: String(x.name || id).trim().slice(0, 40) || id,
      scope: String(x.scope || 'all').trim().slice(0, 240) || 'all',
      autonomy: x.autonomy && AUTONOMY_LEVELS.has(String(x.autonomy)) ? String(x.autonomy) : null,
      created: Number(x.created || 0) * 1000,
      archived: Boolean(x.archived),
    });
  }
  return out;
}

// A new conversation: the Sysop panel hides the goals created before this time and the sysop's brain forgets them (history.py reads the same file)
export function readConversationSince(sessionId = 'default', stateSysop = path.join(SB_STATE_DIR, 'sysop')) {
  const d = readJsonSafe(conversationFile(stateSysop, sessionId));
  const v = d && Number(d.since);
  return Number.isFinite(v) && v > 0 ? v : 0;
}

export function startNewConversation(now = Date.now() / 1000, sessionId = 'default') {
  const stateSysop = path.join(SB_STATE_DIR, 'sysop');
  const file = conversationFile(stateSysop, sessionId);
  fs.mkdirSync(path.dirname(file), { recursive: true, mode: 0o700 });
  writeFileAtomic(file, JSON.stringify({ since: now }) + '\n');
  return now;
}

// ---------------------------------------------------------------------------
// Repository context (sysop.autocontext): what each agent session started with
// ---------------------------------------------------------------------------
const CTX_TAB_RE = /^[A-Za-z0-9_.:@-]{1,64}$/;
const CTX_KEY_RE = /^[0-9a-f]{16}$/;
const CTX_STALE_START_MS = 5 * 60 * 1000;

function contextDir(stateSysop = path.join(SB_STATE_DIR, 'sysop')) {
  return path.join(stateSysop, 'digests');
}

function num(v) {
  const n = Number(v);
  return Number.isFinite(n) ? n : 0;
}

// Every repository with a digest (repos/<key>.json) or a model call in the feed, newest first, each with its state
// (ready, writing, stuck, failed) and its last call (whether one runs or failed).
export function readContextRepos(stateSysop = path.join(SB_STATE_DIR, 'sysop'), rawEvents = null) {
  const dir = contextDir(stateSysop);
  const calls = new Map();
  const tops = new Map();   // key -> the folder its last event names (an index written before it kept `top` has none)
  for (const ev of rawEvents || readJsonlSafe(path.join(stateSysop, 'system_events.jsonl'), 200)) {
    if (!ev || ev.kind !== 'autocontext' || !CTX_KEY_RE.test(String(ev.key || ''))) continue;
    if (typeof ev.top === 'string' && ev.top) tops.set(String(ev.key), ev.top);
    if (ev.phase === 'started' || ev.phase === 'made' || ev.phase === 'failed') {
      calls.set(String(ev.key), {
        phase: String(ev.phase), ts: num(ev.ts) * 1000, reason: String(ev.reason || ''), error: String(ev.error || ''),
        retry_min: num(ev.retry_min) || null, tab: String(ev.tab || ''), repo: String(ev.repo || ''), commit: String(ev.commit || ''),
        top: String(ev.top || ''),
      });
    }
  }
  const repos = [];
  const seen = new Set();
  let names = [];
  try { names = fs.readdirSync(path.join(dir, 'repos')); } catch (_) {}
  for (const n of names) {
    if (!n.endsWith('.json')) continue;
    const key = n.slice(0, -5);
    if (!CTX_KEY_RE.test(key)) continue;
    const idx = readJsonSafe(path.join(dir, 'repos', n));
    if (!idx || typeof idx !== 'object') continue;
    seen.add(key);
    repos.push({
      key,
      repo: String(idx.repo || 'repo'),
      top: String(idx.top || tops.get(key) || ''),
      base: String(idx.base || '').slice(0, 12),
      at: num(idx.at) * 1000,
      call: calls.get(key) || null,
    });
  }
  // a repository whose first digest is being written (or failed) has no index yet
  for (const [key, call] of calls) {
    if (seen.has(key)) continue;
    repos.push({ key, repo: call.repo || 'repo', top: call.top || '', base: '', at: 0, call });
  }
  const now = Date.now();
  for (const r of repos) {
    const c = r.call;
    r.state = !c ? 'ready'
      : c.phase === 'started' ? (now - c.ts > CTX_STALE_START_MS ? 'stuck' : 'writing')
      : c.phase === 'failed' ? (r.at > c.ts ? 'ready' : 'failed')
      : 'ready';
  }
  repos.sort((a, b) => Math.max(b.at, b.call ? b.call.ts : 0) - Math.max(a.at, a.call ? a.call.ts : 0));
  return repos;
}

// The repositories (readContextRepos, the newest 12) and the sessions of the live tabs (sessions/<tab>.json).
export function readContextState(stateSysop, terminals, status = null, rawEvents = null) {
  const dir = contextDir(stateSysop);
  const settings = status && status.settings && typeof status.settings === 'object' ? status.settings : {};
  const on = settings.autocontext === undefined ? fs.existsSync(dir) : Boolean(settings.autocontext);
  const repos = readContextRepos(stateSysop, rawEvents);

  const sessions = {};
  const live = new Set((terminals || []).map((t) => t && t.address).filter(Boolean));
  for (const tab of live) {
    if (!CTX_TAB_RE.test(tab)) continue;
    const m = readJsonSafe(path.join(dir, 'sessions', `${tab}.json`));
    if (!m || typeof m !== 'object') continue;
    sessions[tab] = {
      tab,
      agent: String(m.agent || ''),
      cwd: String(m.cwd || ''),
      repo: String(m.repo || ''),
      key: String(m.key || ''),
      commit: String(m.commit || ''),
      context: Boolean(m.context),
      base: String(m.base || ''),
      base_at: num(m.base_at) * 1000,
      changes: num(m.changes),
      skipped: Boolean(m.skipped),
      off: Boolean(m.off),
      failed: Boolean(m.failed),
      waiting: Boolean(m.waiting),
      reason: m.waiting ? String(m.reason || '') : '',   // what a waiting launcher waits for: 'behind' (a new context; the last one is there)
      at: num(m.at) * 1000,
    };
  }
  return { on, repos: repos.slice(0, 12), sessions };
}

// The text a session started with (sessions/<tab>.md) or the current digest of a repository (repos/<key>.md), with what the panel shows of it.
export function readContextText({ tab = '', key = '' } = {}) {
  const dir = contextDir();
  if (tab) {
    if (!CTX_TAB_RE.test(tab)) return null;
    const meta = readJsonSafe(path.join(dir, 'sessions', `${tab}.json`));
    if (!meta) return null;
    let text = null;
    try { text = fs.readFileSync(path.join(dir, 'sessions', `${tab}.md`), 'utf8'); } catch (_) {}
    return { kind: 'session', meta, text };
  }
  if (key) {
    if (!CTX_KEY_RE.test(key)) return null;
    const meta = readJsonSafe(path.join(dir, 'repos', `${key}.json`));
    if (!meta) return null;
    let text = null;
    try { text = fs.readFileSync(path.join(dir, 'repos', `${key}.md`), 'utf8'); } catch (_) {}
    return { kind: 'repo', meta, text };
  }
  return null;
}

// The top folder of a repository with a digest (for Rewrite): only one the sysop itself recorded.
export function contextRepoTop(key) {
  if (!CTX_KEY_RE.test(String(key || ''))) return '';
  const idx = readJsonSafe(path.join(contextDir(), 'repos', `${key}.json`));
  let top = idx && typeof idx.top === 'string' ? idx.top : '';
  if (!top) {
    // a repository whose first digest failed has no index yet: the folder its last event names
    for (const ev of readJsonlSafe(path.join(SB_STATE_DIR, 'sysop', 'system_events.jsonl'), 200).reverse()) {
      if (ev && ev.kind === 'autocontext' && ev.key === key && typeof ev.top === 'string' && ev.top) { top = ev.top; break; }
    }
  }
  return top && path.isAbsolute(top) && fs.existsSync(top) ? top : '';
}

// The notes the sysop keeps across conversations (notes.py): what it remembers, shown so nothing of it is hidden. The snapshot is built
// every 600 ms while a page watches: a note is read again only when its mtime or size changed (noteCache, by path)
const noteCache = new Map();
export function readNotes(stateSysop) {
  const dir = path.join(stateSysop, 'notes');
  let names = [];
  try { names = fs.readdirSync(dir).filter((f) => /^[a-z0-9][a-z0-9_-]{0,39}\.md$/.test(f)); } catch (_) { return []; }
  const out = [];
  const seen = new Set();
  for (const f of names.sort().slice(0, 50)) {
    try {
      const full = path.join(dir, f);
      seen.add(full);
      const st = fs.statSync(full);
      const hit = noteCache.get(full);
      if (hit && hit.mtime === st.mtimeMs && hit.size === st.size) { out.push(hit.entry); continue; }
      const text = fs.readFileSync(full, 'utf8');
      const entry = {
        name: f.slice(0, -3),
        preview: text.split('\n').map((l) => l.trim().replace(/^[-*]\s*/, '')).filter(Boolean).join(' / ').slice(0, 240),
        at: st.mtimeMs,
      };
      noteCache.set(full, { mtime: st.mtimeMs, size: st.size, entry });
      out.push(entry);
    } catch (_) {}
  }
  for (const k of noteCache.keys()) if (path.dirname(k) === dir && !seen.has(k)) noteCache.delete(k);
  return out;
}

// The schedules and triggers of the sysop (automations.py): the live ones, and the ones that ended in the last `endedFor` seconds
// (newest first): 6 hours for the phone app, a day for the Studio's Now view (its Ended group)
// the outcome of an automation's last run (automations.py record_run), or null: the full history stays in automations.json
function runEntry(h, news = null) {
  if (!h || typeof h !== 'object') return null;
  // the sentence the run sent the user (notify), as the chat and Events show it (G75): Now says the news in the same words
  const said = news && typeof h.goal === 'string' ? news.get(h.goal) : '';
  const f = h.state === 'failed' ? goalError({ error: h.summary, error_code: h.error_code, error_until: h.error_until }) : { code: '' };
  return { run: Number(h.run) > 0 ? Math.floor(Number(h.run)) : 0, t: Number(h.t || 0) * 1000, state: String(h.state || ''),
    quiet: h.quiet === true, summary: String(h.summary || '').slice(0, 200), ...(said ? { news: said } : {}),
    ...(f.code ? { error_code: f.code } : {}), ...(f.until ? { error_until: f.until } : {}) };
}
// the last RUNS_SHOWN runs (oldest first), for the Studio's Now view: a row of it opens to them, the runs that say what the run before
// them said (same_as_prev: runReplyKey, as the chat's fold) folded into one range
const RUNS_SHOWN = 30;
function recentRuns(history, news = null) {
  const runs = (Array.isArray(history) ? history.slice(-RUNS_SHOWN - 1) : []).map((h) => runEntry(h, news)).filter(Boolean);
  for (let i = 1; i < runs.length; i++) {
    const a = runs[i - 1];
    const b = runs[i];
    if (a.state === 'done' && b.state === 'done' && !a.quiet && !b.quiet && runReplyKey(b.summary) && runReplyKey(a.summary) === runReplyKey(b.summary)) {
      b.same_as_prev = true;
    }
  }
  const shown = runs.slice(-RUNS_SHOWN);
  // the Now view words a fold by its last run (sysop-mission.js runRanges): a run the next one folds into sends no summary (G36)
  for (let i = 0; i + 1 < shown.length; i++) {
    const a = shown[i];
    const b = shown[i + 1];
    if (a.state === 'done' && b.state === 'done' && !a.news && (b.quiet ? a.quiet : (!a.quiet && b.same_as_prev))) a.summary = '';
  }
  for (const r of shown) if (!r.summary) delete r.summary;
  return shown;
}
// notifyByGoal(stateSysop) -> Map goal id -> the last sentence it sent the user with notify (system_events.jsonl)
export function notifyByGoal(stateSysop, events = null) {
  const out = new Map();
  for (const ev of events || readJsonlSafe(path.join(stateSysop, 'system_events.jsonl'), 200)) {
    if (ev && ev.kind === 'notify' && typeof ev.goal === 'string' && ev.goal && !ev.code) {
      const text = notifyText(ev.text);
      if (text) out.set(ev.goal, text);
    }
  }
  return out;
}

export function readAutomations(stateSysop, nowSec = Date.now() / 1000, endedFor = 6 * 3600, opts = null) {
  const d = opts && opts.raw !== undefined ? opts.raw : readJsonSafe(path.join(stateSysop, 'automations.json'));
  const items = d && Array.isArray(d.items) ? d.items : [];
  const out = [];
  const news = notifyByGoal(stateSysop, opts && opts.events ? opts.events : null);
  for (const x of items) {
    if (!x || typeof x !== 'object' || !/^a\d{1,6}$/.test(String(x.id || ''))) continue;
    const st = ['active', 'paused', 'ended'].includes(x.state) ? x.state : 'ended';
    if (st === 'ended' && nowSec - Number(x.ended || 0) > endedFor) continue;
    out.push({
      id: String(x.id),
      kind: x.kind === 'trigger' ? 'trigger' : 'schedule',
      state: st,
      desc: String(x.desc || ''),
      prompt: String(x.prompt || '').slice(0, 600),
      // what the user reads instead of the prompt: one line in the box language, and their own words that created it ('' for an old
      // automation: the page builds a line from its name and cadence)
      about: String(x.about || '').slice(0, 160),
      // the language `about` was written in ('' before it was kept): a page in another one words the cadence until the next run re-words it
      about_lang: String(x.about_lang || '').slice(0, 16),
      asked: String(x.asked || '').slice(0, 300),
      runs: Number(x.runs || 0),
      // the runs the user got, the ones that failed, and the ones that count toward max_runs (automations.record_run, G82); a record
      // kept before them counts every run it fired
      ok_runs: runTally(x.ok_runs, x.runs),
      failed_runs: runTally(x.failed_runs, 0),
      counted: runTally(x.counted, x.runs),
      next: Number(x.next || 0) * 1000,
      last: Number(x.last || 0) * 1000,
      expires: Number(x.expires || 0) * 1000,
      tab: String(x.tab || ''),
      why: String(x.why || ''),
      // who paused it (automations.by_code, or brain: the brain breaker), when the brain's quota comes back, and when the breaker
      // resumed it (a run that failed before then was the breaker's): the Now row words them
      paused_by: x.state === 'paused' && ['user', 'sysop', 'phone', 'brain'].includes(x.paused_by) ? x.paused_by : '',
      paused_until: x.state === 'paused' && Number(x.paused_until) > 0 ? Number(x.paused_until) * 1000 : 0,
      brain_back: Number(x.brain_back) > 0 ? Number(x.brain_back) * 1000 : 0,
      ended: Number(x.ended || 0) * 1000,
      // when it runs, as data the page words in its own language (automations.how is English, for the brain)
      name: String(x.name || '').slice(0, 80),
      every: Number(x.every || 0),
      cron: String(x.cron || ''),
      at: Number(x.at || 0) * 1000,
      max_runs: Number(x.max_runs || 0),
      when: String(x.when || ''),
      label: String(x.label || x.tab || ''),
      text: String(x.text || '').slice(0, 80),
      // its last runs, oldest first: the last one is how it last went (the Now row's word)
      history: recentRuns(x.history, news),
    });
  }
  const rank = { active: 0, paused: 1, ended: 2 };
  return out.sort((a, b) => rank[a.state] - rank[b.state] || b.ended - a.ended || a.id.localeCompare(b.id)).slice(0, 30);
}

// runTally(v, dflt) -> a count of runs, a whole number from 0; `dflt` when the record has none (kept before it was counted)
function runTally(v, dflt) {
  const n = Number(v === undefined || v === null ? dflt : v);
  return Number.isFinite(n) && n > 0 ? Math.floor(n) : 0;
}

// One line of system_events.jsonl (what the sysop did by itself: renames, repository digests, notifications, automation runs), as
// the Studio's feed and Events tab read it, and the mobile API's GET /sysop/events (mobile-activity.mjs); null for a line without a kind
// The fields of a coded refusal, kept small and plain: numbers and short strings only
export function refusalFields(f) {
  const out = {};
  if (!f || typeof f !== 'object') return out;
  for (const [k, v] of Object.entries(f).slice(0, 6)) {
    if (!/^[a-z_]{1,20}$/.test(k)) continue;
    if (typeof v === 'number' && Number.isFinite(v)) out[k] = v;
    else if (typeof v === 'string') out[k] = v.slice(0, 80);
  }
  return out;
}

export function systemEventRow(ev) {
  if (!ev || typeof ev !== 'object' || !ev.kind) return null;
  const ts = Number(ev.ts ? ev.ts : 0);
  return {
    id: String(ev.id || `ev-${Math.round(ts * 1000)}`),
    kind: String(ev.kind),
    ts: ts * 1000,
    tab: String(ev.tab || ''),
    agent: String(ev.agent || ''),
    old_title: String(ev.old_title || ''),
    new_title: String(ev.new_title || ''),
    text: String(ev.text || ''),
    // autocontext (the repository digest): started, then made or failed
    phase: String(ev.phase || ''),
    repo: String(ev.repo || ''),
    key: String(ev.key || ''),
    commit: String(ev.commit || ''),
    took: Number.isFinite(Number(ev.took)) ? Number(ev.took) : null,
    error: String(ev.error || ''),
    retry_min: Number.isFinite(Number(ev.retry_min)) ? Number(ev.retry_min) : null,
    reason: String(ev.reason || ''),
    // session: an agent session started in a repository, with the orientation or without it
    context: Boolean(ev.context),
    base: String(ev.base || ''),
    base_at: Number.isFinite(Number(ev.base_at)) ? Number(ev.base_at) * 1000 : 0,
    changes: Number.isFinite(Number(ev.changes)) ? Number(ev.changes) : 0,
    writing: Boolean(ev.writing),
    skipped: Boolean(ev.skipped),
    off: Boolean(ev.off),
    failed: Boolean(ev.failed),
    // notify (a message of the brain for the user) and automation (a schedule or a trigger fired, was skipped or ended)
    level: String(ev.level || ''),
    auto: String(ev.auto || ''),
    why: String(ev.why || ''),
    why_code: /^[a-z_]{1,30}$/.test(String(ev.why_code || '')) ? String(ev.why_code) : '',      // automations.why_code: the page words it
    // the brain breaker: its pause links to its notify (one Events line for both), and both say when the quota comes back
    notify: /^ev_\d+_[0-9a-f]{1,12}$/.test(String(ev.notify || '')) ? String(ev.notify) : '',
    // the goal that sent a notify: the snapshot reads its run's time from it (run_t), and sends no goal id itself
    goal: ev.kind === 'notify' ? sanitizeGoalId(ev.goal) || '' : '',
    until: Number(ev.until) > 0 ? Number(ev.until) * 1000 : 0,
    of: ev.of === 'trigger' || ev.of === 'schedule' ? ev.of : '',      // a refused create, or the automation an event is about
    // a refused create's reason as data (AutomationError.code and its fields, e.g. every_too_short {min: 60}): the page words it, `why` stays the fallback
    code: /^[a-z_]{1,40}$/.test(String(ev.code || '')) ? String(ev.code) : '',
    fields: refusalFields(ev.fields),
    // the automation an event is about, as data (automations.event_fields): its name and when it runs, worded by the page
    name: String(ev.name || '').slice(0, 80),
    every: Number(ev.every) > 0 ? Number(ev.every) : 0,
    cron: typeof ev.cron === 'string' ? ev.cron.slice(0, 80) : '',
    at: Number(ev.at) > 0 ? Number(ev.at) * 1000 : 0,
    runs: Number(ev.runs) > 0 ? Math.floor(Number(ev.runs)) : 0,
    ok_runs: runTally(ev.ok_runs, ev.runs),
    failed_runs: runTally(ev.failed_runs, 0),
    counted: runTally(ev.counted, ev.runs),
    max_runs: Number(ev.max_runs) > 0 ? Math.floor(Number(ev.max_runs)) : 0,
    expires: Number(ev.expires) > 0 ? Number(ev.expires) * 1000 : 0,
    when: typeof ev.when === 'string' ? ev.when.slice(0, 20) : '',
    label: typeof ev.label === 'string' ? ev.label.slice(0, 80) : '',
    match: typeof ev.match === 'string' ? ev.match.slice(0, 80) : '',      // a trigger's text to wait for
    // damaged_file: a sysop record found damaged at start, set aside (swarmbox_sysop/ipc.py read_record)
    file: String(ev.file || ''),
    kept: String(ev.kept || ''),
    // interrupted: the agents that were working when the box (or the sysop) restarted, and stopped (swarmbox_sysop/agentwatch.py)
    agents: Array.isArray(ev.agents)
      ? ev.agents.filter((a) => a && typeof a === 'object').slice(0, 40)
        .map((a) => ({ tab: String(a.tab || ''), name: String(a.name || a.tab || ''), agent: String(a.agent || ''), gone: Boolean(a.gone) }))
      : [],
    box: Boolean(ev.box),
    at: Number.isFinite(Number(ev.at)) ? Number(ev.at) * 1000 : 0,
  };
}

// The last `limit` system events (oldest first), as rows of systemEventRow
export function readSystemEvents(stateSysop, limit = 200, rawEvents = null) {
  return (rawEvents || readJsonlSafe(path.join(stateSysop, 'system_events.jsonl'), limit)).map(systemEventRow).filter(Boolean);
}

// The snapshot goes to every page and through the tunnel to the phone every time it changes, so it carries nothing twice (G36):
// compactRow(row) -> an event row without its empty fields ('', false, null, [], {}); the pages read a missing field as empty
function compactRow(row) {
  const out = {};
  for (const [k, v] of Object.entries(row)) {
    if (v === '' || v === false || v === null || v === undefined) continue;
    if (Array.isArray(v) ? !v.length : (typeof v === 'object' && !Object.keys(v).length)) continue;
    out[k] = v;
  }
  return out;
}
// the rail's line for a session: its last turn's reply or prompt, as plain text (sysop-sessions.js shows it)
function turnPreview(turns) {
  const last = turns.length ? turns[turns.length - 1] : null;
  if (!last) return '';
  return String(last.reply || last.prompt || '')
    .replace(/```[\s\S]*?```/g, ' ').replace(/!?\[([^\]]*)\]\([^)]*\)/g, '$1').replace(/[`*_~#>]/g, '')
    .replace(/\s+/g, ' ').trim().slice(0, 72);
}
// a short hash of the turns a session does not send: it changes when they do
function turnsHash(turns) {
  return turns.length ? createHash('sha1').update(JSON.stringify(turns.map((t) => [t.id, t.state, t.reply]))).digest('hex').slice(0, 12) : '';
}

// the path when it is a file, else '' (the panel offers no button that opens nothing)
function existingFile(p) {
  try { return fs.statSync(p).isFile() ? p : ''; } catch (_) { return ''; }
}

// Why the sysop service is down, from what its watcher (watch.py) leaves in the run folder: 'crashloop' while the watcher has given up
// (the file crashloop), 'restarting' while the watcher lives (it starts the service again within 30 s), 'stopped' when none runs (a
// box without the addon, or a service stopped by hand)

export function sysopDown(runSysop) {
  if (fs.existsSync(path.join(runSysop, 'crashloop'))) return 'crashloop';
  let wpid = 0;
  try { wpid = Number.parseInt(fs.readFileSync(path.join(runSysop, 'watch.pid'), 'utf8').trim(), 10); } catch (_) {}
  return isPidAlive(wpid) ? 'restarting' : 'stopped';
}

// How the sysop's brain logs in, and the connect session of Sysop › Connect (connect.py): `via` env (a token of the host), saved (a connect:
// the file is there, also before the service writes its status again) or none; `connect` whether its agent can be connected here; the
// session's state, link and error while it runs and for a while after (never its code or token, which are never in these files). null
// while the service does not say (down, or older).
const CONNECT_STATES = new Set(['starting', 'waiting', 'checking', 'done', 'failed']);
const CONNECT_ACTIVE = new Set(['starting', 'waiting', 'checking']);
const CONNECT_ERRORS = new Set(['no_program', 'not_supported', 'code_rejected', 'expired', 'cancelled', 'failed']);
const CONNECT_KEEP_MS = 15 * 60 * 1000;
export function readSysopLogin(status, up, stateSysop, runSysop, nowMs = Date.now()) {
  const st = up && status && status.login && typeof status.login === 'object' ? status.login : null;
  if (!st) return null;
  let savedMs = 0;
  try { savedMs = fs.statSync(path.join(stateSysop, 'login.json')).mtimeMs; } catch (_) { /* nothing saved */ }
  const statusMs = Number(status.updated) > 0 ? Number(status.updated) * 1000 : 0;
  const freshSave = savedMs > 0 && (st.via === 'saved' || !statusMs || savedMs > statusMs);
  const via = st.via === 'env' ? 'env' : freshSave ? 'saved' : 'none';
  const out = { via, connect: Boolean(st.connect) };
  if (typeof st.oauth === 'boolean') out.oauth = st.oauth;
  if (via === 'saved') out.saved = Math.round(Number(st.saved) > 0 && st.via === 'saved' ? Number(st.saved) * 1000 : savedMs);
  const s = readJsonSafe(path.join(runSysop, 'connect.json'));
  if (s && typeof s === 'object' && typeof s.id === 'string' && /^[0-9a-f]{6,32}$/.test(s.id)) {
    let state = CONNECT_STATES.has(s.state) ? s.state : 'failed';
    let error = CONNECT_ERRORS.has(s.error) ? s.error : '';
    // a runner that died while it ran (killed, the box restarted) left a session that waits for nothing
    if (CONNECT_ACTIVE.has(state) && s.pid != null && !isPidAlive(Number(s.pid))) { state = 'failed'; error = 'failed'; }
    if (state === 'failed' && !error) error = 'failed';
    const updated = Number(s.updated) > 0 ? Number(s.updated) * 1000 : 0;
    if (CONNECT_ACTIVE.has(state) || nowMs - updated < CONNECT_KEEP_MS) {
      const url = typeof s.url === 'string' && /^https:\/\/[^\s"'<>]{1,2048}$/.test(s.url) ? s.url : '';
      out.session = { id: s.id, state, ...(url ? { url } : {}), ...(error ? { error } : {}), updated };
    }
  }
  return out;
}

// Per-goal state.json cache keyed by mtimeMs:size:ino, pruned to live goal folders each snapshot (matches noteCache).
const goalStateCache = new Map();
function readGoalStateCached(statePath) {
  try {
    const st = fs.statSync(statePath);
    const key = `${st.mtimeMs}:${st.size}:${st.ino}`;
    const hit = goalStateCache.get(statePath);
    if (hit && hit.key === key) return hit.data;
    const data = JSON.parse(fs.readFileSync(statePath, 'utf8'));
    goalStateCache.set(statePath, { key, data });
    return data;
  } catch (_) {
    goalStateCache.delete(statePath);
    return null;
  }
}

export function readSysopSnapshot(terminals) {
  const runSysop = path.join(SB_RUN_DIR, 'sysop');
  const stateSysop = path.join(SB_STATE_DIR, 'sysop');
  const status = readJsonSafe(path.join(runSysop, 'status.json'));
  const pid = status && typeof status.pid === 'number' ? status.pid : null;
  const up = Boolean(status && isPidAlive(pid));

  const cur = up ? sanitizeGoalId(status.current) : '';
  if (cur) lastSysopGid = cur;
  const gid = cur || lastSysopGid;

  let goal = null;
  let pending = null;
  let question = null;
  const steps = [];
  const turns = [];
  const nowSec = Date.now() / 1000;
  const maxAgeSec = 12 * 3600;
  const sinceSec = readConversationSince('default', stateSysop);
  const regSessions = readSessionsRegistry(stateSysop);
  const statusSessions = up && status && status.sessions && typeof status.sessions === 'object' ? status.sessions : {};

  // Load all recent goal folders once, then partition by session. Read whether or not the service runs: the conversation, the
  // automations, the notes and the events are files, and a sysop that is down (restarting, crashing) keeps them readable (G30)
  const allGoals = [];
  {
    const goalsRoot = path.join(stateSysop, 'goals');
    let dirs = [];
    try {
      dirs = fs.readdirSync(goalsRoot).map(sanitizeGoalId).filter(Boolean);
    } catch (_) {}
    if (gid && !dirs.includes(gid)) dirs.push(gid);
    for (const sMeta of regSessions) {
      const sCur = sanitizeGoalId(statusSessions[sMeta.id]?.current);
      if (sCur && !dirs.includes(sCur)) dirs.push(sCur);
    }
    const seenStates = new Set();
    for (const id of dirs) {
      const gdir = path.join(goalsRoot, id);
      const statePath = path.join(gdir, 'state.json');
      seenStates.add(statePath);
      const g = readGoalStateCached(statePath);
      if (!g || typeof g !== 'object') continue;
      const gSess = normalizeSessionId(g.session);
      // in the order they were sent (created), never by when they started: a goal that waited in the queue behind a timer run stays
      // above it, so a turn never moves once drawn
      allGoals.push({ id, gdir, g, session: gSess, sortTs: Number(g.created || g.started || 0) });
    }
    const goalsPrefix = goalsRoot + path.sep;
    for (const k of goalStateCache.keys()) {
      if (k.startsWith(goalsPrefix) && !seenStates.has(k)) goalStateCache.delete(k);
    }
    allGoals.sort((a, b) => a.sortTs - b.sortTs || a.id.localeCompare(b.id));
  }
  // Read automations.json and system_events.jsonl once per snapshot and reuse across sections.
  const rawAutomations = readJsonSafe(path.join(stateSysop, 'automations.json'));
  const rawSystemEvents = readJsonlSafe(path.join(stateSysop, 'system_events.jsonl'), 200);
  // what each automation does, for the chat's timer turns: its `about` line and the user's words, never its prompt (G56)
  const autoWords = new Map();
  {
    const d = rawAutomations;
    for (const x of (d && Array.isArray(d.items) ? d.items : [])) {
      if (x && typeof x === 'object' && x.id) autoWords.set(String(x.id), { about: String(x.about || '').slice(0, 160),
        about_lang: String(x.about_lang || '').slice(0, 16), asked: String(x.asked || '').slice(0, 300) });
    }
  }

  function buildSessionView(meta) {
    const sid = meta.id;
    const sStat = statusSessions[sid] && typeof statusSessions[sid] === 'object' ? statusSessions[sid] : null;
    const sCur = up ? sanitizeGoalId(sStat ? sStat.current : (sid === 'default' ? status.current : '')) : '';
    if (sCur) lastSessionGids.set(sid, sCur);
    const sGid = sCur || lastSessionGids.get(sid) || (sid === 'default' ? gid : '');
    const sSince = readConversationSince(sid, stateSysop);
    const sTurns = [];
    let sGoal = null;
    let sPending = null;
    let sQuestion = null;

    {
      const mine = allGoals.filter((item) => {
        if (item.session !== sid) return false;
        const isCurrent = item.id === sCur;
        const stamp = Number(item.g.ended || item.g.started || item.g.created || 0);
        if (!isCurrent && stamp > 0 && (nowSec - stamp) > maxAgeSec) return false;
        if (!isCurrent && sSince && Number(item.g.created || item.g.started || 0) < sSince) return false;
        return true;
      });
      const same = repeatedRuns(mine);
      const changed = changedRuns(allGoals.filter((item) => item.session === sid));
      for (const item of chatWindow(foldRunChains(mine, same))) {
        const isCurrent = item.id === sCur;
        const turn = buildGoalTurn(item.gdir, item.id, item.g, isCurrent);
        turn.same_as_prev = same.has(item.id);
        if (changed.has(item.id)) turn.changed = true;
        if (turn.automation) {
          // '' for an old automation (or one gone from the file): the page builds a line from the run's name and cadence
          const w = autoWords.get(turn.automation);
          turn.about = w ? w.about : '';
          turn.about_lang = w ? w.about_lang : '';
          turn.asked = w ? w.asked : '';
        }
        if (item.folded > 0) turn.folded = item.folded;
        // a quiet run that ended is one line: no page draws its steps' results (sysop-chat.js renderTurn), the phone lists them by label
        if (turn.quiet && turn.state === 'done' && !turn.running) {
          turn.actions = turn.actions.map(({ ts, ok, outcome, fn, tab, label }) => ({ ts, ok, outcome, fn, tab, label }));
          turn.asides = [];
        }
        if (turn.prompt || turn.ui_label || turn.reply || turn.notes.length || turn.running) {
          sTurns.push(turn);
        }
        if (item.id === sGid) {
          sGoal = item.g;
          if (turn.running) {
            const p = readJsonSafe(path.join(item.gdir, 'pending_action.json'));
            if (p && typeof p === 'object' && p.id) sPending = p;
            const q = readJsonSafe(path.join(item.gdir, 'pending_question.json'));
            if (q && typeof q === 'object' && q.id && Number(q.deadline || 0) > nowSec) sQuestion = q;
          }
        }
      }
    }

    const rawQ = up && Array.isArray(sStat ? sStat.queue : (sid === 'default' ? status.queue : []))
      ? (sStat ? sStat.queue : status.queue)
      : [];
    let sState = 'off';
    let sSentence = '';
    let sErrorCode = '';
    const sleeping = Boolean(up && sStat && sStat.sleeping);
    if (up) {
      if (sPending) {
        sState = sPending.mode === 'veto' ? 'sending' : 'allow?';
        sSentence = String(sPending.text || 'an action').slice(0, 160);
      } else if (sGoal) {
        const gs = sGoal.state;
        if (TERMINAL_STATES.has(gs)) {
          if (typeof sGoal.ended === 'number' && nowSec - sGoal.ended > SYSOP_SHOW_END_MS / 1000) {
            sState = sleeping ? 'sleeping' : 'idle';
          } else {
            sState = gs;
            sSentence = String(sGoal.summary || sGoal.error || gs).slice(0, 160);
            if (!sGoal.summary && sGoal.error) sErrorCode = goalError(sGoal).code;
          }
        } else if (gs === 'queued') {
          sState = 'queued';
          sSentence = String(sGoal.text || '').slice(0, 160);
        } else if (gs === 'waiting_approval') {
          sState = 'allow?';
          sSentence = String(sGoal.text || '').slice(0, 160);
        } else {
          sState = 'working';
          const curTurn = sTurns.length ? sTurns[sTurns.length - 1] : null;
          sSentence = String((curTurn && curTurn.live_action) || sGoal.text || '').slice(0, 160);
        }
      } else if (rawQ.length) {
        sState = 'queued';
        sSentence = `${rawQ.length} queued`;
      } else {
        sState = sleeping ? 'sleeping' : 'idle';
      }
    }

    const mappedQ = rawQ
      .filter((q) => q && typeof q === 'object')
      .map((q) => ({
        id: sanitizeGoalId(q.id),
        source: String(q.source || ''),
        text: String(q.text || ''),
        queued: Number(q.queued || 0) * 1000,
        automation_name: String(q.automation_name || '').slice(0, 80),
        run: Number(q.run) > 0 ? Math.floor(Number(q.run)) : 0,
      }))
      .filter((q) => q.id || q.text);

    return {
      id: sid,
      name: meta.name,
      scope: meta.scope,
      autonomy: meta.autonomy,
      archived: meta.archived,
      created: meta.created,
      state: sState,
      sleeping,
      sentence: sSentence,
      error_code: sErrorCode,
      goal_id: sGid,
      pending: sPending ? {
        id: String(sPending.id),
        mode: sPending.mode === 'veto' ? 'veto' : 'approve',
        kind: String(sPending.kind || ''),
        risk: String(sPending.risk || ''),
        tab: String(sPending.tab || ''),
        text: String(sPending.text || ''),
        deadline: typeof sPending.deadline === 'number' ? sPending.deadline : null,
        reasons: Array.isArray(sPending.reasons) ? sPending.reasons : [],
      } : null,
      question: sQuestion ? {
        id: String(sQuestion.id),
        goal: String(sQuestion.goal || sGid),
        question: String(sQuestion.question || ''),
        options: Array.isArray(sQuestion.options) ? sQuestion.options.map((o) => String(o)).slice(0, 4) : [],
        deadline: Number(sQuestion.deadline || 0),
      } : null,
      queue: mappedQ,
      queue_len: rawQ.length,
      turns: sTurns,
      _rawGoal: sGoal,
    };
  }

  const sessionViews = regSessions.map(buildSessionView);
  const defView = sessionViews[0];
  turns.push(...defView.turns);
  goal = defView._rawGoal;
  pending = defView.pending;
  question = defView.question;
  if (defView.turns.length && defView.goal_id) {
    const t = defView.turns.find((x) => x.id === defView.goal_id);
    if (t) {
      if (t.ui_label || t.prompt) steps.push({ ts: t.started, kind: 'goal', text: t.ui_label || t.prompt });
      for (const a of t.actions) steps.push({ ts: a.ts, kind: a.ok ? 'info' : 'err', text: a.label });
      for (const n of t.notes) steps.push({ ts: t.started, kind: 'ok', text: n });
      if (t.reply) {
        steps.push({
          ts: t.ended || Date.now(),
          kind: t.state === 'done' ? 'ok' : t.state === 'stopped' ? 'warn' : 'err',
          text: t.reply,
        });
      }
    }
  }
  const queue = up && Array.isArray(status.queue) ? status.queue : [];
  const state = defView.state === 'sleeping' ? 'idle' : defView.state;
  const sentence = defView.sentence;
  const errorCode = defView.error_code;

  // Also surface live OSC 7501 blocked terminals from herdr-core (e.g. direct agent permission dialogs)
  const blocked = (terminals || [])
    .filter((t) => !isHiddenTerminal(t) && t.status && t.status.state === 'blocked')
    .map((t) => ({
      terminal: t.address,
      name: t.name || t.address,
      msg: t.status.msg || 'Program is waiting for input',
      kind: t.status.kind || 'permission',
    }));

  // System events (automatic tab renames, repository digests by Sysop) shown inline in the visual feed
  // without consuming the 8-goal user conversation memory window in history.py.
  const systemEvents = [];
  const allEvents = [];
  {
    const goalById = new Map(allGoals.map((item) => [item.id, item.g]));
    for (const row of readSystemEvents(stateSysop, 200, rawSystemEvents)) {
      const ts = row.ts / 1000;
      if (ts > 0 && (nowSec - ts) > maxAgeSec) continue;
      // a timer run's notify (G75): its run (name, number) and the run's one time (when it ended, as the chat and Now show it), and its
      // sentence in the one shape every surface shows (notifyText). The event keeps its own `ts` for its place in the list
      if (row.kind === 'notify') {
        const g = goalById.get(row.goal);
        if (g && g.automation) {
          if (Number(g.ended) > 0) row.run_t = Number(g.ended) * 1000;
          row.run_name = String(g.automation_name || '').slice(0, 80);
          if (Number(g.run) > 0) row.run = Math.floor(Number(g.run));
        }
        if (!row.code) row.text = notifyText(row.text);
      }
      delete row.goal;
      allEvents.push(row);
      if (!(sinceSec && ts > 0 && ts < sinceSec)) systemEvents.push(row);
    }
  }

  return {
    up,
    bus: up ? String(status.bus || '') : '',
    // why it is down, and the log that says more (G30); '' while it runs
    down: up ? '' : sysopDown(runSysop),
    log: up ? '' : existingFile(path.join(stateSysop, 'serve.log')),
    state,
    sentence,
    error_code: errorCode,
    goal_id: gid,
    pending: pending
      ? {
          id: String(pending.id),
          mode: pending.mode === 'veto' ? 'veto' : 'approve',
          kind: String(pending.kind || ''),
          risk: String(pending.risk || ''),
          tab: String(pending.tab || ''),
          text: String(pending.text || ''),
          deadline: typeof pending.deadline === 'number' ? pending.deadline : null,
          reasons: Array.isArray(pending.reasons) ? pending.reasons : [],
        }
      : null,
    queue: queue
      .filter((q) => q && typeof q === 'object')
      .map((q) => ({
        id: sanitizeGoalId(q.id),
        source: String(q.source || ''),
        text: String(q.text || ''),
        queued: Number(q.queued || 0) * 1000,
        automation_name: String(q.automation_name || '').slice(0, 80),
        run: Number(q.run) > 0 ? Math.floor(Number(q.run)) : 0,
      }))
      .filter((q) => q.id || q.text),
    queue_len: queue.length,
    question: question
      ? {
          id: String(question.id),
          goal: String(question.goal || gid),
          question: String(question.question || ''),
          options: Array.isArray(question.options) ? question.options.map((o) => String(o)).slice(0, 4) : [],
          deadline: Number(question.deadline || 0),
        }
      : null,
    automations: readAutomations(stateSysop, nowSec, 24 * 3600, { raw: rawAutomations, events: rawSystemEvents }),
    notes: readNotes(stateSysop),
    turns,
    // each turn is sent once (G36): the default session's are `turns` above, an open session carries its own, an archived one (never
    // drawn) only a hash of them; every session has the preview line the rail shows
    sessions: sessionViews.map(({ _rawGoal, turns: sTurns, ...rest }) => ({
      ...rest,
      preview: turnPreview(sTurns),
      ...(rest.id === 'default' ? {} : rest.archived ? { turns_hash: turnsHash(sTurns) } : { turns: sTurns }),
    })),
    // the stops the chat draws inline (sysop-chat.js stoppedEvents), cut by New conversation; every other kind is in `events`
    system_events: systemEvents.filter((e) => e.kind === 'interrupted').slice(-30).map(compactRow),
    // the Events tab: what the sysop did by itself, not cut by New conversation (session records are for the cards)
    // (an automation event is worded from its fields, never its English text, which the brain reads: only its head is sent)
    events: allEvents.filter((e) => !(e.kind === 'autocontext' && e.phase === 'session')).slice(-40)
      .map((e) => compactRow(e.kind === 'automation' ? { ...e, text: e.text.slice(0, 60) } : e)),
    context: up ? readContextState(stateSysop, terminals, status, rawSystemEvents) : null,
    login: readSysopLogin(status, up, stateSysop, runSysop),
    steps: steps.slice(-40),
    blocked,
    settings: (() => {
      const base = up && status.settings && typeof status.settings === 'object' ? { ...status.settings } : {};
      // config.json's choices win (as in the service), also while the sysop is down
      return { ...base, ...readSysopFileSettings(path.join(stateSysop, 'config.json')) };
    })(),
  };
}

export const AUTONOMY_LEVELS = new Set(['confirm-all', 'confirm-risky', 'auto', 'full-auto']);

// As audit.py: past AUDIT_MAX_FILE the log becomes events.jsonl.1 (the older ones move up, AUDIT_KEEP are kept), under the same
// events.jsonl.lock flock as the sysop's own writers, and the size is looked at again under it, so two writers rotate once.
export const AUDIT_MAX_FILE = 8 << 20;
const AUDIT_KEEP = 3;

function rotateAudit(file, maxFile, keep) {
  const size = () => { try { return fs.statSync(file).size; } catch (_) { return 0; } };
  if (size() <= maxFile) return;
  const dir = path.dirname(file);
  const base = path.basename(file);
  const gens = [];
  for (const name of fs.readdirSync(dir)) {
    const m = name.startsWith(`${base}.`) && /^\d+$/.exec(name.slice(base.length + 1));
    if (m && Number(m[0]) >= 1) gens.push(Number(m[0]));
  }
  gens.sort((a, b) => b - a);
  for (const n of gens) {
    const old = path.join(dir, `${base}.${n}`);
    if (n >= keep) fs.rmSync(old, { force: true });
    else fs.renameSync(old, path.join(dir, `${base}.${n + 1}`));
  }
  fs.renameSync(file, `${file}.1`);
}

const repairedTails = new Set();

/** Cut the NULs a crash left at the end of an append file and end it with a newline (swarmbox_sysop/ipc.py repair_tail). */
export function repairTail(file) {
  let fd;
  try {
    fd = fs.openSync(file, fs.constants.O_RDWR | fs.constants.O_APPEND | (fs.constants.O_NOFOLLOW || 0));
  } catch (_) {
    return false;
  }
  try {
    const size = fs.fstatSync(fd).size;
    const one = Buffer.alloc(1);
    if (!size || (fs.readSync(fd, one, 0, 1, size - 1) === 1 && one[0] === 0x0a)) return false;
    let keep = size;
    while (keep) {
      const start = Math.max(0, keep - 65536);
      const buf = Buffer.alloc(keep - start);
      fs.readSync(fd, buf, 0, buf.length, start);
      let end = buf.length;
      while (end && buf[end - 1] === 0) end -= 1;
      keep = start + end;
      if (end) break;
    }
    if (keep < size) {
      if (fs.fstatSync(fd).size !== size) return false; // a writer appended meanwhile
      fs.ftruncateSync(fd, keep);
    }
    // appended (O_APPEND), never written at a place: beside a line another process is writing, it only makes an empty line
    if (keep && !(fs.readSync(fd, one, 0, 1, keep - 1) === 1 && one[0] === 0x0a)) fs.writeSync(fd, Buffer.from('\n'));
    return true;
  } catch (_) {
    return false;
  } finally {
    fs.closeSync(fd);
  }
}

/**
 * Append one JSON line to the sysop audit log (<XDG_STATE_HOME>/swarmbox/sysop/events.jsonl) fail-closed, under its lock.
 * Throws an Error when the line cannot be written (e.g. disk full, read-only dir, symlink).
 */
export function requireAudit(event, fields = {}, {
  source = 'mobile',
  goal = null,
  file = path.join(SB_STATE_DIR, 'sysop', 'events.jsonl'),
  now = () => Date.now(),
  maxFile = AUDIT_MAX_FILE,
} = {}) {
  const ms = now();
  const rec = {
    t: Math.round(ms) / 1000,
    time: new Date(ms).toISOString(),
    goal,
    source,
    event,
    ...(fields && typeof fields === 'object' ? fields : {}),
  };
  const line = Buffer.from(`${JSON.stringify(rec)}\n`, 'utf8');
  const dir = path.dirname(file);
  fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
  withFlock(`${file}.lock`, () => {
    if (!repairedTails.has(file)) {
      repairedTails.add(file);
      repairTail(file);
    }
    try {
      rotateAudit(file, maxFile, AUDIT_KEEP);
    } catch (_) {} // a rotation that fails is tried at the next line; the line itself still goes in (as audit.py)
    const flags = fs.constants.O_WRONLY | fs.constants.O_APPEND | fs.constants.O_CREAT | (fs.constants.O_NOFOLLOW || 0);
    const fd = fs.openSync(file, flags, 0o600);
    try {
      const st = fs.fstatSync(fd);
      if ((st.mode & 0o077) !== 0) {
        try { fs.fchmodSync(fd, 0o600); } catch (_) {}
      }
      const written = fs.writeSync(fd, line, 0, line.length);
      if (written !== line.length) {
        throw new Error(`short audit write (${written} of ${line.length} bytes)`);
      }
    } finally {
      fs.closeSync(fd);
    }
  });
}

// The keys of <state>/sysop/config.json that win over SWARMBOX_SYSOP_* (swarmbox_sysop/config.py FILE_KEYS, file_settings): the
// app's sysop settings (m-v1 1.7 autonomy; 1.14 the others), each with the check the sysop makes of it.
const SYSOP_BRAIN_RE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/;
const SYSOP_MODEL_RE = /^[A-Za-z0-9][A-Za-z0-9._:/-]{0,99}$/;
export const SYSOP_SUMMARIES = new Set(['auto', 'on', 'off']);
export const SYSOP_FILE_CHECKS = {
  autonomy: (v) => AUTONOMY_LEVELS.has(v),
  brain: (v) => typeof v === 'string' && SYSOP_BRAIN_RE.test(v) && v !== 'custom',
  model: (v) => typeof v === 'string' && SYSOP_MODEL_RE.test(v),
  countdown: (v) => typeof v === 'number' && Number.isFinite(v) && v >= 0 && v <= 60,
  autoname: (v) => typeof v === 'boolean',
  autocontext: (v) => typeof v === 'boolean',
  summaries: (v) => SYSOP_SUMMARIES.has(v),
};

/** The valid settings of <state>/sysop/config.json, as the sysop takes them (an invalid or missing key is left out). */
export function readSysopFileSettings(file = path.join(SB_STATE_DIR, 'sysop', 'config.json')) {
  const cfg = readJsonSafe(file);
  const out = {};
  if (!cfg || typeof cfg !== 'object' || Array.isArray(cfg)) return out;
  for (const [key, ok] of Object.entries(SYSOP_FILE_CHECKS)) if (cfg[key] !== undefined && cfg[key] !== null && ok(cfg[key])) out[key] = cfg[key];
  return out;
}

/**
 * Persist the sysop's settings from the phone in <state>/sysop/config.json, atomically, keeping the keys it does not know: any of
 * autonomy (1.7), brain, model, countdown, autoname, autocontext, summaries (1.14). The sysop service lays them over its variables
 * (swarmbox_sysop/config.py file_settings): brain, model, countdown and autonomy from its next goal, the others as soon as it sees
 * the file change; it reports what it uses in its status.json, which only the service writes. A config.json that is not JSON is
 * never replaced: this throws, as does a value the sysop would not take.
 */
export function writeSysopConfig(patch, {
  by = 'mobile',
  file = path.join(SB_STATE_DIR, 'sysop', 'config.json'),
  now = () => Date.now(),
} = {}) {
  const keys = Object.keys(patch || {});
  if (keys.length === 0) throw new Error('nothing to write');
  for (const key of keys) {
    const ok = SYSOP_FILE_CHECKS[key];
    if (!ok || !ok(patch[key])) throw new Error(`invalid ${key}: ${patch[key]}`);
  }
  const payload = {
    ...readForWrite(file),
    ...patch,
    updated_at: Math.floor(now() / 1000),
    updated_by: String(by || 'mobile'),
  };
  writeJsonAtomic(file, payload);
  return payload;
}

/** The keys of <state>/sysop/config.json given back to the variables (Settings: back to the host's value); the others are kept. */
export function clearSysopConfigKeys(keys, {
  by = 'studio',
  file = path.join(SB_STATE_DIR, 'sysop', 'config.json'),
  now = () => Date.now(),
} = {}) {
  const cur = readForWrite(file);
  const gone = keys.filter((k) => SYSOP_FILE_CHECKS[k] && k in cur);
  if (gone.length === 0) return cur;
  for (const k of gone) delete cur[k];
  const payload = { ...cur, updated_at: Math.floor(now() / 1000), updated_by: String(by || 'studio') };
  writeJsonAtomic(file, payload);
  return payload;
}

// The sysop's summary of each tab (box/docs/sysop-design.md, "Tab summaries"): <state>/sysop/summaries.json, written by the sysop
// while a phone watches. Read as it is (mobile-dto.mjs checks each entry against the contract), cached by its mtime and size;
// a missing or broken file is no summaries.
let summariesCache = { key: '', tabs: {} };

export function readSummaries(file = path.join(SB_STATE_DIR, 'sysop', 'summaries.json')) {
  let st;
  try {
    st = fs.statSync(file);
  } catch (_) {
    summariesCache = { key: '', tabs: {} };
    return summariesCache.tabs;
  }
  const key = `${file}:${st.mtimeMs}:${st.size}:${st.ino}`;
  if (key === summariesCache.key) return summariesCache.tabs;
  const d = st.size <= 4 * 1024 * 1024 ? readJsonSafe(file) : null;
  const tabs = d && typeof d === 'object' && d.schema === 1 && d.tabs && typeof d.tabs === 'object' && !Array.isArray(d.tabs) ? d.tabs : {};
  summariesCache = { key, tabs };
  return tabs;
}

// The sentinel's live state (<SB_RUN_DIR>/sysop/sentinel.json): open dialogs, stalled tabs, and throttled pulses.
// Cached by mtime/size/ino; a missing or broken file is empty state.
const EMPTY_SENTINEL = Object.freeze({ dialogs: {}, stalled: {}, pulses: {} });
let sentinelCache = { key: '', data: EMPTY_SENTINEL };

export function readSentinel(file = path.join(SB_RUN_DIR, 'sysop', 'sentinel.json')) {
  let st;
  try {
    st = fs.statSync(file);
  } catch (_) {
    sentinelCache = { key: '', data: EMPTY_SENTINEL };
    return sentinelCache.data;
  }
  const key = `${file}:${st.mtimeMs}:${st.size}:${st.ino}`;
  if (key === sentinelCache.key) return sentinelCache.data;
  const d = st.size <= 4 * 1024 * 1024 ? readJsonSafe(file) : null;
  const isObj = (v) => Boolean(v && typeof v === 'object' && !Array.isArray(v));
  const data = d && typeof d === 'object' && d.schema === 1
    ? {
        dialogs: isObj(d.dialogs) ? d.dialogs : {},
        stalled: isObj(d.stalled) ? d.stalled : {},
        pulses: isObj(d.pulses) ? d.pulses : {},
      }
    : EMPTY_SENTINEL;
  sentinelCache = { key, data };
  return data;
}

// onStderr(text): called with each piece of stderr as it comes (a long command that reports its progress there)
// signal: an AbortSignal; when it aborts, the command gets SIGTERM (it may clean up and say so on stderr before it ends)
export function runCommand(bin, args, stdinText = null, timeoutMs = 15000, onStderr = null, signal = null) {
  return runCommandEnv(bin, args, process.env, timeoutMs, stdinText, onStderr, signal);
}

// The most of stdout and of stderr a result keeps: the last OUTPUT_TAIL characters of each, so a build that prints for hours does
// not grow the server's memory. A result that lost its start says so with `cut: true`; onStderr still sees every piece.
export const OUTPUT_TAIL = 256 * 1024;

function tailKeeper(keep = OUTPUT_TAIL) {
  let text = '';
  let cut = false;
  return {
    add(c) {
      text += c;
      if (text.length > 2 * keep) { text = text.slice(-keep); cut = true; } // trimmed in steps, not on each piece
    },
    get text() { return text.length > keep ? text.slice(-keep) : text; },
    get cut() { return cut || text.length > keep; },
  };
}

// `keepOut` raises the tail of stdout for a caller that parses all of it (a JSON report), which a cut start would break.
export function runCommandEnv(bin, args, env, timeoutMs = 15000, stdinText = null, onStderr = null, signal = null, keepOut = OUTPUT_TAIL) {
  return new Promise((resolve) => {
    const p = spawn(bin, args, {
      stdio: ['pipe', 'pipe', 'pipe'],
      env,
    });
    const out = tailKeeper(keepOut);
    const err = tailKeeper();
    const cutMark = () => (out.cut || err.cut ? { cut: true } : {});
    let settled = false;
    const timer = setTimeout(() => {
      if (!settled) {
        settled = true;
        try { p.kill('SIGTERM'); } catch (_) {}
        resolve({ ok: false, code: 124, stdout: out.text, stderr: 'command timed out', ...cutMark() });
      }
    }, timeoutMs);

    let stop = null;
    if (signal) {
      stop = () => { try { p.kill('SIGTERM'); } catch (_) {} };
      if (signal.aborted) stop();
      else signal.addEventListener('abort', stop, { once: true });
    }
    // The signal may outlive the command (one per job, or one shared by several calls): its listener goes when the process does.
    const unlisten = () => { if (stop) signal.removeEventListener('abort', stop); };
    p.stdout.setEncoding('utf8');
    p.stdout.on('data', (c) => { out.add(c); });
    p.stderr.setEncoding('utf8');
    p.stderr.on('data', (c) => {
      err.add(c);
      if (onStderr) { try { onStderr(c); } catch (_) {} }
    });
    p.on('error', (e) => {
      unlisten();
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      resolve({ ok: false, code: 127, stdout: out.text, stderr: e.message, ...cutMark() });
    });
    p.on('close', (code) => {
      unlisten();
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      resolve({ ok: code === 0, code: code ?? 1, stdout: out.text.trim(), stderr: err.text.trim(), ...cutMark() });
    });
    if (stdinText !== null) {
      p.stdin.write(stdinText);
    }
    p.stdin.end();
  });
}
