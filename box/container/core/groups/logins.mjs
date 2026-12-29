// The login of each agent (docs/addons.md): who is in, and signing in and out. A code or a key goes to the program on its standard input, and is
// never given back.
import { jsonOf, lastLines } from '../../api/run.mjs';
import { line, refuse } from './programs.mjs';
import { waiting } from './addons.mjs';

const BIN = 'swarmbox-agent-auth';
const AGENT = /^[a-z0-9][a-z0-9_-]*$/;

export default (box) => {
  async function read() {
    const r = await box.run(BIN, ['status']);
    const o = r.ok ? jsonOf(r) : null;
    if (!o || !Array.isArray(o.agents)) refuse(503, 'agent_auth_unavailable', lastLines(r) || 'the logins cannot be read');
    // one that is still being installed says so, rather than not being there
    const coming = waiting(box.env);
    for (const a of o.agents) if (!a.installed && coming.has(a.addon)) a.install = coming.get(a.addon);
    return o;
  }
  const to = (args, stdin = null, { refused = null, quiet = false } = {}) => async (agent, given) => {
    if (!AGENT.test(agent)) refuse(400, 'bad_agent', 'no such agent');
    const input = stdin && stdin(given);
    const r = await box.run(BIN, args(agent, given), { stdin: input === null ? null : `${input}\n` });
    if (!r.ok && !quiet) { if (refused) refuse(409, ...refused); refuse(409, 'connect_failed', lastLines(r).slice(0, 300)); }
    return read();
  };
  const secret = (v, max, code, message) => line(v, max) || refuse(400, code, message);
  return {
    read,
    actions: {
      start: to((a) => ['start', a]),
      cancel: to((a) => ['cancel', a], null, { quiet: true }),
      disconnect: to((a) => ['disconnect', a], null, { quiet: true }),
      code: to((a) => ['code', a], ({ code }) => secret(code, 512, 'bad_code', 'that is not a code'), { refused: ['connect_not_waiting', 'it does not wait for a code'] }),
      api_key: to((a, { variable }) => {
        if (variable && !/^[A-Z_][A-Z0-9_]{0,63}$/.test(variable)) refuse(400, 'bad_env', 'not the name of a variable');
        return ['apikey', a, ...(variable ? [variable] : [])];
      }, ({ key }) => secret(key, 4096, 'bad_key', 'that is not a key')),
      endpoint: to((a, { url, model }) => {
        if (!/^https?:\/\/[^\s\u0000-\u001f\u007f]+$/.test(line(url, 2048))) refuse(400, 'invalid_url', 'not the address of a server');
        if (!line(model, 256)) refuse(400, 'bad_model_name', 'not the name of a model');
        return ['custom', a, url.trim(), model.trim()];
      }, ({ key }) => (key ? secret(key, 4096, 'bad_key', 'that is not a key') : '')),
    },
  };
};
