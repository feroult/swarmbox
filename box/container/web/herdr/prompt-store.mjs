// The prompts the user sent to each agent tab (docs/last-prompt.md): the Studio's "last prompt" bar and its history.
//
// Who records: the page, for what was typed or pasted in a terminal (it sees the keys and the screen: public/app/prompt-capture.js,
// sent on the PTY socket as {type: 'prompt'}); the server, for what a Studio button types (typePrompt), what POST /api/tabs/<t>/send
// sends, and what the phone app sends with /m/v1 ... send {mode: input}; the sysop, for the prompt its run types into an agent (it
// types past the Studio, so it says so with POST /api/tabs/<t>/prompts). Only agent tabs are recorded, never a shell.
//
// A tab is its session's pin (the `swarmbox.pin_id` label) when it has one: the same session parked and woken, or brought back after a
// restart, is a new terminal that goes on with the same conversation, and keeps its prompts. Else it is its address and its created_ms:
// herdr-core may give an old address to a new terminal, and that one starts with no prompts. A pinned tab of an older store, kept by
// its address, moves to its pin at its next prompt.
// Kept per tab: the newest MAX_PER_TAB, each clipped to MAX_CHARS; at most MAX_TABS tabs, the least recently prompted dropped first.
// Saved to one JSON file (its folder made on the first write), a moment after a change; a missing or broken file is an empty store.
import fs from 'node:fs';
import path from 'node:path';

export const MAX_PER_TAB = 20;
export const MAX_CHARS = 4000;
export const MAX_TABS = 80;
const SAVE_DELAY_MS = 400;
const SOURCES = new Set(['terminal', 'studio', 'mobile', 'sysop']);

export function clipPrompt(text) {
  let s = String(text ?? '').replace(/\r\n?/g, '\n').replace(/[\x00-\x08\x0b-\x1f\x7f]/g, '');
  s = s.replace(/[ \t]+\n/g, '\n').trim();
  if (s.length > MAX_CHARS) s = s.slice(0, MAX_CHARS - 1).trimEnd() + '…';
  return s;
}

export function createPromptStore({ file = '', now = () => Date.now(), saveDelayMs = SAVE_DELAY_MS } = {}) {
  // `pin:<id>` or the address -> { created: created_ms or 0 (0 for a pin), prompts: [{ text, at, src }], touched }
  const tabs = new Map();
  let timer = null;

  if (file) {
    try {
      const raw = JSON.parse(fs.readFileSync(file, 'utf8'));
      for (const [addr, v] of Object.entries((raw && raw.tabs) || {})) {
        if (!v || !Array.isArray(v.prompts)) continue;
        const prompts = v.prompts
          .filter((p) => p && typeof p.text === 'string' && p.text && Number.isFinite(p.at))
          .map((p) => ({ text: clipPrompt(p.text), at: p.at, src: SOURCES.has(p.src) ? p.src : 'terminal' }))
          .slice(-MAX_PER_TAB);
        if (prompts.length) tabs.set(addr, { created: Number(v.created) || 0, prompts, touched: prompts[prompts.length - 1].at });
      }
    } catch (_) {}
  }

  function save() {
    if (!file) return;
    if (timer) clearTimeout(timer);
    timer = setTimeout(flush, saveDelayMs);
    if (timer.unref) timer.unref();
  }

  function flush() {
    if (timer) { clearTimeout(timer); timer = null; }
    if (!file) return;
    const out = { schema: 1, tabs: {} };
    for (const [addr, v] of tabs) out.tabs[addr] = { created: v.created, prompts: v.prompts };
    try {
      fs.mkdirSync(path.dirname(file), { recursive: true, mode: 0o700 });
      const tmp = `${file}.${process.pid}.tmp`;
      fs.writeFileSync(tmp, JSON.stringify(out), { mode: 0o600 });
      fs.renameSync(tmp, file);
    } catch (_) {}
  }

  function pinOf(term) {
    const pin = term && term.labels && term.labels['swarmbox.pin_id'];
    return typeof pin === 'string' && pin ? `pin:${pin}` : '';
  }

  // The entry kept by the address of a live terminal ({ address, created_ms }), or null when it is of an older terminal there.
  function byAddress(term) {
    const e = tabs.get(term.address);
    if (!e) return null;
    const created = Number(term.created_ms) || 0;
    if (e.created && created && e.created !== created) return null;
    return e;
  }

  // The entry of a live terminal: its pin's, else the one kept by its address.
  function entryOf(term) {
    if (!term || !term.address) return null;
    const pin = pinOf(term);
    return (pin && tabs.get(pin)) || byAddress(term);
  }

  // Record a prompt; false when there is nothing to keep. The same text as the newest one within 2 s is one send (a page and the
  // server can both see a button's prompt).
  function add(term, text, src = 'terminal') {
    const addr = term && term.address;
    const t = clipPrompt(text);
    if (!addr || !t) return false;
    const created = Number(term.created_ms) || 0;
    const pin = pinOf(term);
    let e = entryOf(term);
    if (pin && e && !tabs.has(pin)) {
      tabs.delete(addr);
      e.created = 0;
      tabs.set(pin, e);
    }
    if (!e) {
      e = { created: pin ? 0 : created, prompts: [], touched: 0 };
      tabs.set(pin || addr, e);
    }
    const at = now();
    const last = e.prompts[e.prompts.length - 1];
    if (last && last.text === t && at - last.at < 2000) return false;
    e.prompts.push({ text: t, at, src: SOURCES.has(src) ? src : 'terminal' });
    if (e.prompts.length > MAX_PER_TAB) e.prompts.splice(0, e.prompts.length - MAX_PER_TAB);
    e.touched = at;
    if (tabs.size > MAX_TABS) {
      const oldest = Array.from(tabs.entries()).sort((a, b) => a[1].touched - b[1].touched).slice(0, tabs.size - MAX_TABS);
      for (const [k] of oldest) tabs.delete(k);
    }
    save();
    return true;
  }

  function list(term) {
    const e = entryOf(term);
    return e ? e.prompts.map((p) => ({ ...p })) : [];
  }

  // For the snapshot: the newest prompt of each live terminal that has one, and how many it has.
  function lastByTab(terminals) {
    const out = {};
    for (const t of terminals || []) {
      const e = entryOf(t);
      if (e && e.prompts.length) out[t.address] = { ...e.prompts[e.prompts.length - 1], n: e.prompts.length };
    }
    return out;
  }

  return { add, list, lastByTab, flush, size: () => tabs.size };
}
