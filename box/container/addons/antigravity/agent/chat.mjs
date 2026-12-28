// Antigravity in the Chat (docs/chat-mode.md): its own ACP server, `agy acp`, unmodified. What is not here is the protocol's (acp.mjs).
import { execFile, execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

const WINDOWS = { '5h': '5 hours', weekly: '7 days' };
const LIST_LINE = /^([0-9a-f-]{36})\s+\S+ \S+\s+(\S+ \S+)\s+\S+\s+(.*)$/; // id, created, updated, steps, title

export default ({ acp, usageText, env }) => {
  const home = env.HOME;
  // auto-approve is a flag of the process: changing it starts the process again
  const processMode = { id: 'bypass', name: 'Auto-approve', about: 'Never asks (the box is the sandbox)', role: 'bypass' };
  const isBypass = (S) => S.info.mode === processMode.id;
  // What the account has left: its own subcommand, so no conversation is made or changed. With an API key it says that there is no quota.
  const quota = (cmd, cwd) => new Promise((resolve) => {
    execFile(cmd, ['usage', '--json'], { cwd, env, encoding: 'utf8', timeout: 15000 }, (err, out, stderr) => {
      try {
        const { groups } = JSON.parse(out).command.data;
        resolve({ limits: groups.flatMap((g) => g.buckets.map((b) => ({
          name: `${g.name}, ${WINDOWS[b.window] || b.name}`, used: 1 - b.remaining_fraction, resets: Date.parse(b.reset_time) || null,
        }))) });
      } catch (_) { resolve({ note: String(stderr || (err && err.message) || 'The quota could not be read.').trim().split('\n')[0].replace(/^error: /, '') }); }
    });
  });
  return acp({
    commands: { usage: async (S, args, { cmd }) => usageText({ context: S.info.context, ...await quota(cmd, S.info.cwd) }) },
    processMode,
    can: { images: true, cost: false, plan: false, helpers: false },
    command: (S, launch) => ({ args: ['acp', ...(isBypass(S) ? launch.yolo : []), ...launch.mcp, ...launch.context] }),
    terminal: (S) => ({ yolo: isBypass(S), args: S.info.nativeId ? ['--conversation', S.info.nativeId] : [] }),
    authMethod: (methods) => {
      const has = (id) => methods.some((m) => m.id === id);
      if (env.GEMINI_API_KEY && has('gemini-api-key')) return 'gemini-api-key';
      return has('oauth-personal') ? 'oauth-personal' : methods.length ? methods[0].id : null;
    },
    kindOf: (u) => {
      if (u.name === 'ask_question') return 'question';
      if (u.name === 'call_mcp_tool') return 'mcp';
      return /subagent/.test(u.name || '') ? 'agent' : u.kind;
    },
    askedIn: (u) => (u.name === 'ask_question' && u.rawInput && Array.isArray(u.rawInput.questions) ? u.rawInput.questions.map((q) => ({ text: String(q.question || '') })) : null),
    errorIn: (text) => (text.match(/^\s*⚠ agent executor error: (?:generating and executing: )?([\s\S]*)/) || [])[1]?.trim() || '',
    past(cwd, cmd) {
      let out = '';
      try { out = execFileSync(cmd, ['conversations', 'list'], { cwd, encoding: 'utf8', timeout: 8000, stdio: ['ignore', 'pipe', 'ignore'] }); } catch (_) { return []; }
      return out.split('\n').map((l) => l.match(LIST_LINE)).filter(Boolean)
        .map((m) => ({ id: m[1], title: m[3].trim(), at: Date.parse(`${m[2].replace(' ', 'T')}Z`) || 0 }));
    },
    kept(S) {
      try { return fs.readdirSync(path.join(home, '.gemini', 'antigravity-cli', 'conversations')).some((f) => f.startsWith(S.info.nativeId)); } catch (_) { return false; }
    },
  });
};
