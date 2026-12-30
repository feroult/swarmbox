// The addons of the box (docs/addons.md): which there are, what is installed, and installing, updating and removing one. Removing takes the
// install only, never the settings of what it installed.
//
// What is installed is what swarmbox-addon wrote down last (`.swarmbox-env`), read here: a page asks often.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { readJson } from '../../api/files.mjs';
import { lastLines, run } from '../../api/run.mjs';
import { refuse } from './programs.mjs';

const BIN = 'swarmbox-addon';
export const INSTALL_MS = 90 * 60000; // it may download several gigabytes

const xdg = (env, name, fallback) => path.join(env[name] && env[name].startsWith('/') ? env[name] : path.join(env.HOME || '/', fallback), 'swarmbox');
const there = (...p) => fs.existsSync(path.join(...p));
const subdirs = (dir) => { try { return fs.readdirSync(dir, { withFileTypes: true }).filter((e) => e.isDirectory()).map((e) => e.name); } catch (_) { return []; } };

const levelsOf = (env) => [['image', env.SWARMBOX_IMAGE_ADDONS_DIR || '/usr/local/lib/swarmbox/addons'], ['user', path.join(xdg(env, 'XDG_CONFIG_HOME', '.config'), 'addons')]];
/** Where the addons keep their Python packages. */
export const addonDirs = (env) => levelsOf(env).flatMap(([, dir]) => subdirs(dir).map((name) => path.join(dir, name, 'lib'))).filter((d) => there(d));

/**
 * The addons of the image with a page of their own (`page.json` in their folder): { addon, port, name, program, door, connects }. `program` is the box's: it gives a link and
 * starts it again. `connects`: it also turns on the way of its maker to reach it from another machine. `door`: what the page itself is asked to know whether it lets a browser in ({ path, field }), or null.
 */
export function pagesOf(env) {
  const [, dir] = levelsOf(env)[0];
  return subdirs(dir).sort().flatMap((addon) => {
    const o = readJson(path.join(dir, addon, 'page.json'));
    return o ? [{ addon, port: Number(env[o.port_variable]) || o.port, name: o.name, program: o.program, door: o.door || null, connects: o.connects === true }] : [];
  });
}

/** The addons the start of the box still brings: Map name -> queued | installing | failed. */
export function waiting(env) {
  const rec = readJson(path.join(env.SB_RUN_DIR || '/tmp/swarmbox', 'addons.json'));
  const list = rec && Array.isArray(rec.addons) ? rec.addons : [];
  return new Map(list.filter((a) => a && ['queued', 'installing', 'failed'].includes(a.state)).map((a) => [a.name, a.state]));
}

function manifest(file) {
  let text;
  try { text = fs.readFileSync(file, 'utf8'); } catch (_) { return null; }
  const o = {};
  for (const l of text.split('\n')) {
    const m = /^\s*([A-Z_]+)\s*=\s*(.*?)\s*$/.exec(l);
    if (m) o[m[1]] = m[2].replace(/^(["'])(.*)\1$/, '$2');
  }
  return o.NAME ? o : null;
}

/** Where a complete install is: { version, command } or null. One that updates itself lives in the home folder, without a `current`. */
function installed(dir, a, home) {
  const first = a.commands[0];
  if (a.update === 'self') return there(dir, a.name, 'self', '.swarmbox-env') ? { version: a.wants || 'latest', command: first ? path.join(home, '.local', 'bin', first) : '' } : null;
  if (!there(dir, a.name, 'current', '.swarmbox-env')) return null;
  let version = '';
  try { version = path.basename(fs.readlinkSync(path.join(dir, a.name, 'current'))); } catch (_) {}
  return { version, command: first ? path.join(dir, a.name, 'current', 'bin', first) : '' };
}

/** The version an install that follows the newest one says it is, asked again only when its file changed. It runs with a home folder of its own. */
const said = new Map();
async function versionOf(command, env) {
  let key;
  try { const real = fs.realpathSync(command); const s = fs.statSync(real); key = `${real} ${s.mtimeMs} ${s.size}`; } catch (_) { return ''; }
  const had = said.get(command);
  if (had && had.key === key) return had.version;
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), 'swarmbox-version-'));
  try {
    const r = await run(command, ['--version'], { env: { ...env, HOME: scratch }, cwd: scratch, ms: 5000 });
    const version = (r.ok && /\d+\.\d+(?:\.\d+)*(?:[-+][0-9A-Za-z.]+)?/.exec(r.out)?.[0]) || '';
    said.set(command, { key, version });
    return version;
  } finally { fs.rmSync(scratch, { recursive: true, force: true }); }
}

