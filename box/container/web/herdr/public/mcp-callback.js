// The page the browser lands on after an MCP server's authorization (routes-mcp.mjs): it tells the Settings page of this Studio
// (Settings > MCP listens on the channel) and closes itself when it was opened as a popup; else its link leads back.
(() => {
  const node = document.getElementById('mcp-result');
  if (!node) return;
  const msg = { type: 'mcp-login', ok: node.dataset.ok === '1', name: node.dataset.name || '' };
  try {
    const ch = new BroadcastChannel('swarmbox-mcp');
    ch.postMessage(msg);
    ch.close();
  } catch (_) { /* an old browser: the Settings page polls */ }
  if (msg.ok) setTimeout(() => { try { window.close(); } catch (_) { /* not a popup */ } }, 1200);
})();
