// The agents that have a Chat and their past conversations, for the New agent box and the button of the top bar (app/chat.js).
import { state } from './state.js';
import { boxNow } from './box-call.js';

let known = null;
export async function chatAgents() {
  if (!state.chatOn) return [];
  if (known) return known;
  const r = await boxNow('/api/chat/agents').catch(() => null);
  const d = r && r.ok ? await r.json().catch(() => null) : null;
  if (d && Array.isArray(d.agents)) known = d.agents;
  return known || [];
}
export async function pastChats(agent, cwd) {
  const r = await boxNow(`/api/chat/past?agent=${encodeURIComponent(agent)}&cwd=${encodeURIComponent(cwd)}`).catch(() => null);
  const d = r && r.ok ? await r.json().catch(() => null) : null;
  return (d && d.past) || [];
}
const VIEW_KEY = 'swarmbox-herdr-agent-view';
export const preferredView = () => { try { return localStorage.getItem(VIEW_KEY) === 'chat' ? 'chat' : 'terminal'; } catch (_) { return 'terminal'; } };
export const rememberView = (v) => { try { localStorage.setItem(VIEW_KEY, v); } catch (_) { /* a private window */ } };
/** The agents asked for already, at once; null before that. */
export const knownChatAgents = () => known;
