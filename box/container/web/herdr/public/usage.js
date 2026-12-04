// The usage page (/usage, usage.html; the Studio's Usage panel shows it with ?embed=1): what the agents of the box spent, from
// GET /api/usage (`swarmbox-usage --json --timeline --timeline-by agent`, docs/usage.md), for a period. It answers four questions and
// no more: how much (one number, and its change from the period before), per agent (one chip each, which also filters the rest),
// over time (columns per day, stacked per agent), and where (the worktrees, most first). What the tokens are made of is behind
// "Details". The dollars are what the tokens would cost at the vendors' list prices: an estimate, not a bill.
// Plain SVG and DOM, no library; every name from the report goes in with textContent.

import { applyI18n, t, relativeTime } from './app/i18n.js';

export const PERIODS = ['24h', '7d', '30d', ''];
export const MEASURES = ['cost', 'tokens'];
export const KINDS = ['input', 'output', 'cache_read', 'cache_write'];
// Categorical slots: the dark steps of the dataviz reference palette in its fixed order (it passes the adjacent-pair checks on the
// Studio's surface). An agent takes the slot of its place in the registry, so its color stays when a filter or a period changes.
export const SLOTS = ['#338ced', '#e76624', '#00a888', '#d28e05', '#e24d8b', '#0aac23', '#9887ef', '#eb6263'];
const OTHER_COLOR = '#6c7086';
const WORKTREES_SHOWN = 8;
const PREFS_KEY = 'swarmbox-usage-prefs';
const REFRESH_MS = 60000;
const HOUR = 3600e3;
const DAY = 24 * HOUR;

// ---- numbers -------------------------------------------------------------------------------------------------------------

export function formatTokens(n) {
  const v = Number(n) || 0;
  for (const [unit, size] of [['B', 1e9], ['M', 1e6], ['k', 1e3]]) if (v >= size) return `${(v / size).toFixed(v / size >= 100 ? 0 : 1)}${unit}`;
  return String(Math.round(v));
}

export function formatDollars(v) {
  const n = Number(v) || 0;
  if (n >= 100) return `$${Math.round(n).toLocaleString('en-US')}`;
  if (n > 0 && n < 0.01) return '<$0.01';
  return `$${n.toFixed(2)}`;
}

// The cost of a row or of a total: '—' when nothing of it has a price, a '+' when some of its tokens have none.
export function formatCost(row) {
  const r = row || {};
  if (!r.cost && r.unpriced_tokens) return '—';
  return formatDollars(r.cost) + (r.unpriced_tokens ? '+' : '');
}

export const measureOf = (measure) => (measure === 'cost' ? (r) => r.cost || 0 : (r) => r.total_tokens || 0);
export const formatMeasure = (measure, v) => (measure === 'cost' ? formatDollars(v) : formatTokens(v));
export const formatValue = (measure, r) => (measure === 'cost' ? formatCost(r) : formatTokens(r.total_tokens));

// The change from the period before, as a fraction (0.12 = 12% more); null when there is nothing to compare with.
export function change(now, before) {
  return before > 0 ? (now - before) / before : null;
}

export function formatChange(c) {
  if (c === null || c === undefined) return '';
  const pct = Math.round(Math.abs(c) * 100);
  return pct === 0 ? '=' : `${c > 0 ? '▲' : '▼'} ${pct}%`;
}

// Round axis ticks: 0 and 3-5 steps of 1, 2 or 5 x 10^n up to at least max.
export function niceTicks(max, target = 4) {
  if (!(max > 0)) return [0, 1];
  const raw = max / target;
  const mag = 10 ** Math.floor(Math.log10(raw));
  const step = [1, 2, 2.5, 5, 10].map((m) => m * mag).find((s) => s >= raw);
  const ticks = [];
  for (let v = 0; v < max + step * 0.999; v += step) ticks.push(Number(v.toPrecision(12)));
  return ticks;
}

// ---- the report, reshaped ------------------------------------------------------------------------------------------------

