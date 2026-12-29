// What every group of the administration works with.
import { Refusal } from '../../api/refusal.mjs';
import { jsonOf, lastLines, run } from '../../api/run.mjs';

export const refuse = (status, code, message, fields) => { throw new Refusal(code, message, status, false, fields); };
/** One line of text without control characters, at most `max`; '' when it is not. */
export const line = (v, max) => { const s = typeof v === 'string' ? v.trim() : ''; return s.length <= max && !/[\u0000-\u001f\u007f]/.test(s) ? s : ''; };

const LONG = 60 * 60000;

/** What a group does its work with: the programs of the box, and what else of the box it has to know. */
export function hands({ env, ...more }) {
  const call = (bin, args, options) => run(bin, args, { env, ...options });
  return {
    env,
    ...more,
    run: call,
    /** A program that prints one JSON: { available: false } on a box without it, or the refusal `code`. */
    async state(bin, args, code, options) {
      const r = await call(bin, args, { ms: 60000, keep: 8 << 20, ...options });
      if (r.code === 127) return { available: false };
      const o = jsonOf(r);
      if (!o) throw new Refusal(code, lastLines(r) || `${bin} ${args[0]} gave no JSON`, 502, true);
      return { available: true, ...o };
    },
    /** A program as the work of a job: its last lines are what the job says in the end. */
    work: (bin, args, { code, ms = LONG, lines = 3, then = null, ...options }) => async (job) => {
      const r = await call(bin, args, { ms, ...options, ...job });
      if (!r.ok) throw new Refusal(code, lastLines(plain(r), lines) || `${bin} ${args[0]} failed`, 502);
      const last = lastLines(plain(r), 1);
      return then ? then(r, last) : { message: last };
    },
  };
}
/** Without the lines that are for a page (jobs.mjs, `detail`). */
const plain = (r) => ({ ...r, err: r.err.split('\n').filter((l) => !/^(?:[\w.-]+: )?@[a-z]+ \{/.test(l)).join('\n') });
