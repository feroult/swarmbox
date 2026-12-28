// Git worktree status, repo grouping, collision/worktree/pending/repo popovers, merge/verify/push actions, and pin wake.

import { boxFetch } from './box-call.js';
import { state, dom, actions } from './state.js';
import { ICO_BRANCH_SVG, tabDisplayName } from './icons.js';
import { openPopover, closePopover, showTermToast, gitPopSig, refreshGitPopover } from './ui-chrome.js';
import { agentLocale } from './language.js';
import { t, has, errorText, relativeTime } from './i18n.js';
import { noteWtStatus, expireWtStatus } from './card-status.js';
import { repoGroupInfo } from './sidebar-order.js';
import { backgroundFetch } from './background.js';

const esc = (v) => String(v == null ? '' : v).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
// ' → Verify' / ' → Verify & Push' / '' for an after-merge choice.
const afterSuffix = (m) => (m === 'verify' ? ` → ${t('worktrees.after_verify')}` : m === 'verify_push' ? ` → ${t('worktrees.after_verify_push')}` : '');
// The same choice in a spoken name (', then verify'): the arrow and the hint beside it would read as one word ("Merge → Verifymain").
const afterSpoken = (m) => (m === 'verify' ? `, ${t('worktrees.aria_then_verify')}` : m === 'verify_push' ? `, ${t('worktrees.aria_then_verify_push')}` : '');

// The words of a failed worktree call: the codes this popover words itself (worktrees.err_<code>, with the parameters the box
// sent: base, worktree, hook, line, operation), else the shared error words, else fallback.
const OPS = ['rebase', 'merge', 'cherry-pick', 'revert', 'bisect'];
export function wtErrorText(d, fallback = '') {
  const code = d && typeof d.error === 'string' ? d.error : '';
  if (code && has(`worktrees.err_${code}`)) {
    const op = d.operation && OPS.includes(d.operation) ? t(`worktrees.op_${d.operation.replace('-', '_')}`) : (d.operation || '');
    return t(`worktrees.err_${code}`, { base: d.base || '', worktree: d.worktree || '', hook: d.hook || '', line: d.line || '', operation: op,
      upstream: d.upstream || '', files: Array.isArray(d.files) ? d.files.join(', ') : '' });
  }
  return errorText(d, fallback);
}

// Why Merge is not offered (status merge_block: detached, base gone, base checked out in another worktree), in words; '' when it is
export function mergeBlockText(st) {
  const b = st && st.merge_block;
  if (!b || !b.code || !has(`worktrees.block_${b.code}`)) return '';
  return t(`worktrees.block_${b.code}`, { base: b.base || st.base || '', worktree: b.worktree || '', sha: String(b.head || st.head || '').slice(0, 7) });
}

// A button that asks twice (an action that drops work or rewrites main): the first press arms it (its words say what the second
// press does, in the danger colours), the second runs it; it disarms by itself after ARM_MS.
const ARM_MS = 4000;
const ARMED_LOOK = 'background: rgba(229, 72, 77, 0.14); border-color: rgba(255, 107, 120, 0.4); color: #fda4af';
function armTwice(btn, armedText, run) {
  let timer = null;
  const idleText = btn.textContent;
  const disarm = () => {
    clearTimeout(timer);
    timer = null;
    btn.textContent = idleText;
    btn.style.cssText = '';
    btn.classList.remove('is-armed');
    btn.removeAttribute('aria-pressed');
  };
  btn.addEventListener('click', () => {
    if (timer) { disarm(); run(); return; }
    btn.textContent = armedText;
    btn.style.cssText = ARMED_LOOK;
    btn.classList.add('is-armed');
    btn.setAttribute('aria-pressed', 'true');
    timer = setTimeout(disarm, ARM_MS);
  });
}

// A merge button's accessible name is a sentence; its hint (the small mono text) is its description, said after a pause.
let hintSeq = 0;
function nameMergeButton(btn, name) {
  btn.setAttribute('aria-label', name);
  const hint = btn.querySelector('.spop-hint');
  if (!hint) return;
  if (!hint.id) hint.id = `spop-hint-${++hintSeq}`;
  btn.setAttribute('aria-describedby', hint.id);
}

// After a merge closed its tab: the focus goes to the card that took its place (the next one, else the one before), else to
// New agent, once the redraw has dropped the closed card and the tab shown instead has settled (its terminal takes the focus
// when it is revealed, which would leave the person in a shell they did not pick). order: the cards' tab ids before the merge.
function focusAfterTabClosed(termId, order) {
  const visible = (el) => el && el.getClientRects().length > 0;
  const cardFor = (id) => [...document.querySelectorAll('[data-row-for][data-place="card"]')].find((c) => c.dataset.rowFor === id);
  const i = order.indexOf(termId);
  const candidates = [...order.slice(i + 1), ...order.slice(0, Math.max(0, i)).reverse()];
  const settled = () => !cardFor(termId) && state.activeId !== termId
    && (!state.terminals.length || Boolean(document.querySelector('.term-pane.active:not(.hydrating)')));
  const started = Date.now();
  const step = () => {
    if (!settled() && Date.now() - started < 4000) { requestAnimationFrame(step); return; }
    const target = candidates.map(cardFor).find(visible)
      || [dom.btnNewAgent, dom.btnMobileNewAgent].find(visible);
    if (target) target.focus({ preventScroll: false });
  };
  requestAnimationFrame(step);
}

export function openCollisionPopover(ctx) {
  const col = ctx.collision || {};
  const frag = document.createDocumentFragment();
  const head = document.createElement('div');
  head.className = 'spop-head';
  head.innerHTML = `<span style="display:inline-flex;align-items:center;gap:6px">${ICO_BRANCH_SVG}<span>${esc(t('worktrees.collision_title', { repo: col.repo_name || t('worktrees.repo_fallback') }))}</span></span><span class="spop-badge">${esc(col.branch || 'HEAD')}</span>`;
  const sub = document.createElement('div');
  sub.className = 'spop-sub';
  const n = (col.active_tabs && col.active_tabs.length) || 1;
  sub.textContent = t('worktrees.collision_sub', { n });

  const btnWt = document.createElement('button');
  btnWt.type = 'button';
  btnWt.className = 'spop-btn primary';
  btnWt.innerHTML = `<span style="display:inline-flex;align-items:center;gap:7px">${ICO_BRANCH_SVG}<span>${esc(t('worktrees.new_worktree'))}</span></span><span class="spop-hint">Enter ↵</span>`;
  btnWt.addEventListener('click', () => {
    closePopover();
    if (ctx.kind === 'pin') wakePin(ctx.pinId, 'new');
    else if (typeof actions.spawnTab === 'function') actions.spawnTab(ctx.preset || 'agent', { cwd: ctx.cwd, agent: ctx.agent, worktree_choice: 'new', context: ctx.context, view: ctx.view });
  });

  const meta = document.createElement('div');
  meta.className = 'spop-meta';
  const isolated = t('worktrees.isolated_branch', { branch: col.branch || 'HEAD' });
  meta.textContent = ctx.kind === 'pin'
    ? `${isolated} · ${t('worktrees.starts_fresh')}`
    : `${isolated}${state.worktreePrefs.copy_env ? ` · ${t('worktrees.copies_env')}` : ''}`;

  const btnSame = document.createElement('button');
  btnSame.type = 'button';
  btnSame.className = 'spop-btn secondary';
  btnSame.innerHTML = `<span>${esc(t('worktrees.same_folder'))}</span><span class="spop-hint">${ctx.kind === 'pin' ? '--continue' : esc(t('worktrees.hint_share'))}</span>`;
  btnSame.addEventListener('click', () => {
    closePopover();
    if (ctx.kind === 'pin') wakePin(ctx.pinId, 'same');
    else if (typeof actions.spawnTab === 'function') actions.spawnTab(ctx.preset || 'agent', { cwd: ctx.cwd, agent: ctx.agent, worktree_choice: 'same', context: ctx.context, view: ctx.view });
  });

  const links = document.createElement('div');
  links.className = 'spop-links';
  const mode = state.worktreePrefs.mode;
  links.innerHTML = `<span>${esc(t('worktrees.mode_label'))} <strong>${esc(['ask', 'auto', 'off'].includes(mode) ? t(`settings.worktree_mode_${mode}`) : mode)}</strong></span>`;
  const cfgLink = document.createElement('button');
  cfgLink.type = 'button';
  cfgLink.className = 'spop-link-btn';
  cfgLink.textContent = t('worktrees.change_in_settings');
  cfgLink.addEventListener('click', () => {
    closePopover();
    if (typeof actions.openSettings === 'function') actions.openSettings('box');
  });
  links.appendChild(cfgLink);

  frag.append(head, sub, btnWt, meta, btnSame, links);
  openPopover(frag);
}

export const MERGE_PREFS_KEY = 'swarmbox.mergePrefs.v1';

export function loadMergePrefs() {
  const def = { afterMerge: 'verify', squash: false, clean: true };
  try {
    const raw = localStorage.getItem(MERGE_PREFS_KEY);
    if (!raw) return def;
    const d = JSON.parse(raw);
    if (d && typeof d === 'object') {
      if (d.afterMerge === 'verify' || d.afterMerge === 'verify_push' || d.afterMerge === 'none') {
        def.afterMerge = d.afterMerge;
      }
      if (typeof d.squash === 'boolean') def.squash = d.squash;
      if (typeof d.clean === 'boolean') def.clean = d.clean;
    }
  } catch (_) {}
  return def;
}

export function saveMergePrefs(next) {
  try {
    localStorage.setItem(MERGE_PREFS_KEY, JSON.stringify({
      afterMerge: next.afterMerge,
      squash: Boolean(next.squash),
      clean: Boolean(next.clean),
    }));
  } catch (_) {}
}

export function buildAfterMergeSeg(initialVal, onChange) {
  const row = document.createElement('div');
  row.className = 'spop-seg-row';
  const lbl = document.createElement('span');
  lbl.className = 'spop-seg-label';
  lbl.textContent = t('worktrees.after_merge');
  const seg = document.createElement('div');
  seg.className = 'spop-seg';
  seg.setAttribute('role', 'radiogroup');
  seg.setAttribute('aria-label', t('worktrees.after_merge_aria'));
  const items = [
    { val: 'verify', label: t('worktrees.after_verify') },
    { val: 'verify_push', label: t('worktrees.after_verify_push') },
    { val: 'none', label: t('worktrees.after_none') },
  ];
  let cur = initialVal;
  const btns = [];
  const syncUi = () => {
    for (const b of btns) {
      const active = b.dataset.val === cur;
      b.classList.toggle('is-active', active);
      b.setAttribute('aria-checked', active ? 'true' : 'false');
    }
  };
  for (const it of items) {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = 'spop-seg-btn';
    b.dataset.val = it.val;
    b.setAttribute('role', 'radio');
    b.textContent = it.label;
    b.addEventListener('click', () => {
      if (cur === it.val) return;
      cur = it.val;
      syncUi();
      if (onChange) onChange(cur);
    });
    btns.push(b);
    seg.appendChild(b);
  }
  syncUi();
  row.append(lbl, seg);
  return { row, getVal: () => cur };
}

