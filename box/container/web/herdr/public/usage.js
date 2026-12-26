// The usage page (/usage, usage.html; the Studio's Usage panel shows it with ?embed=1): what the agents of the box spent, from
// GET /api/usage (`swarmbox-usage --json --timeline --timeline-by agent`, docs/usage.md), for a period of whole local days (24 hours:
// the hours) against the same days of the week (or month) before.
//
// Two readings of the same report. Dollars: how much, at what pace, how well the cache did and in how many sessions; each day per
// agent beside the same day before; per agent and per model; where (the worktrees); the hours of the day; what the cost is made of.
// Tokens, in the vendors' own words: input (cache read + cache write + input without cache) and output; how much of the input came
// from the cache (cache hit); each day's input by kind and output per agent; per agent; where. A worktree opens its own page: its
// sessions, the most first. An agent picked in "Per agent" filters the rest. The dollars are what the tokens would cost at the vendors'
// list prices: an estimate, not a bill. Plain SVG and DOM, no library; every name from the report goes in with textContent.

import { copyText, el } from './app/dom.js';
import { applyI18n, t, relativeTime, locale } from './app/i18n.js';
import { THEMES, DEFAULT_THEME } from './app/themes.js';
import { initPageBox, pageRead } from './app/page-box.js';

export const PERIODS = ['24h', '7d', '30d', ''];
export const MEASURES = ['cost', 'tokens'];
export const KINDS = ['input', 'output', 'cache_read', 'cache_write'];
// Categorical slots: the dark steps of the dataviz reference palette in its fixed order (it passes the adjacent-pair checks on the
// Studio's surface). An agent takes the slot of its place in the registry, so its color stays when a filter or a period changes.
export const SLOTS = ['#338ced', '#e76624', '#00a888', '#d28e05', '#e24d8b', '#0aac23', '#9887ef', '#eb6263'];
// The kinds of token: the cache in two greens (read, write), input without cache gray, output the accent of the Studio's theme (a CSS
// variable: every place that paints a kind sets it as a style, never as an SVG attribute).
export const KIND_COLORS = { cache_read: '#00a888', cache_write: '#8fd6c8', input: '#9399b2', output: 'var(--accent)', web_search: '#f9e2af' };
const OTHER_COLOR = '#6c7086';
const WORKTREES_SHOWN = 8;
const SESSIONS_SHOWN = 10;
const PREFS_KEY = 'swarmbox-usage-prefs';
const REFRESH_MS = 60000;
const HOUR = 3600e3;
const DAY = 24 * HOUR;
const PERIOD_DAYS = { '7d': 7, '30d': 30 };
const THEME_KEY = 'swarmbox-herdr-theme';   // where the Studio keeps its theme in this browser (app/themes.js)

// ---- numbers -------------------------------------------------------------------------------------------------------------

const nf = (digits) => new Intl.NumberFormat(locale(), { minimumFractionDigits: digits, maximumFractionDigits: digits });

// Three significant digits at most: 2.41B, 51.2M, 517k, 312.
export function formatTokens(n) {
  const v = Number(n) || 0;
  for (const [unit, size] of [['B', 1e9], ['M', 1e6], ['k', 1e3]]) {
    if (v >= size * 0.9995) {
      const x = v / size;
      return `${nf(x >= 99.95 ? 0 : x >= 9.995 ? 1 : 2).format(x)}${unit}`;
    }
  }
  return String(Math.round(v));
}

export function formatDollars(v) {
  const n = Number(v) || 0;
  if (n >= 100) return `$${nf(0).format(Math.round(n))}`;
  if (n > 0 && n < 0.01) return `<$${nf(2).format(0.01)}`;
  return `$${nf(2).format(n)}`;
}

// The cost of a row or of a total: '—' when nothing of it has a price, a '+' when some of its tokens have none.
export function formatCost(row) {
  const r = row || {};
  if (!r.cost && r.unpriced_tokens) return '—';
  return formatDollars(r.cost) + (r.unpriced_tokens ? '+' : '');
}

export const formatPct = (share, digits = 0) => (share === null || share === undefined ? '—' : `${nf(digits).format(share * 100)}%`);

export const measureOf = (measure) => (measure === 'cost' ? (r) => r.cost || 0 : (r) => r.total_tokens || 0);
export const formatMeasure = (measure, v) => (measure === 'cost' ? formatDollars(v) : formatTokens(v));
// On a chart's axis and over its columns: whole dollars from $10 (and a whole tick), tokens without trailing zeros (1.5B).
export function formatShort(measure, v) {
  if (measure === 'cost') return v >= 10 || (v >= 1 && Number.isInteger(v)) ? `$${nf(0).format(Math.round(v))}` : formatDollars(v);
  return formatTokens(v).replace(/([.,]\d*?)0+(?=[A-Za-z]*$)/, '$1').replace(/[.,](?=[A-Za-z]*$)/, '');
}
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

// A change of a share (the cache hit), in percentage points.
export function formatPoints(now, before) {
  if (now === null || before === null || now === undefined || before === undefined) return '';
  const pp = (now - before) * 100;
  return Math.abs(pp) < 0.05 ? '=' : `${pp > 0 ? '▲' : '▼'} ${nf(1).format(Math.abs(pp))} pp`;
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
  a.messages += r.messages || 0;
  a.cache_saved += r.cache_saved || 0;
  for (const k of KINDS) a.tokens[k] += (r.tokens || {})[k] || 0;
  for (const [k, v] of Object.entries(r.cost_kinds || {})) a.cost_kinds[k] = (a.cost_kinds[k] || 0) + v;
  for (const m of r.models || []) if (!a.models.includes(m)) a.models.push(m);
  return a;
};
const empty = (extra) => ({ cost: 0, total_tokens: 0, unpriced_tokens: 0, sessions: 0, messages: 0, cache_saved: 0, models: [],
  tokens: { input: 0, output: 0, cache_read: 0, cache_write: 0 }, cost_kinds: {}, ...extra });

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

// The period before, of one agent or all: its cost, tokens per kind and cache hit, from the report's previous timeline (an agent)
// or its previous total (all). null with nothing to compare with.
export function previousOf(data, agent = '') {
  if (!data || !data.previous) return null;
  if (!agent) return { cost: data.previous.cost || 0, total_tokens: data.previous.total_tokens || 0, tokens: { ...empty().tokens, ...(data.previous.tokens || {}) } };
  const out = empty();
  for (const p of data.previous_timeline || []) {
    out.cost += (p.cost || {})[agent] || 0;
    out.total_tokens += (p.tokens || {})[agent] || 0;
    for (const k of KINDS) out.tokens[k] += ((p.group_kinds || {})[agent] || {})[k] || 0;
  }
  return out;
}

// Input in the vendors' sense: everything the model read, from the cache or not.
export const inputOf = (tokens) => ((tokens || {}).input || 0) + ((tokens || {}).cache_read || 0) + ((tokens || {}).cache_write || 0);

// The share of the input read from the cache: cache reads / input; null with no input.
export function cacheHit(tokens) {
  const n = inputOf(tokens);
  return n > 0 ? ((tokens || {}).cache_read || 0) / n : null;
}

// Each agent's color: the slot of its place in the registry's order (agent_info), then of its first appearance for one the
// registry no longer has; past the slots, the neutral gray.
export function agentColors(info, agents) {
  const order = [...Object.keys(info || {})];
  for (const a of agents || []) if (!order.includes(a)) order.push(a);
  return Object.fromEntries(order.map((a, i) => [a, SLOTS[i] || OTHER_COLOR]));
}

export const agentLabel = (info, id) => ((info || {})[id] && info[id].label) || id || '?';

