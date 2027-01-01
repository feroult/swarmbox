// How an agent opens: in a Chat, for the ones that have it, or in its terminal (app/new-agent.js, app/chat.js).
import { state } from './state.js';

/** The agents a Chat can be begun with. One that is open is in the list also when the Chat is off: another client may have begun it. */
export const chatAgents = () => (state.chatOn ? state.agentReg.list.filter((a) => a.views.includes('chat')) : []);
const VIEW_KEY = 'swarmbox-herdr-agent-view';
export const preferredView = () => { try { return localStorage.getItem(VIEW_KEY) === 'terminal' ? 'terminal' : 'chat'; } catch (_) { return 'chat'; } };
export const rememberView = (v) => { try { localStorage.setItem(VIEW_KEY, v); } catch (_) { /* a private window */ } };