export function formatHandoffToast(data, fallback) {
  const h = data && data.handoff;
  if (!h) return fallback;
  const willPush = h.push !== false;
  if (h.mode === 'agent') {
    const title = h.title || t('worktrees.main_agent');
    return t(willPush ? 'worktrees.handoff_agent_push' : 'worktrees.handoff_agent_verify', { title });
  }
  if (h.mode === 'backend_verify') {
    const cmd = h.cmd || t('worktrees.checks');
    return t(willPush ? 'worktrees.handoff_backend_push' : 'worktrees.handoff_backend_verify', { cmd });
  }
  if (h.mode === 'manual_push') {
    return t(willPush ? 'worktrees.handoff_manual_push' : 'worktrees.handoff_manual_verify');
  }
  return fallback;
}

// Main brought up to its upstream by the box (fetch, then fast-forward only): no agent, nothing to resolve. The popover stays open
// and reads the state again (a branch merged by a pull request then shows as landed, ready to close).
function pullMainButton(repoRoot, base, upstream, n, cls) {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = cls;
  b.innerHTML = `<span>${esc(t('worktrees.pull_base', { base, upstream }))}</span><span class="spop-hint">${esc(t('worktrees.hint_ff', { n }))}</span>`;
  b.addEventListener('click', async () => {
    b.disabled = true;
    const d = await runMainRepoAction(repoRoot, 'pull', (r) => (r.up_to_date
      ? t('worktrees.pull_up_to_date', { base, upstream: r.upstream || upstream })
      : t('worktrees.pulled', { n: r.commits, base, upstream: r.upstream || upstream })));
    b.disabled = false;
    if (d) refreshGitPopover();
  });
  return b;
}

export async function runMainRepoAction(repoRoot, action, okMsg) {
  const r = await boxFetch('/api/worktrees/main/action', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ repo: repoRoot, action }),
  });
  const d = await r.json().catch(() => ({}));
  if (!r.ok) {
    showTermToast(wtErrorText(d, t('worktrees.action_failed', { action })), 'error', 8000);
    return null;
  }
  const msg = typeof okMsg === 'function' ? okMsg(d) : okMsg;
  if (msg) showTermToast(msg, 'ok');
  return d;
}

// ---- Push now: the job the server runs (phase, live output, result), shown on the main card and in the sidebar pill ----

// The push job of a repository status worth showing: a running push; a refused one while HEAD is still what was refused and
// its upstream does not have it yet (a push from a terminal that landed ends it); a done one while the branch is still level with what
// was pushed. null otherwise (or when the job is a check).
export function shownPushJob(rs) {
  const j = rs && rs.verify_job;
  if (!j || j.kind !== 'push') return null;
  if (j.state === 'pushing') return j;
  if (j.state === 'push_failed') return (!(rs.upstream && rs.ahead_origin === 0) && (!j.head_start || !rs.head || rs.head === j.head_start)) ? j : null;
  if (j.state === 'pushed') return (!(rs.ahead_origin > 0) && (!j.head || !rs.head || rs.head === j.head)) ? j : null;
  return null;
}

// 1:07, 0:05
function fmtDur(ms) {
  const sec = Math.max(0, Math.round(Number(ms || 0) / 1000));
  return `${Math.floor(sec / 60)}:${String(sec % 60).padStart(2, '0')}`;
}

// The last lines of the push's output that say something: not SwarmBox's own line, nor git's closing noise
function pushTail(job, n = 4) {
  const lines = String(job.output || '').split('\n').map((l) => l.trimEnd()).filter((l) => l.trim());
  const useful = lines.filter((l) => !/^(swarmbox: |hint: |error: failed to push)/.test(l));
  return useful.slice(-n);
}

// The box's elapsed time of a job: the push-job route gives it (the viewer's clock may differ from the box's)
function pushElapsed(job) {
  if (job.elapsed_ms != null) return job.elapsed_ms + (job.state === 'pushing' && job._seenAt ? Date.now() - job._seenAt : 0);
  return job.finished_at ? job.finished_at - job.started_at : null;
}

const pushWatch = new Map(); // repo root -> { job, toast }

function pushSectionFor(root) {
  if (!dom.popoverEl) return null;
  for (const el of dom.popoverEl.querySelectorAll('.spop-push')) if (el.dataset.repo === root) return el;
  return null;
}

// Follows a running push each second: refreshes its section of the popover in place, and when it ends re-renders the popover or,
// if the popover no longer shows it, says how it ended in a toast (toast: the person started it here).
export function followPush(root, { toast = false } = {}) {
  const live = pushWatch.get(root);
  if (live) { if (toast) live.toast = true; return; }
  const w = { job: null, toast };
  pushWatch.set(root, w);
  const tick = async (timed = false) => {
    let job = null;
    try {
      const url = `/api/worktrees/push-job?repo=${encodeURIComponent(root)}`;
      const r = await (timed ? backgroundFetch(url, { cache: 'no-store' }) : boxFetch(url, { cache: 'no-store' }));
      if (r.ok) job = await r.json();
    } catch (_) {}
    if (job) { job._seenAt = Date.now(); w.job = job; }
    const sec = pushSectionFor(root);
    if (job && sec && sec._ctx) sec.replaceWith(renderPushSection(job, sec._ctx.rs, sec._ctx.group));
    if (job && job.state === 'pushing') { setTimeout(() => tick(true), 1000); return; }
    pushWatch.delete(root);
    if (sec) { refreshGitPopover(); return; }
    if (!w.toast || !job) return;
    const branch = job.branch || 'main';
    if (job.state === 'pushed' && job.up_to_date) showTermToast(t('worktrees.push_nothing_toast', { branch, upstream: job.upstream || 'origin' }), 'ok');
    else if (job.state === 'pushed') showTermToast(t('worktrees.pushed_to_origin', { branch }), 'ok');
    else showTermToast(t('worktrees.push_refused_toast', { branch, reason: job.error || '' }), 'error', 8000);
  };
  tick();
}

function pushStep(cls, icon, text) {
  const el = document.createElement('div');
  el.className = `spop-push-step${cls ? ` is-${cls}` : ''}`;
  const ic = document.createElement('span');
  ic.className = 'spop-push-ic';
  ic.textContent = icon;
  const tx = document.createElement('span');
  tx.textContent = text;
  el.append(ic, tx);
  return el;
}

function renderPushSection(job, rs, group) {
  const sec = document.createElement('div');
  sec.className = 'spop-push';
  sec.dataset.repo = group.root;
  sec._ctx = { rs, group };
  const upstream = job.upstream || rs.upstream || 'origin';
  const elapsed = pushElapsed(job);

  const strip = document.createElement('div');
  strip.className = `spop-verify-strip is-${job.state === 'pushing' ? 'running' : job.state === 'pushed' ? 'pushed' : 'failed'}`;
  const left = document.createElement('span');
  left.className = 'spop-push-l';
  const lead = document.createElement('span');
  const txt = document.createElement('span');
  txt.className = 'spop-push-txt';
  if (job.state === 'pushing') {
    lead.className = 'spop-spin';
    lead.setAttribute('aria-hidden', 'true');
    txt.textContent = job.phase === 'hook' ? t('worktrees.push_phase_hook') : t('worktrees.push_phase_send', { upstream });
  } else if (job.state === 'pushed') {
    lead.textContent = '✓';
    const sent = !job.up_to_date && job.commits > 0;
    const what = sent ? t('worktrees.pushed_commits', { n: job.commits, upstream }) : t('worktrees.push_up_to_date', { upstream });
    txt.textContent = job.verified && sent ? `${t('worktrees.verified_pushed')} · ${what}` : what;
    txt.title = txt.textContent;
  } else {
    lead.textContent = '✕';
    txt.textContent = job.phase === 'hook' && job.hook ? t('worktrees.push_refused_hook') : t('worktrees.push_refused');
  }
  left.append(lead, txt);
  const range = job.from && job.head ? `${job.from}..${job.head}` : '';
  // with a hook the range goes on the "sent" step: the strip keeps room for what happened
  if (job.state === 'pushed' && range && !job.hook) {
    const sha = document.createElement('span');
    sha.className = 'spop-push-sha';
    sha.textContent = range;
    left.appendChild(sha);
  }
  strip.appendChild(left);
  const right = document.createElement('span');
  right.className = 'spop-push-r';
  if (elapsed != null) {
    const tm = document.createElement('span');
    tm.className = 'spop-push-tmr';
    tm.textContent = fmtDur(elapsed);
    right.appendChild(tm);
  }
  if (job.output) {
    const logBtn = document.createElement('button');
    logBtn.type = 'button';
    logBtn.className = 'spop-link-btn';
    logBtn.textContent = t('worktrees.view_log');
    logBtn.addEventListener('click', () => {
      closePopover();
      if (typeof actions.openLogInDrawer === 'function') {
        actions.openLogInDrawer(`${group.name} · ${t('worktrees.log_push')}`, job.hook || '', job.output || t('worktrees.no_output'));
      }
    });
    right.appendChild(logBtn);
  }
  strip.appendChild(right);
  sec.appendChild(strip);
  // up to date: the branch looked ahead (the local view of the upstream was behind), so say plainly that this push sent nothing
  if (job.state === 'pushed' && job.up_to_date) {
    const note = document.createElement('div');
    note.className = 'spop-meta';
    note.textContent = t('worktrees.push_nothing_sent', { upstream });
    sec.appendChild(note);
  }

  // The steps, when a hook runs first: what runs now, what comes next, how long each took. A push that found the upstream up to date has
  // none: git ran the hook with nothing to check and sent nothing, so "hook 0:00 · sent 0:00" would tell of work that did not happen.
  if (job.hook && !(job.state === 'pushed' && job.up_to_date)) {
    const steps = document.createElement('div');
    steps.className = 'spop-push-steps';
    const hookMs = job.hook_ms;
    const sendMs = hookMs != null && job.finished_at ? job.finished_at - job.started_at - hookMs : null;
    const n = rs.ahead_origin > 0 ? rs.ahead_origin : (job.commits || 0);
    if (job.state === 'pushing' && job.phase === 'hook') {
      steps.append(pushStep('now', '●', t('worktrees.push_step_hook', { hook: job.hook })),
        pushStep('', '○', t('worktrees.push_step_send', { n, upstream })));
    } else if (job.state === 'pushing') {
      steps.append(pushStep('done', '✓', hookMs != null ? t('worktrees.push_step_hook_done', { time: fmtDur(hookMs) }) : t('worktrees.push_step_hook', { hook: job.hook })),
        pushStep('now', '●', t('worktrees.push_step_send', { n, upstream })));
    } else if (job.state === 'pushed') {
      steps.append(pushStep('done', '✓', t('worktrees.push_step_hook_done', { time: fmtDur(hookMs) })),
        pushStep('done', '✓', `${t('worktrees.push_step_sent', { time: fmtDur(sendMs) })}${range ? ` · ${range}` : ''}`));
    } else if (job.phase === 'hook') {
      steps.append(pushStep('bad', '✕', t('worktrees.push_step_hook', { hook: job.hook })));
    }
    if (steps.childNodes.length) sec.appendChild(steps);
  }

  // What the hook or git printed last: progress while it runs, the reason when it was refused
  if (job.state !== 'pushed') {
    const lines = pushTail(job);
    if (job.state === 'push_failed' && !lines.length && job.error) lines.push(job.error);
    if (lines.length) {
      const tail = document.createElement('div');
      tail.className = `spop-push-tail${job.state === 'push_failed' ? ' is-failed' : ''}`;
      for (const line of lines) {
        const ln = document.createElement('div');
        ln.textContent = line;
        ln.title = line;
        tail.appendChild(ln);
      }
      sec.appendChild(tail);
    }
  }

  if (job.state === 'push_failed' && rs.main_agent) {
    const fix = document.createElement('button');
    fix.type = 'button';
    fix.className = 'spop-btn primary spop-btn-sm';
    fix.textContent = t('worktrees.ask_agent_fix');
    fix.addEventListener('click', async () => {
      closePopover();
      await runMainRepoAction(group.root, 'fix_push', t('worktrees.asked_fix_push'));
    });
    sec.appendChild(fix);
  }
  return sec;
}