// The local midnight `back` days before the day of nowMs, with its offset: 2026-11-28T00:00:00-03:00.
export function localMidnightIso(nowMs, back) {
  const d = new Date(nowMs);
  d.setHours(0, 0, 0, 0);
  d.setDate(d.getDate() - back);
  const off = -d.getTimezoneOffset();
  const pad = (n) => String(Math.trunc(Math.abs(n))).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T00:00:00${off >= 0 ? '+' : '-'}${pad(off / 60)}:${pad(off % 60)}`;
}

// The query of a period: 7 and 30 days are whole local days (today the last), against the same days before; 24 hours the hours.
export function periodQuery(since, nowMs) {
  const days = PERIOD_DAYS[since];
  if (days) return { since: localMidnightIso(nowMs, days - 1), days: String(days) };
  return since ? { since } : {};
}

// The bucket size of a period: hours for 24h, days up to 90 days of data, weeks beyond.
export function bucketFor(since, firstMs, nowMs) {
  if (since === '24h') return 'hour';
  if (PERIOD_DAYS[since]) return 'day';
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

// The columns of a chart: every bucket from startMs to nowMs, empty ones too, each with the values of the keys drawn. timeline: the
// report's hourly points (UTC hours); valuesOf(point): {key: n} of one point (the keys not in `keys` are left out: a filter).
export function buildColumns(timeline, { startMs, nowMs, bucket, keys, valuesOf }) {
  const cols = [];
  const at = new Map();
  for (let ms = bucketStart(startMs, bucket); ms <= nowMs; ms = nextBucket(ms, bucket)) {
    const c = { start: ms, values: Object.fromEntries(keys.map((g) => [g, 0])), total: 0, points: [] };
    cols.push(c);
    at.set(ms, c);
  }
  const drawn = new Set(keys);
  for (const p of timeline || []) {
    const ms = Date.parse(p.t);
    const c = Number.isFinite(ms) ? at.get(bucketStart(ms, bucket)) : null;
    if (!c) continue;
    c.points.push(p);
    for (const [k, v] of Object.entries(valuesOf(p) || {})) {
      if (!drawn.has(k)) continue;
      c.values[k] += v;
      c.total += v;
    }
  }
  return cols;
}

// What a point holds per agent, in a measure: dollars, every token, or one kind of token.
export const agentValues = (measure, kind = '') => (p) => (measure === 'cost' ? p.cost
  : kind ? Object.fromEntries(Object.entries(p.group_kinds || {}).map(([g, k]) => [g, k[kind] || 0])) : p.tokens);

// The input of a point by kind (of one agent, or all).
export const inputValues = (agent = '') => (p) => {
  const k = agent ? (p.group_kinds || {})[agent] || {} : (p.kinds || {}).tokens || {};
  return { cache_read: k.cache_read || 0, cache_write: k.cache_write || 0, input: k.input || 0 };
};

// The measure of each local hour of the day over the timeline (of one agent, or all): 24 numbers.
export function hoursOfDay(timeline, measure, agent = '') {
  const out = Array(24).fill(0);
  for (const p of timeline || []) {
    const ms = Date.parse(p.t);
    if (!Number.isFinite(ms)) continue;
    const vals = measure === 'cost' ? p.cost || {} : p.tokens || {};
    const v = agent ? vals[agent] || 0 : Object.values(vals).reduce((a, b) => a + b, 0);
    out[new Date(ms).getHours()] += v;
  }
  return out;
}

// The two hours in a row with the most: [first hour, their sum]; null with nothing.
export function busiestHours(hours) {
  let best = null;
  for (let h = 0; h < 24; h++) {
    const v = hours[h] + hours[(h + 1) % 24];
    if (v > 0 && (!best || v > best[1])) best = [h, v];
  }
  return best;
}

// The measure the page shows: the one picked, else dollars when anything has a price, else tokens.
export function measureFor(pref, total) {
  if (MEASURES.includes(pref)) return pref;
  return total && total.cost > 0 ? 'cost' : 'tokens';
}

// The choice an arrow key (or Home, End) moves to in a group of radios, round at the ends; null for any other key.
export function stepChoice(values, current, key) {
  const n = values.length;
  const i = Math.max(0, values.indexOf(current));
  const j = key === 'ArrowRight' || key === 'ArrowDown' ? (i + 1) % n
    : key === 'ArrowLeft' || key === 'ArrowUp' ? (i + n - 1) % n
      : key === 'Home' ? 0 : key === 'End' ? n - 1 : -1;
  return j < 0 ? null : values[j];
}

// What the page says when a period has no usage: the agents it read (the report's `agents`, by their labels), the next wider period
// when there is one (24 hours and 7 days: 30 days; 30 days: all), and the same report in a terminal of the box.
export function emptyHint(data, since) {
  const info = (data && data.agent_info) || {};
  const agents = ((data && data.agents) || []).map((a) => agentLabel(info, a));
  const wider = since === '24h' || since === '7d' ? '30d' : since === '30d' ? '' : null;
  return { agents, wider, cli: `swarmbox-usage${since ? ` --since ${since}` : ''}` };
}

// "5:12 PM" or "17:12": the hour as the language of the page writes it, without a leading zero
export function clockTime(ms) {
  return new Date(ms).toLocaleTimeString(locale(), { hour: 'numeric', minute: '2-digit' });
}

// The CSS variables of a theme of the Studio (app/themes.js; an unknown name: the default), and its key
export function themeOf(name) {
  const key = THEMES[name] ? name : DEFAULT_THEME;
  return { key, css: THEMES[key].css };
}

// ---- the page ------------------------------------------------------------------------------------------------------------

const $ = (id) => document.getElementById(id);
const SVG_NS = 'http://www.w3.org/2000/svg';

// replaceChildren with the empty parts left out: the DOM's own takes a null as the text "null" (the old panel's "null" in its chart)
function put(node, ...kids) {
  node.replaceChildren(...kids.flat().filter((c) => c !== null && c !== undefined && c !== ''));
}

function svg(tag, attrs, text) {
  const n = document.createElementNS(SVG_NS, tag);
  for (const [k, v] of Object.entries(attrs || {})) if (v !== null && v !== undefined) n.setAttribute(k, v);
  if (text !== undefined) n.textContent = text;
  return n;
}

const swatch = (color, cls = 'sw') => el('i', { class: cls, style: { background: color } });

// The Studio's theme on this page: its variables on the root (the colors of the page, its charts and its skeleton follow), the bar color
function applyTheme(name) {
  const { key, css } = themeOf(name);
  const root = document.documentElement;
  for (const [k, v] of Object.entries(css)) root.style.setProperty(k, v);
  root.dataset.theme = key;
  root.dataset.colorScheme = css['color-scheme'] || 'dark';
  const meta = document.querySelector('meta[name="theme-color"]');
  if (meta) meta.setAttribute('content', css['--bg']);
}

// One polite announcement per real change (the visible status line is not a live region: it is rewritten on every poll and resize)
let announced = '';
function announce(text) {
  if (!text || text === announced) return;
  announced = text;
  const live = $('u-live');
  if (live) live.textContent = text;
}

// prefs.measure '' = automatic (measureFor); agent '' = every agent; detail: the worktree open ('' = the overview)
const view = { data: null, error: '', loading: false, prefs: { since: '7d', measure: '' }, agent: '', all: false, filter: '', nowMs: 0, seen: '',
  detail: { path: '', data: null, error: '', loading: false, all: false } };
let asked = '';
let askedDetail = '';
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

// background: a timer's read (app/background.js)
async function fetchReport(extra, { background = false } = {}) {
  const q = new URLSearchParams({ ...periodQuery(view.prefs.since, Date.now()), ...extra });
  const opts = { cache: 'no-store' };
  const r = await pageRead(`/api/usage?${q}`, opts, { background, limit: 50000 });   // a long ledger takes its time
  const data = await r.json().catch(() => null);
  if (!r.ok) throw new Error((data && (data.message || data.error)) || `HTTP ${r.status}`);
  return data;
}

// { background: true }: the minute's poll, a background request (app/background.js); its failure (a host that answers 503 while the
// box sleeps) keeps what shows and says nothing, and the next minute tries again
async function load({ background = false } = {}) {
  const key = `${view.prefs.since}`;
  asked = key;
  view.loading = true;
  render();
  try {
    const data = await fetchReport({ by: 'worktree' }, { background });
    if (asked !== key) return;          // a newer choice is on its way
    // a poll that brings new numbers for the same period says so once; the first answer and an unchanged one say nothing
    const seen = `${key}\n${JSON.stringify(data.total || null)}`;
    if (view.seen && view.seen !== seen && view.seen.startsWith(`${key}\n`)) announce(t('usage.updated', { time: clockTime(Date.now()) }));
    view.seen = seen;
    view.data = data;
    view.error = '';
  } catch (err) {
    if (asked !== key) return;
    if (background && view.data) {
      view.loading = false;
      render();
      schedule();
      return;
    }
    view.error = err.message || String(err);
    announce(t('usage.error', { error: view.error }));
  }
  view.loading = false;
  view.nowMs = Date.now();
  if (view.detail.path) await loadDetail({ background }); else render();
  schedule();
}

// the next poll: a minute on, and only while the page shows (a hidden page reads again when it shows, if its numbers are old)
function schedule() {
  clearTimeout(timer);
  timer = setTimeout(() => { if (!document.hidden) load({ background: true }); }, REFRESH_MS);
}

async function loadDetail({ background = false } = {}) {
  const d = view.detail;
  const key = `${view.prefs.since}\n${d.path}`;
  askedDetail = key;
  d.loading = true;
  render();
  try {
    const data = await fetchReport({ by: 'session', worktree: d.path }, { background });
    if (askedDetail !== key) return;
    d.data = data;
    d.error = '';
  } catch (err) {
    if (askedDetail !== key) return;
    if (!background || !d.data) d.error = err.message || String(err);
  }
  d.loading = false;
  render();
}

function openFromHash() {
  const m = /^#wt=(.+)$/.exec(location.hash);
  let path = '';
  try { path = m ? decodeURIComponent(m[1]) : ''; } catch (_) {}
  if (path === view.detail.path) return;
  view.detail = { path, data: null, error: '', loading: false, all: false };
  if (path) loadDetail(); else render();
  window.scrollTo(0, 0);
}

// A group of radios (the period, dollars or tokens): one tab stop, on the one checked; the arrows, Home and End move and pick at once.
function choice(values, current, label, key, onPick) {
  const pick = (v) => { if (v !== current) onPick(v); };
  return el('div', { class: 'u-choice', role: 'radiogroup', 'aria-label': label, 'data-group': key,
    onkeydown: (e) => {
      const v = stepChoice(values, current, e.key);
      if (v === null) return;
      e.preventDefault();
      pick(v);
    } },
  values.map((v) => el('button', {
    type: 'button',
    role: 'radio',
    class: v === current ? 'on' : null,
    'aria-checked': v === current ? 'true' : 'false',
    tabindex: v === current ? '0' : '-1',
    // i18n-keys: measure_cost measure_tokens since_24h since_7d since_30d since_all
    text: t(`usage.${key}_${v || 'all'}`),
    onclick: () => pick(v),
  })));
}

function pickPeriod(v) {
  view.prefs.since = v;
  view.all = false;
  savePrefs();
  load();
}

function pickMeasure(v) {
  view.prefs.measure = v;
  savePrefs();
  render();
}

// Drawn again on every render (a pick, a poll, a resize): a group that had the focus gives it to its checked radio again.
function renderFilters(measure) {
  const p = view.prefs;
  const box = $('u-filters');
  const had = box.contains(document.activeElement) ? document.activeElement.closest('[data-group]') : null;
  const group = had ? had.dataset.group : '';
  put(box,
    choice(PERIODS, p.since, t('usage.period'), 'since', pickPeriod),
    view.data ? choice(MEASURES, measure, t('usage.measure'), 'measure', pickMeasure) : null);
  if (group) {
    const n = box.querySelector(`[data-group="${group}"] [aria-checked="true"]`);
    if (n) n.focus({ preventScroll: true });
  }
}

// ---- pieces ---------------------------------------------------------------------------------------------------------------

function card(label, value, sub, extra) {
  return el('div', { class: 'u-stat' }, el('div', { class: 'u-stat-label', text: label }),
    el('div', { class: 'u-stat-row' }, el('div', { class: 'u-stat-value', text: value }), extra || null),
    sub ? el('div', { class: 'u-stat-sub' }, sub) : null);
}

// A change, colored by what it means: `good` when the change is the good direction (up for the cache hit, down for spend).
function changeNode(text, c, goodWhenUp) {
  if (!text) return null;
  const tone = c === null || c === undefined || text === '=' ? '' : (c > 0) === goodWhenUp ? 'good' : goodWhenUp === null ? '' : 'bad';
  return el('b', { class: `u-change ${tone}`, text });
}

function section(title, aside, ...body) {
  return el('section', { class: 'u-card' },
    el('div', { class: 'u-card-head' }, el('h2', { text: title }), aside ? el('span', { class: 'u-aside' }, aside) : null), ...body);
}

function sparkline(values) {
  const max = Math.max(...values, 0);
  if (!(max > 0) || values.length < 2) return null;
  const pts = values.map((v, i) => `${(2 + (i * 80) / (values.length - 1)).toFixed(1)},${(26 - (v / max) * 24).toFixed(1)}`).join(' ');
  const root = svg('svg', { width: 84, height: 28, viewBox: '0 0 84 28', 'aria-hidden': 'true', class: 'u-spark' });
  root.append(svg('polyline', { points: pts }));
  return root;
}

function tickLabel(ms, bucket) {
  const d = new Date(ms);
  if (bucket === 'hour') return d.toLocaleTimeString(locale(), { hour: '2-digit', minute: '2-digit' });
  if (bucket === 'day') return d.toLocaleDateString(locale(), { weekday: 'short', day: 'numeric' }).replace(/\.,?/g, '');
  return d.toLocaleDateString(locale(), { day: 'numeric', month: 'short' }).replace(/\./g, '');
}

function dateLabel(ms, bucket) {
  const d = new Date(ms);
  if (bucket === 'hour') return d.toLocaleString(locale(), { weekday: 'short', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' });
  if (bucket === 'week') return `${d.toLocaleDateString(locale(), { day: 'numeric', month: 'short' })} – ${new Date(nextBucket(ms, bucket) - DAY).toLocaleDateString(locale(), { day: 'numeric', month: 'short' })}`;
  return d.toLocaleDateString(locale(), { weekday: 'short', day: 'numeric', month: 'short' });
}

// A column chart: one column per bucket, stacked per key in `keys` order from the baseline (2px gaps, the top one rounded), on one
// axis. ghost: the totals of the same buckets before, drawn as an outline behind; avg: a dotted line; top(c, i): a label over a
// column; tip(c, i): the rows of its tooltip. Hover or focus a column for the tooltip.
function columnChart({ cols, keys, color, fmt, bucket, label, ghost = null, avg = null, top = null, topClass = null, tip, height = 200, minSeg = 0 }) {
  const chart = el('div', { class: 'u-chart' });
  const box = el('div', { class: 'u-chart-wrap' }, chart);
  const tipBox = el('div', { class: 'u-tip', role: 'status', hidden: '' });
  box.append(tipBox);
  const busiest = cols.reduce((a, c) => (c.total > a.total ? c : a), cols[0] || { total: 0 });
  const summary = busiest.total > 0 ? t('usage.chart_alt', { title: label, total: fmt(cols.reduce((a, c) => a + c.total, 0)),
    peak: fmt(busiest.total), when: dateLabel(busiest.start, bucket) }) : label;
  requestAnimationFrame(() => draw());
  const draw = () => {
    const W = Math.max(240, chart.clientWidth || 600);
    const H = W < 420 ? Math.min(height, 160) : height;
    const left = 40, right = 2, topPad = top || cols.length <= 12 ? 16 : 6, bottom = 20;
    const plotW = W - left - right, plotH = H - topPad - bottom;
    const max = Math.max(...cols.map((c) => c.total), ...(ghost || []), 0);
    const ticks = niceTicks(max, 3);
    const yMax = ticks[ticks.length - 1] || 1;
    const band = plotW / cols.length;
    const barW = Math.max(2, Math.min(44, band * 0.62));
    const y = (v) => topPad + plotH - (v / yMax) * plotH;
    // the chart is named with its totals and its busiest column; its marks are hidden from assistive tech, each column (a focusable
    // hit area with its own name) is not
    const root = svg('svg', { width: W, height: H, viewBox: `0 0 ${W} ${H}`, role: 'group', 'aria-label': summary });
    const marks = svg('g', { 'aria-hidden': 'true' });
    root.append(marks);
    for (const v of ticks) {
      marks.append(svg('line', { x1: left, x2: W - right, y1: y(v), y2: y(v), class: v === 0 ? 'u-axis' : 'u-grid' }));
      marks.append(svg('text', { x: left - 6, y: y(v) + 4, 'text-anchor': 'end', class: 'u-tick' }, v === 0 ? '0' : fmt(v)));
    }
    // the average: a dotted line, named in the card's head
    if (avg) marks.append(svg('line', { x1: left, x2: W - right, y1: y(avg), y2: y(avg), class: 'u-avg' }));
    const every = Math.max(1, Math.ceil(cols.length / Math.max(1, Math.floor(plotW / 56))));
    cols.forEach((c, i) => {
      const cx = left + band * i + band / 2;
      if (i % every === 0) marks.append(svg('text', { x: cx, y: H - 4, 'text-anchor': 'middle', class: 'u-tick' }, tickLabel(c.start, bucket)));
      if (ghost && ghost[i] > 0) {
        const gw = Math.min(barW + 14, band * 0.9);
        marks.append(svg('rect', { x: cx - gw / 2, y: y(ghost[i]), width: gw, height: Math.max(0, y(0) - y(ghost[i])), rx: 4, class: 'u-ghost' }));
      }
      let acc = y(0);
      const gap = minSeg ? 1 : 2;
      const segs = keys.filter((g) => c.values[g] > 0);
      segs.forEach((g, j) => {
        const raw = y(0) - y(c.values[g]);
        const h = Math.max(minSeg, raw - (j > 0 ? gap : 0));
        if (h <= 0.3) return;
        const y1 = acc - (j > 0 ? gap : 0) - h;
        const x = cx - barW / 2;
        const r = j === segs.length - 1 ? Math.min(4, barW / 2, h) : 0;
        const d = r
          ? `M${x},${y1 + h} V${y1 + r} Q${x},${y1} ${x + r},${y1} H${x + barW - r} Q${x + barW},${y1} ${x + barW},${y1 + r} V${y1 + h} Z`
          : `M${x},${y1} H${x + barW} V${y1 + h} H${x} Z`;
        marks.append(svg('path', { d, style: `fill: ${color(g)}` }));
        acc = y1;
      });
      const lab = top ? top(c, i) : cols.length <= 12 && c.total > 0 ? fmt(c.total) : '';
      if (lab) {
        const yTop = Math.min(acc, ghost && ghost[i] > 0 ? y(ghost[i]) : Infinity);
        marks.append(svg('text', { x: cx, y: yTop - 5, 'text-anchor': 'middle', class: `u-col-label ${topClass ? topClass(c, i) : ''}` }, lab));
      }
      const hit = svg('rect', { x: left + band * i, y: topPad, width: band, height: plotH, class: 'u-hit', tabindex: '0',
        'aria-label': `${dateLabel(c.start, bucket)}: ${fmt(c.total)}` });
      const show = () => {
        root.querySelectorAll('.u-hit.on').forEach((n) => n.classList.remove('on'));
        hit.classList.add('on');
        put(tipBox, el('div', { class: 'u-tip-title', text: dateLabel(c.start, bucket) }), tip(c, i));
        tipBox.hidden = false;
        tipBox.style.left = `${Math.min(Math.max(0, cx - tipBox.offsetWidth / 2), Math.max(0, chart.clientWidth - tipBox.offsetWidth))}px`;
      };
      const hide = () => { hit.classList.remove('on'); tipBox.hidden = true; };
      hit.addEventListener('pointerenter', show);
      hit.addEventListener('focus', show);
      hit.addEventListener('pointerleave', hide);
      hit.addEventListener('blur', hide);
      root.append(hit);
    });
    put(chart, root);
  };
  return box;
}

const tipRow = (color, value, name, cls = '') => el('div', { class: `u-tip-row ${cls}` }, color ? swatch(color) : null,
  el('b', { text: value }), name ? el('span', { text: name }) : null);

function legend(items) {
  return el('div', { class: 'u-legend' }, items.map(([color, name, dashed]) => el('span', {},
    el('i', { class: dashed ? 'sw dashed' : 'sw', style: dashed ? {} : { background: color } }), name)));
}

// A bar of parts: [{ color, value, label }], each at least a sliver.
function partsBar(parts, label) {
  const total = parts.reduce((a, p) => a + p.value, 0) || 1;
  return el('div', { class: 'u-parts', role: 'img', 'aria-label': label },
    parts.filter((p) => p.value > 0).map((p) => el('span', { style: { flexGrow: String(p.value / total), background: p.color } })));
}

// ---- the overview ---------------------------------------------------------------------------------------------------------

function periodContext(data) {
  const nowMs = view.nowMs || Date.now();
  const since = view.prefs.since;
  const startMs = data.since ? Date.parse(data.since)
    : data.ledger && data.ledger.first ? Date.parse(data.ledger.first) : nowMs;
  const firstMs = data.ledger && data.ledger.first ? Date.parse(data.ledger.first) : 0;
  const bucket = bucketFor(since, firstMs, nowMs);
  const shiftMs = PERIOD_DAYS[since] ? PERIOD_DAYS[since] * DAY : since === '24h' ? DAY : 0;
  return { nowMs, since, startMs, bucket, shiftMs, days: Math.max(1 / 24, (nowMs - startMs) / DAY) };
}

// The agents drawn: those of the period, in the registry's order (so a stack never reorders), or the one picked.
function drawnAgents(data, colors) {
  const present = new Set((data.rows || []).map((r) => r.agent));
  return Object.keys(colors).filter((a) => present.has(a) && (!view.agent || a === view.agent));
}

function previousColumns(data, ctx, keys, valuesOf) {
  if (!ctx.shiftMs || !data.previous_timeline) return null;
  return buildColumns(data.previous_timeline, { startMs: ctx.startMs - ctx.shiftMs, nowMs: ctx.nowMs - ctx.shiftMs, bucket: ctx.bucket, keys, valuesOf });
}

function vsText(ctx) {
  return t(`usage.vs_${ctx.since}`);
}

// The cards of dollars: spend, pace, cache, sessions.
function costCards(data, ctx, total, prev, cols) {
  const c = prev ? change(total.cost, prev.cost) : null;
  const perDay = total.cost / ctx.days;
  const hit = cacheHit(total.tokens);
  const wts = worktreeTotals(data.rows, 'cost', view.agent).length;
  const unpriced = !total.cost && total.unpriced_tokens;
  return el('div', { class: 'u-stats' },
    card(t(`usage.spend_${ctx.since || 'all'}`), unpriced ? '—' : formatDollars(total.cost),
      c === null ? (data.ledger && data.ledger.first && !ctx.since ? t('usage.since_date', { date: shortDate(data.ledger.first) }) : null)
        : [changeNode(formatChange(c), c, false), ' ', t('usage.vs_value', { value: formatDollars(prev.cost), when: vsText(ctx) })],
      sparkline(cols.map((x) => x.total))),
    card(t('usage.pace'), unpriced ? '—' : ctx.since === '24h' ? t('usage.per_hour_value', { value: formatDollars(total.cost / 24) })
      : t('usage.per_day_value', { value: formatDollars(perDay) }), unpriced ? null : t('usage.pace_month', { value: formatDollars(perDay * 30) })),
    card(t('usage.cache_hit'), formatPct(hit), total.cache_saved > 0 ? t('usage.saved', { value: formatDollars(total.cache_saved) }) : t('usage.of_input')),
    card(t('usage.sessions_title'), String(total.sessions),
      [total.sessions && total.cost ? t('usage.per_session', { value: formatDollars(total.cost / total.sessions) }) : null,
        t('usage.worktrees_n', { n: wts })].filter(Boolean).join(' · ')));
}

// The cards of tokens: input, cache hit, output.
function tokenCards(ctx, total, prev) {
  const inp = inputOf(total.tokens);
  const pin = prev ? inputOf(prev.tokens) : 0;
  const hit = cacheHit(total.tokens);
  const phit = prev ? cacheHit(prev.tokens) : null;
  const ci = prev ? change(inp, pin) : null;
  const co = prev ? change(total.tokens.output, prev.tokens.output) : null;
  const vs = (cNode, value) => (cNode ? [cNode, ' ', t('usage.vs_value', { value, when: vsText(ctx) })] : null);
  return el('div', { class: 'u-stats three' },
    card(t('usage.kind_input_all'), formatTokens(inp), vs(changeNode(formatChange(ci), ci, null), formatTokens(pin)) || t('usage.input_hint')),
    card(t('usage.cache_hit'), formatPct(hit, 1), phit !== null && hit !== null
      ? [changeNode(formatPoints(hit, phit), hit - phit, true), ' ', t('usage.vs_value', { value: formatPct(phit, 1), when: vsText(ctx) })]
      : t('usage.of_input')),
    card(t('usage.kind_output'), formatTokens(total.tokens.output),
      vs(changeNode(formatChange(co), co, null), formatTokens(prev ? prev.tokens.output : 0)) || t('usage.output_hint')));
}

const shortDate = (iso) => new Date(iso).toLocaleDateString(locale(), { day: 'numeric', month: 'short', year: 'numeric' });

// What a chart without columns says: nothing was used, or (in dollars) what was used has no price, with its tokens one press away.
function noColumns(data, measure) {
  const n = totalOf(data.rows, view.agent).unpriced_tokens;
  if (measure !== 'cost' || !n) return el('div', { class: 'u-empty', text: t('usage.no_time') });
  return el('div', { class: 'u-empty' }, el('div', { text: t('usage.no_time_price', { n: formatTokens(n) }) }),
    el('button', { type: 'button', class: 'u-link', text: t('usage.show_tokens'), onclick: () => pickMeasure('tokens') }));
}

// Per day (hour, week), stacked per agent, the same buckets before as an outline.
function spendChart(data, ctx, colors, measure, agents) {
  const valuesOf = agentValues(measure);
  const cols = buildColumns(data.timeline, { startMs: ctx.startMs, nowMs: ctx.nowMs, bucket: ctx.bucket, keys: agents, valuesOf });
  const prev = previousColumns(data, ctx, agents, valuesOf);
  const fmt = (v) => formatShort(measure, v);
  const sum = cols.reduce((a, c) => a + c.total, 0);
  const peak = cols.reduce((a, c) => (c.total > a.total ? c : a), cols[0] || { total: 0 });
  const avg = cols.length ? sum / cols.length : 0;
  const items = agents.map((a) => [colors[a], agentLabel(data.agent_info, a)]);
  if (prev) items.push(['', t(`usage.ghost_${ctx.since}`), true]);
  const tip = (c, i) => {
    const rows = [tipRow('', fmt(c.total), '', 'total')];
    if (prev && prev[i].total > 0) {
      const ch = change(c.total, prev[i].total);
      rows[0].append(el('span', { class: 'u-tip-vs', text: `${formatChange(ch)} ${t('usage.vs_day', { day: dateLabel(prev[i].start, ctx.bucket) })}` }));
    }
    if (agents.length > 1) for (const g of agents) if (c.values[g] > 0) rows.push(tipRow(colors[g], fmt(c.values[g]), agentLabel(data.agent_info, g)));
    if (!view.agent) {
      const w = {};
      for (const p of c.points) for (const [k, v] of Object.entries(p.worktrees || {})) w[k] = (w[k] || 0) + v[measure === 'cost' ? 1 : 0];
      const most = Object.entries(w).sort((a, b) => b[1] - a[1]).slice(0, 2).map(([k]) => k);
      if (most.length) rows.push(el('div', { class: 'u-tip-more' }, t('usage.most_in'), ' ', most.join(', ')));
    }
    return rows;
  };
  if (!cols.some((c) => c.total > 0)) return { node: section(t(`usage.over_time_${ctx.bucket}`), null, noColumns(data, measure)), cols };
  const head = el('section', { class: 'u-card' },
    el('div', { class: 'u-card-head' }, el('h2', { text: t(`usage.over_time_${ctx.bucket}`) }), agents.length > 1 || prev ? legend(items) : null,
      el('span', { class: 'u-aside', text: t('usage.avg_peak', { avg: fmt(avg), peak: fmt(peak.total) }) })),
    columnChart({ cols, keys: agents, color: (g) => colors[g], fmt, bucket: ctx.bucket, label: t(`usage.over_time_${ctx.bucket}`),
      ghost: prev ? prev.map((c) => c.total) : null, avg: cols.length > 2 ? avg : null, tip, height: 232 }));
  return { node: head, cols };
}

// Per agent: each one's amount, share, models and sessions; a press shows that agent alone (again: all of them).
function agentList(data, measure, colors) {
  const agents = agentTotals(data.rows, measure);
  const v = measureOf(measure);
  const all = agents.reduce((a, x) => a + v(x), 0) || 1;
  const most = v(agents[0] || {}) || 1;
  const pressable = agents.length > 1 || view.agent;
  return section(t('usage.per_agent'), view.agent ? el('button', { type: 'button', class: 'u-link', text: t('usage.agent_all'), onclick: () => pickAgent('') }) : null,
    el('div', { class: 'u-agent-list' }, agents.map((a) => {
      const on = view.agent === a.agent;
      const label = agentLabel(data.agent_info, a.agent);
      const models = a.models.join(', ');
      return el(pressable ? 'button' : 'div', { type: pressable ? 'button' : null, class: `u-agent-row${on ? ' on' : ''}${view.agent && !on ? ' off' : ''}`,
        'aria-pressed': pressable ? String(on) : null, title: pressable ? t(on ? 'usage.agent_all' : 'usage.agent_only', { agent: label }) : null,
        onclick: pressable ? () => pickAgent(on ? '' : a.agent) : null },
      swatch(colors[a.agent]),
      el('span', { class: 'u-agent-name' }, el('b', { text: label }), el('span', { class: 'u-sub', text: [models, t('usage.sessions', { n: a.sessions })].filter(Boolean).join(' · ') })),
      el('b', { class: 'u-num', text: formatValue(measure, a) }),
      el('span', { class: 'u-pct', text: v(a) > 0 ? formatPct(v(a) / all) : '' }),
      el('span', { class: 'u-track', 'aria-hidden': 'true' }, el('span', { style: { width: `${Math.max(0.5, (v(a) / most) * 100)}%`, background: colors[a.agent] } })));
    })));
}

function pickAgent(a) {
  view.agent = a;
  view.all = false;
  render();
}

function priceText(p) {
  if (!p) return t('usage.no_price');
  const n = (x) => (x >= 1 ? nf(x % 1 ? 2 : 0).format(x) : nf(2).format(x));
  return `$${n(p.input)} / $${n(p.output)}`;
}

// Per model: its list price (input / output per million tokens) and amount.
function modelList(data, measure, colors) {
  const v = measureOf(measure);
  const models = (data.models || []).filter((m) => !view.agent || m.agent === view.agent).sort((a, b) => v(b) - v(a) || b.total_tokens - a.total_tokens);
  return section(t('usage.per_model'), null,
    el('div', { class: 'u-model-list' }, models.slice(0, 8).map((m) => el('div', { class: 'u-model-row' },
      el('span', { class: 'u-model-name' }, swatch(colors[m.agent] || OTHER_COLOR, 'sw dot'), el('span', { class: 'mono', text: m.model || '?' })),
      el('span', { class: 'u-sub', text: (m.price_like ? '≈ ' : '') + priceText(m.price), title: m.price_like ? t('usage.price_like', { model: m.price_like }) : null }),
      el('b', { class: 'u-num', text: formatValue(measure, m) })))),
    el('p', { class: 'u-hint', text: t('usage.price_hint') }));
}

// Where: the worktrees, most first; a filter; a row opens the worktree's own page.
function worktreeTable(data, measure, colors) {
  const all = worktreeTotals(data.rows, measure, view.agent);
  const v = measureOf(measure);
  const sum = all.reduce((a, w) => a + v(w), 0) || 1;
  const q = view.filter.trim().toLowerCase();
  const found = q ? all.filter((w) => `${w.worktree} ${w.branch} ${w.path}`.toLowerCase().includes(q)) : all;
  const shown = view.all || q ? found : found.slice(0, WORKTREES_SHOWN);
  const top = v(all[0] || {}) || 1;
  const tokens = measure === 'tokens';
  const share = shown.length < all.length && !q ? t('usage.top_share', { n: shown.length, pct: formatPct(shown.reduce((a, w) => a + v(w), 0) / sum) }) : '';
  const input = el('input', { type: 'search', class: 'u-filter', placeholder: t('usage.filter'), 'aria-label': t('usage.filter_label'), value: view.filter,
    oninput: (e) => {
      view.filter = e.target.value;
      const pos = e.target.selectionStart;
      $('u-where').replaceWith(worktreeTable(data, measure, colors));
      const n = $('u-filter');
      if (n) { n.focus(); n.setSelectionRange(pos, pos); }
    } });
  input.id = 'u-filter';
  const head = el('div', { class: `u-wt-row u-wt-head${tokens ? ' tokens' : ''}` }, el('span', { text: t('usage.col_worktree') }),
    el('span', { class: 'opt', text: t('usage.col_sessions') }), el('span', { class: 'opt', text: t('usage.col_last') }),
    tokens ? el('span', { class: 'opt', text: t('usage.cache_hit') }) : null,
    el('span', { text: tokens ? t('usage.col_tokens') : t('usage.col_spend') }), el('span', { class: 'opt', text: '%' }));
  const rows = shown.map((w) => el('a', { class: `u-wt-row${tokens ? ' tokens' : ''}`, href: `#wt=${encodeURIComponent(w.path || w.worktree)}`, title: w.path || w.worktree },
    el('span', { class: 'u-wt-main' },
      el('span', { class: 'u-wt-name' }, el('span', { class: 'u-dots', 'aria-hidden': 'true' }, w.agents.map((a) => swatch(colors[a], 'sw dot'))),
        el('span', { class: 'u-name', text: w.worktree }), w.branch && w.branch.replace(/\//g, '-') !== w.worktree.split('/').pop() ? el('span', { class: 'u-branch mono', text: w.branch }) : null),
      el('span', { class: 'u-track', 'aria-hidden': 'true' }, el('span', { style: { width: `${Math.max(0.5, ((v(w) || 0) / top) * 100)}%` } }))),
    el('span', { class: 'opt u-num dim', text: String(w.sessions) }),
    el('span', { class: 'opt u-num dim small', text: w.last ? relativeTime(Date.parse(w.last) / 1000) : '' }),
    tokens ? el('span', { class: 'opt u-num dim', text: formatPct(cacheHit(w.tokens)) }) : null,
    el('b', { class: 'u-num', text: formatValue(measure, w) }),
    el('span', { class: 'opt u-num dim small', text: v(w) > 0 ? formatPct(v(w) / sum) : '' })));
  const more = !q && all.length > WORKTREES_SHOWN
    ? el('button', { type: 'button', class: 'u-link', text: view.all ? t('usage.fewer') : t('usage.all_worktrees', { n: all.length }),
      onclick: () => { view.all = !view.all; render(); } })
    : null;
  const node = section(t('usage.where'), [share, all.length > WORKTREES_SHOWN ? input : null],
    all.length ? el('div', { class: 'u-wt-table' }, head, rows.length ? rows : el('div', { class: 'u-empty', text: t('usage.no_match') })) : el('div', { class: 'u-empty', text: t('usage.none') }),
    more);
  node.id = 'u-where';
  return node;
}

