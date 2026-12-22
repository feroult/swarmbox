// Settings > Local models (the local-models addon, docs/local-models.md): where the model runs (the GPU and its memory, or the CPU), the
// service, the models of the catalogue (download one, delete one, choose one), a .gguf of Hugging Face added by its address, and the
// models.* settings. Downloading or deleting is a job of the box (jobs.js), with the download's progress in the row; models.* settings
// apply live in the box via POST /api/models/settings (unloading the loaded model and re-preparing OpenCode's config, no host reset).
// Each model has its Parameters (context, MoE layers whose experts stay in RAM, batch, KV cache type, MTP: auto, or a value kept in the
// box, used at the next load, no reset) with the plan they give on this box, and Tune: a job that measures configurations on the GPU and
// keeps the fastest that leaves the headroom free.

import { boxFetch } from './box-call.js';
import { state } from './state.js';
import { t, has, locale, errorText } from './i18n.js';
import { followJob, startJob } from './jobs.js';
import {
  copyTextWithFeedback, el, flashSettingsFeedback, makeBusyBtn, makeGroup, makeSkeleton, renderAddonCard, renderSettingsBody,
} from './settings.js';

// numbers in the page's language ('1,5 GB', '12,3 MB/s' in pt-BR): `digits` fixed decimals, else up to one
const num = (v, digits = null) => new Intl.NumberFormat(locale(), digits === null ? { maximumFractionDigits: 1 }
  : { minimumFractionDigits: digits, maximumFractionDigits: digits }).format(Number(v) || 0);
const fmtGB = (bytes) => `${num(bytes / 1e9, 1)} GB`;
// MiB, as the GPU reports them, in binary GB (a 16 GB card is 16303 MiB: '15.9 GB', as nvidia-smi and the box's docs say)
const fmtMB = (mb) => `${num(mb / 1024, 1)} GB`;
const ARM_MS = 4000;
const armed = new Map();   // key (delete:<model>, unload, reset:<engine>) -> timer: the first press arms, the second runs
const shown = () => state.settingsOpen && state.settingsSection === 'models';
// every control has a stable id, so a redraw gives the focus (and a field's caret) back to it (renderSettingsBody)
const idOf = (s) => String(s).replace(/\s+/g, '_');
const withId = (node, id) => { node.id = id; return node; };
// the result of an action: read out (polite) as it shows
const STATUS = { role: 'status', 'aria-live': 'polite' };

// run(): an action that disables the controls while it runs; the control that had the focus gets it back when it is enabled again
async function keepFocus(run) {
  const was = document.activeElement && document.activeElement.id;
  await run();
  const now = document.activeElement;
  if (!was || (now && now !== document.body && now.id)) return;
  const again = document.getElementById(was);
  if (again && !again.disabled && typeof again.focus === 'function') again.focus({ preventScroll: true });
}

// What the service said, made fit for one sentence: its last line without the `swarmbox-models: ` prefix and without a Python
// exception's class name (`ValueError: boom` -> `boom`), with no final full stop (the sentence puts its own)
export function failDetail(text) {
  const last = String(text || '').split('\n').map((l) => l.trim()).filter(Boolean).pop() || '';
  return last.replace(/^swarmbox-models: /, '').replace(/^.*?\b(?:Traceback \(most recent call last\):?\s*)/, '')
    .replace(/^[\w.]*(?:Error|Exception):\s*/, '').replace(/[.\s]+$/, '');
}

// A failure in one sentence, what happened and what to do next (the `key`, with {detail}); an error code the catalogue knows keeps its
// own sentence (one that only frames the service's {detail} says less than `key`), and an answer that never came (the network, or the
// Web Studio itself) says so instead of a browser's raw message
export function failText(key, d, vars = {}) {
  const code = d && typeof d.error === 'string' ? d.error : '';
  if (code && has(`errors.${code}`) && !t(`errors.${code}`).includes('{detail}')) return errorText(d);
  const detail = failDetail((d && (d.message || d.error)) || '') || t('settings.models_no_reason');
  return t(key, { ...vars, detail });
}