function deleteTab(termId) {
  return boxFetch(`/api/tabs/${encodeURIComponent(termId)}`, { method: 'DELETE' });
}

// Every close button goes through here: an agent in a worktree that still holds work (uncommitted changes or
// commits ahead) opens the worktree popover to decide what to do with it; anything else closes at once, unless opts.arm, asked
// just before, says this press only arms the button (a tab mid-turn: tabs.js closeTab).
export async function requestCloseTab(termId, opts = {}) {
  const close = () => (typeof opts.arm === 'function' && opts.arm() ? null : deleteTab(termId));
  const term = state.terminals.find((x) => x.address === termId);
  if (!term || !term.labels || !term.labels['swarmbox.worktree']) return close();
  const pinId = term.labels['swarmbox.pin_id'];
  const pin = pinId ? (state.pins || []).find((p) => p.id === pinId) : null;
  if (pin && !pin.auto) return close(); // a manual pin parks and keeps its worktree
  let st = null;
  try {
    const r = await boxFetch(`/api/tabs/${encodeURIComponent(termId)}/worktree`);
    if (r.ok) st = await r.json();
  } catch (_) {}
  if (!st || (!st.dirty && !(st.ahead > 0))) return close();
  return openWorktreePopover(termId, { closing: true, status: st });
}

// The rows under a merge button: what follows the merge (seg), Squash and, unless the tab is closing anyway, Close & remove.
// Each change is saved as the merge preference and calls onChange.
function buildMergeOptionRows(mPrefs, closing, onChange) {
  const segCtrl = buildAfterMergeSeg(mPrefs.afterMerge, (val) => {
    mPrefs.afterMerge = val;
    saveMergePrefs(mPrefs);
    onChange();
  });
  const checksRow = document.createElement('div');
  checksRow.className = 'spop-opts-row';
  const mkCheck = (key, text) => {
    const label = document.createElement('label');
    label.className = 'spop-check';
    const chk = document.createElement('input');
    chk.type = 'checkbox';
    chk.checked = Boolean(mPrefs[key]);
    chk.addEventListener('change', () => {
      mPrefs[key] = chk.checked;
      saveMergePrefs(mPrefs);
      onChange();
    });
    const span = document.createElement('span');
    span.textContent = text;
    label.append(chk, span);
    return { label };
  };
  checksRow.append(mkCheck('squash', t('worktrees.opt_squash')).label);
  // Closing already means the tab goes away, so the merge always cleans up
  if (closing) return [segCtrl.row, checksRow];
  const clean = mkCheck('clean', t('worktrees.opt_clean')).label;
  checksRow.append(clean);
  // what Close & remove does, where it sits
  const hint = document.createElement('div');
  hint.className = 'spop-meta';
  hint.id = `spop-hint-${++hintSeq}`;
  hint.textContent = t('worktrees.opt_clean_hint');
  clean.querySelector('input').setAttribute('aria-describedby', hint.id);
  return [segCtrl.row, checksRow, hint];
}

// The merge request body for the merge preferences (POST /api/worktrees/merge, then_merge of /api/worktrees/commit).
function mergeRequestOpts(mPrefs, closing) {
  return {
    clean: Boolean(mPrefs.clean || closing),
    squash: Boolean(mPrefs.squash),
    verify: mPrefs.afterMerge === 'verify' || mPrefs.afterMerge === 'verify_push',
    push: mPrefs.afterMerge === 'verify_push',
  };
}

