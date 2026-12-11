// Settings > MCP, "Find a server": a search of the MCP Registry (registry.modelcontextprotocol.io, docs/mcp.md), made by this server so
// that the page needs no other origin. The registry searches the server's name only (a substring) and has no ranking, so the answer is
// filtered and ordered here:
//   - a name's io.github. prefix does not match ("github" would find every server published from a GitHub account);
//   - who published it: a reverse-DNS namespace (com.notion/...) is a domain its publisher proved to own, io.github.<org>/... a GitHub
//     account it signed in as. `verified` says the server runs where its publisher is: a remote on that domain (or below it), a
//     package of that domain, anything of a GitHub account. A remote on another domain (a gateway that wraps someone's service) is not;
//   - `own`: the namespace's name is what was searched ("notion" and com.notion), most likely the service itself: first.
// Answers are cached for a while: the page searches as the person types.

import { httpRequest } from './http-client.mjs';

const REGISTRY = 'https://registry.modelcontextprotocol.io';
const TTL_MS = 10 * 60 * 1000;
const CACHE_MAX = 200;
const FETCH_TIMEOUT_MS = 10000;
const MAX_RESULTS = 60;
const cache = new Map();   // query -> {at, items, more}

export function registryBase() {
  return (process.env.SWARMBOX_MCP_REGISTRY_URL || REGISTRY).replace(/\/+$/, '');
}

// publisherOf('com.notion/mcp') = {kind: 'domain', who: 'notion.com', label: 'notion'}; io.github.getsentry/x = {kind: 'github', ...}
export function publisherOf(name) {
  const ns = String(name || '').split('/')[0].toLowerCase();
  const parts = ns.split('.').filter(Boolean);
  if (parts[0] === 'io' && parts[1] === 'github' && parts[2]) return { kind: 'github', who: parts.slice(2).join('.'), label: parts[2] };
  if (parts.length < 2) return { kind: 'none', who: ns, label: ns };
  return { kind: 'domain', who: parts.slice().reverse().join('.'), label: parts[1] };
}

function hostOf(url) {
  try { return new URL(url).hostname.toLowerCase(); } catch (_) { return ''; }
}

export function isVerified(pub, remotes) {
  if (pub.kind === 'github') return true;
  if (pub.kind !== 'domain') return false;
  if (!remotes.length) return true;
  return remotes.some((r) => { const h = hostOf(r.url); return h === pub.who || h.endsWith(`.${pub.who}`); });
}

const str = (v, max = 500) => (typeof v === 'string' ? v.slice(0, max) : '');

function inputOf(x) {
  return {
    name: str(x.name, 200), description: str(x.description), value: str(x.value, 1000), default: str(x.default, 1000),
    isRequired: x.isRequired === true, isSecret: x.isSecret === true,
  };
}

function remoteOf(r) {
  const type = r.type === 'sse' ? 'sse' : r.type === 'streamable-http' ? 'http' : '';
  const url = str(r.url, 2048);
  if (!type || !/^https?:\/\/[^\s/]+/.test(url) || /\{[^}]*\}/.test(url)) return null;   // a URL with {variables} is a template
  return { type, url, headers: (Array.isArray(r.headers) ? r.headers : []).filter((h) => h && h.name).map(inputOf) };
}

function packageOf(p) {
  const transport = p.transport && typeof p.transport === 'object' ? str(p.transport.type, 40) : '';
  return {
    type: str(p.registryType, 40), id: str(p.identifier, 300), version: str(p.version, 100), runtime: str(p.runtimeHint, 40), transport,
    env: (Array.isArray(p.environmentVariables) ? p.environmentVariables : []).filter((v) => v && v.name).map(inputOf),
  };
}

// normalize(answer, query): the registry's page as the Studio shows it, filtered and in order
export function normalize(answer, query) {
  const q = String(query || '').trim().toLowerCase();
  const words = q.split(/\s+/).filter(Boolean);
  const seen = new Set();
  const out = [];
  for (const entry of Array.isArray(answer && answer.servers) ? answer.servers : []) {
    const s = entry && entry.server;
    if (!s || typeof s.name !== 'string' || seen.has(s.name)) continue;
    const meta = (entry._meta && entry._meta['io.modelcontextprotocol.registry/official']) || {};
    if (meta.status && meta.status !== 'active') continue;
    const hay = `${s.name.replace(/^io\.github\./i, '')} ${str(s.title, 200)} ${str(s.description)}`.toLowerCase();
    if (!words.every((w) => hay.includes(w))) continue;
    seen.add(s.name);
    const remotes = (Array.isArray(s.remotes) ? s.remotes : []).map(remoteOf).filter(Boolean);
    const packages = (Array.isArray(s.packages) ? s.packages : []).map(packageOf).filter((p) => p.type && p.id);
    if (!remotes.length && !packages.length) continue;
    const publisher = publisherOf(s.name);
    out.push({
      name: s.name, title: str(s.title, 200), description: str(s.description), version: str(s.version, 100),
      website: /^https:\/\//.test(str(s.websiteUrl, 2048)) ? str(s.websiteUrl, 2048) : '',
      remotes, packages, publisher, verified: isVerified(publisher, remotes),
      own: Boolean(words.length === 1 && publisher.label.replace(/[^a-z0-9]/g, '') === words[0].replace(/[^a-z0-9]/g, '')),
    });
  }
  out.sort((a, b) => (b.own - a.own) || (b.verified - a.verified) || (a.title || a.name).localeCompare(b.title || b.name));
  return out.slice(0, MAX_RESULTS);
}

// search(query): {items, more} from the cache or the registry; throws an Error with .code = 'registry_unavailable'
export async function search(query, { now = Date.now() } = {}) {
  const q = String(query || '').trim().toLowerCase();
  const hit = cache.get(q);
  if (hit && now - hit.at < TTL_MS) return { items: hit.items, more: hit.more };
  // the registry matches a substring of the name: the first word asks it, every word filters what comes back. Its page is in the order of
  // the names, so a word of "io.github." fills it with GitHub accounts (a search of "github" ends at io.github.0x...): the GitHub account
  // of that name (io.github.github/) is asked too, and comes first
  const word = q.split(/\s+/)[0];
  const ask = (term) => httpRequest(`${registryBase()}/v0.1/servers?search=${encodeURIComponent(term)}&version=latest&limit=100`,
    { timeoutMs: FETCH_TIMEOUT_MS, headers: { Accept: 'application/json', 'User-Agent': 'swarmbox-studio' } });
  const [main, own] = await Promise.allSettled([ask(word), ask(`io.github.${word}/`)]);
  let answer;
  try {
    if (main.status === 'rejected') throw main.reason;
    if (!main.value.ok) throw new Error(`the MCP Registry answered ${main.value.status}`);
    answer = main.value.json();
  } catch (err) {
    const e = new Error(err.name === 'TimeoutError' ? 'the MCP Registry did not answer in time' : (err.message || 'the MCP Registry cannot be reached'));
    e.code = 'registry_unavailable';
    throw e;
  }
  let first = [];
  try { if (own.status === 'fulfilled' && own.value.ok) first = own.value.json().servers || []; } catch (_) { /* the main answer is enough */ }
  if (Array.isArray(first) && first.length) answer = { ...answer, servers: [...first, ...(Array.isArray(answer.servers) ? answer.servers : [])] };
  const items = normalize(answer, q);
  const more = Boolean(answer && answer.metadata && answer.metadata.nextCursor);
  cache.set(q, { at: now, items, more });
  while (cache.size > CACHE_MAX) cache.delete(cache.keys().next().value);
  return { items, more };
}