// A POST or GET of the models' API: the answer, or an Error carrying the answer's body (`data`) for failText
async function call(url, body = undefined) {
  let r;
  try {
    r = await boxFetch(url, body === undefined ? { cache: 'no-store' }
      : { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  } catch {
    throw Object.assign(new Error(t('settings.models_unreachable')), { data: { message: t('settings.models_unreachable') } });
  }
  const data = await r.json().catch(() => ({}));
  if (!r.ok) throw Object.assign(new Error(errorText(data, t('settings.models_no_reason'))), { data: data && typeof data === 'object' ? data : {} });
  return data;
}
const dataOf = (err) => err.data || { message: t('settings.models_unreachable') };
// the job of the box stops (a tuning, an engine update): through call(), so a failure is worded like the others
const cancelModelsJob = (id) => call(`/api/jobs/${encodeURIComponent(id)}/cancel`, {});

export async function loadModels() {
  try {
    state.models = await call('/api/models');
    state.modelsError = '';
  } catch (err) {
    state.modelsError = failDetail(errorText(dataOf(err))) || t('settings.models_no_reason');
  }
  if (shown()) renderSettingsBody();
}

const ADD = '+add';   // modelsBusy while a model is added (its name is known only at the end)
const ENGINE = '+engine';   // modelsBusy while an engine (llama.cpp or Basalt) is updated, installed, reset or removed
const UNLOAD = '+unload';   // modelsBusy while the loaded model is unloaded
const ENGINE_NAME = { llamacpp: 'llama.cpp', basalt: 'Basalt' };
// What runs on an engine while modelsBusy is ENGINE: { backend, op } with op update (a job, with progress) or reset (a llama.cpp
// back to the pinned build, or Basalt removed): the spinner goes on that button only, with that verb
let engineOp = null;
let engineCancelling = false;   // the engine update's Cancel was pressed: it says so, disabled, until the job ends
let enginesAdvOpen = null;      // user toggle state for Engines & endpoint disclosure (persists across redraws)
let settingsAdvOpen = null;     // user toggle state for Settings > Advanced disclosure (persists across redraws)

// A download or a delete that failed, in its row: a short badge, and the sentence (what happened, what to do) under the model
const rowFailMsg = (action, d) => {
  const fetching = action === 'fetch';
  return {
    tone: 'warn', text: t(fetching ? 'settings.models_download_failed' : 'settings.models_delete_failed'),
    detail: failText(fetching ? 'settings.models_download_failed_detail' : 'settings.models_delete_failed_detail', d),
  };
};

// what a job shows besides its text: when it changes, the body is drawn again
function progressShape(job) {
  if (job.action === 'tune') return state.modelsOpen === job.target ? tuneView(job.target).shape : 'closed';
  if (job.action === 'engine_update') return engineView().shape;
  return `${state.modelsAction}:${Boolean(state.modelsProgress)}`;
}

const setText = (id, text) => {
  const node = document.getElementById(id);
  if (!node) return false;
  node.textContent = text;
  if (node.hasAttribute && node.hasAttribute('title')) node.setAttribute('title', text);
  return true;
};
const setBar = (id, pct) => {
  const bar = document.getElementById(id);
  if (!bar) return false;
  bar.setAttribute('aria-valuenow', String(pct));
  if (bar.firstChild) bar.firstChild.style.width = `${pct}%`;
  return true;
};

// patchProgress(job): the job's new line written into the nodes that show it; false when they are not there (draw the body)
function patchProgress(job) {
  if (job.action === 'tune') {
    if (state.modelsOpen !== job.target) return true;
    const v = tuneView(job.target);
    if (!setText('models-tune-head', v.head)) return false;
    if (v.bar !== null && !setBar('models-tune-bar', v.bar)) return false;
    if (v.now !== null && !setText('models-tune-now', v.now)) return false;
    if (v.warn !== null && !setText('models-tune-warn', v.warn)) return false;
    return v.results.every((text, i) => setText(`models-tune-res-${i}`, text));
  }
  if (job.action === 'engine_update') {
    const v = engineView();
    return setText('models-engine-head', v.head) && setBar('models-engine-bar', v.pct) && setText('models-engine-now', v.line);
  }
  const line = progressLine();
  if (!line) return true;
  return setText(job.action === 'add' ? 'models-add-progress' : 'models-row-progress', line);
}
const progressLine = () => (state.modelsProgress || '').replace(/^swarmbox-models: /, '');

export async function followModelJob(job) {
  if (state.modelsBusy) return;
  state.modelsBusy = job.action === 'add' ? ADD : (job.action === 'engine_update' ? ENGINE : (job.target || '?'));
  state.modelsAction = job.action;
  state.modelsProgress = job.progress || '';
  if (job.action === 'tune') {
    if (!state.modelsOpen) state.modelsOpen = job.target || '';
    state.modelsJob = job;
    state.modelsTune = { target: job.target, detail: job.detail || null };
  }
  if (job.action === 'engine_update') {
    state.modelsEngineJob = job;
    engineOp = { backend: job.target || 'llamacpp', op: 'update' };
  }
  if (shown()) renderSettingsBody();
  let phase = job.phase;
  // a new line of progress changes only its own text and bar: the body is drawn again only when the job changes phase or ends, or
  // its shape changes (the first line of a download, a configuration of a tuning that ends), so the field typed in stays as it is
  const end = await followJob(job, (j) => {
    const before = progressShape(job);
    state.modelsProgress = j.progress || '';
    if (job.action === 'tune') { state.modelsJob = j; if (j.detail) state.modelsTune = { target: job.target, detail: j.detail }; }
    if (job.action === 'engine_update') state.modelsEngineJob = j;
    const again = j.state !== 'running' || j.phase !== phase || progressShape(job) !== before;
    phase = j.phase;
    if (shown() && (again || !patchProgress(job))) renderSettingsBody();
  });
  if (job.action === 'tune') {
    if (end.detail) state.modelsTune = { target: job.target, detail: end.detail };
    state.modelsJob = null;
    state.modelsCancelling = false;
  }
  if (job.action === 'engine_update') { state.modelsEngineJob = null; engineOp = null; engineCancelling = false; }
  const ok = end.state === 'ok';
  // a download that ended shows as `downloaded`; a delete and a failure say so
  if (job.action === 'tune') {
    state.modelsParamsMsg = ok ? { tone: 'ok', text: (end.message || t('settings.models_tuned')).replace(/^swarmbox-models: /, '') }
      : { tone: 'warn', text: end.state === 'cancelled' ? t('settings.tune_head_cancelled') : failText('settings.models_tune_failed', end) };
    state.modelsDraft = {};
  } else if (job.action === 'add') {
    state.modelsAddMsg = ok ? { tone: 'ok', text: end.message || t('settings.models_added') } : { tone: 'warn', text: failText('settings.models_add_failed', end) };
    if (ok) { state.modelsAddRef = ''; state.modelsAddName = ''; }
  } else if (job.action === 'engine_update') {
    const engine = ENGINE_NAME[job.target] || ENGINE_NAME.llamacpp;
    state.modelsEngineMsg = ok ? { tone: 'ok', text: (end.message || t('settings.models_engine_updated', { engine })).replace(/^swarmbox-models: /, '') }
      : { tone: 'warn', text: end.state === 'cancelled' ? t('settings.models_engine_update_cancelled', { engine }) : failText('settings.models_engine_update_failed', end, { engine }) };
  } else if (!ok) {
    state.modelsMsg.set(job.target, rowFailMsg(job.action, end));
  } else if (job.action === 'remove') state.modelsMsg.set(job.target, { tone: 'ok', text: t('settings.models_deleted') });
  state.modelsAction = '';
  state.modelsBusy = '';
  state.modelsProgress = '';
  await loadModels();
}

async function modelAction(name, action) {
  if (state.modelsBusy) return;
  const failed = (d) => {
    if (action === 'tune') { state.modelsParamsMsg = { tone: 'warn', text: failText('settings.models_tune_failed', d) }; return; }
    state.modelsMsg.set(name, rowFailMsg(action, d));
  };
  state.modelsBusy = name;
  state.modelsAction = action;
  state.modelsMsg.delete(name);
  renderSettingsBody();
  let job = null;
  try {
    const s = await startJob(`/api/models/${encodeURIComponent(name)}/${action}`);
    if (s.job) job = s.job;
    else failed(s.error || {});
  } catch {
    failed({ message: t('settings.models_unreachable') });
  }
  state.modelsBusy = '';
  if (job) await followModelJob(job);
  else renderSettingsBody();
}

async function addModel() {
  const ref = state.modelsAddRef.trim();
  if (state.modelsBusy || !ref) return;
  state.modelsBusy = ADD;
  state.modelsAction = 'add';
  state.modelsAddMsg = null;
  renderSettingsBody();
  let job = null;
  try {
    const s = await startJob('/api/models/add', { ref, name: state.modelsAddName.trim() });
    if (s.job) job = s.job;
    else state.modelsAddMsg = { tone: 'warn', text: failText('settings.models_add_failed', s.error || {}) };
  } catch {
    state.modelsAddMsg = { tone: 'warn', text: failText('settings.models_add_failed', { message: t('settings.models_unreachable') }) };
  }
  state.modelsBusy = '';
  if (job) await followModelJob(job);
  else renderSettingsBody();
}

async function updateEngine(backend = 'llamacpp') {
  if (state.modelsBusy) return;
  state.modelsBusy = ENGINE;
  state.modelsAction = 'engine_update';
  state.modelsEngineMsg = null;
  engineOp = { backend, op: 'update' };
  renderSettingsBody();
  let job = null;
  const engine = ENGINE_NAME[backend];
  try {
    const s = await startJob('/api/models/engine/update', { backend });
    if (s.job) job = s.job;
    else state.modelsEngineMsg = { tone: 'warn', text: failText('settings.models_engine_update_failed', s.error || {}, { engine }) };
  } catch {
    state.modelsEngineMsg = { tone: 'warn', text: failText('settings.models_engine_update_failed', { message: t('settings.models_unreachable') }, { engine }) };
  }
  state.modelsBusy = '';
  state.modelsAction = '';
  engineOp = null;
  if (job) await followModelJob(job);
  else renderSettingsBody();
}

// What an engine update shows now: its head line, the bar and the line of its step (sizes and speeds in the page's language); `shape`
// is the rest, which redraws when it changes
function engineView() {
  const ej = state.modelsEngineJob;
  const backend = (engineOp && engineOp.backend) || (ej && ej.target) || 'llamacpp';
  const engine = ENGINE_NAME[backend] || ENGINE_NAME.llamacpp;
  const d = (ej && ej.detail) || {};
  const pct = typeof d.pct === 'number' ? Math.max(0, Math.min(100, Math.round(d.pct))) : 2;
  const phase = d.phase || 'checking';
  const head = d.tag ? t('settings.models_engine_progress_tag', { engine, tag: d.tag, pct: num(pct) }) : t('settings.models_engine_checking', { engine });
  const step = d.steps > 1 ? ` (${num(d.step)}/${num(d.steps)})` : '';
  let line = progressLine();
  if (phase === 'downloading' && d.asset) {
    const speed = d.mbps ? ` · ${num(d.mbps)} MB/s` : '';
    const size = d.total_mb ? `${num(d.got_mb)} / ${num(d.total_mb)} MB` : `${num(d.got_mb)} MB`;
    line = `${t('settings.models_engine_phase_downloading')}${step}: ${d.asset} · ${size}${speed}`;
  } else if (phase === 'extracting' && d.asset) {
    line = `${t('settings.models_engine_phase_extracting')}${step}: ${d.asset}`;
  } else if (phase === 'verifying') {
    line = d.note || t('settings.models_engine_phase_verifying', { engine, tag: d.tag || '' });
  } else if (!line) {
    line = t('settings.models_engine_checking', { engine });
  }
  return { engine, head, pct, line, shape: JSON.stringify([backend, phase, Boolean(ej && ej.cancellable), engineCancelling]) };
}

// the engine update's Cancel: "Cancelling…" and disabled while it waits; a failure is worded under the progress
async function cancelEngine(ej) {
  engineCancelling = true;
  state.modelsEngineMsg = null;
  renderSettingsBody();
  try {
    await cancelModelsJob(ej.id);
  } catch (err) {
    engineCancelling = false;
    state.modelsEngineMsg = { tone: 'warn', text: failText('settings.models_cancel_failed', dataOf(err)) };
    renderSettingsBody();
  }
}

const resetEngine = (backend = 'llamacpp') => keepFocus(() => resetEngineNow(backend));
async function resetEngineNow(backend) {
  if (state.modelsBusy) return;
  state.modelsBusy = ENGINE;
  state.modelsEngineMsg = null;
  engineOp = { backend, op: 'reset' };
  renderSettingsBody();
  const basalt = backend === 'basalt';
  try {
    state.models = await call('/api/models/engine/reset', { backend });
    state.modelsEngineMsg = { tone: 'ok', text: t(basalt ? 'settings.models_basalt_removed' : 'settings.models_engine_reset_done') };
  } catch (err) {
    state.modelsEngineMsg = { tone: 'warn', text: failText(basalt ? 'settings.models_basalt_remove_failed' : 'settings.models_engine_reset_failed', dataOf(err)) };
  }
  state.modelsBusy = '';
  engineOp = null;
  renderSettingsBody();
}

const unloadModel = () => keepFocus(unloadModelNow);
async function unloadModelNow() {
  if (state.modelsBusy) return;
  state.modelsBusy = UNLOAD;
  state.modelsUnloadMsg = null;
  renderSettingsBody();
  try {
    state.models = await call('/api/models/unload', {});
    state.modelsUnloadMsg = { tone: 'ok', text: t('settings.models_unloaded') };
  } catch (err) {
    state.modelsUnloadMsg = { tone: 'warn', text: failText('settings.models_unload_failed', dataOf(err)) };
  }
  state.modelsBusy = '';
  renderSettingsBody();
}

async function searchModels() {
  const q = state.modelsSearchQ.trim();
  if (!q || state.modelsSearching) return;
  state.modelsSearching = true;
  state.modelsFilesRepo = '';
  state.modelsFiles = null;
  renderSettingsBody();
  try {
    state.modelsSearch = await call(`/api/models/search?q=${encodeURIComponent(q)}`);
  } catch (err) {
    state.modelsSearch = { error: failText('settings.models_search_failed', dataOf(err)) };
  }
  state.modelsSearching = false;
  if (shown()) renderSettingsBody();
}

async function openFiles(repo) {
  if (state.modelsFilesRepo === repo) { state.modelsFilesRepo = ''; state.modelsFiles = null; renderSettingsBody(); return; }
  state.modelsFilesRepo = repo;
  state.modelsFiles = null;
  state.modelsFilesLoading = true;
  renderSettingsBody();
  let got;
  try {
    got = await call(`/api/models/files?repo=${encodeURIComponent(repo)}`);
  } catch (err) {
    got = { error: failText('settings.models_files_failed', dataOf(err)) };
  }
  if (state.modelsFilesRepo !== repo) return;   // another one was opened meanwhile
  state.modelsFiles = got;
  state.modelsFilesLoading = false;
  if (shown()) renderSettingsBody();
}

const fmtCount = (n) => Number(n || 0).toLocaleString(locale(), { notation: 'compact', maximumFractionDigits: 1 });
const FIT_TONE = { gpu: 'ok', offload: 'muted', too_big: 'warn' };

// The models of the open repository: quantization, size, parts, how it fits here (a guess from the size), Add & download
function renderFiles(blocked) {
  const box = el('div', { class: 'model-files' });
  const f = state.modelsFiles;
  if (state.modelsFilesLoading || !f) { box.appendChild(el('div', { class: 's-row-desc job-progress', text: t('settings.models_files_loading') })); return box; }
  if (f.error) { box.appendChild(el('div', { class: 's-row-desc', 'data-tone': 'warn', ...STATUS, text: f.error })); return box; }
  if (!(f.models || []).length) { box.appendChild(el('div', { class: 's-row-desc', text: t('settings.models_files_none') })); return box; }
  for (const m of f.models) {
    const best = m.ref === f.recommended;
    box.appendChild(el('div', { class: 'addon-row' }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [
          el('span', { class: 'addon-name', text: m.quant || m.name, title: m.file }),
          best ? el('span', { class: 's-badge ok', text: t('settings.models_recommended'), title: t('settings.models_recommended_title') }) : null,
          m.fit ? el('span', { class: `s-badge ${FIT_TONE[m.fit] || 'muted'}`, text: t(`settings.models_fit_${m.fit}`), title: t('settings.models_fit_title') }) : null,
        ]),
        el('div', { class: 'addon-desc', text: fmtGB(m.size) + (m.parts > 1 ? ` · ${t('settings.models_parts', { n: m.parts })}` : '') + ` · ${m.file}` }),
      ]),
      el('div', { class: 'addon-actions' }, [
        el('button', {
          id: `models-file-add-${idOf(m.ref || m.file)}`,
          type: 'button', class: best ? 'sbtn-primary' : 'sbtn-ghost', text: t('settings.models_add'),
          disabled: blocked || m.fit === 'too_big' ? 'disabled' : null,
          onClick: () => { state.modelsAddRef = m.ref; state.modelsAddName = ''; addModel(); },
        }),
      ]),
    ]));
  }
  return box;
}

