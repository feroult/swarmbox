// Where a person comes back to after signing in to an MCP server (box/docs/mcp.md): the authorization server sends the browser here, and the
// core ends the sign-in. Settings > MCP of the Studio hears of it on the channel; this page closes itself when it was opened as a popup.
import { actGroup } from './app/box-api.js';
import { applyI18n, t } from './app/i18n.js';
import { followTheme } from './app/page-theme.js';

const ENDS_MS = 1200;

/** The answer the address carries, as the core's `login_finish` takes it. */
export function answerOf(search) {
  const q = new URLSearchParams(search);
  const one = (k) => q.get(k) || '';
  return { state: one('state'), code: one('code'), issuer: one('iss'), error: one('error'), error_description: one('error_description') };
}

async function finish(main) {
  const answer = answerOf(location.search);
  history.replaceState(null, '', location.pathname); // the code is used once, and stays in no history
  let name = '';
  let failed = '';
  try { name = (await actGroup('mcp', 'login_finish', '', answer)).result?.name || ''; } catch (err) { failed = err.message; }
  main.classList.add(failed ? 'is-bad' : 'is-ok');
  main.querySelector('h1').textContent = t(failed ? 'settings.mcp_back_failed' : 'settings.mcp_back_done');
  main.querySelector('p').textContent = failed || t('settings.mcp_back_text', { name });
  try {
    const ch = new BroadcastChannel('swarmbox-mcp');
    ch.postMessage({ type: 'mcp-login', ok: !failed, name });
    ch.close();
  } catch (_) { /* an old browser: the Settings page polls */ }
  if (!failed) setTimeout(() => window.close(), ENDS_MS); // nothing when it is not a popup
}

if (typeof document !== 'undefined') {
  followTheme();
  applyI18n(document);
  finish(document.getElementById('mcp-result'));
}