export async function addonsOf(env) {
  const home = env.HOME || '/';
  const baked = env.SWARMBOX_TEST_IMAGE_STATE || '/opt/swarmbox/addons';
  const levels = levelsOf(env);
  const found = new Map(); // the user's wins over the image's of the same name
  for (const [level, dir] of levels) {
    for (const name of subdirs(dir)) {
      const o = manifest(path.join(dir, name, 'addon.conf'));
      if (o) found.set(o.NAME, { name: o.NAME, level, dir: path.join(dir, name), description: o.DESCRIPTION || '', wants: o.VERSION || '', update: o.UPDATE === 'self' ? 'self' : (o.VERSION || 'latest') === 'latest' ? 'latest' : 'image', commands: (o.COMMANDS || '').split(/\s+/).filter(Boolean) });
    }
  }
  const coming = waiting(env);
  return Promise.all([...found.values()].sort((a, b) => a.name.localeCompare(b.name)).map(async ({ dir, wants, ...a }) => {
    const [location, at] = [['workspace', path.join(xdg(env, 'XDG_DATA_HOME', '.local/share'), 'addons'), home], ['image', baked, path.join(baked, a.name, 'home')]]
      .map(([where, state, h]) => [where, installed(state, { ...a, wants }, h)]).find(([, got]) => got) || [null, null];
    const follows = Boolean(at) && at.version === 'latest';
    const behind = Boolean(at) && a.update !== 'self' && !follows && Boolean(wants) && at.version !== wants;
    return {
      ...a, agent: there(dir, 'agent', 'agent.conf'), prepares: there(dir, 'prepare.sh'),
      installed: Boolean(at), location, version: at ? (follows && at.command && await versionOf(at.command, env)) || at.version : null, follows_newest: follows,
      image_version: wants || null, update_available: behind, can_update: Boolean(at) && a.update !== 'self' && (follows || behind), can_remove: location === 'workspace',
      // a new version comes without anybody asking: by its own updater, or the box brings it at its start and once a day
      updates_itself: a.update === 'self' || (a.update === 'latest' && there(dir, 'newest.sh') && env.SWARMBOX_ADDONS_AUTO_UPDATE !== '0'),
      coming: at ? null : coming.get(a.name) || null,
    };
  }));
}

/** Those of `pagesOf` whose addon is installed. */
export async function installedPages(env) {
  const pages = pagesOf(env);
  if (!pages.length) return [];
  const there = new Set((await addonsOf(env)).filter((a) => a.installed).map((a) => a.name));
  return pages.filter((p) => there.has(p.addon));
}

export default (box) => {
  const read = async () => ({ addons: await addonsOf(box.env) });
  const lane = 'addons';
  const change = (action, allowed, argsOf) => async (target) => {
    const a = (await read()).addons.find((x) => x.name === target) || refuse(404, 'unknown_addon', `no addon ${target}`);
    if (!allowed(a)) refuse(409, `addon_${action}_refused`, `${a.name} cannot be ${action}d here`);
    return {
      lane: `addons.${a.name}`, target: a.name,
      work: box.work(BIN, argsOf(a), {
        code: `addon_${action}_failed`, ms: INSTALL_MS, lines: 6,
        async then(_, last) { if (action !== 'remove') await box.run(BIN, ['prepare'], { ms: 60000 }); return { message: last }; },
      }),
    };
  };
  const text = (r) => [r.out, r.err].filter(Boolean).join('\n').replace(/^swarmbox-addon(?: [a-z]+)?: /gm, '');
  return {
    read,
    views: {
      /** What is installed and whether it is whole, or the addons written in a folder: in the words of the program. */
      async check(q) {
        const folder = q.get('folder');
        const r = await box.run(BIN, folder ? ['validate', folder] : ['doctor'], { ms: 60000 });
        if (r.code === 127 || r.code === 64) refuse(r.code === 64 ? 400 : 503, r.code === 64 ? 'bad_request' : 'unavailable', lastLines(r));
        return { ok: r.ok, text: text(r) };
      },
    },
    actions: {
      async use(target, { version }) {
        const r = await box.run(BIN, ['use', target, String(version || '')], { ms: 60000 });
        if (!r.ok) refuse(r.code === 64 ? 400 : 409, r.code === 64 ? 'bad_request' : 'addon_use_failed', lastLines(r));
        return { message: lastLines(r, 1) };
      },
      /** The skeleton of a new addon: in the person's own folder of addons, or in the one given. */
      async create(target, { folder }) {
        const r = await box.run(BIN, ['new', target, ...(folder ? ['--dir', folder] : [])]);
        if (!r.ok) refuse(r.code === 64 ? 400 : 409, r.code === 64 ? 'bad_request' : 'addon_create_failed', lastLines(r));
        return { text: text(r) };
      },
      repair: () => ({ lane, work: box.work(BIN, ['doctor', '--fix'], { code: 'addon_repair_failed', ms: INSTALL_MS, lines: 6 }) }),
      install: change('install', () => true, (a) => ['install', a.name]),
      // one that follows the newest is installed again; a pinned one goes to the version the image names, with its data kept
      update: change('update', (a) => a.can_update, (a) => ['install', a.name, ...(a.update === 'image' ? [] : ['--force'])]),
      remove: change('remove', (a) => a.can_remove, (a) => ['remove', a.name]),
    },
  };
};
