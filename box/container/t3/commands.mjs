// The commands of the box that T3 Code offers after a /: what the other clients have as buttons. Each is one call or two of the box's API, and its answer in words.
// An agent hears of them only when it is the one that does the work (commit, resolve). Which thread they are written in is not known here (bridge.mjs).
const MERGED_MS = 20000; // the box merges right after the turn that committed: a longer wait is for something else
const LOOK_MS = 300;
const MERGE_MS = 300000;
const LIST = 8;

const many = (n, one, more = `${one}s`) => `${n} ${n === 1 ? one : more}`;
const code = (s) => `\`${String(s).replace(/`/g, "'")}\``;
const some = (list) => list.slice(0, LIST).map(code).join(', ') + (list.length > LIST ? ` and ${list.length - LIST} more` : '');
const human = (n) => { for (const u of ['', 'k', 'M']) { if (n < 1000) return u ? `${n.toFixed(1)}${u}` : String(n); n /= 1000; } return `${n.toFixed(1)}G`; };
const cell = (s) => String(s).replace(/\|/g, '\\|');
const REPOSITORY = 'This session works in the repository itself, not in a worktree';

class Refused extends Error {}
const no = (text) => { throw new Refused(text); };

/** What is in a worktree, and whether it can be merged. */
function inWorktree(s) {
  const lines = [`**${s.branch || 'no branch'}**, made from **${s.base}**: ${many(s.ahead, 'commit')} ahead, ${s.behind} behind.`];
  for (const c of (s.commits || []).slice(0, LIST)) lines.push(`- ${c.subject}`);
  if (s.ahead > LIST) lines.push(`- and ${s.ahead - LIST} more`);
  if (s.waiting) lines.push('', 'Its merge waits for the agent to commit. `/merge cancel` gives it up.');
  else if (s.dirty) lines.push('', `${many(s.uncommitted_count, 'change')} not committed. \`/commit\` asks the agent; \`/merge\` commits and then merges.`);
  const why = s.ahead > 0 && blocked(s);
  if (why) lines.push('', why); else if (s.ahead > 0 && !s.dirty) lines.push('', 'It can be merged: `/merge`.'); else if (!s.ahead && !s.dirty) lines.push('', 'Nothing to merge.');
  return lines.join('\n');
}

/** Why the box would not merge what is committed; '' when it would. */
function blocked(s) {
  if (s.base_missing) return `The branch ${s.base} is not there any more.`;
  if (s.landed_upstream) return `It is in ${s.base_upstream} already: pull ${s.base} instead.`;
  if (s.main_dirty) return `The repository has ${many(s.main_uncommitted_count, 'change')} not committed in ${s.base}: they come first.`;
  if (s.can_merge) return '';
  if (s.merge_block) return s.merge_block.msg || `${s.branch} cannot be merged here.`;
  return `It conflicts with ${s.base} in ${some(s.conflict_files || [])}. \`/resolve\` asks the agent.`;
}

const inRepository = (s) => [
  `**${s.branch || 'no branch'}**, in the repository itself.`, '',
  s.dirty ? `${many(s.uncommitted_count ?? 0, 'change')} not committed. \`/commit\` asks the agent.` : 'Everything is committed.',
].join('\n');

const merged = (d) => `**${d.branch}** is in **${d.into || d.base}**.`;
/** Who checks and sends what was merged. */
function afterwards(a) {
  if (!a) return '';
  const sends = a.push ? ', and sends it when it passes' : '';
  if (a.by === 'agent') return ` The agent of the repository checks it${sends}.`;
  if (a.by === 'box') return ` The box runs ${code(a.cmd)}${sends}.`;
  return ` Nobody checks it${a.push ? ', so it was not sent' : ''}: no agent works in the repository, and it names no command for that.`;
}
/** The end of a merge that waited, as the box tells it. */
export const outcome = ({ type, data }) => (type === 'worktree.merged' ? merged(data) : `**${data.branch}** was not merged into **${data.into}**: ${data.message}.`);

const addresses = (urls) => [...urls.public.slice(0, 1), ...urls.local.slice(0, 1)];

