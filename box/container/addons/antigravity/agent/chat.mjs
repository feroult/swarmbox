// Antigravity in the Chat (docs/chat-mode.md): its own ACP server, `agy acp`, unmodified. What is not here is the protocol's (acp.mjs).
import { execFile, spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

const WINDOWS = { '5h': '5 hours', weekly: '7 days' };
const EXITED = /^Command exited with code -?\d+\.(?:\s*Command output:\r?\n)?/; // before the output of a command: the code is told apart
const PROVIDER_ERROR = /^\s*⚠ (?:agent executor error: (?:generating and executing: )?([\s\S]*)|((?:Individual quota reached|You've reached your [^\n]*(?:quota|limit))[\s\S]*))/;

export default ({ acp, usageText, env }) => {
  const home = env.HOME;
  // auto-approve is a flag of the process: changing it starts the process again
  const processMode = { id: 'bypass', name: 'Auto-approve', about: 'Never asks (the box is the sandbox)', role: 'bypass' };
  const modes = [
    { id: 'default', name: 'Ask', about: 'Asks before edits and commands', role: 'ask' },
    { id: 'accept-edits', name: 'Accept edits', about: 'Edits files without asking', role: 'edits' },
    { id: 'plan', name: 'Plan', about: 'Reads and plans, changes nothing', role: 'plan' },
    processMode,
  ];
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
  // The conversations of a folder: `agy conversations list` has those of every folder, with minutes only, so its ACP server is asked.
  const sessions = (cmd, cwd) => new Promise((resolve) => {
    const found = [];
    let rest = '';
    const p = spawn(cmd, ['acp'], { cwd, env, stdio: ['pipe', 'pipe', 'ignore'] });
    const done = () => { clearTimeout(late); p.kill(); resolve(found); };
    const late = setTimeout(done, 8000);
    const say = (id, method, params) => p.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id, method, params })}\n`);
    p.on('error', done);
    p.on('close', done);
    p.stdin.on('error', () => {});
    p.stdout.setEncoding('utf8');
    p.stdout.on('data', (d) => {
      const lines = (rest + d).split('\n');
      rest = lines.pop();
      for (const line of lines) {
        let m;
        try { m = JSON.parse(line); } catch (_) { continue; }
        if (m.id === undefined || m.method) continue;
        if (!m.result) { done(); return; }
        for (const c of m.result.sessions || []) if (c.cwd === cwd) found.push({ id: c.sessionId, title: String(c.title || '').trim(), at: Date.parse(c.updatedAt) || 0 });
        const cursor = m.result.nextCursor;
        if (m.id === 0 || (cursor && m.id < 10)) say(m.id + 1, 'session/list', { cwd, ...(cursor ? { cursor } : {}) });
        else { done(); return; }
      }
    });
    say(0, 'initialize', { protocolVersion: 1, clientCapabilities: {} });
  });
  return acp({
    commands: { usage: async (S, args, { cmd }) => usageText({ context: S.info.context, ...await quota(cmd, S.info.cwd) }) },
    modes,
    processMode,
    can: { images: true, cost: false, plan: false, helpers: false, steer: true },
    holds: (S) => S.asks.size > 0, // it refuses a message while it waits for an answer
    command: (S, launch) => ({ args: ['acp', ...(isBypass(S) ? launch.yolo : []), ...launch.mcp, ...launch.context] }),
    // Closed (chat/closed.mjs): its settings deny it a shell, the web and any write, and what they leave to be asked (a file outside its folder) the engine
    // refuses. It reads what its servers offer from its own folder, so reading itself is not denied. Measured with 1.6.4.
    closed(S, { profile, write, env: given }) {
      const calls = profile.servers.flatMap((s) => s.calls.map((c) => `\`${c}\` of \`${s.name}\``));
      const how = calls.length ? `\n\nWhat you can call, each with \`call_mcp_tool\` (\`ServerName\`, \`ToolName\`, \`Arguments\`): ${calls.join(', ')}. Never call a file, shell or browser function of your own: they are refused.` : '';
      const key = given.GEMINI_API_KEY || given.GOOGLE_API_KEY;
      write(path.join('.gemini', 'antigravity-cli', 'settings.json'), JSON.stringify({
        toolPermission: 'request-review', allowNonWorkspaceAccess: false, showFeedbackSurvey: false, ...(key ? { modelProvider: 'gemini' } : {}),
        permissions: { allow: profile.servers.flatMap((s) => s.calls.map((c) => `mcp(${s.name}/${c})`)), deny: ['write_file(*)', 'command(*)', 'read_url(*)', 'execute_url(*)', 'download_url(*)'] },
      }));
      return { args: ['acp', '--add-dir', path.dirname(write(path.join('rules', 'AGENTS.md'), profile.instructions + how))], env: {} };
    },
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
    errorIn: (text) => { const m = text.match(PROVIDER_ERROR); return m ? (m[1] || m[2] || '').trim() : ''; },
    toolPatch: (u, p) => {
      const { ServerName: server, ToolName: name, Arguments: input } = (u.name === 'call_mcp_tool' && u.rawInput) || {};
      if (server && name) return { name: `mcp__${server}__${name}`, title: name, input: input || {} };
      return p.output && EXITED.test(p.output) ? { output: p.output.replace(EXITED, '') } : null;
    },
    past: (cwd, cmd) => sessions(cmd, cwd),
    kept(S) {
      try { return fs.readdirSync(path.join(home, '.gemini', 'antigravity-cli', 'conversations')).some((f) => f.startsWith(S.info.nativeId)); } catch (_) { return false; }
    },
  });
};
