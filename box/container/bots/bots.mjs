// The bots of the box: what bots-v1 can ask, done with the engine each definition names (docs/bots.md). It knows no bot by name.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { readJson, writeJson } from '../api/files.mjs';
import { Journal } from '../api/journal.mjs';
import { Once } from '../api/once.mjs';
import { badRequest, notFound, unsupported } from '../api/refusal.mjs';
import { Requests } from '../api/requests.mjs';
import { Facts } from './facts.mjs';
import { createGoals } from './goals/goals.mjs';
import { View } from './view.mjs';

const VERSION = '1.0';
const HERE = path.dirname(fileURLToPath(import.meta.url));
const ENGINES = { goals: createGoals };
const BLOCKS = ['routines', 'memory', 'history', 'settings', 'login', 'repositories', 'summaries'];

/** Every folder of `dir` with a bot.json is a bot. */
export function definitionsIn(dir, log = () => {}) {
  const out = [];
  for (const d of fs.readdirSync(dir).sort()) {
    const def = readJson(path.join(dir, d, 'bot.json'));
    if (!def) continue;
    if (/^[a-z][a-z0-9-]{0,31}$/.test(def.id || '') && def.name && ENGINES[def.engine] && Array.isArray(def.blocks) && !out.some((b) => b.id === def.id)) out.push(def);
    else log(`${path.join(dir, d)}: not a definition of a bot`);
  }
  return out;
}

export const stateRootOf = (env) => env.SB_STATE_DIR || path.join((env.XDG_STATE_HOME || '').startsWith('/') ? env.XDG_STATE_HOME : path.join(env.HOME || '/', '.local', 'state'), 'swarmbox');

export function createBots({
  env = process.env, stateRoot = stateRootOf(env), runDir = env.SB_RUN_DIR || '/tmp/swarmbox', definitions = null, now = Date.now, log = () => {}, crash = () => {}, journal: limits, lookMs,
} = {}) {
  const stateDir = path.join(stateRoot, 'bots');
  fs.mkdirSync(stateDir, { recursive: true, mode: 0o700 });
  const journal = new Journal(stateDir, limits);
  const requests = new Requests(stateDir);
  const once = new Once(requests, { now, crash });
  const mainFile = path.join(stateDir, 'main.json');
  const bots = new Map();

  for (const def of definitions || definitionsIn(HERE, log)) {
    const engine = ENGINES[def.engine]({ definition: def, env, stateDir: stateRoot, runDir, now, log, lookMs });
    bots.set(def.id, { def, engine, view: new View(def.id), facts: new Facts({ bot: def.id, journal, now }) });
  }

  const cardOf = ({ def, engine: { now: s } }) => ({
    id: def.id, name: def.name, about: def.about || '', blocks: def.blocks, installed: !(s.problem && s.problem.code === 'not_installed'), state: s.state, problem: s.problem, asks: s.asks.length,
    main: mainBot() === def.id, log: s.log,
  });

  function changed(b) {
    const s = b.engine.now;
    const card = cardOf(b);
    b.facts.tell({ card, asks: s.asks, facts: s.facts });
    b.view.set([
      ['bot', b.def.id, card], ...s.threads.map((t) => ['thread', t.id, t]), ...s.turns.map((t) => ['turn', t.id, t]), ...BLOCKS.filter((k) => b.def.blocks.includes(k)).map((k) => [k, 'all', s.blocks[k]]),
    ]);
  }

  const need = (id) => { const b = bots.get(id); if (!b) throw notFound('bot'); return b; };
  const has = (b, block) => { if (!b.def.blocks.includes(block)) throw unsupported(`${b.def.id} has no ${block}`); return b; };

  /** Who takes what is said when no conversation is open: what a person chose, or the one whose definition says `main`, or the first there is. */
  function mainBot() {
    const chosen = readJson(mainFile);
    if (chosen && (chosen.main_bot === null || bots.has(chosen.main_bot))) return chosen.main_bot;
    const all = [...bots.values()].map((b) => b.def);
    return (all.find((d) => d.main === true) || all[0] || { id: null }).id;
  }

  /** Who writes what an agent reads first: the main bot when it does, or the first one that does. */
  const writer = () => { const all = [...bots.values()].filter((b) => b.def.blocks.includes('repositories')); return all.find((b) => b.def.id === mainBot()) || all[0]; };
  /** What it says, or that there is nothing: an agent starts all the same when the bot is away, or does not write now. */
  async function contextOf(how) {
    const b = writer();
    try { if (b) return { by: b.def.name, ...await how(b.engine.contexts) }; } catch (err) { if (!['unavailable', 'off'].includes(err.code)) throw err; }
    return { state: 'none', by: null, file: null, repository: '', reason: null };
  }

  return {
    journal, bots,
    contexts: {
      ask: (body) => contextOf((c) => c.ask(body)),
      now: (commit) => contextOf((c) => c.now(commit)),
      began: (body) => once.do(body.request, ['context-began', { ...body, request: null }], () => null, async () => {
        await contextOf((c) => c.began(body));
        return { thread_id: null, turn_id: null, cursor: null };
      }),
    },
    hello: () => ({
      api: 'bots-v1', version: VERSION, draft: true, main_bot: mainBot(), bots: [...bots.values()].map(cardOf),
      journal: { head: journal.cursor(), oldest: journal.cursor(journal.oldest) }, now: new Date(now()).toISOString(),
    }),
    view: (id) => need(id).view.whole(),
    /** What each has to do, now and at a time (power.mjs). */
    needs: () => [...bots.values()].map(({ engine: { now: s } }) => ({ turns: s.turns, routines: s.blocks.routines || [] })),
    follow: (id) => need(id).view,
    live: (id) => need(id).engine.live,
    note: (id, name) => has(need(id), 'memory').engine.note(name),
    repositoryText: (id, q) => has(need(id), 'repositories').engine.repositoryText(q),
    repositoryCheck: (id, place) => has(need(id), 'repositories').engine.repositoryCheck(place),

    setMain: (body) => once.do(body.request, ['main', body.main_bot], () => null, async () => {
      if (body.main_bot !== null && !bots.has(body.main_bot)) throw badRequest(`no bot ${body.main_bot}`);
      writeJson(mainFile, { main_bot: body.main_bot });
      for (const b of bots.values()) changed(b);
      return { thread_id: null, turn_id: null, cursor: null };
    }),
    /** Every request that changes something of a bot comes by here. `block`: what it must have. */
    change(id, block, name, what, body) {
      const b = has(need(id), block);
      return once.do(body.request, [name, id, what, { ...body, request: null }], () => null, async (kept, again) => {
        const o = await b.engine.do(name, what, body, { again, at: kept.at });
        crash('done');
        return { thread_id: o.thread || null, turn_id: o.turn || null, cursor: b.view.cursor() };
      });
    },

    start() { for (const b of bots.values()) b.engine.start(() => changed(b)); },
    stop() { for (const b of bots.values()) b.engine.stop(); journal.close(); },
  };
}