function hourLabel(h) {
  return t('usage.hour_label', { h: String(h) });
}

// The hours of the day: when the agents work, local time.
function hourChart(data, measure) {
  const hours = hoursOfDay(data.timeline, measure, view.agent);
  const max = Math.max(...hours);
  const best = busiestHours(hours);
  const root = svg('svg', { width: '100%', height: 96, viewBox: '0 0 420 96', role: 'img',
    'aria-label': best ? t('usage.hours_peak', { from: hourLabel(best[0]), to: hourLabel((best[0] + 2) % 24), value: formatMeasure(measure, best[1]) }) : t('usage.hours') });
  hours.forEach((v, i) => {
    const h = max > 0 ? Math.max(1.5, (v / max) * 76) : 1.5;
    const cls = !v ? 'u-hour none' : best && (i === best[0] || i === (best[0] + 1) % 24) ? 'u-hour peak' : 'u-hour';
    const r = svg('rect', { x: i * 17.5, y: 80 - h, width: 13, height: h, rx: 2, class: cls });
    r.append(svg('title', {}, `${hourLabel(i)}: ${formatMeasure(measure, v)}`));
    root.append(r);
  });
  for (const h of [0, 6, 12, 18]) root.append(svg('text', { x: h * 17.5, y: 93, class: 'u-tick' }, hourLabel(h)));
  return section(t('usage.hours'), null, el('div', { class: 'u-hours' }, root),
    best ? el('p', { class: 'u-hint', text: t('usage.hours_peak', { from: hourLabel(best[0]), to: hourLabel((best[0] + 2) % 24), value: formatMeasure(measure, best[1]) }) }) : null);
}

