// SVG icons, pixel sprites, tab metadata formatters, and display path helpers.

import { agentLabel, state, resolveAgentName } from './state.js';
import { t as tr, has } from './i18n.js';

export const PIXEL_SVG = {
  // Plain shell: Crisp retro pixel >_ CRT icon
  shell: '<svg viewBox="0 0 16 16" shape-rendering="crispEdges">' +
    '<rect x="1" y="2" width="14" height="11" fill="#27222f"/>' +
    '<rect x="2" y="3" width="12" height="9" fill="#0c0b10"/>' +
    '<rect x="4" y="5" width="1" height="1" fill="#a78bfa"/>' +
    '<rect x="5" y="6" width="1" height="1" fill="#a78bfa"/>' +
    '<rect x="6" y="7" width="1" height="1" fill="#c4b5fd"/>' +
    '<rect x="5" y="8" width="1" height="1" fill="#a78bfa"/>' +
    '<rect x="4" y="9" width="1" height="1" fill="#a78bfa"/>' +
    '<rect x="8" y="9" width="4" height="1" fill="#a1a1aa"/>' +
    '<rect x="5" y="13" width="6" height="1" fill="#3f3a4d"/>' +
    '</svg>',

  // Sysop: Autonomous mission-control operator bot with headset, radar antenna & reactive visor
  sysop: '<svg viewBox="0 0 16 16" shape-rendering="crispEdges">' +
    '<rect x="2" y="2" width="1" height="1" fill="#c4b5fd" opacity=".45"/>' +
    '<rect x="13" y="1" width="1" height="1" fill="#67e8f9" opacity=".55"/>' +
    '<rect class="sys-ant" x="7" y="0" width="2" height="1"/>' +
    '<rect x="7" y="1" width="1" height="2" fill="#7c3aed"/>' +
    '<rect x="5" y="3" width="6" height="1" fill="#c4b5fd"/>' +
    '<rect x="4" y="4" width="8" height="5" fill="#6d28d9"/>' +
    '<rect x="2" y="5" width="2" height="3" fill="#a78bfa"/>' +
    '<rect x="12" y="5" width="2" height="3" fill="#a78bfa"/>' +
    '<rect x="3" y="8" width="2" height="1" fill="#67e8f9"/>' +
    '<rect x="5" y="5" width="6" height="3" fill="#120e21"/>' +
    '<rect class="sys-eye" x="6" y="6" width="1" height="1"/>' +
    '<rect class="sys-eye" x="9" y="6" width="1" height="1"/>' +
    '<rect class="sys-wave" x="7" y="7" width="2" height="1"/>' +
    '<rect x="4" y="9" width="8" height="3" fill="#4c1d95"/>' +
    '<rect x="6" y="9" width="4" height="1" fill="#a78bfa"/>' +
    '<rect class="sys-led" x="6" y="10" width="1" height="1"/>' +
    '<rect x="9" y="10" width="1" height="1" fill="#c4b5fd"/>' +
    '<rect x="1" y="12" width="14" height="2" fill="#2b1f47"/>' +
    '<rect x="4" y="12" width="8" height="1" fill="#5b21b6"/>' +
    '<rect x="2" y="14" width="2" height="2" fill="#1a132c"/>' +
    '<rect x="12" y="14" width="2" height="2" fill="#1a132c"/>' +
    '</svg>',

  // A generic agent (an agent whose addon has no icon.svg): a neutral pixel robot
  agent: '<svg viewBox="0 0 16 16" shape-rendering="crispEdges">' +
    '<rect x="7" y="0" width="2" height="1" fill="#a1a1aa"/>' +
    '<rect x="7" y="1" width="2" height="1" fill="#71717a"/>' +
    '<rect x="3" y="2" width="10" height="8" fill="#3f3f46"/>' +
    '<rect x="4" y="3" width="8" height="6" fill="#18181b"/>' +
    '<rect x="5" y="5" width="2" height="2" fill="#e4e4e7"/>' +
    '<rect x="9" y="5" width="2" height="2" fill="#e4e4e7"/>' +
    '<rect x="6" y="8" width="4" height="1" fill="#71717a"/>' +
    '<rect x="7" y="10" width="2" height="1" fill="#52525b"/>' +
    '<rect x="4" y="11" width="8" height="4" fill="#3f3f46"/>' +
    '<rect x="7" y="12" width="2" height="1" fill="#a1a1aa"/>' +
    '<rect x="4" y="15" width="2" height="1" fill="#27272a"/>' +
    '<rect x="10" y="15" width="2" height="1" fill="#27272a"/>' +
    '</svg>',
};

