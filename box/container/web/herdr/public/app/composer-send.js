// The composer's send (G52, tests/fast/test_composer_send.py): what the user typed leaves the box only once the Sysop took it.
//   - the text is cleared after a 2xx, never before; words typed while the request was out stay (only the sent part goes);
//   - a failure keeps the text, puts the cursor at its end and shows the inline line "Not sent · <reason>" with Retry, until a send
//     works or the user changes the text;
//   - one request at a time: the send buttons are disabled while it is out, and a second press does nothing;
//   - a failure for want of a connection is sent again once by itself when the connection is back (online(), G62), if the text is
//     still the one that failed: the line never keeps saying "No connection" once there is one.
// post(goal) answers { ok, reason, offline } (reason: the words of the failure, in the page language). The elements are plain objects in the
// tests: input { value, disabled, setSelectionRange }, line { hidden }, lineText { textContent }, buttons [{ disabled }].
export function composerSender({ input, line, lineText, buttons = () => [], post, head = () => 'Not sent' }) {
  let pending = false;
  let unsent = null;
  let offline = false; // the kept failure was for want of a connection, and it has not been sent again by itself yet

  function setPending(on) {
    pending = on;
    // a composer the panel turned off (sysop down) keeps its buttons off: the input says so
    for (const b of buttons()) if (b) b.disabled = on || Boolean(input.disabled);
  }

  function hide() {
    unsent = null;
    offline = false;
    if (line) line.hidden = true;
    if (lineText) lineText.textContent = '';
  }

  async function send(auto = false) {
    if (pending) return false;
    const raw = input.value;
    const goal = raw.trim();
    if (!goal) return false;
    setPending(true);
    let r;
    try {
      r = await post(goal);
    } catch (_) {
      r = { ok: false, reason: '' };
    } finally {
      setPending(false);
    }
    if (r && r.ok) {
      hide();
      const now = input.value;
      if (now === raw) input.value = '';
      else if (now.startsWith(raw)) input.value = now.slice(raw.length).replace(/^\s+/, '');
      return true;
    }
    unsent = input.value;
    // an automatic resend that failed again does not loop: the next one waits for the user's Retry
    offline = Boolean(r && r.offline) && !auto;
    if (lineText) lineText.textContent = r && r.reason ? `${head()} · ${r.reason}` : head();
    if (line) line.hidden = false;
    const end = input.value.length;
    if (typeof input.setSelectionRange === 'function') {
      try { input.setSelectionRange(end, end); } catch (_) { /* a detached input */ }
    }
    return false;
  }

  // the input event: a changed text is a new draft, so the old failure no longer speaks for it
  function edited() {
    if (unsent !== null && input.value !== unsent) hide();
  }

  // the connection is back: a text kept for want of one goes once by itself
  function online() {
    if (!offline || pending || unsent === null || input.value !== unsent) return Promise.resolve(false);
    offline = false;
    return send(true);
  }

  return {
    send: () => send(),
    retry: () => send(),
    online,
    edited,
    get pending() { return pending; },
    get unsent() { return unsent; },
  };
}