const COST_ORDER = ['cache_read', 'output', 'cache_write', 'input', 'web_search'];

// What the cost is made of: per kind of token, its tokens and dollars.
function costKinds(total) {
  const ck = total.cost_kinds || {};
  const kinds = COST_ORDER.filter((k) => (ck[k] || 0) > 0).sort((a, b) => ck[b] - ck[a]);
  if (!kinds.length) return null;
  return section(t('usage.cost_made_of'), null,
    partsBar(kinds.map((k) => ({ color: KIND_COLORS[k], value: ck[k] })), kinds.map((k) => `${t(`usage.kind_${k}`)} ${formatPct(ck[k] / total.cost)}`).join(', ')),
    el('div', { class: 'u-kinds' }, kinds.map((k) => el('div', { class: 'u-kind-row' }, swatch(KIND_COLORS[k]),
      el('span', { text: t(`usage.kind_${k}`) }), el('span', { class: 'u-num dim', text: k === 'web_search' ? '' : formatTokens(total.tokens[k]) }),
      el('b', { class: 'u-num', text: formatDollars(ck[k]) })))));
}

// Input: the bar of its three kinds, each with its share and what it costs.
function inputParts(total) {
  const tk = total.tokens;
  const inp = inputOf(tk) || 1;
  const parts = [['cache_read', 'price_cache_read'], ['cache_write', 'price_cache_write'], ['input', 'price_input']];
  return section(t('usage.kind_input_all'), t('usage.input_hint'),
    partsBar(parts.map(([k]) => ({ color: KIND_COLORS[k], value: tk[k] })), parts.map(([k]) => `${t(`usage.kind_${k}`)} ${formatPct(tk[k] / inp, 1)}`).join(', ')),
    el('div', { class: 'u-parts-legend' }, parts.map(([k, hint]) => el('div', {}, swatch(KIND_COLORS[k]),
      el('span', {}, el('b', { text: t(`usage.kind_${k}`) }), ' ', el('b', { class: 'u-num', text: `${formatTokens(tk[k])} · ${formatPct(tk[k] / inp, 1)}` }),
        // i18n-keys: price_cache_read price_cache_write price_input
        el('span', { class: 'u-sub', text: t(`usage.${hint}`) }))))));
}

