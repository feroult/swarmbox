// The reads of /m/v1 1.9 (contracts/m-v1; mobile/docs/architecture/04-contracts.md §4.7): files, previews and usage, for the app's
// viewer, previews and usage screens. Each reuses what the Studio serves and reshapes it for a phone:
//   GET /files/stat?path=&cwd=   file-stat    resolveAndStat of file-preview.mjs (the same roots and refusals as /api/files/*)
//   GET /files/list?path=        file-list    listDirectory of file-preview.mjs
//   GET /files/read?path=&max=   file-text    the first max bytes, cut on a character
//   GET /files/raw?path=         the bytes    at most 20 MiB, sandboxed, Range honoured
//   GET /previews                preview-list the previews gallery (previews-gallery.mjs)
//   GET /usage?period=           usage-report swarmbox-usage, run as /api/usage runs it (usageReport of routes-system.mjs)
// Paths travel with the home as ~ and come back as they went. The files need the device's scope files.read, the others read.
// routes-mobile.mjs hands every route here before the commands (handleMobileReads), after its own checks: mobile.enabled, no
// browser, no escaped path.
import fs from 'node:fs';

import { listDirectory, looksBinary, resolveAndStat, toDisplayPath } from './file-preview.mjs';
import { ApiError, SECURITY_HEADERS } from './http-utils.mjs';
import { AuthError } from './mobile-auth.mjs';
import { isoTime } from './mobile-dto.mjs';
import { createPreviewsGallery } from './previews-gallery.mjs';
import { usageReport } from './routes-system.mjs';

export const READ_DEFAULT_BYTES = 256 * 1024;
export const READ_MAX_BYTES = 2 * 1024 * 1024;
export const RAW_MAX_BYTES = 20 * 1024 * 1024;
const SNIFF_BYTES = 4096;
const MAX_PREVIEWS = 100;
const USAGE_PERIODS = new Set(['24h', '7d', '30d', 'all']);
const MAX_SERIES = 400;
const MAX_ROWS = 50;
const MAX_POINT_AGENTS = 20;
const ALL_BY_DAY_MS = 92 * 86400e3;
const AGENT_ID = /^[a-z0-9][a-z0-9_-]{0,40}$/;
// What the raw bytes carry whatever they are: never sniffed, never kept, and an HTML or SVG file never runs as the box's page.
const RAW_HEADERS = {
  'X-Content-Type-Options': 'nosniff',
  'Cache-Control': 'no-store',
  'Content-Security-Policy': "sandbox; default-src 'none'",
  'Accept-Ranges': 'bytes',
};

let defaultGallery = null;

function realHome(home) {
  try {
    return fs.realpathSync(home);
  } catch (_) {
    return home;
  }
}

/** A resolved path with the home as ~ (the real home, as resolveAndStat resolves links, or the home as given). */
function shown(p, home) {
  const real = realHome(home);
  const out = toDisplayPath(p, real);
  return out === p ? toDisplayPath(p, home) : out;
}

const mtimeOf = (ms) => isoTime(Math.max(0, Math.round(ms)));

/** resolveAndStat with its refusal as the contract's error. */
function resolve(raw, { cwd = '', home }) {
  const info = resolveAndStat(raw || '', { cwd, homeDir: home });
  if (!info.ok) throw new AuthError(info.status || 404, info.error || 'not_found', info.message || 'file or directory not found');
  return info;
}

/** A file that could not be read after its stat (gone since, no permission): its code by errno, never its path. */
function fileError(err) {
  if (err instanceof ApiError) return new AuthError(err.status, err.code, err.message);
  const errno = err && err.code;
  if (errno === 'ENOENT' || errno === 'ENOTDIR') return new AuthError(404, 'not_found', 'file or directory not found');
  if (errno === 'EACCES' || errno === 'EPERM') return new AuthError(403, 'permission_denied', 'the file cannot be read: permission denied');
  return err;
}

