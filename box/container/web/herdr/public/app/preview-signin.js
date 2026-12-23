// The sign-in of a preview shown in the page panel (page-panel.js). Through a tunnel or a cloud a login stands in front of the box,
// and it is kept per address: signed in at the Studio is not signed in at the preview. In a frame that login cannot be done (its page
// refuses every frame, and Safari keeps its cookies from it), so the preview was a blank page.
//
// checkFrame asks the box, in a hidden frame of the preview's address: PREVIEW_FRAME_PATH (preview-proxy.mjs) answers a page that only
// says it is there. No word from it means that something in front of the box took the request. The hidden frame has no origin of its own
// (sandbox without allow-same-origin), so a service worker of the preview's app never answers in the box's place.
//
// startSignIn leaves the Studio for PREVIEW_RETURN_PATH of the preview: at the top of the window the login can be done, and once past it
// the box sends the window back to the Studio with ?preview=signed-in, where takeReturn gives back the preview to open again.

export const PREVIEW_FRAME_PATH = '/__swarmbox/frame';
export const PREVIEW_RETURN_PATH = '/__swarmbox/return';
export const RETURN_KEY = 'swarmbox-preview-return';
// The word of the hidden frame is sent before its `load`, by another process: it may come a little after.
export const WORD_GRACE_MS = 700;
export const CHECK_TIMEOUT_MS = 8000;       // under the panel's own load timeout
export const RETURN_MAX_AGE_MS = 15 * 60000; // a login with a code by e-mail takes minutes

const parse = (url) => { try { return new URL(url); } catch (_) { return null; } };

// At home (http://<name>.localhost:7681) no login stands in front of the box
export function mayNeedSignIn(url) {
  const u = parse(url);
  return Boolean(u && u.protocol === 'https:' && u.hostname !== 'localhost' && !u.hostname.endsWith('.localhost'));
}

// checkFrame(url, host, done): done('in') when the preview's address answers in a frame, done('out') when something else did,
// done('unknown') when nothing did in time. Returns a function that gives up without a word.
export function checkFrame(url, host, done) {
  const u = parse(url);
  if (!u || !host || typeof host.append !== 'function') {
    done('unknown');
    return () => {};
  }
  const frame = document.createElement('iframe');
  frame.hidden = true;
  frame.tabIndex = -1;
  frame.setAttribute('aria-hidden', 'true');
  frame.setAttribute('sandbox', 'allow-scripts');
  frame.referrerPolicy = 'strict-origin';
  let grace = null;
  let timer = null;
  const stop = () => {
    clearTimeout(grace);
    clearTimeout(timer);
    window.removeEventListener('message', onMessage);
    frame.remove();
  };
  const end = (word) => { stop(); done(word); };
  function onMessage(ev) {
    if (ev.source === frame.contentWindow && ev.data && ev.data.type === 'swarmbox:preview-frame') end('in');
  }
  window.addEventListener('message', onMessage);
  frame.addEventListener('load', () => {
    clearTimeout(grace);
    grace = setTimeout(() => end('out'), WORD_GRACE_MS);
  });
  timer = setTimeout(() => end('unknown'), CHECK_TIMEOUT_MS);
  frame.src = u.origin + PREVIEW_FRAME_PATH;
  host.append(frame);
  return stop;
}

// startSignIn({ url, title, panel }): `panel` is where the preview was shown ('site' the link sheet, 'previews' the gallery's panel)
export function startSignIn(preview, loc = location) {
  const u = parse(preview.url);
  if (!u) return;
  try { localStorage.setItem(RETURN_KEY, JSON.stringify({ ...preview, at: Date.now() })); } catch (_) { /* back to the Studio alone */ }
  loc.assign(`${u.origin}${PREVIEW_RETURN_PATH}?studio=${encodeURIComponent(loc.host)}`);
}

// takeReturn(): on the Studio's start, the preview whose sign-in just ended ({ url, title, panel }), else null. The address loses
// its ?preview=signed-in, so a reload does not open it again.
export function takeReturn(loc = location, hist = history) {
  const u = parse(loc.href);
  if (!u || u.searchParams.get('preview') !== 'signed-in') return null;
  u.searchParams.delete('preview');
  try { hist.replaceState(hist.state, '', u.pathname + u.search + u.hash); } catch (_) { /* the address stays as it is */ }
  let rec = null;
  try {
    rec = JSON.parse(localStorage.getItem(RETURN_KEY));
    localStorage.removeItem(RETURN_KEY);
  } catch (_) { /* no storage: nothing to open */ }
  const age = rec ? Date.now() - rec.at : NaN;
  if (!(age >= 0 && age < RETURN_MAX_AGE_MS) || typeof rec.url !== 'string') return null;
  return { url: rec.url, title: String(rec.title || ''), panel: rec.panel === 'previews' ? 'previews' : 'site' };
}
