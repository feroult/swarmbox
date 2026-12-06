// The box's administration on the mobile API (contracts/m-v1 1.14, capability box.admin; 04-contracts §4.11): jobs and cancel,
// restart, stacks (trust, build, gc), packages, addons and local models. Each runs what the Studio's Settings runs, through the same
// code (admin-ops.mjs, routes-box.mjs startBoxJob, jobs.mjs), and answers the contract's shapes. Every call, a read too, needs the
// device's box.admin scope (a paired phone's by default; swarmbox-mobile admin DEVICE off takes it), a signature, and step-up; every write is audited first. A
// destructive write without `confirm: true` is refused (400 confirm_required), so no client can skip the person's confirm. Only
// mobile-commands.mjs calls this, after routes-mobile.mjs's gates.
import { HOME, readBoxConfigSnapshot } from './hc-client.mjs';
import { AuthError } from './mobile-auth.mjs';
import { isoTime } from './mobile-dto.mjs';
import { cancelJob, getJob, jobLogTail, listJobs, runningJob } from './jobs.mjs';
import { runWorktreeCmd } from './pins-store.mjs';
import { BOX_JOB, startBoxJob } from './routes-box.mjs';
import {
  MODELS_JOB,
  MODEL_NAME_RE,
  OpError,
  PKG_NAME_RE,
  STACK_JOB,
  catalogueModel,
  engineReset,
  knownStackProject,
  modelsSearch,
  modelsStatusView,
  modelsUnload,
  modelsUse,
  packagesList,
  packagesSearch,
  requireModelsBin,
  startAddonJob,
  startEngineUpdateJob,
  startModelAddJob,
  startModelJob,
  startPackagesJob,
  startStackJob,
  startStackProjectJob,
  stackStatus,
} from './admin-ops.mjs';

export const ADMIN_BODY_LIMIT = 4 * 1024;
const JOB_ID_RE = /^[0-9a-f-]{36}$/;
const CODE_RE = /^[a-z][a-z0-9_]*$/;
const ADDON_NAME_RE = /^[a-z0-9][a-z0-9_-]{0,40}$/;
const STACK_STATES = { ready: 'ready', 'not-set-up': 'not_set_up', problems: 'broken' };

const cut = (v, max) => (typeof v === 'string' && v.trim() ? v.slice(0, max) : null);
const whole = (v) => (Number.isFinite(v) && v >= 0 ? Math.round(v) : null);
const homeShort = (p) => (p === HOME ? '~' : p.startsWith(`${HOME}/`) ? `~${p.slice(HOME.length)}` : p);
const homeLong = (p) => (p === '~' ? HOME : p.startsWith('~/') ? `${HOME}${p.slice(1)}` : p);

/** A job of jobs.mjs as the contract's job (job.schema.json $defs/job). */
export function mobileJob(j) {
  const cancelled = j.state === 'failed' && j.error === 'job_cancelled';
  const phase = j.detail && typeof j.detail.phase === 'string' ? cut(j.detail.phase, 120) : null;
  return {
    id: j.id,
    key: String(j.key).slice(0, 64),
    action: String(j.action).slice(0, 64),
    target: cut(j.target, 1024),
    state: cancelled ? 'cancelled' : ['running', 'ok', 'failed'].includes(j.state) ? j.state : 'failed',
    cancellable: j.cancellable === true,
    phase,
    phases: phase ? [{ name: phase, state: j.state === 'running' ? 'running' : cancelled ? 'failed' : j.state }] : [],
    progress: cut(j.progress, 240),
    log_tail: jobLogTail(j.id).slice(-8192),
    message: cut(j.message, 500),
    error: typeof j.error === 'string' && CODE_RE.test(j.error) ? j.error : null,
    started_at: isoTime(j.started),
    ended_at: j.ended ? isoTime(j.ended) : null,
  };
}

const runningOf = (key) => {
  const j = runningJob(key);
  return j ? mobileJob(j) : null;
};

/** `swarmbox-stack status` as stack-list.schema.json (paths with ~). */
function mobileStacks(st) {
  if (!st.available) {
    return { available: false, state: 'unavailable', nix_version: null, store_used_bytes: null, store_free_bytes: null, reclaimable_bytes: null, projects: [] };
  }
  const projects = (Array.isArray(st.projects) ? st.projects : [])
    .filter((p) => p && typeof p.path === 'string' && p.path.startsWith('/'))
    .slice(0, 100)
    .map((p) => ({
      path: homeShort(p.path).slice(0, 1024),
      repo: cut(p.repo, 200),
      part: cut(p.part, 200),
      worktree: cut(p.worktree, 200),
      recipe: cut(p.recipe, 200),
      trusted: p.trusted === true,
      built: p.built === true,
      agent_active: p.agent_active === true,
      orphan: Boolean(p.orphan),
    }))
    .filter((p) => p.path.length >= 2);
  const store = st.store && typeof st.store === 'object' ? st.store : {};
  return {
    available: true,
    state: STACK_STATES[st.state] || 'broken',
    nix_version: cut(st.nix, 64),
    store_used_bytes: whole(store.used),
    store_free_bytes: whole(store.free),
    reclaimable_bytes: null, // swarmbox-stack does not tell what gc would free before it runs
    projects,
  };
}

