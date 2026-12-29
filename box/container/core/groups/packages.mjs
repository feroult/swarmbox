// The packages of the whole box, from nixpkgs (docs/stacks.md). They share the Nix store with the stacks, so their jobs share a lane.
import { jsonOf, lastLines } from '../../api/run.mjs';
import { refuse } from './programs.mjs';
import { BIN, LANE } from './stacks.mjs';

const NAME = /^[A-Za-z_][A-Za-z0-9_+-]*(\.[A-Za-z_][A-Za-z0-9_+-]*)*$/; // google-cloud-sdk, python3Packages.requests
const WORD = /^[A-Za-z0-9._+-]{1,60}$/;

export default (box) => {
  const change = (action, { least = 0, most = 20 } = {}) => (_, { packages = [] }) => {
    if (!Array.isArray(packages) || packages.length < least || packages.length > most || !packages.every((n) => typeof n === 'string' && NAME.test(n))) {
      refuse(400, 'bad_packages', 'give the names of nixpkgs packages, such as google-cloud-sdk');
    }
    return { lane: LANE, target: packages.join(' '), work: box.work(BIN, ['global', action, ...packages], { code: `packages_${action}_failed` }) };
  };
  return {
    read: () => box.state(BIN, ['global', 'list', '--json'], 'packages_list_failed'),
    views: {
      /** The first search downloads the index. */
      async search(q) {
        const words = (q.get('q') || '').split(/\s+/).map((w) => w.replace(/^-+/, '')).filter(Boolean);
        if (!words.length || words.length > 8 || !words.every((w) => WORD.test(w))) refuse(400, 'bad_search', 'search with letters, digits and . _ + -');
        const r = await box.run(BIN, ['global', 'search', '--json', '--limit', '12', ...words], { ms: 180000 });
        return jsonOf(r) || refuse(502, 'packages_search_failed', lastLines(r) || 'the search failed');
      },
    },
    actions: { add: change('add', { least: 1 }), remove: change('remove', { least: 1 }), update: change('update'), refresh: change('refresh', { most: 0 }) },
  };
};
