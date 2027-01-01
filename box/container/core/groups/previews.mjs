// The servers of the box and their addresses (docs/previews.md): which ports are shared, what listens in the repositories, and what the gateway needs to
// take a request to its port. Sharing opens no port: the gateway takes only what is listed here.
//
// The page of an installed addon has its address the same way, and is no preview: it is not in the list, and nobody stops it here (pages.mjs shares it).
import fs from 'node:fs';
import http from 'node:http';
import net from 'node:net';
import path from 'node:path';
import { readJson, writeJson } from '../../api/files.mjs';
import { time } from '../../api/words.mjs';
import { portsOf } from '../ports.mjs';
import { repoOf } from '../repos.mjs';
import { addonDirs, installedPages, pagesOf } from './addons.mjs';
import { refuse } from './programs.mjs';

const WEB_PORT = 7681;
const ASK_MS = 1500;
const HOST_MS = 2000;
const PAGE = 64 << 10;
const LABEL = 63; // of one part of an address
const NAME = /^[a-z](?:[a-z0-9-]{0,38}[a-z0-9])?$/;
const RESERVED = ['www', 'web', 'localhost'];
const HOST = /^(?=.{1,253}$)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/;
const DOMAIN = /^(?=.{1,253}$)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/;

const list = (v) => (Array.isArray(v) ? v : []);
const hostsIn = (v, rule = HOST) => [...new Set(list(v).filter((h) => typeof h === 'string').map((h) => h.trim().toLowerCase().replace(/\.$/, '')).filter((h) => rule.test(h) && !/^[\d.]+$/.test(h)))];
const splitAt = (host) => [host.slice(0, host.indexOf('.')), host.slice(host.indexOf('.') + 1)];
const ENTITIES = { amp: '&', lt: '<', gt: '>', quot: '"', '#39': "'" };
const titleOf = (html) => (/<title[^>]*>([\s\S]*?)<\/title>/i.exec(html)?.[1] || '').replace(/\s+/g, ' ').trim().replace(/&(amp|lt|gt|quot|#39);/g, (_, e) => ENTITIES[e]).slice(0, 160);

/** Whether a page lets the Studio show it in a frame, by its headers. */
const framesIn = (h) => {
  const said = [].concat(h['content-security-policy'] || []).join(',').split(/[;,]/).map((d) => d.trim().toLowerCase().split(/\s+/)).filter(([name]) => name === 'frame-ancestors');
  return said.length ? said.every(([, ...who]) => who.includes('*')) : !h['x-frame-options']; // a browser that reads the first ignores the second
};

/** GET / as the gateway would ask it: { status, http_status, latency_ms, title, framed }. */
export function health(port, ms = ASK_MS) {
  return new Promise((resolve) => {
    const from = Date.now();
    let took = false;
    const end = (o) => { clearTimeout(timer); req.destroy(); resolve({ status: took ? 'listening' : 'down', http_status: null, title: '', framed: true, latency_ms: Date.now() - from, ...o }); };
    const req = http.get({ host: '127.0.0.1', port, agent: false, headers: { accept: 'text/html,*/*', 'user-agent': 'swarmbox-previews' } }, (res) => {
      const up = (title = '') => end({ status: 'up', http_status: res.statusCode, title, framed: framesIn(res.headers) });
      if (!/html/i.test(res.headers['content-type'] || '')) { up(); return; }
      let page = '';
      res.setEncoding('utf8');
      res.on('data', (d) => { page += d; if (page.length >= PAGE || /<\/title>/i.test(page)) up(titleOf(page)); });
      res.on('end', () => up(titleOf(page)));
      res.on('error', () => up(titleOf(page)));
    });
    const timer = setTimeout(end, ms);
    req.on('socket', (s) => s.on('connect', () => { took = true; }));
    req.on('error', () => end());
  });
}

const listens = (port) => new Promise((resolve) => {
  const s = net.connect({ host: '127.0.0.1', port, timeout: ASK_MS });
  const end = (yes) => { s.destroy(); resolve(yes); };
  s.on('connect', () => end(true)).on('error', () => end(false)).on('timeout', () => end(false));
});

export default (box) => {
  const { env } = box;
  const file = path.join(box.stateDir, 'previews.json');
  const hostFile = path.join(box.stateDir, '..', 'previews-host.json'); // written from outside, by `swarmbox remote setup`
  const connectFile = path.join(box.stateDir, '..', 'connect', 'box.json'); // by `swarmbox connect`: its host has flat previews
  const webPort = Number(env.SWARMBOX_WEB_PORT) || WEB_PORT;
  const boxName = (env.SWARMBOX_NAME || '').toLowerCase();
  let kept = { domains: [], ports: {}, ...readJson(file) }; // ports: { 3030: { name, at } }
  /** On the disk first: what could not be written is not so. */
  const keep = (more) => { const next = { ...kept, ...more }; writeJson(file, next); kept = next; };

  function told() {
    const o = readJson(hostFile) || {};
    const flat = hostsIn([...(env.SWARMBOX_PREVIEWS_FLAT || '').split(','), ...list(o.flat), ...list([readJson(connectFile)?.host])]);
    return { domains: hostsIn(o.domains, DOMAIN), flat, hosts: [...new Set([...hostsIn(o.studio), ...flat])] };
  }
  const domainsOf = (t) => [...new Set([...t.domains, ...kept.domains])];
  const ports = () => Object.keys(kept.ports).map(Number); // an object keeps its whole numbers in order

  function address(port, t = told()) {
    const { name } = kept.ports[port];
    const labels = [...(name ? [name] : []), String(port)];
    return {
      port, name,
      urls: {
        public: [...t.flat.map(splitAt).flatMap(([own, parent]) => labels.map((l) => `https://${l}-${own}.${parent}/`)), ...domainsOf(t).flatMap((d) => labels.map((l) => `https://${l}.${d}/`))],
        local: labels.map((l) => `http://${l}.localhost:${webPort}/`),
      },
    };
  }

  function portIn(raw) {
    const port = /^[1-9]\d{0,4}$/.test(raw || '') ? Number(raw) : 0;
    return port && port <= 65535 ? port : refuse(400, 'bad_port', `'${raw || ''}' is not a port (1 to 65535)`);
  }
  const shared = (raw) => { const port = portIn(raw); return kept.ports[port] ? port : refuse(404, 'not_shared', `port ${port} is not shared`); };

  function nameIn(name, port) {
    const no = (code, why) => refuse(code === 'name_taken' ? 409 : 400, code, `the name ${name}: ${why}`);
    if (typeof name !== 'string' || !NAME.test(name)) no('bad_name', 'a small letter first, then small letters, digits and -, at most 40');
    const t = told();
    if (RESERVED.includes(name) || name === boxName || t.hosts.some((h) => splitAt(h)[0] === name)) no('bad_name', 'it is a name of the box itself');
    for (const [own] of t.flat.map(splitAt)) {
      if (name.endsWith(`-${own}`)) no('bad_name', `the previews of ${own} end like it`);
      if (name.length + 1 + own.length > LABEL) no('bad_name', `${name}-${own} is longer than one part of an address`);
    }
    const other = ports().find((p) => p !== port && kept.ports[p].name === name);
    const its = pagesOf(env).find((p) => p.port === other);
    if (other) no('name_taken', its ? `the page of ${its.addon} has it` : `port ${other} has it: stop sharing that one first`);
    return name;
  }
  const domainIn = (raw) => hostsIn([raw], DOMAIN)[0] || refuse(400, 'bad_domain', `'${raw || ''}' is not a domain`);

  /** The ports of the pages of installed addons: not of one that is gone, whose port is anybody's again. */
  const pages = async () => new Map((await installedPages(env)).map((p) => [p.port, p]));
  async function mine(port) {
    const p = (await pages()).get(port);
    if (p) refuse(409, 'page_of_the_box', `port ${port} is the page of ${p.addon}, which the box shares by itself: swarmbox addon remove ${p.addon} ends it`);
    return port;
  }
  async function share(port, name) {
    const had = kept.ports[port] || { name: null, at: box.now() };
    keep({ ports: { ...kept.ports, [port]: { ...had, name: name === undefined ? had.name : name === null ? null : nameIn(name, port) } } });
    return { ...address(port), listening: await listens(port) };
  }

  function drop(gone) {
    if (gone.length) keep({ ports: Object.fromEntries(Object.entries(kept.ports).filter(([p]) => !gone.includes(Number(p)))) });
    return { stopped: gone };
  }

  /** The ports nobody shared that a program of a repository listens on, and who listens on each. */
  async function servers() {
    const agents = await box.agentNames();
    const owners = portsOf({ proc: env.SWARMBOX_TEST_PROC_DIR, agents, modules: addonDirs(env) });
    const own = new Set([WEB_PORT, webPort]);
    const repoFor = (p) => { const o = owners.get(p); return o && o.cwd ? repoOf(o.cwd) : null; };
    return { owners, repoFor, found: [...owners.keys()].filter((p) => !own.has(p) && !kept.ports[p] && !owners.get(p).inner && repoFor(p)) };
  }

  return {
    async read() {
      const t = told();
      const [{ owners, repoFor, found }, own] = await Promise.all([servers(), pages()]);
      const previews = await Promise.all([...ports(), ...found].filter((port) => !own.has(port)).sort((a, b) => a - b).map(async (port) => {
        const at = kept.ports[port];
        const repo = repoFor(port);
        return {
          port, name: null, urls: { public: [], local: [] }, ...(at ? address(port, t) : {}), shared: Boolean(at), shared_at: at ? time(at.at) : null,
          ...await health(port), command: owners.has(port) ? owners.get(port).command : '', repository: repo && { name: repo.name, path: repo.top, branch: repo.branch, worktree: repo.worktree },
        };
      }));
      return {
        domains: domainsOf(t).map((name) => ({ name, from: t.domains.includes(name) ? 'host' : 'box' })), hosts: t.hosts, previews,
        pages: await Promise.all([...own.values()].filter((p) => kept.ports[p.port]).map(async ({ addon, port }) => ({ addon, port, status: (await health(port)).status, urls: address(port, t).urls }))),
      };
    },
    views: {
      address: (q) => address(shared(q.get('port'))),
      routes() {
        const t = told();
        const doors = new Map(pagesOf(env).filter((p) => p.door).map((p) => [p.port, { addon: p.addon, ...p.door }]));
        return { ports: ports().map((port) => ({ port, name: kept.ports[port].name, ...(doors.has(port) ? { door: doors.get(port) } : {}) })), domains: domainsOf(t), hosts: t.hosts, flat: t.flat };
      },
    },
    actions: {
      /** `name`: null takes it away, and none given leaves the one it has. */
      async share(target, { name }) {
        const port = portIn(target);
        if (port === WEB_PORT || port === webPort) refuse(400, 'port_of_the_box', `port ${port} is the web port of the box itself`);
        return share(await mine(port), name);
      },
      async stop(target) {
        if (target) return drop([await mine(portIn(target))].filter((p) => kept.ports[p]));
        const own = await pages();
        return drop(ports().filter((p) => !own.has(p)));
      },
      async prune() {
        const were = kept.ports;
        const own = await pages();
        const there = await Promise.all(ports().map(async (p) => [p, await listens(p)]));
        return drop(there.filter(([p, yes]) => !yes && !own.has(p) && kept.ports[p] === were[p]).map(([p]) => p)); // not one shared again meanwhile
      },
      domain_add(target) {
        const name = domainIn(target);
        if (!kept.domains.includes(name)) keep({ domains: [...kept.domains, name] });
        return { domains: domainsOf(told()) };
      },
      domain_remove(target) {
        const name = domainIn(target);
        keep({ domains: kept.domains.filter((d) => d !== name) });
        return { domains: domainsOf(told()) };
      },
    },
    /** The address of a page of the box, for pages.mjs: no client asks for it here. */
    sharePage: share,
    start() {
      const changed = (now, was) => { if (now.mtimeMs !== was.mtimeMs || now.ino !== was.ino) box.changed('previews'); }; // it is called once for a file that is not there
      fs.watchFile(hostFile, { interval: Number(env.SWARMBOX_TEST_PREVIEWS_HOST_MS) || HOST_MS, persistent: false }, changed);
      return () => fs.unwatchFile(hostFile, changed);
    },
  };
};