/** The end of the first `end` bytes of buf that cuts no UTF-8 character in two. */
export function utf8Cut(buf, end) {
  if (end >= buf.length) return buf.length;
  let i = end - 1;
  while (i > 0 && end - i < 4 && (buf[i] & 0xc0) === 0x80) i -= 1;
  const lead = buf[i];
  const need = lead >= 0xf0 ? 4 : lead >= 0xe0 ? 3 : lead >= 0xc0 ? 2 : 1;
  return i + need > end ? i : end;
}

/** The first `max` bytes of a text file as UTF-8, cut on a character; a NUL in its first 4 KiB is 422 not_text. */
function readText(file, size, max) {
  const fd = fs.openSync(file, 'r');
  try {
    // One byte past max says whether a character is cut; at least the 4 KiB the NUL check reads.
    const want = Math.min(size, Math.max(max + 1, SNIFF_BYTES));
    const buf = Buffer.alloc(want);
    const got = fs.readSync(fd, buf, 0, want, 0);
    const bytes = buf.subarray(0, got);
    if (looksBinary(bytes)) throw new AuthError(422, 'not_text', 'the file is not text: fetch it with /files/raw');
    const end = got > max ? utf8Cut(bytes, max) : got;
    return { text: bytes.subarray(0, end).toString('utf8'), truncated: end < Math.max(size, got) };
  } finally {
    fs.closeSync(fd);
  }
}

function parseMax(value) {
  if (value === null || value === '') return READ_DEFAULT_BYTES;
  if (!/^[1-9][0-9]{0,15}$/.test(value)) throw new AuthError(400, 'bad_request', 'max is a number of bytes, from 1');
  return Math.min(Number(value), READ_MAX_BYTES);
}