export async function openWorktreePopover(termId, opts = {}) {
  const refresh = opts.refresh || null;
  const closing = !!opts.closing;
  const term = state.terminals.find((x) => x.address === termId);
  if (!term) return;
  if (!refresh && !opts.status) {
    const loading = document.createElement('div');
    loading.className = 'spop-sub';
    loading.textContent = t('worktrees.checking_status');
    openPopover(loading);
  }

  let st = opts.status || null;
  if (!st) try {
    // the 4-s refresh of an open popover is a timer's: a background request (background.js); a failure of it keeps what shows
    const url = `/api/tabs/${encodeURIComponent(termId)}/worktree`;
    const r = await (refresh ? backgroundFetch(url) : boxFetch(url));
    st = await r.json();
    if (!r.ok) throw new Error(errorText(st, t('worktrees.not_a_worktree')));
  } catch (err) {
    if (refresh) return;
    const box = document.createDocumentFragment();
    const errHead = document.createElement('div');
    errHead.className = 'spop-head';
    errHead.innerHTML = `<span style="display:inline-flex;align-items:center;gap:6px">${ICO_BRANCH_SVG}<span>${esc(t('worktrees.unavailable_title'))}</span></span><span class="wt-kbd desktop-only">Esc</span>`;
    const m = document.createElement('div');
    m.className = 'spop-sub';
    m.textContent = err.message || t('worktrees.unavailable_body');
    const c = document.createElement('button');
    c.type = 'button';
    c.className = 'spop-btn secondary';
    c.textContent = t('worktrees.close');
    c.addEventListener('click', closePopover);
    box.append(errHead, m, c);
    openPopover(box);
    return;
  }

  noteWtStatus(termId, st); // the card's work chip follows what the popover read
  let repoSt = (st.repo_root && state.repoStatuses[st.repo_root]) || null;
  if (st.repo_root) {
    try {
      const rr = await boxFetch(`/api/worktrees/repo-status?repo=${encodeURIComponent(st.repo_root)}`, { cache: 'no-store' });
      if (rr.ok) repoSt = await rr.json();
    } catch (_) {}
  }
  const sig = gitPopSig([st, repoSt]);
  if (refresh && (state.gitPopRefresh !== refresh || !state.popoverOpen || refresh.sig === sig)) return;
  const mainAgent = (repoSt && repoSt.main_agent) || null;
  const verifyCmd = st.verify_cmd || (repoSt && repoSt.verify_cmd) || '';
  const behindSuffix = (!st.dirty && st.behind > 0) ? ` · ${t('worktrees.behind_base', { n: st.behind, base: st.base })}` : '';
  // main can be brought up to its upstream by fast-forward: on the base, no tracked change, no commit of its own, behind it
  const canPullMain = Boolean(st.repo_root && st.main_upstream && st.main_branch === st.base && !st.main_dirty
    && !(st.main_ahead_origin > 0) && st.main_behind_origin > 0);

  const frag = document.createDocumentFragment();
  const head = document.createElement('div');
  head.className = 'spop-head';
  const block = mergeBlockText(st);
  const conflict = !st.can_merge && !st.merge_block;
  const badgeCls = st.dirty || !st.can_merge || st.main_dirty ? 'warn' : 'ok';
  const badgeTxt = t(st.dirty ? 'worktrees.badge_dirty' : st.base_missing ? 'worktrees.badge_base_missing' : conflict ? 'worktrees.badge_conflict'
    : st.ahead > 0 ? 'worktrees.badge_clean' : 'worktrees.badge_empty');
  const headLeft = document.createElement('span');
  headLeft.style.cssText = 'display:inline-flex;align-items:center;gap:6px;min-width:0';
  headLeft.innerHTML = `${ICO_BRANCH_SVG}<span></span>`;
  headLeft.querySelector('span').textContent = st.branch
    ? `${st.branch} → ${st.base}`
    : t('worktrees.detached_at', { sha: String(st.head || '').slice(0, 7), base: st.base });
  const headBadge = document.createElement('span');
  headBadge.className = `spop-badge ${badgeCls}`;
  headBadge.textContent = badgeTxt;
  head.append(headLeft, headBadge);

  const sub = document.createElement('div');
  sub.className = 'spop-sub';
  const aheadTxt = `${t('worktrees.commits_ahead', { n: st.ahead })}${behindSuffix}`;
  if (st.dirty) {
    sub.textContent = t('worktrees.uncommitted_in_worktree', { n: st.uncommitted_count });
  } else if (st.base_missing) {
    sub.textContent = t('worktrees.base_missing_sub', { base: st.base });
  } else if (st.ahead === 0 && st.landed_in && st.landed_in !== st.base) {
    sub.textContent = t('worktrees.already_in', { ref: st.landed_in });
  } else if (st.ahead === 0) {
    sub.textContent = t('worktrees.no_commits_ahead', { base: st.base, behind: behindSuffix });
  } else if (block) {
    sub.textContent = aheadTxt;
  } else if (st.landed_upstream) {
    sub.textContent = `${aheadTxt} · ${t('worktrees.landed_upstream_sub', { base: st.base, upstream: st.base_upstream })}`;
  } else if (!st.can_merge) {
    const files = (st.conflict_files || []).join(', ') || t('worktrees.files_fallback');
    sub.textContent = `${aheadTxt} · ${t('worktrees.conflict_with_in', { base: st.base, files })}`;
  } else if (st.main_dirty) {
    sub.textContent = `${aheadTxt} · ${t('worktrees.base_uncommitted', { base: st.base })}`;
  } else {
    sub.textContent = `${aheadTxt} · ${t('worktrees.zero_conflicts')}`;
  }

  frag.append(head, sub);
  if (closing) {
    const note = document.createElement('div');
    note.className = 'spop-sub spop-closing-note';
    note.textContent = t('worktrees.closing_note');
    frag.appendChild(note);
  }

  // Rich preview block (commits + diff stat + View diff) when ahead > 0
  if (st.ahead > 0 && ((Array.isArray(st.commits) && st.commits.length > 0) || st.diff_stat)) {
    const preview = document.createElement('div');
    preview.className = 'spop-wt-preview';

    if (Array.isArray(st.commits) && st.commits.length > 0) {
      const cList = document.createElement('div');
      cList.className = 'spop-commit-list';
      const shown = st.commits.slice(0, 4);
      for (const c of shown) {
        const row = document.createElement('div');
        row.className = 'spop-commit-row';
        const sha = document.createElement('span');
        sha.className = 'spop-commit-sha';
        sha.textContent = String(c.sha || '').slice(0, 7);
        const subj = document.createElement('span');
        subj.className = 'spop-commit-subj';
        subj.textContent = c.subject || '';
        subj.title = c.subject || '';
        row.append(sha, subj);
        if (c.time || c.rel_time) {
          const tm = document.createElement('span');
          tm.className = 'spop-commit-time';
          tm.textContent = c.time ? relativeTime(c.time) : c.rel_time;
          row.appendChild(tm);
        }
        cList.appendChild(row);
      }
      if (st.commits.length > 4) {
        const more = document.createElement('div');
        more.className = 'spop-commit-more';
        more.textContent = t('worktrees.more_commits', { n: st.commits.length - 4 });
        cList.appendChild(more);
      }
      preview.appendChild(cList);
    }

    const statRow = document.createElement('div');
    statRow.className = 'spop-diff-stat';
    const statTxt = document.createElement('span');
    const ds = st.diff_stat;
    if (ds && typeof ds.files === 'number') {
      const filesLabel = esc(t('worktrees.files_count', { n: ds.files }));
      statTxt.innerHTML = `${filesLabel} · <span class="spop-stat-add">+${ds.insertions || 0}</span> <span class="spop-stat-del">-${ds.deletions || 0}</span>`;
    } else {
      statTxt.textContent = t('worktrees.commits_ahead', { n: st.ahead });
    }
    const diffBtn = document.createElement('button');
    diffBtn.type = 'button';
    diffBtn.className = 'spop-link-btn';
    diffBtn.textContent = t('worktrees.view_diff');
    diffBtn.addEventListener('click', () => {
      closePopover();
      if (typeof actions.openDiffInDrawer === 'function') actions.openDiffInDrawer(st.path, `${st.branch} vs ${st.base}`);
    });
    statRow.append(statTxt, diffBtn);
    preview.appendChild(statRow);
    frag.appendChild(preview);
  }

  if (st.merge_queued) {
    const queued = document.createElement('div');
    queued.className = 'spop-sub spop-queued-note';
    queued.textContent = t('worktrees.merge_queued', { base: st.base });
    const cancelQ = document.createElement('button');
    cancelQ.type = 'button';
    cancelQ.className = 'spop-link-btn';
    cancelQ.textContent = t('worktrees.cancel_merge');
    cancelQ.addEventListener('click', async () => {
      closePopover();
      await boxFetch(`/api/worktrees/queued-merge?terminal=${encodeURIComponent(termId)}`, { method: 'DELETE' }).catch(() => {});
      showTermToast(t('worktrees.queued_cancelled'));
    });
    queued.append(' ', cancelQ);
    frag.appendChild(queued);
  }

  if (st.dirty) {
    const askCommit = async (thenMerge) => {
      closePopover();
      const r = await boxFetch('/api/worktrees/commit', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(thenMerge ? { terminal: termId, then_merge: thenMerge } : { terminal: termId }),
      });
      const d = await r.json().catch(() => ({}));
      if (!r.ok) { showTermToast(wtErrorText(d, t('worktrees.commit_failed')), 'error'); return; }
      showTermToast(thenMerge
        ? t('worktrees.asked_commit_then_merge', { base: st.base })
        : t('worktrees.asked_commit'), 'ok', thenMerge ? 3600 : 2600);
    };
    // Commit & merge: the agent commits, the box merges once its turn ends (not offered while the base is dirty).
    if (!st.main_dirty && !st.merge_queued && !st.merge_block) {
      const mPrefs = loadMergePrefs();
      const optsBox = document.createElement('div');
      optsBox.className = 'spop-merge-opts';
      const btnCm = document.createElement('button');
      btnCm.type = 'button';
      btnCm.className = 'spop-btn green';
      btnCm.innerHTML = '<span class="spop-btn-lbl"></span><span class="spop-hint"></span>';
      const syncCm = () => {
        const what = t(mPrefs.squash ? 'worktrees.commit_squash_into' : 'worktrees.commit_merge_into', { base: st.base });
        btnCm.querySelector('.spop-btn-lbl').textContent = `${what}${afterSuffix(mPrefs.afterMerge)}`;
        btnCm.querySelector('.spop-hint').textContent = t((mPrefs.clean || closing) ? 'worktrees.hint_then_close' : 'worktrees.hint_by_agent');
        nameMergeButton(btnCm, `${what}${afterSpoken(mPrefs.afterMerge)}`);
      };
      optsBox.append(...buildMergeOptionRows(mPrefs, closing, syncCm));
      syncCm();
      btnCm.addEventListener('click', () => askCommit(mergeRequestOpts(mPrefs, closing)));
      frag.append(optsBox, btnCm);
    }
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = (st.main_dirty || st.merge_queued || st.merge_block) ? 'spop-btn primary' : 'spop-btn secondary';
    btn.innerHTML = `<span>${esc(t('worktrees.ask_commit'))}</span><span class="spop-hint">${esc(t('worktrees.hint_commit_only'))}</span>`;
    btn.addEventListener('click', () => askCommit(null));
    frag.appendChild(btn);
  } else if (block && (st.ahead > 0 || st.base_missing)) {
    // Merge is not offered: the reason, in its place
    const reason = document.createElement('div');
    reason.className = 'spop-meta spop-merge-block';
    reason.setAttribute('role', 'note');
    reason.textContent = block;
    frag.appendChild(reason);
  } else if (st.ahead > 0 && st.landed_upstream) {
    // merged upstream (a pull request): pulling main lands it; a merge here would fork main from its upstream
    if (canPullMain) {
      frag.appendChild(pullMainButton(st.repo_root, st.base, st.base_upstream, st.main_behind_origin, 'spop-btn green'));
    } else {
      const note = document.createElement('div');
      note.className = 'spop-meta spop-merge-block';
      note.setAttribute('role', 'note');
      note.textContent = st.main_branch !== st.base
        ? t('worktrees.landed_upstream_other_branch', { base: st.base })
        : st.main_dirty ? t('worktrees.base_uncommitted', { base: st.base })
          : t('worktrees.landed_upstream_diverged', { base: st.base, upstream: st.base_upstream });
      frag.appendChild(note);
    }
    // its changes are all in the upstream already: the worktree holds nothing to lose, whatever state main is in here
    if (!st.dirty) frag.appendChild(removeWorktreeButton(termId, st.path, t('worktrees.removed_landed', { upstream: st.base_upstream })));
  } else if (st.ahead > 0 && !st.can_merge) {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'spop-btn amber';
    btn.innerHTML = `<span>${esc(t('worktrees.resolve_with_agent'))}</span><span class="spop-hint">${esc(t('worktrees.hint_in_worktree'))}</span>`;
    btn.addEventListener('click', async () => {
      closePopover();
      await boxFetch('/api/worktrees/resolve-conflict', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ terminal: termId, base: st.base }),
      });
      showTermToast(t('worktrees.asked_resolve', { base: st.base }));
    });
    frag.appendChild(btn);
  } else if (st.ahead > 0 && st.main_dirty) {
    if (mainAgent && st.repo_root) {
      const btnCommitMain = document.createElement('button');
      btnCommitMain.type = 'button';
      btnCommitMain.className = 'spop-btn primary';
      btnCommitMain.innerHTML = `<span>${esc(t('worktrees.ask_main_commit'))}</span><span class="spop-hint"></span>`;
      btnCommitMain.querySelector('.spop-hint').textContent = mainAgent.title || st.base;
      btnCommitMain.addEventListener('click', async () => {
        closePopover();
        await runMainRepoAction(st.repo_root, 'commit', t('worktrees.asked_title_commit', { title: mainAgent.title || t('worktrees.main_agent') }));
      });
      const btnFocusMain = document.createElement('button');
      btnFocusMain.type = 'button';
      btnFocusMain.className = 'spop-btn secondary';
      btnFocusMain.innerHTML = `<span>${esc(t('worktrees.focus_base', { base: st.base }))}</span><span class="spop-hint">${esc(t('worktrees.hint_switch_tab'))}</span>`;
      btnFocusMain.addEventListener('click', () => {
        closePopover();
        if (state.activeId !== mainAgent.address) {
          if (typeof actions.connectPty === 'function') actions.connectPty(mainAgent.address);
        } else if (typeof actions.focusTerminalIfDesktop === 'function') {
          actions.focusTerminalIfDesktop();
        }
      });
      frag.append(btnCommitMain, btnFocusMain);
    } else {
      const mainTerm = state.terminals.find((x) =>
        x.repo && x.repo.root === st.repo_root && !(x.labels && x.labels['swarmbox.worktree']),
      );
      if (mainTerm) {
        const btnFocusMain = document.createElement('button');
        btnFocusMain.type = 'button';
        btnFocusMain.className = 'spop-btn primary';
        btnFocusMain.innerHTML = `<span>${esc(t('worktrees.focus_base', { base: st.base }))}</span><span class="spop-hint">${esc(t('worktrees.hint_commit_there'))}</span>`;
        btnFocusMain.addEventListener('click', () => {
          closePopover();
          if (state.activeId !== mainTerm.address) {
            if (typeof actions.connectPty === 'function') actions.connectPty(mainTerm.address);
          } else if (typeof actions.focusTerminalIfDesktop === 'function') {
            actions.focusTerminalIfDesktop();
          }
        });
        frag.appendChild(btnFocusMain);
      }
    }
  } else if (st.ahead > 0 && st.can_merge && !st.main_dirty) {
    const mPrefs = loadMergePrefs();
    const optsBox = document.createElement('div');
    optsBox.className = 'spop-merge-opts';

    const btnExec = document.createElement('button');
    btnExec.type = 'button';
    btnExec.className = 'spop-btn green';
    btnExec.innerHTML = '<span class="spop-btn-lbl"></span><span class="spop-hint"></span>';
    const lblEl = btnExec.querySelector('.spop-btn-lbl');
    const hintEl = btnExec.querySelector('.spop-hint');

    const updatePrimaryBtn = () => {
      const verb = t(mPrefs.squash ? 'worktrees.verb_squash' : 'worktrees.verb_merge');
      if (mPrefs.afterMerge === 'verify') {
        lblEl.textContent = `${verb}${afterSuffix('verify')}`;
        hintEl.textContent = mainAgent ? t('worktrees.hint_via_main') : (verifyCmd ? t('worktrees.hint_run_check') : st.base);
      } else if (mPrefs.afterMerge === 'verify_push') {
        lblEl.textContent = `${verb}${afterSuffix('verify_push')}`;
        hintEl.textContent = t(mainAgent ? 'worktrees.hint_via_main' : (verifyCmd ? 'worktrees.hint_check_push' : 'worktrees.hint_merge_push'));
      } else {
        lblEl.textContent = t('worktrees.verb_into', { verb, base: st.base });
        hintEl.textContent = t((mPrefs.clean || closing) ? 'worktrees.hint_local_only' : 'worktrees.hint_keep_tab');
      }
      nameMergeButton(btnExec, `${t('worktrees.verb_into', { verb, base: st.base })}${afterSpoken(mPrefs.afterMerge)}`);
    };

    optsBox.append(...buildMergeOptionRows(mPrefs, closing, updatePrimaryBtn));
    updatePrimaryBtn();

    btnExec.addEventListener('click', async () => {
      const cardOrder = [...document.querySelectorAll('[data-row-for][data-place="card"]')].map((c) => c.dataset.rowFor);
      closePopover();
      const r = await boxFetch('/api/worktrees/merge', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ terminal: termId, path: st.path, ...mergeRequestOpts(mPrefs, closing) }),
      });
      const d = await r.json().catch(() => ({}));
      if (!r.ok) {
        showTermToast(wtErrorText(d, t('worktrees.merge_failed')), 'error', 8000);
        return;
      }
      // one toast says what happened: merged, whether the worktree went with its tab, and what the verification step does next
      const removed = d.cleaned === undefined ? Boolean(mPrefs.clean || closing) : Boolean(d.cleaned);
      const merged = t(removed ? 'worktrees.merged_cleaned' : 'worktrees.merged', { branch: st.branch, base: st.base });
      // the tab stays (kept, or git kept the worktree): its card still counts the commits it had ahead until it reads them again
      expireWtStatus(termId);
      if (typeof actions.renderTabs === 'function') actions.renderTabs();
      if (d.clean_error) {
        // merged, but git kept the worktree: say both, and why
        showTermToast(`${merged} · ${wtErrorText({ error: d.clean_error.err, message: d.clean_error.msg }, t('worktrees.remove_failed'))}`, 'error', 8000);
        return;
      }
      const next = formatHandoffToast(d, '');
      showTermToast(next ? `${merged} · ${next}` : merged, 'ok', 3600);
      if (removed) focusAfterTabClosed(termId, cardOrder);
    });

    frag.append(optsBox, btnExec);
  } else if (st.ahead === 0 && !st.dirty) {
    frag.appendChild(removeWorktreeButton(termId, st.path, t('worktrees.removed_empty')));
  }

  // main behind its upstream: pull it first (what the worktree is measured, merged and synced against), unless the pull is the
  // main action above already
  if (canPullMain && !(st.ahead > 0 && st.landed_upstream)) {
    frag.appendChild(pullMainButton(st.repo_root, st.base, st.main_upstream, st.main_behind_origin, 'spop-btn secondary'));
  }

  // Sync with base button when clean and behind
  if (!st.dirty && st.behind > 0) {
    const syncSlot = document.createElement('div');
    syncSlot.className = 'spop-sync-slot';
    const btnSync = document.createElement('button');
    btnSync.type = 'button';
    btnSync.className = 'spop-btn secondary';
    const behindHint = t('worktrees.behind_n', { n: st.behind });
    btnSync.innerHTML = `<span>${esc(t('worktrees.sync_with', { base: st.base }))}</span><span class="spop-hint">${esc(behindHint)}</span>`;
    btnSync.addEventListener('click', async () => {
      btnSync.disabled = true;
      btnSync.querySelector('.spop-hint').textContent = t('worktrees.syncing');
      try {
        const r = await boxFetch('/api/worktrees/sync', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ path: st.path, terminal: termId }),
        });
        const d = await r.json().catch(() => ({}));
        if (r.status === 409 && d.error === 'sync_conflict') {
          const cFiles = (d.conflict_files || []).join(', ');
          showTermToast(cFiles ? t('worktrees.sync_conflict_in', { files: cFiles }) : t('worktrees.sync_conflict'), 'error', 3600);
          syncSlot.innerHTML = '';
          const btnRes = document.createElement('button');
          btnRes.type = 'button';
          btnRes.className = 'spop-btn amber';
          btnRes.innerHTML = `<span>${esc(t('worktrees.resolve_with_agent'))}</span><span class="spop-hint">${esc(t('worktrees.hint_in_worktree'))}</span>`;
          btnRes.addEventListener('click', async () => {
            closePopover();
            await boxFetch('/api/worktrees/resolve-conflict', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ terminal: termId, base: st.base }),
            });
            showTermToast(t('worktrees.asked_resolve', { base: st.base }));
          });
          syncSlot.appendChild(btnRes);
          return;
        }
        if (!r.ok) {
          btnSync.disabled = false;
          btnSync.querySelector('.spop-hint').textContent = behindHint;
          showTermToast(wtErrorText(d, t('worktrees.sync_failed')), 'error', 8000);
          return;
        }
        showTermToast(t('worktrees.synced', { branch: st.branch, base: st.base }), 'ok');
        openWorktreePopover(termId, { closing });
      } catch (_) {
        btnSync.disabled = false;
        btnSync.querySelector('.spop-hint').textContent = behindHint;
        showTermToast(t('worktrees.sync_failed'), 'error');
      }
    });
    syncSlot.appendChild(btnSync);
    frag.appendChild(syncSlot);
  }

  const links = document.createElement('div');
  links.className = 'spop-links';
  const leftLinks = document.createElement('div');
  leftLinks.className = 'spop-links-group';

  const prBtn = document.createElement('button');
  prBtn.type = 'button';
  prBtn.className = 'spop-link-btn';
  prBtn.textContent = t('worktrees.push_pr');
  prBtn.addEventListener('click', async () => {
    closePopover();
    await boxFetch(`/api/tabs/${encodeURIComponent(termId)}/send`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ text: buildPushPrPrompt(st.branch, st.base), force: true }),
    });
    showTermToast(t('worktrees.asked_push_pr'));
  });
  leftLinks.appendChild(prBtn);

  const closeLink = document.createElement('button');
  closeLink.type = 'button';
  closeLink.className = 'spop-link-btn';
  if (closing) {
    closeLink.textContent = t('worktrees.close_keep');
    closeLink.addEventListener('click', async () => {
      closePopover();
      await deleteTab(termId);
      showTermToast(t('worktrees.closed_kept', { branch: st.branch }));
    });
  } else {
    closeLink.textContent = t('worktrees.keep_worktree');
    closeLink.addEventListener('click', closePopover);
  }
  links.append(leftLinks, closeLink);
  frag.appendChild(links);
  openPopover(frag);
  state.gitPopRefresh = { sig, run: (r) => openWorktreePopover(termId, { refresh: r, closing }) };
}

