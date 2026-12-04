// Settings > Usage (docs/usage.md): the tokens the agents of the box spent, per worktree and agent (or per agent, or per model), for a
// period. The tokens lead; what they would cost at the Claude API's list prices follows, smaller, as an equivalent: on a subscription
// it is not what anyone pays. GET /api/usage hands over `swarmbox-usage --json`, which reads the
// agents' own transcripts; nothing here changes anything.

import { state } from './state.js';
import { t, errorText, relativeTime } from './i18n.js';
import { el, makeGroup, makeSkeleton, renderSettingsBody } from './settings.js';

const PERIODS = ['24h', '7d', '30d', ''];
const GROUPS = ['worktree', 'agent', 'model'];
const shown = () => state.settingsOpen && state.settingsSection === 'usage';
const rerender = () => { if (shown()) renderSettingsBody(); };

export async function loadUsage() {
  const q = new URLSearchParams({ by: state.usageBy });
  if (state.usageSince) q.set('since', state.usageSince);
  const asked = q.toString();
  state.usageLoading = asked;
  rerender();
  try {
    const r = await fetch(`/api/usage?${asked}`, { cache: 'no-store' });
    const data = await r.json();
    if (!r.ok) throw new Error(errorText(data, `HTTP ${r.status}`));
    if (state.usageLoading !== asked) return;     // a newer choice is on its way
    state.usage = data;
    state.usageError = '';
  } catch (err) {
    if (state.usageLoading !== asked) return;
    state.usageError = err.message || String(err);
  }
  state.usageLoading = '';
  rerender();
}

export function formatTokens(n) {
  for (const [unit, size] of [['B', 1e9], ['M', 1e6], ['k', 1e3]]) if (n >= size) return `${(n / size).toFixed(1)}${unit}`;
  return String(n || 0);
}

export function formatCost(row) {
  if (!row.cost && row.unpriced_tokens) return '—';
  const dollars = row.cost >= 100 ? row.cost.toFixed(0) : row.cost.toFixed(2);
  return `$${Number(dollars).toLocaleString('en-US', { minimumFractionDigits: row.cost >= 100 ? 0 : 2 })}${row.unpriced_tokens ? '+' : ''}`;
}

// The amount of a row or of the total: its tokens, and the dollars they would cost at API prices ('' when nothing of it has a price).
export function usageAmount(row) {
  const r = row || {};
  const priced = Boolean(r.cost) || !r.unpriced_tokens;
  return { tokens: formatTokens(r.total_tokens || 0), cost: priced ? formatCost({ cost: r.cost || 0, unpriced_tokens: r.unpriced_tokens || 0 }) : '' };
}

// The rows by tokens, most first (swarmbox-usage sorts by cost; here the tokens lead), the report's order among equals.
export function byTokens(rows) {
  return (Array.isArray(rows) ? rows : []).map((r, i) => [r, i])
    .sort(([a, i], [b, j]) => (b.total_tokens || 0) - (a.total_tokens || 0) || i - j).map(([r]) => r);
}

function amountEl(row) {
  const a = usageAmount(row);
  return el('span', { class: 'usage-amount' }, [
    el('span', { class: 'usage-cost', text: t('settings.usage_total_tokens', { tokens: a.tokens }) }),
    a.cost ? el('span', { class: 'usage-equiv', text: `≈ ${a.cost}`, title: t('settings.usage_api_equiv', { cost: a.cost }) }) : null,
  ]);
}

function choice(values, current, label, prefix, onPick) {
  return el('div', { class: 'usage-choice', role: 'group', 'aria-label': label },
    values.map((v) => el('button', {
      type: 'button',
      class: v === current ? 'sbtn-ghost s-on' : 'sbtn-ghost',
      'aria-pressed': v === current ? 'true' : 'false',
      text: t(`settings.usage_${prefix}_${v || 'all'}`),
      onClick: () => { if (v !== current) onPick(v); },
    })));
}

function renderControls() {
  return el('div', { class: 'usage-controls' }, [
    choice(PERIODS, state.usageSince, t('settings.usage_period'), 'since', (v) => { state.usageSince = v; loadUsage(); }),
    choice(GROUPS, state.usageBy, t('settings.usage_group'), 'by', (v) => { state.usageBy = v; loadUsage(); }),
  ]);
}

function rowTitle(r, by) {
  if (by === 'worktree') return r.worktree;
  if (by === 'agent') return r.agent;
  return r.model;
}

function rowDesc(r, by) {
  const tk = r.tokens;
  return [
    by === 'worktree' ? [r.agent, r.branch].filter(Boolean).join(' · ') : null,
    by !== 'model' && r.models && r.models.length ? r.models.join(', ') : null,
    t('settings.usage_tokens', {
      input: formatTokens(tk.input), output: formatTokens(tk.output),
      read: formatTokens(tk.cache_read), write: formatTokens(tk.cache_write),
    }),
    t('settings.usage_sessions', { n: r.sessions }),
    r.last ? relativeTime(Date.parse(r.last) / 1000) : null,
  ].filter(Boolean).join(' · ');
}

function renderRows(data) {
  const rows = byTokens(data.rows);
  const card = el('div', { class: 's-card usage-card' });
  if (!rows.length) {
    card.appendChild(el('div', { class: 's-row' }, [el('div', { class: 's-row-desc', text: t('settings.usage_none') })]));
    return card;
  }
  const top = Math.max(...rows.map((r) => r.total_tokens || 0), 0) || 1;
  for (const r of rows) {
    card.appendChild(el('div', { class: 's-row usage-row', title: r.path || '' }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [el('span', { class: 'addon-name', text: rowTitle(r, data.by) })]),
        el('div', { class: 's-row-desc', text: rowDesc(r, data.by) }),
        el('div', { class: 'usage-bar', 'aria-hidden': 'true' }, [el('span', { style: { width: `${Math.max(2, ((r.total_tokens || 0) / top) * 100)}%` } })]),
      ]),
      amountEl(r),
    ]));
  }
  return card;
}

export function renderUsageSection() {
  const data = state.usage;
  const frag = document.createDocumentFragment();
  frag.appendChild(renderControls());
  if (!data) {
    if (state.usageError) {
      frag.appendChild(el('div', { class: 's-note', 'data-tone': 'error' }, [
        el('span', { class: 'status-dot', 'data-state': 'error' }),
        el('span', { text: t('settings.usage_error', { error: state.usageError }) }),
        el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.retry'), onClick: () => loadUsage() }),
      ]));
    } else frag.appendChild(makeSkeleton(t('settings.usage_loading'), [1, 3]));
    return frag;
  }
  if (data.available === false) {
    frag.appendChild(el('div', { class: 's-note', text: t('settings.usage_unavailable') }));
    return frag;
  }
  const total = data.total || { cost: 0, unpriced_tokens: 0, total_tokens: 0, sessions: 0 };
  const sum = usageAmount(total);
  frag.appendChild(makeGroup(t('settings.usage_total'), el('span', { class: 'usage-total' }, [
    el('strong', { text: t('settings.usage_total_tokens', { tokens: sum.tokens }) }),
    sum.cost ? el('span', { class: 'usage-equiv', text: ` · ${t('settings.usage_api_equiv', { cost: sum.cost })}` }) : null,
    el('span', { text: ` · ${t('settings.usage_sessions', { n: total.sessions })}` }),
    state.usageLoading ? el('span', { class: 's-spin', 'aria-hidden': 'true' }) : null,
  ]), renderRows(data)));
  frag.appendChild(el('div', { class: 's-note', text: t('settings.usage_note') }));
  return frag;
}
