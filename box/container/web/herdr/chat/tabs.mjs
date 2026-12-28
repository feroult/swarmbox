// The engine's use of the tabs of the box: always the command swarmbox-tabs, as every other part of the box.
import { execFile } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

export function createTabs({ env = process.env, bin = env.SWARMBOX_CHAT_TABS_CMD || 'swarmbox-tabs' } = {}) {
  const bindings = path.join(env.SB_RUN_DIR || '/tmp/swarmbox', 'tabs');
  const call = (...args) => new Promise((resolve, reject) => {
    execFile(bin, args, { env, timeout: 20000, maxBuffer: 1 << 24 }, (err, out) => {
      let o = null;
      try { o = JSON.parse(out); } catch (_) {}
      if (o && !o.err) resolve(o);
      else reject(Object.assign(new Error((o && o.msg) || (err && err.message) || 'swarmbox-tabs gave no answer'), { code: (o && o.err) || 'tabs' }));
    });
  });
  const list = async () => { try { const l = await call('list'); return Array.isArray(l) ? l : null; } catch (_) { return null; } };
  // The conversation an agent shows in a tab, as the status line of the box wrote it down
  const bindingOf = (tab) => {
    if (!/^[A-Za-z0-9_.:@-]{1,64}$/.test(tab || '')) return {};
    try { return JSON.parse(fs.readFileSync(path.join(bindings, `${tab}.session.json`), 'utf8')) || {}; } catch (_) { return {}; }
  };
  const sessionOf = (tab) => String(bindingOf(tab).session_id || '');
  return {
    list,
    sessionOf,
    recordOf: (tab) => String(bindingOf(tab).transcript_path || ''), // the agent's own transcript of it
    async find(tab) { return ((await list()) || []).find((t) => t.tab === tab) || null; },
    // the tab that has this conversation open, or ''
    async holding(nativeId) {
      let names = [];
      try { names = fs.readdirSync(bindings).filter((f) => f.endsWith('.session.json') && !/^c\d+\./.test(f)); } catch (_) { return ''; }
      const said = names.map((f) => f.slice(0, -'.session.json'.length)).filter((t) => sessionOf(t) === nativeId);
      if (!said.length) return '';
      // the file stays after the agent ended in its tab: only a tab whose program is the agent counts
      const live = (await list()) || [];
      const row = live.find((t) => said.includes(t.tab) && t.agent && !/^-?(ba|z|da|fi)?sh$/.test(String(t.cmd || '').split('/').pop()));
      return row ? row.tab : '';
    },
    async open({ agent, cwd, title, args, yolo, chat, labels = {} }) {
      // the title goes as a label, with the source it has: --title would make every name one the user gave, which is never renamed
      const more = Object.entries({ ...labels, ...(title ? { 'swarmbox.title': title } : {}), 'swarmbox.chat': chat, 'swarmbox.persist': 'off' });
      const o = await call('open', '--agent', agent, '--cwd', cwd, '--agent-args', JSON.stringify(args), ...(yolo ? [] : ['--ask']),
        ...more.flatMap(([k, v]) => ['--label', `${k}=${v}`])); // in the background: the page that asked goes there by itself, and another device stays where it is
      return o.tab;
    },
    close: (tab) => call('close', tab),
  };
}
