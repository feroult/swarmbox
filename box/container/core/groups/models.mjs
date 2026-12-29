// The models that run in the box (docs/local-models.md): the catalogue, the engines, what is loaded and how each model is run. One job at a time.
import path from 'node:path';
import { jsonOf, lastLines } from '../../api/run.mjs';
import { INSTALL_MS } from './addons.mjs';
import { line, refuse } from './programs.mjs';

const NAME = /^[a-z0-9][a-z0-9._-]{0,40}$/;
const REPOSITORY = /^[A-Za-z0-9][A-Za-z0-9._-]{0,95}\/[A-Za-z0-9][A-Za-z0-9._-]{0,95}$/;
const ENGINES = ['llamacpp', 'basalt'];
const TAG = /^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$/;
const CHOICES = ['model', 'device', 'context', 'idle', 'vision'];
const PARAMETERS = ['context', 'n_cpu_moe', 'ubatch', 'kv', 'mtp'];

export default (box) => {
  /** The program of the addon where it is installed, or null: its name on the PATH would install it. */
  async function program() {
    const r = await box.run('swarmbox-addon', ['where', 'local-models', 'swarmbox-models'], { ms: 10000 });
    return r.ok && path.isAbsolute(r.out) ? r.out : null;
  }
  const needed = async () => (await program()) || refuse(409, 'models_not_installed', 'the addon local-models is not installed');
  async function status(bin) {
    const r = await box.run(bin, ['status', '--json'], { ms: 20000 });
    const o = r.ok ? jsonOf(r) : null;
    return o ? { available: true, ...o } : refuse(502, 'models_status_failed', lastLines(r) || 'the models do not answer');
  }
  const engine = (v) => (!v ? ENGINES[0] : ENGINES.includes(v) ? v : refuse(400, 'bad_engine_backend', `one of: ${ENGINES.join(', ')}`));
  const job = (bin, args, code, target, more = {}) => ({ target, stoppable: Boolean(more.stoppable), work: box.work(bin, args, { code, ms: INSTALL_MS, lines: 1, ...more }) });
  /** Does it and gives the state after. */
  async function done(args, status_, code, ms = 30000) {
    const bin = await needed();
    const r = await box.run(bin, args, { ms });
    if (!r.ok) refuse(/unknown model/.test(r.err) ? 404 : status_, /unknown model/.test(r.err) ? 'unknown_model' : code, lastLines(r, 1) || 'it was not done');
    return { bin, said: jsonOf(r) };
  }
  const one = (action, more) => async (name) => {
    const bin = await needed();
    const now = await status(bin);
    if (!NAME.test(name) || !(now.models || []).some((m) => m.name === name)) refuse(404, 'unknown_model', `not a model of the catalogue: ${name}`);
    if (action === 'remove' && now.model === name) refuse(409, 'model_in_use', `${name} is the model in use`);
    return job(bin, action === 'tune' ? ['tune', name, '--progress-json'] : [action, name], `model_${action}_failed`, name, more);
  };
  const look = (verb, field, good) => async (q) => {
    const asked = (q.get(field) || '').trim();
    if (!good(asked)) refuse(400, 'bad_model_search', verb === 'search' ? 'give what to search for' : 'give a repository as OWNER/NAME');
    const bin = await needed();
    const r = await box.run(bin, [verb, '--json', '--', asked], { ms: 45000 });
    return (r.ok && jsonOf(r)) || refuse(502, 'model_search_failed', lastLines(r, 1) || 'Hugging Face cannot be reached');
  };
  return {
    async read() { const bin = await program(); return bin ? status(bin) : { available: false }; },
    views: { search: look('search', 'q', (s) => s && s.length <= 100), files: look('files', 'repository', (s) => REPOSITORY.test(s)) },
    actions: {
      /** One .gguf of Hugging Face into the catalogue: pinned to its commit, checked, then downloaded. */
      async add(reference, { name = '' }) {
        if (!reference || reference.length > 600 || /\s/.test(reference)) refuse(400, 'bad_model_ref', 'give the address of one .gguf file of Hugging Face');
        if (name && !NAME.test(name)) refuse(400, 'bad_model_name', `not a name: ${name}`);
        return job(await needed(), ['add', ...(name ? ['--name', name] : []), '--', reference], 'model_add_failed', name);
      },
      fetch: one('fetch'), remove: one('remove'), tune: one('tune', { stoppable: true }),
      async engine_update(target, { version = '' }) {
        const backend = engine(target);
        if (version && !TAG.test(version)) refuse(400, 'bad_engine_version', `not a release: ${version}`);
        return job(await needed(), ['engine', 'update', '--backend', backend, '--progress-json', ...(version ? ['--version', version] : [])], 'engine_update_failed', backend, { stoppable: true });
      },
      async engine_reset(target) { return status((await done(['engine', 'reset', '--backend', engine(target)], 500, 'engine_reset_failed')).bin); },
      async unload() { return status((await done(['stop'], 500, 'model_unload_failed', 15000)).bin); },
      /** What the box runs from now on: the loaded model leaves, and the agents that use it are prepared again. null: as the host says. */
      async use(_, given) {
        const args = [];
        for (const k of CHOICES) {
          if (given[k] === undefined) continue;
          const v = given[k] === null ? 'host' : String(given[k]);
          if (!NAME.test(v)) refuse(400, 'bad_model_params', `not a value of ${k}: ${line(v, 80)}`);
          args.push(`--${k}`, v);
        }
        if (!args.length) refuse(400, 'bad_model_params', 'nothing to change');
        const { bin } = await done(['use', ...args], 400, 'bad_model_params');
        await box.run('swarmbox-addon', ['prepare'], { ms: 60000 });
        return status(bin);
      },
      /** GPU memory that every plan leaves free. */
      async headroom(_, { mb = null }) {
        if (mb !== null && !(Number.isInteger(mb) && mb >= 0 && mb < 100000)) refuse(400, 'bad_model_params', 'a number of MB, or null for the box to choose');
        return (await done(['params', '--headroom', mb === null ? 'auto' : String(mb)], 400, 'bad_model_params', 20000)).said;
      },
      /** How one model is loaded the next time; null: automatic. */
      async parameters(name, given) {
        if (!NAME.test(name)) refuse(404, 'unknown_model', 'not a model of the catalogue');
        const sets = Object.entries(given).flatMap(([k, v]) => {
          const value = v === null ? 'auto' : String(v);
          if (!PARAMETERS.includes(k) || !/^[a-z0-9_]{1,10}$/.test(value)) refuse(400, 'bad_model_params', `not a parameter: ${line(k, 40)}`);
          return ['--set', `${k}=${value}`];
        });
        if (!sets.length) refuse(400, 'bad_model_params', 'nothing to change');
        return (await done(['params', name, ...sets], 400, 'bad_model_params', 20000)).said;
      },
      async parameters_reset(name) {
        if (!NAME.test(name)) refuse(404, 'unknown_model', 'not a model of the catalogue');
        return (await done(['params', name, '--reset'], 400, 'bad_model_params', 20000)).said;
      },
    },
  };
};
