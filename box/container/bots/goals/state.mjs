// All that the engine of goals (addons/sysop) says of itself on disk, as bots-v1 tells it. It only reads.
import fs from 'node:fs';
import path from 'node:path';
import { placeOf, start, text, time } from '../../api/words.mjs';
import { alive, pidIn } from './files.mjs';
import { compare, ended, fold, lastRows, sayKey } from './runs.mjs';
import { NOTICE, approvalOf, entryOf, hostError, line, noteOf, previewOf, problemOf, questionOf, routineOf, turnOf, when, word } from './shape.mjs';

const SHOWN_FOR = 12 * 3600;      // seconds a turn stays in its thread
const ROUTINE_SHOWN_FOR = 24 * 3600;
const HISTORY = 40;
const GOAL = /^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$/;
const THREAD = /^[a-z0-9][a-z0-9_-]{0,31}$/;
const KEY = /^[0-9a-f]{16}$/;
const CONNECT = new Set(['starting', 'waiting', 'checking', 'done', 'failed']);
const LOGIN_SHOWN_FOR = 15 * 60;
const WRITING_AT_MOST = 5 * 60;
const items = (o) => (o && Array.isArray(o.items) ? o.items.filter((x) => x && typeof x === 'object') : []);
const short = (v, n = 64) => start(text(v), n);
const nul = (v) => v || null;