/** GET /files/raw: the bytes, whole or the Range asked, with RAW_HEADERS. */
function sendRaw(req, res, info, envelope) {
  const headers = { ...SECURITY_HEADERS, ...RAW_HEADERS, 'Content-Type': info.mime || 'application/octet-stream' };
  const total = info.size;
  let status = 200;
  let range;
  const asked = req.headers.range;
  if (asked && /^bytes=\d*-\d*$/.test(asked) && asked !== 'bytes=-' && total > 0) {
    const [a, b] = asked.slice(6).split('-');
    const start = a ? Number(a) : Math.max(0, total - Number(b));
    const end = a && b ? Math.min(total - 1, Number(b)) : total - 1;
    if (start > end || start >= total) {
      res.writeHead(416, { ...headers, 'Content-Range': `bytes */${total}` });
      res.end();
      return true;
    }
    status = 206;
    range = { start, end };
    headers['Content-Range'] = `bytes ${start}-${end}/${total}`;
  }
  headers['Content-Length'] = String(range ? range.end - range.start + 1 : total);
  if (req.method === 'HEAD') {
    res.writeHead(status, headers);
    res.end();
    return true;
  }
  return new Promise((done) => {
    const stream = fs.createReadStream(info.path, range);
    stream.once('error', (err) => {
      if (res.headersSent) {
        res.destroy();
      } else {
        const e = fileError(err);
        const code = e instanceof AuthError ? e : new AuthError(500, 'internal', 'the file could not be read');
        res.writeHead(code.status, { ...SECURITY_HEADERS, 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
        res.end(JSON.stringify({ error: { code: code.code, message: code.message, retryable: false }, ...envelope() }));
      }
      done(true);
    });
    stream.once('open', () => {
      res.writeHead(status, headers);
      stream.pipe(res);
    });
    stream.once('close', () => done(true));
    res.on('close', () => stream.destroy());
  });
}

// ---- previews --------------------------------------------------------------------------------------------------------------

/** An entry of the gallery (previews-gallery.mjs) as the contract's preview. */
export function previewOf(e, home) {
  const name = typeof e.name === 'string' && e.name ? e.name.slice(0, 63) : null;
  const state = ['up', 'listening', 'down'].includes(e.status) ? e.status : 'down';
  const command = String(e.command || '').split(' ')[0].slice(0, 64);
  const httpStatus = Number.isInteger(e.http_status) && e.http_status >= 100 && e.http_status <= 599 ? e.http_status : null;
  return {
    port: e.port,
    name,
    shared: Boolean(e.shared),
    state,
    latency_ms: state === 'down' || !Number.isFinite(e.latency_ms) ? null : Math.max(0, Math.round(e.latency_ms)),
    http_status: state === 'up' ? httpStatus : null,
    title: e.title ? String(e.title).slice(0, 200) : null,
    urls: {
      public: ((e.urls && e.urls.public) || []).filter((u) => /^https?:\/\//.test(u)).slice(0, 8),
      local: [`http://127.0.0.1:${e.port}/`],
    },
    repo: e.repo && e.repo.name && e.repo.root
      ? { name: e.repo.name, path: shown(e.repo.root, home), branch: e.repo.branch || null, is_worktree: Boolean(e.repo.is_worktree) }
      : null,
    command: command || null,
    added_at: e.shared && Number.isFinite(e.added) && e.added > 0 ? isoTime(Math.round(e.added * 1000)) : null,
  };
}

// ---- usage -----------------------------------------------------------------------------------------------------------------

const money = (v) => Math.round((Number(v) || 0) * 1e6) / 1e6;
const count = (v) => (Number.isInteger(v) && v > 0 ? v : 0);
const share = (v) => (typeof v === 'number' && v >= 0 && v <= 1 ? v : null);
const KINDS = ['input', 'output', 'cache_read', 'cache_write'];
const tokensOf = (t = {}) => Object.fromEntries(KINDS.map((k) => [k, count(t[k])]));
const sumTokens = (a, b) => Object.fromEntries(KINDS.map((k) => [k, a[k] + b[k]]));
function hitOf(t) {
  const prompt = t.input + t.cache_read + t.cache_write;
  return prompt ? Math.round((t.cache_read / prompt) * 1e4) / 1e4 : null;
}

/** A time of swarmbox-usage (ISO with +00:00, maybe microseconds) as the contract's: UTC with a Z, at most milliseconds. */
export function utc(value) {
  if (typeof value !== 'string' || !value) return null;
  const ms = Date.parse(value.replace(/(\.\d{3})\d+/, '$1'));
  return Number.isFinite(ms) ? isoTime(ms) : null;
}

/** Where the bucket of `ms` starts: the hour, the UTC day, or the week from Monday (UTC). */
function bucketStart(ms, bucket) {
  const d = new Date(ms);
  if (bucket === 'hour') return Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate(), d.getUTCHours());
  const day = Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate());
  return bucket === 'day' ? day : day - ((d.getUTCDay() + 6) % 7) * 86400e3;
}

/** The report of `swarmbox-usage --json --timeline --timeline-by agent --by worktree` as the contract's usage-report. */
export function usageOf(report, { period, now, home }) {
  let truncated = false;
  const cap = (list, max) => {
    if (list.length > max) truncated = true;
    return list.slice(0, max);
  };
  const t = report.total || {};
  const kinds = t.cost_kinds || {};
  const total = {
    cost: money(t.cost),
    total_tokens: count(t.total_tokens),
    tokens: tokensOf(t.tokens),
    unpriced_tokens: count(t.unpriced_tokens),
    cost_kinds: Object.fromEntries([...KINDS, 'web_search'].map((k) => [k, money(kinds[k])])),
    cache_hit: share(t.cache_hit),
    cache_saved: money(t.cache_saved),
    sessions: count(t.sessions),
    messages: count(t.messages),
  };
  const p = report.previous;
  const previous = period === 'all' || !p ? null : {
    start: utc(p.start),
    end: utc(p.end),
    cost: money(p.cost),
    total_tokens: count(p.total_tokens),
    tokens: tokensOf(p.tokens),
    unpriced_tokens: count(p.unpriced_tokens),
    cache_hit: share(p.cache_hit),
    sessions: count(p.sessions),
  };
  const firstRecord = utc(report.ledger && report.ledger.first);
  const bucket = period === '24h' ? 'hour'
    : period !== 'all' || !firstRecord || now - Date.parse(firstRecord) <= ALL_BY_DAY_MS ? 'day' : 'week';

  // The hourly timeline, summed per bucket and agent.
  const buckets = new Map();
  for (const h of report.timeline || []) {
    const ms = Date.parse(utc(h.t) || '');
    if (!Number.isFinite(ms)) continue;
    const start = bucketStart(ms, bucket);
    const b = buckets.get(start) || new Map();
    buckets.set(start, b);
    for (const agent of new Set([...Object.keys(h.tokens || {}), ...Object.keys(h.cost || {})])) {
      const a = b.get(agent) || { cost: 0, total_tokens: 0 };
      a.cost += Number((h.cost || {})[agent]) || 0;
      a.total_tokens += count((h.tokens || {})[agent]);
      b.set(agent, a);
    }
  }
  const series = [];
  for (const [start, b] of [...buckets].sort((x, y) => x[0] - y[0])) {
    const agents = [...b].map(([agent, a]) => ({ agent, cost: money(a.cost), total_tokens: a.total_tokens }));
    const point = { start: isoTime(start), cost: money(agents.reduce((s, a) => s + a.cost, 0)),
      total_tokens: agents.reduce((s, a) => s + a.total_tokens, 0) };
    if (!point.cost && !point.total_tokens) continue;
    agents.sort((x, y) => y.cost - x.cost || y.total_tokens - x.total_tokens);
    point.agents = cap(agents.filter((a) => AGENT_ID.test(a.agent)), MAX_POINT_AGENTS);
    series.push(point);
  }
  if (series.length > MAX_SERIES) truncated = true;

  // The rows per worktree and agent; the agents' rows are their sum (a session counts for the one folder it started in).
  const info = report.agent_info || {};
  const rows = (report.rows || []).filter((r) => AGENT_ID.test(r.agent || ''));
  const perAgent = new Map();
  for (const r of rows) {
    const a = perAgent.get(r.agent) || { agent: r.agent, cost: 0, total_tokens: 0, tokens: tokensOf(), sessions: 0, messages: 0, last: null };
    a.cost += Number(r.cost) || 0;
    a.total_tokens += count(r.total_tokens);
    a.tokens = sumTokens(a.tokens, tokensOf(r.tokens));
    a.sessions += count(r.sessions);
    a.messages += count(r.messages);
    const last = utc(r.last);
    if (last && (!a.last || last > a.last)) a.last = last;
    perAgent.set(r.agent, a);
  }
  const agents = [...perAgent.values()]
    .map((a) => ({
      agent: a.agent,
      label: String((info[a.agent] && info[a.agent].label) || a.agent),
      cost: money(a.cost),
      total_tokens: a.total_tokens,
      tokens: a.tokens,
      cache_hit: hitOf(a.tokens),
      sessions: a.sessions,
      messages: a.messages,
      last: a.last,
    }))
    .sort((x, y) => y.cost - x.cost || y.total_tokens - x.total_tokens);
  const models = (report.models || []).filter((r) => r.model).map((r) => ({
    model: String(r.model).slice(0, 128),
    cost: money(r.cost),
    total_tokens: count(r.total_tokens),
    tokens: tokensOf(r.tokens),
    cache_hit: share(r.cache_hit),
    messages: count(r.messages),
    price: r.price ? { input: money(r.price.input), output: money(r.price.output), cache_read: money(r.price.cache_read) } : null,
  }));
  const worktrees = rows.map((r) => {
    const where = String(r.path || '?');
    return {
      worktree: String(r.worktree || where),
      path: where.startsWith('/') ? shown(where, home) : where,
      branch: r.branch || null,
      agent: r.agent,
      cost: money(r.cost),
      total_tokens: count(r.total_tokens),
      sessions: count(r.sessions),
      last: utc(r.last),
    };
  });

  return {
    period,
    since: period === 'all' ? null : utc(report.since),
    first_record: firstRecord,
    prices_as_of: /^\d{4}-\d{2}-\d{2}$/.test(report.prices_as_of || '') ? report.prices_as_of : '1970-01-01',
    total,
    previous,
    bucket,
    series: series.slice(-MAX_SERIES),
    agents: cap(agents, MAX_ROWS),
    models: cap(models, MAX_ROWS),
    worktrees: cap(worktrees, MAX_ROWS),
    truncated,
  };
}

// ---- the routes ------------------------------------------------------------------------------------------------------------

/** The 1.9 reads; false for a route that is not one. Errors are thrown as AuthError, which routes-mobile.mjs answers. */
export async function handleMobileReads(req, res, url, route, { m, ctx, send, envelope, home = process.env.HOME || '/' }) {
  const q = (name) => url.searchParams.get(name);
  switch (route) {
    case 'GET /files/stat': {
      m.auth.authenticate(req, 'files.read');
      const info = resolve(q('path'), { cwd: q('cwd') || '', home });
      return send(200, {
        ...envelope(),
        path: shown(info.path, home),
        name: info.name,
        dir: shown(info.dir, home),
        kind: info.kind,
        category: info.category,
        mime: info.mime,
        size: info.kind === 'dir' ? 0 : info.size,
        mtime: mtimeOf(info.mtimeMs),
        line: info.line,
        end_line: info.endLine,
        col: info.col,
      });
    }
    case 'GET /files/list': {
      m.auth.authenticate(req, 'files.read');
      const info = resolve(q('path'), { home });
      if (info.kind !== 'dir') throw new AuthError(400, 'not_a_directory', 'the path is not a folder');
      let listing;
      try {
        listing = listDirectory(info.path, home);
      } catch (err) {
        throw fileError(err);
      }
      return send(200, {
        ...envelope(),
        path: shown(info.path, home),
        entries: listing.items.map((e) => ({
          name: e.name,
          path: shown(e.path, home),
          kind: e.kind,
          category: e.category,
          size: e.size,
          mtime: mtimeOf(e.mtimeMs),
        })),
        truncated: listing.truncated,
        omitted: listing.omitted,
        omitted_at_least: listing.omittedAtLeast,
      });
    }
    case 'GET /files/read': {
      m.auth.authenticate(req, 'files.read');
      const max = parseMax(q('max'));
      const info = resolve(q('path'), { home });
      if (info.kind !== 'file') throw new AuthError(400, 'not_a_file', info.kind === 'dir' ? 'the path is a folder' : 'the path is not a regular file');
      let read;
      try {
        read = readText(info.path, info.size, max);
      } catch (err) {
        throw fileError(err);
      }
      return send(200, {
        ...envelope(),
        path: shown(info.path, home),
        name: info.name,
        category: info.category,
        mime: info.mime,
        size: info.size,
        mtime: mtimeOf(info.mtimeMs),
        text: read.text,
        truncated: read.truncated,
        encoding: 'utf-8',
      });
    }
    case 'GET /files/raw':
    case 'HEAD /files/raw': {
      m.auth.authenticate(req, 'files.read');
      const info = resolve(q('path'), { home });
      if (info.kind !== 'file') throw new AuthError(400, 'not_a_file', info.kind === 'dir' ? 'the path is a folder' : 'the path is not a regular file');
      if (info.size > RAW_MAX_BYTES) throw new AuthError(422, 'too_large', 'the file is over 20 MiB');
      return sendRaw(req, res, info, envelope);
    }
    case 'GET /previews': {
      m.auth.authenticate(req, 'read');
      const gallery = ctx.previewsGallery || (defaultGallery ||= createPreviewsGallery({ reservedPorts: [7681] }));
      const webPort = Number(process.env.SWARMBOX_WEB_PORT) || 7681;
      const list = await gallery.list({ webPort });
      const previews = (list.previews || []).slice(0, MAX_PREVIEWS).map((e) => previewOf(e, home));
      return send(200, { ...envelope(), previews });
    }
    case 'GET /usage': {
      m.auth.authenticate(req, 'read');
      const period = q('period') || '7d';
      if (!USAGE_PERIODS.has(period)) throw new AuthError(400, 'bad_request', 'period is 24h, 7d, 30d or all');
      const r = await usageReport({ since: period === 'all' ? '' : period, by: 'worktree' });
      if (r.code === 127) throw new AuthError(503, 'unavailable', 'this box has no swarmbox-usage');
      let report;
      try {
        report = JSON.parse(r.stdout);
      } catch (_) {
        throw new AuthError(502, 'usage_failed', 'swarmbox-usage gave no report', { retryable: true });
      }
      return send(200, { ...envelope(), ...usageOf(report, { period, now: m.now(), home }) });
    }
    default:
      return false;
  }
}