function clearSearchModels() {
  state.modelsSearchQ = '';
  state.modelsSearch = null;
  state.modelsFilesRepo = '';
  state.modelsFiles = null;
  state.modelsFilesLoading = false;
  renderSettingsBody();
  const box = document.getElementById('models-search');
  if (box) box.focus();
}

// Search: the GGUF repositories of the Hub, with the score (relevance, popularity, trust) and what it is made of; one opens its models
function renderSearch(blocked) {
  const wrap = el('div', {});
  const showClear = Boolean(state.modelsSearchQ.trim() || state.modelsSearch) && !state.modelsSearching;
  const clearBtn = el('button', {
    id: 'models-search-clear', type: 'button',
    class: showClear ? 'sbtn-ghost' : 'sbtn-ghost hidden',
    hidden: showClear ? null : '',
    text: t('settings.models_clear_search'),
    onClick: () => clearSearchModels(),
  });
  const go = el('button', {
    id: 'models-search-go', type: 'button', class: 'sbtn-ghost', text: state.modelsSearching ? t('settings.models_searching') : t('settings.models_search'),
    disabled: state.modelsSearching || !state.modelsSearchQ.trim() ? 'disabled' : null, onClick: () => searchModels(),
  });
  const input = el('input', {
    id: 'models-search', class: 's-input wide', type: 'search', value: state.modelsSearchQ, placeholder: t('settings.models_search_placeholder'),
    'aria-label': t('settings.models_search_title'),
    onInput: (e) => {
      state.modelsSearchQ = e.target.value;
      go.disabled = state.modelsSearching || !e.target.value.trim();
      const nextClear = Boolean(e.target.value.trim() || state.modelsSearch) && !state.modelsSearching;
      clearBtn.classList.toggle('hidden', !nextClear);
      if (nextClear) clearBtn.removeAttribute('hidden');
      else clearBtn.setAttribute('hidden', '');
    },
    onKeydown: (e) => {
      if (e.key === 'Enter') searchModels();
      else if (e.key === 'Escape' && (state.modelsSearchQ || state.modelsSearch)) { e.preventDefault(); e.stopPropagation(); clearSearchModels(); }
    },
  });
  wrap.appendChild(el('div', { class: 's-row s-row-col' }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title', text: t('settings.models_search_title') }),
      el('div', { class: 's-row-desc', text: t('settings.models_search_desc') }),
    ]),
    el('div', { class: 's-search-bar' }, [
      input,
      el('div', { class: 's-search-bar-actions' }, [clearBtn, go]),
    ]),
  ]));
  const r = state.modelsSearch;
  if (!r) return wrap;
  if (r.error) { wrap.appendChild(el('div', { class: 's-row' }, [el('div', { class: 's-row-desc', 'data-tone': 'warn', ...STATUS, text: r.error })])); return wrap; }
  const list = el('div', { class: 'addon-list' });
  if (!(r.results || []).length) list.appendChild(el('div', { class: 's-row-desc', text: t('settings.models_search_none') }));
  for (const row of r.results || []) {
    const open = state.modelsFilesRepo === row.repo;
    const parts = t('settings.models_score_parts', {
      relevance: Math.round(row.relevance * 100), popularity: Math.round(row.popularity * 100), trust: Math.round(row.trust * 100),
    });
    list.appendChild(el('div', { class: 'addon-row' }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [
          el('a', { class: 'addon-name', href: row.url, target: '_blank', rel: 'noopener noreferrer', text: row.repo }),
          el('span', { class: `s-badge ${row.score >= 75 ? 'ok' : row.score >= 50 ? 'muted' : 'warn'}`, text: String(row.score), title: parts }),
          el('span', { class: 's-badge muted', text: t(`settings.models_trust_${row.trust_why}`), title: t('settings.models_trust_title') }),
          row.gated ? el('span', { class: 's-badge warn', text: t('settings.models_gated'), title: t('settings.models_gated_title') }) : null,
        ]),
        el('div', { class: 'addon-desc', text: t('settings.models_search_row', { downloads: fmtCount(row.downloads), likes: fmtCount(row.likes) }) + ` · ${parts}` }),
      ]),
      el('div', { class: 'addon-actions' }, [
        el('button', {
          id: `models-files-${idOf(row.repo)}`,
          type: 'button', class: 'sbtn-ghost', text: open ? t('settings.models_files_hide') : t('settings.models_files'),
          'aria-expanded': open ? 'true' : 'false', disabled: row.gated ? 'disabled' : null, onClick: () => openFiles(row.repo),
        }),
      ]),
    ]));
    if (open) list.appendChild(renderFiles(blocked));
  }
  wrap.appendChild(list);
  return wrap;
}

