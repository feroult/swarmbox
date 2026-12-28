// The connection of one conversation of the Chat (docs/chat-mode.md): it goes on from the number of the last change the page saw, comes
// back by itself, and notices one that died without a word. It knows nothing of what the changes say.
const RETRY_MS = [500, 1000, 2000, 4000, 8000, 15000];
const SILENT_MS = 20000;        // the gateway says something every 8 s (routes-chat.mjs): a connection silent for this long is dead
const SAY_LOST_MS = 1500;       // a connection lost for less than this is not told

/**
 * query() -> what to ask for (`after` and `boot` once something was read); take(o): one change; lost() and found(): told once each;
 * gone(): the conversation is no more, and nothing is tried again.
 */
export function createChatSocket(address, { query, take, lost, found, gone }) {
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
    const s = new WebSocket(`${location.protocol === 'https:' ? 'wss:' : 'ws:'}//${location.host}/ws/chat/${address}?${new URLSearchParams(query())}`);
    ws = s;
    heardAt = Date.now();
    watch ||= setInterval(notHeard, 2000);
    s.onmessage = (e) => {
      if (ws !== s) return;
      heardAt = Date.now();
      let o;
      try { o = JSON.parse(e.data); } catch (_) { return; }
      if (o.op === 'beat') return;
      take(o);
      if (o.op === 'hello') { tries = 0; back(); }
    };
    s.onclose = (e) => {
      if (ws !== s) return;
      ws = null;
      if (e.code === 4404) { over = true; close(); gone(); return; }
      again();
    };
  }
  function drop() {
    const s = ws;
    ws = null;
    if (!s) return;
    s.onmessage = s.onclose = null;
    s.close();
  }
  function again() {
    lostTimer ||= setTimeout(() => { told = true; lost(); }, SAY_LOST_MS);
    retryTimer = setTimeout(open, RETRY_MS[Math.min(tries++, RETRY_MS.length - 1)]);
  }
  // A phone that changes network leaves a connection open that carries nothing, and the browser may not say so for minutes
  function notHeard() {
    if (!ws || document.hidden || Date.now() - heardAt < SILENT_MS) return;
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
    // back from the background: the connection may be dead without a word, and going on from a number costs nothing
    revive() { close(); tries = 0; open(); },
    get lost() { return told; },
  };
}