export const SVG16 = (d) => `<svg viewBox="0 0 16 16" width="11" height="11" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
export const ICO_BRANCH_SVG = '<svg viewBox="0 0 16 16" width="11" height="11" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="4.5" cy="3.5" r="1.8"/><circle cx="11.5" cy="5.5" r="1.8"/><circle cx="4.5" cy="12.5" r="1.8"/><path d="M4.5 5.3v5.4M11.5 7.3c0 2.5-7 1.8-7 3.4"/></svg>';
export const ICO_BOOK_SVG = '<svg viewBox="0 0 16 16" width="11" height="11" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M2.5 3.2c1.9-.6 3.9-.4 5.5.8 1.6-1.2 3.6-1.4 5.5-.8v9.3c-1.9-.6-3.9-.4-5.5.8-1.6-1.2-3.6-1.4-5.5-.8Z"/><path d="M8 4v9.3"/></svg>';
export const ICO_CLOCK_SVG = SVG16('<circle cx="8" cy="8" r="5.8"/><path d="M8 4.6V8l2.3 1.5"/>');
export const ICO_BOLT_SVG = SVG16('<path d="M9 1.8 3.6 9h4l-1 5.2L12.4 7h-4Z"/>');
export const ICO_BELL_SVG = SVG16('<path d="M4.2 11.2V7.4a3.8 3.8 0 0 1 7.6 0v3.8l1.2 1.3H3Z"/><path d="M6.6 13.6a1.5 1.5 0 0 0 2.8 0"/>');
export const ICO_PENCIL_SVG = '<svg viewBox="0 0 16 16" width="11" height="11" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M11.2 2.4a1.6 1.6 0 0 1 2.3 2.3L5.6 12.6 2.5 13.5l.9-3.1 7.8-8Z"/></svg>';
export const ICO_FOLDER_SVG = '<svg viewBox="0 0 16 16" width="11" height="11" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M1.8 4.2c0-.8.6-1.4 1.4-1.4h3l1.5 1.7h5.1c.8 0 1.4.6 1.4 1.4v6.1c0 .8-.6 1.4-1.4 1.4H3.2c-.8 0-1.4-.6-1.4-1.4Z"/></svg>';
export const ICO_COPY_SVG = SVG16('<rect x="5.5" y="5.5" width="8" height="8" rx="1.6"/><path d="M10.5 3.2A1.3 1.3 0 0 0 9.2 2.5H4A1.5 1.5 0 0 0 2.5 4v5.2c0 .6.3 1 .7 1.3"/>');
export const ICO_TEXT_SELECT_SVG = SVG16('<path d="M6 2.5c1.2 0 2 .5 2 1.5v8c0 1-.8 1.5-2 1.5M10 2.5c-1.2 0-2 .5-2 1.5M10 13.5c-1.2 0-2-.5-2-1.5M6.6 8h2.8"/>');
export const ICO_CHECK_SVG = '<svg viewBox="0 0 16 16" width="11" height="11" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3 8.5l3.2 3L13 4.5"/></svg>';
// a folder with a +: New folder in the New agent box
export const ICO_FOLDER_PLUS_SVG = '<svg viewBox="0 0 16 16" width="11" height="11" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M1.8 4.2c0-.8.6-1.4 1.4-1.4h3l1.5 1.7h5.1c.8 0 1.4.6 1.4 1.4v6.1c0 .8-.6 1.4-1.4 1.4H3.2c-.8 0-1.4-.6-1.4-1.4Z"/><path d="M8 7v4M6 9h4"/></svg>';
export const ICO_SEARCH_SVG = '<svg viewBox="0 0 16 16" width="12" height="12" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="7" cy="7" r="4.5"/><path d="M10.5 10.5L14 14"/></svg>';
// The mini buttons of the sidebar (a repository's head, an agent card): crisp centered 12px SVGs in a 16 grid
const MB = (d) => `<svg class="mb-ico" viewBox="0 0 16 16" width="12" height="12" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
export const ICO_MB_DOTS_SVG = '<svg class="mb-ico" viewBox="0 0 16 16" width="12" height="12" fill="currentColor" aria-hidden="true"><circle cx="3.5" cy="8" r="1.15"/><circle cx="8" cy="8" r="1.15"/><circle cx="12.5" cy="8" r="1.15"/></svg>';
export const ICO_MB_PLUS_SVG = MB('<path d="M8 3.25v9.5M3.25 8h9.5"/>');
export const ICO_MB_X_SVG = MB('<path d="M4.5 4.5l7 7M11.5 4.5l-7 7"/>');
export const ICO_MB_CHEVRON_SVG = MB('<path d="M4 6l4 4 4-4"/>');
export const ICO_MB_CHEVRON_UP_SVG = MB('<path d="M4 10l4-4 4 4"/>');
export const ICO_PLUS_SM_SVG = '<svg viewBox="0 0 16 16" width="12" height="12" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M8 3.5v9M3.5 8h9"/></svg>';
export const ICO_REFRESH_SVG = '<svg viewBox="0 0 16 16" width="13" height="13" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M13.2 8a5.2 5.2 0 1 1-1.3-3.4"/><path d="M13.2 2.8v2.7h-2.7"/></svg>';

