// The five fields of a cron expression (minute hour day month weekday; *, N, A-B, */S, A-B/S and lists), in the local time of the box.
const RANGES = [[0, 59], [0, 23], [1, 31], [1, 12], [0, 7]];

function fieldsOf(expression) {
  const parts = String(expression || '').trim().split(/\s+/);
  if (parts.length !== 5) return null;
  const sets = [];
  for (const [i, part] of parts.entries()) {
    const [lo, hi] = RANGES[i];
    const all = new Set();
    for (const item of part.split(',')) {
      const m = /^(\*|(\d+)(?:-(\d+))?)(?:\/(\d+))?$/.exec(item);
      if (!m) return null;
      const [a, b] = m[1] === '*' ? [lo, hi] : [Number(m[2]), Number(m[3] ?? (m[4] ? hi : m[2]))];
      const step = Number(m[4] || 1);
      if (step < 1 || a < lo || b > hi || a > b) return null;
      for (let v = a; v <= b; v += step) all.add(v);
    }
    sets.push(all);
  }
  if (sets[4].delete(7)) sets[4].add(0);
  return { sets, either: parts[2] !== '*' && parts[4] !== '*' }; // a day and a weekday both given: either will do, as cron has it
}

/** The first time (ms) after `after` that the expression names; null when it is none, or names nothing within a year. */
export function nextOf(expression, after) {
  const f = fieldsOf(expression);
  if (!f) return null;
  const [minutes, hours, days, months, weekdays] = f.sets;
  const first = (Math.floor(after / 60000) + 1) * 60000;
  const start = new Date(first);
  for (let i = 0; i < 367; i += 1) {
    const day = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i);
    const [d, w] = [days.has(day.getDate()), weekdays.has(day.getDay())];
    if (!months.has(day.getMonth() + 1) || !(f.either ? d || w : d && w)) continue;
    for (let h = 0; h < 24; h += 1) {
      if (!hours.has(h)) continue;
      for (let m = 0; m < 60; m += 1) {
        const t = minutes.has(m) && new Date(day.getFullYear(), day.getMonth(), day.getDate(), h, m).getTime();
        if (t && t >= first) return t;
      }
    }
  }
  return null;
}
