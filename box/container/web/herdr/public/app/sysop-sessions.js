// Parallel Sysop sessions UI (Option A: Cursor/Claude-style session dropdown + explicit Options menu; Focus Mode 2-pane rail).

import { state, dom, actions } from './state.js';
import { t, has, errorText } from './i18n.js';
import { boxFetch } from './box-call.js';
import { showTermToast, openPopover, closePopover } from './ui-chrome.js';
import { glyph, setExpanded } from './disclosure.js';
import { DOWN_PANELS } from './sysop-layout.js';

const STORAGE_KEY = 'sb_sysop_session';

export function getActiveSessionId() {
  return state.activeSysopSession || 'default';
}

export function setActiveSessionId(id) {
  const sid = String(id || 'default').trim().toLowerCase() || 'default';
  state.activeSysopSession = sid;
  openMenuKind = null;
  try { localStorage.setItem(STORAGE_KEY, sid); } catch (_) {}
  if (state.lastRawSysop && typeof actions.renderSysop === 'function') {
    actions.renderSysop(state.lastRawSysop);
  }
}

export function initActiveSessionId() {
  try {
    const saved = localStorage.getItem(STORAGE_KEY);
    if (saved && /^[a-z0-9][a-z0-9_-]{0,31}$/.test(saved)) {
      state.activeSysopSession = saved;
      return;
    }
  } catch (_) {}
  state.activeSysopSession = 'default';
}

// an autonomy policy (full-auto, auto, confirm-risky, confirm-all) as the panel names it in the page's language; an unknown one as is
export function autonomyWord(policy) {
  const key = `sysop.autonomy_${String(policy || '').replace(/-/g, '_')}`;
  return has(key) ? t(key) : String(policy || '');
}

export function sessionDisplayName(s) {
  if (!s || s.id === 'default') return t('sysop.sess_default');
  return s.name || s.id;
}

export function activeSessionsOf(rawSysop) {
  const all = Array.isArray(rawSysop && rawSysop.sessions) ? rawSysop.sessions : [];
  if (!all.length) {
    return [{
      id: 'default', name: 'default', scope: 'all', autonomy: null, archived: false,
      state: (rawSysop && rawSysop.state) || 'off', sleeping: false,
      sentence: (rawSysop && rawSysop.sentence) || '',
      error_code: (rawSysop && rawSysop.error_code) || '',
      goal_id: (rawSysop && rawSysop.goal_id) || '',
      pending: (rawSysop && rawSysop.pending) || null,
      question: (rawSysop && rawSysop.question) || null,
      queue: (rawSysop && rawSysop.queue) || [],
      queue_len: (rawSysop && rawSysop.queue_len) || 0,
      turns: (rawSysop && rawSysop.turns) || [],
    }];
  }
  return all.filter((s) => s && !s.archived);
}

export function archivedSessionsOf(rawSysop) {
  const all = Array.isArray(rawSysop && rawSysop.sessions) ? rawSysop.sessions : [];
  return all.filter((s) => s && s.archived && s.id !== 'default');
}

// a session's turns: the snapshot sends each turn once (sysop-store.mjs, G36), the default session's as the top-level `turns`
export function turnsOf(rawSysop, s) {
  if (s && Array.isArray(s.turns)) return s.turns;
  return s && s.id === 'default' && rawSysop && Array.isArray(rawSysop.turns) ? rawSysop.turns : [];
}

export function projectSysopSession(rawSysop) {
  if (!rawSysop || !Array.isArray(rawSysop.sessions) || !rawSysop.sessions.length) {
    return rawSysop;
  }
  const active = activeSessionsOf(rawSysop);
  const want = getActiveSessionId();
  let cur = active.find((s) => s.id === want);
  if (!cur) {
    cur = active[0];
    state.activeSysopSession = cur.id;
  }
  return {
    ...rawSysop,
    state: cur.state === 'sleeping' ? 'idle' : cur.state,
    sleeping: Boolean(cur.sleeping),
    sentence: cur.sentence || '',
    error_code: cur.error_code || '',
    goal_id: cur.goal_id || '',
    pending: cur.pending || null,
    question: cur.question || null,
    queue: Array.isArray(cur.queue) ? cur.queue : [],
    queue_len: Number(cur.queue_len || 0),
    turns: turnsOf(rawSysop, cur),
    active_session: cur,
  };
}