/** A command as { about, takes, run({ side, talk, given }) }. It gives the words of its answer, or { asks, after }: `asks()` sends the agent to work, and
 * `after()` is what is said when that turn is over. `takes`: the words it knows. `anywhere`: also in a thread with no session. */
export const COMMANDS = {
  status: {
    about: 'What this session has to commit and merge',
    async run({ side, talk }) { return talk.row.worktree ? inWorktree(await side.worktree(talk)) : inRepository(await side.repository(talk)); },
  },
  commit: {
    about: 'Ask the agent to commit its work',
    async run({ side, talk }) {
      const s = talk.row.worktree ? await side.worktree(talk) : await side.repository(talk);
      if (!s.dirty) return 'Everything is committed.';
      const session = talk.row.id;
      if (talk.row.worktree) return { asks: () => side.act('worktrees', 'commit', talk.row.worktree.id, { session }) };
      if (s.agent && s.agent.session !== session) no('Another agent works in this repository too, and the box would ask that one. Ask for the commit in your own words.');
      return { asks: () => side.act('repositories', 'commit', talk.folder, {}) };
    },
  },
  sync: {
    about: 'Bring the newest of the base branch into this worktree',
    async run({ side, talk }) {
      const s = await side.worktree(talk);
      if (s.dirty) no(`${many(s.uncommitted_count, 'change')} not committed: \`/commit\` first.`);
      if (!s.behind) return `Nothing new in ${s.base}.`;
      try { await side.act('worktrees', 'sync', talk.row.worktree.id, {}, { ms: MERGE_MS }); } catch (err) {
        if (err.code === 'sync_conflict') no(`${s.base} conflicts with this worktree, which stays as it was. \`/resolve\` asks the agent. ${err.message}`);
        throw err;
      }
      return `${many(s.behind, 'commit')} of ${s.base} came in.`;
    },
  },
  resolve: {
    about: 'Ask the agent to bring the base branch in and resolve the conflicts',
    async run({ side, talk }) {
      const s = await side.worktree(talk);
      if (!s.behind) return `Nothing new in ${s.base}: there is nothing to resolve.`;
      return { asks: () => side.act('worktrees', 'resolve', talk.row.worktree.id, { session: talk.row.id }) };
    },
  },
  merge: {
    about: 'Merge this worktree into its base branch. Also: squash, push, cancel',
    takes: ['squash', 'push', 'cancel'],
    async run({ side, talk, given }) {
      const s = await side.worktree(talk);
      const at = talk.row.worktree.id;
      if (given.includes('cancel')) return (await side.act('worktrees', 'cancel_merge', at, {})).cancelled ? 'It is not merged any more.' : 'No merge waited.';
      if (s.waiting) return 'Its merge waits for the agent to commit already. `/merge cancel` gives it up.';
      const how = { squash: given.includes('squash'), verify: given.includes('push'), push: given.includes('push') };
      if (!s.dirty) {
        if (!s.ahead) return 'Nothing to merge.';
        const why = blocked(s);
        if (why) no(why);
        const r = await side.act('worktrees', 'merge', at, how, { ms: MERGE_MS });
        return merged(r) + afterwards(r.after);
      }
      if (s.main_dirty || s.base_missing) no(blocked(s));
      return {
        asks: () => { talk.merge = null; talk.awaits = true; return side.act('worktrees', 'commit', at, { session: talk.row.id, then: how }); },
        async after() {
          try {
            for (const end = Date.now() + MERGED_MS; Date.now() < end && !talk.merge && !talk.gone;) {
              await new Promise((ok) => { setTimeout(ok, LOOK_MS); });
              if (!talk.merge && talk.rests && (await side.worktree(talk)).dirty) return 'Not everything is committed, so the merge waits for the next turn that does it. `/merge cancel` gives it up.';
            }
            return talk.merge ? outcome(talk.merge) : 'The merge is not done yet: `/status` says how it is.';
          } finally { talk.awaits = false; }
        },
      };
    },
  },
  previews: {
    about: 'The servers of the box, and their addresses',
    anywhere: true,
    async run({ side }) {
      const { previews } = await side.read('previews');
      const shared = previews.filter((p) => p.shared);
      const lines = shared.map((p) => `- **${p.name || p.port}**${p.status === 'down' ? ' (nobody answers)' : ''}: ${addresses(p.urls).join(' or, at home, ')}`);
      const others = previews.filter((p) => !p.shared).map((p) => `- port ${p.port}${p.repository ? `, in ${p.repository.name}` : ''}`);
      return [...(lines.length ? lines : ['Nothing is shared.']), ...(others.length ? ['', 'These run and have no address. Ask the agent or the Sysop to share one:', ...others] : [])].join('\n');
    },
  },
  usage: {
    about: 'The tokens of the last day, and what they would cost',
    anywhere: true,
    async run({ side, talk }) {
      const o = await side.read('usage?since=24h&by=agent', { ms: MERGE_MS });
      if (!o.available) no('This box keeps no count of tokens.');
      const line = (name, r) => `| ${cell(name)} | ${r.sessions} | ${human(r.tokens.input + r.tokens.cache_read + r.tokens.cache_write)} | ${human(r.tokens.output)} | ${typeof r.cost === 'number' ? `$${r.cost.toFixed(2)}` : '-'} |`;
      const own = talk && talk.usage;
      return [
        ...(own ? [`This session: ${human(own.used)} of ${human(own.size)} in its memory${own.cost ? `, $${own.cost.amount.toFixed(2)}` : ''}.`, ''] : []),
        'The last 24 hours:', '', '| Agent | Sessions | In | Out | Cost |', '|---|---|---|---|---|',
        ...o.rows.map((r) => line(((o.agent_info || {})[r.agent] || {}).label || r.agent, r)), line('All', o.total), '', 'The cost is an estimate at list prices, not a bill.',
      ].join('\n');
    },
  },
  studio: {
    about: 'This session in the Web Studio',
    anywhere: true,
    async run({ side, talk }) {
      const { hosts } = await side.read('previews');
      if (talk) await side.act('screens', 'focus', talk.row.id, {});
      const at = [...hosts.map((h) => `https://${h}`), side.studio];
      return `${talk ? 'It is in front in the Web Studio' : 'The Web Studio'}: ${at.slice(0, -1).map((u) => `${u} or, `).join('')}${at.length > 1 ? 'at home, ' : 'at home '}${at.at(-1)}`;
    },
  },
};