const add = (a, r) => {
  a.cost += r.cost || 0;
  a.total_tokens += r.total_tokens || 0;
  a.unpriced_tokens += r.unpriced_tokens || 0;
  a.sessions += r.sessions || 0;
  for (const k of KINDS) a.tokens[k] += (r.tokens || {})[k] || 0;
  for (const [k, v] of Object.entries(r.cost_kinds || {})) a.cost_kinds[k] = (a.cost_kinds[k] || 0) + v;
  return a;
};
const empty = (extra) => ({ cost: 0, total_tokens: 0, unpriced_tokens: 0, sessions: 0, tokens: { input: 0, output: 0, cache_read: 0, cache_write: 0 }, cost_kinds: {}, ...extra });

// The agents of the report's rows (one per worktree and agent), the most of the measure first: [{ agent, cost, total_tokens, ... }].
export function agentTotals(rows, measure) {
  const m = new Map();
  for (const r of rows || []) {
    const k = r.agent || '?';
    m.set(k, add(m.get(k) || empty({ agent: k }), r));
  }
  const v = measureOf(measure);
  return [...m.values()].sort((a, b) => v(b) - v(a) || b.total_tokens - a.total_tokens || (a.agent < b.agent ? -1 : 1));
}

// The worktrees of the rows (of one agent, when `agent` is given), the most of the measure first: [{ worktree, path, branch,
// agents: [ids, most first], last, cost, total_tokens, ... }].
export function worktreeTotals(rows, measure, agent = '') {
  const v = measureOf(measure);
  const m = new Map();
  for (const r of rows || []) {
    if (agent && r.agent !== agent) continue;
    const k = r.worktree || '?';
    const w = m.get(k) || empty({ worktree: k, path: r.path || '', branch: '', last: null, per: [] });
    add(w, r);
    w.branch = w.branch || r.branch || '';
    if (r.last && (!w.last || r.last > w.last)) w.last = r.last;
    w.per.push({ agent: r.agent, value: v(r), tokens: r.total_tokens || 0 });
    m.set(k, w);
  }
  return [...m.values()].map(({ per, ...w }) => ({ ...w, agents: per.sort((a, b) => b.value - a.value || b.tokens - a.tokens).map((p) => p.agent) }))
    .sort((a, b) => v(b) - v(a) || b.total_tokens - a.total_tokens || (a.worktree < b.worktree ? -1 : 1));
}

// The sum of the rows (of one agent, when `agent` is given), as the report's total reads.
export function totalOf(rows, agent = '') {
  return (rows || []).filter((r) => !agent || r.agent === agent).reduce(add, empty());
}

// Each agent's color: the slot of its place in the registry's order (agent_info), then of its first appearance for one the
// registry no longer has; past the slots, the neutral gray.
export function agentColors(info, agents) {
  const order = [...Object.keys(info || {})];
  for (const a of agents || []) if (!order.includes(a)) order.push(a);
  return Object.fromEntries(order.map((a, i) => [a, SLOTS[i] || OTHER_COLOR]));
}

export const agentLabel = (info, id) => ((info || {})[id] && info[id].label) || id || '?';

// The share of the prompt read from the cache: cache reads / (input + cache reads + cache writes); null with no prompt.
export function cacheHit(tokens) {
  const tk = tokens || {};
  const prompt = (tk.input || 0) + (tk.cache_read || 0) + (tk.cache_write || 0);
  return prompt > 0 ? (tk.cache_read || 0) / prompt : null;
}

// The bucket size of a period: hours for 24h, days up to 90 days of data, weeks beyond.
export function bucketFor(since, firstMs, nowMs) {
  if (since === '24h') return 'hour';
  if (since === '7d' || since === '30d') return 'day';
  return firstMs && nowMs - firstMs > 90 * DAY ? 'week' : 'day';
}

// The start (local time) of the bucket a moment falls in: its hour, its day, or the Monday of its week.
export function bucketStart(ms, bucket) {
  const d = new Date(ms);
  if (bucket === 'hour') { d.setMinutes(0, 0, 0); return d.getTime(); }
  d.setHours(0, 0, 0, 0);
  if (bucket === 'week') d.setDate(d.getDate() - ((d.getDay() + 6) % 7));
  return d.getTime();
}

