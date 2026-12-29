// What the box's own Podman holds, and freeing it (docs/nested-podman.md). Nothing that runs or is in use is ever removed.
import { jsonOf, lastLines } from '../../api/run.mjs';
import { refuse } from './programs.mjs';

const BIN = 'swarmbox-podman';
const PRUNE = ['stopped', 'dangling', 'unused', 'volumes', 'all'];
const KINDS = ['image', 'container', 'volume'];
const NAME = /^[A-Za-z0-9][A-Za-z0-9_.:/@+-]{0,254}$/; // never an option
const MODES = ['on-demand', 'always'];

export default (box) => {
  /** The service that answers `podman -c <box>` on the host: { mode, running, supervised }, or null. */
  async function service() {
    const o = jsonOf(await box.run(BIN, ['api', '--json']));
    return o && MODES.includes(o.mode) ? o : null;
  }
  return {
    async read() {
      const o = await box.state(BIN, ['status', '--json'], 'containers_status_failed');
      return o.available ? { ...o, api: await service() } : o;
    },
    actions: {
      prune(what) {
        if (!PRUNE.includes(what)) refuse(400, 'bad_prune', `one of: ${PRUNE.join(', ')}`);
        return { target: what, work: box.work(BIN, ['prune', what], { code: 'containers_prune_failed' }) };
      },
      remove(kind, { names }) {
        if (!KINDS.includes(kind) || !Array.isArray(names) || !names.length || names.length > 50 || !names.every((n) => typeof n === 'string' && NAME.test(n))) {
          refuse(400, 'bad_remove', 'give a kind (image, container or volume) and up to 50 names');
        }
        return { target: `${kind}:${names.join(',')}`, work: box.work(BIN, ['rm', kind, ...names], { code: 'containers_remove_failed' }) };
      },
      async service(mode) {
        if (!MODES.includes(mode)) refuse(400, 'bad_api_mode', `one of: ${MODES.join(', ')}`);
        const r = await box.run(BIN, ['api', mode]);
        if (!r.ok) refuse(502, 'containers_api_failed', lastLines(r) || 'the mode was not changed');
        return { api: (await service()) || { mode, running: false, supervised: false } };
      },
    },
  };
};
