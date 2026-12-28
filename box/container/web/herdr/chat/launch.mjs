// How the box starts an agent: its program, its auto-approve words, the box's MCP servers, the saved credential, the context of the
// repository and the trust of the folder. The rules are the shell function of the agent (swarmbox_agents.py, _sb_agent_run), the one
// every tab runs: here it is asked for the words instead of running them, so a chat and a tab can never differ.
import { execFile } from 'node:child_process';

const SCRIPT = 'eval "$(swarmbox-agents sh)" && "$1"';
const TIMEOUT_MS = 60000; // the first context of a repository may take the sysop some seconds

export function wordsOf(out) {
  const w = out.split('\0').slice(0, -1);
  let at = 1;
  const list = () => { const n = Number(w[at]); at += 1 + n; return w.slice(at - n, at); };
  const env = Object.fromEntries(list().map((x) => [x.slice(0, x.indexOf('=')), x.slice(x.indexOf('=') + 1)]));
  const o = { cmd: w[0], env, yolo: list(), mcp: list(), context: list() };
  if (!o.cmd || at !== w.length) throw new Error('the launch words of the agent were not understood');
  return o;
}

// launchOf(agent, { cwd, yolo, env, chat, context }) -> { cmd, env, yolo, mcp, context }
export function launchOf(agent, { cwd, yolo, env = process.env, chat = '', context = true }) {
  const own = { ...env, SWARMBOX_LAUNCH_WORDS: '1', SWARMBOX_YOLO: yolo ? '1' : '0', SWARMBOX_WORKTREE_GUARD: '0', HC_TERMINAL_ID: chat, ...(context ? {} : { SWARMBOX_CONTEXT: '0' }) };
  return new Promise((resolve, reject) => {
    execFile('bash', ['-c', SCRIPT, 'swarmbox-chat', agent.cmd], { cwd, env: own, timeout: TIMEOUT_MS, maxBuffer: 1 << 24 }, (err, out, stderr) => {
      try {
        if (err) throw new Error(String(stderr || err.message).trim().split('\n').pop());
        resolve(wordsOf(out));
      } catch (e) { reject(e); }
    });
  });
}