function nextBucket(ms, bucket) {
  const d = new Date(ms);
  if (bucket === 'hour') d.setHours(d.getHours() + 1);
  else d.setDate(d.getDate() + (bucket === 'week' ? 7 : 1));
  return d.getTime();
}

// The columns of the chart: every bucket from the period's start (so 7 days span 8 days, the first one in part) (or the first
// usage) to now, empty ones too, each with the measure of every agent drawn. timeline: the report's hourly points (UTC hours) per
// agent; agents: the ones drawn (the others are left out: a filter).
export function buildColumns(timeline, { since, measure, agents, nowMs }) {
  const points = (timeline || []).map((p) => ({ ...p, ms: Date.parse(p.t) })).filter((p) => Number.isFinite(p.ms));
  const span = { '24h': DAY, '7d': 7 * DAY, '30d': 30 * DAY }[since];
  const earliest = points.reduce((m, p) => Math.min(m, p.ms), Infinity);
  const firstMs = span ? nowMs - span : (points.length ? earliest : nowMs);
  const bucket = bucketFor(since, points.length ? earliest : 0, nowMs);
  const drawn = new Set(agents);
  const cols = [];
  const at = new Map();
  for (let ms = bucketStart(firstMs, bucket); ms <= nowMs; ms = nextBucket(ms, bucket)) {
    const c = { start: ms, values: Object.fromEntries(agents.map((g) => [g, 0])), total: 0 };
    cols.push(c);
    at.set(ms, c);
  }
  const field = measure === 'cost' ? 'cost' : 'tokens';
  for (const p of points) {
    const c = at.get(bucketStart(p.ms, bucket));
    if (!c) continue;
    for (const [k, v] of Object.entries(p[field] || {})) {
      if (!drawn.has(k)) continue;
      c.values[k] += v;
      c.total += v;
    }
  }
  return { bucket, cols };
}

// The measure the page shows: the one picked, else dollars when anything has a price, else tokens.
export function measureFor(pref, total) {
  if (MEASURES.includes(pref)) return pref;
  return total && total.cost > 0 ? 'cost' : 'tokens';
}

// ---- the page ------------------------------------------------------------------------------------------------------------

const $ = (id) => document.getElementById(id);
const SVG_NS = 'http://www.w3.org/2000/svg';

function el(tag, attrs, ...kids) {
  const n = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs || {})) {
    if (v === null || v === undefined || v === false) continue;
    if (k === 'class') n.className = v;
    else if (k === 'text') n.textContent = v;
    else if (k === 'style') Object.assign(n.style, v);
    else if (k.startsWith('on')) n.addEventListener(k.slice(2), v);
    else n.setAttribute(k, v);
  }
  for (const c of kids.flat()) if (c !== null && c !== undefined && c !== '') n.append(c);
  return n;
}

// replaceChildren with the empty parts left out: the DOM's own takes a null as the text "null" (the old panel's "null" in its chart)
function put(node, ...kids) {
  node.replaceChildren(...kids.flat().filter((c) => c !== null && c !== undefined && c !== ''));
}

function svg(tag, attrs) {
  const n = document.createElementNS(SVG_NS, tag);
  for (const [k, v] of Object.entries(attrs || {})) n.setAttribute(k, v);
  return n;
}

// prefs.measure '' = automatic (measureFor); agent '' = every agent
const view = { data: null, error: '', loading: false, prefs: { since: '7d', measure: '' }, agent: '', all: false, nowMs: 0 };
let asked = '';
let timer = null;

function loadPrefs() {
  try {
    const p = JSON.parse(localStorage.getItem(PREFS_KEY) || '{}');
    if (PERIODS.includes(p.since)) view.prefs.since = p.since;
    if (MEASURES.includes(p.measure)) view.prefs.measure = p.measure;
  } catch (_) {}
}

function savePrefs() {
  try { localStorage.setItem(PREFS_KEY, JSON.stringify(view.prefs)); } catch (_) {}
}