// A .gguf of Hugging Face by its address: pinned to today's commit and checked by its SHA-256, then downloaded (a job, with progress)
function renderAdd() {
  const busy = state.modelsBusy === ADD;
  const blocked = Boolean(state.modelsBusy);
  const card = el('div', { class: 's-card' });
  card.appendChild(renderSearch(blocked));
  const addBtn = withId(busy
    ? makeBusyBtn(t('settings.models_adding'))
    : el('button', {
      type: 'button', class: 'sbtn-primary', text: t('settings.models_add'),
      disabled: blocked || !state.modelsAddRef.trim() ? 'disabled' : null, onClick: () => addModel(),
    }), 'models-add');
  const ref = el('input', {
    id: 'models-add-ref', class: 's-input wide', type: 'url', value: state.modelsAddRef, placeholder: 'https://huggingface.co/OWNER/REPO/blob/main/FILE.gguf',
    'aria-label': t('settings.models_add_ref'), disabled: blocked ? 'disabled' : null,
    onInput: (e) => {
      state.modelsAddRef = e.target.value;
      if (!busy) addBtn.disabled = blocked || !e.target.value.trim();
    },
    onKeydown: (e) => { if (e.key === 'Enter' && state.modelsAddRef.trim()) addModel(); },
  });
  const name = el('input', {
    id: 'models-add-name', class: 's-input', type: 'text', value: state.modelsAddName, placeholder: t('settings.models_add_name_placeholder'),
    'aria-label': t('settings.models_add_name'), disabled: blocked ? 'disabled' : null,
    onInput: (e) => { state.modelsAddName = e.target.value; },
  });
  card.appendChild(el('div', { class: `s-row s-row-col${busy ? ' is-working' : ''}` }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title', text: t('settings.models_add_ref') }),
      el('div', { class: 's-row-desc', text: t('settings.models_add_desc') }),
    ]),
    ref,
  ]));
  card.appendChild(el('div', { class: `s-row${busy ? ' is-working' : ''}` }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title', text: t('settings.models_add_name') }),
      el('div', { class: 's-row-desc', text: t('settings.models_add_name_desc') }),
    ]),
    el('div', { class: 'addon-actions' }, [
      name,
      addBtn,
    ]),
  ]));
  const line = (busy ? state.modelsProgress : (state.modelsAddMsg && state.modelsAddMsg.text) || '').replace(/^swarmbox-models: /, '');
  if (line) {
    card.appendChild(el('div', { class: 's-row' }, [
      // the progress of the download changes in place (patchProgress); the result is read out
      el('div', {
        id: busy ? 'models-add-progress' : null, ...(busy ? {} : STATUS),
        class: busy ? 's-row-desc job-progress' : 's-row-desc',
        'data-tone': busy ? null : (state.modelsAddMsg && state.modelsAddMsg.tone) || null,
        text: line,
        title: line,
        style: { maxWidth: 'none' },
      }),
    ]));
  }
  return makeGroup(t('settings.models_add_title'), null, card);
}

const PARAM_KEYS = ['context', 'n_cpu_moe', 'ubatch', 'kv', 'mtp'];

const saveParams = (name, reset = false) => keepFocus(() => saveParamsNow(name, reset));
async function saveParamsNow(name, reset) {
  if (state.modelsBusy) return;
  const params = {};
  for (const [k, v] of Object.entries(state.modelsDraft)) params[k] = String(v).trim() === '' ? null : String(v).trim();
  state.modelsBusy = name;
  state.modelsAction = 'params';
  renderSettingsBody();
  try {
    await call(`/api/models/${encodeURIComponent(name)}/params`, reset ? { reset: true } : { params });
    state.modelsDraft = {};
    state.modelsParamsMsg = { tone: 'ok', text: reset ? t('settings.models_params_reset_done') : t('settings.models_params_saved') };
  } catch (err) {
    state.modelsParamsMsg = { tone: 'warn', text: failText('settings.models_params_failed', dataOf(err)) };
  }
  state.modelsBusy = '';
  state.modelsAction = '';
  await loadModels();
}

const saveHeadroom = () => keepFocus(saveHeadroomNow);
async function saveHeadroomNow() {
  if (state.modelsBusy) return;
  const v = String(state.modelsHeadroom ?? '').trim();
  try {
    await call('/api/models/headroom', { headroom_mb: v === '' ? 'auto' : v });
    state.modelsHeadroom = null;
    state.modelsSettingsMsg = null;
    flashSettingsFeedback(t('settings.saved'));
  } catch (err) {
    state.modelsSettingsMsg = { tone: 'warn', text: failText('settings.models_headroom_failed', dataOf(err)) };
    flashSettingsFeedback(t('settings.save_failed'), 'warn');
  }
  await loadModels();
}

// One line of a plan: where, the context, the experts in RAM, the batch, the KV cache, MTP, the memory
function planLine(pl) {
  if (!pl) return '';
  if (!pl.fits) return pl.note || t('settings.models_too_big');
  if (pl.device === 'cpu') return t('settings.models_plan_cpu', { context: Math.round(pl.context / 1024), threads: pl.threads });
  const bits = [t('settings.models_plan_ctx', { context: Math.round(pl.context / 1024) })];
  if (pl.engine === 'basalt') {   // it places the experts itself: no batch, no experts in RAM to choose, the GPU up to the headroom
    bits.push(t('settings.models_plan_basalt'), pl.kv_set ? `KV ${pl.kv}` : t('settings.models_plan_kv_model'),
      t(pl.measured ? 'settings.models_plan_measured' : 'settings.models_plan_upto', { mb: fmtMB(pl.gpu_mb) }));
    return bits.join(' · ') + (pl.note ? ` — ${pl.note}` : '');
  }
  if (pl.n_cpu_moe) bits.push(t('settings.models_plan_moe', { n: pl.n_cpu_moe }));
  if (pl.ngl !== null && pl.ngl !== undefined) bits.push(t('settings.models_plan_ngl', { n: pl.ngl }));
  bits.push(`-ub ${pl.ubatch}`, `KV ${pl.kv}`);
  if (pl.mtp) bits.push('MTP');
  bits.push(t(pl.measured ? 'settings.models_plan_measured' : pl.projected ? 'settings.models_plan_projected' : 'settings.models_plan_about', { mb: fmtMB(pl.gpu_mb) }));
  return bits.join(' · ') + (pl.note ? ` — ${pl.note}` : '');
}

function paramControl(m, key, options) {
  const saved = m.params && m.params[key] !== undefined ? String(m.params[key]) : '';
  const cur = state.modelsDraft[key] !== undefined ? state.modelsDraft[key] : saved;
  const disabled = state.modelsBusy ? 'disabled' : null;
  if (!options) {
    return el('input', {
      id: `models-param-${key}`, class: 's-input', type: 'text', inputmode: 'numeric', value: cur, placeholder: t('settings.models_param_auto', { value: m.plan ? m.plan[key] : '' }),
      'aria-label': t(`settings.models_param_${key}`), disabled, onInput: (e) => { state.modelsDraft[key] = e.target.value; },
    });
  }
  return el('select', {
    id: `models-param-${key}`, class: 's-select', 'aria-label': t(`settings.models_param_${key}`), disabled,
    onChange: (e) => { state.modelsDraft[key] = e.target.value; renderSettingsBody(); },
  }, [{ value: '', label: t('settings.models_param_auto', { value: m.plan ? String(m.plan[key] === true ? 'on' : m.plan[key] === false ? 'off' : m.plan[key]) : '' }) },
    ...options.map((o) => ({ value: o, label: o }))].map((o) => {
    const opt = el('option', { value: o.value, text: o.label });
    if (o.value === cur) opt.selected = true;
    return opt;
  }));
}

const clock = (secs) => `${Math.floor(secs / 60)}:${String(Math.floor(secs % 60)).padStart(2, '0')}`;
const PHASE_SHARE = { loading: 0.15, prompt: 0.45, generating: 0.7, measuring: 0.85 };

function tuneConfigLabel(c) {
  const bits = [c.n_cpu_moe ? t('settings.tune_cfg_moe', { n: c.n_cpu_moe })
    : (c.ngl !== null && c.ngl !== undefined ? `-ngl ${c.ngl}` : t('settings.tune_cfg_gpu')), `-ub ${c.ubatch}`];
  if (c.kv && c.kv !== 'q8_0') bits.push(`KV ${c.kv}`);
  if (c.mtp) bits.push('MTP');
  return bits.join(' · ');
}

