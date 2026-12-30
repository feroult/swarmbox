// The connection of one conversation of the Chat (contracts/box-v1, the channel `conversation`): it goes on from the last change the page saw, comes back
// by itself, and notices one that died without a word. It knows nothing of what the changes say.
const RETRY_MS = [500, 1000, 2000, 4000, 8000, 15000];
const ASK_MS = 8000;            // nothing came for this long: is it alive? It answers at once
const SILENT_MS = 20000;        // and this long is dead
const SAY_LOST_MS = 1500;       // a connection lost for less than this is not told

/**
 * after() -> the cursor of what the page has, or null; take(o): the conversation, or changes of it; lost() and found(): told once each;
 * gone(): the conversation is no more, and nothing is tried again.
 */
export function createChatSocket(session, { after, take, lost, found, gone }) {
  let ws = null;
  let over = false;
  let tries = 0;
  let retryTimer = null;
  let lostTimer = null;
  let told = false;
  let heardAt = 0;
  let watch = null;

  function open() {
    clearTimeout(retryTimer);
    if (ws || over) return;
    const s = new WebSocket(`${location.protocol === 'https:' ? 'wss:' : 'ws:'}//${location.host}/box/v1/listen`);
    ws = s;
    heardAt = Date.now();
    watch ||= setInterval(look, 2000);
    s.onopen = () => s.send(JSON.stringify({ op: 'listen', id: 'chat', channel: 'conversation', session_id: session, after: after() }));
    s.onmessage = (e) => {
      if (ws !== s) return;
      heardAt = Date.now();
      const o = JSON.parse(e.data);
      if (o.op === 'refused') {
        if (o.error.code !== 'not_found') { drop(); again(); return; } // the engine starts again: so does this
        over = true;
        close();
        gone();
        return;
      }
      if (o.op !== 'unlistened') take(o);
      tries = 0;
      back();
    };
    s.onclose = () => { if (ws === s) { ws = null; again(); } };
  }
  function drop() {
    const s = ws;
    ws = null;
    if (!s) return;
    s.onopen = s.onmessage = s.onclose = null;
    s.close();
  }
  function again() {
    lostTimer ||= setTimeout(() => { told = true; lost(); }, SAY_LOST_MS);
    clearTimeout(retryTimer);
    retryTimer = setTimeout(open, RETRY_MS[Math.min(tries++, RETRY_MS.length - 1)]);
  }
  // A phone that changes network leaves a connection open that carries nothing, and the browser may not say so for minutes
  function look() {
    const silent = Date.now() - heardAt;
    if (!ws || document.hidden || silent < ASK_MS) return;
    if (silent < SILENT_MS) { if (ws.readyState === 1) ws.send('{"op":"unlisten","id":"alive"}'); return; }
    drop();
    again();
  }
  function back() {
    clearTimeout(lostTimer);
    lostTimer = null;
    if (told) { told = false; found(); }
  }
  function close() {
    clearTimeout(retryTimer);
    clearInterval(watch);
    watch = null;
    back();
    drop();
  }
  return {
    open,
    close,
    // back from the background: the connection may be dead without a word, and going on from a cursor costs nothing
    revive() { close(); tries = 0; open(); },
    get lost() { return told; },
  };
}
