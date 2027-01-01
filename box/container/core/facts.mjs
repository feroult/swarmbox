// What happened to a session, from what it was and what it is now. No state, no clock, no disk.
//
//   eventsOf(was, view, facts) -> [{ type, at, session, data, fact }]    was: null for a session nobody knew; at: null for now
//
// A fact: { id, at, what: turn_started | turn_ended | waiting | answered, ... }. The Chat engine keeps them (session.mjs). A terminal has none,
// so `tabFacts` finds them in its change of state: what came and went between two looks is lost there.
import { messageOf } from '../api/ids.mjs';
import { askId } from './shape.mjs';
import { start, text } from '../api/words.mjs';

const TURN = new Set(['working', 'waiting']);

function after(was, f) {
  const s = { ...was, parked_for: null }; // something happened in it
  switch (f.what) {
    case 'turn_started': return { ...s, state: 'working', problem: null };
    case 'waiting': return { ...s, state: 'waiting', asks: s.asks + 1, waits_for: s.waits_for || start(text(f.ask.title), 200) || null, problem: null };
    case 'answered': { const asks = Math.max(0, s.asks - 1); return { ...s, asks, state: asks ? 'waiting' : 'working', waits_for: asks ? s.waits_for : null }; }
    default: return {
      ...s, asks: 0, stuck_since: null, waits_for: null, last_reply: f.said ? start(text(f.said), 280) : s.last_reply,
      ...(f.outcome === 'failed' ? { state: 'failed', problem: { code: 'agent_error', message: 'the turn ended with an error' } } : { state: 'idle', problem: null }),
    };
  }
}

const DATA = {
  turn_started: (f) => ({ message: messageOf(f.message) }),
  turn_ended: (f) => ({ outcome: ['stopped', 'failed'].includes(f.outcome) ? f.outcome : 'done' }),
  waiting: (f) => ({ ask: { id: askId(f.ask), kind: ['question', 'plan'].includes(f.ask.kind) ? f.ask.kind : 'permission', title: text(f.ask.title) } }),
  answered: (f) => ({ ask_id: askId(f.ask) }),
};

/** Does a session show already what `view` says? */
export const shows = (session, view) => Object.keys(view).every((k) => JSON.stringify(session[k]) === JSON.stringify(view[k]));

export function eventsOf(was, view, facts) {
  const out = [];
  let cur = was;
  if (!was) {
    cur = facts.length ? { ...view, state: 'starting', parked_for: null, problem: null, stuck_since: null, waits_for: null, asks: 0, last_reply: null } : view;
    out.push({ type: 'session.opened', at: null, session: cur, data: {} });
  }
  facts.forEach((f, i) => {
    cur = i === facts.length - 1 ? view : after({ ...cur, title: view.title }, f);
    out.push({ type: `session.${f.what}`, at: f.at, session: cur, data: DATA[f.what](f), fact: f });
  });
  if (!shows(cur, view)) {
    if (view.stuck_since && view.stuck_since !== cur.stuck_since) out.push({ type: 'session.stuck', at: null, session: view, data: { since: view.stuck_since } });
    else out.push({ type: 'session.changed', at: null, session: view, data: {} });
  }
  return out;
}

/** `open`: { turn, ask } as the last call left it, and leaves it. */
export function tabFacts(was, view, open, now, title = '') {
  if (!was || was.state === view.state) return [];
  const out = [];
  const add = (what, more) => out.push({ id: '', at: now, what, ...more });
  if (open.ask && view.state !== 'waiting') { add('answered', { ask: open.ask }); open.ask = null; }
  if (view.state === 'working' && !open.turn) { open.turn = true; add('turn_started', {}); }
  if (view.state === 'waiting' && !open.ask) {
    open.ask = { id: 'tab', at: now };
    add('waiting', { ask: { ...open.ask, kind: 'permission', title } });
  }
  if (!TURN.has(view.state) && open.turn) { open.turn = false; add('turn_ended', { outcome: view.state === 'failed' ? 'failed' : view.state === 'parked' ? 'stopped' : 'done' }); }
  return out;
}
