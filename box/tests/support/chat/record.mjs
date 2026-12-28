// Makes a recording for the fast tests from a log of the conformance suite: the same messages, with long lists cut and this computer's
// paths replaced.  KEEP=1 SWARMBOX_TEST_CHAT_TRIM_BYTES=999999999 sh real.sh AGENT, then: node record.mjs WORLD/state/swarmbox/chat/closed/c1/log.jsonl WORLD > ../fixtures/chat/NAME.jsonl
import fs from 'node:fs';

const [, , file, world] = process.argv;
const LISTS = new Set(['commands', 'models', 'availableModels', 'availableCommands', 'options', 'tools', 'slash_commands', 'skills', 'agents', 'plugins', 'categories', 'mcp_servers']);
const cut = (v, k) => {
  if (Array.isArray(v)) return (LISTS.has(k) && v.length > 4 ? v.slice(0, 4) : v).map((x) => cut(x));
  if (v && typeof v === 'object') return Object.fromEntries(Object.entries(v).filter(([n]) => !['account', 'memory_paths', 'gridRows', 'messageBreakdown'].includes(n)).map(([n, x]) => [n, cut(x, n)]));
  return typeof v === 'string' && v.length > 1500 ? v.slice(0, 1500) : v;
};
for (const l of fs.readFileSync(file, 'utf8').split('\n').filter(Boolean)) {
  const m = JSON.parse(l);
  if (m.d === 'o' && ['command_lifecycle', 'rate_limit_event'].includes(m.v.type)) continue;
  console.log(JSON.stringify(cut(m)).replaceAll(world, '/world').replaceAll(process.env.USER || '\0', 'agent'));
}