async function load() {
  const q = new URLSearchParams({ by: 'worktree' });
  if (view.prefs.since) q.set('since', view.prefs.since);
  const query = q.toString();
  asked = query;
  view.loading = true;
  render();
  try {
    const r = await fetch(`/api/usage?${query}`, { cache: 'no-store' });
    const data = await r.json();
    if (!r.ok) throw new Error((data && (data.message || data.error)) || `HTTP ${r.status}`);
    if (asked !== query) return;          // a newer choice is on its way
    view.data = data;
    view.error = '';
  } catch (err) {
    if (asked !== query) return;
    view.error = err.message || String(err);
  }
  view.loading = false;
  view.nowMs = Date.now();
  render();
  clearTimeout(timer);
  timer = setTimeout(() => { if (!document.hidden) load(); else timer = setTimeout(load, REFRESH_MS); }, REFRESH_MS);
}

function choice(values, current, label, key, onPick) {
  return el('div', { class: 'u-choice', role: 'group', 'aria-label': label },
    values.map((v) => el('button', {
      type: 'button',
      class: v === current ? 'on' : null,
      'aria-pressed': v === current ? 'true' : 'false',
      text: t(`usage.${key}_${v || 'all'}`),
      onclick: () => { if (v !== current) onPick(v); },
    })));
}

function renderFilters(measure) {
  const p = view.prefs;
  put($('u-filters'), 
    choice(PERIODS, p.since, t('usage.period'), 'since', (v) => { p.since = v; view.all = false; savePrefs(); load(); }),
    view.data ? choice(MEASURES, measure, t('usage.measure'), 'measure', (v) => { p.measure = v; savePrefs(); render(); }) : null,
  );
}

// How much: one number for the period (of the agent picked), its change from the period before, and a line of context.
function renderHero(data, measure) {
  const total = totalOf(data.rows, view.agent);
  // no '+' here: the line under it says what has no price
  const value = measure === 'cost' ? (total.cost || !total.unpriced_tokens ? formatDollars(total.cost) : '—') : formatTokens(total.total_tokens);
  const prev = !view.agent && data.previous ? measureOf(measure)(data.previous) : null;
  const c = prev === null ? null : change(measureOf(measure)(total), prev);
  const sub = [
    c === null ? null : el('span', { class: `u-change ${c > 0 ? 'up' : c < 0 ? 'down' : ''}`, text: formatChange(c),
      title: t('usage.vs_before', { value: formatMeasure(measure, prev) }) }),
    c === null ? null : el('span', { text: t(`usage.vs_${view.prefs.since}`) }),
    el('span', { text: measure === 'cost' ? t('usage.tokens_n', { n: formatTokens(total.total_tokens) }) : formatCost(total) === '—' ? '' : `≈ ${formatCost(total)}` }),
    el('span', { text: t('usage.sessions', { n: total.sessions }) }),
  ].filter(Boolean);
  put($('u-hero'), 
    el('div', { class: 'u-hero-value', text: value === '—' ? formatTokens(total.total_tokens) : value }),
    el('div', { class: 'u-hero-sub' }, sub),
    measure === 'cost' && total.unpriced_tokens ? el('div', { class: 'u-hint', text: t('usage.unpriced', { n: formatTokens(total.unpriced_tokens) }) }) : null);
}

// Per agent: a chip each, its color, name and amount; a press shows that agent alone (again: all of them).
function renderAgents(data, measure, colors) {
  const agents = agentTotals(data.rows, measure);
  const box = $('u-agents');
  if (agents.length < 2 && !view.agent) { box.replaceChildren(); box.hidden = agents.length === 0; if (agents.length) box.append(chip(agents[0], data, measure, colors, false)); return; }
  box.hidden = false;
  put(box, ...agents.map((a) => chip(a, data, measure, colors, true)));
}