const pkgOf = (p) => ({ name: p.attr, version: cut(p.version, 120), description: typeof p.description === 'string' ? p.description.slice(0, 500) : null });
const goodPkg = (p) => p && typeof p.attr === 'string' && p.attr.length <= 128 && PKG_NAME_RE.test(p.attr);

/** The local-models status as model-list.schema.json. */
function mobileModels(st) {
  if (!st.available) {
    return { available: false, active_model: null, loaded_model: null, device: null, gpu_free_mb: null, gpu_total_mb: null, problem: null, models: [] };
  }
  const id = (v) => (typeof v === 'string' && MODEL_NAME_RE.test(v) ? v : null);
  const active = id(st.model);
  const loaded = id(st.service && st.service.loaded_model);
  const gpu = st.gpu && typeof st.gpu === 'object' ? st.gpu : {};
  return {
    available: true,
    active_model: active,
    loaded_model: loaded,
    device: cut(st.device, 32),
    gpu_free_mb: whole(gpu.free_mb),
    gpu_total_mb: whole(gpu.total_mb),
    problem: cut(st.problem, 500),
    models: (Array.isArray(st.models) ? st.models : [])
      .filter((x) => x && id(x.name))
      .slice(0, 100)
      .map((x) => ({
        id: x.name,
        size_bytes: whole(x.size),
        context: whole(x.context),
        need_mb: whole(x.need_mb),
        downloaded: x.downloaded === true,
        loaded: x.name === loaded,
        is_default: x.name === active,
      })),
  };
}

