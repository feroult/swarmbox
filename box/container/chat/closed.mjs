// A closed agent (docs/chat-mode.md): one that a service of the box talks to, which reaches the MCP servers of its profile and nothing else. Its own words
// (the adapter's `closed`) take away what it could do by itself; what is here is the same for every agent: a folder of its own for its home, an environment
// that is built and not inherited, and a start that shuts its writes in (swarmbox_enclose.py) or does not happen.
import { execFile } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ENCLOSE = [path.join(HERE, '..', '..', '..', 'scripts'), '/usr/local/lib/swarmbox'].map((d) => path.join(d, 'swarmbox_enclose.py')).find((f) => fs.existsSync(f));
// what a program needs to run; none of the box's other secrets
const BASE = ['PATH', 'LANG', 'LANGUAGE', 'LC_ALL', 'LC_CTYPE', 'LC_MESSAGES', 'TZ', 'http_proxy', 'https_proxy', 'no_proxy', 'all_proxy',
  'HTTP_PROXY', 'HTTPS_PROXY', 'NO_PROXY', 'ALL_PROXY', 'SSL_CERT_FILE', 'SSL_CERT_DIR', 'NODE_EXTRA_CA_CERTS', 'REQUESTS_CA_BUNDLE'];
const INSTALL_MS = 900000;

const run = (cmd, args, env, timeout) => new Promise((resolve, reject) => {
  execFile(cmd, args, { env, timeout, maxBuffer: 1 << 22 }, (err, out, stderr) => (err ? reject(new Error(String(stderr || err.message).trim().split('\n').pop())) : resolve(out)));
});
const isProgram = (f) => { try { fs.accessSync(f, fs.constants.X_OK); return fs.statSync(f).isFile(); } catch (_) { return false; } };

/** The program itself. The command of an addon is a shim that installs at its first use and takes a lock: shut in, it could do neither. */
async function programOf(agent, env) {
  const found = path.isAbsolute(agent.cmd) ? agent.cmd : (env.PATH || '/usr/bin:/bin').split(':').map((d) => path.join(d, agent.cmd)).find(isProgram);
  if (!found) throw new Error(`${agent.cmd} was not found: install the addon ${agent.addon || agent.id}`);
  if (!/^swarmbox-shim(\.sh)?$/.test(path.basename(fs.realpathSync(found)))) return found;
  const where = async () => (await run('swarmbox-addon', ['where', agent.addon, agent.cmd], env, 30000)).trim().split('\n').pop();
  let real = await where().catch(() => '');
  if (!isProgram(real)) {
    await run('swarmbox-addon', ['install', agent.addon], env, INSTALL_MS);
    real = await where();
  }
  return real;
}

/** Its folder, inside that of the conversation: its home, where it works, and what is thrown away. */
export function homeOf(dir) {
  const root = path.join(dir, 'home');
  const home = { root, config: path.join(root, 'config'), work: path.join(root, 'work'), tmp: path.join(root, 'tmp') };
  for (const d of Object.values(home)) fs.mkdirSync(d, { recursive: true, mode: 0o700 });
  return home;
}

/** What the holder starts. It throws when any part of the profile cannot be had: then nothing starts. */
export async function closedLaunch(agent, adapter, S, resume, { env, dir }) {
  const { profile } = S.meta;
  if (!adapter.closed) throw new Error(`${agent.id} cannot be closed`);
  if (!ENCLOSE) throw new Error('swarmbox_enclose.py is not in this box');
  const home = homeOf(dir);
  const program = await programOf(agent, env);
  const clean = { LANG: 'C.UTF-8' };
  const secrets = (agent.secrets && agent.secrets.env) || [];
  for (const k of [...BASE, ...secrets]) if (env[k]) clean[k] = env[k];
  for (const k of Object.keys(env)) if (k.startsWith('SWARMBOX_TEST_')) clean[k] = env[k];
  Object.assign(clean, profile.env, { HOME: home.root, TMPDIR: home.tmp, PATH: `${path.dirname(program)}:${clean.PATH || '/usr/bin:/bin'}` });
  const write = (name, text) => {
    const file = path.join(home.root, name);
    fs.mkdirSync(path.dirname(file), { recursive: true, mode: 0o700 });
    fs.writeFileSync(`${file}.new`, text, { mode: 0o600 });
    fs.renameSync(`${file}.new`, file);
    return file;
  };
  // with no key, a copy of the person's own sign-in, for an agent that says where it is
  if (agent.brain_sign_in && !secrets.some((k) => clean[k])) {
    try { write(agent.brain_sign_in, fs.readFileSync(path.join(env.HOME || '/', agent.brain_sign_in), 'utf8')); } catch (_) { /* not signed in: the agent says so */ }
  }
  const own = adapter.closed(S, { profile, home, write, env: clean }, resume);
  const writes = profile.disk === 'open' ? ['--open'] : [home.root, '/dev', ...(env.SWARMBOX_TEST_ENCLOSE_DIRS || '').split(':').filter(Boolean)];
  return { cmd: '/usr/bin/python3', args: ['-I', ENCLOSE, ...writes, '--', program, ...own.args], env: { ...clean, ...own.env }, clean: true };
}
