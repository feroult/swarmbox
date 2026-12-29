// Which permission of a device a call needs, and which calls need the person themselves (contracts/gateway-v1). A call that changes something and is not
// here is `manage`: what is new in an API is closed until somebody opens it.
import { Refusal } from '../api/refusal.mjs';

const OF_BOT = new Set(['threads', 'routines', 'memory', 'repositories', 'summaries']);
const OWN = { files: 'talk', clients: 'talk', traces: 'see' }; // a picture for an agent, how this client is arranged, what it says of itself
const FILES = new Set(['worktrees/diff', 'stacks/review']); // they show what is in the files

/** A word to the agent of a worktree, and no more: a commit that is also merged is not one. */
const toldToAgent = (b) => Boolean(b) && ((b.action === 'commit' && !(b.args && b.args.then)) || b.action === 'resolve' || b.action === 'cancel_merge');

/**
 * `parts`: the words of the address after /v1. `ask`: what a bot asks, whose risk must be known before it is allowed: [bot, ask]. `shell`: the session to
 * look at: to write in a plain shell is to type in a terminal.
 */
export function rightOf({ block, method: asked, parts: [kind = '', id = '', what = ''], body }) {
  const method = asked === 'HEAD' ? 'GET' : asked;
  if (block === 'voice') return { permission: method === 'GET' ? 'see' : 'talk' };
  if (block === 'box' && kind === 'sessions' && what === 'terminal' || block === 'box' && kind === 'browser' && id === 'picture') return { permission: 'terminals' }; // their sockets type too
  if (method === 'GET') return { permission: block === 'box' && (kind === 'files' || FILES.has(`${kind}/${id}`)) ? 'files' : 'see' };
  if (block === 'box') {
    if (Object.hasOwn(OWN, kind)) return { permission: OWN[kind] };
    if (kind === 'screens') return { permission: 'terminals' };
    if (kind === 'worktrees' && id === 'actions' && toldToAgent(body)) return { permission: 'talk' };
    if (kind !== 'sessions') return { permission: 'manage' };
    if (!id) return { permission: body && body.agent === null ? 'terminals' : 'talk' };
    return { permission: 'talk', shell: what === 'messages' ? id : null };
  }
  if (kind !== 'bots' || !id) return { permission: 'manage' };
  if (what === 'answers' && body && body.decision !== undefined) return { permission: 'approve', ask: body.decision === 'deny' ? null : [id, body.ask_id] };
  return { permission: what === 'answers' || OF_BOT.has(what) ? 'talk' : 'manage' };
}

/** What nobody outside may ask, paired or not: a session as a service of the box opens it. */
export function mustBeInside({ block, method, parts, body }) {
  if (block === 'box' && method === 'POST' && parts[0] === 'sessions' && parts.length === 1 && body && (body.owner || body.profile)) throw new Refusal('forbidden', 'only a service of the box opens a session like this', 403);
}

/** Refuses what `device` may not do. `risk(bot, ask)` and `isShell(session)` ask the blocks. */
export async function judge(call, { device, confirmed }, { risk, isShell }) {
  const has = (p) => { if (!device.permissions.includes(p)) throw new Refusal('forbidden', `this device may not do that: it has not the permission ${p}`, 403); };
  has('see');
  const { permission, ask, shell } = rightOf(call);
  has(permission);
  if (shell && !device.permissions.includes('terminals') && await isShell(shell)) has('terminals');
  const careful = (permission === 'manage' && call.method !== 'GET') || (ask && !confirmed && await risk(...ask) === 'high');
  if (careful && !confirmed) throw new Refusal('confirmation_needed', 'the person must confirm this on the device', 403);
}
