// What a client wants to find again on every device, one JSON for each kind of client. The box does not read it.
import fs from 'node:fs';
import path from 'node:path';
import { readJson, writeJson } from '../../api/files.mjs';
import { badRequest } from '../../api/refusal.mjs';
import { refuse } from './programs.mjs';

const MOST = 256 << 10;
const CLIENTS = 50;

export default ({ stateDir }) => {
  const dir = path.join(stateDir, 'clients');
  const named = (v) => (/^[a-z0-9][a-z0-9-]{0,39}$/.test(v || '') ? v : (() => { throw badRequest('client is a short word: a-z, 0-9 and -'); })());
  const kept = (client) => { const o = readJson(path.join(dir, `${client}.json`)); return { client, revision: o ? o.revision : 0, value: o ? o.value : null }; };
  const all = () => { try { return fs.readdirSync(dir).filter((f) => f.endsWith('.json')).map((f) => f.slice(0, -5)).sort(); } catch (_) { return []; } };
  return {
    read: () => ({ clients: all() }),
    views: { kept: (q) => kept(named(q.get('client'))) },
    actions: {
      keep(target, { revision, value }, { again }) {
        const client = named(target);
        if (value === undefined || Buffer.byteLength(JSON.stringify(value)) > MOST) throw badRequest('value is a JSON of 256 KB at most');
        const was = kept(client);
        if (again && was.revision === revision + 1 && JSON.stringify(was.value) === JSON.stringify(value)) return was;
        if (revision !== was.revision) refuse(409, 'changed_meanwhile', 'another device wrote it meanwhile: read it again');
        if (!was.revision && all().length >= CLIENTS) throw badRequest(`${CLIENTS} clients are the most`);
        fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
        writeJson(path.join(dir, `${client}.json`), { revision: revision + 1, value });
        return kept(client);
      },
    },
  };
};
