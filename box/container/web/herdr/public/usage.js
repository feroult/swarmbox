// The usage page (/usage, usage.html; the Studio's Usage panel shows it with ?embed=1): the tokens the agents of the box spent, from
// GET /api/usage (`swarmbox-usage --json --timeline`, docs/usage.md), for a period, grouped by worktree, agent or model.
// A KPI row, what the tokens are (input, output, cache), a stacked column chart over time, each group's share and a table of details.
// The tokens lead; the dollars are what they would cost at the Claude API's list prices, an equivalent (the owner is on a subscription).
// Plain SVG and DOM, no library; every name from the report goes in with textContent.

import { applyI18n, t, relativeTime } from './app/i18n.js';

export const PERIODS = ['24h', '7d', '30d', ''];
export const GROUPS = ['worktree', 'agent', 'model', 'kind'];
export const MEASURES = ['tokens', 'cost'];
// The kinds of token, as the report splits them (and their cost: web searches cost apart from any token).
export const KINDS = ['input', 'output', 'cache_read', 'cache_write'];
export const COST_KINDS = [...KINDS, 'web_search'];
// Categorical slots (dark steps of the dataviz reference palette, validated on the Studio's theme surfaces), in fixed order;
// past five groups the rest fold into Other, in the neutral gray.
export const SLOTS = ['#338ced', '#e76624', '#00a888', '#d28e05', '#e24d8b'];
export const OTHER = '__other__';
const OTHER_COLOR = '#6c7086';
// The kinds wear neutral steps beside groups of another sort (a worktree's color must not read as a kind), and the categorical slots
// when they are the groups themselves (Group by: Kind), each its own slot in a fixed order.
const KIND_GRAYS = { input: '#9aa0b8', output: '#cdd6f4', cache_read: '#4a4f66', cache_write: '#767b93', web_search: '#b4b9cc' };
const KIND_SLOTS = { input: SLOTS[0], output: SLOTS[1], cache_read: SLOTS[2], cache_write: SLOTS[3], web_search: SLOTS[4] };
export const kindColors = (by) => (by === 'kind' ? KIND_SLOTS : KIND_GRAYS);
// The report a grouping asks for: by kind, the per-model report (its rows are the details table; the kinds come from its totals).
export const reportBy = (by) => (by === 'kind' ? 'model' : by);
const PREFS_KEY = 'swarmbox-usage-prefs';
const COLORS_KEY = 'swarmbox-usage-colors';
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

// The cost of a row or of the total: '—' when nothing of it has a price, a '+' when some of its tokens have none.
export function formatCost(row) {
  const r = row || {};
  if (!r.cost && r.unpriced_tokens) return '—';
  return formatDollars(r.cost) + (r.unpriced_tokens ? '+' : '');
}

export const measureOf = (measure) => (measure === 'cost' ? (r) => r.cost || 0 : (r) => r.total_tokens || 0);
export const formatMeasure = (measure, v) => (measure === 'cost' ? formatDollars(v) : formatTokens(v));