export const REPO_GROUP_ACCENTS = ['#8b7cf6', '#2f9e63', '#2b93c9', '#dd6b35', '#d1508f', '#9a8a2c'];
// The drawings of a project's tile, by the names of sidebar-order.js PROJECT_ICON_NAMES
const PJ = (d) => `<svg viewBox="0 0 16 16" width="13" height="13" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
export const PROJECT_ICONS = {
  box: PJ('<path d="M8 2.3 13 5v6l-5 2.7L3 11V5z"/><path d="M3.2 5.2 8 7.8l4.8-2.6M8 7.8v5.7"/>'),
  code: PJ('<path d="M5.5 4.5 2 8l3.5 3.5M10.5 4.5 14 8l-3.5 3.5"/>'),
  play: PJ('<path d="M5.5 3.8v8.4L12.3 8z" fill="currentColor"/>'),
  cloud: PJ('<path d="M4.8 12h6.4a2.6 2.6 0 0 0 .4-5.2 3.7 3.7 0 0 0-7.1-.4A2.9 2.9 0 0 0 4.8 12z"/>'),
  globe: PJ('<circle cx="8" cy="8" r="5.5"/><path d="M2.5 8h11M8 2.5c3.3 3.2 3.3 7.8 0 11M8 2.5c-3.3 3.2-3.3 7.8 0 11"/>'),
  phone: PJ('<rect x="4.5" y="2" width="7" height="12" rx="1.6"/><path d="M7.3 11.7h1.4"/>'),
  book: PJ('<path d="M8 4.2C6.6 3.2 4.6 3 2.4 3v9.4c2.2 0 4.2.2 5.6 1.2 1.4-1 3.4-1.2 5.6-1.2V3C11.4 3 9.4 3.2 8 4.2zM8 4.2v9.4"/>'),
  bolt: PJ('<path d="M9 2 3.8 9.2H8L7 14l5.2-7.2H8z"/>'),
  heart: PJ('<path d="M8 13.2 3.2 8.5a2.9 2.9 0 0 1 4.1-4.1l.7.7.7-.7a2.9 2.9 0 0 1 4.1 4.1z"/>'),
  star: PJ('<path d="m8 2.3 1.8 3.6 4 .6-2.9 2.8.7 4L8 11.4l-3.6 1.9.7-4L2.2 6.5l4-.6z"/>'),
  wrench: PJ('<path d="M13.3 4.6 11 6.9 9.1 5l2.3-2.3a3.5 3.5 0 0 0-4.6 4.5L2.5 11.5l2 2 4.3-4.3a3.5 3.5 0 0 0 4.5-4.6z"/>'),
};

export function shortDisplayPath(p) {
  const s = String(p || '');
  const wtMatch = s.match(/\/\.local\/share\/swarmbox\/worktrees\/([^/]+)\/[^/]+(\/.*)?$/);
  if (wtMatch) return `~/${wtMatch[1]}${wtMatch[2] || ''}`;
  if (state.serverHomeDir && (s === state.serverHomeDir || s.startsWith(state.serverHomeDir + '/'))) {
    return '~' + s.slice(state.serverHomeDir.length);
  }
  return s.startsWith('/home/agent') ? '~' + s.slice('/home/agent'.length) : s;
}

export function tabAgentBadge(t) {
  if (!t) return '';
  return resolveAgentName(t.status && t.status.app) || resolveAgentName(t.foreground && t.foreground.name);
}

export function cleanStatusText(raw) {
  return String(raw || '')
    .replace(/\*\*([^*]+)\*\*/g, '$1')
    .replace(/`([^`]+)`/g, '$1')
    .replace(/\s+/g, ' ')
    .trim();
}