// Close the tab and remove its worktree, unforced: the server refuses one that still holds work (uncommitted, or commits that are
// neither in the base nor in its upstream), and the toast says why.
function removeWorktreeButton(termId, wtPath, doneText) {
  const btn = document.createElement('button');
  btn.type = 'button';
  btn.className = 'spop-btn secondary';
  btn.textContent = t('worktrees.close_remove_worktree');
  btn.addEventListener('click', async () => {
    closePopover();
    try {
      const r = await boxFetch('/api/worktrees/remove', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ path: wtPath, terminal: termId }),
      });
      const d = await r.json().catch(() => ({}));
      if (r.ok) showTermToast(doneText, 'ok');
      else showTermToast(wtErrorText(d, t('worktrees.remove_failed')), 'error', 8000);
    } catch (_) {
      showTermToast(t('worktrees.remove_failed'), 'error');
    }
  });
  return btn;
}

export function openPendingWorktreesPopover() {
  const frag = document.createDocumentFragment();
  const head = document.createElement('div');
  head.className = 'spop-head';
  head.innerHTML = `<span style="display:inline-flex;align-items:center;gap:6px">${ICO_BRANCH_SVG}<span>${esc(t('worktrees.pending_title'))}</span></span><span class="spop-badge warn">${state.pendingWorktrees.length}</span>`;
  const sub = document.createElement('div');
  sub.className = 'spop-sub';
  sub.textContent = t('worktrees.pending_sub');
  const list = document.createElement('div');
  list.className = 'spop-wt-list';

  for (const w of state.pendingWorktrees) {
    const row = document.createElement('div');
    row.className = 'spop-wt-row';
    const top = document.createElement('div');
    top.className = 'spop-wt-row-top';
    top.innerHTML = `<span>${esc(w.repo_name)} · <strong>${esc(w.branch || t('worktrees.detached'))}</strong></span><span class="spop-badge ${w.dirty || !w.can_merge ? 'warn' : 'ok'}">${esc(w.dirty ? t('worktrees.n_dirty', { n: w.uncommitted_count }) : t('worktrees.n_ahead', { n: w.ahead }))}</span>`;
    const btns = document.createElement('div');
    btns.className = 'spop-wt-row-btns';
    const bOpen = document.createElement('button');
    bOpen.type = 'button';
    bOpen.textContent = t('worktrees.reopen');
    bOpen.addEventListener('click', async () => {
      closePopover();
      const r = await boxFetch('/api/worktrees/open', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ path: w.path }),
      });
      const d = await r.json().catch(() => ({}));
      const addr = (d && d.terminal && d.terminal.address) || (d && d.address);
      if (addr) setTimeout(() => { if (typeof actions.connectPty === 'function') actions.connectPty(addr); }, 100);
    });
    const bRm = document.createElement('button');
    bRm.type = 'button';
    bRm.textContent = t('worktrees.discard_remove');
    // what the second press drops: the unmerged commits (status ahead), else the uncommitted changes
    const armedText = w.ahead > 0 ? t('worktrees.discard_armed_commits', { n: w.ahead })
      : w.dirty ? t('worktrees.discard_armed_changes', { n: w.uncommitted_count || 1 }) : t('worktrees.discard_armed');
    armTwice(bRm, armedText, async () => {
      bRm.disabled = true;
      let r = null;
      let d = {};
      try {
        r = await boxFetch('/api/worktrees/remove', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ path: w.path, force: true }),
        });
        d = await r.json().catch(() => ({}));
      } catch (_) {}
      closePopover();
      if (r && r.ok) showTermToast(t('worktrees.removed_worktree', { branch: w.branch || t('worktrees.detached') }), 'ok');
      else showTermToast(wtErrorText(d, t('worktrees.remove_failed')), 'error', 8000);
    });
    btns.append(bOpen, bRm);
    row.append(top, btns);
    list.appendChild(row);
  }

  const foot = document.createElement('div');
  foot.className = 'spop-links';
  const doneBtn = document.createElement('button');
  doneBtn.type = 'button';
  doneBtn.className = 'spop-link-btn';
  doneBtn.textContent = t('worktrees.close');
  doneBtn.addEventListener('click', closePopover);
  foot.appendChild(doneBtn);
  frag.append(head, sub, list, foot);
  openPopover(frag);
}