const WORDS = /^\/(box-)?([a-z]+)(?:\s+([\s\S]*))?$/;

/** What was written as { name, given, own }, or null when it is no command of the box. `own`: written as /box-NAME, which no agent has. */
export function commandIn(words) {
  const [, own, name, rest = ''] = WORDS.exec(words.trim()) || [];
  return name && Object.hasOwn(COMMANDS, name) ? { name, own: Boolean(own), given: rest.trim().split(/\s+/).filter(Boolean) } : null;
}

/** Runs it: { say } or { asks, after }. `talk`: the session of the thread; null without one. */
export async function runCommand({ name, given }, { side, talk }) {
  const c = COMMANDS[name];
  const takes = c.takes || [];
  try {
    if (given.some((w) => !takes.includes(w))) no(`\`/${name}\` takes ${takes.length ? `only ${takes.join(', ')}` : 'nothing after it'}. To ask the agent for it, write without the /.`);
    if (!talk && !c.anywhere) no('This thread has no session of the box yet: write to the agent first.');
    if (talk && !c.anywhere && !side.owns(talk.key)) no('A bot works in no repository of its own: this is for the thread of an agent.');
    if (talk && !talk.row.worktree && ['sync', 'resolve', 'merge'].includes(name)) no(`${REPOSITORY}: there is nothing to ${name}.`);
    const o = await c.run({ side, talk: talk && side.owns(talk.key) ? talk : null, given });
    return typeof o === 'string' ? { say: o } : o;
  } catch (err) {
    if (err instanceof Refused) return { say: err.message };
    if (err.code === 'not_a_worktree') return { say: 'This worktree was cleaned away. Your next message to the agent makes it again.' };
    return { say: `SwarmBox did not do it: ${err.message}` };
  }
}
