// The programs each project brings (docs/stacks-design.md): what is installed, and trusting, building and upgrading one project's.
import fs from 'node:fs';
import path from 'node:path';
import { jsonOf, lastLines } from '../../api/run.mjs';
import { refuse } from './programs.mjs';

export const BIN = 'swarmbox-stack';
export const LANE = 'stacks'; // one at a time for the whole box: they share the Nix store, and a first build is heavy
const REVIEW = ['.envrc', 'devenv.nix', 'devenv.yaml', 'devenv.local.nix'];
const REVIEW_MAX = 64 << 10;
const under = (p, dir) => p === dir || p.startsWith(`${dir}/`);

/** The start of a file as text, or null. */
function head(file) {
  try {
    const { size } = fs.statSync(file);
    const fd = fs.openSync(file, 'r');
    try {
      const buf = Buffer.alloc(Math.min(size, REVIEW_MAX));
      fs.readSync(fd, buf, 0, buf.length, 0);
      return { name: path.basename(file), text: buf.toString('utf8'), truncated: size > REVIEW_MAX };
    } finally { fs.closeSync(fd); }
  } catch (_) { return null; }
}

export default (box) => {
  async function read() {
    const { orphans, folders } = await box.repos.checkouts();
    const o = await box.state(BIN, ['status', '--json', ...folders], 'stack_status_failed');
    if (!o.available) return o;
    const live = box.liveFolders();
    for (const p of o.projects ||= []) {
      const top = p.part && p.path.endsWith(`/${p.part}`) ? p.path.slice(0, -(p.part.length + 1)) : p.path;
      p.agent_active = live.some((dir) => under(dir, top)); // what is done there shows in that agent's git
      // in a folder that is no worktree any more: it is to be removed, not trusted. Git knows nothing of it, so its place names it
      p.orphan = orphans.find((dir) => under(p.path, dir)) || null;
      if (p.orphan && !p.repo) Object.assign(p, { repo: path.basename(path.dirname(p.orphan)), worktree: path.basename(p.orphan), part: path.relative(p.orphan, p.path) || null });
    }
    return o;
  }
  const project = async (want) => ((await read()).projects || []).find((p) => p.path === want) || refuse(404, 'unknown_project', `not a known project: ${want}`);
  const whole = (action) => () => ({ lane: LANE, work: box.work(BIN, [action], { code: `stack_${action}_failed` }) });
  const one = (action) => async (target) => {
    const p = await project(target);
    if (p.orphan) refuse(409, 'orphan_project', `${p.orphan} is no worktree any more: remove the folder instead`);
    return { lane: LANE, target: p.path, work: box.work(BIN, [action, p.path], { code: `stack_${action}_failed` }) };
  };
  const FOLDER = /^\//;
  /** Any folder of the box, also one that is no project yet. */
  const folderOf = (target) => (FOLDER.test(target) && fs.statSync(target, { throwIfNoEntry: false })?.isDirectory() ? target : refuse(400, 'bad_request', `not a folder: ${target}`));
  const packages = (action) => (target, { packages: names, build }) => {
    if (!Array.isArray(names) || !names.length || !names.every((n) => typeof n === 'string' && /^[\w.+-]{1,200}$/.test(n) && !n.startsWith('-'))) refuse(400, 'bad_request', 'packages is a list of names of nixpkgs');
    return { lane: LANE, target: folderOf(target), work: box.work(BIN, [action, ...names, ...(build === false ? ['--no-build'] : [])], { cwd: target, code: `stack_${action}_failed` }) };
  };
  return {
    read,
    views: {
      async info(q) { const { project: at, available, ...o } = await box.state(BIN, ['info', folderOf(q.get('folder') || ''), '--json'], 'stack_info_failed'); return available ? { path: at, ...o } : { path: q.get('folder'), available }; },
      async recipes() {
        const r = await box.run(BIN, ['recipes']);
        return { recipes: r.out.split('\n').filter(Boolean).map((l) => { const [name, ...about] = l.trim().split(/\s+/); return { name, about: about.join(' ') }; }) };
      },
      check: () => box.state(BIN, ['doctor', '--json'], 'stack_check_failed'),
      /** To trust a project is to run its code: what it declares, to be read before. */
      async review(q) {
        const p = await project(q.get('project') || '');
        return { project: p, files: REVIEW.map((name) => head(path.join(p.path, name))).filter(Boolean) };
      },
    },
    actions: {
      setup: whole('setup'), gc: whole('gc'),
      init: (target, { recipe }) => {
        if (recipe && !/^[a-z0-9][a-z0-9-]{0,39}$/.test(recipe)) refuse(400, 'bad_request', 'no such recipe');
        return { lane: LANE, target: folderOf(target), work: box.work(BIN, ['init', recipe || 'empty', target], { code: 'stack_init_failed' }) };
      },
      add_packages: packages('add'), remove_packages: packages('remove'),
      trust: one('trust'), untrust: one('untrust'), build: one('build'), upgrade: one('upgrade'),
      async remove_orphan(target) {
        if (!(await box.repos.checkouts()).orphans.includes(target)) refuse(404, 'not_an_orphan', `not an orphan folder: ${target}`);
        const r = await box.run('swarmbox-worktree', ['remove-orphan', target], { ms: 120000 });
        const o = jsonOf(r) || {};
        if (!r.ok) refuse(500, o.err || 'remove_orphan_failed', o.msg || lastLines(r));
        return o;
      },
    },
  };
};
