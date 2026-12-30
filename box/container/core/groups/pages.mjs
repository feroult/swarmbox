// The addons that have a page of their own (docs/addons.md, "A page of its own"): whether each is up, the address it is opened at, a link that lets a device in,
// starting it again, and the way of its maker to reach it from another machine. The Studio, the command line and the gateway all ask here, so they all give the same address.
import { jsonOf, lastLines } from '../../api/run.mjs';
import { pagesOf } from './addons.mjs';
import { health } from './previews.mjs';
import { refuse } from './programs.mjs';

const LINK_MIN = 15;

export default (box) => {
  const addressOf = ({ port }) => { try { return box.previews.views.address(new URLSearchParams({ port })).urls; } catch (_) { return null; } };
  const addons = async () => new Map((await box.read('addons')).addons.map((a) => [a.name, a]));
  const pageOf = async (name) => {
    const p = pagesOf(box.env).find((x) => x.addon === name) || refuse(404, 'unknown_page', `no addon ${name} with a page`);
    if (!(await addons()).get(name)?.installed) refuse(409, 'page_not_installed', `${name} is not installed: swarmbox addon install ${name}`);
    return p;
  };
  /** Its preview, by its name when no other server has it. */
  const share = async (p) => {
    if (addressOf(p)) return;
    try { await box.previews.sharePage(p.port, p.name); } catch (err) { if (!['name_taken', 'bad_name'].includes(err.code)) throw err; await box.previews.sharePage(p.port); }
    box.changed('previews');
  };
  /** `connect start|status|off` of its program, one at a time for each: the state it tells, as the contract has it. */
  const turns = new Map();
  async function connect(name, word) {
    const p = await pageOf(name);
    if (!p.connects) refuse(409, 'page_does_not_connect', `${name} has no way of its own to be reached from another machine`);
    const turn = (turns.get(name) || Promise.resolve()).then(() => box.run(p.program, ['connect', word], { ms: 60000 }));
    turns.set(name, turn);
    const r = await turn;
    const o = r.ok && jsonOf(r);
    if (!o) refuse(503, 'unavailable', `${name}: ${lastLines(r, 1) || 'it did not say how its connection is'}`);
    return { addon: name, state: o.state, sign_in: o.sign_in, account: o.account, message: o.message };
  }
  return {
    async read() {
      const there = await addons();
      return {
        pages: await Promise.all(pagesOf(box.env).map(async (p) => {
          const a = there.get(p.addon);
          const installed = Boolean(a?.installed);
          const up = installed && (await health(p.port)).status === 'up';
          return { addon: p.addon, state: up ? 'up' : installed ? 'starting' : 'absent', installed, version: a?.version || null, port: p.port, urls: installed ? addressOf(p) : null, connects: p.connects };
        })),
      };
    },
    views: {
      connect: (q) => connect(q.get('addon') || '', 'status'),
    },
    actions: {
      /** Begins it, or gives how far one that is under way is: the person says yes at the address of the view `connect`. */
      connect: (target) => connect(target, 'start'),
      /** Turns it off, or gives up one under way. */
      disconnect: (target) => connect(target, 'off'),
      /** Gives it its address: the service of the addon asks for it at each start, and a client of a page that has none. */
      async share(target) { const p = await pageOf(target); await share(p); return { urls: addressOf(p) }; },
      /** A link that lets one device in: a password. */
      async pair(target) {
        const p = await pageOf(target);
        await share(p);
        const urls = addressOf(p);
        const url = [...urls.public, ...urls.local][0];
        const r = await box.run(p.program, ['link', url.replace(/\/$/, ''), `${LINK_MIN}m`], { ms: 60000 });
        const link = r.ok && jsonOf(r)?.link;
        if (!link) refuse(503, 'unavailable', `${target} gave no link: ${lastLines(r, 1) || 'it said nothing'}`);
        return { link, url, minutes: LINK_MIN };
      },
      async restart(target) {
        const p = await pageOf(target);
        const r = await box.run(p.program, ['restart'], { ms: 20000 });
        if (!r.ok) refuse(503, 'unavailable', lastLines(r, 1) || `${target} did not start again`);
        return { message: `${target} is starting again` };
      },
    },
  };
};
