// How the box starts an agent: its program, its auto-approve words, the box's MCP servers, the saved credential, the context of the
// repository and the trust of the folder. The rules are the shell function of the agent (swarmbox_agents.py, _sb_agent_run), the one
// every tab runs: here it is asked for the words instead of running them, so a chat and a tab can never differ.
import { execFile } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const SCRIPT = 'eval "$(swarmbox-agents sh)" && "$1"';
const SHELL_SCRIPT = 'eval "$(swarmbox-agents sh)" && source "$2" && "$1"';
const TIMEOUT_MS = 60000; // the first context of a repository may take the sysop some seconds

// the environment of an agent: the box's own programs are not on its PATH
export function outside(env) {
  const own = env.SWARMBOX_BIN_DIR || '/usr/local/lib/swarmbox/bin';
  return { ...env, PATH: (env.PATH || '/usr/bin:/bin').split(':').filter((d) => d !== own).join(':') };
}

export function wordsOf(out) {
  const w = out.split('\0').slice(0, -1);
  let at = 1;
  const list = () => { const n = Number(w[at]); at += 1 + n; return w.slice(at - n, at); };
  const env = Object.fromEntries(list().map((x) => [x.slice(0, x.indexOf('=')), x.slice(x.indexOf('=') + 1)]));
  const o = { cmd: w[0], env, yolo: list(), mcp: list(), context: list() };
  if (!o.cmd || at !== w.length) throw new Error('the launch words of the agent were not understood');
  return o;
}

function shellHookOf(agent) {
  if (!agent || !agent.dir) return '';
  for (const cand of [path.join(agent.dir, 'shell.sh'), path.join(path.dirname(agent.dir), 'shell.sh')]) {
    try { if (fs.statSync(cand).isFile()) return cand; } catch (_) {}
  }
  return '';
}

// launchOf(agent, { cwd, yolo, env, chat, context }) -> { cmd, env, yolo, mcp, context }
export function launchOf(agent, { cwd, yolo, env = process.env, chat = '', context = true }) {
  const own = { ...env, SWARMBOX_LAUNCH_WORDS: '1', SWARMBOX_YOLO: yolo ? '1' : '0', SWARMBOX_WORKTREE_GUARD: '0', HC_TERMINAL_ID: chat, ...(context ? {} : { SWARMBOX_CONTEXT: '0' }) };
  const hook = shellHookOf(agent);
  if (!hook) {
    return new Promise((resolve, reject) => {
      execFile('bash', ['-c', SCRIPT, 'swarmbox-chat', agent.cmd], { cwd, env: own, timeout: TIMEOUT_MS, maxBuffer: 1 << 24 }, (err, out, stderr) => {
        try {
          if (err) throw new Error(String(stderr || err.message).trim().split('\n').pop());
          resolve(wordsOf(out));
        } catch (e) { reject(e); }
      });
    });
  }
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'sb-launch-'));
  const stub = path.join(tmp, path.basename(agent.cmd));
  const capture = [
    `#!${process.execPath}`,
    'const base = new Set(JSON.parse(process.env._SB_BASE_KEYS));',
    "const skip = new Set(['_SB_BASE_KEYS', '_SB_CMD', '_', 'SHLVL', 'OLDPWD', 'PWD']);",
    'const env = Object.entries(process.env).filter(([k]) => !base.has(k) && !skip.has(k)).map(([k, v]) => `${k}=${v}`);',
    "const yolo = process.env.SWARMBOX_YOLO === '0' ? [] : process.argv.slice(2).filter((a) => a !== '--standalone');",
    "process.stdout.write(`${[process.env._SB_CMD, String(env.length), ...env, String(yolo.length), ...yolo, '0', '0'].join('\\0')}\\0`);",
  ].join('\n');
  fs.writeFileSync(stub, `${capture}\n`, { mode: 0o755 });
  const runEnv = { ...own, PATH: `${tmp}:${own.PATH || '/usr/bin:/bin'}`, _SB_BASE_KEYS: JSON.stringify(Object.keys(own)), _SB_CMD: agent.cmd };
  return new Promise((resolve, reject) => {
    execFile('bash', ['-c', SHELL_SCRIPT, 'swarmbox-chat', agent.cmd, hook], { cwd, env: runEnv, timeout: TIMEOUT_MS, maxBuffer: 1 << 24 }, (err, out, stderr) => {
      fs.rmSync(tmp, { recursive: true, force: true });
      try {
        if (err) throw new Error(String(stderr || err.message).trim().split('\n').pop());
        resolve(wordsOf(out));
      } catch (e) { reject(e); }
    });
  });
}