// Input per day by kind, its cache hit over each column; output per day per agent: two charts, each on its own axis.
function tokenCharts(data, ctx, colors, agents) {
  const ikeys = ['cache_read', 'cache_write', 'input'];
  const icols = buildColumns(data.timeline, { startMs: ctx.startMs, nowMs: ctx.nowMs, bucket: ctx.bucket, keys: ikeys, valuesOf: inputValues(view.agent) });
  const ocols = buildColumns(data.timeline, { startMs: ctx.startMs, nowMs: ctx.nowMs, bucket: ctx.bucket, keys: agents, valuesOf: agentValues('tokens', 'output') });
  const hits = icols.map((c) => (c.total > 0 ? c.values.cache_read / c.total : null));
  const known = hits.filter((h) => h !== null);
  const low = known.length > 2 ? Math.min(...known) : null;
  const few = icols.length <= 12;
  const itip = (c) => [tipRow('', formatTokens(c.total), c.total ? t('usage.hit_of', { pct: formatPct(c.values.cache_read / c.total, 1) }) : '', 'total'),
    ...ikeys.filter((k) => c.values[k] > 0).map((k) => tipRow(KIND_COLORS[k], formatTokens(c.values[k]), t(`usage.kind_${k}`)))];
  const otip = (c) => [tipRow('', formatTokens(c.total), '', 'total'),
    ...(agents.length > 1 ? agents.filter((g) => c.values[g] > 0).map((g) => tipRow(colors[g], formatTokens(c.values[g]), agentLabel(data.agent_info, g))) : [])];
  const empty = (title) => section(title, null, el('div', { class: 'u-empty', text: t('usage.no_time') }));
  return el('div', { class: 'u-two' },
    icols.some((c) => c.total > 0) ? section(t(`usage.input_per_${ctx.bucket}`), few ? t('usage.hit_on_top') : null,
      columnChart({ cols: icols, keys: ikeys, color: (k) => KIND_COLORS[k], fmt: (v) => formatShort('tokens', v), bucket: ctx.bucket, minSeg: 2, height: 200,
        label: t(`usage.input_per_${ctx.bucket}`), top: few ? (c, i) => (hits[i] === null ? '' : formatPct(hits[i])) : () => '',
        topClass: (c, i) => (low !== null && hits[i] === low && known.some((h) => h - low > 0.005) ? 'warn' : ''), tip: itip }),
      legend(ikeys.map((k) => [KIND_COLORS[k], t(`usage.kind_${k}`)]))) : empty(t(`usage.input_per_${ctx.bucket}`)),
    ocols.some((c) => c.total > 0) ? section(t(`usage.output_per_${ctx.bucket}`), agents.length > 1 ? t('usage.per_agent_lc') : null,
      columnChart({ cols: ocols, keys: agents, color: (g) => colors[g], fmt: (v) => formatShort('tokens', v), bucket: ctx.bucket, height: 200,
        label: t(`usage.output_per_${ctx.bucket}`), tip: otip }),
      agents.length > 1 ? legend(agents.map((a) => [colors[a], agentLabel(data.agent_info, a)])) : null) : empty(t(`usage.output_per_${ctx.bucket}`)));
}

