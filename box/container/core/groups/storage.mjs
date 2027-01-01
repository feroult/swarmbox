// How full the disk of the box is, and freeing it (docs/storage.md).
import { seen } from './git.mjs';
import { refuse } from './programs.mjs';

const TARGETS = ['containers', 'nix', 'worktrees', 'caches', 'agents', 'safe'];

export default (box) => ({
  read: () => box.state('swarmbox-disk', ['status', '--json'], 'storage_status_failed'),
  actions: {
    clean(target) {
      if (!TARGETS.includes(target)) refuse(400, 'bad_storage_target', `one of: ${TARGETS.join(', ')}`);
      return { target, work: box.work('swarmbox-disk', ['clean', target], { code: 'storage_clean_failed', env: seen(box) }) };
    },
  },
});
