// The long works of the box (contracts/box-v1, "Jobs"): an addon that is installed, a stack that is built. One at a time in each lane, because
// two of a kind write to the same place. A job outlives the page that asked for it, and is known by its name after it ended.
//
// They are on disk: a job that ran when the core fell is told as failed (`interrupted`), and its program is stopped, so that nothing works
// that nobody sees. Every program of the box can be run again after being cut.
import fs from 'node:fs';
import path from 'node:path';
import { readJson, writeJson } from '../api/files.mjs';
import { newId } from '../api/ids.mjs';
import { Refusal, notFound } from '../api/refusal.mjs';
import { time } from '../api/words.mjs';

export const KEEP = 50;
const LINE = 400;
const PENDING = 1 << 16;
const ANSI = /\x1b(?:\[[0-9;?]*[ -/]*[@-~]|\][^\x07\x1b]*(?:\x07|\x1b\\)?|[@-Z\\-_])|[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/g;
const DETAIL = /^(?:[\w.-]+: )?@[a-z]+ (\{.*\})$/;

/** Reads what a program says as it comes: `line(text)` for the last whole line, `detail(o)` for a line `@word {json}` meant for a page. */
export function reader({ line, detail }) {
  let rest = '';
  return (chunk) => {
    rest += chunk;
    const cut = Math.max(rest.lastIndexOf('\n'), rest.lastIndexOf('\r'));
    if (cut >= 0) {
      let last = '';
      for (const l of rest.slice(0, cut).replace(ANSI, '').split(/[\r\n]+/).map((x) => x.trim()).filter(Boolean)) {
        const m = DETAIL.exec(l);
        if (!m) last = l; else try { detail(JSON.parse(m[1])); } catch (_) {}
      }
      if (last) line(last.slice(0, LINE));
      rest = rest.slice(cut + 1);
    }
    if (rest.length > PENDING) rest = rest.slice(-PENDING);
  };
}

/** When a process began, as the kernel counts it: with its number it names one process for good. */
export const bornAt = (pid) => { try { const s = fs.readFileSync(`/proc/${pid}/stat`, 'utf8'); return s.slice(s.lastIndexOf(')') + 2).split(' ')[19]; } catch (_) { return null; } };

/** How long it has run, by the clock of the box: the one of who looks may differ. */
const clocked = (view, now) => Object.defineProperty(view, 'ran_ms', { enumerable: true, configurable: true, get: () => Math.max(0, (view.ended_at ? Date.parse(view.ended_at) : now()) - Date.parse(view.started_at)) });

export class Jobs {
  /** `told(event)`: into the journal of the box. */
  constructor({ dir, told, boxRun = '', now = Date.now, log = () => {} }) {
    Object.assign(this, { file: path.join(dir, 'jobs.json'), told, boxRun, now, log, byId: new Map() });
    const was = readJson(this.file) || {};
    this.another = was.run !== boxRun; // the box itself restarted, not only the core
    for (const j of was.jobs || []) { clocked(j.view, now); this.byId.set(j.view.id, j); }
  }

  /** After a fall: what ran then runs no more. */
  start() {
    for (const j of this.byId.values()) {
      if (j.view.state !== 'running') continue;
      if (this.another && j.outlives) { this.end(j, {}); continue; }
      if (j.pid && j.born && bornAt(j.pid) === j.born) { try { process.kill(j.pid, 'SIGTERM'); } catch (_) {} }
      this.end(j, { problem: { code: 'interrupted', message: 'the box restarted while it ran: start it again' } });
    }
  }

  save() { writeJson(this.file, { run: this.boxRun, jobs: [...this.byId.values()].map(({ view, lane, pid, born, outlives }) => ({ view, lane, pid, born, outlives })) }); }

  end(j, { problem = null, message = '', result = null, stopped = false }) {
    if (this.closed) return;
    Object.assign(j.view, { state: stopped ? 'stopped' : problem ? 'failed' : 'done', stoppable: false, problem: stopped ? null : problem, message, result, ended_at: time(this.now()) });
    j.pid = null;
    const over = [...this.byId.values()].filter((x) => x.view.state !== 'running').sort((a, b) => (a.view.ended_at < b.view.ended_at ? -1 : 1));
    for (const old of over.slice(0, -KEEP)) this.byId.delete(old.view.id);
    this.save();
    this.told({ type: 'job.ended', request_id: j.view.request_id, data: { job: j.view.id, kind: j.view.kind, target: j.view.target, outcome: stopped ? 'stopped' : problem ? 'failed' : 'done' } });
  }

  running(lane) { return [...this.byId.values()].find((j) => j.lane === lane && j.view.state === 'running')?.view || null; }

  /**
   * `work({ said, tell, signal, began })` does it and gives { message, result }, or throws a refusal, whose code and words the job then ends with. `said`
   * takes what the program says, `tell` what a page draws of it; `began(pid)` is told of the program. `id`: the job a request that was cut had begun. `outlives`: it is done when the
   * box comes back.
   */
  begin({ id = newId('job'), lane, kind, target = '', stoppable = false, outlives = false, detail = null, request, work }) {
    if (this.byId.has(id)) return this.byId.get(id).view;
    const busy = this.running(lane);
    if (busy) throw new Refusal('job_busy', `${busy.kind} is running already`, 409, true, { job: busy.id });
    const stop = new AbortController();
    const view = { id, kind, target, state: 'running', stoppable, progress: '', detail, message: '', problem: null, result: null, by: request.author, request_id: request.id, started_at: time(this.now()), ended_at: null };
    clocked(view, this.now);
    const j = { view, lane, stop, outlives, pid: null, born: null };
    this.byId.set(id, j);
    this.save();
    this.told({ type: 'job.started', request_id: request.id, data: { job: id, kind, target } });
    const said = reader({ line: (l) => { view.progress = l; }, detail: (o) => { view.detail = o; } });
    const began = (pid) => { Object.assign(j, { pid, born: bornAt(pid) }); this.save(); };
    j.over = Promise.resolve().then(() => work({ said, tell: (o) => { view.detail = o; }, signal: stop.signal, began })).then(
      (o) => this.end(j, { ...o, stopped: stop.signal.aborted }),
      (err) => {
        if (!(err instanceof Refusal)) this.log(`${kind}: ${err.stack || err}`);
        this.end(j, { stopped: stop.signal.aborted, message: err.message, problem: { code: err instanceof Refusal ? err.code : 'internal', message: err.message } });
      },
    );
    return view;
  }

  get(id) { const j = this.byId.get(id); if (!j) throw notFound('job'); return j.view; }
  /** What runs first, then the newest. */
  list() { return [...this.byId.values()].map((j) => j.view).sort((a, b) => (b.state === 'running') - (a.state === 'running') || (a.started_at < b.started_at ? 1 : -1)); }

  /** The core goes down: no program is left without who follows it, and the next start tells what ran as interrupted. What restarts the box goes on. */
  close() {
    this.closed = true;
    for (const j of this.byId.values()) if (j.view.state === 'running' && j.pid && !j.outlives) { try { process.kill(j.pid, 'SIGTERM'); } catch (_) {} }
  }

  /** Asks its program to stop; it ends as `stopped` once the program is gone. */
  stop(id) {
    const view = this.get(id);
    if (view.state !== 'running') return view;
    if (!view.stoppable) throw new Refusal('unsupported', 'this job cannot be stopped: it would leave its work by half', 409);
    this.byId.get(id).stop.abort();
    return view;
  }
}