function tuneConfigResult(c, i, d) {
  if (c.state === 'ok' || c.state === 'over') {
    const r = t('settings.tune_result', { gen: c.gen_tps, prefill: c.prefill_tps, mem: fmtMB(c.gpu_mb || 0) });
    return c.state === 'over' ? `${r} — ${t('settings.tune_over')}` : (d.best === i ? `${r} — ${t('settings.tune_best')}` : r);
  }
  if (c.state === 'slow') return t(`settings.tune_why_${c.why || 'slow'}`);
  if (c.state === 'failed') return c.note || t('settings.tune_failed_one');
  if (c.state === 'skipped') return c.note || t('settings.tune_cancelled_one');
  if (c.state === 'cancelled') return t('settings.tune_cancelled_one');
  if (c.state === 'running') return t(`settings.tune_phase_${d.phase}`, { s: d.phase_s, rate: d.rate ?? '…', tokens: d.tokens || 0 });
  return t('settings.tune_waiting');
}

const TUNE_ICON = { ok: '✓', over: '▲', slow: '⚠', failed: '✗', skipped: '–', cancelled: '–', running: '●', waiting: '○' };

// What the tuning of model `name` shows now: the head line, the bar, the step that runs, a warning of a full GPU, each configuration's
// result; `shape` is all the rest, which redraws when it changes
function tuneView(name) {
  const d = state.modelsTune && state.modelsTune.target === name ? state.modelsTune.detail : null;
  const job = state.modelsJob && state.modelsJob.target === name ? state.modelsJob : null;
  const running = Boolean(job);
  const configs = (d && d.configs) || [];
  const n = configs.length;
  const done = configs.filter((c) => !['waiting', 'running'].includes(c.state)).length;
  const share = running && d && d.current !== null && d.current !== undefined ? (PHASE_SHARE[d.phase] || 0) : 0;
  const pct = n ? Math.round(((done + share) / n) * 100) : 0;
  const head = running
    ? (n ? t('settings.tune_head', { i: Math.min(done + 1, n), n, elapsed: clock(d.elapsed_s || 0) })
      : d && d.phase === 'checking' ? t('settings.tune_checking') : t('settings.tune_starting'))
    : (d && d.done ? t('settings.tune_head_done', { n, elapsed: clock(d.elapsed_s || 0) })
      : d && d.cancelled ? t('settings.tune_head_cancelled') : t('settings.tune_head_failed'));
  const eta = !(running && d && d.eta_s) ? '' : d.eta_s < 60 ? t('settings.tune_eta_soon') : t('settings.tune_eta', { left: Math.round(d.eta_s / 60) });
  const current = running && d && d.current !== null && d.current !== undefined && configs[d.current] ? d.current : null;
  const hasFree = Boolean(d) && d.free_mb !== null && d.free_mb !== undefined;
  let now = null;
  if (current !== null) {
    const free = hasFree ? t('settings.tune_free', { mem: fmtMB(Math.max(0, d.free_mb)) }) : '';
    now = [t('settings.tune_now', { i: current + 1, cfg: tuneConfigLabel(configs[current]) }), free].filter(Boolean).join(' · ');
  } else if (running && !n) {
    now = progressLine() || t('settings.tune_starting');
  }
  const warn = current !== null && hasFree && d.free_mb < 1024 ? t('settings.tune_gpu_full', { mem: fmtMB(Math.max(0, d.free_mb)) }) : null;
  const shape = JSON.stringify([running, Boolean(d), n, configs.map((c) => c.state), current, warn !== null, d && d.best, d && d.context,
    d && d.fit, d && d.context_note, Boolean(job && job.cancellable), state.modelsCancelling]);
  return {
    d, job, running, configs, n, head: [head, eta].filter(Boolean).join(' · '), bar: running || n ? (running ? pct : 100) : null,
    now, warn, shape, results: configs.map((c, i) => tuneConfigResult(c, i, d)),
  };
}

// The tuning as it goes (or as it ended): where it is, how long it has taken and is likely to take, the step of the configuration
// that runs (with its speed live and the GPU memory free), each configuration's result or why it was given up on, and Cancel
function renderTune(m) {
  const v = tuneView(m.name);
  const { d, job, running, configs, n } = v;
  if (!d && !job) return null;
  const box = el('div', { class: 'tune-box' });
  box.appendChild(el('div', { class: 'tune-head' }, [
    el('span', { id: 'models-tune-head', class: 's-row-title', text: v.head }),
    running ? el('button', {
      id: 'models-tune-cancel',
      type: 'button', class: 'sbtn-ghost sbtn-danger', text: state.modelsCancelling ? t('settings.tune_cancelling') : t('settings.tune_cancel'),
      title: t('settings.tune_cancel_title'), disabled: state.modelsCancelling || !job.cancellable ? 'disabled' : null,
      onClick: async () => {
        state.modelsCancelling = true;
        renderSettingsBody();
        try {
          await cancelModelsJob(job.id);
        } catch (err) {
          state.modelsCancelling = false;
          state.modelsParamsMsg = { tone: 'warn', text: failText('settings.models_cancel_failed', dataOf(err)) };
          renderSettingsBody();
        }
      },
    }) : null,
  ]));
  if (v.bar !== null) {
    const bar = el('div', {
      id: 'models-tune-bar', class: 'tune-bar', role: 'progressbar', 'aria-label': t('settings.tune_bar_label', { model: m.name }),
      'aria-valuemin': '0', 'aria-valuemax': '100', 'aria-valuenow': String(v.bar),
    });
    bar.appendChild(el('span', { style: { width: `${v.bar}%` }, class: running ? '' : 'tune-bar-end' }));
    box.appendChild(bar);
  }
  if (v.now !== null) box.appendChild(el('div', { id: 'models-tune-now', class: 's-row-desc tune-now', text: v.now }));
  if (v.warn !== null) box.appendChild(el('div', { id: 'models-tune-warn', class: 's-row-desc tune-warn', text: v.warn }));
  const fit = (d && d.fit) || [];
  if (fit.length) {
    // what llama.cpp projects to fit at each context it checked: the fewest layers of experts in RAM, at the batch that needs them
    const rows = fit.map((r) => {
      const ok = r.options.filter((o) => o.n_cpu_moe !== null && o.n_cpu_moe !== undefined);
      const best = ok.length ? ok.reduce((a, o) => (o.n_cpu_moe < a.n_cpu_moe || (o.n_cpu_moe === a.n_cpu_moe && o.ubatch > a.ubatch) ? o : a)) : null;
      const far = r.options.find((o) => o.more_than !== null && o.more_than !== undefined);
      const what = !best ? (far ? t('settings.tune_fit_far', { n: far.more_than }) : t('settings.tune_fit_none'))
        : t(best.n_cpu_moe ? 'settings.tune_fit_ram' : 'settings.tune_fit_gpu', { ub: best.ubatch, n: best.n_cpu_moe, mem: fmtMB(best.mb || 0) });
      return el('li', { class: `tune-fit-row${best ? '' : ' tune-fit-none'}${d.context === r.context && n ? ' tune-best' : ''}` }, [
        el('span', { class: 'tune-cfg', text: t('settings.tune_fit_ctx', { ctx: num(r.context) }) }),
        el('span', { class: 'tune-res', text: what }),
      ]);
    });
    box.appendChild(el('div', { class: 's-row-desc', text: t('settings.tune_fit_title') }));
    box.appendChild(el('ul', { class: 'tune-list tune-fit' }, rows));
  }
  if (d && d.context_note) box.appendChild(el('div', { class: 's-row-desc tune-warn', text: d.context_note }));
  if (n) {
    const list = el('ol', { class: 'tune-list' });
    configs.forEach((c, i) => {
      list.appendChild(el('li', { class: `tune-item tune-${c.state}${d.best === i ? ' tune-best' : ''}`, title: c.note || c.desc || '' }, [
        el('span', { class: 'tune-icon', text: TUNE_ICON[c.state] || '○' }),
        el('span', { class: 'tune-cfg', text: tuneConfigLabel(c) }),
        el('span', { id: `models-tune-res-${i}`, class: 'tune-res', text: v.results[i] }),
      ]));
    });
    box.appendChild(list);
  }
  return box;
}

