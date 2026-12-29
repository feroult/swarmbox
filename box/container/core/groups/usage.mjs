// What the agents used (docs/usage.md): tokens and their estimated cost, from a ledger that keeps what an agent later deletes.
import { jsonOf, lastLines } from '../../api/run.mjs';
import { refuse } from './programs.mjs';

const BIN = 'swarmbox-usage';
const FIRST_MS = 60000;
const EVERY_MS = 60 * 60000;
const LONGEST = 32 << 20; // all time, hour by hour, grows by some kilobytes a day
const SPANS = ['24h', '7d', '30d'];
const MOMENT = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:Z|[+-]\d{2}:\d{2})$/;
const BY = ['worktree', 'agent', 'model', 'session'];

export default (box) => ({
  /** `since`: a span or a moment with its offset; `by`: what a row is; `days`: compared with that many days before; `folder`: only that one. */
  async read(q) {
    const [since, by, days, folder] = [q.get('since') || '', q.get('by') || 'worktree', q.get('days') || '', q.get('folder') || ''];
    if ((since && !SPANS.includes(since) && !(MOMENT.test(since) && Number.isFinite(Date.parse(since)))) || !BY.includes(by) || (days && (!since || !/^[1-9]\d{0,2}$/.test(days)))
        || folder.length > 4096 || /[\0\n]/.test(folder) || folder.startsWith('-')) {
      refuse(400, 'bad_usage_query', `since is ${SPANS.join(', ')} or a moment with its offset; days, 1 to 999, with a since; by is one of: ${BY.join(', ')}`);
    }
    const r = await box.run(BIN, ['--json', '--timeline', '--timeline-by', 'agent', '--by', by, ...(since ? ['--since', since] : []), ...(days ? ['--compare-days', days] : []), ...(folder ? ['--worktree', folder] : [])], { ms: 60000, keep: LONGEST });
    if (r.code === 127) return { available: false };
    const o = jsonOf(r) || refuse(502, 'usage_failed', r.cut ? 'the report is too long to read' : lastLines(r) || 'the report cannot be read');
    return { available: true, ...o };
  },
  actions: {},
  /** What is new goes into the ledger while nobody looks: some agents delete their history after a month. */
  start() {
    const take = () => { box.run(BIN, ['--ingest'], { ms: 10 * 60000 }).catch(() => {}); };
    const timers = [setTimeout(take, FIRST_MS), setInterval(take, EVERY_MS)];
    for (const t of timers) t.unref();
    return () => { clearTimeout(timers[0]); clearInterval(timers[1]); };
  },
});