// Per agent in tokens: its cache hit, input by kind and output; a press filters.
function agentTokenTable(data, colors) {
  const agents = agentTotals(data.rows, 'tokens');
  const pressable = agents.length > 1 || view.agent;
  const head = el('div', { class: 'u-at-row u-at-head' }, el('span', { text: t('usage.col_agent') }), el('span', { text: t('usage.cache_hit') }),
    el('span', { text: t('usage.kind_input_all') }), el('span', { class: 'opt', text: t('usage.kind_cache_read') }),
    el('span', { class: 'opt', text: t('usage.kind_cache_write') }), el('span', { class: 'opt', text: t('usage.col_uncached') }),
    el('span', { text: t('usage.kind_output') }));
  const rows = agents.map((a) => {
    const on = view.agent === a.agent;
    const hit = cacheHit(a.tokens);
    const label = agentLabel(data.agent_info, a.agent);
    return el(pressable ? 'button' : 'div', { type: pressable ? 'button' : null, class: `u-at-row${on ? ' on' : ''}${view.agent && !on ? ' off' : ''}`,
      'aria-pressed': pressable ? String(on) : null, title: pressable ? t(on ? 'usage.agent_all' : 'usage.agent_only', { agent: label }) : null,
      onclick: pressable ? () => pickAgent(on ? '' : a.agent) : null },
    el('span', { class: 'u-agent-name inline' }, swatch(colors[a.agent]), el('b', { text: label })),
    el('span', { class: 'u-hitbar' }, el('span', { class: 'u-track' }, el('span', { style: { width: `${(hit || 0) * 100}%` } })), el('b', { class: 'u-num', text: formatPct(hit, 1) })),
    el('span', { class: 'u-num', text: formatTokens(inputOf(a.tokens)) }),
    el('span', { class: 'opt u-num dim', text: formatTokens(a.tokens.cache_read) }),
    el('span', { class: 'opt u-num dim', text: a.tokens.cache_write ? formatTokens(a.tokens.cache_write) : '—' }),
    el('span', { class: 'opt u-num dim', text: formatTokens(a.tokens.input) }),
    el('span', { class: 'u-num', text: formatTokens(a.tokens.output) }));
  });
  return section(t('usage.per_agent'), view.agent ? el('button', { type: 'button', class: 'u-link', text: t('usage.agent_all'), onclick: () => pickAgent('') }) : null,
    el('div', { class: 'u-at-table' }, head, rows), el('p', { class: 'u-hint', text: t('usage.hit_falls') }));
}