// The Parameters panel of one model: the plan, the tuning, each parameter (auto or a value), Save, Reset, Tune
function renderParams(m, st) {
  const busy = state.modelsBusy === m.name;
  const blocked = Boolean(state.modelsBusy);
  const rows = [];
  const tu = m.tuned;
  rows.push(el('div', { class: 'model-params-meta' }, [
    el('div', { class: 's-row-desc', style: { maxWidth: 'none' }, text: t('settings.models_plan', { plan: planLine(m.plan) }) }),
    el('div', { class: 's-row-desc', style: { maxWidth: 'none' }, text: tu && tu.gen_tps
      ? t('settings.models_tuned_line', { at: tu.at || '', gen: tu.gen_tps, prefill: tu.prefill_tps, mem: fmtMB(tu.gpu_mb || 0), configs: tu.configs || '?' })
      : t('settings.models_not_tuned') }),
  ]));
  const fields = [['context', null]];
  if (m.moe) fields.push(['n_cpu_moe', null]);
  if (!(m.plan && m.plan.engine === 'basalt')) fields.push(['ubatch', ['128', '256', '512', '1024', '2048', '4096']]);
  fields.push(['kv', ['f16', 'q8_0', 'q4_0']]);
  if (m.mtp_capable) fields.push(['mtp', ['on', 'off']]);
  const grid = el('div', { class: 'model-params' }, fields.map(([key, opts]) => el('label', { class: 'model-param' }, [
    el('span', { class: 's-row-title', text: t(`settings.models_param_${key}`) }),
    el('span', { class: 's-row-desc', text: t(`settings.models_param_${key}_desc`) }),
    paramControl(m, key, opts),
  ])));
  rows.push(grid);
  const canTune = m.downloaded && st.plan_device === 'gpu';
  const tuning = busy && state.modelsAction === 'tune';
  const saving = busy && state.modelsAction === 'params';
  rows.push(el('div', { class: 'addon-actions' }, [
    withId(saving
      ? makeBusyBtn(t('settings.working'), 'sbtn-primary')
      : el('button', { type: 'button', class: 'sbtn-primary', text: t('settings.models_params_save'), disabled: blocked ? 'disabled' : null, onClick: () => saveParams(m.name) }),
    'models-params-save'),
    el('button', { id: 'models-params-reset', type: 'button', class: 'sbtn-ghost', text: t('settings.models_params_reset'), title: t('settings.models_params_reset_title'), disabled: blocked ? 'disabled' : null, onClick: () => saveParams(m.name, true) }),
    canTune ? withId(tuning
      ? makeBusyBtn(t('settings.models_tuning'))
      : el('button', {
        type: 'button', class: 'sbtn-ghost', text: t('settings.models_tune'), title: t('settings.models_tune_title'),
        disabled: blocked ? 'disabled' : null, onClick: () => { state.modelsParamsMsg = null; state.modelsTune = null; modelAction(m.name, 'tune'); },
      }), 'models-tune') : null,
  ]));
  const tune = canTune || tuning ? renderTune(m) : null;
  if (tune) rows.push(tune);
  const line = !tuning && state.modelsParamsMsg && state.modelsParamsMsg.text;
  if (line) rows.push(el('div', { class: 's-row-desc', ...STATUS, 'data-tone': state.modelsParamsMsg.tone || null, style: { maxWidth: 'none' }, text: line, title: line }));
  if (!canTune) rows.push(el('div', { class: 's-row-desc', style: { maxWidth: 'none' }, text: m.downloaded ? t('settings.models_tune_gpu_only') : t('settings.models_tune_download_first') }));
  return el('div', { class: 'model-params-panel' }, rows);
}

// models.* chosen in the box: POST /api/models/settings applies it now (the model in memory is unloaded, OpenCode's config rendered
// again); null goes back to the host key
const applySettings = (changes) => keepFocus(() => applySettingsNow(changes));
async function applySettingsNow(changes) {
  if (state.modelsBusy) return;
  state.modelsBusy = '+settings';
  state.modelsSettingsMsg = null;
  renderSettingsBody();
  try {
    state.models = await call('/api/models/settings', changes);
    state.modelsSettingsMsg = { tone: 'ok', text: t('settings.models_settings_applied') };
    state.modelsSettingsDraft = {};
    flashSettingsFeedback(t('settings.saved'));
  } catch (err) {
    state.modelsSettingsMsg = { tone: 'warn', text: failText('settings.models_settings_failed', dataOf(err)) };
    flashSettingsFeedback(t('settings.save_failed'), 'warn');
  }
  state.modelsBusy = '';
  renderSettingsBody();
}

function boxSettingRow(st, key, { options = null, placeholder = '', extraDesc = '' }) {
  const box = (st.box_settings || {})[key];
  const host = (st.host_settings || {})[key];
  const cur = String((st.settings || {})[key] ?? '');
  const disabled = state.modelsBusy ? 'disabled' : null;
  let control;
  if (options) {
    const list = options.some((o) => o.value === cur) ? options : [{ value: cur, label: cur }, ...options];
    control = el('select', {
      id: `models-set-${key}`, class: 's-select', 'aria-label': t(`settings.field_models_${key}_title`), disabled,
      onChange: (e) => applySettings({ [key]: e.target.value }),
    }, list.map((o) => {
      const opt = el('option', { value: o.value, text: o.label });
      if (o.value === cur) opt.selected = true;
      return opt;
    }));
  } else {
    const apply = () => {
      const v = String(state.modelsSettingsDraft[key] ?? cur).trim();
      applySettings({ [key]: v === '' ? null : v });
    };
    control = el('div', { class: 'addon-actions' }, [
      el('input', {
        id: `models-set-${key}`, class: 's-input', type: 'text', inputmode: 'numeric', value: state.modelsSettingsDraft[key] ?? cur, placeholder,
        'aria-label': t(`settings.field_models_${key}_title`), disabled,
        onInput: (e) => { state.modelsSettingsDraft[key] = e.target.value; },
        onKeydown: (e) => { if (e.key === 'Enter') apply(); },
      }),
      el('button', { id: `models-set-${key}-apply`, type: 'button', class: 'sbtn-ghost', text: t('settings.models_apply'), disabled, onClick: apply }),
    ]);
  }
  const hostNote = box !== undefined
    ? el('button', {
      id: `models-set-${key}-host`,
      type: 'button', class: 'sbtn-ghost s-quiet', text: t('settings.models_back_to_host', { value: String(host) }), disabled,
      title: t('settings.models_back_to_host_title'), onClick: () => applySettings({ [key]: null }),
    }) : null;
  return el('div', { class: 's-row' }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title' }, [el('span', { text: t(`settings.field_models_${key}_title`) }), el('span', { class: 's-row-key', text: `models.${key}` })]),
      el('div', { class: 's-row-desc', text: t(`settings.field_models_${key}_desc`) }),
      extraDesc ? el('div', { class: 's-row-desc', text: extraDesc }) : null,
    ]),
    el('div', { class: 'addon-actions' }, [hostNote, control]),
  ]);
}

// armOrRun(key, run): the first press arms (the button says what a second press does, for 4 s), the second runs; the redraw gives the
// focus back to the button pressed
function armOrRun(key, run) {
  if (armed.has(key)) {
    clearTimeout(armed.get(key));
    armed.delete(key);
    run();
    return;
  }
  armed.set(key, setTimeout(() => { armed.delete(key); if (shown()) renderSettingsBody(); }, ARM_MS));
  renderSettingsBody();
}

function note(dot, text, button = null, tone = null) {
  return el('div', { class: 's-note model-note', 'data-tone': tone }, [el('span', { class: 'status-dot', 'data-state': dot }), el('span', { text }), button]);
}

// The install of the addon (renderAddonCard): at the top of the page, installed or not; an install or a remove reads the page again
const addonCard = () => renderAddonCard('local-models', { after: () => loadModels() });

