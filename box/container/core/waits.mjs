// What an agent waits on, and for how long the box minds it (docs/power.md, "Waits"). Times are ms.
//
// A wait with a span ({ began, end, every }) keeps the box awake for a while, then wakes it now and then so that the agent's own look gets its turn. One at
// a time ({ at, cron }) keeps it awake around that time.
import { nextOf } from './cron.mjs';

export const SOON_MS = 120000;           // before a time
export const AFTER_MS = 180000;          // and after it, for a program to notice that its time came
const CRON_AGE_MS = 30 * 86400000;       // Claude Code ends a recurring one after 30 days (measured)

/** The next time after `after` of something an agent scheduled: the one it gave, or its expression with the delay the agent added to it. */
export function fireOf(c, after) {
  if (c.next && c.next > after) return c.next;
  if (!c.recurring) return null;
  const t = nextOf(c.schedule, after - (c.offset || 0));
  return t === null ? null : t + (c.offset || 0);
}

/** `limits`: { waitAwakeMs, waitWakeMs, waitWindowMs, waitMaxMs }. Gives { keeps: until when it keeps the box awake now or null, next: when it needs it again or null }. */
export function phaseOf(w, now, limits) {
  if (w.at !== undefined) {
    let { at } = w;
    while (at !== null && at + AFTER_MS <= now) at = w.cron ? fireOf(w.cron, at + 1000) : null;
    if (at === null) return { keeps: null, next: null };
    return { keeps: at - SOON_MS <= now ? at + AFTER_MS : null, next: at > now ? at : w.cron ? fireOf(w.cron, at + 1000) : null };
  }
  const end = w.source === 'asked' ? w.end : Math.min(w.end, w.began + limits.waitMaxMs);
  if (now >= end) return { keeps: null, next: null };
  const awake = Math.min(end, w.began + limits.waitAwakeMs);
  if (now < awake) return { keeps: awake, next: null };
  const pace = Math.max(limits.waitWakeMs, w.every || 0);
  const window = Math.min(pace, w.every ? w.every + 30000 : limits.waitWindowMs);
  const k = Math.floor((now - awake) / pace);
  const next = awake + (k + 1) * pace;
  return { keeps: k >= 1 && now < awake + k * pace + window ? awake + k * pace + window : null, next: next < end ? next : null };
}

/** What the hooks of an agent said (the adapter of its addon, agent/power.py), folded: its monitors, and its scheduled prompts with their next time. */
export function heardOf(was, e, now) {
  const monitors = { ...was.monitors };
  let crons = { ...was.crons };
  if (e.monitor) monitors[e.monitor.id] = { since: now, end: e.monitor.lasts_ms ? now + e.monitor.lasts_ms : null };
  if (e.cron) {
    const { id, schedule, recurring, next } = e.cron;
    const base = nextOf(schedule, now);
    crons[id] = { schedule, recurring, next, made: now, ...(recurring && next && base ? { offset: next - base } : {}) };
  }
  if (e.uncron) delete crons[e.uncron];
  if (e.wakeup && e.wakeup > now) crons[`wakeup-${e.wakeup}`] = { schedule: '', recurring: false, loop: true, next: e.wakeup, made: now };
  if (e.crons) { // every one that is left at the end of a turn
    const left = {};
    for (const c of e.crons) {
      const soon = c.loop && Object.keys(crons).find((k) => k.startsWith('wakeup-')); // the wakeup of this turn: its exact time, now under its id
      left[c.id] = crons[c.id] || (soon && crons[soon]) || { schedule: c.schedule, recurring: c.recurring, loop: c.loop, made: now, next: c.recurring ? null : nextOf(c.schedule, now - 60000) };
      if (soon && !crons[c.id]) delete crons[soon];
    }
    crons = left;
  }
  return { monitors: e.monitors ? Object.fromEntries(e.monitors.map((id) => [id, monitors[id] || { since: now, end: null }])) : monitors, crons };
}

/** The waits in what the hooks said. */
export function waitsOfAgent({ monitors, crons }, now) {
  const out = Object.entries(monitors).map(([id, m]) => ({ source: 'agent', what: `waits on its monitor ${id}`, began: m.since, end: m.end || Infinity, every: null }));
  for (const [id, c] of Object.entries(crons)) {
    const at = c.recurring && now - c.made > CRON_AGE_MS ? null : fireOf(c, now - AFTER_MS);
    if (at !== null) out.push({ source: 'agent', what: c.loop ? 'goes on by itself at a time' : `has a prompt at a time (${id})`, at, cron: c });
  }
  return out;
}
