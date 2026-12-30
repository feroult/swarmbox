// T3 Code on the box (docs/t3.md): whether it is there, the address it is opened at, a link that lets a device in, and starting it again. The Studio, the
// command line and the gateway all ask here, so they all give the same address.
import { health } from './previews.mjs';
import { jsonOf, lastLines } from '../../api/run.mjs';
import { refuse } from './programs.mjs';

const ADDON = 't3';
const NAME = 't3'; // of its preview
const TTL_MIN = 15;

export const portOf = (env) => Number(env.SWARMBOX_T3_PORT) || 3773;

export default (box) => {
  const port = portOf(box.env);
  const addon = async () => (await box.read('addons')).addons.find((a) => a.name === ADDON) || null;
  const mustBe = async () => { if (!(await addon())?.installed) refuse(409, 't3_not_installed', 'T3 Code is not installed: swarmbox addon install t3'); };
  const addressOf = () => { try { return box.previews.views.address(new URLSearchParams({ port })).urls; } catch (_) { return null; } };
  /** Its preview, by its name when no other server has it. */
  const share = async () => {
    const as = (args) => box.previews.actions.share(String(port), args);
    if (addressOf()) return;
    try { await as({ name: NAME }); } catch (err) { if (!['name_taken', 'bad_name'].includes(err.code)) throw err; await as({}); }
    box.changed('previews');
  };
  const read = async () => {
    const a = await addon();
    const installed = Boolean(a?.installed);
    const up = installed && (await health(port)).status === 'up';
    return { state: up ? 'up' : installed ? 'starting' : 'absent', installed, version: a?.version || null, port, urls: installed ? addressOf() : null };
  };
  return {
    read,
    actions: {
      /** Gives T3 its address: the bridge asks for it at each start, and a page after somebody stopped sharing it. */
      async share() { await mustBe(); await share(); return { urls: addressOf() }; },
      /** A link that lets one device in: a password. */
      async pair() {
        await mustBe();
        await share();
        const urls = addressOf();
        const url = [...urls.public, ...urls.local][0];
        const r = await box.run('swarmbox-t3', ['link', url.replace(/\/$/, ''), `${TTL_MIN}m`], { ms: 60000 });
        const link = r.ok && jsonOf(r)?.pairUrl;
        if (!link) refuse(503, 'unavailable', `T3 Code did not answer: ${lastLines(r, 1) || 'it gave no link'}`);
        return { link, url, minutes: TTL_MIN };
      },
      async restart() {
        await mustBe();
        const r = await box.run('swarmbox-t3', ['restart'], { ms: 20000 });
        if (!r.ok) refuse(503, 'unavailable', lastLines(r, 1) || 'T3 Code did not start again');
        return { message: 'T3 Code is starting again' };
      },
    },
  };
};