export function cycleSysopSession(delta) {
  const list = activeSessionsOf(state.lastRawSysop);
  if (list.length <= 1) return;
  const idx = list.findIndex((s) => s.id === getActiveSessionId());
  const next = list[(Math.max(0, idx) + delta + list.length) % list.length];
  if (next) setActiveSessionId(next.id);
}

function dotStateOf(s) {
  if (!s) return 'idle';
  // the Sysop installed but not running: no session is ready (G30)
  if (state.sysopPanel && DOWN_PANELS.has(state.sysopPanel.name)) return 'down';
  if (s.state === 'working' || s.state === 'queued') return 'working';
  if (s.state === 'allow?' || s.state === 'sending') return 'waiting';
  if (s.sleeping || s.state === 'sleeping') return 'sleeping';
  return 'idle';
}

function stripMarkdown(text) {
  return String(text || '')
    .replace(/```[\s\S]*?```/g, ' ')
    .replace(/!\[([^\]]*)\]\([^)]*\)/g, '$1')
    .replace(/\[([^\]]+)\]\([^)]*\)/g, '$1')
    .replace(/`([^`]+)`/g, '$1')
    .replace(/(\*\*|__)(.*?)\1/g, '$2')
    .replace(/(\*|_)(.*?)\1/g, '$2')
    .replace(/~~(.*?)~~/g, '$1')
    .replace(/^\s{0,3}#{1,6}\s+/gm, '')
    .replace(/^\s*[-*+]\s+/gm, '')
    .replace(/\s+/g, ' ')
    .trim();
}

function lastPreviewOf(s) {
  if (s && typeof s.preview === 'string') return s.preview;
  const turns = Array.isArray(s && s.turns) ? s.turns : [];
  if (!turns.length) return '';
  const last = turns[turns.length - 1];
  return stripMarkdown(last.reply || last.prompt || '').slice(0, 72);
}

const GEAR_SVG = '<svg viewBox="0 0 24 24" width="13" height="13" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1Z"/></svg>';

let openMenuKind = null; // null | 'list' | 'options'
let showArchivedInRail = false;
let lastBarKey = '';
let lastRailKey = '';
let outsideListenerBound = false;

function bindOutsideClose() {
  if (outsideListenerBound || typeof document === 'undefined') return;
  outsideListenerBound = true;
  document.addEventListener('click', (e) => {
    if (!openMenuKind) return;
    if (dom.sysopSessionBarEl && dom.sysopSessionBarEl.contains(e.target)) return;
    openMenuKind = null;
    lastBarKey = '';
    if (state.lastRawSysop && typeof actions.renderSysop === 'function') actions.renderSysop(state.lastRawSysop);
  });
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && openMenuKind) {
      openMenuKind = null;
      lastBarKey = '';
      if (state.lastRawSysop && typeof actions.renderSysop === 'function') actions.renderSysop(state.lastRawSysop);
    }
  });
}

function toggleMenu(kind) {
  openMenuKind = openMenuKind === kind ? null : kind;
  lastBarKey = '';
  if (state.lastRawSysop && typeof actions.renderSysop === 'function') actions.renderSysop(state.lastRawSysop);
}

function buildListDropdown(active, archived, cur) {
  const menu = document.createElement('div');
  menu.className = 'sysop-sess-menu';
  menu.addEventListener('click', (e) => e.stopPropagation());

  const sec = document.createElement('div');
  sec.className = 'sysop-sess-menu-sec';
  sec.textContent = t('sysop.sess_active_list');
  menu.appendChild(sec);

  for (const s of active) {
    const row = document.createElement('button');
    row.type = 'button';
    row.className = `sysop-sess-menu-row${s.id === cur.id ? ' is-on' : ''}`;
    row.dataset.session = s.id;
    const left = document.createElement('span');
    left.className = 'sysop-sess-menu-left';
    const dot = document.createElement('span');
    dot.className = 'sysop-sess-dot';
    dot.dataset.state = dotStateOf(s);
    const nm = document.createElement('span');
    nm.textContent = sessionDisplayName(s);
    left.append(dot, nm);
    row.appendChild(left);
    if (s.scope && s.scope !== 'all') {
      const sc = document.createElement('span');
      sc.className = 'sysop-sess-menu-meta';
      sc.textContent = s.scope.replace(/^repo\//, '');
      row.appendChild(sc);
    }
    row.addEventListener('click', () => setActiveSessionId(s.id));
    menu.appendChild(row);
  }

  if (archived.length) {
    const div = document.createElement('div');
    div.className = 'sysop-sess-menu-div';
    menu.appendChild(div);
    const aSec = document.createElement('div');
    aSec.className = 'sysop-sess-menu-sec';
    aSec.textContent = `${t('sysop.sess_archived')} (${archived.length})`;
    menu.appendChild(aSec);
    for (const a of archived) {
      const row = document.createElement('div');
      row.className = 'sysop-sess-menu-arch';
      const nm = document.createElement('span');
      nm.textContent = sessionDisplayName(a);
      const rest = document.createElement('button');
      rest.type = 'button';
      rest.className = 'sysop-rail-restore';
      rest.textContent = t('sysop.sess_unarchive');
      rest.addEventListener('click', () => {
        openMenuKind = null;
        archiveSessionApi(a.id, false, sessionDisplayName(a));
      });
      row.append(nm, rest);
      menu.appendChild(row);
    }
  }

  const div2 = document.createElement('div');
  div2.className = 'sysop-sess-menu-div';
  menu.appendChild(div2);

  const addRow = document.createElement('button');
  addRow.type = 'button';
  addRow.className = 'sysop-sess-menu-row is-accent';
  addRow.textContent = `+ ${t('sysop.sess_new')}`;
  addRow.addEventListener('click', () => {
    openMenuKind = null;
    lastBarKey = '';
    openNewSessionPopover();
  });
  menu.appendChild(addRow);
  return menu;
}

function buildOptionsDropdown(cur) {
  const menu = document.createElement('div');
  menu.className = 'sysop-sess-menu is-right';
  menu.addEventListener('click', (e) => e.stopPropagation());

  const sec = document.createElement('div');
  sec.className = 'sysop-sess-menu-sec';
  sec.textContent = sessionDisplayName(cur);
  menu.appendChild(sec);

  const info = document.createElement('div');
  info.className = 'sysop-sess-menu-info';
  info.innerHTML = `<div class="sysop-sess-info-line"><span></span><span class="sysop-sess-info-val"></span></div><div class="sysop-sess-info-line"><span></span><span class="sysop-sess-info-val"></span></div>`;
  const lines = info.querySelectorAll('.sysop-sess-info-line');
  lines[0].children[0].textContent = t('sysop.sess_scope');
  lines[0].children[1].textContent = cur.scope === 'all' ? t('sysop.sess_scope_all') : cur.scope;
  lines[1].children[0].textContent = t('sysop.sess_autonomy');
  lines[1].children[1].textContent = cur.autonomy ? autonomyWord(cur.autonomy) : t('sysop.sess_autonomy_inherit');
  menu.appendChild(info);

  const clearRow = document.createElement('button');
  clearRow.type = 'button';
  clearRow.className = 'sysop-sess-menu-row';
  clearRow.textContent = `↺ ${t('sysop.sess_clear')}`;
  clearRow.addEventListener('click', async () => {
    openMenuKind = null;
    lastBarKey = '';
    if (state.lastRawSysop && typeof actions.renderSysop === 'function') actions.renderSysop(state.lastRawSysop);
    const r = await boxFetch('/api/sysop/new', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ session: cur.id }),
    }).catch(() => null);
    if (!r || !r.ok) {
      showTermToast(errorText(r ? await r.json().catch(() => ({})) : {}, t('errors.session_update_failed')), 'error', 4000);
      return;
    }
    showTermToast(t('sysop.sess_cleared_toast', { name: sessionDisplayName(cur) }));
  });
  menu.appendChild(clearRow);

  if (cur.id !== 'default') {
    const div = document.createElement('div');
    div.className = 'sysop-sess-menu-div';
    menu.appendChild(div);
    const archRow = document.createElement('button');
    archRow.type = 'button';
    archRow.className = 'sysop-sess-menu-row is-danger';
    archRow.textContent = t('sysop.sess_archive');
    archRow.addEventListener('click', () => {
      openMenuKind = null;
      lastBarKey = '';
      archiveSessionApi(cur.id, true, sessionDisplayName(cur));
    });
    menu.appendChild(archRow);
  }
  return menu;
}

export function renderSysopSessions(rawSysop, projected) {
  if (!rawSysop || typeof document === 'undefined') return;
  bindOutsideClose();
  const active = activeSessionsOf(rawSysop);
  const archived = archivedSessionsOf(rawSysop);
  const cur = (projected && projected.active_session) || active[0];

  // 1. Option A bar: [● session ▾] on left (or static title in Focus Mode), [⚙ Options] [+] on right
  const bar = dom.sysopSessionBarEl;
  if (bar) {
    const key = JSON.stringify([cur.id, cur.scope, cur.autonomy, openMenuKind, active.map((s) => [s.id, s.name, dotStateOf(s)]), archived.map((a) => a.id)]);
    if (key !== lastBarKey) {
      lastBarKey = key;
      bar.textContent = '';

      // Left: dropdown trigger (Docked/Mobile) + static focus title (Focus Mode)
      const leftWrap = document.createElement('div');
      leftWrap.className = 'sysop-sess-left';

      const dropBtn = document.createElement('button');
      dropBtn.type = 'button';
      dropBtn.className = `sysop-sess-dropdown${openMenuKind === 'list' ? ' is-open' : ''}`;
      dropBtn.setAttribute('aria-haspopup', 'menu');
      dropBtn.setAttribute('aria-expanded', openMenuKind === 'list' ? 'true' : 'false');
      const dot = document.createElement('span');
      dot.className = 'sysop-sess-dot';
      dot.dataset.state = dotStateOf(cur);
      const nameSpan = document.createElement('span');
      nameSpan.className = 'sysop-sess-dropdown-name';
      nameSpan.textContent = sessionDisplayName(cur);
      const chev = document.createElement('span');
      chev.className = 'sysop-sess-chev';
      chev.textContent = '▾';
      dropBtn.append(dot, nameSpan);
      if (active.length > 1) {
        const cnt = document.createElement('span');
        cnt.className = 'sysop-sess-count';
        cnt.textContent = String(active.length);
        dropBtn.appendChild(cnt);
      }
      dropBtn.appendChild(chev);
      dropBtn.addEventListener('click', (e) => {
        e.stopPropagation();
        toggleMenu('list');
      });
      leftWrap.appendChild(dropBtn);

      // Focus-mode static header label (rail already lists sessions on left)
      const focusTitle = document.createElement('div');
      focusTitle.className = 'sysop-sess-focus-title';
      const fDot = document.createElement('span');
      fDot.className = 'sysop-sess-dot';
      fDot.dataset.state = dotStateOf(cur);
      const fName = document.createElement('strong');
      fName.textContent = sessionDisplayName(cur);
      focusTitle.append(fDot, fName);
      if (cur.scope && cur.scope !== 'all') {
        const chip = document.createElement('span');
        chip.className = 'sysop-sess-chip';
        chip.textContent = cur.scope.replace(/^repo\//, '');
        focusTitle.appendChild(chip);
      }
      leftWrap.appendChild(focusTitle);

      // Right: explicit [⚙ Options] + [+]
      const rightWrap = document.createElement('div');
      rightWrap.className = 'sysop-sess-right';

      const optBtn = document.createElement('button');
      optBtn.type = 'button';
      optBtn.className = `sysop-sess-opt-btn${openMenuKind === 'options' ? ' is-open' : ''}`;
      optBtn.setAttribute('aria-haspopup', 'menu');
      optBtn.setAttribute('aria-expanded', openMenuKind === 'options' ? 'true' : 'false');
      optBtn.innerHTML = GEAR_SVG;
      const optLbl = document.createElement('span');
      optLbl.textContent = t('sysop.sess_options');
      optBtn.appendChild(optLbl);
      optBtn.addEventListener('click', (e) => {
        e.stopPropagation();
        toggleMenu('options');
      });

      const addBtn = document.createElement('button');
      addBtn.type = 'button';
      addBtn.className = 'sysop-sess-add';
      addBtn.title = t('sysop.sess_new');
      addBtn.setAttribute('aria-label', t('sysop.sess_new'));
      addBtn.textContent = '+';
      addBtn.addEventListener('click', (e) => {
        e.stopPropagation();
        openMenuKind = null;
        openNewSessionPopover();
      });

      rightWrap.append(optBtn, addBtn);
      bar.append(leftWrap, rightWrap);

      if (openMenuKind === 'list') bar.appendChild(buildListDropdown(active, archived, cur));
      if (openMenuKind === 'options') bar.appendChild(buildOptionsDropdown(cur));
    }
  }

  // 2. Focus Mode left rail (2-pane serene chat list)
  const rail = dom.sysopFocusRailEl;
  if (rail) {
    const rKey = JSON.stringify([cur.id, showArchivedInRail, active.map((s) => [s.id, s.name, s.scope, dotStateOf(s), lastPreviewOf(s)]), archived.map((s) => [s.id, s.name])]);
    if (rKey !== lastRailKey) {
      lastRailKey = rKey;
      rail.textContent = '';

      const newBtn = document.createElement('button');
      newBtn.type = 'button';
      newBtn.className = 'sysop-rail-new';
      newBtn.textContent = `+ ${t('sysop.sess_new')}`;
      newBtn.addEventListener('click', () => openNewSessionPopover());
      rail.appendChild(newBtn);

      const list = document.createElement('div');
      list.className = 'sysop-rail-list';
      for (const s of active) {
        const item = document.createElement('button');
        item.type = 'button';
        item.className = `sysop-rail-item${s.id === cur.id ? ' is-on' : ''}`;
        item.dataset.session = s.id;
        const top = document.createElement('div');
        top.className = 'sysop-rail-top';
        const left = document.createElement('span');
        left.className = 'sysop-rail-name';
        const dot = document.createElement('span');
        dot.className = 'sysop-sess-dot';
        dot.dataset.state = dotStateOf(s);
        const nm = document.createElement('span');
        nm.textContent = sessionDisplayName(s);
        left.append(dot, nm);
        top.appendChild(left);
        if (s.scope && s.scope !== 'all') {
          const sc = document.createElement('span');
          sc.className = 'sysop-rail-scope';
          sc.textContent = s.scope.replace(/^repo\//, '');
          top.appendChild(sc);
        }
        item.appendChild(top);
        const prev = lastPreviewOf(s);
        if (prev) {
          const p = document.createElement('div');
          p.className = 'sysop-rail-preview';
          p.textContent = prev;
          item.appendChild(p);
        }
        item.addEventListener('click', () => setActiveSessionId(s.id));
        list.appendChild(item);
      }
      rail.appendChild(list);

      if (archived.length) {
        const archWrap = document.createElement('div');
        archWrap.className = 'sysop-rail-archived';
        const archBtn = document.createElement('button');
        archBtn.type = 'button';
        archBtn.className = 'sysop-rail-arch-toggle';
        archBtn.setAttribute('aria-expanded', String(showArchivedInRail));
        archBtn.append(glyph(showArchivedInRail), document.createTextNode(` ${t('sysop.sess_archived')} (${archived.length})`));
        archBtn.addEventListener('click', () => {
          showArchivedInRail = !showArchivedInRail;
          lastRailKey = '';
          renderSysopSessions(state.lastRawSysop, projected);
        });
        archWrap.appendChild(archBtn);
        if (showArchivedInRail) {
          for (const a of archived) {
            const row = document.createElement('div');
            row.className = 'sysop-rail-arch-row';
            const nm = document.createElement('span');
            nm.textContent = sessionDisplayName(a);
            const rest = document.createElement('button');
            rest.type = 'button';
            rest.className = 'sysop-rail-restore';
            rest.textContent = t('sysop.sess_unarchive');
            rest.addEventListener('click', () => archiveSessionApi(a.id, false, sessionDisplayName(a)));
            row.append(nm, rest);
            archWrap.appendChild(row);
          }
        }
        rail.appendChild(archWrap);
      }
    }
  }

  // 3. Composer placeholder reflects active session when non-default
  if (dom.goalInputEl && cur) {
    dom.goalInputEl.placeholder = cur.id === 'default'
      ? t('page.goal_placeholder')
      : t('sysop.sess_placeholder', { name: sessionDisplayName(cur) });
  }
}

export function openNewSessionPopover() {
  const wrap = document.createElement('div');
  wrap.className = 'sysop-sess-modal';
  wrap.innerHTML = `
    <div class="spop-head"><span class="spop-title"></span></div>
    <p class="sysop-sess-modal-sub"></p>
    <div class="sysop-sess-field">
      <label for="sb-new-sess-name"></label>
      <input type="text" id="sb-new-sess-name" maxlength="40" autocomplete="off">
    </div>
    <div class="sysop-sess-field">
      <label for="sb-new-sess-scope"></label>
      <input type="text" id="sb-new-sess-scope" maxlength="240" autocomplete="off">
    </div>
    <button type="button" class="sysop-sess-adv-btn" id="sb-new-sess-adv-btn"></button>
    <div class="sysop-sess-field hidden" id="sb-new-sess-adv">
      <label for="sb-new-sess-aut"></label>
      <select id="sb-new-sess-aut">
        <option value="inherit"></option>
        <option value="full-auto">full-auto</option>
        <option value="auto">auto</option>
        <option value="confirm-risky">confirm-risky</option>
        <option value="confirm-all">confirm-all</option>
      </select>
    </div>
    <div class="sysop-sess-modal-foot">
      <button type="button" class="sysop-sess-btn-ghost" id="sb-new-sess-cancel"></button>
      <button type="button" class="sysop-sess-btn-primary" id="sb-new-sess-ok"></button>
    </div>`;
  wrap.querySelector('.spop-title').textContent = t('sysop.sess_new');
  wrap.querySelector('.sysop-sess-modal-sub').textContent = t('sysop.sess_new_sub');
  const nameIn = wrap.querySelector('#sb-new-sess-name');
  wrap.querySelector('label[for="sb-new-sess-name"]').textContent = t('sysop.sess_name_label');
  nameIn.placeholder = t('sysop.sess_name_placeholder');
  const scopeIn = wrap.querySelector('#sb-new-sess-scope');
  wrap.querySelector('label[for="sb-new-sess-scope"]').textContent = t('sysop.sess_scope_label');
  scopeIn.placeholder = t('sysop.sess_scope_all');
  const advBtn = wrap.querySelector('#sb-new-sess-adv-btn');
  const advBox = wrap.querySelector('#sb-new-sess-adv');
  advBtn.textContent = '';
  advBtn.setAttribute('aria-expanded', 'false');
  advBtn.append(glyph(false), document.createTextNode(` ${t('sysop.sess_adv_options')}`));
  advBtn.addEventListener('click', () => setExpanded(advBtn, !advBox.classList.toggle('hidden')));
  wrap.querySelector('label[for="sb-new-sess-aut"]').textContent = t('sysop.sess_autonomy_label');
  const autSel = wrap.querySelector('#sb-new-sess-aut');
  autSel.options[0].textContent = t('sysop.sess_autonomy_inherit');
  for (const o of Array.from(autSel.options).slice(1)) o.textContent = autonomyWord(o.value);
  const btnCancel = wrap.querySelector('#sb-new-sess-cancel');
  const btnOk = wrap.querySelector('#sb-new-sess-ok');
  btnCancel.textContent = t('sysop.sess_cancel');
  btnOk.textContent = t('sysop.sess_create');

  const submit = async () => {
    const name = nameIn.value.trim();
    if (!name) { nameIn.focus(); return; }
    btnOk.disabled = true;
    try {
      const r = await boxFetch('/api/sysop/sessions', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ name, scope: scopeIn.value.trim() || 'all', autonomy: autSel.value }),
      });
      const data = await r.json().catch(() => ({}));
      if (!r.ok) {
        showTermToast(errorText(data, t('errors.session_create_failed')));
        btnOk.disabled = false;
        return;
      }
      closePopover();
      if (data.sysop) state.lastRawSysop = data.sysop;
      if (data.session && data.session.id) setActiveSessionId(data.session.id);
      showTermToast(t('sysop.sess_created', { name }));
    } catch (_) {
      btnOk.disabled = false;
    }
  };
  btnCancel.addEventListener('click', closePopover);
  btnOk.addEventListener('click', submit);
  nameIn.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); submit(); } });
  scopeIn.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); submit(); } });
  openPopover(wrap, null, { label: t('sysop.sess_new') });
  setTimeout(() => nameIn.focus(), 20);
}

async function archiveSessionApi(id, archived, displayName) {
  try {
    const r = await boxFetch(`/api/sysop/sessions/${encodeURIComponent(id)}/archive`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ archived }),
    });
    const data = await r.json().catch(() => ({}));
    if (!r.ok) {
      showTermToast(errorText(data, t('errors.session_update_failed')));
      return;
    }
    if (data.sysop) state.lastRawSysop = data.sysop;
    if (archived && getActiveSessionId() === id) setActiveSessionId('default');
    else if (!archived) setActiveSessionId(id);
    showTermToast(t(archived ? 'sysop.sess_archived_toast' : 'sysop.sess_restored_toast', { name: displayName }));
  } catch (_) {}
}