function chip(a, data, measure, colors, pressable) {
  const on = view.agent === a.agent;
  const label = agentLabel(data.agent_info, a.agent);
  return el(pressable ? 'button' : 'div', {
    type: pressable ? 'button' : null, class: `u-agent${on ? ' on' : ''}${view.agent && !on ? ' off' : ''}`,
    'aria-pressed': pressable ? String(on) : null,
    title: pressable ? t(on ? 'usage.agent_all' : 'usage.agent_only', { agent: label }) : null,
    onclick: pressable ? () => { view.agent = on ? '' : a.agent; view.all = false; render(); } : null,
  }, el('i', { class: 'sw', style: { background: colors[a.agent] } }), el('span', { class: 'u-name', text: label }),
  el('b', { text: formatValue(measure, a) }));
}

function tickLabel(ms, bucket) {
  const d = new Date(ms);
  if (bucket === 'hour') return d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
  return d.toLocaleDateString([], { day: 'numeric', month: 'short' });
}

function tipTitle(ms, bucket) {
  const d = new Date(ms);
  if (bucket === 'hour') return d.toLocaleString([], { weekday: 'short', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' });
  if (bucket === 'week') return `${d.toLocaleDateString([], { day: 'numeric', month: 'short' })} – ${new Date(nextBucket(ms, bucket) - DAY).toLocaleDateString([], { day: 'numeric', month: 'short' })}`;
  return d.toLocaleDateString([], { weekday: 'short', day: 'numeric', month: 'short' });
}

// Over time: a column per bucket, stacked per agent (in the registry's order, so the stack never reorders), hover or focus one
// for its numbers.
function renderTimeline(data, measure, colors) {
  const box = $('u-time');
  const present = agentTotals(data.rows, measure).map((a) => a.agent);
  const order = Object.keys(colors).filter((a) => present.includes(a) && (!view.agent || a === view.agent));
  const { bucket, cols } = buildColumns(data.timeline, { since: view.prefs.since, measure, agents: order, nowMs: view.nowMs || Date.now() });
  const head = el('h2', { text: t(`usage.over_time_${bucket}`) });
  if (!cols.some((c) => c.total > 0)) { put(box, head, el('div', { class: 'u-empty', text: t('usage.no_time') })); return; }
  const chart = el('div', { class: 'u-chart' });
  const tip = el('div', { class: 'u-tip', role: 'status', hidden: '' });
  put(box, head, chart, tip);

  const W = Math.max(260, chart.clientWidth || 600);
  const H = W < 480 ? 150 : 180;
  const left = 44, right = 4, top = 8, bottom = 20;
  const plotW = W - left - right, plotH = H - top - bottom;
  const ticks = niceTicks(Math.max(...cols.map((c) => c.total)), 3);
  const yMax = ticks[ticks.length - 1] || 1;
  const band = plotW / cols.length;
  const barW = Math.max(2, Math.min(22, band * 0.7));
  const y = (v) => top + plotH - (v / yMax) * plotH;
  const root = svg('svg', { width: W, height: H, viewBox: `0 0 ${W} ${H}`, role: 'img', 'aria-label': t(`usage.over_time_${bucket}`) });
  for (const v of ticks) {
    root.append(svg('line', { x1: left, x2: W - right, y1: y(v), y2: y(v), class: v === 0 ? 'u-axis' : 'u-grid' }));
    const lab = svg('text', { x: left - 6, y: y(v) + 4, 'text-anchor': 'end', class: 'u-tick' });
    lab.textContent = v === 0 ? '0' : formatMeasure(measure, v);
    root.append(lab);
  }
  const every = Math.max(1, Math.ceil(cols.length / Math.max(1, Math.floor(plotW / 64))));
  cols.forEach((c, i) => {
    const cx = left + band * i + band / 2;
    if (i % every === 0) {
      const lab = svg('text', { x: cx, y: H - 4, 'text-anchor': 'middle', class: 'u-tick' });
      lab.textContent = tickLabel(c.start, bucket);
      root.append(lab);
    }
    // stacked from the baseline, a 2px surface gap between segments, the top one rounded
    let acc = 0;
    const segs = order.filter((g) => c.values[g] > 0);
    segs.forEach((g, j) => {
      const v = c.values[g];
      const y0 = y(acc), y1 = y(acc + v);
      acc += v;
      const h = Math.max(0, y0 - y1 - (j > 0 ? 2 : 0));
      if (h <= 0.3) return;
      const x = cx - barW / 2;
      const r = j === segs.length - 1 ? Math.min(4, barW / 2, h) : 0;
      const d = r
        ? `M${x},${y1 + h} V${y1 + r} Q${x},${y1} ${x + r},${y1} H${x + barW - r} Q${x + barW},${y1} ${x + barW},${y1 + r} V${y1 + h} Z`
        : `M${x},${y1} H${x + barW} V${y1 + h} H${x} Z`;
      root.append(svg('path', { d, fill: colors[g], class: 'u-bar' }));
    });
    const hit = svg('rect', { x: left + band * i, y: top, width: band, height: plotH, class: 'u-hit', tabindex: '0',
      'aria-label': `${tipTitle(c.start, bucket)}: ${formatMeasure(measure, c.total)}` });
    const show = () => {
      root.querySelectorAll('.u-hit.on').forEach((n) => n.classList.remove('on'));
      hit.classList.add('on');
      put(tip, el('div', { class: 'u-tip-title', text: tipTitle(c.start, bucket) }),
        el('div', { class: 'u-tip-row total' }, el('b', { text: formatMeasure(measure, c.total) })),
        ...(order.length > 1 ? order.filter((g) => c.values[g] > 0).map((g) => el('div', { class: 'u-tip-row' },
          el('i', { class: 'sw', style: { background: colors[g] } }), el('b', { text: formatMeasure(measure, c.values[g]) }),
          el('span', { text: agentLabel(data.agent_info, g) }))) : []));
      tip.hidden = false;
      tip.style.left = `${Math.min(Math.max(0, cx - tip.offsetWidth / 2), Math.max(0, chart.clientWidth - tip.offsetWidth))}px`;
    };
    const hide = () => { hit.classList.remove('on'); tip.hidden = true; };
    hit.addEventListener('pointerenter', show);
    hit.addEventListener('focus', show);
    hit.addEventListener('pointerleave', hide);
    hit.addEventListener('blur', hide);
    root.append(hit);
  });
  chart.append(root);
}

// Where: the worktrees, most first, each with its agents, branch, last use, amount and a bar of its part of the most.
function renderWorktrees(data, measure, colors) {
  const box = $('u-where');
  const all = worktreeTotals(data.rows, measure, view.agent);
  const head = el('h2', { text: t('usage.where') });
  if (!all.length) { put(box, head, el('div', { class: 'u-empty', text: t('usage.none') })); return; }
  const v = measureOf(measure);
  const top = v(all[0]) || all[0].total_tokens || 1;
  const shown = view.all ? all : all.slice(0, WORKTREES_SHOWN);
  const list = el('ol', { class: 'u-list' }, shown.map((w) => {
    const sub = [w.branch, w.last ? relativeTime(Date.parse(w.last) / 1000) : null].filter(Boolean).join(' · ');
    const part = (v(w) || (measure === 'cost' ? 0 : w.total_tokens)) / top;
    return el('li', { class: 'u-row', title: w.path || w.worktree },
      el('div', { class: 'u-row-main' },
        el('div', { class: 'u-row-name' }, el('span', { class: 'u-dots', 'aria-hidden': 'true' },
          w.agents.map((a) => el('i', { class: 'sw', style: { background: colors[a] }, title: agentLabel(data.agent_info, a) }))),
        el('span', { class: 'u-name', text: w.worktree })),
        sub ? el('div', { class: 'u-sub', text: sub }) : null,
        el('div', { class: 'u-track', 'aria-hidden': 'true' }, el('span', { style: { width: `${Math.max(1, part * 100)}%` } }))),
      el('b', { class: 'u-num', text: formatValue(measure, w) }));
  }));
  const more = all.length > WORKTREES_SHOWN
    ? el('button', { type: 'button', class: 'u-link', text: view.all ? t('usage.fewer') : t('usage.all_worktrees', { n: all.length }),
      onclick: () => { view.all = !view.all; render(); } })
    : null;
  put(box, head, list, more);
}

// Details, closed by default: what the tokens are (most are cache reads, a fraction of the cost) and how well the cache did.
function renderDetails(data) {
  const total = totalOf(data.rows, view.agent);
  const det = $('u-details');
  const open = det.open;
  const ck = total.cost_kinds || {};
  const rows = [...KINDS, 'web_search'].filter((k) => (total.tokens[k] || 0) > 0 || (ck[k] || 0) > 0).map((k) => el('tr', {},
    el('td', { text: t(`usage.kind_${k}`) }),
    el('td', { class: 'num', text: k === 'web_search' ? '' : formatTokens(total.tokens[k]) }),
    el('td', { class: 'num', text: ck[k] ? formatDollars(ck[k]) : '—' })));
  const hit = cacheHit(total.tokens);
  put(det, el('summary', { text: t('usage.details') }),
    el('table', { class: 'u-ktable' },
      el('thead', {}, el('tr', {}, el('th', { text: t('usage.col_kind') }), el('th', { class: 'num', text: t('usage.col_tokens') }),
        el('th', { class: 'num', text: t('usage.col_cost') }))),
      el('tbody', {}, rows)),
    hit === null ? null : el('p', { class: 'u-hint', text: t('usage.cache_line', { pct: Math.round(hit * 100) }) }),
    el('p', { class: 'u-hint', text: t('usage.cli') }));
  det.open = open;
}

function render() {
  const data = view.data;
  const measure = measureFor(view.prefs.measure, data && data.total);
  renderFilters(measure);
  document.body.classList.toggle('u-busy', view.loading && Boolean(data));
  const main = $('u-main');
  const status = $('u-status');
  if (!data) {
    main.hidden = true;
    if (view.error) {
      put(status, el('span', { class: 'u-error', text: t('usage.error', { error: view.error }) }), ' ',
        el('button', { type: 'button', class: 'u-btn', text: t('usage.retry'), onclick: () => load() }));
    } else status.textContent = t('usage.loading');
    return;
  }
  if (data.available === false) { main.hidden = true; status.textContent = t('usage.unavailable'); return; }
  status.textContent = view.error ? t('usage.error', { error: view.error }) : t('usage.updated', { time: new Date(view.nowMs).toLocaleTimeString() });
  main.hidden = false;
  const first = data.ledger && data.ledger.first ? new Date(data.ledger.first).toLocaleDateString([], { day: 'numeric', month: 'short', year: 'numeric' }) : '';
  $('u-note').textContent = t('usage.note', { date: data.prices_as_of || '—' }) + (first ? ` ${t('usage.kept_since', { date: first })}` : '');
  if (view.agent && !(data.rows || []).some((r) => r.agent === view.agent)) view.agent = '';
  const colors = agentColors(data.agent_info, (data.rows || []).map((r) => r.agent));
  renderHero(data, measure);
  if (!(data.rows || []).length) {
    for (const id of ['u-agents', 'u-time', 'u-where']) $(id).replaceChildren();
    $('u-details').hidden = true;
    $('u-time').append(el('div', { class: 'u-empty', text: t('usage.none') }));
    return;
  }
  $('u-details').hidden = false;
  renderAgents(data, measure, colors);
  renderTimeline(data, measure, colors);
  renderWorktrees(data, measure, colors);
  renderDetails(data);
}

if (typeof document !== 'undefined' && document.getElementById('u-main')) {
  applyI18n(document);
  loadPrefs();
  const EMBED = document.body.classList.contains('embed');
  if (EMBED) window.addEventListener('keydown', (e) => { if (e.key === 'Escape') window.parent.postMessage({ type: 'panel:close' }, location.origin); });
  let w = 0;
  new ResizeObserver(() => {
    const nw = document.body.clientWidth;
    if (view.data && Math.abs(nw - w) > 8) { w = nw; render(); }
  }).observe(document.body);
  document.addEventListener('visibilitychange', () => { if (!document.hidden && Date.now() - view.nowMs > REFRESH_MS) load(); });
  fetch('/api/theme').then((r) => (r.ok ? r.json() : null)).then((d) => {
    if (d && d.theme) document.documentElement.dataset.theme = d.theme;
  }).catch(() => {});
  load();
}