export function renderModelsSection() {
  const st = state.models;
  if (!st) {
    if (state.modelsError) {
      return note('error', t('settings.models_error', { error: state.modelsError }),
        el('button', { id: 'models-retry', type: 'button', class: 'sbtn-ghost', text: t('settings.retry'), onClick: () => loadModels() }), 'error');
    }
    return makeSkeleton(t('settings.models_loading'), [1, 3]);
  }
  const frag = document.createDocumentFragment();
  const card = addonCard();
  if (st.available === false) {
    if (card) frag.appendChild(card);
    else frag.appendChild(note('off', t('settings.addon_card_local_models_absent')));
    return frag;
  }
  const svc = st.service || {};

  // 1. Compact top card: addon status + GPU/CPU & loaded model + armed Unload button
  const topCard = card || el('div', { class: 's-card' });
  const where = st.device === 'gpu' && st.gpu
    ? t('settings.models_on_gpu', { free: fmtMB(st.gpu.free_mb), total: fmtMB(st.gpu.total_mb) })
    : st.device === 'cpu' ? t('settings.models_on_cpu') : st.problem;
  const service = !svc.running ? t('settings.models_service_down')
    : svc.loaded ? t('settings.models_service_loaded', { model: svc.loaded_model, device: String(svc.loaded_device || '').toUpperCase() })
      : t('settings.models_service_idle', { model: st.model });
  const unloading = state.modelsBusy === UNLOAD;
  const unloadArmed = armed.has('unload');
  const unloadBtn = svc.running && svc.loaded
    ? withId(unloading ? makeBusyBtn(t('settings.models_unloading')) : el('button', {
      type: 'button', class: unloadArmed ? 'sbtn-ghost sbtn-danger' : 'sbtn-ghost',
      text: unloadArmed ? t('settings.models_unload_confirm') : t('settings.models_unload'),
      disabled: state.modelsBusy ? 'disabled' : null, onClick: () => armOrRun('unload', unloadModel),
    }), 'models-unload') : null;
  topCard.appendChild(el('div', { class: 'addon-row' }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title' }, [
        el('span', { class: 'status-dot', 'data-state': !st.device ? 'error' : svc.running ? 'done' : 'off' }),
        el('span', { text: [where, service].filter(Boolean).join(' · ') }),
      ]),
      state.modelsUnloadMsg && !unloading
        ? el('div', { class: 'addon-desc model-msg', ...STATUS, 'data-tone': state.modelsUnloadMsg.tone, text: state.modelsUnloadMsg.text })
        : null,
    ]),
    unloadBtn ? el('div', { class: 'addon-actions' }, [unloadBtn]) : null,
  ]));
  frag.appendChild(topCard);

  // Secondary infra details (OpenAI-compatible endpoint, llama.cpp & Basalt engines) in a collapsible disclosure
  const infraRows = [];
  if (svc.running) {
    infraRows.push(el('div', { class: 'addon-row' }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [
          el('span', { text: t('settings.models_endpoint') }),
          el('code', { class: 's-row-key', style: { wordBreak: 'break-all', userSelect: 'all' }, text: svc.url }),
        ]),
      ]),
      el('div', { class: 'addon-actions' }, [
        el('button', {
          id: 'models-copy-endpoint',
          type: 'button',
          class: 'sbtn-ghost',
          text: t('settings.box_copy'),
          onClick: (e) => copyTextWithFeedback(svc.url, e.currentTarget, t('settings.box_copy')),
        }),
      ]),
    ]));
  }
  const ei = (st.engine_info || {})[st.device || st.plan_device || 'gpu'];
  const basalt = st.basalt || null;
  if (ei && ei.installed) {
    const ej = state.modelsEngineJob;
    const busy = state.modelsBusy === ENGINE;
    const op = busy ? (engineOp || { backend: (ej && ej.target) || 'llamacpp', op: 'update' }) : null;
    const blocked = Boolean(state.modelsBusy);
    // the button that runs shows a spinner and its verb; every other button waits, disabled
    // a reset (back to the pinned llama.cpp, or Basalt removed) asks for a second press, as Delete does
    const action = (backend, kind, text, onClick, extra = {}) => {
      const key = `${kind}:${backend}`;
      const on = kind === 'reset' && armed.has(key);
      return withId(op && op.backend === backend && op.op === kind
        ? makeBusyBtn(t(kind === 'reset' ? (backend === 'basalt' ? 'settings.models_engine_removing' : 'settings.models_engine_resetting')
          : (backend === 'basalt' && !(basalt && basalt.installed) ? 'settings.models_engine_installing' : 'settings.models_engine_updating')))
        : el('button', {
          type: 'button', class: on ? 'sbtn-ghost sbtn-danger' : 'sbtn-ghost', text: on ? t('settings.confirm') : text,
          disabled: blocked ? 'disabled' : null, ...extra, onClick: kind === 'reset' ? () => armOrRun(key, onClick) : onClick,
        }), `models-engine-${backend}-${kind}`);
    };
    const label = t(ei.source === 'custom' ? 'settings.models_engine_custom' : 'settings.models_engine_pinned', { version: ei.version || '' });
    infraRows.push(el('div', { class: 'addon-row' }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-desc', text: t('settings.models_engine', { detail: label }) }),
      ]),
      el('div', { class: 'addon-actions' }, [
        ei.source === 'custom' ? action('llamacpp', 'reset', t('settings.models_engine_reset'), () => resetEngine('llamacpp'),
          { title: t('settings.models_engine_reset_title') }) : null,
        action('llamacpp', 'update', t('settings.models_engine_update', { engine: ENGINE_NAME.llamacpp }), () => updateEngine('llamacpp')),
      ]),
    ]));
    if (basalt && (basalt.supported || basalt.installed)) {
      const bLabel = basalt.installed
        ? t('settings.models_engine', { detail: t('settings.models_basalt_installed', { version: basalt.version || '' }) })
        : t('settings.models_basalt_available');
      infraRows.push(el('div', { class: 'addon-row' }, [
        el('div', { class: 's-row-info' }, [
          el('div', { class: 's-row-desc', text: bLabel }),
        ]),
        el('div', { class: 'addon-actions' }, [
          basalt.installed ? action('basalt', 'reset', t('settings.models_engine_remove'), () => resetEngine('basalt')) : null,
          action('basalt', 'update', t(basalt.installed ? 'settings.models_engine_update' : 'settings.models_engine_install', { engine: ENGINE_NAME.basalt }),
            () => updateEngine('basalt')),
        ]),
      ]));
    } else if (basalt && st.gpu) {
      // an NVIDIA GPU older than Blackwell: say what Basalt needs and what this box has, instead of an Install that cannot work
      infraRows.push(el('div', { class: 'addon-row' }, [
        el('div', { class: 's-row-info' }, [
          el('div', { class: 's-row-desc', text: t('settings.models_basalt_unsupported', { gpu: t('settings.models_gpu_older', { total: fmtMB(st.gpu.total_mb) }) }) }),
        ]),
      ]));
    }
    if (busy && op.op === 'update') {
      const v = engineView();
      const box = el('div', { class: 'tune-box' });
      box.appendChild(el('div', { class: 'tune-head' }, [
        el('span', { class: 's-row-title model-engine-head' }, [
          el('span', { class: 's-spin', 'aria-hidden': 'true' }), el('span', { id: 'models-engine-head', text: v.head }),
        ]),
        ej && ej.cancellable ? el('button', {
          id: 'models-engine-cancel', type: 'button', class: 'sbtn-ghost sbtn-danger',
          text: engineCancelling ? t('settings.tune_cancelling') : t('settings.tune_cancel'),
          disabled: engineCancelling ? 'disabled' : null, onClick: () => cancelEngine(ej),
        }) : null,
      ]));
      const bar = el('div', {
        id: 'models-engine-bar', class: 'tune-bar', role: 'progressbar', 'aria-label': t('settings.models_engine_bar_label', { engine: v.engine }),
        'aria-valuemin': '0', 'aria-valuemax': '100', 'aria-valuenow': String(v.pct),
      });
      bar.appendChild(el('span', { style: { width: `${v.pct}%` } }));
      box.appendChild(bar);
      box.appendChild(el('div', { id: 'models-engine-now', class: 's-row-desc tune-now', text: v.line }));
      if (state.modelsEngineMsg) box.appendChild(el('div', { class: 's-row-desc model-msg', ...STATUS, 'data-tone': state.modelsEngineMsg.tone, text: state.modelsEngineMsg.text }));
      infraRows.push(el('div', { class: 's-row s-row-col' }, [box]));
    } else if (state.modelsEngineMsg && !busy) {
      infraRows.push(el('div', { class: 'addon-row' }, [
        el('div', { class: 's-row-desc model-msg', ...STATUS, 'data-tone': state.modelsEngineMsg.tone, text: state.modelsEngineMsg.text }),
      ]));
    }
  }
  if (infraRows.length) {
    const engineForceOpen = Boolean(
      state.modelsBusy === ENGINE
      || state.modelsEngineJob
      || state.modelsEngineMsg
      || armed.has('reset:llamacpp')
      || armed.has('reset:basalt'),
    );
    const openEngines = enginesAdvOpen !== null ? (enginesAdvOpen || engineForceOpen) : engineForceOpen;
    frag.appendChild(el('details', {
      class: 's-adv',
      open: openEngines ? '' : null,
      onToggle: (e) => { enginesAdvOpen = Boolean(e.currentTarget && e.currentTarget.open); },
    }, [
      el('summary', { class: 's-adv-summary' }, [
        el('span', { text: t('settings.models_engines_endpoint') }),
      ]),
      el('div', { class: 's-adv-body' }, [
        el('div', { class: 's-card' }, infraRows),
      ]),
    ]));
  }

  // 2. The catalogue: each model, what it takes, downloaded or not; the one of the settings, the one auto chooses
  const list = el('div', { class: 's-card addon-list' });
  for (const m of st.models || []) {
    const busy = state.modelsBusy === m.name;
    const msg = state.modelsMsg.get(m.name);
    const inUse = st.model === m.name;
    const fits = m.plan ? m.plan.fits : (!st.gpu || m.need_mb <= st.gpu.total_mb);
    const open = state.modelsOpen === m.name;
    const actions = [];
    if (msg && msg.text && !busy) actions.push(el('span', { class: `s-badge ${msg.tone}`, text: msg.text }));
    if (m.plan) {
      actions.push(el('button', {
        id: `models-params-${idOf(m.name)}`,
        type: 'button', class: open ? 'sbtn-ghost s-on' : 'sbtn-ghost', text: t('settings.models_params'), 'aria-expanded': open ? 'true' : 'false',
        onClick: () => { state.modelsOpen = open ? '' : m.name; state.modelsDraft = {}; state.modelsParamsMsg = null; renderSettingsBody(); },
      }));
    }
    if (busy && (state.modelsAction === 'tune' || state.modelsAction === 'params')) {
      // the panel shows it
    } else if (busy) {
      const label = state.modelsAction === 'remove' ? t('settings.models_deleting') : state.modelsAction === 'fetch' ? t('settings.models_downloading') : t('settings.working');
      actions.push(withId(makeBusyBtn(label), `models-busy-${idOf(m.name)}`));
    } else if (m.downloaded) {
      if (!inUse) {
        actions.push(el('button', {
          id: `models-use-${idOf(m.name)}`,
          type: 'button', class: 'sbtn-ghost', text: t('settings.models_use'), title: t('settings.models_use_title'),
          disabled: state.modelsBusy ? 'disabled' : null, onClick: () => applySettings({ model: m.name }),
        }));
      }
      if (!inUse) {
        const on = armed.has(`delete:${m.name}`);
        actions.push(el('button', {
          id: `models-delete-${idOf(m.name)}`,
          type: 'button', class: on ? 'sbtn-ghost sbtn-danger' : 'sbtn-ghost s-quiet', text: on ? t('settings.confirm') : t('settings.models_delete'),
          title: m.custom ? t('settings.models_delete_custom_title') : null,
          disabled: state.modelsBusy ? 'disabled' : null, onClick: () => armOrRun(`delete:${m.name}`, () => modelAction(m.name, 'remove')),
        }));
      }
    } else {
      actions.push(el('button', {
        id: `models-download-${idOf(m.name)}`,
        type: 'button', class: 'sbtn-primary', text: t('settings.models_download', { size: fmtGB(m.size) }),
        disabled: state.modelsBusy ? 'disabled' : null, onClick: () => modelAction(m.name, 'fetch'),
      }));
    }
    const moe = m.plan && m.plan.fits && m.plan.n_cpu_moe ? t('settings.models_need_moe', { n: m.plan.n_cpu_moe }) : '';
    const desc = t('settings.models_need', { size: fmtGB(m.size), need: fmtMB(m.need_mb), context: Math.round(m.context / 1024) }) + moe
      + (m.tuned && m.tuned.gen_tps ? ` · ${t('settings.models_tuned_badge', { gen: m.tuned.gen_tps })}` : '');
    list.appendChild(el('div', { class: `addon-row${busy ? ' is-working' : ''}` }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [
          el('span', { class: 'addon-name', text: m.name }),
          inUse ? el('span', { class: 's-badge ok', text: t('settings.models_in_use') }) : null,
          m.downloaded && !inUse ? el('span', { class: 's-badge ok', text: t('settings.models_downloaded_badge') }) : null,
          st.auto === m.name ? el('span', { class: 's-badge muted', text: t('settings.models_auto'), title: t('settings.models_auto_title') }) : null,
          m.custom ? el('span', { class: 's-badge muted', text: t('settings.models_custom'), title: t('settings.models_custom_title') }) : null,
          !fits ? el('span', { class: 's-badge warn', text: t('settings.models_too_big') }) : null,
        ]),
        el('div', { class: 'addon-desc' }, [
          el('span', { text: desc }),
          /^https:\/\/huggingface\.co\//.test(m.source || '') ? el('a', { class: 'model-source', href: m.source, target: '_blank', rel: 'noopener noreferrer', text: t('settings.models_source'), title: m.source }) : null,
        ]),
        busy && state.modelsProgress && state.modelsAction !== 'tune'
          ? el('div', { id: 'models-row-progress', class: 'addon-desc job-progress', text: progressLine(), title: progressLine() }) : null,
        msg && msg.detail && !busy ? el('div', { class: 'addon-desc model-msg', ...STATUS, 'data-tone': msg.tone, text: msg.detail }) : null,
      ]),
      el('div', { class: 'addon-actions' }, actions),
    ]));
    if (open) list.appendChild(renderParams(m, st));
  }
  frag.appendChild(makeGroup(t('settings.models_catalogue'), el('span', { class: 's-badge muted', text: `${(st.models || []).filter((m) => m.downloaded).length}/${(st.models || []).length}` }), list));
  frag.appendChild(renderAdd());

  // 3. The settings, applied in the box at once (over the host keys, which stay the defaults of a new box)
  const names = (st.models || []).filter((m) => m.downloaded || m.name === st.settings.model).map((m) => ({ value: m.name, label: m.name }));
  const auto = { value: 'auto', label: t('settings.models_auto_option', { model: st.auto }) };
  const primarySettings = el('div', { class: 's-card' }, [
    boxSettingRow(st, 'model', { options: [auto, ...names] }),
    boxSettingRow(st, 'device', {
      options: [{ value: 'auto', label: t('settings.device_auto') }, { value: 'gpu', label: t('settings.device_gpu') }, { value: 'cpu', label: t('settings.device_cpu') }],
    }),
    boxSettingRow(st, 'context', { placeholder: 'auto', extraDesc: t('settings.models_context_override_hint') }),
  ]);
  const boxSet = st.box_settings || {};
  const effSet = st.settings || {};
  const hasCustomAdv = Boolean(
    boxSet.idle !== undefined
    || boxSet.vision !== undefined
    || (effSet.idle !== undefined && effSet.idle !== '' && String(effSet.idle) !== '600')
    || (effSet.vision !== undefined && effSet.vision !== '' && String(effSet.vision) !== 'on')
    || (st.headroom_mb !== undefined && st.headroom_mb !== null && Number(st.headroom_mb) !== 2048)
    || state.modelsSettingsDraft.idle !== undefined
    || (state.modelsHeadroom !== null && state.modelsHeadroom !== undefined),
  );
  const openSettingsAdv = settingsAdvOpen !== null ? settingsAdvOpen : hasCustomAdv;
  const advSettingsCard = el('div', { class: 's-card' }, [
    boxSettingRow(st, 'vision', { options: [{ value: 'on', label: t('settings.vision_on') }, { value: 'off', label: t('settings.vision_off') }] }),
    boxSettingRow(st, 'idle', { placeholder: '600' }),
    el('div', { class: 's-row' }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title', text: t('settings.models_headroom_title') }),
        el('div', { class: 's-row-desc', text: t('settings.models_headroom_desc') }),
      ]),
      el('div', { class: 'addon-actions' }, [
        el('input', {
          id: 'models-headroom', class: 's-input', type: 'number', value: state.modelsHeadroom ?? String(st.headroom_mb ?? ''), placeholder: '2048',
          'aria-label': t('settings.models_headroom_title'), disabled: state.modelsBusy ? 'disabled' : null,
          onInput: (e) => { state.modelsHeadroom = e.target.value; },
          onKeydown: (e) => { if (e.key === 'Enter') saveHeadroom(); },
        }),
        el('button', {
          id: 'models-headroom-save',
          type: 'button', class: 'sbtn-ghost', text: t('settings.models_apply'), disabled: state.modelsBusy ? 'disabled' : null,
          onClick: () => saveHeadroom(),
        }),
      ]),
    ]),
  ]);
  const settingsGroup = makeGroup(
    t('settings.models_settings'),
    el('span', { class: 's-badge s-scope s-scope-live', text: t('settings.scope_live') }),
    primarySettings,
  );
  settingsGroup.appendChild(el('details', {
    class: 's-adv',
    open: openSettingsAdv ? '' : null,
    onToggle: (e) => { settingsAdvOpen = Boolean(e.currentTarget && e.currentTarget.open); },
  }, [
    el('summary', { class: 's-adv-summary' }, [
      el('span', { text: t('settings.advanced_title') }),
    ]),
    el('div', { class: 's-adv-body' }, [advSettingsCard]),
  ]));
  frag.appendChild(settingsGroup);
  if (state.modelsSettingsMsg) frag.appendChild(el('div', { class: 's-note', ...STATUS, 'data-tone': state.modelsSettingsMsg.tone || null, text: state.modelsSettingsMsg.text }));
  frag.appendChild(el('div', { class: 's-note', text: t('settings.models_apply_note') }));
  return frag;
}