// Typed to the worktree's agent, so in the box's language for agents (not the interface's).
export function buildPushPrPrompt(branch, base, locale = agentLocale()) {
  if (!branch) {
    // a detached worktree has no branch to push: the agent makes one first
    return locale === 'pt-BR'
      ? `Crie uma branch a partir do HEAD destacado desta worktree, faça push dela e abra um Pull Request para ${base}.` // i18n-ok: agent language
      : `Create a branch from this worktree's detached HEAD, push it and open a Pull Request targeting ${base}.`; // i18n-ok: agent language
  }
  return locale === 'pt-BR'
    ? `Faça push da branch ${branch} e abra um Pull Request para ${base}.` // i18n-ok: agent language
    : `Push branch ${branch} and open a Pull Request targeting ${base}.`; // i18n-ok: agent language
}

// The label is the user's line of the Sysop chat (the `[ui-action ...]` header), so it is in the box's language for agents.
export function buildSysopMergeAllLabel({ repoName, targetBranch, total, afterMerge }, locale = agentLocale()) {
  const target = targetBranch || 'main';
  const pt = locale === 'pt-BR';
  const suffix = afterMerge === 'verify_push'
    ? (pt ? ' → Verificar e push' : ' → Verify & Push')
    : afterMerge === 'verify'
      ? (pt ? ' → Verificar' : ' → Verify')
      : '';
  const what = pt
    ? `Mergear ${total} worktree${total === 1 ? '' : 's'}`
    : `Merge ${total} worktree${total === 1 ? '' : 's'}`;
  return `${what} · ${repoName} → ${target}${suffix}`;
}

export function buildSysopMergeAllGoal({ repoName, repoRoot, targetBranch, mainDirty, activeWorktrees, pendingWorktrees, afterMerge }) {
  const target = targetBranch || 'main';
  const items = [];
  for (const { t, st } of (activeWorktrees || [])) {
    const br = (st && st.branch) || (t && t.labels && t.labels['swarmbox.branch']) || 'worktree';
    const tabRef = (t && t.address) ? `${t.address} (${tabDisplayName(t)})` : '';
    const flags = [];
    if (!st) {
      flags.push('status unknown');
    } else {
      if (st.dirty) flags.push(`${st.uncommitted_count || 1} uncommitted`);
      if (st.ahead > 0) flags.push(`${st.ahead} ahead`);
      else flags.push('0 ahead');
      if (st.behind > 0) flags.push(`${st.behind} behind`);
      if (st.merge_block) flags.push(String(st.merge_block.code).replace(/_/g, ' '));
      else if (st.ahead > 0 && !st.can_merge) flags.push('conflict');
    }
    items.push(`- active tab ${tabRef}: branch ${br} [${flags.join(', ')}]`);
  }
  for (const w of (pendingWorktrees || [])) {
    const br = w.branch || w.id || w.path || 'worktree';
    const flags = ['parked'];
    if (w.dirty) flags.push(`${w.uncommitted_count || 1} uncommitted`);
    if (w.ahead > 0) flags.push(`${w.ahead} ahead`);
    if (w.ahead > 0 && w.can_merge === false) flags.push('conflict');
    items.push(`- parked worktree ${w.id || br} (${w.path || br}): branch ${br} [${flags.join(', ')}]`);
  }

  const postStep = afterMerge === 'verify_push'
    ? `After all worktrees are merged and cleaned, run the repo's verification checks on "${target}" and push to origin only if checks pass.`
    : afterMerge === 'verify'
      ? `After all worktrees are merged and cleaned, run the repo's verification checks on "${target}" (do not push).`
      : `Do NOT push to origin; leave "${target}" clean locally.`;

  return [
    `Consolidate ALL worktrees of repository "${repoName}" (${repoRoot}) into branch "${target}" until ONLY "${target}" remains with zero active or parked worktrees for this repo.`,
    `Scope: ONLY repository "${repoName}" at "${repoRoot}". Do NOT touch tabs, branches, or worktrees belonging to other repositories.`,
    '',
    `Current state (${mainDirty ? `"${target}" is currently DIRTY` : `"${target}" is clean`}):`,
    ...items,
    '',
    'Required workflow — go ALL THE WAY to completion:',
    `1. Do NOT call done after merely queuing messages to agents. Wait for each agent to finish (using wait, read_tab, and worktree status), then merge and clean it, and keep going until every worktree of "${repoName}" is resolved.`,
    `2. If "${target}" itself has uncommitted changes, inspect/commit them first (via the main agent if one is open, or safely in the repo) so merges are unblocked.`,
    `3. Merge already-clean, conflict-free worktrees first with worktree(action="merge", clean=true).`,
    `4. Remove empty clean worktrees (0 ahead, not dirty) with worktree(action="remove") and close their tabs.`,
    `5. For any dirty worktree: ask its agent to review and commit all work (never discard uncommitted changes without permission), wait until it is clean, re-check worktree status, then merge with clean=true. For parked dirty/conflicted worktrees, wake/open or inspect them safely before merging.`,
    `6. For any worktree with merge conflicts against "${target}": ask its agent to rebase/merge "${target}" and resolve conflicts, wait until clean and conflict-free, re-check status, then merge with clean=true.`,
    `7. After each merge, refresh with box_state / worktree status because merging one branch can create conflicts in another. Repeat until zero active or parked worktrees remain for "${repoName}".`,
    `8. Narrate progress briefly with say after each milestone (merged, waiting on agent, conflict resolution, or blocker).`,
    `9. ${postStep}`,
    `10. Stop early ONLY if you hit a real blocker, user dialog, or denied approval; otherwise finish completely and summarize every merged/removed worktree in done.`,
  ].join('\n');
}