/** `run`, `state`: the folders of the engine. */
export function reader({ run, state, home, files, settings, installed, now = Date.now }) {
  const at = (...p) => path.join(state, ...p);
  const ran = (name) => path.join(run, name);
  const place = (p) => (path.isAbsolute(text(p)) ? placeOf(p, { home }) : null);

  /** A person began again: what was asked before this is not in the thread any more. */
  const since = (id) => Number((files.json(id === 'default' ? at('conversation.json') : at('sessions', id, 'conversation.json')) || {}).since) || 0;

  function threads() {
    const out = [{ id: 'default', name: 'default', scope: null, autonomy: null, created_at: null, began_at: when(since('default')), archived: false }];
    for (const x of items(files.json(at('sessions.json')))) {
      const id = text(x.id);
      if (!THREAD.test(id) || out.some((t) => t.id === id)) continue;
      out.push({ id, name: short(x.name, 40) || id, scope: x.scope && x.scope !== 'all' ? short(x.scope, 240) : null, autonomy: x.autonomy ? word(x.autonomy) : null, created_at: when(x.created), began_at: when(since(id)), archived: Boolean(x.archived) });
    }
    return out;
  }

  /** Every goal there is, in the order they were asked. */
  function goals() {
    const out = [];
    for (const id of files.names(at('goals'))) {
      const g = GOAL.test(id) && files.json(at('goals', id, 'state.json'));
      if (g) out.push({ ...g, id, thread: THREAD.test(text(g.session)) ? g.session : 'default' });
    }
    return out.sort((a, b) => (a.created || a.started || 0) - (b.created || b.started || 0) || (a.id < b.id ? -1 : 1));
  }

  function down() {
    if (!installed()) return { code: 'not_installed', message: 'what runs it is not installed' };
    if (files.has(ran('crashloop'))) return { code: 'crashed', message: 'it stopped again and again and is not started any more' };
    return alive(pidIn(run, 'watch.pid')) ? { code: 'restarting', message: 'it is starting again' } : { code: 'stopped', message: 'it is not running' };
  }

  function asksOf(g) {
    const dir = at('goals', g.id);
    const p = files.json(path.join(dir, 'pending_action.json'));
    const q = files.json(path.join(dir, 'pending_question.json'));
    const d = p && p.id && files.json(path.join(dir, 'decision.json')); // answered already: the engine has not read it yet, and it waits for no one else
    return [...(p && p.id && !(d && d.id === p.id) ? [approvalOf(p, g.thread, g.id)] : []), ...(q && q.id && Number(q.deadline) * 1000 > now() ? [questionOf(q, g.thread, g.id)] : [])];
  }

  function turnsOf(thread, mine, { current, asks, routines, seconds }) {
    const from = since(thread.id);
    const { repeated, changed } = compare(mine);
    const shown = mine.filter((g) => g.id === current
      || (seconds - (g.ended || g.started || g.created || seconds) <= SHOWN_FOR && (g.created || g.started || 0) >= from));
    const said = compare(shown).repeated;
    const rows = lastRows(fold(shown, said, (id) => files.has(at('goals', id, 'approvals.jsonl'))), { hostError });
    return rows.map(({ g, folded }) => {
      const own = (name, most) => files.lines(at('goals', g.id, name), most);
      const over = ended(g);
      return turnOf(g, {
        thread: thread.id, now: g.id === current && !over, folded, repeated: said.has(g.id), changed: changed.has(g.id),
        calls: (over ? g.calls || [] : own('calls.jsonl', 40)).filter(Boolean), said: (over ? g.say || [] : own('say.jsonl', 20)).filter(Boolean),
        decisions: own('approvals.jsonl', 40), waits: g.state === 'waiting_approval' || (g.id === current && asks.length > 0), routine: routines.get(text(g.automation)),
      });
    }).filter((t) => t.text || t.command || t.reply || t.problem || t.notes.length || !ended(t));
  }

  function login(status) {
    const l = status && status.login;
    if (!l || typeof l !== 'object') return null;
    const seconds = now() / 1000;
    const saved = files.changed(at('login.json')) / 1000;
    const via = l.via === 'env' ? 'host' : saved && (l.via === 'saved' || saved > (status.updated || 0)) ? 'saved' : 'none'; // a login just made is there before the engine says so
    const s = files.json(ran('connect.json'));
    let attempt = null;
    if (s && s.id) {
      const going = ['starting', 'waiting', 'checking'].includes(s.state);
      const lost = going && s.pid && !alive(Number(s.pid));
      const st = lost || !CONNECT.has(s.state) ? 'failed' : s.state;
      if ((going && !lost) || seconds - (s.updated || 0) < LOGIN_SHOWN_FOR) {
        attempt = { id: short(s.id), state: st, url: /^https:\/\/[^\s"'<>]{1,2048}$/.test(text(s.url)) ? s.url : null, problem: st === 'failed' ? word(s.error, 'failed') : null, changed_at: when(s.updated) };
      }
    }
    return { via, can_connect: Boolean(l.connect), account: typeof l.oauth === 'boolean' ? l.oauth : null, saved_at: via === 'saved' ? when(l.via === 'saved' && l.saved ? l.saved : saved) : null, attempt };
  }

  function repositories(events, on) {
    const seconds = now() / 1000;
    const calls = new Map();
    const tops = new Map();
    for (const e of events) {
      if (e.kind !== 'autocontext' || !KEY.test(text(e.key))) continue;
      if (e.top) tops.set(e.key, e.top);
      if (['started', 'made', 'failed'].includes(e.phase)) calls.set(e.key, e);
    }
    const known = new Map(files.names(at('digests', 'repos')).filter((n) => n.endsWith('.json') && KEY.test(n.slice(0, -5))).map((n) => [n.slice(0, -5), files.json(at('digests', 'repos', n)) || {}]));
    for (const key of calls.keys()) if (!known.has(key)) known.set(key, null); // its first text is being written, or could not be
    const newest = (r) => Math.max(Date.parse(r.written_at) || 0, r.last_call ? Date.parse(r.last_call.at) : 0);
    const repos = [...known].map(([id, x]) => {
      const c = calls.get(id);
      const written = (x && Number(x.at)) || 0;
      const state = !c || c.phase === 'made' ? 'ready' : c.phase === 'started' ? (seconds - c.ts > WRITING_AT_MOST ? 'stuck' : 'writing') : written > c.ts ? 'ready' : 'failed';
      return {
        id, name: text((x && x.repo) || (c && c.repo)) || 'repo', folder: place((x && x.top) || tops.get(id)), commit: short(x && x.base), written_at: when(written), state,
        last_call: c ? { phase: c.phase, at: when(c.ts) || time(0), reason: short(c.reason, 80), error: text(c.error), retry_minutes: Math.floor(Number(c.retry_min)) || null, tab: nul(short(c.tab)), commit: short(c.commit) } : null,
      };
    }).sort((a, b) => newest(b) - newest(a)).slice(0, 12);
    const sessions = files.names(at('digests', 'sessions')).filter((n) => /^[A-Za-z0-9_.:@-]{1,64}\.json$/.test(n)).map((n) => {
      const m = files.json(at('digests', 'sessions', n)) || {};
      return {
        tab: n.slice(0, -5), agent: text(m.agent), folder: place(m.cwd), repository_id: KEY.test(text(m.key)) ? m.key : null, repository: text(m.repo), commit: text(m.commit), given: Boolean(m.context),
        written_commit: text(m.base), written_at: when(m.base_at), changed_files: Math.max(0, Math.floor(Number(m.changes) || 0)),
        outcome: ['waiting', 'failed', 'off', 'skipped'].find((k) => m[k]) || null, reason: m.waiting ? short(m.reason, 80) : '', at: when(m.at),
      };
    });
    return { on, items: repos, sessions };
  }

  function notes() {
    const out = [];
    for (const n of files.names(at('notes'))) {
      if (out.length >= 50 || !/^[a-z0-9][a-z0-9_-]{0,63}\.md$/.test(n)) continue;
      const body = files.text(at('notes', n));
      if (body !== null) out.push(noteOf(n.slice(0, -3), body, files.changed(at('notes', n))));
    }
    return out;
  }

  function summaries() {
    const s = files.json(at('summaries.json'));
    const out = {};
    for (const [tab, x] of Object.entries((s && s.schema === 1 && s.tabs) || {})) {
      if (x && x.text && /Z$/.test(text(x.at))) out[tab] = { text: start(text(x.text), 600), attention: word(x.attention, 'none'), at: x.at, trigger: word(x.trigger), state: word(x.state) };
    }
    return out;
  }

  /** { state, problem, log, threads, turns, asks, blocks, facts, running }: `facts` are for the events, `running` for who watches a turn being written. */
  return function read() {
    const seconds = now() / 1000;
    const status = files.json(ran('status.json'));
    const up = Boolean(status && alive(status.pid) && status.bus !== 'stopped');
    const events = files.lines(at('system_events.jsonl'), 200).filter((e) => e.kind);
    const all = goals();
    const byId = new Map(all.map((g) => [g.id, g]));
    const automations = items(files.json(at('automations.json')));
    const routines = new Map(automations.map((x) => [text(x.id), x]));
    const said = new Map(events.filter((e) => e.kind === 'notify' && e.goal && !e.code).map((e) => [text(e.goal), line(e.text, NOTICE)]));
    const set = settings.read();
    const value = (id) => set.items.find((i) => i.id === id).value;

    const shown = [];
    const running = [];
    const list = threads().map((t) => {
      const mine = all.filter((g) => g.thread === t.id);
      const slot = (up && status.sessions && status.sessions[t.id]) || {};
      const goal = GOAL.test(text(slot.current)) ? byId.get(slot.current) : null;
      const current = goal ? goal.id : null;
      const busy = goal && !ended(goal);
      const asks = busy ? asksOf(goal) : [];
      const turns = turnsOf(t, mine, { current, asks, routines, seconds });
      if (!t.archived) shown.push(...turns);
      if (busy) running.push({ thread: t.id, turn: current, file: at('goals', current, 'events.jsonl') });
      const queue = (Array.isArray(slot.queue) ? slot.queue : []).filter((q) => q && GOAL.test(text(q.id))).map((q) => ({
        turn_id: q.id, source: word(q.source, 'web'), text: text(q.text), queued_at: when(q.queued), run: q.automation_name ? { name: short(q.automation_name, 80), number: Math.floor(Number(q.run)) || 0 } : null,
      }));
      return {
        ...t, state: !up ? 'off' : asks.length || (busy && goal.state === 'waiting_approval') ? 'waiting' : busy ? 'working' : queue.length ? 'queued' : slot.sleeping ? 'sleeping' : 'idle',
        turn_id: current || (turns.length ? turns.at(-1).id : null), asks, queue, preview: previewOf(turns.at(-1)), turns: t.archived ? [] : turns.map((x) => x.id),
      };
    });

    const rank = { active: 0, paused: 1, ended: 2 };
    const asks = list.flatMap((t) => t.asks);
    const busiest = up && ['waiting', 'working', 'queued', 'sleeping', 'idle'].find((s) => (s === 'sleeping' ? list.every((t) => t.state === s) : list.some((t) => t.state === s)));
    return {
      state: busiest || 'off', problem: up ? null : { ...down(), until: null, fields: {} }, log: files.has(at('serve.log')) ? place(at('serve.log')) : null, threads: list, turns: shown, asks, running,
      blocks: {
        routines: automations.filter((x) => /^[a-z0-9][a-z0-9_-]{0,31}$/.test(text(x.id)) && (x.state !== 'ended' || seconds - (x.ended || 0) <= ROUTINE_SHOWN_FOR)).map((x) => routineOf(x, said, sayKey))
          .sort((a, b) => rank[a.state] - rank[b.state] || text(b.ended_at).localeCompare(text(a.ended_at)) || a.id.localeCompare(b.id, 'en', { numeric: true })).slice(0, 30),
        memory: notes(),
        history: events.filter((e) => seconds - (e.ts || 0) <= SHOWN_FOR && !(e.kind === 'autocontext' && e.phase === 'session')).slice(-HISTORY).map((e) => entryOf(e, byId, home)),
        settings: set, login: login(up ? status : null), repositories: up ? repositories(events, value('autocontext')) : null, summaries: summaries(),
      },
      facts: {
        turns: all.map((g) => ({ thread: g.thread, turn: g.id, source: word(g.source, 'web'), request: g.client_id, started: g.started, ended: ended(g) ? g.ended || seconds : null, outcome: g.state, quiet: g.quiet === true, said: g.summary || g.error || '', problem: problemOf(g) })),
        said: events.filter((e) => e.kind === 'notify' && !e.code && text(e.text).trim()).map((e) => ({ id: text(e.id), at: e.ts, text: line(e.text, NOTICE), level: ['warn', 'urgent'].includes(e.level) ? e.level : 'info', turn: byId.get(text(e.goal)) || null })),
        decided: (id) => {
          const d = files.json(at('goals', id, 'decision.json')); // read first: the engine writes the line of the approval, then takes this away
          return [...files.lines(at('goals', id, 'approvals.jsonl'), 40), ...(d && d.id ? [{ approval_id: d.id, outcome: d.decision === 'approve' ? 'allowed' : 'cancelled' }] : [])];
        },
      },
    };
  };
}

/** The folders where something changes when the engine does something. */
export const watched = ({ run, state }, running) => [run, state, ...['goals', 'notes', 'sessions', 'digests/repos', 'digests/sessions'].map((d) => path.join(state, d)), ...running.map((r) => path.dirname(r.file))];

/** One note, and one text about a repository, whole. */
export function texts({ state, files }) {
  const read = (...p) => { try { return fs.readFileSync(path.join(state, ...p), 'utf8'); } catch (_) { return null; } };
  return {
    note: (name) => read('notes', `${name}.md`),
    repository: (folder, name) => { const meta = files.json(path.join(state, 'digests', folder, `${name}.json`)); return meta ? { meta, text: read('digests', folder, `${name}.md`) } : null; },
    top(id) {
      const x = files.json(path.join(state, 'digests', 'repos', `${id}.json`));
      const last = files.lines(path.join(state, 'system_events.jsonl'), 200).filter((e) => e.kind === 'autocontext' && e.key === id && e.top).at(-1);
      const top = (x && x.top) || (last && last.top) || '';
      return path.isAbsolute(top) && fs.existsSync(top) ? top : '';
    },
  };
}