export function tabTitleParts(t) {
  if (!t) return { title: 'shell', pill: '' };
  if (t.unnamed) return { title: agentLabel(tabAgentKind(t)), pill: '' }; // for who listens; on the screen its name is still to come (.is-unnamed)
  const customTitle = String((t.labels && t.labels['swarmbox.title']) || '').trim();
  const rawName = String(t.name || '').trim();
  const isGenericShell = !rawName || /^shell(?:-\d+)?$/i.test(rawName) || (t.kind === 'chat' && rawName === t.address); // a chat with no words yet
  const badge = tabAgentBadge(t);
  if (customTitle) {
    const pill = badge && !customTitle.toLowerCase().includes(badge) ? badge : '';
    return { title: customTitle, pill };
  }
  const pill = badge && (isGenericShell || !rawName.toLowerCase().includes(badge)) ? badge : '';

  if (!isGenericShell) {
    return { title: rawName, pill };
  }

  const cwd = String((t.foreground && t.foreground.cwd) || t.cwd || '').replace(/\/+$/, '');
  if (cwd && cwd !== '/home/agent' && cwd !== '/') {
    const base = cwd.slice(cwd.lastIndexOf('/') + 1);
    if (base) return { title: base, pill };
  }

  const fg = String((t.foreground && t.foreground.name) || '').trim();
  const fgLow = fg.toLowerCase();
  if (fg && !state.agentReg.shellNames.has(fgLow) && fgLow !== pill) {
    return { title: fg, pill };
  }

  return { title: rawName || 'shell', pill };
}

export function tabDisplayName(t) {
  return tabTitleParts(t).title;
}

export const tabState = (t) => (t && t.status && t.status.state) || 'idle';

// tabStuck(t) -> { since_ms } when the box says this working agent has been silent too long, else null
// (box/docs/stuck-detector.md). Only shown while the tab is still `working`: a state; it acts only when the user taps its card's action.
export function tabStuck(t) {
  const addr = t && t.address;
  if (!addr || !state.stuck || tabState(t) !== 'working') return null;
  const s = state.stuck[addr];
  return s && typeof s.since_ms === 'number' ? s : null;
}

// stuckText(t) -> the stuck detector's explanation for tab t ("possibly stuck since 14:02 …"), or '' when it is not stuck
export function stuckText(t) {
  const s = tabStuck(t);
  if (!s) return '';
  const since = new Date(s.since_ms);
  const hhmm = `${String(since.getHours()).padStart(2, '0')}:${String(since.getMinutes()).padStart(2, '0')}`;
  return tr('tabs.stuck_title', { since: hhmm });
}

// stuckBadge(t) -> the "Stuck" state pill (a button) for tab t, or null. Its explanation is its title on a pointer; tabs.js makes
// it reachable on touch (a tap shows it) and to assistive tech (aria-describedby).
export function stuckBadge(t) {
  const text = stuckText(t);
  if (!text) return null;
  const b = document.createElement('button');
  b.type = 'button';
  b.className = 'stuck-badge';
  b.textContent = tr('tabs.stuck_badge');
  b.title = text;
  b.dataset.stuckFor = t.address;
  return b;
}

export function tabSummaryText(t) {
  const addr = t && t.address;
  const s = addr && state.summaries && state.summaries[addr];
  return s && typeof s.text === 'string' ? cleanStatusText(s.text) : '';
}

// how many things an agent's turn left running (a dev server): an idle tab with them says so, the turn is still over (the core
// reads `background` from what the agent reports)
export function tabBackground(t) {
  const n = t && t.status && t.status.state === 'idle' ? t.status.background : 0;
  return Number.isInteger(n) && n > 0 ? n : 0;
}

