// May the box sleep, who keeps it awake, and what is to happen at a time (docs/power.md). The rules are in power.mjs.
import { machineOf } from '../machine.mjs';
import { Power } from '../power.mjs';

const seconds = (v) => (v === null || v === undefined || v === '' ? null : Number(v));

export default (box) => {
  const { env, people } = box;
  const power = new Power({
    env, dir: box.stateDir, run: box.boxRun, machine: box.machine || machineOf({ proc: env.SWARMBOX_POWER_PROC_DIR, pts: env.SWARMBOX_POWER_PTS_DIR }), agents: people.list, known: people.seen,
    works: () => box.jobs().filter((j) => j.state === 'running').map((j) => `${j.kind.replace('.', ': ')}${j.target ? ` ${j.target}` : ''}`),
    say: (session, text, request) => people.say(session, text, request, 'at its time'), told: box.told, changed: () => box.changed('power'), now: box.now, log: box.log, ...box.power,
  });
  const ask = (kind) => (target, args, { request }) => power[kind](target || null, args, request);
  return {
    read: () => power.state(),
    views: {
      host: (q) => power.host('state', q.get('mode') || 'balanced', seconds(q.get('min_sleep_s'))),
      log: () => ({ answers: power.answers }),
    },
    actions: {
      hold: ask('hold'), wake: ask('wake'), wait: ask('waitOn'),
      release: (target) => power.release(target),
      agent: (target, args) => power.hears(target, args),
      prepare: (_, { mode, min_sleep_s: s }) => power.host('prepare', mode || 'balanced', seconds(s)),
      abort: () => power.ack('abort'),
      resumed: () => power.ack('resumed'),
    },
    here: (client, m) => power.presence(client, m),
    start() { power.start(); return () => power.stop(); },
  };
};
