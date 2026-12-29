// The MCP servers every agent of the box gets (docs/mcp.md). A secret goes to the program on its standard input, and is never given back.
import { jsonOf, lastLines } from '../../api/run.mjs';
import { line, refuse } from './programs.mjs';
import { search } from './mcp-registry.mjs';

const BIN = 'swarmbox-mcp';
const NAME = /^[a-z0-9][a-z0-9_-]{0,47}$/;
const KEY = /^[A-Za-z_][A-Za-z0-9_]{0,63}$/;
const CHANGE_MS = 200000; // every agent is prepared again
const TRY_MS = 60000;
const object = (v) => Boolean(v && typeof v === 'object' && !Array.isArray(v));

export default (box) => {
  function failed(r) {
    const o = jsonOf(r);
    if (o && o.ok === false) refuse(o.error === 'not_found' ? 404 : r.code === 2 ? 400 : 409, o.error === 'bad_url' ? 'mcp_bad_url' : o.error || 'mcp_failed', o.message || 'it was not done');
    if (r.code === 124) refuse(504, 'mcp_timeout', 'the MCP servers did not answer in time');
    refuse(502, 'mcp_unavailable', lastLines(r, 1).slice(0, 300) || 'the MCP servers do not answer');
  }
  async function call(args, { stdin = null, ms = CHANGE_MS } = {}) {
    const r = await box.run(BIN, [...args, '--json'], { stdin, ms });
    const o = r.ok ? jsonOf(r) : null;
    return o || failed(r);
  }
  const named = (f) => (name, given) => { if (!NAME.test(name)) refuse(400, 'bad_name', 'a name is lowercase letters, digits, - and _ (at most 48)'); return f(name, given); };
  const plain = (verb, options) => named((name) => call([verb, name], options));
  const spec = ({ config, secrets, replace }) => JSON.stringify({ ...(object(config) ? { config } : {}), ...(object(secrets) ? { secrets } : {}), ...(replace ? { replace: true } : {}) });
  return {
    read: () => call(['list'], { ms: 30000 }),
    views: {
      /** The public registry of MCP servers. */
      async registry(q) {
        const words = line(q.get('q'), 100);
        if (words.length < 2) refuse(400, 'mcp_bad_query', 'search with 2 to 100 characters');
        try { return { query: words, ...await search(words, box.env.SWARMBOX_MCP_REGISTRY_URL) }; } catch (err) { return refuse(502, 'mcp_registry_unavailable', err.message); }
      },
      /** Whether the box reaches a server, and how it signs in there. */
      probe(q) {
        const url = line(q.get('url'), 2048);
        if (!/^https?:\/\/[^\s/?#]+\S*$/.test(url)) refuse(400, 'mcp_bad_url', 'give an http:// or https:// address');
        return call(['probe', `--url=${url}`], { ms: TRY_MS }); // a value that begins with a dash stays a value
      },
    },
    actions: {
      add: named((name, given) => { if (!object(given.config)) refuse(400, 'bad_config', 'no config'); return call(['add', name], { stdin: spec(given) }); }),
      edit: named((name, given) => call(['edit', name], { stdin: spec({ ...given, replace: false }) })),
      enable: plain('enable'), disable: plain('disable'), remove: plain('remove'), logout: plain('logout'),
      secret: named((name, { key, value }) => {
        if (typeof key !== 'string' || !KEY.test(key)) refuse(400, 'bad_secret', 'not the name of a secret');
        if (value === null) return call(['secret', name, key, '--unset'], { stdin: '' });
        return call(['secret', name, key], { stdin: `${line(value, 16384) || refuse(400, 'bad_secret', 'the value must be one line of text')}\n` });
      }),
      /** A test that ran is an answer, whether the server passed or not. */
      test: named(async (name) => { const r = await box.run(BIN, ['test', name, '--json'], { ms: TRY_MS + 5000 }); const o = jsonOf(r); return o && Array.isArray(o.tools) ? o : failed(r); }),
      /** Where a person signs in; the server sends them back to `return_to`, whose page asks for `login_finish`. */
      login: named((name, { return_to: to }) => {
        if (!/^https?:\/\/[^\s?#]+$/.test(line(to, 2048))) refuse(400, 'bad_origin', 'give the address to come back to');
        return call(['login', name, '--redirect-uri', to], { ms: TRY_MS });
      }),
      login_finish(_, { state, code = '', issuer = '', error = '', error_description: why = '' }) {
        if (!/^[A-Za-z0-9_-]{8,128}$/.test(state || '')) refuse(400, 'bad_state', 'this answer carries no authorization that the box started');
        const args = [`--state=${state}`, ...(line(error, 4096) ? [`--error=${line(error, 4096)}`, ...(line(why, 4096) ? [`--error-description=${line(why, 4096)}`] : [])]
          : [`--code=${line(code, 4096)}`, ...(line(issuer, 4096) ? [`--iss=${line(issuer, 4096)}`] : [])])];
        return call(['login-finish', ...args]);
      },
    },
  };
};
