// Git worktree status, repo grouping, collision/worktree/pending/repo popovers, merge/verify/push actions, and a parked session at work again.

import { actGroup, api, readGroup } from './box-api.js';
import { closeTab, openWorktree, resumeParked, sendTo } from './box-tabs.js';
import { asking, leaves } from './soon.js';
import { state, dom, actions } from './state.js';
import { el } from './dom.js';
import { pixelIconHtml, tabAgentKind, tabDisplayName, tabState } from './icons.js';
import { openPopover, closePopover, showTermToast, gitPopSig, refreshGitPopover, tried } from './ui-chrome.js';
import { agentLocale } from './language.js';
import { t, has, errorText, relativeTime } from './i18n.js';
import { noteWtStatus, expireWtStatus } from './card-status.js';
import { repoGroupInfo } from './sidebar-order.js';
import { jobOf, shownCheckJob, shownPushJob } from './repo-job.js';
import { makeWindow, winButton, winCard, winGroup, winIcon, winKeys, winRow } from './window.js';

export { shownPushJob, shownCheckJob };

// What follows a merge, in the spoken name of its button (', then verify'): in sight it is a row of the window.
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

// Where a tab works: the worktree it was opened in, else its folder.
export const placeOf = (term) => (term && ((term.labels && term.labels['swarmbox.worktree']) || term.cwd)) || '';

// One action of the box on a worktree (or a repository): what it gave ({ job } when it runs on), or null after a toast with why not.
async function act(group, action, target, args, failed) {
  try {
    const o = await actGroup(group, action, target, args);
    return o.result || { job: o.job };
  } catch (err) {
    showTermToast(wtErrorText(err.data, failed), 'error', 8000);
    return null;
  }
}
const askResolve = (term, done) => act('worktrees', 'resolve', placeOf(term), { session: term.address }, t('worktrees.resolve_failed')).then((d) => { if (d) showTermToast(done); });

// Why Merge is not offered (status merge_block: detached, base gone, base checked out in another worktree), in words; '' when it is
export function mergeBlockText(st) {
  const b = st && st.merge_block;
  if (!b || !b.code || !has(`worktrees.block_${b.code}`)) return '';
  return t(`worktrees.block_${b.code}`, { base: b.base || st.base || '', worktree: b.worktree || '', sha: String(b.head || st.head || '').slice(0, 7) });
}

// A button that asks twice (an action that drops work or rewrites main): the first press arms it (its words say what the second
// press does, in the danger colours), the second runs it; it disarms by itself after ARM_MS.
const ARM_MS = 4000;
function armTwice(btn, armedText, run) {
  let timer = null;
  const idleText = btn.textContent;
  const disarm = () => {
    clearTimeout(timer);
    timer = null;
    btn.textContent = idleText;
    btn.classList.remove('is-armed');
    btn.removeAttribute('aria-pressed');
  };
  btn.addEventListener('click', () => {
    if (timer) { disarm(); run(); return; }
    btn.textContent = armedText;
    btn.classList.add('is-armed');
    btn.setAttribute('aria-pressed', 'true');
    timer = setTimeout(disarm, ARM_MS);
  });
}

// ---- The parts of the Git windows (window.js has the ones of every window; their style is "Git windows" in app.css) ----

const code = (text) => el('code', { text });
const badge = (tone, text) => el('span', { class: `s-badge ${tone}`, text });
const lines = (added, deleted) => [el('span', { class: 'wt-add', text: `+${added || 0}` }), el('span', { class: 'wt-del', text: `−${deleted || 0}` })];

// "a into b", the two branches as code
function intoWords(branch, base) {
  const names = [branch, base];
  return t('worktrees.into', { branch: '\u00010\u0001', base: '\u00011\u0001' }).split('\u0001').map((part, i) => (i % 2 ? code(names[part]) : part));
}

// gitSummary({ push, dirty, finish }) -> what waits in a project, in few words: '3 to push · 1 to commit · 2 worktrees to finish', or ''
export const gitSummary = ({ push, dirty, finish }) => [push && t('worktrees.sum_push', { n: push }), dirty && t('worktrees.sum_commit', { n: dirty }), finish && t('worktrees.sum_finish', { n: finish })].filter(Boolean).join(' · ');

// The face of a project and of an agent, and the way back from a worktree to its project
const projectFace = (group) => (typeof actions.projectTile === 'function' ? actions.projectTile(group) : 'branch');
function agentFace(term) {
  const face = el('span', { class: 'wt-face' });
  face.innerHTML = pixelIconHtml(tabAgentKind(term) || 'shell');
  return face;
}
const CHEVRON = (d) => `<svg viewBox="0 0 16 16" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${d}"/></svg>`;
function backButton(group) {
  const b = el('button', { type: 'button', class: 'wt-back', title: t('worktrees.back_to', { name: group.name }), 'aria-label': t('worktrees.back_to', { name: group.name }), onClick: () => openRepoWorktreesPopover(group) });
  b.innerHTML = CHEVRON('M10 4 6 8l4 4');
  return b;
}

let nameSeq = 0;
const newId = () => `wt-name-${++nameSeq}`;

// A row of the "How" of a merge: one of a few ways, all in sight. items: [[value, label]].
function choiceRow({ title, name = title, desc = null, items, current, onChange }) {
  const buttons = items.map(([val, label]) => el('button', { type: 'button', role: 'radio', 'data-val': val, 'aria-checked': String(val === current), text: label,
    onClick: () => {
      if (val === current) return;
      current = val;
      for (const b of buttons) b.setAttribute('aria-checked', String(b.getAttribute('data-val') === val));
      onChange(val);
    } }));
  return winRow({ title, desc, cls: 'wt-choice', control: el('div', { class: 's-seg', role: 'radiogroup', 'aria-label': name }, buttons) });
}

function switchRow({ title, desc, on, onChange }) {
  const id = newId();
  const sw = el('button', { type: 'button', class: 's-switch', role: 'switch', 'aria-checked': String(on), 'aria-label': title, 'aria-describedby': id,
    onClick: () => { on = !on; sw.setAttribute('aria-checked', String(on)); onChange(on); } });
  return winRow({ title, desc: el('span', { id, text: desc }), control: sw });
}

const afterMergeRow = (current, onChange, desc = null) => choiceRow({
  title: t('worktrees.after_merge'), name: t('worktrees.after_merge_aria'), desc, current, onChange,
  items: [['none', t('worktrees.after_none')], ['verify', t('worktrees.after_verify')], ['verify_push', t('worktrees.after_verify_push')]],
});

// The ring turns by the clock of the page: what it is in is drawn again each second of a push, and the new ring goes on from the angle of the old one.
// It is set once the ring is in the page and before it is painted
function spinner() {
  const ring = el('span', { class: 's-spin' });
  queueMicrotask(() => { for (const turn of ring.getAnimations?.({ subtree: true }) || []) turn.startTime = 0; });
  return ring;
}
const loadingWindow = (icon, title, text) => makeWindow({ icon, title, body: [winCard(el('div', { class: 'win-row wt-loading', role: 'status' }, [spinner(), text]))] });

// The tab comes to the front, with the keys in it
function goTo(tab) {
  closePopover();
  if (state.activeId !== tab) {
    if (typeof actions.connectPty === 'function') actions.connectPty(tab);
  } else if (typeof actions.focusTerminalIfDesktop === 'function') {
    actions.focusTerminalIfDesktop();
  }
}