// No usage in the period: which agents were read, a wider period in one click, the same report in a terminal of the box.
function emptyState(data) {
  const hint = emptyHint(data, view.prefs.since);
  const list = hint.agents.length && typeof Intl.ListFormat === 'function'
    ? new Intl.ListFormat(locale(), { type: 'conjunction' }).format(hint.agents) : hint.agents.join(', ');
  return el('div', { class: 'u-card u-none' },
    el('p', { class: 'u-none-title', text: t('usage.none') }),
    hint.agents.length ? el('p', { class: 'u-hint', text: t('usage.none_read', { agents: list }) }) : null,
    hint.wider !== null ? el('button', { type: 'button', class: 'u-btn', text: t(`usage.widen_${hint.wider || 'all'}`),
      onclick: () => pickPeriod(hint.wider) }) : null,
    el('p', { class: 'u-hint' }, t('usage.none_cli'), ' ', el('code', { class: 'mono', text: hint.cli })),
    el('p', { class: 'u-hint' }, t('usage.none_check'), ' ', el('code', { class: 'mono', text: 'swarmbox-usage --check' })));
}

function renderOverview(data, measure) {
  const ctx = periodContext(data);
  const colors = agentColors(data.agent_info, (data.rows || []).map((r) => r.agent));
  if (view.agent && !(data.rows || []).some((r) => r.agent === view.agent)) view.agent = '';
  const total = totalOf(data.rows, view.agent);
  const prev = previousOf(data, view.agent);
  const agents = drawnAgents(data, colors);
  const box = $('u-overview');
  if (!(data.rows || []).length) {
    put(box, emptyState(data));
    return;
  }
  if (measure === 'cost') {
    const spend = spendChart(data, ctx, colors, measure, agents);
    put(box, costCards(data, ctx, total, prev, spend.cols), spend.node,
      el('div', { class: 'u-two' }, agentList(data, measure, colors), modelList(data, measure, colors)),
      worktreeTable(data, measure, colors),
      el('div', { class: 'u-two' }, hourChart(data, measure), costKinds(total)));
  } else {
    put(box, tokenCards(ctx, total, prev), inputParts(total), tokenCharts(data, ctx, colors, agents), agentTokenTable(data, colors),
      worktreeTable(data, measure, colors), el('p', { class: 'u-note', text: t('usage.definitions') }));
  }
}

// ---- one worktree ---------------------------------------------------------------------------------------------------------