export async function openRepoWorktreesPopover(group, opts = {}) {
  const refresh = opts.refresh || null;
  if (!group) return;
  const activeWts = (group.activeWorktrees || []);
  const pendingWts = (group.pendingWorktrees || []);
  const total = activeWts.length + pendingWts.length;
  const cachedRs = (group.root && state.repoStatuses[group.root]) || null;
  if (total === 0 && !cachedRs && !group.root) return;

  const loading = document.createElement('div');
  loading.className = 'spop-sub';
  loading.textContent = t('worktrees.loading_status', { name: group.name });
  if (!refresh) openPopover(loading);

  // the 4-s refresh of an open popover is a timer's: background requests (background.js), and one that fails keeps what shows
  const get = (url) => (refresh ? backgroundFetch(url, { cache: 'no-store' }) : boxFetch(url, { cache: 'no-store' }));
  let failed = false;
  const [fetchedRs, statuses] = await Promise.all([
    group.root
      ? get(`/api/worktrees/repo-status?repo=${encodeURIComponent(group.root)}`)
          .then((r) => (r.ok ? r.json() : null))
          .catch(() => null)
          .then((v) => { if (!v) failed = true; return v; })
      : Promise.resolve(null),
    Promise.all(activeWts.map(async (t) => {
      try {
        const r = await get(`/api/worktrees/status?terminal=${encodeURIComponent(t.address)}`);
        if (!r.ok) { failed = true; return { t, st: null }; }
        return { t, st: await r.json() };
      } catch (_) {
        failed = true;
        return { t, st: null };
      }
    })),
  ]);
  if (refresh && failed) return;
  const rs = fetchedRs || cachedRs;
  const sig = gitPopSig([rs, statuses.map(({ st }) => st), pendingWts]);
  if (refresh && (state.gitPopRefresh !== refresh || !state.popoverOpen || refresh.sig === sig)) return;

  const frag = document.createDocumentFragment();
  const head = document.createElement('div');
  head.className = 'spop-head';
  const titleEl = document.createElement('span');
  titleEl.style.cssText = 'display:inline-flex;align-items:center;gap:6px';
  titleEl.innerHTML = `${ICO_BRANCH_SVG}<span></span>`;
  titleEl.querySelector('span').textContent = total > 0
    ? t('worktrees.repo_title_count', { name: group.name, n: total })
    : `${group.name} · ${(rs && rs.branch) || 'main'}`;
  const escBadge = document.createElement('span');
  escBadge.className = 'wt-kbd desktop-only';
  escBadge.textContent = 'Esc';
  head.append(titleEl, escBadge);
  frag.appendChild(head);

  // Top Card: main branch control
  if (rs) {
    const mainCard = document.createElement('div');
    mainCard.className = 'spop-main-card';

    const mTop = document.createElement('div');
    mTop.className = 'spop-main-top';
    const mLeft = document.createElement('div');
    mLeft.className = 'spop-main-branch';
    mLeft.textContent = rs.branch || 'main';

    const vj = rs.verify_job || null;
    // A running push: the follower's copy is a second old at most, the status's up to 4 seconds
    let pj = shownPushJob(rs);
    const livePj = pj && pushWatch.get(group.root) && pushWatch.get(group.root).job;
    if (livePj && livePj.started_at === pj.started_at && pj.state === 'pushing' && livePj.state === 'pushing') pj = livePj;
    const pushing = Boolean(pj && pj.state === 'pushing');
    const mBadge = document.createElement('span');
    if (pushing) {
      mBadge.className = 'spop-badge checking';
      mBadge.textContent = t('worktrees.badge_pushing');
    } else if (pj && pj.state === 'push_failed') {
      mBadge.className = 'spop-badge err';
      mBadge.textContent = t('worktrees.badge_push_refused');
    } else if (vj && vj.kind !== 'push' && vj.state === 'running') {
      mBadge.className = 'spop-badge checking';
      mBadge.textContent = t('worktrees.badge_checking');
    } else if (vj && vj.kind !== 'push' && vj.state === 'failed') {
      mBadge.className = 'spop-badge err';
      mBadge.textContent = t('worktrees.badge_check_failed');
    } else if (rs.dirty) {
      mBadge.className = 'spop-badge warn';
      mBadge.textContent = t('worktrees.badge_dirty');
    } else {
      mBadge.className = 'spop-badge ok';
      mBadge.textContent = t('worktrees.badge_clean');
    }
    mTop.append(mLeft, mBadge);

    const mSync = document.createElement('div');
    mSync.className = 'spop-main-sync';
    const syncParts = [];
    if (rs.dirty) {
      syncParts.push(t('worktrees.uncommitted_changes', { n: rs.uncommitted_count || 1 }));
    }
    if (rs.ahead_origin > 0) {
      syncParts.push(t('worktrees.ahead_of', { n: rs.ahead_origin, upstream: rs.upstream || 'origin' }));
    }
    if (rs.behind_origin > 0) {
      syncParts.push(t('worktrees.behind_arrow', { n: rs.behind_origin }));
    }
    if (rs.untracked_count > 0) {
      syncParts.push(t('worktrees.untracked_n', { n: rs.untracked_count }));
    }
    if (!syncParts.length) {
      syncParts.push(rs.upstream ? t('worktrees.synced_with', { upstream: rs.upstream }) : t('worktrees.tree_clean'));
    }
    mSync.textContent = syncParts.join(' · ');
    mainCard.append(mTop, mSync);

    if (pj) {
      mainCard.appendChild(renderPushSection(pj, rs, group));
      if (pushing) followPush(group.root);
    } else if (vj && vj.kind !== 'push' && (vj.state === 'running' || vj.state === 'failed' || vj.state === 'pushed' || vj.state === 'passed')) {
      const strip = document.createElement('div');
      strip.className = `spop-verify-strip is-${vj.state}`;
      const stripTxt = document.createElement('span');
      if (vj.state === 'running') {
        stripTxt.textContent = t('worktrees.running_cmd', { cmd: vj.cmd || t('worktrees.verification') });
      } else if (vj.state === 'failed') {
        stripTxt.textContent = vj.exit_code != null ? t('worktrees.check_failed_exit', { code: vj.exit_code }) : t('worktrees.check_failed');
      } else if (vj.state === 'pushed') {
        stripTxt.textContent = t('worktrees.verified_pushed');
      } else {
        stripTxt.textContent = t('worktrees.checks_passed');
      }
      strip.appendChild(stripTxt);
      if (vj.state === 'failed' || vj.output || vj.error) {
        const logBtn = document.createElement('button');
        logBtn.type = 'button';
        logBtn.className = 'spop-link-btn';
        logBtn.textContent = t('worktrees.view_log');
        logBtn.addEventListener('click', () => {
          closePopover();
          if (typeof actions.openLogInDrawer === 'function') {
            actions.openLogInDrawer(
              `${group.name} · ${t(vj.state === 'failed' ? 'worktrees.log_check_failed' : 'worktrees.log_check_output')}`,
              vj.cmd || '',
              vj.output || vj.error || t('worktrees.no_output'),
            );
          }
        });
        strip.appendChild(logBtn);
      }
      mainCard.appendChild(strip);
    }

    const mActs = document.createElement('div');
    mActs.className = 'spop-main-acts';
    if (rs.dirty && rs.main_agent) {
      const bCommit = document.createElement('button');
      bCommit.type = 'button';
      bCommit.className = 'spop-btn primary spop-btn-sm';
      bCommit.innerHTML = `<span>${esc(t('worktrees.commit_main'))}</span><span class="spop-hint">${esc(t('worktrees.hint_via_agent'))}</span>`;
      bCommit.addEventListener('click', async () => {
        closePopover();
        await runMainRepoAction(group.root, 'commit', t('worktrees.asked_main_commit'));
      });
      const bFocus = document.createElement('button');
      bFocus.type = 'button';
      bFocus.className = 'spop-btn secondary spop-btn-sm spop-btn-fit';
      bFocus.textContent = t('worktrees.focus');
      bFocus.addEventListener('click', () => {
        closePopover();
        if (state.activeId !== rs.main_agent.address) {
          if (typeof actions.connectPty === 'function') actions.connectPty(rs.main_agent.address);
        } else if (typeof actions.focusTerminalIfDesktop === 'function') {
          actions.focusTerminalIfDesktop();
        }
      });
      mActs.append(bCommit, bFocus);
    } else if (!rs.dirty && rs.ahead_origin > 0) {
      const bTestPush = document.createElement('button');
      bTestPush.type = 'button';
      bTestPush.className = 'spop-btn green spop-btn-sm';
      const hint = t(rs.main_agent ? 'worktrees.hint_via_main' : (rs.verify_cmd ? 'worktrees.hint_check_push' : 'worktrees.hint_push'));
      bTestPush.innerHTML = `<span>${esc(t('worktrees.test_push'))}</span><span class="spop-hint">${esc(hint)}</span>`;
      bTestPush.addEventListener('click', async () => {
        closePopover();
        await runMainRepoAction(group.root, 'verify_and_push', (d) => formatHandoffToast(d, t('worktrees.started_verify_push')));
      });
      const bPush = document.createElement('button');
      bPush.type = 'button';
      bPush.className = 'spop-btn secondary spop-btn-sm spop-btn-fit';
      bPush.textContent = t(pushing ? 'worktrees.pushing_btn' : 'worktrees.push_now');
      bPush.disabled = pushing;
      bTestPush.disabled = pushing;
      // The popover stays open: the main card follows the push (its phase, the hook's output, how it ended)
      bPush.addEventListener('click', async () => {
        bPush.disabled = true;
        bTestPush.disabled = true;
        bPush.textContent = t('worktrees.pushing_btn');
        const d = await runMainRepoAction(group.root, 'push', null);
        if (!d) {
          bPush.disabled = false;
          bTestPush.disabled = false;
          bPush.textContent = t('worktrees.push_now');
          return;
        }
        followPush(group.root, { toast: true });
        refreshGitPopover();
      });
      mActs.append(bTestPush, bPush);
    }
    if (!rs.dirty && !(rs.ahead_origin > 0) && rs.behind_origin > 0 && rs.upstream && rs.branch) {
      mActs.appendChild(pullMainButton(group.root, rs.branch, rs.upstream, rs.behind_origin, 'spop-btn green spop-btn-sm'));
    }
    if (mActs.childNodes.length > 0) mainCard.appendChild(mActs);

    if (rs.can_undo_merge) {
      const undoRow = document.createElement('div');
      undoRow.className = 'spop-main-undo';
      const undoBtn = document.createElement('button');
      undoBtn.type = 'button';
      undoBtn.className = 'spop-link-btn';
      undoBtn.textContent = t('worktrees.undo_merge');
      undoBtn.title = t('worktrees.undo_merge_title');
      const lm = rs.last_merge || {};
      armTwice(undoBtn, t('worktrees.undo_armed', { base: rs.branch || 'main', branch: lm.branch || '' }), async () => {
        closePopover();
        await runMainRepoAction(group.root, 'undo_merge', (d) => (d && d.restored_branch
          ? t('worktrees.undid_merge_restored', { base: rs.branch || 'main', branch: d.restored_branch })
          : t('worktrees.undid_merge', { branch: rs.branch || 'main' })));
      });
      undoRow.appendChild(undoBtn);
      mainCard.appendChild(undoRow);
    }

    frag.appendChild(mainCard);
  }

  // Batch merge bar: deterministic Merge all (when >= 2 ready) and/or Ask Sysop to merge all (when Sysop is up)
  const repoMergePrefs = loadMergePrefs();
  const readyCount = statuses.filter(({ st }) => st && !st.dirty && st.ahead > 0 && st.can_merge && !st.main_dirty).length;
  const sysopUp = Boolean(state.lastSysopSnap && state.lastSysopSnap.up);
  const targetBranch = (rs && rs.branch) || 'main';
  const showDeterministicBatch = readyCount >= 2 && Boolean(group.root);
  const showSysopMergeAll = sysopUp && total >= 1 && Boolean(group.root);
  const rowMergeBtns = [];
  const rowMergeLabel = (m) => t(m === 'verify' ? 'worktrees.merge_and_verify' : m === 'verify_push' ? 'worktrees.merge_and_push' : 'worktrees.verb_merge');
  const syncBatchLabels = () => {
    for (const b of rowMergeBtns) b.textContent = rowMergeLabel(repoMergePrefs.afterMerge);
  };
  if (showDeterministicBatch || showSysopMergeAll) {
    const batchBox = document.createElement('div');
    batchBox.className = 'spop-merge-opts';
    let mAllLbl = null;
    let sysopMergeLbl = null;
    const updateBatchBtn = () => {
      const m = repoMergePrefs.afterMerge;
      if (mAllLbl) mAllLbl.textContent = `${t('worktrees.merge_all', { n: readyCount })}${afterSuffix(m)}`;
      if (sysopMergeLbl) {
        const base = total === 1 ? t('worktrees.ask_sysop_merge') : t('worktrees.ask_sysop_merge_all', { n: total });
        sysopMergeLbl.textContent = `${base}${afterSuffix(m)}`;
      }
      syncBatchLabels();
    };
    const segCtrl = buildAfterMergeSeg(repoMergePrefs.afterMerge, (val) => {
      repoMergePrefs.afterMerge = val;
      saveMergePrefs(repoMergePrefs);
      updateBatchBtn();
    });
    batchBox.appendChild(segCtrl.row);

    if (showDeterministicBatch) {
      const mergeAllBtn = document.createElement('button');
      mergeAllBtn.type = 'button';
      mergeAllBtn.className = 'spop-btn green spop-btn-sm';
      mergeAllBtn.innerHTML = `<span class="spop-btn-lbl"></span><span class="spop-hint">${esc(t('worktrees.hint_batch'))}</span>`;
      mAllLbl = mergeAllBtn.querySelector('.spop-btn-lbl');
      mergeAllBtn.addEventListener('click', async () => {
        const doVerify = repoMergePrefs.afterMerge === 'verify' || repoMergePrefs.afterMerge === 'verify_push';
        const doPush = repoMergePrefs.afterMerge === 'verify_push';
        closePopover();
        const r = await boxFetch('/api/worktrees/merge-all', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ repo: group.root, clean: true, verify: doVerify, push: doPush }),
        });
        const d = await r.json().catch(() => ({}));
        if (!r.ok) {
          showTermToast(wtErrorText(d, t('worktrees.batch_failed')), 'error');
          return;
        }
        const mLen = Array.isArray(d.merged) ? d.merged.length : readyCount;
        const fLen = Array.isArray(d.failed) ? d.failed.length : 0;
        const baseMsg = `${t('worktrees.merged_n', { n: mLen })}${fLen ? ` (${t('worktrees.n_failed', { n: fLen })})` : ''}`;
        showTermToast(formatHandoffToast(d, baseMsg), fLen ? '' : 'ok', 3800);
      });
      batchBox.appendChild(mergeAllBtn);
    }

    if (showSysopMergeAll) {
      const sysopMergeBtn = document.createElement('button');
      sysopMergeBtn.type = 'button';
      sysopMergeBtn.className = 'spop-btn primary spop-btn-sm';
      const lblSpan = document.createElement('span');
      lblSpan.className = 'spop-btn-lbl';
      const hintSpan = document.createElement('span');
      hintSpan.className = 'spop-hint';
      hintSpan.textContent = `→ ${targetBranch}`;
      sysopMergeBtn.append(lblSpan, hintSpan);
      sysopMergeBtn.title = t('worktrees.sysop_merge_title', { repo: group.name, target: targetBranch });
      sysopMergeLbl = lblSpan;
      sysopMergeBtn.addEventListener('click', () => {
        const goal = buildSysopMergeAllGoal({
          repoName: group.name,
          repoRoot: group.root,
          targetBranch,
          mainDirty: Boolean(rs && rs.dirty),
          activeWorktrees: statuses,
          pendingWorktrees: pendingWts,
          afterMerge: repoMergePrefs.afterMerge,
        });
        closePopover();
        const isMob = typeof actions.isMobileLayout === 'function' ? actions.isMobileLayout() : false;
        if (!isMob && dom.appEl && dom.appEl.dataset.sysopOpen !== '1') {
          if (typeof actions.setDesktopSysop === 'function') actions.setDesktopSysop(true);
        }
        if (typeof actions.sendGoal === 'function') {
          const label = buildSysopMergeAllLabel({
            repoName: group.name,
            targetBranch,
            total,
            afterMerge: repoMergePrefs.afterMerge,
          });
          actions.sendGoal(goal, { source: 'ui', label });
        }
        showTermToast(
          t('worktrees.asked_sysop_merge', { n: total, target: targetBranch }),
          'ok',
          3200,
        );
      });
      batchBox.appendChild(sysopMergeBtn);
    }

    updateBatchBtn();
    frag.appendChild(batchBox);
  }

  if (total > 0) {
    const list = document.createElement('div');
    list.className = 'spop-rec-list';

    for (const { t: term, st } of statuses) {
      const row = document.createElement('div');
      row.className = 'spop-rec-row';
      const info = document.createElement('div');
      info.className = 'spop-rec-info';

      const rawBr = (st && st.branch) || (term.labels && term.labels['swarmbox.branch']) || 'worktree';
      const base = (st && st.base) || (term.labels && term.labels['swarmbox.base']) || 'main';
      const shortBr = rawBr.replace(/^sb\//, '');
      const behindTxt = (st && st.behind > 0) ? ` · ${t('worktrees.behind_n', { n: st.behind })}` : '';

      const brBtn = document.createElement('button');
      brBtn.type = 'button';
      brBtn.className = 'spop-rec-branch';
      brBtn.textContent = `${shortBr} → ${base}`;
      brBtn.title = t('worktrees.focus_tab_title', { name: tabDisplayName(term), branch: rawBr });
      brBtn.addEventListener('click', () => {
        closePopover();
        if (state.activeId !== term.address) {
          if (typeof actions.connectPty === 'function') actions.connectPty(term.address);
        } else if (typeof actions.focusTerminalIfDesktop === 'function') {
          actions.focusTerminalIfDesktop();
        }
      });

      const meta = document.createElement('div');
      meta.className = 'spop-rec-meta';
      const rowActs = document.createElement('div');
      rowActs.className = 'spop-rec-acts';
      const actBtn = document.createElement('button');
      actBtn.type = 'button';
      actBtn.className = 'spop-rec-act';
      let needsInspectBtn = true;

      if (!st) {
        meta.textContent = t('worktrees.status_unavailable');
        actBtn.textContent = t('worktrees.inspect');
        needsInspectBtn = false;
        actBtn.addEventListener('click', () => {
          closePopover();
          openWorktreePopover(term.address);
        });
      } else if (st.dirty) {
        const n = st.uncommitted_count || 0;
        meta.textContent = `${st.ahead > 0 ? `${t('worktrees.n_ahead', { n: st.ahead })} · ` : ''}${n ? t('worktrees.n_dirty', { n }) : t('worktrees.word_dirty')}${behindTxt}`;
        meta.classList.add('is-warn');
        actBtn.textContent = t('worktrees.ask_to_commit');
        actBtn.addEventListener('click', async () => {
          closePopover();
          await boxFetch('/api/worktrees/commit', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ terminal: term.address }),
          });
          showTermToast(t('worktrees.asked_agent_on_commit', { branch: shortBr }));
        });
      } else if (st.merge_block && (st.ahead > 0 || st.base_missing)) {
        // not mergeable from here (detached, base gone, base checked out elsewhere): the reason, and Inspect
        meta.textContent = mergeBlockText(st);
        meta.classList.add('is-warn');
        actBtn.textContent = t('worktrees.inspect');
        needsInspectBtn = false;
        actBtn.addEventListener('click', () => {
          closePopover();
          openWorktreePopover(term.address);
        });
      } else if (st.ahead > 0 && !st.can_merge) {
        meta.textContent = `${t('worktrees.n_ahead', { n: st.ahead })}${behindTxt} · ${t('worktrees.word_conflict')}`;
        meta.classList.add('is-warn');
        actBtn.classList.add('amber');
        actBtn.textContent = t('worktrees.resolve');
        actBtn.addEventListener('click', async () => {
          closePopover();
          await boxFetch('/api/worktrees/resolve-conflict', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ terminal: term.address, base }),
          });
          showTermToast(t('worktrees.asked_agent_on_resolve', { branch: shortBr }));
        });
      } else if (st.ahead > 0 && st.can_merge && !st.main_dirty) {
        meta.textContent = `${t('worktrees.n_ahead', { n: st.ahead })}${behindTxt} · ${t('worktrees.word_clean')}`;
        meta.classList.add('is-ok');
        actBtn.classList.add('green');
        actBtn.textContent = rowMergeLabel(repoMergePrefs.afterMerge);
        rowMergeBtns.push(actBtn);
        actBtn.title = t('worktrees.merge_row_title', { branch: shortBr, base });
        actBtn.addEventListener('click', async () => {
          const doVerify = repoMergePrefs.afterMerge === 'verify' || repoMergePrefs.afterMerge === 'verify_push';
          const doPush = repoMergePrefs.afterMerge === 'verify_push';
          closePopover();
          const r = await boxFetch('/api/worktrees/merge', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ terminal: term.address, path: st.path, clean: true, verify: doVerify, push: doPush }),
          });
          const d = await r.json().catch(() => ({}));
          if (!r.ok) {
            showTermToast(wtErrorText(d, t('worktrees.merge_failed')), 'error', 8000);
            return;
          }
          showTermToast(formatHandoffToast(d, t('worktrees.merged_closed', { branch: shortBr, base })), 'ok', 3600);
        });
      } else if (st.ahead > 0 && st.main_dirty) {
        meta.textContent = `${t('worktrees.n_ahead', { n: st.ahead })}${behindTxt} · ${t('worktrees.base_dirty', { base })}`;
        meta.classList.add('is-warn');
        actBtn.textContent = t('worktrees.inspect');
        needsInspectBtn = false;
        actBtn.addEventListener('click', () => {
          closePopover();
          openWorktreePopover(term.address);
        });
      } else {
        meta.textContent = `${t('worktrees.n_ahead', { n: 0 })}${behindTxt} · ${t('worktrees.word_empty')}`;
        actBtn.textContent = t('worktrees.close_clean');
        actBtn.title = t('worktrees.close_clean_title', { branch: shortBr });
        actBtn.addEventListener('click', async () => {
          closePopover();
          const r = await boxFetch('/api/worktrees/remove', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ path: st.path, terminal: term.address }),
          });
          const d = await r.json().catch(() => ({}));
          showTermToast(r.ok ? t('worktrees.closed_removed', { branch: shortBr }) : wtErrorText(d, t('worktrees.remove_failed')), r.ok ? 'ok' : 'error');
        });
      }

      if (needsInspectBtn) {
        const inspBtn = document.createElement('button');
        inspBtn.type = 'button';
        inspBtn.className = 'spop-rec-insp';
        inspBtn.textContent = t('worktrees.inspect');
        inspBtn.title = t('worktrees.inspect_title', { branch: shortBr });
        inspBtn.addEventListener('click', () => {
          closePopover();
          openWorktreePopover(term.address);
        });
        rowActs.appendChild(inspBtn);
      }
      rowActs.appendChild(actBtn);
      info.append(brBtn, meta);
      row.append(info, rowActs);
      list.appendChild(row);
    }

    for (const w of pendingWts) {
      const row = document.createElement('div');
      row.className = 'spop-rec-row';
      const info = document.createElement('div');
      info.className = 'spop-rec-info';
      const shortBr = String(w.branch || 'worktree').replace(/^sb\//, '');
      const brEl = document.createElement('div');
      brEl.className = 'spop-rec-branch';
      brEl.style.cursor = 'default';
      brEl.textContent = t('worktrees.parked_branch', { branch: shortBr });
      const meta = document.createElement('div');
      meta.className = `spop-rec-meta${w.dirty || !w.can_merge ? ' is-warn' : ' is-ok'}`;
      meta.textContent = w.dirty ? t('worktrees.n_dirty', { n: w.uncommitted_count || 1 }) : t('worktrees.n_ahead', { n: w.ahead || 0 });
      const reopenBtn = document.createElement('button');
      reopenBtn.type = 'button';
      reopenBtn.className = 'spop-rec-act';
      reopenBtn.textContent = t('worktrees.reopen');
      reopenBtn.addEventListener('click', async () => {
        closePopover();
        const r = await boxFetch('/api/worktrees/open', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ path: w.path }),
        });
        const d = await r.json().catch(() => ({}));
        const addr = (d && d.terminal && d.terminal.address) || (d && d.address);
        if (addr) setTimeout(() => { if (typeof actions.connectPty === 'function') actions.connectPty(addr); }, 100);
      });
      info.append(brEl, meta);
      row.append(info, reopenBtn);
      list.appendChild(row);
    }

    frag.appendChild(list);
  }

  const foot = document.createElement('div');
  foot.className = 'spop-links spop-links-end';
  const doneBtn = document.createElement('button');
  doneBtn.type = 'button';
  doneBtn.className = 'spop-ghost-btn';
  doneBtn.textContent = t('worktrees.close');
  doneBtn.addEventListener('click', closePopover);
  foot.appendChild(doneBtn);
  frag.appendChild(foot);
  openPopover(frag);
  state.gitPopRefresh = { sig, run: (r) => openRepoWorktreesPopover(group, { refresh: r }) };
}

export async function wakePin(pinId, worktreeChoice = '') {
  const body = worktreeChoice ? { worktree_choice: worktreeChoice } : {};
  const r = await boxFetch(`/api/pins/${encodeURIComponent(pinId)}/wake`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  const data = await r.json().catch(() => ({}));
  if (r.status === 409 && data.error === 'worktree_collision') {
    openCollisionPopover({ kind: 'pin', pinId, collision: data.collision });
    return;
  }
  if (!r.ok) {
    showTermToast(errorText(data, t('worktrees.wake_failed')));
    return;
  }
  const addr = (data && data.terminal && data.terminal.address) || (data && data.address);
  if (addr) setTimeout(() => { if (typeof actions.connectPty === 'function') actions.connectPty(addr); }, 100);
  if (data.worktree) {
    showTermToast(t('worktrees.opened_in_worktree', { branch: data.worktree.branch }));
  }
}

// an agent tab's repository group (the key the sidebar's layout keeps): sidebar-order.js, shared with the server
export const terminalRepoGroupInfo = repoGroupInfo;