export function tabSubtitle(t) {
  const st = t && t.status;
  const msg = cleanStatusText(st && st.msg);
  const cwd = (t && t.foreground && t.foreground.cwd) || (t && t.cwd) || '';
  const shortCwd = shortDisplayPath(cwd);
  const tState = tabState(t);
  const summaryText = tabSummaryText(t);

  if (tState === 'blocked') {
    const asks = t && t.address && state.asks[t.address];
    return `${tr('chrome.st_blocked')} · ${msg || cleanStatusText(asks) || (st && st.kind) || tr('chrome.needs_input')}`;
  }
  if (tState === 'working') {
    const pct = st && typeof st.progress === 'number' ? `${st.progress}% ` : '';
    return `${pct}${msg || summaryText || shortCwd || tr('chrome.working_dots')}`;
  }
  if (tState === 'done') return `✓ ${summaryText || msg || tr('chrome.st_done')}`;
  if (tState === 'error') return `✕ ${summaryText || msg || tr('chrome.st_error')}`;
  const bg = tabBackground(t);
  if (bg) return `${tr('chrome.in_background', { n: bg })}${summaryText ? ` · ${summaryText}` : ''}`;
  if (summaryText) return summaryText;
  if (msg) return msg;
  if (shortCwd) return shortCwd;
  return (t && t.title) || (t && t.address) || '';
}

// What a tab's agent does or asks now, for the second line of its card: '' when nothing happens (the card then says only where it works).
// Never what it was told or what it answered last: the title says what it is about, and the tab has the rest.
export function tabLive(t) {
  const st = (t && t.status) || {};
  const msg = cleanStatusText(st.msg);
  const tState = tabState(t);
  if (tState === 'blocked') return msg || cleanStatusText(state.asks[t.address]) || '';
  if (tState === 'error') return msg;
  if (tState === 'working') {
    const told = cleanStatusText((state.prompts[t.address] || {}).text);
    return told && told.startsWith(msg.replace(/…$/, '')) ? '' : msg; // an agent may say its prompt as what it does
  }
  const bg = tabBackground(t);
  return bg ? tr('chrome.in_background', { n: bg }) : '';
}

export const tabFolder = (t) => shortDisplayPath((t && t.foreground && t.foreground.cwd) || (t && t.cwd) || '');

// The agent a tab has: the one that shows signs of life, else the one the box says is there. Never the tab name.
export function tabAgentKind(t) {
  return tabAgentBadge(t) || resolveAgentName(t && t.agent);
}

// The icon of a kind: shell, sysop, an agent (its own icon, else the generic one) or `agent` (the generic one)
export function pixelIconHtml(kind) {
  if (PIXEL_SVG[kind]) return PIXEL_SVG[kind];
  const a = state.agentReg.byId.get(kind);
  if (a) return a.icon_svg || PIXEL_SVG.agent;
  return PIXEL_SVG.shell;
}

// The same icon for an agent at work: who sits at the desk in a group of its own, which app.css makes jump while the desk stays. A drawing without
// that desk (14 wide, on the row 12) jumps whole
export function pixelIconAtWork(kind) {
  const svg = pixelIconHtml(kind);
  const m = /^(\s*<svg[^>]*>)([\s\S]*)(<\/svg>\s*)$/.exec(svg);
  if (!m) return svg;
  const rects = m[2].match(/<rect\b[^>]*\/>/g) || [];
  const rowOf = (r) => Number((/\sy="([\d.]+)"/.exec(r) || [])[1]);
  const desk = !m[2].replace(/<rect\b[^>]*\/>/g, '').trim() && rects.some((r) => rowOf(r) === 12 && /\swidth="14"/.test(r));
  const under = desk ? rects.filter((r) => rowOf(r) >= 12).join('') : '';
  const body = desk ? rects.filter((r) => !(rowOf(r) >= 12)).join('') : m[2];
  return `${m[1]}${under}<g class="px-body">${body}</g>${m[3]}`;
}

export function makeMiniPixelIcon(kind) {
  const sp = document.createElement('span');
  sp.className = 'px-mini';
  sp.innerHTML = pixelIconHtml(kind);
  return sp;
}

export function stateBadgeText(st, status) {
  if (st === 'working') {
    return status && typeof status.progress === 'number' ? tr('chrome.state_working_pct', { pct: status.progress }) : tr('chrome.state_working');
  }
  if (st === 'blocked') return tr('chrome.state_blocked');
  if (st === 'done') return tr('chrome.state_done');
  if (st === 'error') return tr('chrome.state_error');
  const bg = st === 'idle' && status && Number.isInteger(status.background) && status.background > 0 ? status.background : 0;
  return bg ? tr('chrome.state_idle_background', { n: bg }) : tr('chrome.state_idle');
}

// A state in a sentence ("blocked", "idle"): its word in the interface language, else the state as the server says it
export function stateWord(st) {
  const key = `chrome.st_${st}`;
  return has(key) ? tr(key) : String(st || '');
}

