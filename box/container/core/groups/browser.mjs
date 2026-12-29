// The browser the agents share (docs/browser.md): whether it runs, its tabs, and what the agents did in it. Nothing runs before somebody looks or
// an agent needs it. The picture of a tab does not come by here.
import fs from 'node:fs';
import { httpRequest } from '../../api/http.mjs';
import { jsonOf } from '../../api/run.mjs';
import { refuse } from './programs.mjs';

const BIN = 'swarmbox-browser';
const FRESH_MS = 1000;
const TAB = /^[A-Za-z0-9-]{8,64}$/;
const JOURNAL_TAIL = 256 << 10;
const STEPS = 300;

/** The end of the journal of what the agents did, after `since` (ms). */
export function steps(file, since = 0, most = STEPS) {
  let text;
  try {
    const { size } = fs.statSync(file);
    const fd = fs.openSync(file, 'r');
    try {
      const buf = Buffer.alloc(Math.min(size, JOURNAL_TAIL));
      fs.readSync(fd, buf, 0, buf.length, size - buf.length);
      text = buf.toString('utf8');
      if (buf.length < size) text = text.slice(text.indexOf('\n') + 1); // the first line may be cut
    } finally { fs.closeSync(fd); }
  } catch (_) { return []; }
  return text.split('\n').flatMap((l) => { try { const o = JSON.parse(l); return o && Number(o.at) > since ? [o] : []; } catch (_) { return []; } }).slice(-most);
}

/** A page, never a worker or an extension. */
const tabsOf = (list) => (Array.isArray(list) ? list : []).filter((t) => t && t.type === 'page' && TAB.test(t.id || '')).map((t) => ({ id: t.id, title: String(t.title || ''), url: String(t.url || '') }));

export default (box) => {
  let known = null;
  async function status(fresh = false) {
    if (!fresh && known && Date.now() - known.at < FRESH_MS) return known.o;
    const r = await box.run(BIN, ['status', '--json']);
    const o = r.ok ? jsonOf(r) : null;
    if (!o) refuse(503, 'browser_unavailable', 'the browser does not answer');
    known = { at: Date.now(), o };
    return o;
  }
  async function devtools(port, where, method = 'GET') {
    const r = await httpRequest(`http://127.0.0.1:${port}${where}`, { method, timeoutMs: 5000 });
    if (!r.ok) throw Object.assign(new Error(`Chromium answered ${r.status}`), { status: r.status });
    try { return r.json(); } catch (_) { return null; }
  }
  async function shown(o) {
    const tabs = o.running ? tabsOf(await devtools(o.port, '/json/list').catch(() => [])) : [];
    return {
      mode: o.mode, running: Boolean(o.running), supervised: Boolean(o.supervised), idle_minutes: o.idleMinutes, connections: o.connections || 0, memory_kb: o.rssKB || 0,
      remote: o.remote || null, profile: o.profile === 'kept' ? 'kept' : 'fresh', running_profile: o.runningProfile || null, port: o.port, tabs,
    };
  }
  async function call(args, code, message, ms = 15000) {
    const r = await box.run(BIN, args, { ms });
    known = null;
    if (!r.ok) refuse(502, code, message);
  }
  const up = async () => { await call(['start'], 'browser_start_failed', 'Chromium did not start', 30000); return status(true); };
  return {
    read: async () => shown(await status()),
    views: {
      async activity(q) { const { journal } = await status(); return { steps: journal ? steps(journal, Number(q.get('since')) || 0) : [] }; },
    },
    actions: {
      start: async () => shown(await up()),
      async stop() { await call(['stop'], 'browser_stop_failed', 'Chromium did not stop'); return shown(await status(true)); },
      /** One browser for every agent, or one for each: the agents are prepared again. */
      async mode(mode) {
        if (mode !== 'shared' && mode !== 'isolated') refuse(400, 'bad_mode', 'shared or isolated');
        await call(['mode', mode], 'browser_mode_failed', 'the mode was not changed', 200000);
        return shown(await status(true));
      },
      async settings(_, { idle_minutes: idle, profile }) {
        const sets = [];
        if (idle !== undefined) sets.push(Number.isInteger(idle) && idle >= 0 && idle <= 1440 ? ['idle-minutes', String(idle)] : refuse(400, 'bad_idle_minutes', 'a whole number from 0 to 1440'));
        if (profile !== undefined) sets.push(profile === 'fresh' || profile === 'kept' ? ['profile', profile] : refuse(400, 'bad_profile', 'fresh or kept'));
        if (!sets.length) refuse(400, 'no_setting', 'give idle_minutes or profile');
        for (const s of sets) await call(['set', ...s], 'browser_setting_failed', 'the setting was not saved');
        return shown(await status(true));
      },
      async open_tab(address) {
        let url = 'about:blank';
        if (address && address !== url) {
          try { url = new URL(address); } catch (_) { url = null; }
          if (!url || !/^https?:$/.test(url.protocol)) refuse(400, 'bad_url', 'an http(s) address or about:blank');
          url = url.href;
        }
        const made = await devtools((await up()).port, `/json/new?${encodeURIComponent(url)}`, 'PUT').catch(() => null);
        return { tab: tabsOf([made])[0] || refuse(502, 'tab_open_failed', 'the tab was not opened') };
      },
      async close_tab(id) {
        if (!TAB.test(id)) refuse(400, 'bad_target', 'not a tab');
        const o = await status();
        if (!o.running) refuse(404, 'browser_not_running', 'the browser is not running');
        await devtools(o.port, `/json/close/${id}`).catch((e) => refuse(e.status === 404 ? 404 : 502, 'tab_close_failed', 'the tab was not closed'));
        return { tab: null };
      },
    },
  };
};