// Where the person is in what is about to be drawn again: how far it is scrolled, and the button with the focus, known by its words within
// the same row (data-key). Gives what puts them back in the new one.
function holdPlace(root) {
  const nameOf = (b) => [b.closest('[data-key]')?.dataset.key, b.dataset.val, b.getAttribute('aria-label') || b.textContent].join('\n');
  const top = root.querySelector('.win-body')?.scrollTop || 0;
  const a = document.activeElement;
  const held = a && a.matches('button') && root.contains(a) ? nameOf(a) : null;
  return (next) => {
    const body = next.querySelector('.win-body');
    if (body) body.scrollTop = top;
    const same = held === null ? null : [...next.querySelectorAll('button')].find((b) => !b.disabled && nameOf(b) === held);
    if (same) same.focus({ preventScroll: true });
  };
}

// Shows a Git window that reads its state again by itself (refreshGitPopover): run(r) draws it anew. refresh: it is being drawn again.
function openGitWindow(win, { label, refresh, sig, run }) {
  const back = refresh && dom.popoverEl ? holdPlace(dom.popoverEl) : null;
  openPopover(win, null, { label });
  if (back) back(dom.popoverEl);
  state.gitPopRefresh = { sig, run };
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
  const parked = ctx.kind === 'parked';
  const mode = state.worktreePrefs.mode;
  const open = (where) => {
    closePopover();
    if (parked) resumeSession(ctx.session, where);
    else if (typeof actions.spawnTab === 'function') actions.spawnTab(ctx.preset || 'agent', { cwd: ctx.cwd, agent: ctx.agent, worktree_choice: where, context: ctx.context, view: ctx.view });
  };
  const extra = parked ? t('worktrees.starts_fresh') : state.worktreePrefs.copy_env ? t('worktrees.copies_env') : '';
  const title = t('worktrees.collision_title', { repo: (col.repository && col.repository.name) || t('worktrees.repo_fallback') });
  openPopover(makeWindow({
    icon: 'folder',
    title,
    sub: t('worktrees.collision_sub', { n: (col.here && col.here.length) || 1 }),
    body: [
      winCard(
        winRow({ lead: 'branch', title: t('worktrees.new_worktree'), desc: [t('worktrees.isolated_branch', { branch: col.branch || 'HEAD' }), extra].filter(Boolean).join(' ') }),
        winRow({ lead: 'folder', title: t('worktrees.same_folder'), desc: t(parked ? 'worktrees.goes_on' : 'worktrees.hint_share') }),
      ),
      winCard(winRow({
        title: t('worktrees.mode_label'),
        desc: ['ask', 'auto', 'off'].includes(mode) ? t(`settings.worktree_mode_${mode}`) : mode,
        control: winButton(t('worktrees.change_in_settings'), { onClick: () => {
          closePopover();
          if (typeof actions.openSettings === 'function') actions.openSettings('box');
        } }),
      })),
    ],
    hint: winKeys(['↵', t('worktrees.new_worktree')]),
    actions: [
      winButton(t('worktrees.same_folder'), { onClick: () => open('same') }),
      winButton(t('worktrees.new_worktree'), { kind: 'primary', onClick: () => open('new') }),
    ],
  }), null, { label: title });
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


// What happens to a merge now (`after` of the core): its agent checks it, the box does, or nobody; '' when nothing was asked.
export function afterText(after) {
  if (!after) return '';
  const which = after.push ? 'push' : 'verify';
  if (after.by === 'agent') return t(`worktrees.handoff_agent_${which}`, { title: (after.agent && after.agent.title) || t('worktrees.main_agent') });
  if (after.by === 'box') return t(`worktrees.handoff_backend_${which}`, { cmd: after.cmd || t('worktrees.checks') });
  return t(`worktrees.handoff_manual_${which}`);
}

// A "commit and merge" that waited for its agent ended: what came of it, from the event of the box.
export function mergeEventText({ type, data: d }) {
  if (type === 'worktree.merged') return t('worktrees.merged', { branch: d.branch, base: d.into });
  const why = has(`worktrees.waited_${d.reason}`) ? t(`worktrees.waited_${d.reason}`, { branch: d.branch, base: d.into }) : d.message;
  const files = (d.files || []).map((f) => f.path).join(', ');
  return `${t('worktrees.merge_failed')}: ${why}${files ? ` (${files})` : ''}`;
}
export function tellMerge(event) {
  const ok = event.type === 'worktree.merged';
  showTermToast(mergeEventText(event), ok ? 'ok' : 'error', ok ? 4200 : 8000);
}

// Main brought up to its upstream by the box (fetch, then fast-forward only): no agent, nothing to resolve. The popover stays open
// and reads the state again (a branch merged by a pull request then shows as landed, ready to close).
function pullMainButton(repoRoot, base, upstream, kind = '') {
  const b = winButton(t('worktrees.pull_base', { base, upstream }), { kind, onClick: async () => {
    b.disabled = true;
    const d = await runMainRepoAction(repoRoot, 'pull', (r) => (r.up_to_date
      ? t('worktrees.pull_up_to_date', { base, upstream: r.upstream || upstream })
      : t('worktrees.pulled', { n: r.commits, base, upstream: r.upstream || upstream })));
    b.disabled = false;
    if (d) refreshGitPopover();
  } });
  return b;
}

export async function runMainRepoAction(repoRoot, action, okMsg, args = {}) {
  const d = await act('repositories', action, repoRoot, args, t('worktrees.action_failed', { action }));
  const msg = d && (typeof okMsg === 'function' ? okMsg(d) : okMsg);
  if (msg) showTermToast(msg, 'ok');
  return d;
}

// ---- Push now: the job the server runs (phase, live output, result), shown on the main card and in the sidebar pill ----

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

// The box's elapsed time of a job, and what passed here since it was read
function pushElapsed(job) {
  if (job.elapsed_ms == null) return null;
  return job.elapsed_ms + (job.state === 'pushing' && job._seenAt ? Date.now() - job._seenAt : 0);
}

const pushWatch = new Map(); // repo root -> { job, toast }

function pushSectionFor(root) {
  if (!dom.popoverEl) return null;
  for (const sec of dom.popoverEl.querySelectorAll('.wt-push')) if (sec.dataset.repo === root) return sec;
  return null;
}

// Follows a running push each second: refreshes its section of the popover in place, and when it ends re-renders the popover or,
// if the popover no longer shows it, says how it ended in a toast (toast: the person started it here).
export function followPush(root, id, { toast = false } = {}) {
  const live = pushWatch.get(root);
  if (live) { if (toast) live.toast = true; return; }
  const w = { job: null, toast };
  pushWatch.set(root, w);
  const tick = async (timed = false) => {
    let job = null;
    try {
      job = jobOf({ job: await api('GET', `/box/v1/jobs/${id}`, undefined, { background: timed }) });
    } catch (_) {}
    if (job) { job._seenAt = Date.now(); w.job = job; }
    const sec = pushSectionFor(root);
    if (job && sec && sec._ctx) {
      const next = renderPushSection(job, sec._ctx.rs, sec._ctx.group);
      const back = holdPlace(sec);
      sec.replaceWith(next);
      back(next);
    }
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

const STEP_SIGN = { done: '✓', now: '●', bad: '✕' };
const pushStep = (at, text) => el('div', { class: `wt-step${at ? ` is-${at}` : ''}` }, [el('span', { class: 'wt-step-sign', text: STEP_SIGN[at] || '○' }), el('span', { text })]);

// How a push or a check goes: its sign, what it is doing, and at the right its time and its log
function jobRow({ running, ok, title, desc = null, time = null, log = null }) {
  return winRow({
    lead: running ? spinner() : ok ? 'check' : 'alert',
    title,
    desc,
    cls: running ? 'wt-job' : `wt-job is-${ok ? 'ok' : 'bad'}`,
    control: [
      time === null ? null : el('span', { class: 'win-value', text: time }),
      log ? winButton(t('worktrees.view_log'), { onClick: () => {
        closePopover();
        if (typeof actions.openLogInDrawer === 'function') actions.openLogInDrawer(...log);
      } }) : null,
    ],
  });
}

function renderPushSection(job, rs, group) {
  const upstream = job.upstream || rs.upstream || 'origin';
  const elapsed = pushElapsed(job);
  const pushing = job.state === 'pushing';
  const pushed = job.state === 'pushed';
  const range = job.from && job.head ? `${job.from}..${job.head}` : '';
  let title;
  let desc = null;
  if (pushing) {
    title = job.phase === 'hook' ? t('worktrees.push_phase_hook') : t('worktrees.push_phase_send', { upstream });
  } else if (pushed) {
    const sent = !job.up_to_date && job.commits > 0;
    const what = sent ? t('worktrees.pushed_commits', { n: job.commits, upstream }) : t('worktrees.push_up_to_date', { upstream });
    title = job.verified && sent ? `${t('worktrees.verified_pushed')} · ${what}` : what;
    // up to date: the branch looked ahead (the local view of the upstream was behind), so say plainly that this push sent nothing
    if (job.up_to_date) desc = t('worktrees.push_nothing_sent', { upstream });
    // with a hook the range goes on the "sent" step
    else if (range && !job.hook) desc = code(range);
  } else {
    title = job.phase === 'hook' && job.hook ? t('worktrees.push_refused_hook') : t('worktrees.push_refused');
  }

  // The steps, when a hook runs first: what runs now, what comes next, how long each took. A push that found the upstream up to date has
  // none: git ran the hook with nothing to check and sent nothing, so "hook 0:00 · sent 0:00" would tell of work that did not happen.
  const steps = [];
  if (job.hook && !(pushed && job.up_to_date)) {
    const hookMs = job.hook_ms;
    const sendMs = hookMs != null && job.elapsed_ms != null ? job.elapsed_ms - hookMs : null;
    const n = rs.ahead_origin > 0 ? rs.ahead_origin : (job.commits || 0);
    if (pushing && job.phase === 'hook') {
      steps.push(pushStep('now', t('worktrees.push_step_hook', { hook: job.hook })), pushStep('', t('worktrees.push_step_send', { n, upstream })));
    } else if (pushing) {
      steps.push(pushStep('done', hookMs != null ? t('worktrees.push_step_hook_done', { time: fmtDur(hookMs) }) : t('worktrees.push_step_hook', { hook: job.hook })),
        pushStep('now', t('worktrees.push_step_send', { n, upstream })));
    } else if (pushed) {
      steps.push(pushStep('done', t('worktrees.push_step_hook_done', { time: fmtDur(hookMs) })),
        pushStep('done', `${t('worktrees.push_step_sent', { time: fmtDur(sendMs) })}${range ? ` · ${range}` : ''}`));
    } else if (job.phase === 'hook') {
      steps.push(pushStep('bad', t('worktrees.push_step_hook', { hook: job.hook })));
    }
  }

  // What the hook or git printed last: progress while it runs, the reason when it was refused
  const tail = pushed ? [] : pushTail(job);
  if (job.state === 'push_failed' && !tail.length && job.error) tail.push(job.error);

  const fix = job.state === 'push_failed' && rs.agent ? winButton(t('worktrees.ask_agent_fix'), { kind: 'primary', onClick: async () => {
    closePopover();
    await runMainRepoAction(group.root, 'fix_push', t('worktrees.asked_fix_push'));
  } }) : null;

  const sec = el('div', { class: 'wt-push' }, [
    jobRow({ running: pushing, ok: pushed, title, desc, time: elapsed == null ? null : fmtDur(elapsed),
      log: job.output ? [`${group.name} · ${t('worktrees.log_push')}`, job.hook || '', job.output] : null }),
    steps.length || tail.length || fix ? el('div', { class: 'wt-push-more' }, [
      steps.length ? el('div', { class: 'wt-steps' }, steps) : null,
      tail.length ? el('div', { class: 'wt-tail' }, tail.map((line) => el('div', { text: line, title: line }))) : null,
      fix ? el('div', { class: 'wt-acts' }, [fix]) : null,
    ]) : null,
  ]);
  sec.dataset.repo = group.root;
  sec._ctx = { rs, group };
  return sec;
}

const deleteTab = (termId) => tried(() => leaves(termId, () => closeTab(termId)), 'chrome.close_failed');

// Every close button goes through here: an agent in a worktree that still holds work (uncommitted changes or
// commits ahead) opens the worktree popover to decide what to do with it, unless another agent is still in that worktree; anything else closes at once, unless opts.arm, asked
// just before, says this press only arms the button (a tab mid-turn: tabs.js closeTab).
export async function requestCloseTab(termId, opts = {}) {
  const close = () => (typeof opts.arm === 'function' && opts.arm() ? null : deleteTab(termId));
  const term = state.terminals.find((x) => x.address === termId);
  const dir = term && term.labels && term.labels['swarmbox.worktree'];
  if (!dir) return close();
  if (state.terminals.some((x) => x !== term && tabAgentKind(x) && x.labels && x.labels['swarmbox.worktree'] === dir)) return close();
  let st = null;
  try { st = await asking(termId, () => readGroup('worktrees', { view: 'status', query: { worktree: placeOf(term) } })); } catch (_) {}
  if (!st || (!st.dirty && !(st.ahead > 0))) return close();
  return openWorktreePopover(termId, { closing: true, status: st });
}

// The merge of a window: `how`, the card with its ways (squash or not, what follows it and, unless the tab is closing anyway, whether the
// worktree goes), and `button`, whose words follow them. Each change is saved as the merge preference. words(squash) -> [label, spoken name].
// afterBy(after): who does what follows, or ''.
function mergePlan({ closing, words, afterBy, onMerge }) {
  const prefs = loadMergePrefs();
  const byId = newId();
  const by = el('span', { id: byId });
  const button = winButton('', { kind: 'primary', 'aria-describedby': byId, onClick: () => onMerge(prefs) });
  const sync = () => {
    const [label, name] = words(prefs.squash);
    button.textContent = label;
    button.setAttribute('aria-label', `${name}${afterSpoken(prefs.afterMerge)}`);
    by.textContent = afterBy(prefs.afterMerge);
  };
  const set = (key) => (value) => { prefs[key] = value; saveMergePrefs(prefs); sync(); };
  sync();
  const how = winGroup(t('worktrees.how'), winCard(
    choiceRow({ title: t('worktrees.opt_commits'), current: prefs.squash ? 'one' : 'all', onChange: (v) => set('squash')(v === 'one'),
      items: [['all', t('worktrees.opt_commits_all')], ['one', t('worktrees.opt_commits_one')]] }),
    afterMergeRow(prefs.afterMerge, set('afterMerge'), by),
    // Closing already means the tab goes away, so the merge always cleans up
    closing ? null : switchRow({ title: t('worktrees.opt_clean'), desc: t('worktrees.opt_clean_hint'), on: prefs.clean, onChange: set('clean') }),
  ));
  return { how, button };
}

// How to merge, for the merge preferences (`merge` of the core's worktrees, `then` of its `commit`).
function mergeRequestOpts(mPrefs, closing) {
  return {
    clean: Boolean(mPrefs.clean || closing),
    squash: Boolean(mPrefs.squash),
    verify: mPrefs.afterMerge === 'verify' || mPrefs.afterMerge === 'verify_push',
    push: mPrefs.afterMerge === 'verify_push',
  };
}

const FILES_SHOWN = 4;
const COMMITS_SHOWN = 4;

// What a merge of this worktree takes: its files with the lines of each, and its commits
function whatGoesIn(st) {
  if (!(st.ahead > 0)) return [];
  const files = Array.isArray(st.files) ? st.files : [];
  const commits = Array.isArray(st.commits) ? st.commits : [];
  const ds = st.diff_stat;
  const counted = ds && typeof ds.files === 'number';
  if (!commits.length && !ds) return [];
  return [
    winGroup(t('worktrees.what_goes_in'), winCard(
      files.slice(0, FILES_SHOWN).map((f) => el('div', { class: 'wt-line' }, [el('code', { class: 'wt-line-main', text: f.path, title: f.path }), ...lines(f.added, f.deleted)])),
      el('div', { class: 'wt-line wt-total' }, [
        el('span', { class: 'wt-line-main' }, counted ? [t('worktrees.files_count', { n: ds.files }), ' ', ...lines(ds.insertions, ds.deletions)] : t('worktrees.commits_ahead', { n: st.ahead })),
        winButton(t('worktrees.view_diff'), { onClick: () => {
          closePopover();
          if (typeof actions.openDiffInDrawer === 'function') actions.openDiffInDrawer(st.path, `${st.branch} vs ${st.base}`);
        } }),
      ]),
    )),
    commits.length ? winGroup(t('worktrees.commits'), winCard(
      commits.slice(0, COMMITS_SHOWN).map((c) => el('div', { class: 'wt-line' }, [
        el('span', { class: 'wt-line-main', text: c.subject || '', title: c.subject || '' }),
        el('code', { class: 'wt-dim', text: String(c.sha || '').slice(0, 7) }),
        c.time || c.rel_time ? el('span', { class: 'wt-dim', text: c.time ? relativeTime(c.time) : c.rel_time }) : null,
      ])),
      commits.length > COMMITS_SHOWN ? el('div', { class: 'wt-line wt-dim', text: t('worktrees.more_commits', { n: commits.length - COMMITS_SHOWN }) }) : null,
    )) : null,
  ];
}

// How the worktree stands, when something is to be known before a merge: { tone, icon, title, desc }, or null when it can just go in.
// A desc that is why Merge is not offered is a note of its own (role).
function standingOf(st, canPullMain) {
  const { base } = st;
  const block = mergeBlockText(st);
  const why = (text) => el('span', { role: 'note', text });
  if (st.dirty) {
    return { tone: 'warn', icon: 'pencil', title: t('worktrees.uncommitted_changes', { n: st.uncommitted_count }),
      desc: block ? why(block) : st.main_dirty ? why(t('worktrees.base_uncommitted', { base })) : t('worktrees.dirty_sub') };
  }
  if (block && (st.ahead > 0 || st.base_missing)) return { tone: 'warn', icon: 'alert', title: t('worktrees.no_merge_title'), desc: why(block) };
  if (st.ahead === 0) {
    return { tone: 'ok', icon: 'check', title: t('worktrees.nothing_to_merge'),
      desc: st.landed_in && st.landed_in !== base ? t('worktrees.already_in', { ref: st.landed_in }) : t('worktrees.no_commits_ahead', { base }) };
  }
  if (st.landed_upstream) {
    const upstream = st.base_upstream;
    return { tone: 'ok', icon: 'check', title: t('worktrees.landed_title', { upstream }),
      desc: canPullMain ? t('worktrees.landed_upstream_sub', { base, n: st.main_behind_origin })
        : why(st.main_branch !== base ? t('worktrees.landed_upstream_other_branch', { base })
          : st.main_dirty ? t('worktrees.base_uncommitted', { base }) : t('worktrees.landed_upstream_diverged', { base, upstream })) };
  }
  if (!st.can_merge) {
    return { tone: 'warn', icon: 'alert', title: t('worktrees.conflict_title', { base }),
      desc: t('worktrees.conflict_in', { files: (st.conflict_files || []).join(', ') || t('worktrees.files_fallback') }) };
  }
  if (st.main_dirty) return { tone: 'warn', icon: 'pencil', title: t('worktrees.base_uncommitted', { base }), desc: t('worktrees.base_dirty_sub') };
  return null;
}

function worktreeBadge(st) {
  const [tone, key] = st.dirty ? ['warn', 'dirty'] : st.base_missing ? ['warn', 'base_missing'] : st.merge_block ? ['warn', 'blocked']
    : !st.can_merge ? ['warn', 'conflict'] : st.ahead > 0 ? [st.main_dirty ? 'warn' : 'ok', st.main_dirty ? 'waits' : 'no_conflicts'] : ['ok', 'empty'];
  return badge(tone, t(`worktrees.badge_${key}`));
}

export async function openWorktreePopover(termId, opts = {}) {
  const refresh = opts.refresh || null;
  const closing = !!opts.closing;
  const term = state.terminals.find((x) => x.address === termId);
  if (!term) return;
  const from = opts.from || null; // the window of its project, when it was opened from there
  const title = closing ? t('worktrees.closing_title') : tabDisplayName(term);
  if (!refresh && !opts.status) openPopover(loadingWindow('merge', title, t('worktrees.checking_status')), null, { label: title });

  let st = opts.status || null;
  if (!st) try {
    // the 4-s refresh of an open popover is a timer's: a background request (background.js); a failure of it keeps what shows
    st = await readGroup('worktrees', { view: 'status', query: { worktree: placeOf(term) }, background: Boolean(refresh), fallback: t('worktrees.not_a_worktree') });
  } catch (err) {
    if (refresh) return;
    openPopover(makeWindow({ icon: 'alert', tone: 'warn', title: t('worktrees.unavailable_title'), sub: err.message || t('worktrees.unavailable_body'),
      actions: winButton(t('worktrees.close'), { onClick: closePopover }) }), null, { label: t('worktrees.unavailable_title') });
    return;
  }

  noteWtStatus(termId, st); // the card's work chip follows what the popover read
  let repoSt = (st.repo_root && state.repoStatuses[st.repo_root]) || null;
  if (st.repo_root) {
    try { repoSt = await readGroup('repositories', { view: 'status', query: { path: st.repo_root }, background: Boolean(refresh) }); } catch (_) {}
  }
  const sig = gitPopSig([st, repoSt]);
  if (refresh && (state.gitPopRefresh !== refresh || !state.popoverOpen || refresh.sig === sig)) return;
  const { base } = st;
  const repoName = (term.repo && term.repo.name) || String(st.repo_root || '').split('/').filter(Boolean).pop() || '';
  const mainAgent = (repoSt && repoSt.agent) || null;
  const verifyCmd = st.verify_cmd || (repoSt && repoSt.verify_cmd) || '';
  // main can be brought up to its upstream by fast-forward: on the base, no tracked change, no commit of its own, behind it
  const canPullMain = Boolean(st.repo_root && st.main_upstream && st.main_branch === base && !st.main_dirty
    && !(st.main_ahead_origin > 0) && st.main_behind_origin > 0);
  const afterBy = (after) => (after === 'none' ? '' : mainAgent ? t('worktrees.after_by_agent', { base })
    : verifyCmd ? t('worktrees.after_by_box', { cmd: verifyCmd }) : t('worktrees.after_by_nobody', { base }));

  let how = null;       // the card of a merge's ways
  let control = null;   // beside how the worktree stands
  const does = [];      // the main button of the foot
  if (st.dirty) {
    const askCommit = async (thenMerge) => {
      closePopover();
      if (!await act('worktrees', 'commit', st.path, { session: termId, ...(thenMerge ? { then: thenMerge } : {}) }, t('worktrees.commit_failed'))) return;
      showTermToast(thenMerge
        ? t('worktrees.asked_commit_then_merge', { base })
        : t('worktrees.asked_commit'), 'ok', thenMerge ? 3600 : 2600);
    };
    // Commit & merge: the agent commits, the box merges once its turn ends (not offered while the base is dirty).
    if (!st.main_dirty && !st.waiting && !st.merge_block) {
      const plan = mergePlan({ closing, afterBy, onMerge: (prefs) => askCommit(mergeRequestOpts(prefs, closing)),
        words: (squash) => (squash ? [t('worktrees.commit_squash'), t('worktrees.commit_squash_into', { base })] : [t('worktrees.commit_merge'), t('worktrees.commit_merge_into', { base })]) });
      how = plan.how;
      control = winButton(t('worktrees.ask_commit'), { onClick: () => askCommit(null) });
      does.push(plan.button);
    } else {
      does.push(winButton(t('worktrees.ask_commit'), { kind: 'primary', onClick: () => askCommit(null) }));
    }
  } else if (st.merge_block && (st.ahead > 0 || st.base_missing)) {
    // Merge is not offered: the reason is in how it stands
  } else if (st.ahead > 0 && st.landed_upstream) {
    // its changes are all in the upstream already: the worktree holds nothing to lose, whatever state main is in here
    control = removeWorktreeButton(st.path, t('worktrees.removed_landed', { upstream: st.base_upstream }));
    // merged upstream (a pull request): pulling main lands it; a merge here would fork main from its upstream
    if (canPullMain) does.push(pullMainButton(st.repo_root, base, st.base_upstream, 'primary'));
  } else if (st.ahead > 0 && !st.can_merge) {
    does.push(resolveButton(term, base, 'primary'));
  } else if (st.ahead > 0 && st.main_dirty) {
    if (mainAgent && st.repo_root) {
      control = winButton(t('worktrees.focus_base', { base }), { onClick: () => goTo(mainAgent.tab) });
      does.push(winButton(t('worktrees.ask_main_commit'), { kind: 'primary', onClick: async () => {
        closePopover();
        await runMainRepoAction(st.repo_root, 'commit', t('worktrees.asked_title_commit', { title: mainAgent.title || t('worktrees.main_agent') }));
      } }));
    } else {
      const mainTerm = state.terminals.find((x) => x.repo && x.repo.root === st.repo_root && !(x.labels && x.labels['swarmbox.worktree']));
      if (mainTerm) does.push(winButton(t('worktrees.focus_base', { base }), { kind: 'primary', onClick: () => goTo(mainTerm.address) }));
    }
  } else if (st.ahead > 0) {
    const plan = mergePlan({ closing, afterBy, onMerge: (prefs) => mergeNow(termId, st, prefs, closing),
      words: (squash) => { const verb = t(squash ? 'worktrees.verb_squash' : 'worktrees.verb_merge'); return [verb, t('worktrees.verb_into', { verb, base })]; } });
    how = plan.how;
    does.push(plan.button);
  } else {
    does.push(removeWorktreeButton(st.path, t('worktrees.removed_empty'), 'primary'));
  }

  const stands = standingOf(st, canPullMain);
  const more = [];
  // main behind its upstream: pull it first (what the worktree is measured, merged and synced against), unless the pull is the
  // main action above already
  if (canPullMain && !(st.ahead > 0 && st.landed_upstream)) {
    more.push(winRow({ title: t('worktrees.pull_title', { n: st.main_behind_origin, base, upstream: st.main_upstream }), desc: t('worktrees.pull_desc'),
      control: pullMainButton(st.repo_root, base, st.main_upstream) }));
  }
  if (!st.dirty && st.behind > 0) more.push(syncRow(term, st, closing));
  more.push(winRow({ title: t('worktrees.pr_title'), desc: t('worktrees.pr_desc'), control: winButton(t('worktrees.push_pr'), { onClick: async () => {
    closePopover();
    if (!(await tried(() => sendTo(termId, buildPushPrPrompt(st.branch, base)), 'worktrees.ask_failed'))) return;
    showTermToast(t('worktrees.asked_push_pr'));
  } }) }));

  const keep = closing
    ? winButton(t('worktrees.close_keep'), { kind: 'quiet', onClick: async () => {
      closePopover();
      if (await deleteTab(termId)) showTermToast(t('worktrees.closed_kept', { branch: st.branch }));
    } })
    : winButton(t('worktrees.keep_worktree'), { kind: 'quiet', onClick: closePopover });

  openGitWindow(makeWindow({
    cls: 'wt-win',
    lead: from ? backButton(from) : null,
    icon: agentFace(term),
    title,
    sub: st.branch ? [`${repoName} · `, ...intoWords(st.branch.replace(/^sb\//, ''), base)] : t('worktrees.detached_at', { sha: String(st.head || '').slice(0, 7) }),
    aside: worktreeBadge(st),
    body: [
      closing ? el('p', { class: 'wt-closing', text: t('worktrees.closing_note') }) : null,
      st.waiting ? winCard(winRow({ lead: 'merge', title: t('worktrees.queued_title'), desc: t('worktrees.merge_queued', { base }), cls: 'wt-item',
        control: winButton(t('worktrees.cancel_merge'), { onClick: async () => {
          closePopover();
          if (await act('worktrees', 'cancel_merge', st.path, {}, t('worktrees.action_failed', { action: 'cancel' }))) showTermToast(t('worktrees.queued_cancelled'));
        } }) })) : null,
      stands ? winCard(winRow({ lead: stands.icon, title: stands.title, desc: stands.desc, control, cls: `wt-item is-${stands.tone}` })) : null,
      whatGoesIn(st),
      how,
      winGroup(t('worktrees.more_actions'), el('div', { class: 'win-card wt-more' }, more)),
    ],
    hint: st.ahead > 0 ? t('worktrees.commits_ahead', { n: st.ahead }) : null,
    actions: [keep, ...does],
  }), { label: title, refresh, sig, run: (r) => openWorktreePopover(termId, { refresh: r, closing, from }) });
}

async function mergeNow(termId, st, prefs, closing) {
  const cardOrder = [...document.querySelectorAll('[data-row-for][data-place="card"]')].map((c) => c.dataset.rowFor);
  closePopover();
  const d = await act('worktrees', 'merge', st.path, mergeRequestOpts(prefs, closing), t('worktrees.merge_failed'));
  if (!d) return;
  // one toast says what happened: merged, whether the worktree went with its tab, and what the verification step does next
  const removed = d.cleaned === undefined ? Boolean(prefs.clean || closing) : Boolean(d.cleaned);
  const merged = t(removed ? 'worktrees.merged_cleaned' : 'worktrees.merged', { branch: st.branch, base: st.base });
  // the tab stays (kept, or git kept the worktree): its card still counts the commits it had ahead until it reads them again
  expireWtStatus(termId);
  if (typeof actions.renderTabs === 'function') actions.renderTabs();
  if (d.clean_error) {
    // merged, but git kept the worktree: say both, and why
    showTermToast(`${merged} · ${wtErrorText({ error: d.clean_error.err, message: d.clean_error.msg }, t('worktrees.remove_failed'))}`, 'error', 8000);
    return;
  }
  const next = afterText(d.after);
  showTermToast(next ? `${merged} · ${next}` : merged, 'ok', 3600);
  if (removed) focusAfterTabClosed(termId, cardOrder);
}

function resolveButton(term, base, kind = '') {
  return winButton(t('worktrees.resolve_with_agent'), { kind, onClick: async () => {
    closePopover();
    await askResolve(term, t('worktrees.asked_resolve', { base }));
  } });
}

// The base brought into a clean worktree that is behind it; a conflict leaves the button that asks the agent to resolve it
function syncRow(term, st, closing) {
  const { base } = st;
  const words = t('worktrees.sync_with', { base });
  const btn = winButton(words, { onClick: async () => {
    btn.disabled = true;
    btn.textContent = t('worktrees.syncing');
    try {
      await actGroup('worktrees', 'sync', st.path);
      showTermToast(t('worktrees.synced', { branch: st.branch, base }), 'ok');
      openWorktreePopover(term.address, { closing });
    } catch (err) {
      if (err.data && err.data.error === 'sync_conflict') {
        const files = (err.data.conflict_files || []).join(', ');
        showTermToast(files ? t('worktrees.sync_conflict_in', { files }) : t('worktrees.sync_conflict'), 'error', 3600);
        btn.replaceWith(resolveButton(term, base));
        return;
      }
      btn.disabled = false;
      btn.textContent = words;
      showTermToast(wtErrorText(err.data, t('worktrees.sync_failed')), 'error', 8000);
    }
  } });
  return winRow({ title: t('worktrees.behind_base', { n: st.behind, base }), desc: t('worktrees.sync_desc', { base }), control: btn });
}

// Close the tab and remove its worktree, unforced: the server refuses one that still holds work (uncommitted, or commits that are
// neither in the base nor in its upstream), and the toast says why.
function removeWorktreeButton(wtPath, doneText, kind = '') {
  return winButton(t('worktrees.close_remove_worktree'), { kind, onClick: async () => {
    closePopover();
    if (await act('worktrees', 'remove', wtPath, {}, t('worktrees.remove_failed'))) showTermToast(doneText, 'ok');
  } });
}

// A worktree in a list: who is in it, or its branch, how it is, and what can be done with it. open: a press anywhere else on the row
function worktreeRow({ key, lead = 'branch', name, open = null, openTitle = null, desc, acts }) {
  const go = open ? el('span', { class: 'wt-go', 'aria-hidden': 'true' }) : null;
  if (go) go.innerHTML = CHEVRON('M6 4l4 4-4 4');
  return el('div', { class: `win-row wt-item${open ? ' wt-opens' : ''}`, 'data-key': key, onClick: open ? (e) => { if (!e.target.closest('button')) open(); } : null }, [
    el('span', { class: 'row-face', 'aria-hidden': 'true' }, [typeof lead === 'string' ? winIcon(lead) : lead]),
    el('span', { class: 'win-row-words' }, [
      open ? el('button', { type: 'button', class: 'win-row-title wt-name', text: name, title: openTitle, onClick: open }) : el('span', { class: 'win-row-title wt-name', text: name }),
      el('span', { class: 'win-row-desc' }, desc),
    ]),
    el('span', { class: 'wt-acts' }, acts),
    go,
  ]);
}
// What a row says: the quiet words, then how it is, in its color
const says = (quiet, loud, tone) => [[...quiet, ''].filter((x, i) => x || i === quiet.length).join(' · '), el('span', { class: tone ? `is-${tone}` : '' }, loud.filter(Boolean).join(' · '))];

function reopenButton(w) {
  return winButton(t('worktrees.reopen'), { onClick: async () => {
    closePopover();
    show(await tried(() => openWorktree(w.path), 'worktrees.reopen_failed'));
  } });
}

const parkedState = (w) => (w.dirty ? t('worktrees.to_commit', { n: w.uncommitted_count || 1 }) : t('worktrees.to_merge', { n: w.ahead || 0 }));

// A worktree that waits and has no agent: open it again, or drop it. where: what says its project, in a list of several
function parkedRow(w, where = '') {
  const discard = winButton(t('worktrees.discard_remove'), { kind: 'danger' });
  // what the second press drops: the unmerged commits (status ahead), else the uncommitted changes
  const armedText = w.ahead > 0 ? t('worktrees.discard_armed_commits', { n: w.ahead })
    : w.dirty ? t('worktrees.discard_armed_changes', { n: w.uncommitted_count || 1 }) : t('worktrees.discard_armed');
  armTwice(discard, armedText, async () => {
    discard.disabled = true;
    const gone = await act('worktrees', 'remove', w.path, { force: true }, t('worktrees.remove_failed'));
    closePopover();
    if (gone) showTermToast(t('worktrees.removed_worktree', { branch: w.branch || t('worktrees.detached') }), 'ok');
  });
  return worktreeRow({ key: w.path, name: String(w.branch || t('worktrees.detached')).replace(/^sb\//, ''), desc: says([where || t('worktrees.parked')], [parkedState(w)], w.dirty || !w.can_merge ? 'warn' : 'ok'),
    acts: [reopenButton(w), discard] });
}

export function openPendingWorktreesPopover() {
  openPopover(makeWindow({
    cls: 'wt-win',
    icon: 'branch',
    title: t('worktrees.pending_title'),
    sub: t('worktrees.pending_sub'),
    body: [winCard(state.pendingWorktrees.map((w) => parkedRow(w, w.repo_name)))],
    actions: winButton(t('worktrees.close'), { onClick: closePopover }),
  }), null, { label: t('worktrees.pending_title') });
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

// The main checkout: how it stands, the push or the check that runs or ended, and what can be done with it. main: one of its buttons is the
// main one of the window.
function mainCheckout(rs, group) {
  const branch = rs.branch || 'main';
  const vj = shownCheckJob(rs);
  // A running push: the follower's copy is a second old at most, the status's up to 4 seconds
  let pj = shownPushJob(rs);
  const livePj = pj && pushWatch.get(group.root) && pushWatch.get(group.root).job;
  if (livePj && livePj.id === pj.id && pj.state === 'pushing' && livePj.state === 'pushing') pj = livePj;
  const pushing = Boolean(pj && pj.state === 'pushing');
  if (pushing) followPush(group.root, pj.id);
  const loud = [
    pushing ? t('worktrees.badge_pushing') : pj && pj.state === 'push_failed' ? t('worktrees.badge_push_refused')
      : vj && vj.state === 'running' ? t('worktrees.badge_checking') : vj && vj.state === 'failed' ? t('worktrees.badge_check_failed') : '',
    rs.dirty ? t('worktrees.to_commit', { n: rs.uncommitted_count || 1 }) : '',
    rs.ahead_origin > 0 && !pushing ? t('worktrees.to_push', { n: rs.ahead_origin }) : '',
    rs.behind_origin > 0 ? t('worktrees.to_pull', { n: rs.behind_origin }) : '',
  ].filter(Boolean);
  const bad = Boolean(pj && pj.state === 'push_failed') || Boolean(vj && vj.state === 'failed');
  const quiet = [branch, rs.untracked_count > 0 ? t('worktrees.untracked_n', { n: rs.untracked_count }) : '', loud.length ? '' : rs.upstream ? t('worktrees.synced_with', { upstream: rs.upstream }) : t('worktrees.tree_clean')].filter(Boolean);

  let job = null;
  if (pj) {
    job = renderPushSection(pj, rs, group);
  } else if (vj) {
    const failed = vj.state === 'failed';
    const title = vj.state === 'running' ? t('worktrees.running_cmd', { cmd: vj.cmd || t('worktrees.verification') })
      : failed ? (vj.exit_code != null ? t('worktrees.check_failed_exit', { code: vj.exit_code }) : t('worktrees.check_failed'))
        : t(vj.state === 'pushed' ? 'worktrees.verified_pushed' : 'worktrees.checks_passed');
    job = jobRow({ running: vj.state === 'running', ok: !failed, title, desc: vj.cmd && vj.state !== 'running' ? code(vj.cmd) : null,
      log: failed || vj.output || vj.error ? [`${group.name} · ${t(failed ? 'worktrees.log_check_failed' : 'worktrees.log_check_output')}`, vj.cmd || '',
        vj.output || vj.error || t('worktrees.no_output')] : null });
  }

  const fixes = Boolean(pj && pj.state === 'push_failed' && rs.agent);   // its own button is the main one
  const kind = fixes ? '' : 'primary';
  const acts = [];
  if (rs.dirty && rs.agent) {
    acts.push(
      winButton(t('worktrees.focus'), { onClick: () => goTo(rs.agent.tab) }),
      winButton(t('worktrees.ask_main_commit'), { kind, onClick: async () => {
        closePopover();
        await runMainRepoAction(group.root, 'commit', t('worktrees.asked_main_commit'));
      } }),
    );
  } else if (!rs.dirty && rs.ahead_origin > 0) {
    const both = (off) => { testPush.disabled = off; push.disabled = off; push.textContent = t(off ? 'worktrees.pushing_btn' : 'worktrees.push_now'); };
    const testPush = winButton(t('worktrees.test_push'), { kind, onClick: async () => {
      closePopover();
      await runMainRepoAction(group.root, 'verify', (d) => (d.job ? afterText({ by: 'box', push: true, cmd: d.job.detail && d.job.detail.cmd }) : afterText(d)), { push: true });
    } });
    // The popover stays open: the main card follows the push (its phase, the hook's output, how it ended)
    const push = winButton('', { onClick: async () => {
      both(true);
      const d = await runMainRepoAction(group.root, 'push', null);
      if (!d) { both(false); return; }
      followPush(group.root, d.job.id, { toast: true });
      refreshGitPopover();
    } });
    both(pushing);
    acts.push(push, testPush);
  } else if (!rs.dirty && rs.behind_origin > 0 && rs.upstream && rs.branch) {
    acts.push(pullMainButton(group.root, rs.branch, rs.upstream, kind));
  }

  let undo = null;
  if (rs.can_undo_merge) {
    const lm = rs.last_merge || {};
    const btn = winButton(t('worktrees.undo_merge'), { title: t('worktrees.undo_merge_title') });
    armTwice(btn, t('worktrees.undo_armed', { base: branch, branch: lm.branch || '' }), async () => {
      closePopover();
      await runMainRepoAction(group.root, 'undo_merge', (d) => (d && d.restored_branch
        ? t('worktrees.undid_merge_restored', { base: branch, branch: d.restored_branch })
        : t('worktrees.undid_merge', { branch })));
    });
    undo = winRow({ title: t('worktrees.last_merge'), desc: lm.branch ? code(lm.branch) : null, control: btn, cls: 'wt-item' });
  }

  return {
    main: fixes || acts.length > 0,
    node: winCard(
      el('div', { class: 'win-row wt-item' }, [
        el('span', { class: 'row-face', 'aria-hidden': 'true' }, [winIcon('folder')]),
        el('span', { class: 'win-row-words' }, [
          el('span', { class: 'win-row-title', text: t('worktrees.main_folder') }),
          el('span', { class: 'win-row-desc' }, loud.length ? says(quiet, loud, bad ? 'bad' : rs.dirty ? 'warn' : pushing ? '' : 'ok') : quiet.join(' · ')),
        ]),
        acts.length ? el('span', { class: 'wt-acts' }, acts) : null,
      ]),
      job,
      undo,
    ),
  };
}

export async function openRepoWorktreesPopover(group, opts = {}) {
  const refresh = opts.refresh || null;
  if (!group) return;
  const activeWts = (group.activeWorktrees || []);
  const pendingWts = (group.pendingWorktrees || []);
  const total = activeWts.length + pendingWts.length;
  const cachedRs = (group.root && state.repoStatuses[group.root]) || null;
  if (total === 0 && !cachedRs && !group.root) return;

  if (!refresh) openPopover(loadingWindow('branch', group.name, t('worktrees.loading_status', { name: group.name })), null, { label: group.name });

  // the 4-s refresh of an open popover is a timer's: background requests (background.js), and one that fails keeps what shows
  const read = (group_, view, query) => readGroup(group_, { view, query, background: Boolean(refresh) }).catch(() => { failed = true; return null; });
  let failed = false;
  const [fetchedRs, statuses] = await Promise.all([
    group.root ? read('repositories', 'status', { path: group.root }) : null,
    Promise.all(activeWts.map(async (term) => ({ t: term, st: await read('worktrees', 'status', { worktree: placeOf(term) }) }))),
  ]);
  if (refresh && failed) return;
  const rs = fetchedRs || cachedRs;
  const sig = gitPopSig([rs, statuses.map(({ st }) => st), pendingWts]);
  if (refresh && (state.gitPopRefresh !== refresh || !state.popoverOpen || refresh.sig === sig)) return;

  const checkout = rs ? mainCheckout(rs, group) : null;
  const targetBranch = (rs && rs.branch) || 'main';
  const prefs = loadMergePrefs();
  const verify = () => prefs.afterMerge === 'verify' || prefs.afterMerge === 'verify_push';
  const push = () => prefs.afterMerge === 'verify_push';
  const rowMergeBtns = [];
  const rowMergeLabel = () => t(prefs.afterMerge === 'verify' ? 'worktrees.merge_and_verify' : push() ? 'worktrees.merge_and_push' : 'worktrees.verb_merge');

  // All of them at once: the box merges the ready ones (when >= 2), or the Sysop (when it is up) takes each to its end
  const readyCount = statuses.filter(({ st }) => st && !st.dirty && st.ahead > 0 && st.can_merge && !st.main_dirty).length;
  const batch = [];
  if (readyCount >= 2 && group.root) {
    batch.push(winRow({ title: t('worktrees.ready_title', { n: readyCount }), desc: t('worktrees.ready_desc'), cls: 'wt-item',
      control: winButton(t('worktrees.merge_all'), { kind: checkout && checkout.main ? '' : 'primary', onClick: async () => {
        closePopover();
        const d = await act('repositories', 'merge_all', group.root, { clean: true, verify: verify(), push: push() }, t('worktrees.batch_failed'));
        if (!d) return;
        const failedOnes = d.left.filter((x) => x.reason === 'failed').length;
        const said = `${t('worktrees.merged_n', { n: d.merged.length })}${failedOnes ? ` (${t('worktrees.n_failed', { n: failedOnes })})` : ''}`;
        const next = afterText(d.after);
        showTermToast(next ? `${said} · ${next}` : said, failedOnes ? '' : 'ok', 3800);
      } }) }));
  }
  if (state.lastSysopSnap && state.lastSysopSnap.up && total >= 1 && group.root) {
    batch.push(winRow({ title: t('worktrees.sysop_merge_row', { n: total }), desc: t('worktrees.sysop_merge_desc', { target: targetBranch }), cls: 'wt-item',
      control: winButton(t('worktrees.ask_sysop'), {
        kind: batch.length || (checkout && checkout.main) ? '' : 'primary',
        title: t('worktrees.sysop_merge_title', { repo: group.name, target: targetBranch }),
        onClick: () => {
          const goal = buildSysopMergeAllGoal({
            repoName: group.name,
            repoRoot: group.root,
            targetBranch,
            mainDirty: Boolean(rs && rs.dirty),
            activeWorktrees: statuses,
            pendingWorktrees: pendingWts,
            afterMerge: prefs.afterMerge,
          });
          closePopover();
          const isMob = typeof actions.isMobileLayout === 'function' ? actions.isMobileLayout() : false;
          if (!isMob && dom.appEl && dom.appEl.dataset.sysopOpen !== '1') {
            if (typeof actions.setDesktopSysop === 'function') actions.setDesktopSysop(true);
          }
          if (typeof actions.sendGoal === 'function') {
            const label = buildSysopMergeAllLabel({ repoName: group.name, targetBranch, total, afterMerge: prefs.afterMerge });
            actions.sendGoal(goal, { source: 'ui', label });
          }
          showTermToast(t('worktrees.asked_sysop_merge', { n: total, target: targetBranch }), 'ok', 3200);
        },
      }) }));
  }

  const rowOf = ({ t: term, st }) => {
    const rawBr = (st && st.branch) || (term.labels && term.labels['swarmbox.branch']) || 'worktree';
    const base = (st && st.base) || (term.labels && term.labels['swarmbox.base']) || 'main';
    const branch = rawBr.replace(/^sb\//, '');
    const behind = st && st.behind > 0 ? t('worktrees.behind_n', { n: st.behind }) : '';
    const ahead = st && st.ahead > 0 ? t('worktrees.to_merge', { n: st.ahead }) : '';
    const name = tabDisplayName(term);
    let loud;            // how it is, the last words of the row
    let tone = 'warn';
    let button = null;   // what comes next for it
    if (!st) {
      loud = [t('worktrees.status_unavailable')];
      tone = '';
    } else if (st.dirty) {
      loud = [t('worktrees.to_commit', { n: st.uncommitted_count || 1 })];
      button = winButton(t('worktrees.ask_to_commit'), { onClick: async () => {
        closePopover();
        if (await act('worktrees', 'commit', st.path, { session: term.address }, t('worktrees.commit_failed'))) showTermToast(t('worktrees.asked_agent_on_commit', { branch }));
      } });
    } else if (st.merge_block && (st.ahead > 0 || st.base_missing)) {
      // not mergeable from here (detached, base gone, base checked out elsewhere): the reason, and its window
      loud = [mergeBlockText(st)];
    } else if (st.ahead > 0 && !st.can_merge) {
      loud = [ahead, t('worktrees.word_conflict')];
      button = winButton(t('worktrees.resolve'), { onClick: async () => {
        closePopover();
        await askResolve(term, t('worktrees.asked_agent_on_resolve', { branch }));
      } });
    } else if (st.ahead > 0 && st.main_dirty) {
      loud = [ahead, t('worktrees.base_dirty', { base })];
    } else if (st.ahead > 0) {
      loud = [ahead];
      tone = 'ok';
      button = winButton(rowMergeLabel(), { title: t('worktrees.merge_row_title', { branch, base }), onClick: async () => {
        closePopover();
        const d = await act('worktrees', 'merge', st.path, { clean: true, verify: verify(), push: push() }, t('worktrees.merge_failed'));
        if (!d) return;
        const said = t('worktrees.merged_closed', { branch, base });
        const next = afterText(d.after);
        showTermToast(next ? `${said} · ${next}` : said, 'ok', 3600);
      } });
      rowMergeBtns.push(button);
    } else {
      loud = [t('worktrees.word_empty')];
      tone = '';
      button = winButton(t('worktrees.close_clean'), { title: t('worktrees.close_clean_title', { branch }), onClick: async () => {
        closePopover();
        if (await act('worktrees', 'remove', st.path, {}, t('worktrees.remove_failed'))) showTermToast(t('worktrees.closed_removed', { branch }), 'ok');
      } });
    }
    return worktreeRow({
      key: term.address, lead: agentFace(term), name, desc: says([name.endsWith(branch) ? '' : branch, behind], loud, tone),
      open: () => openWorktreePopover(term.address, { from: group }), openTitle: t('worktrees.inspect_title', { branch }), acts: [button],
    });
  };
  const finish = statuses.filter(({ t: term, st }) => st && (st.dirty || st.ahead > 0) && ((st.ahead > 0 && !st.can_merge) || tabState(term) !== 'working')).length + pendingWts.length;
  openGitWindow(makeWindow({
    cls: 'wt-win',
    icon: projectFace(group),
    title: group.name,
    sub: gitSummary({ push: rs && rs.ahead_origin, dirty: rs && rs.dirty && (rs.uncommitted_count || 1), finish }) || t('worktrees.sum_calm'),
    body: [
      checkout ? checkout.node : null,
      total > 0 ? winGroup(t('worktrees.worktrees'), winCard(statuses.map(rowOf), pendingWts.map((w) => parkedRow(w)))) : null,
      batch.length ? winGroup(t('worktrees.merge_group'), winCard(
        batch,
        afterMergeRow(prefs.afterMerge, (val) => {
          prefs.afterMerge = val;
          saveMergePrefs(prefs);
          for (const b of rowMergeBtns) b.textContent = rowMergeLabel();
        }),
      )) : null,
    ],
  }), { label: group.name, refresh, sig, run: (r) => openRepoWorktreesPopover(group, { refresh: r }) });
}

/** The tab that was opened comes to the front. */
function show(opened) { if (opened && opened.address && typeof actions.connectPty === 'function') actions.connectPty(opened.address); }

/** A parked session at work again. */
export async function resumeSession(id, where = '') {
  const o = await tried(() => resumeParked(id, where), 'worktrees.wake_failed');
  if (!o) return;
  if (o.collision) { openCollisionPopover({ kind: 'parked', session: id, collision: o.collision }); return; }
  show(o);
  if (o.worktree) showTermToast(t('worktrees.opened_in_worktree', { branch: o.worktree.branch }));
}

// an agent tab's repository group (the key the sidebar's layout keeps): sidebar-order.js, shared with the server
export const terminalRepoGroupInfo = repoGroupInfo;