// A share as a whole percent; a part too small to round to 1% reads <1%, not 0%.
export function formatShare(part, whole) {
  const pct = whole > 0 ? (part / whole) * 100 : 0;
  return pct >= 1 || pct === 0 ? `${Math.round(pct)}%` : '<1%';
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

// The name a report row counts under: the timeline's key (a worktree's rows, one per agent, share its name).
export function rowKey(row, by) {
  return by === 'worktree' ? row.worktree : by === 'agent' ? row.agent : row.model;
}

// The share of the prompt read from the cache: cache reads / (input + cache reads + cache writes); null with no prompt.
export function cacheHit(tokens) {
  const tk = tokens || {};
  const prompt = (tk.input || 0) + (tk.cache_read || 0) + (tk.cache_write || 0);
  return prompt > 0 ? (tk.cache_read || 0) / prompt : null;
}

// Each group's tokens and cost, most of the measure first: [{ key, total_tokens, cost, unpriced_tokens }]. By kind, the kinds of the
// report's total in their own order (a kind with nothing is left out; web searches have a cost and no tokens).
export function groupTotals(rows, by, measure, total) {
  if (by === 'kind') {
    const tk = (total && total.tokens) || {};
    const ck = (total && total.cost_kinds) || {};
    return COST_KINDS.map((k) => ({ key: k, total_tokens: tk[k] || 0, cost: ck[k] || 0, unpriced_tokens: 0 }))
      .filter((g) => (measure === 'cost' ? g.cost : g.total_tokens || g.cost) > 0);
  }
  const m = new Map();
  for (const r of rows || []) {
    const k = rowKey(r, by) || '?';
    const g = m.get(k) || { key: k, total_tokens: 0, cost: 0, unpriced_tokens: 0 };
    g.total_tokens += r.total_tokens || 0;
    g.cost += r.cost || 0;
    g.unpriced_tokens += r.unpriced_tokens || 0;
    m.set(k, g);
  }
  const v = measureOf(measure);
  return [...m.values()].sort((a, b) => v(b) - v(a) || b.total_tokens - a.total_tokens || (a.key < b.key ? -1 : 1));
}

// The groups the charts draw: the first five by the measure, then Other with the rest (only when there is a rest).
export function chartGroups(totals, max = SLOTS.length) {
  if (totals.length <= max) return totals.map((g) => g.key);
  return [...totals.slice(0, max).map((g) => g.key), OTHER];
}

// A group keeps its color while it is on screen (colors follow the group, never its rank): a group seen before takes its slot
// again when free; a new one takes the first free slot. memo: { key: slot } of earlier views, updated in place.
export function assignColors(keys, memo) {
  const out = {};
  const used = new Set();
  const named = keys.filter((k) => k !== OTHER);
  for (const k of named) {
    const s = memo[k];
    if (Number.isInteger(s) && s >= 0 && s < SLOTS.length && !used.has(s)) { out[k] = s; used.add(s); }
  }
  for (const k of named) {
    if (k in out) continue;
    const s = SLOTS.findIndex((_, i) => !used.has(i));
    out[k] = s;
    used.add(s);
  }
  for (const [k, s] of Object.entries(out)) memo[k] = s;
  const colors = Object.fromEntries(Object.entries(out).map(([k, s]) => [k, SLOTS[s]]));
  if (keys.includes(OTHER)) colors[OTHER] = OTHER_COLOR;
  return colors;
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

// The columns of the chart: every bucket from the period's start (so 7 days span 8 days, the first one in part) (or the first usage) to now, empty ones too, each with the measure
// of every drawn group (the groups past the fifth summed into Other). timeline: the report's hourly points (UTC hours).
// kinds: the columns are of the hours' kinds of token (Group by: Kind, and the cache hit line) instead of their groups.
export function buildColumns(timeline, { since, measure, groups, nowMs, kinds = false }) {
  const points = (timeline || []).map((p) => ({ ...p, ms: Date.parse(p.t) })).filter((p) => Number.isFinite(p.ms));
  const span = { '24h': DAY, '7d': 7 * DAY, '30d': 30 * DAY }[since];
  const earliest = points.reduce((m, p) => Math.min(m, p.ms), Infinity);
  const firstMs = span ? nowMs - span : (points.length ? earliest : nowMs);   // the first bucket may be partial, as the period's start
  const bucket = bucketFor(since, points.length ? earliest : 0, nowMs);
  const drawn = new Set(groups.filter((g) => g !== OTHER));
  const cols = [];
  const at = new Map();
  for (let ms = bucketStart(firstMs, bucket); ms <= nowMs; ms = nextBucket(ms, bucket)) {
    const c = { start: ms, values: Object.fromEntries(groups.map((g) => [g, 0])), total: 0 };
    cols.push(c);
    at.set(ms, c);
  }
  const field = measure === 'cost' ? 'cost' : 'tokens';
  for (const p of points) {
    const c = at.get(bucketStart(p.ms, bucket));
    if (!c) continue;
    for (const [k, v] of Object.entries((kinds ? (p.kinds || {})[field] : p[field]) || {})) {
      const g = drawn.has(k) ? k : (groups.includes(OTHER) ? OTHER : null);
      if (!g) continue;
      c.values[g] += v;
      c.total += v;
    }
  }
  return { bucket, cols };
}

// The cache hit rate of each bucket (null where there was no prompt), on the same buckets as the columns.
export function cacheHitPoints(timeline, { since, nowMs }) {
  const { bucket, cols } = buildColumns(timeline, { since, measure: 'tokens', groups: KINDS, nowMs, kinds: true });
  return { bucket, points: cols.map((c) => ({ start: c.start, hit: cacheHit(c.values), prompt: c.values.input + c.values.cache_read + c.values.cache_write })) };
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

function svg(tag, attrs) {
  const n = document.createElementNS(SVG_NS, tag);
  for (const [k, v] of Object.entries(attrs || {})) n.setAttribute(k, v);
  return n;
}

const view = { data: null, error: '', loading: false, prefs: { since: '7d', by: 'worktree', measure: 'tokens' }, colors: {}, nowMs: 0 };
let asked = '';
let timer = null;

function loadPrefs() {
  try {
    const p = JSON.parse(localStorage.getItem(PREFS_KEY) || '{}');
    if (PERIODS.includes(p.since)) view.prefs.since = p.since;
    if (GROUPS.includes(p.by)) view.prefs.by = p.by;
    if (MEASURES.includes(p.measure)) view.prefs.measure = p.measure;
  } catch (_) {}
  try { view.colorMemo = JSON.parse(localStorage.getItem(COLORS_KEY) || '{}') || {}; } catch (_) { view.colorMemo = {}; }
}

function savePrefs() {
  try {
    localStorage.setItem(PREFS_KEY, JSON.stringify(view.prefs));
    localStorage.setItem(COLORS_KEY, JSON.stringify(view.colorMemo));
  } catch (_) {}
}

async function load() {
  const q = new URLSearchParams({ by: reportBy(view.prefs.by) });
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
    el('span', { class: 'u-choice-label', text: label }),
    values.map((v) => el('button', {
      type: 'button',
      class: v === current ? 'on' : null,
      'aria-pressed': v === current ? 'true' : 'false',
      text: t(`usage.${key}_${v || 'all'}`),
      onclick: () => { if (v !== current) onPick(v); },
    })));
}

function renderFilters() {
  const p = view.prefs;
  $('u-filters').replaceChildren(
    choice(PERIODS, p.since, t('usage.period'), 'since', (v) => { p.since = v; savePrefs(); load(); }),
    choice(GROUPS, p.by, t('usage.group'), 'by', (v) => { p.by = v; savePrefs(); load(); }),
    choice(MEASURES, p.measure, t('usage.measure'), 'measure', (v) => { p.measure = v; savePrefs(); render(); }),
  );
}

function kpi(label, value, sub) {
  return el('div', { class: 'u-kpi' }, el('div', { class: 'u-kpi-label', text: label }), el('div', { class: 'u-kpi-value', text: value }),
    sub ? el('div', { class: 'u-kpi-sub', text: sub }) : null);
}

export function formatPct(share) {
  if (share === null || share === undefined) return '—';
  const pct = share * 100;
  return pct >= 99.95 || pct === 0 ? `${Math.round(pct)}%` : pct < 1 ? '<1%' : `${pct.toFixed(pct >= 10 ? 1 : 0)}%`;
}

function renderKpis(total) {
  const tk = total.tokens || {};
  const priced = Boolean(total.cost) || !total.unpriced_tokens;
  const hit = cacheHit(tk);
  $('u-kpis').replaceChildren(
    kpi(t('usage.kpi_tokens'), formatTokens(total.total_tokens)),
    kpi(t('usage.kpi_output'), formatTokens(tk.output)),
    kpi(t('usage.kpi_cache_hit'), formatPct(hit), total.cache_saved > 0 ? t('usage.kpi_cache_saved', { cost: formatDollars(total.cache_saved) }) : null),
    kpi(t('usage.kpi_sessions'), String(total.sessions || 0)),
    kpi(t('usage.kpi_cost'), priced ? formatCost(total) : '—', priced ? null : t('usage.kpi_cost_none')),
  );
  renderKinds(total);
}

// What the tokens are, and what each kind costs: the same kinds in two bars (tokens, then ≈ cost) and a table of both. The point of it:
// cache reads are nearly all the tokens and only part of the cost; output is a sliver of the tokens and a good share of the cost.
function renderKinds(total) {
  const tk = total.tokens || {};
  const ck = total.cost_kinds || {};
  const colors = kindColors(view.prefs.by);
  const tokSum = KINDS.reduce((a, k) => a + (tk[k] || 0), 0);
  const costSum = COST_KINDS.reduce((a, k) => a + (ck[k] || 0), 0);
  const kinds = COST_KINDS.filter((k) => k !== 'web_search' || ck[k] > 0);
  const bar = (label, values, sum, fmt) => {
    const seg = el('div', { class: 'u-seg thin', role: 'img',
      'aria-label': `${label}: ${kinds.map((k) => `${t(`usage.kind_${k}`)} ${fmt(values[k] || 0)} (${formatShare(values[k] || 0, sum)})`).join(', ')}` });
    for (const k of kinds) if ((values[k] || 0) > 0) seg.append(el('span', { style: { flexGrow: String(values[k] / sum), background: colors[k] } }));
    return el('div', { class: 'u-kind-bar' }, el('span', { class: 'u-kind-bar-label', text: label }), seg);
  };
  const head = el('tr', {}, el('th', { text: t('usage.col_kind') }), el('th', { class: 'num', text: t('usage.kinds_tokens') }),
    el('th', { class: 'num', text: '%' }), el('th', { class: 'num', text: t('usage.kinds_cost') }), el('th', { class: 'num', text: '%' }));
  const rows = kinds.map((k) => el('tr', {},
    el('td', {}, el('span', { class: 'u-legend-item' }, el('i', { class: 'sw', style: { background: colors[k] } }), el('span', { text: t(`usage.kind_${k}`) }))),
    el('td', { class: 'num', text: k === 'web_search' ? t('usage.searches', { n: total.web_searches || 0 }) : formatTokens(tk[k]) }),
    el('td', { class: 'num dim', text: k === 'web_search' ? '' : formatShare(tk[k] || 0, tokSum) }),
    el('td', { class: 'num strong', text: costSum ? formatDollars(ck[k] || 0) : '—' }),
    el('td', { class: 'num dim', text: costSum ? formatShare(ck[k] || 0, costSum) : '' })));
  $('u-kinds').replaceChildren(el('h2', { text: t('usage.kinds') }),
    bar(t('usage.kinds_tokens'), tk, tokSum || 1, formatTokens),
    costSum ? bar(t('usage.kinds_cost'), ck, costSum, formatDollars) : null,
    el('table', { class: 'u-ktable' }, el('thead', {}, head), el('tbody', {}, rows)),
    el('p', { class: 'u-hint', text: t('usage.kinds_note') }));
}

function groupLabel(k) {
  if (k === OTHER) return t('usage.other');
  return view.prefs.by === 'kind' ? t(`usage.kind_${k}`) : k;
}

function legendFor(groups, colors) {
  return el('div', { class: 'u-legend' }, groups.map((g) => el('span', { class: 'u-legend-item' },
    el('i', { class: 'sw', style: { background: colors[g] } }), el('span', { class: 'u-name', text: groupLabel(g), title: groupLabel(g) }))));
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

function renderTimeline(data, groups, colors) {
  const box = $('u-time');
  const { measure } = view.prefs;
  const { bucket, cols } = buildColumns(data.timeline, { since: view.prefs.since, measure, groups, nowMs: view.nowMs || Date.now(),
    kinds: view.prefs.by === 'kind' });
  const head = el('div', { class: 'u-card-head' }, el('h2', { text: t('usage.over_time') }), el('span', { class: 'u-hint', text: t(`usage.over_time_${bucket}`) }));
  if (!cols.some((c) => c.total > 0)) {
    box.replaceChildren(head, el('div', { class: 'u-empty', text: t('usage.no_time') }));
    return;
  }
  const chart = el('div', { class: 'u-chart' });
  const tip = el('div', { class: 'u-tip', role: 'status', hidden: '' });
  box.replaceChildren(head, groups.length > 1 ? legendFor(groups, colors) : null, chart, tip);

  const W = Math.max(280, chart.clientWidth || 600);
  const H = W < 480 ? 180 : 220;
  const left = 44, right = 8, top = 10, bottom = 22;
  const plotW = W - left - right, plotH = H - top - bottom;
  const max = Math.max(...cols.map((c) => c.total));
  const ticks = niceTicks(max);
  const yMax = ticks[ticks.length - 1] || 1;
  const band = plotW / cols.length;
  const barW = Math.max(2, Math.min(24, band * 0.7));
  const y = (v) => top + plotH - (v / yMax) * plotH;
  const root = svg('svg', { width: W, height: H, viewBox: `0 0 ${W} ${H}`, role: 'img', 'aria-label': `${t('usage.over_time')}, ${t(`usage.over_time_${bucket}`)}` });
  for (const v of ticks) {
    root.append(svg('line', { x1: left, x2: W - right, y1: y(v), y2: y(v), class: v === 0 ? 'u-axis' : 'u-grid' }));
    const lab = svg('text', { x: left - 6, y: y(v) + 4, 'text-anchor': 'end', class: 'u-tick' });
    lab.textContent = v === 0 ? '0' : formatMeasure(measure, v);
    root.append(lab);
  }
  const every = Math.max(1, Math.ceil(cols.length / Math.floor(plotW / 64)));
  cols.forEach((c, i) => {
    const cx = left + band * i + band / 2;
    if (i % every === 0 || i === cols.length - 1 && (cols.length - 1) % every > every / 2) {
      const lab = svg('text', { x: cx, y: H - 6, 'text-anchor': 'middle', class: 'u-tick' });
      lab.textContent = tickLabel(c.start, bucket);
      root.append(lab);
    }
    // stacked segments from the baseline, a 2px surface gap between them, the top one rounded
    let acc = 0;
    const present = groups.filter((g) => c.values[g] > 0);
    present.forEach((g, j) => {
      const v = c.values[g];
      const y0 = y(acc), y1 = y(acc + v);
      acc += v;
      const h = Math.max(0, y0 - y1 - (j > 0 ? 2 : 0));
      if (h <= 0.3) return;
      const isTop = j === present.length - 1;
      const x = cx - barW / 2;
      const r = isTop ? Math.min(4, barW / 2, h) : 0;
      const yy = y1;
      const d = r
        ? `M${x},${yy + h} V${yy + r} Q${x},${yy} ${x + r},${yy} H${x + barW - r} Q${x + barW},${yy} ${x + barW},${yy + r} V${yy + h} Z`
        : `M${x},${yy} H${x + barW} V${yy + h} H${x} Z`;
      root.append(svg('path', { d, fill: colors[g], class: 'u-bar' }));
    });
    // the hit target: the whole band, full height; hover and keyboard focus show every group at that column
    const hit = svg('rect', { x: left + band * i, y: top, width: band, height: plotH, class: 'u-hit', tabindex: '0',
      'aria-label': `${tipTitle(c.start, bucket)}: ${formatMeasure(measure, c.total)}` });
    const show = () => showTip(tip, chart, c, groups, colors, bucket, measure, cx, root, hit);
    hit.addEventListener('pointerenter', show);
    hit.addEventListener('focus', show);
    hit.addEventListener('pointerleave', () => hideTip(tip, hit));
    hit.addEventListener('blur', () => hideTip(tip, hit));
    root.append(hit);
  });
  chart.append(root);
}

function showTip(tip, chart, c, groups, colors, bucket, measure, cx, root, hit) {
  root.querySelectorAll('.u-hit.on').forEach((n) => n.classList.remove('on'));
  hit.classList.add('on');
  const rows = groups.filter((g) => c.values[g] > 0).map((g) => el('div', { class: 'u-tip-row' },
    el('i', { class: 'key', style: { background: colors[g] } }), el('b', { text: formatMeasure(measure, c.values[g]) }), el('span', { text: groupLabel(g) })));
  tip.replaceChildren(el('div', { class: 'u-tip-title', text: tipTitle(c.start, bucket) }),
    el('div', { class: 'u-tip-row total' }, el('b', { text: formatMeasure(measure, c.total) }), el('span', { text: t('usage.tip_total') })), ...rows);
  tip.hidden = false;
  const cw = chart.clientWidth;
  const tw = tip.offsetWidth;
  tip.style.left = `${Math.min(Math.max(0, cx - tw / 2), Math.max(0, cw - tw))}px`;
}

function hideTip(tip, hit) {
  hit.classList.remove('on');
  tip.hidden = true;
}

function renderShare(totals, groups, colors) {
  const { measure } = view.prefs;
  const v = measureOf(measure);
  const drawn = new Set(groups);
  const parts = groups.map((g) => (g === OTHER
    ? { key: OTHER, value: totals.filter((x) => !drawn.has(x.key)).reduce((a, x) => a + v(x), 0) }
    : { key: g, value: v(totals.find((x) => x.key === g)), group: totals.find((x) => x.key === g) }));
  const sum = parts.reduce((a, p) => a + p.value, 0);
  const head = el('div', { class: 'u-card-head' }, el('h2', { text: t('usage.share') }), el('span', { class: 'u-hint', text: t(`usage.by_${view.prefs.by}`) }));
  if (!(sum > 0)) { $('u-share').replaceChildren(head, el('div', { class: 'u-empty', text: t('usage.none') })); return; }
  // the whole at a glance: one segmented bar; the list below gives each part's name, amount and share
  const bar = el('div', { class: 'u-seg thin', role: 'img', 'aria-label': parts.map((p) => `${groupLabel(p.key)} ${formatShare(p.value, sum)}`).join(', ') });
  const list = el('div', { class: 'u-meters' });
  const top = Math.max(...parts.map((p) => p.value)) || 1;
  for (const p of parts) {
    if (p.value > 0) bar.append(el('span', { style: { flexGrow: String(p.value / sum), background: colors[p.key] }, title: groupLabel(p.key) }));
    list.append(el('div', { class: 'u-meter' },
      el('i', { class: 'sw', style: { background: colors[p.key] } }),
      el('span', { class: 'u-name', text: groupLabel(p.key), title: groupLabel(p.key) }),
      el('span', { class: 'u-meter-track', 'aria-hidden': 'true' }, el('span', { style: { width: `${Math.max(1, (p.value / top) * 100)}%`, background: colors[p.key] } })),
      el('b', { class: 'u-num', text: measure === 'cost' && p.group ? formatCost(p.group) : formatMeasure(measure, p.value) }),
      el('span', { class: 'u-num u-pct', text: formatShare(p.value, sum) })));
  }
  $('u-share').replaceChildren(head, bar, list);
}

// The cache hit rate over time: one line on a 0-100% axis, a gap where there was no prompt; hover or focus a bucket for its rate.
function renderCacheHit(data) {
  const box = $('u-hitrate');
  const { bucket, points } = cacheHitPoints(data.timeline, { since: view.prefs.since, nowMs: view.nowMs || Date.now() });
  const head = el('div', { class: 'u-card-head' }, el('h2', { text: t('usage.hit_over_time') }), el('span', { class: 'u-hint', text: t(`usage.over_time_${bucket}`) }));
  if (!points.some((p) => p.hit !== null)) { box.replaceChildren(head, el('div', { class: 'u-empty', text: t('usage.no_time') })); return; }
  const chart = el('div', { class: 'u-chart' });
  const tip = el('div', { class: 'u-tip', role: 'status', hidden: '' });
  box.replaceChildren(head, chart, tip, el('p', { class: 'u-hint', text: t('usage.hit_note') }));
  const W = Math.max(280, chart.clientWidth || 600);
  const H = 130;
  const left = 44, right = 8, top = 8, bottom = 22;
  const plotW = W - left - right, plotH = H - top - bottom;
  const band = plotW / points.length;
  const x = (i) => left + band * i + band / 2;
  const y = (v) => top + plotH - v * plotH;
  const root = svg('svg', { width: W, height: H, viewBox: `0 0 ${W} ${H}`, role: 'img', 'aria-label': t('usage.hit_over_time') });
  for (const v of [0, 0.5, 1]) {
    root.append(svg('line', { x1: left, x2: W - right, y1: y(v), y2: y(v), class: v === 0 ? 'u-axis' : 'u-grid' }));
    const lab = svg('text', { x: left - 6, y: y(v) + 4, 'text-anchor': 'end', class: 'u-tick' });
    lab.textContent = `${v * 100}%`;
    root.append(lab);
  }
  const every = Math.max(1, Math.ceil(points.length / Math.floor(plotW / 64)));
  let d = '';
  points.forEach((p, i) => {
    if (i % every === 0) {
      const lab = svg('text', { x: x(i), y: H - 6, 'text-anchor': 'middle', class: 'u-tick' });
      lab.textContent = tickLabel(p.start, bucket);
      root.append(lab);
    }
    if (p.hit === null) { d += ' '; return; }
    d += `${d === '' || d.endsWith(' ') ? 'M' : 'L'}${x(i).toFixed(1)},${y(p.hit).toFixed(1)}`;
  });
  root.append(svg('path', { d: d.trim(), class: 'u-line' }));
  const marker = svg('circle', { r: 4, class: 'u-dot', visibility: 'hidden' });
  const cross = svg('line', { y1: top, y2: top + plotH, class: 'u-cross', visibility: 'hidden' });
  root.append(cross, marker);
  points.forEach((p, i) => {
    const hit = svg('rect', { x: left + band * i, y: top, width: band, height: plotH, class: 'u-hit', tabindex: '0',
      'aria-label': `${tipTitle(p.start, bucket)}: ${formatPct(p.hit)}` });
    const show = () => {
      cross.setAttribute('x1', x(i)); cross.setAttribute('x2', x(i)); cross.setAttribute('visibility', 'visible');
      if (p.hit !== null) { marker.setAttribute('cx', x(i)); marker.setAttribute('cy', y(p.hit)); marker.setAttribute('visibility', 'visible'); }
      else marker.setAttribute('visibility', 'hidden');
      tip.replaceChildren(el('div', { class: 'u-tip-title', text: tipTitle(p.start, bucket) }),
        el('div', { class: 'u-tip-row total' }, el('b', { text: formatPct(p.hit) }), el('span', { text: t('usage.kpi_cache_hit') })),
        el('div', { class: 'u-tip-row' }, el('b', { text: formatTokens(p.prompt) }), el('span', { text: t('usage.hit_prompt') })));
      tip.hidden = false;
      tip.style.top = '40px';
      tip.style.left = `${Math.min(Math.max(0, x(i) - tip.offsetWidth / 2), Math.max(0, chart.clientWidth - tip.offsetWidth))}px`;
    };
    const hide = () => { cross.setAttribute('visibility', 'hidden'); marker.setAttribute('visibility', 'hidden'); tip.hidden = true; };
    hit.addEventListener('pointerenter', show);
    hit.addEventListener('focus', show);
    hit.addEventListener('pointerleave', hide);
    hit.addEventListener('blur', hide);
    root.append(hit);
  });
  chart.append(root);
}

function renderDetails(data) {
  const by = data.by;
  const { measure } = view.prefs;
  const v = measureOf(measure);
  const rows = [...(data.rows || [])].sort((a, b) => v(b) - v(a) || (b.total_tokens || 0) - (a.total_tokens || 0));
  const head = el('tr', {}, ['name', 'input', 'output', 'cache_read', 'cache_write', 'cache_hit', 'sessions', 'last', 'total', 'cost']
    .map((c) => el('th', { class: c === 'name' ? null : 'num', text: t(`usage.col_${c}`) })));
  const body = rows.map((r) => {
    const tk = r.tokens || {};
    const sub = [by === 'worktree' ? r.agent : null, by === 'worktree' ? r.branch : null, by !== 'model' ? (r.models || []).join(', ') : null]
      .filter(Boolean).join(' · ');
    return el('tr', { title: r.path || '' },
      el('td', { class: 'name' }, el('div', { class: 'u-name', text: rowKey(r, by) || '?' }), sub ? el('div', { class: 'u-sub', text: sub }) : null),
      el('td', { class: 'num', 'data-col': t('usage.col_input'), text: formatTokens(tk.input) }),
      el('td', { class: 'num', 'data-col': t('usage.col_output'), text: formatTokens(tk.output) }),
      el('td', { class: 'num', 'data-col': t('usage.col_cache_read'), text: formatTokens(tk.cache_read) }),
      el('td', { class: 'num', 'data-col': t('usage.col_cache_write'), text: formatTokens(tk.cache_write) }),
      el('td', { class: 'num', 'data-col': t('usage.col_cache_hit'), text: formatPct(cacheHit(tk)) }),
      el('td', { class: 'num', 'data-col': t('usage.col_sessions'), text: String(r.sessions || 0) }),
      el('td', { class: 'num', 'data-col': t('usage.col_last'), text: r.last ? relativeTime(Date.parse(r.last) / 1000) : '—' }),
      el('td', { class: 'num strong', 'data-col': t('usage.col_total'), text: formatTokens(r.total_tokens) }),
      el('td', { class: 'num', 'data-col': t('usage.col_cost'), text: formatCost(r) }));
  });
  $('u-details').replaceChildren(el('h2', { text: t('usage.details') }),
    el('table', { class: 'u-table' }, el('thead', {}, head), el('tbody', {}, body)));
}

function render() {
  renderFilters();
  document.body.classList.toggle('u-busy', view.loading && Boolean(view.data));
  const main = $('u-main');
  const status = $('u-status');
  const data = view.data;
  if (!data) {
    main.hidden = true;
    if (view.error) {
      status.replaceChildren(el('span', { class: 'u-error', text: t('usage.error', { error: view.error }) }), ' ',
        el('button', { type: 'button', class: 'u-btn', text: t('usage.retry'), onclick: () => load() }));
    } else status.textContent = t('usage.loading');
    return;
  }
  if (data.available === false) { main.hidden = true; status.textContent = t('usage.unavailable'); return; }
  status.textContent = view.error ? t('usage.error', { error: view.error }) : t('usage.updated', { time: new Date(view.nowMs).toLocaleTimeString() });
  main.hidden = false;
  const total = data.total || { tokens: {}, total_tokens: 0, cost: 0, sessions: 0 };
  $('u-note').textContent = t('usage.note', { date: data.prices_as_of || '—' });
  renderKpis(total);
  if (!(data.rows || []).length) {
    for (const id of ['u-time', 'u-share', 'u-hitrate', 'u-details']) $(id).replaceChildren();
    $('u-time').append(el('div', { class: 'u-empty', text: t('usage.none') }));
    return;
  }
  const byKind = view.prefs.by === 'kind';
  const totals = groupTotals(data.rows, byKind ? 'kind' : data.by, view.prefs.measure, total);
  const groups = chartGroups(totals);
  const colors = byKind ? kindColors('kind') : assignColors(groups, view.colorMemo);
  savePrefs();
  renderTimeline(data, groups, colors);
  renderShare(totals, groups, colors);
  renderCacheHit(data);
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