function renderDetail(measure) {
  const d = view.detail;
  const box = $('u-detail');
  const main = view.data;
  const row = main ? worktreeTotals(main.rows, measure).find((w) => (w.path || w.worktree) === d.path) : null;
  const back = el('a', { href: '#', class: 'u-back', text: t('usage.back_overview'), onclick: (e) => { e.preventDefault(); history.pushState(null, '', location.pathname + location.search); openFromHash(); } });
  const rows = (d.data && d.data.rows) || [];
  const name = (row && row.worktree) || (rows[0] && rows[0].worktree) || d.path;
  const branch = (row && row.branch) || (rows.find((r) => r.branch) || {}).branch || '';
  const head = el('div', { class: 'u-detail-head' }, back, el('h2', { class: 'u-detail-name', text: name }), branch ? el('span', { class: 'u-chip mono', text: branch }) : null,
    el('span', { class: 'u-sub', text: d.path !== name ? d.path : '' }));
  if (!d.data) {
    put(box, head, d.error ? el('div', { class: 'u-card' }, el('div', { class: 'u-empty u-error', text: t('usage.error', { error: d.error }) })) : skeleton('detail'));
    return;
  }
  const data = d.data;
  const colors = agentColors(data.agent_info, rows.map((r) => r.agent));
  const total = totalOf(rows);
  if (!rows.length) { put(box, head, emptyState(data)); return; }
  const ctx = periodContext(data);
  const last = rows.reduce((a, r) => (r.last && (!a || r.last > a) ? r.last : a), null);
  const boxTotal = main ? main.total : null;
  const v = measureOf(measure);
  const hit = cacheHit(total.tokens);
  const per = agentTotals(rows, measure);
  const sum = per.reduce((a, x) => a + v(x), 0) || 1;
  const agents = Object.keys(colors).filter((a) => per.some((p) => p.agent === a));
  const cards = el('div', { class: 'u-stats' },
    card(measure === 'cost' ? t(`usage.spend_${ctx.since || 'all'}`) : t('usage.col_tokens'), formatValue(measure, total),
      boxTotal && v(boxTotal) > 0 ? t('usage.share_of_box', { pct: formatPct(v(total) / v(boxTotal)) }) : null),
    card(t('usage.sessions_title'), String(total.sessions), total.cost && total.sessions ? t('usage.per_session', { value: formatDollars(total.cost / total.sessions) }) : null),
    card(t('usage.cache_hit'), formatPct(hit), t('usage.of_input')),
    card(t('usage.col_last'), last ? relativeTime(Date.parse(last) / 1000) : '—', last ? new Date(last).toLocaleString(locale(), { weekday: 'short', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : null));
  const agentsBox = section(t('usage.agents_here'), null,
    partsBar(per.map((a) => ({ color: colors[a.agent], value: v(a) })), per.map((a) => `${agentLabel(data.agent_info, a.agent)} ${formatPct(v(a) / sum)}`).join(', ')),
    el('div', { class: 'u-parts-legend row' }, per.map((a) => el('div', {}, swatch(colors[a.agent]),
      el('span', {}, el('b', { class: 'u-num', text: formatValue(measure, a) }), ' ', agentLabel(data.agent_info, a.agent),
        el('span', { class: 'u-sub inline', text: ` · ${[a.models.join(', '), t('usage.sessions', { n: a.sessions })].filter(Boolean).join(' · ')}` }))))));
  const valuesOf = agentValues(measure);
  const cols = buildColumns(data.timeline, { startMs: ctx.startMs, nowMs: ctx.nowMs, bucket: ctx.bucket, keys: agents, valuesOf });
  const fmt = (x) => formatShort(measure, x);
  const chart = cols.some((c) => c.total > 0) ? section(t(`usage.over_time_${ctx.bucket}`), agents.length > 1 ? legend(agents.map((a) => [colors[a], agentLabel(data.agent_info, a)])) : null,
    columnChart({ cols, keys: agents, color: (g) => colors[g], fmt, bucket: ctx.bucket, label: t(`usage.over_time_${ctx.bucket}`), height: 180,
      tip: (c) => [tipRow('', fmt(c.total), '', 'total'), ...(agents.length > 1 ? agents.filter((g) => c.values[g] > 0).map((g) => tipRow(colors[g], fmt(c.values[g]), agentLabel(data.agent_info, g))) : [])] })) : null;
  const sessions = [...rows].sort((a, b) => v(b) - v(a) || b.total_tokens - a.total_tokens);
  const shown = d.all ? sessions : sessions.slice(0, SESSIONS_SHOWN);
  const shead = el('div', { class: 'u-s-row u-s-head' }, el('span', { text: t('usage.col_agent') }), el('span', { text: t('usage.col_session') }),
    el('span', { class: 'opt', text: t('usage.col_model') }), el('span', { class: 'opt', text: t('usage.col_requests') }),
    // the other measure beside the one picked, which is last
    el('span', { class: 'opt', text: measure === 'cost' ? t('usage.col_tokens') : t('usage.col_spend') }), el('span', { class: 'opt', text: t('usage.cache_hit') }),
    el('span', { text: measure === 'cost' ? t('usage.col_spend') : t('usage.col_tokens') }));
  const srows = shown.map((s) => el('div', { class: 'u-s-row' },
    el('span', { class: 'u-agent-name inline' }, swatch(colors[s.agent], 'sw dot'), el('span', { class: 'u-name', text: agentLabel(data.agent_info, s.agent) })),
    el('span', { class: 'u-s-id' }, el('button', { type: 'button', class: 'u-copy mono', text: String(s.session || '?').slice(0, 8), title: t('usage.copy_id', { id: s.session || '' }),
      onclick: async (e) => { if (await copyText(s.session || '')) { e.target.textContent = t('usage.copied'); setTimeout(() => { e.target.textContent = String(s.session || '?').slice(0, 8); }, 1200); } } }),
    el('span', { class: 'u-sub', text: s.first ? new Date(s.first).toLocaleString(locale(), { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : '' })),
    el('span', { class: 'opt mono dim small u-name', text: (s.models || []).join(', ') || s.model || '' }),
    el('span', { class: 'opt u-num dim', text: String(s.messages || 0) }),
    el('span', { class: 'opt u-num dim', text: measure === 'cost' ? formatTokens(s.total_tokens) : formatCost(s) }),
    el('span', { class: 'opt u-num dim', text: formatPct(cacheHit(s.tokens)) }),
    el('b', { class: 'u-num', text: formatValue(measure, s) })));
  const more = sessions.length > SESSIONS_SHOWN ? el('button', { type: 'button', class: 'u-link', text: d.all ? t('usage.fewer') : t('usage.all_sessions', { n: sessions.length }),
    onclick: () => { d.all = !d.all; render(); } }) : null;
  put(box, head, cards, agentsBox, chart,
    section(t('usage.sessions_title'), t('usage.most_first', { n: shown.length, of: sessions.length }), el('div', { class: 'u-s-table' }, shead, srows), more),
    el('p', { class: 'u-note', text: t('usage.session_note') }));
}

// ---- loading: a skeleton in the shape of what comes ----------------------------------------------------------------------

const bone = (w, h, cls = '') => el('span', { class: `u-bone ${cls}`, style: { width: w, height: h } });

function skeletonCard(...body) {
  return el('div', { class: 'u-card u-skel' }, el('div', { class: 'u-card-head' }, bone('96px', '10px')), ...body);
}

function skeletonColumns(n = 7) {
  const hs = [46, 22, 88, 38, 54, 30, 42, 64, 26, 50, 34, 70];
  return el('div', { class: 'u-skel-cols' }, Array.from({ length: n }, (_, i) => bone('', `${hs[i % hs.length]}%`, 'col')));
}

function skeletonRows(n) {
  return el('div', { class: 'u-skel-rows' }, Array.from({ length: n }, (_, i) => el('div', { class: 'u-skel-row' },
    bone(`${[62, 48, 56, 40, 52][i % 5]}%`, '10px'), bone('48px', '10px'))));
}

// The overview's shape (the cards, a chart, two lists, the worktrees) or a worktree's (its cards, its agents, its sessions).
export function skeleton(kind = 'overview', cards = 4) {
  const stats = el('div', { class: `u-stats${cards === 3 ? ' three' : ''}` }, Array.from({ length: cards }, () => el('div', { class: 'u-stat u-skel' },
    bone('64px', '10px'), bone('96px', '24px', 'big'), bone('80%', '10px'))));
  const parts = kind === 'detail'
    ? [stats, skeletonCard(bone('100%', '12px', 'bar')), skeletonCard(skeletonColumns()), skeletonCard(skeletonRows(6))]
    : [stats, skeletonCard(skeletonColumns()), el('div', { class: 'u-two' }, skeletonCard(skeletonRows(3)), skeletonCard(skeletonRows(4))),
      skeletonCard(skeletonRows(6))];
  return el('div', { class: 'u-skeleton', 'aria-busy': 'true', 'aria-label': t('usage.loading') }, parts);
}

// ---- the page -------------------------------------------------------------------------------------------------------------

function render() {
  const data = view.data;
  const measure = measureFor(view.prefs.measure, data && data.total);
  renderFilters(measure);
  document.body.classList.toggle('u-busy', (view.loading && Boolean(data)) || (view.detail.loading && Boolean(view.detail.data)));
  const main = $('u-main');
  const status = $('u-status');
  if (!data) {
    if (view.error) {
      main.hidden = true;
      put(status, el('span', { class: 'u-error', text: t('usage.error', { error: view.error }) }), ' ',
        el('button', { type: 'button', class: 'u-btn', text: t('usage.retry'), onclick: () => load() }));
    } else {
      // the first load: the shape of the page, not a dark screen
      status.textContent = t('usage.loading');
      main.hidden = false;
      $('u-detail').hidden = true;
      $('u-overview').hidden = false;
      $('u-note').textContent = '';
      put($('u-overview'), skeleton(view.detail.path ? 'detail' : 'overview', view.prefs.measure === 'tokens' && !view.detail.path ? 3 : 4));
    }
    return;
  }
  if (data.available === false) { main.hidden = true; status.textContent = t('usage.unavailable'); announce(t('usage.unavailable')); return; }
  const first = data.ledger && data.ledger.first ? shortDate(data.ledger.first) : '';
  status.textContent = view.error ? t('usage.error', { error: view.error })
    : [t('usage.updated', { time: clockTime(view.nowMs) }), first ? t('usage.kept_since', { date: first }) : ''].filter(Boolean).join(' · ');
  main.hidden = false;
  const unpriced = (data.models || []).filter((m) => !m.price).map((m) => m.model);
  const like = (data.models || []).filter((m) => m.price_like).map((m) => `${m.model} ≈ ${m.price_like}`);
  $('u-note').textContent = [t('usage.note', { date: data.prices_as_of || '—' }),
    data.total && data.total.unpriced_tokens ? t('usage.unpriced', { n: formatTokens(data.total.unpriced_tokens), models: unpriced.join(', ') }) : '',
    like.length ? t('usage.estimated', { models: like.join(', ') }) : '']
    .filter(Boolean).join(' ');
  const detail = Boolean(view.detail.path);
  $('u-overview').hidden = detail;
  $('u-detail').hidden = !detail;
  if (detail) renderDetail(measure); else renderOverview(data, measure);
}

if (typeof document !== 'undefined' && document.getElementById('u-main')) {
  // the theme this browser's Studio last used (no flash of another one), then the box's; a change in the Studio follows at once
  try { applyTheme(localStorage.getItem(THEME_KEY) || DEFAULT_THEME); } catch (_) { applyTheme(DEFAULT_THEME); }
  fetch('/api/theme').then((r) => (r.ok ? r.json() : null)).then((d) => { if (d && d.theme) applyTheme(d.theme); }).catch(() => {});
  window.addEventListener('storage', (e) => { if (e.key === THEME_KEY && e.newValue) applyTheme(e.newValue); });
  applyI18n(document);
  initPageBox({ retry: () => load() });
  loadPrefs();
  const EMBED = document.body.classList.contains('embed');
  if (EMBED) window.addEventListener('keydown', (e) => { if (e.key === 'Escape' && !e.target.closest('input')) window.parent.postMessage({ type: 'panel:close' }, location.origin); });
  let w = 0;
  new ResizeObserver(() => {
    const nw = document.body.clientWidth;
    if (view.data && Math.abs(nw - w) > 8) { w = nw; render(); }
  }).observe(document.body);
  document.addEventListener('visibilitychange', () => { if (!document.hidden && Date.now() - view.nowMs > REFRESH_MS) load(); });
  window.addEventListener('hashchange', openFromHash);
  const m = /^#wt=(.+)$/.exec(location.hash);
  if (m) { try { view.detail.path = decodeURIComponent(m[1]); } catch (_) {} }
  load();
}
