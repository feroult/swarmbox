/* The running goal of the Sysop, live (docs/sysop-design.md, "Streaming"): a reducer over the goal's events (the `sysop_events` the gateway
 * relays from goals/<id>/events.jsonl, in seq order) and what the panel draws from it. Pure: no DOM, so tests run it in Node.
 *
 * goal()                    a fresh state
 * apply(g, ev)              one event (an event at or below the last seq is ignored: a replay and a push may overlap)
 * pace(g, hidden)           one animation frame of the steady reveal: a fifth of what is left of the first block not all shown, at least
 *                           3 characters (about 0.3 s for a 1 KB burst); everything at once when the page is hidden. -> {changed, more}
 * showAll(g)                reveal everything (a replay: what already happened is shown at once)
 * line(g, fallback)         the live line: thinking, the action under way or waiting for you, the newest note (a say or the free text
 *                           between tool calls, until the step after it ends), a note or reply being written
 * parts(g, fallback)        {acts: [{ok, state, label, fn, outcome, summary, act, at}], notes: [{kind, text, streaming, at}],
 *                           reply: {text, streaming} | null, line}: the notes go in the fold with the acts (by `at`, the seq they began
 *                           at), never in the body: the reply (the summary of done) is the only paragraph; nothing after done
 */
(function (root) {
  'use strict';

  function goal() {
    return { seq: 0, blocks: new Map(), order: [], actions: new Map(), actOrder: [], thinking: false, callId: '', state: 'running' };
  }
  function block(g, id, kind, at) {
    let b = g.blocks.get(id);
    if (!b) {
      endTexts(g, at);
      b = { kind, text: '', shown: 0, final: false, at: at || 0, endAt: 0 };
      g.blocks.set(id, b);
      g.order.push(id);
    }
    return b;
  }
  // a free text has no end event of its own in every brain: what comes after it ends it
  function endTexts(g, at) {
    for (const b of g.blocks.values()) if (b.kind === 'text' && !b.final && b.text) { b.final = true; b.endAt = at || 0; }
  }
  function action(g, id, fn, at) {
    let a = g.actions.get(id);
    if (!a) {
      endTexts(g, at);
      a = { fn, state: 'chosen', label: '', live: '', args: null, act: null, summary: '', outcome: '', at: at || 0, endAt: 0 };
      g.actions.set(id, a);
      g.actOrder.push(id);
    }
    return a;
  }
  const SUMMARY_MAX = 200;      // the start of a call's result, as calls.jsonl keeps it: the same text live and after the goal ends
  const isReply = (fn) => fn === 'say' || fn === 'done';
  // the authoritative text of a say or done: it replaces what was streamed only when it keeps what is already on screen (shown text only
  // grows); a text that would rewrite it leaves the streamed words, which said the same while they were written
  function settle(b, text) {
    const t = String(text || '');
    if (t.startsWith(b.text.slice(0, b.shown))) b.text = t;
    b.final = true;
  }
  // the first line of a note, without its Markdown marks: what the live line shows of it
  // a note the reply already says: its words inside the reply, or most of them in it (sysop-store.mjs `repeats`, the same rule: the fold
  // of a finished turn is the same live and after a reload)
  const wordsOf = (s) => String(s || '').toLowerCase().replace(/[`*_#>\[\]()]/g, ' ').split(/[^\p{L}\p{N}]+/u).filter((w) => w.length > 2);
  function repeats(reply, note) {
    const r = String(reply || '').replace(/\s+/g, ' ').trim().toLowerCase();
    const n = String(note || '').replace(/\s+/g, ' ').trim().toLowerCase();
    if (!r || !n) return false;
    if (r.includes(n)) return true;
    const rw = new Set(wordsOf(r));
    const nw = wordsOf(n);
    return nw.length >= 4 && nw.filter((w) => rw.has(w)).length / nw.length >= 0.7;
  }
  const firstLine = (s) => String(s || '').trim().split('\n')[0].replace(/[`*_#>]+/g, '').replace(/\s+/g, ' ').trim();
  // the words of the live line in the interface's language (public/app/i18n.js sets SwarmBoxI18n), read when drawn; English without it
  const tr = (key, en) => {
    const I = root.SwarmBoxI18n;
    return I && I.has(key) ? I.t(key) : en;
  };

  function apply(g, ev) {
    if (!ev || !Number.isInteger(ev.seq) || ev.seq <= g.seq) return false;
    g.seq = ev.seq;
    const at = ev.seq;
    switch (ev.type) {
      case 'text.delta': block(g, ev.block, 'text', at).text += String(ev.text || ''); g.thinking = false; break;
      case 'text': { const b = block(g, ev.block, 'text', at); b.text = String(ev.text || ''); b.final = true; b.endAt = b.endAt || at; break; }
      case 'say.delta': block(g, ev.block, 'say', at).text += String(ev.text || ''); g.thinking = false; break;
      case 'reply.delta': block(g, ev.block, 'reply', at).text += String(ev.text || ''); g.thinking = false; break;
      case 'thinking': g.thinking = ev.state === 'started'; break;
      case 'action.start':
        g.thinking = false;
        if (isReply(ev.fn)) block(g, ev.block, ev.fn === 'say' ? 'say' : 'reply', at);
        else { const a = action(g, ev.block, ev.fn, at); a.live = ev.live || a.live; }
        break;
      case 'action.args':
        if (!isReply(ev.fn)) { const a = action(g, ev.block, ev.fn, at); a.args = ev.args; a.act = ev.act || a.act; a.label = ev.label || a.label; a.live = ev.live || a.live; }
        break;
      case 'call':
        g.callId = String(ev.id || '');
        if (!isReply(ev.fn)) {
          const a = action(g, g.callId, ev.fn, at);
          a.state = 'running';
          a.act = ev.act || a.act;
          a.label = a.label || ev.label || ev.fn;
          a.live = ev.live || a.live;
        }
        break;
      case 'approval': {
        const a = g.actions.get(String(ev.id || ''));
        if (a) a.state = ev.state === 'waiting' ? 'waiting' : (ev.state === 'approved' || ev.state === 'allowed' ? 'running' : 'refused');
        break;
      }
      case 'say': {
        const b = g.blocks.get(g.callId) || block(g, `say:${ev.seq}`, 'say', at);
        b.kind = 'say';
        settle(b, ev.text);
        b.endAt = b.endAt || at;
        break;
      }
      case 'done': {
        const b = g.blocks.get(g.callId) || block(g, `reply:${ev.seq}`, 'reply', at);
        b.kind = 'reply';
        settle(b, ev.summary);
        break;
      }
      case 'call.end': {
        const a = g.actions.get(String(ev.id || ''));
        if (a) {
          // ok | failed | timeout (a wait whose text never came: neither a success nor a failure); an older server sends only ok
          a.outcome = ev.outcome === 'timeout' || ev.outcome === 'failed' || ev.outcome === 'ok' ? ev.outcome : (ev.ok ? 'ok' : 'failed');
          if (a.state !== 'refused') a.state = a.outcome === 'timeout' ? 'timeout' : (a.outcome === 'ok' ? 'ok' : 'err');
          a.summary = String(ev.summary || '').slice(0, SUMMARY_MAX);
          if (typeof ev.code === 'string' && ev.code) { a.code = ev.code; a.fields = ev.fields && typeof ev.fields === 'object' ? ev.fields : {}; }
          a.endAt = at;
        }
        const b = g.blocks.get(String(ev.id || ''));
        if (b) { b.final = true; b.endAt = b.endAt || at; }
        break;
      }
      case 'state': g.state = String(ev.state || ''); break;
      default: break;
    }
    return true;
  }

  function pace(g, hidden) {
    let changed = false;
    let more = false;
    // in the order they were written: a block starts once the one above it is all shown (a note does not grow above a reply being written)
    for (const id of g.order) {
      const b = g.blocks.get(id);
      if (more) continue;
      if (b.shown < b.text.length) {
        b.shown = hidden ? b.text.length : Math.min(b.text.length, b.shown + Math.max(3, Math.ceil((b.text.length - b.shown) / 5)));
        changed = true;
        if (b.shown < b.text.length) more = true;
      } else if (b.shown > b.text.length) {
        b.shown = b.text.length;
        changed = true;
      }
    }
    return { changed, more };
  }

  function showAll(g) {
    for (const b of g.blocks.values()) b.shown = b.text.length;
  }

  function line(g, fallback) {
    // the summary of done is in: what follows (the CLI's extra turn, the end of the process) is the goal finishing
    if (g.order.some((id) => { const b = g.blocks.get(id); return b.kind === 'reply' && b.final; })) return tr('sysop.live_finishing', 'Finishing…');
    const last = g.actOrder.length ? g.actions.get(g.actOrder[g.actOrder.length - 1]) : null;
    if (last && last.state === 'waiting') return `${tr('sysop.live_waiting_for_you', 'Waiting for you')} · ${last.live || last.label || last.fn}`;
    // the newest note the sysop wrote (a say, or its free text between tool calls) says what it does now: it holds the line until the
    // step after it ends, then the line goes on with what comes next
    const note = g.order.map((id) => g.blocks.get(id)).filter((b) => b.kind !== 'reply' && b.final && b.text.trim()).pop();
    if (note) {
      const next = g.actOrder.map((id) => g.actions.get(id)).find((a) => a.at > note.at);
      if (!next || !next.endAt) return firstLine(note.text);
    }
    if (g.thinking) return tr('sysop.live_thinking', 'Thinking…');
    if (last && (last.state === 'chosen' || last.state === 'running')) return last.live || last.label || last.fn;
    const writing = g.order.map((id) => g.blocks.get(id)).reverse().find((b) => !b.final && b.text);
    if (writing) return writing.kind === 'say' ? tr('sysop.live_writing_note', 'Writing a note…') : tr('sysop.live_writing', 'Writing…');
    // between an answered call and the model's next block the model is at work: not the label of the call that ended
    if (g.actOrder.length || g.order.length) return tr('sysop.live_thinking', 'Thinking…');
    return fallback || tr('sysop.live_working', 'Working…');
  }

  // A text cut while it streams ends before a Markdown mark that is not closed yet: an open fence, `code or **bold, or a line that is only
  // a list or heading mark. Drawn, such a mark would show as itself, then vanish when its end comes (the text would rewrite itself).
  function markClean(text) {
    let t = text;
    const fences = t.match(/^\s*```/gm);
    if (fences && fences.length % 2) t = t.slice(0, t.lastIndexOf('```'));
    const nl = t.lastIndexOf('\n') + 1;
    let last = t.slice(nl);
    if (!/^\s*```/.test(last)) {
      if (/^\s*([-*+>#]+|\d+[.)]?)\s*$/.test(last)) last = '';
      if ((last.match(/\*\*/g) || []).length % 2) last = last.slice(0, last.lastIndexOf('**'));
      if ((last.match(/`/g) || []).length % 2) last = last.slice(0, last.lastIndexOf('`'));
    }
    return t.slice(0, nl) + last;
  }

  // Shown text only grows (a reply streams once and never rewrites itself). The reply is the summary of done, the only paragraph of the
  // turn; the notes (says, and free text written between tool calls) are steps, folded with the acts in the order they began, and the
  // newest is the live line. Nothing written after done is shown (a CLI's extra turn restating it).
  function parts(g, fallback) {
    const acts = g.actOrder.map((id) => {
      const a = g.actions.get(id);
      const ok = a.state !== 'err' && a.state !== 'refused';
      return { ok, state: a.state, label: a.label || a.live || a.fn, fn: a.fn, outcome: a.outcome || '', summary: a.summary, act: a.act, at: a.at,
        ...(a.code ? { code: a.code, fields: a.fields } : {}) };
    });
    const view = (b) => {
      const cut = Math.max(0, Math.min(b.text.length, b.shown));
      const whole = b.final && cut === b.text.length;
      const shown = whole ? b.text : markClean(b.text.slice(0, cut));
      return { text: shown, streaming: !whole };
    };
    const notes = [];
    let reply = null;
    for (const id of g.order) {
      const b = g.blocks.get(id);
      if (b.kind === 'reply') {
        if (b.text) reply = view(b);
        if (b.final) for (let i = notes.length - 1; i >= 0; i--) if (repeats(b.text, notes[i].text)) notes.splice(i, 1);
        break;
      }
      if (b.text.trim()) notes.push({ kind: b.kind, ...view(b), at: b.at });
    }
    return { acts, notes, reply, line: line(g, fallback) };
  }

  const api = { goal, apply, pace, showAll, line, parts, repeats };
  if (typeof module === 'object' && module.exports) module.exports = api;
  else root.SbSysopLive = api;
})(typeof window !== 'undefined' ? window : globalThis);