export async function handleMobileAdmin(req, url, method, pathname, { m, ctx, send, envelope, helpers }) {
  const { signed, auditOrFail, jsonObject, only } = helpers;
  const routes = [
    ['GET', /^\/jobs$/, 'jobs'], ['GET', /^\/jobs\/([^/]+)$/, 'job'], ['POST', /^\/jobs\/([^/]+)\/cancel$/, 'job.cancel'],
    ['POST', /^\/box\/restart$/, 'box.restart'],
    ['GET', /^\/stacks$/, 'stacks'], ['POST', /^\/stacks\/project$/, 'stack.project'], ['POST', /^\/stacks\/gc$/, 'stack.gc'],
    ['GET', /^\/packages$/, 'packages'], ['GET', /^\/packages\/search$/, 'package.search'], ['POST', /^\/packages\/([^/]+)$/, 'package'],
    ['GET', /^\/addons$/, 'addons'], ['POST', /^\/addons\/([^/]+)$/, 'addon'],
    ['GET', /^\/models$/, 'models'], ['GET', /^\/models\/search$/, 'model.search'], ['POST', /^\/models\/add$/, 'model.add'],
    ['POST', /^\/models\/engine$/, 'model.engine'], ['POST', /^\/models\/([^/]+)$/, 'model'],
  ];
  let route = null;
  let arg = null;
  for (const [verb, re, name] of routes) {
    const hit = method === verb ? re.exec(pathname) : null;
    if (!hit) continue;
    route = name;
    try {
      arg = hit[1] === undefined ? null : decodeURIComponent(hit[1]);
    } catch (_) {
      throw new AuthError(400, 'bad_request', 'the path is not well encoded');
    }
    break;
  }
  if (!route) return false;

  // the scope, the signature, step-up: for every call of the box's administration, reads too
  const { who, raw, stepUp } = await signed('box.admin', ADMIN_BODY_LIMIT);
  if (!stepUp) throw new AuthError(403, 'step_up_required', 'the box\'s administration needs step-up');
  const body = method === 'POST' ? jsonObject(raw) : null;
  const confirmed = () => {
    if (body.confirm !== true) throw new AuthError(400, 'confirm_required', 'this cannot be undone: confirm it ({confirm: true})');
  };
  const ok = (status, extra) => send(status, { ...envelope(), ...extra });
  const ack = () => ok(200, { ok: true, goal_id: null });
  /** A started job (202), or 409 job_busy with the one that runs already (details.job). */
  const job = ({ job: j, started }) => {
    if (started) return ok(202, { ok: true, job: mobileJob(j) });
    return send(409, {
      ...envelope(),
      error: { code: 'job_busy', message: `${j.action} is running already`, retryable: true, details: { job: mobileJob(j) } },
    });
  };
  const audit = (event, fields = {}) => auditOrFail(`mobile.admin.${event}`, { device_id: who.deviceId, ...fields });
  const bad = (why) => {
    throw new AuthError(400, 'bad_body', why);
  };
  const terminals = () => ctx.hc.listSnapshot();
  const runWt = typeof ctx.runWt === 'function' ? ctx.runWt : runWorktreeCmd;

  try {
    // ---- jobs
    if (route === 'jobs') return ok(200, { jobs: listJobs().slice(0, 50).map(mobileJob) });
    if (route === 'job') {
      const j = JOB_ID_RE.test(arg) ? getJob(arg) : null;
      if (!j) throw new AuthError(404, 'job_lost', 'no such job (the box restarted?)');
      return ok(200, { ok: true, job: mobileJob(j) });
    }
    if (route === 'job.cancel') {
      if (!only(body, ['confirm'])) bad('cancel takes {confirm: true}');
      confirmed();
      if (!JOB_ID_RE.test(arg) || !getJob(arg)) throw new AuthError(404, 'job_lost', 'no such job (the box restarted?)');
      audit('job.cancel', { job_id: arg });
      const j = cancelJob(arg);
      if (!j) throw new AuthError(409, 'job_not_cancellable', 'that job is not running, or cannot be cancelled');
      return ok(200, { ok: true, job: mobileJob(j) });
    }

    // ---- the box: restart through the host's warden, answered (202) before it runs, so the app sees the drop and reconnects
    if (route === 'box.restart') {
      if (!only(body, ['confirm'])) bad('restart takes {confirm: true}');
      confirmed();
      const busy = runningJob(BOX_JOB);
      if (busy) return job({ job: busy, started: false }); // a restart already on its way: not a second one in the audit
      audit('box.restart');
      return job(startBoxJob('restart'));
    }

    // ---- stacks
    if (route === 'stacks') {
      let st;
      try {
        st = await stackStatus(terminals(), runWt);
      } catch (_) {
        throw new AuthError(502, 'stack_status_failed', 'swarmbox-stack status gave no JSON', { retryable: true });
      }
      return ok(200, { ...mobileStacks(st), running_job: runningOf(STACK_JOB) });
    }
    if (route === 'stack.project') {
      if (!only(body, ['path', 'action']) || typeof body.path !== 'string' || !/^(~|\/)/.test(body.path) || body.path.length < 2 ||
        body.path.length > 1024 || !['trust', 'build'].includes(body.action)) {
        bad('a stack action is {path: a project of GET /stacks, action: trust|build}');
      }
      const proj = await knownStackProject(terminals(), runWt, homeLong(body.path));
      audit('stack.project', { path: proj.path, action: body.action });
      return job(startStackProjectJob(proj, body.action));
    }
    if (route === 'stack.gc') {
      if (!only(body, ['confirm'])) bad('gc takes {confirm: true}');
      confirmed();
      audit('stack.gc');
      return job(startStackJob('gc', ['gc']));
    }

    // ---- packages
    if (route === 'packages') {
      const list = await packagesList();
      return ok(200, {
        available: list.available === true,
        set_up: list.set_up === true,
        packages: (Array.isArray(list.packages) ? list.packages : []).filter(goodPkg).slice(0, 500).map(pkgOf),
        running_job: runningOf(STACK_JOB),
      });
    }
    if (route === 'package.search') {
      const q = String(url.searchParams.get('q') || '');
      if (q.length > 200) throw new OpError(400, 'bad_search', 'search with letters, digits and . _ + -');
      const found = await packagesSearch(q, 50);
      const results = (Array.isArray(found.results) ? found.results : []).filter(goodPkg).slice(0, 50)
        .map((p) => ({ ...pkgOf(p), installed: p.installed === true }));
      const query = cut(found.query, 200) || q.trim().slice(0, 200);
      return ok(200, { query, total: Number.isInteger(found.total) && found.total >= 0 ? found.total : results.length, results });
    }
    if (route === 'package') {
      if (!only(body, ['action', 'confirm']) || !['add', 'remove'].includes(body.action) ||
        (body.confirm !== undefined && body.confirm !== true)) {
        bad('a package action is {action: add|remove, confirm?: true}');
      }
      if (body.action === 'remove') confirmed();
      if (arg.length > 128 || !PKG_NAME_RE.test(arg)) throw new OpError(400, 'bad_packages', 'give nixpkgs package names, such as google-cloud-sdk');
      audit('package', { name: arg, action: body.action });
      return job(startPackagesJob(body.action, [arg]));
    }

    // ---- addons
    if (route === 'addons') {
      const addons = readBoxConfigSnapshot(terminals()).addons
        .filter((a) => a && ADDON_NAME_RE.test(a.name))
        .slice(0, 100)
        .map((a) => ({
          name: a.name,
          description: String(a.description || '').slice(0, 500),
          installed: a.installed === true,
          version: a.installed ? cut(a.installedVersion, 120) : null,
          is_agent: a.isAgent === true,
          can_remove: a.canRemove === true,
          can_update: a.canUpdate === true,
          update_available: a.updateAvailable === true,
          restarts_service: a.hasPrepare === true,
        }));
      return ok(200, { addons });
    }
    if (route === 'addon') {
      if (!only(body, ['action']) || !['enable', 'disable'].includes(body.action)) bad('an addon action is {action: enable|disable}');
      if (!ADDON_NAME_RE.test(arg)) throw new AuthError(404, 'unknown_addon', `addon "${arg}" not found`);
      const action = body.action === 'enable' ? 'install' : 'remove';
      audit('addon', { name: arg, action: body.action });
      try {
        return job(startAddonJob(arg, action, { hc: ctx.hc, hub: ctx.hub }));
      } catch (e) {
        if (e instanceof OpError && e.code === 'addon_install_refused') throw new OpError(409, 'addon_enable_refused', e.message);
        throw e;
      }
    }

    // ---- local models
    if (route === 'models') {
      return ok(200, { ...mobileModels(await modelsStatusView()), running_job: runningOf(MODELS_JOB) });
    }
    if (route === 'model.search') {
      const found = await modelsSearch('search', url.searchParams.get('q'));
      const results = (Array.isArray(found.results) ? found.results : [])
        .filter((r) => r && typeof r.repo === 'string' && r.repo && r.repo.length <= 200)
        .slice(0, 50)
        .map((r) => ({
          repo: r.repo,
          ref: cut(r.ref, 600),
          size_bytes: whole(r.size),
          need_mb: whole(r.need_mb),
          fits: typeof r.fits === 'boolean' ? r.fits : null,
          score: whole(r.score),
        }));
      return ok(200, { query: String(url.searchParams.get('q') || '').trim().slice(0, 100), results });
    }
    if (route === 'model.add') {
      if (!only(body, ['ref', 'name'])) bad('add takes {ref, name?}');
      audit('model.add', { ref: typeof body.ref === 'string' ? body.ref.slice(0, 600) : null, name: body.name ?? null });
      return job(await startModelAddJob(body.ref, body.name));
    }
    if (route === 'model.engine') {
      if (!only(body, ['action', 'backend', 'version', 'confirm']) || !['update', 'reset'].includes(body.action) ||
        (body.confirm !== undefined && body.confirm !== true) || (body.version !== undefined && body.action !== 'update')) {
        bad('an engine action is {action: update|reset, backend?, version? (update), confirm: true (reset)}');
      }
      if (body.backend !== undefined && typeof body.backend !== 'string') throw new OpError(400, 'bad_engine_backend', 'backend is llamacpp or basalt');
      if (body.action === 'reset') {
        confirmed();
        audit('model.engine', { action: 'reset', backend: body.backend ?? 'llamacpp' });
        await engineReset(body.backend);
        return ack();
      }
      audit('model.engine', { action: 'update', backend: body.backend ?? 'llamacpp', version: body.version ?? null });
      return job(await startEngineUpdateJob(body.backend, body.version));
    }
    if (route === 'model') {
      if (!only(body, ['action', 'confirm']) || !['load', 'unload', 'default', 'remove'].includes(body.action) ||
        (body.confirm !== undefined && body.confirm !== true)) {
        bad('a model action is {action: load|unload|default|remove, confirm: true (remove)}');
      }
      if (body.action === 'remove') confirmed();
      if (!MODEL_NAME_RE.test(arg)) throw new OpError(404, 'unknown_model', `not a model of the catalogue: ${arg}`);
      const bin = await requireModelsBin();
      const { model } = await catalogueModel(bin, arg);
      audit('model', { id: arg, action: body.action });
      if (body.action === 'remove') return job(await startModelJob(arg, 'remove'));
      if (body.action === 'unload') {
        await modelsUnload();
        return ack();
      }
      if (body.action === 'default' || model.downloaded === true) {
        // the model the box serves (Settings' models.model, swarmbox-models use): loaded at its next use; load of one there already
        await modelsUse({ model: arg });
        return ack();
      }
      // load of one not downloaded yet: the download as the job of the models, then it becomes the model the box serves
      return job(await startModelJob(arg, 'fetch', {
        jobAction: 'load',
        then: async (_bin, progress, lines) => {
          progress('swarmbox-models use\n');
          try {
            await modelsUse({ model: arg });
          } catch (e) {
            return { ok: false, error: e.code || 'model_load_failed', message: e.message };
          }
          return { ok: true, message: lines.slice(-1).join('') || `${arg}: loaded` };
        },
      }));
    }
  } catch (e) {
    if (e instanceof OpError) {
      throw new AuthError(e.status, e.code, e.message, { retryable: e.status >= 500 });
    }
    throw e;
  }
  return false;
}
