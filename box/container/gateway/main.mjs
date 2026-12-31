#!/usr/bin/env node
// swarmbox-gateway as a service of the box (docs/gateway.md): the only one with a port. It answers there, and on a socket for the programs of the box.
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { Client } from '../api/client.mjs';
import { readJson, writeJson } from '../api/files.mjs';
import { checker } from '../api/schema.mjs';
import { createServer } from '../api/server.mjs';
import { serve } from '../api/service.mjs';
import { createApi } from './api.mjs';
import { createBlocks, socketsOf } from './blocks.mjs';
import { Devices } from './devices.mjs';
import { createConnect, serveConnect } from './connect.mjs';
import { createDoor } from './door.mjs';
import { EVENTS, EXPO, Notices } from './notices.mjs';
import { createPreviewProxy } from './previews.mjs';
import { createPreviewRoutes } from './routes.mjs';
import { createStudio } from './studio.mjs';

const { env } = process;
const run = env.SB_RUN_DIR || '/tmp/swarmbox';
const state = env.SB_STATE_DIR || path.join(env.HOME, '.local', 'state', 'swarmbox');
const dir = path.join(state, 'gateway');
const port = Number(env.SWARMBOX_TEST_WEB_PORT) || 7681 /* inside the box, whatever the host calls it */;
const iface = env.SWARMBOX_TEST_WEB_IFACE || '0.0.0.0';
const pages = env.SWARMBOX_WEB === '0' ? null : env.SWARMBOX_TEST_STUDIO || '/usr/local/share/swarmbox/studio';
const TRAFFIC_EVERY_MS = 10000;

await serve({
  name: 'gateway',
  sock: path.join(run, 'gateway', 'gateway.sock'),
  make({ log }) {
    const boxFile = path.join(dir, 'box.json');
    let box = readJson(boxFile); // known before the core answers, so a device can be told from another while the box starts
    const sockets = socketsOf(run);
    const blocks = createBlocks({ sockets });
    const devices = new Devices({ dir, box: () => box, log });
    const core = new Client({ socketPath: sockets.box, name: 'gateway' });
    const bots = new Client({ socketPath: sockets.bots, name: 'gateway' });
    const notices = new Notices({ dir, devices, box: () => box, here: async () => (await core.get('/v1/power')).state.here, url: env.SWARMBOX_TEST_NOTICES_URL || EXPO, log,
      ...(env.SWARMBOX_TEST_NOTICES_MS ? { graceMs: Number(env.SWARMBOX_TEST_NOTICES_MS), lookMs: Number(env.SWARMBOX_TEST_NOTICES_MS) } : {}) });
    const api = createApi({ dir, devices, blocks, notices, box: () => box });
    const check = checker(path.join(path.dirname(fileURLToPath(import.meta.url)), 'contract'));
    const routes = createPreviewRoutes({ read: async () => (await core.get('/v1/previews/routes')).state });
    const previews = createPreviewProxy({ routes, reservedPorts: [7681, port, Number(env.SWARMBOX_WEB_PORT) || 7681],
      link: async (addon) => (await core.ask('/v1/pages/actions', { action: 'pair', target: addon, args: {} })).result.link });
    let visitedAt = 0;
    const visited = () => {
      if (Date.now() - visitedAt < TRAFFIC_EVERY_MS) return;
      visitedAt = Date.now();
      core.say({ op: 'here', id: 'preview', what: 'preview', state: 'foreground', quiet: false });
    };
    const door = createDoor({ blocks, devices, api, check, previews, studio: createStudio({ dir: pages }), visited, log });
    const connect = createConnect({ door, log });
    let outside = null;
    const server = createServer({ answer: ({ method, parts, body }) => api({ method, parts, body, by: { as: 'owner', device: null } }), check, log });

    const learn = async () => {
      const { box: now } = await core.get('/v1');
      if (box && box.id === now.id && box.name === now.name) return;
      box = { id: now.id, name: now.name };
      writeJson(boxFile, box);
    };
    /** What is there now, after events were missed. */
    const look = {
      async box() {
        const keys = new Set();
        for (let page = null; ;) {
          const o = await core.get(`/v1/sessions${page ? `?page=${encodeURIComponent(page)}` : ''}`);
          for (const s of o.sessions) { notices.session(s); keys.add(`session ${s.id}`); }
          page = o.next;
          if (!page) break;
        }
        notices.only('session ', keys);
      },
      async bots() {
        const keys = new Set();
        for (const b of (await bots.get('/v1')).bots) {
          for (const t of (await bots.get(`/v1/bots/${b.id}`)).threads) for (const a of t.asks) { keys.add(`bot ${b.id} ${a.id}`); notices.event({ type: 'bot.waiting', bot_id: b.id, data: { ask: a } }); }
        }
        notices.only('bot ', keys);
      },
    };
    const listen = (client, block) => {
      const after = notices.cursors[block] || null;
      client.say({ op: 'listen', id: 'events', channel: 'events', after, types: block === 'box' ? [...EVENTS.box, 'group.changed'] : EVENTS[block] });
      if (!after) look[block]().catch((err) => log(`what waits in ${block} is not known: ${err.message}`));
    };
    const follow = (client, block, up = () => {}, each = () => {}) => client.listen({
      up() { listen(client, block); up(); },
      told(m) {
        if (m.op === 'listening') notices.cursors[block] = m.cursor;
        if (m.op === 'reset') { delete notices.cursors[block]; listen(client, block); }
        if (m.op !== 'events') return;
        each(m.events);
        notices.events(block, m.events.filter((e) => EVENTS[block].includes(e.type)), m.cursor);
      },
    });

    return {
      server,
      start() {
        door.on('error', (err) => { log(`cannot listen on ${iface}:${port}: ${err.message}`); process.exit(1); });
        door.listen(port, iface, () => log(`the door is ${iface}:${port}`));
        follow(core, 'box', () => { learn().catch((err) => log(`the name of the box is not known: ${err.message}`)); routes.read(); },
          (events) => { if (events.some((e) => e.type === 'group.changed' && e.data.group === 'previews')) routes.read(); });
        follow(bots, 'bots');
        outside = serveConnect({ dir: path.join(state, 'connect'), run: env.SWARMBOX_TEST_CONNECT_DIR || '/run/swarmbox-connect', connect, changed: () => { routes.read(); }, log });
      },
      stop() { outside?.stop(); notices.close(); core.close(); bots.close(); door.close(); door.closeAllConnections(); },
      about: () => `${devices.all.size} devices`,
    };
  },
});
