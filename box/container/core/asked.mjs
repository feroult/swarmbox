// The last messages of a person to the agents that work in a terminal: nothing else in the box keeps them (a chat has its own). By session, so one that
// was parked, or came back after a restart, goes on with them. Who writes them down: the core, for what it types itself; the client that saw them typed,
// for the rest (box-v1, `asked` on the socket of a terminal).
import path from 'node:path';
import { readJson, writeJson } from '../api/files.mjs';

const MOST = 20;          // of a session
const LONG = 4000;        // characters of one
const SESSIONS = 80;      // with some; the one that was told nothing for the longest goes first
const SAVE_MS = 400;
const TWICE_MS = 2000;    // the box types it and the client sees it on the screen: one message

export function clean(text) {
  const s = String(text ?? '').replace(/\r\n?/g, '\n').replace(/[\x00-\x08\x0b-\x1f\x7f]/g, '').replace(/[ \t]+\n/g, '\n').trim();
  return s.length > LONG ? `${s.slice(0, LONG - 1).trimEnd()}…` : s;
}

export class Asked {
  constructor({ dir, now = Date.now, log = () => {} }) {
    Object.assign(this, { file: path.join(dir, 'asked.json'), now, log, of: new Map(), timer: null });
    for (const [id, list] of Object.entries((readJson(this.file) || {}).sessions || {})) if (Array.isArray(list) && list.length) this.of.set(id, list);
  }

  /** `by`: person | program. False when there is nothing new in it. */
  add(session, text, by) {
    const t = clean(text);
    if (!t) return false;
    const list = this.of.get(session) || [];
    const at = this.now();
    const last = list.at(-1);
    if (last && last.text === t && at - last.at < TWICE_MS) return false;
    this.of.delete(session); // the last one spoken to is the last in the map
    this.of.set(session, [...list, { text: t, at, by }].slice(-MOST));
    for (const id of [...this.of.keys()].slice(0, Math.max(0, this.of.size - SESSIONS))) this.of.delete(id);
    this.timer ??= setTimeout(() => this.save(), SAVE_MS);
    return true;
  }

  list(session) { return this.of.get(session) || []; }

  save() {
    clearTimeout(this.timer);
    this.timer = null;
    try { writeJson(this.file, { sessions: Object.fromEntries(this.of) }); } catch (err) { this.log(`the last messages were not saved: ${err.message}`); }
  }

  stop() { if (this.timer) this.save(); }
}
