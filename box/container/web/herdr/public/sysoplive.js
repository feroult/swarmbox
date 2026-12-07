/* The running goal of the Sysop, live (docs/sysop-brain-design.md 4.5): a reducer over the goal's events (the `sysop_events` the gateway
 * relays from goals/<id>/events.jsonl, in seq order) and what the panel draws from it. Pure: no DOM, so tests run it in Node.
 *
 * goal()                    a fresh state
 * apply(g, ev)              one event (an event at or below the last seq is ignored: a replay and a push may overlap)
 * pace(g, hidden)           one animation frame of the steady reveal: a fifth of what is left of the first block not all shown, at least
 *                           3 characters (about 0.3 s for a 1 KB burst); everything at once when the page is hidden. -> {changed, more}
 * showAll(g)                reveal everything (a replay: what already happened is shown at once)
 * line(g, fallback)         the live line: thinking, the action under way or waiting for you, a note or reply being written
 * parts(g, fallback)        {acts: [{ok, state, label, fn, outcome, summary, act}], notes: [{text, streaming, interim?}], reply: {text, streaming} | null, line}:
 *                           shown text only grows, in the order it was written; nothing after done
 */
(function (root) {
  'use strict';

  function goal() {
    return { seq: 0, blocks: new Map(), order: [], actions: new Map(), actOrder: [], thinking: false, callId: '', state: 'running' };
  }
  function block(g, id, kind) {
    let b = g.blocks.get(id);
    if (!b) {
      b = { kind, text: '', shown: 0, final: false };
      g.blocks.set(id, b);
      g.order.push(id);
    }
    return b;
  }
  function action(g, id, fn) {
    let a = g.actions.get(id);
    if (!a) {
      a = { fn, state: 'chosen', label: '', live: '', args: null, act: null, summary: '', outcome: '' };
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
  const norm = (s) => String(s || '').replace(/\s+/g, ' ').trim().toLowerCase();
  // the words of the live line in the interface's language (public/app/i18n.js sets SwarmBoxI18n), read when drawn; English without it
  const tr = (key, en) => {
    const I = root.SwarmBoxI18n;
    return I && I.has(key) ? I.t(key) : en;
  };

  function apply(g, ev) {
    if (!ev || !Number.isInteger(ev.seq) || ev.seq <= g.seq) return false;
    g.seq = ev.seq;
    switch (ev.type) {
      case 'text.delta': block(g, ev.block, 'text').text += String(ev.text || ''); g.thinking = false; break;
      case 'text': block(g, ev.block, 'text').text = String(ev.text || ''); break;
      case 'say.delta': block(g, ev.block, 'say').text += String(ev.text || ''); g.thinking = false; break;
      case 'reply.delta': block(g, ev.block, 'reply').text += String(ev.text || ''); g.thinking = false; break;
      case 'thinking': g.thinking = ev.state === 'started'; break;
      case 'action.start':
        g.thinking = false;
        if (isReply(ev.fn)) block(g, ev.block, ev.fn === 'say' ? 'say' : 'reply');
        else { const a = action(g, ev.block, ev.fn); a.live = ev.live || a.live; }
        break;
      case 'action.args':
        if (!isReply(ev.fn)) { const a = action(g, ev.block, ev.fn); a.args = ev.args; a.act = ev.act || a.act; a.label = ev.label || a.label; a.live = ev.live || a.live; }
        break;
      case 'call':
        g.callId = String(ev.id || '');
        if (!isReply(ev.fn)) {
          const a = action(g, g.callId, ev.fn);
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
        const b = g.blocks.get(g.callId) || block(g, `say:${ev.seq}`, 'say');
        b.kind = 'say';
        settle(b, ev.text);
        break;
      }
      case 'done': {
        const b = g.blocks.get(g.callId) || block(g, `reply:${ev.seq}`, 'reply');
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
        }
        const b = g.blocks.get(String(ev.id || ''));
        if (b) b.final = true;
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
    if (g.thinking) return tr('sysop.live_thinking', 'Thinking…');
    if (g.actOrder.length) {
      const a = g.actions.get(g.actOrder[g.actOrder.length - 1]);
      if (a.state === 'waiting') return `${tr('sysop.live_waiting_for_you', 'Waiting for you')} · ${a.live || a.label || a.fn}`;
      if (a.state === 'chosen' || a.state === 'running') return a.live || a.label || a.fn;
    }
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

  // Shown text only grows (a reply streams once and never rewrites itself): every block keeps its place, in the order it was written. The
  // last block is the reply so far; a free text followed by anything else stays where it is, as a dim interim note (interim: true). The
  // summary of done is the reply, below what came before it; nothing written after done is shown (a CLI's extra turn restating it). A done
  // that repeats the note right above it is shown once: that note holds the place while the summary streams, then becomes the reply.
  function parts(g, fallback) {
    const acts = g.actOrder.map((id) => {
      const a = g.actions.get(id);
      const ok = a.state !== 'err' && a.state !== 'refused';
      return { ok, state: a.state, label: a.label || a.live || a.fn, fn: a.fn, outcome: a.outcome || '', summary: a.summary, act: a.act };
    });
    const items = [];
    for (const id of g.order) {
      const b = g.blocks.get(id);
      if (b.text) items.push(b);
      if (b.kind === 'reply') break;
    }
    const view = (b) => {
      const cut = Math.max(0, Math.min(b.text.length, b.shown));
      const whole = b.final && cut === b.text.length;
      const shown = whole ? b.text : markClean(b.text.slice(0, cut));
      return { text: shown, streaming: !whole };
    };
    const last = items.length ? items[items.length - 1] : null;
    const replyBlock = last && last.kind !== 'say' ? last : null;
    let lead = replyBlock ? items.slice(0, -1) : items;
    const prev = lead.length ? lead[lead.length - 1] : null;
    let reply = replyBlock ? view(replyBlock) : null;
    if (replyBlock && replyBlock.kind === 'reply' && prev && norm(prev.text).startsWith(norm(replyBlock.text))) {
      lead = lead.slice(0, -1);
      if (replyBlock.final && norm(prev.text) === norm(replyBlock.text)) reply = { text: replyBlock.text, streaming: false };
      else if (prev.kind === 'say') { lead = lead.concat([prev]); reply = null; }
      else reply = view(prev);
    }
    // a free text with something after it is no longer being written (its block has no end of its own)
    const notes = lead.map((b) => (b.kind === 'say' ? view(b) : { text: view(b).text, streaming: b.shown < b.text.length, interim: true }));
    return { acts, notes, reply, line: line(g, fallback) };
  }

  const api = { goal, apply, pace, showAll, line, parts };
  if (typeof module === 'object' && module.exports) module.exports = api;
  else root.SbSysopLive = api;
})(typeof window !== 'undefined' ? window : globalThis);
