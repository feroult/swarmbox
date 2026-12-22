// The composer's send (G52, tests/fast/test_composer_send.py): what the user typed leaves the box only once the Sysop took it.
//   - the text is cleared after a 2xx, never before; words typed while the request was out stay (only the sent part goes);
//   - a failure keeps the text, puts the cursor at its end and shows the inline line "Not sent · <reason>" with Retry, until a send
//     works or the user changes the text;
//   - one request at a time: the send buttons are disabled while it is out, and a second press does nothing;
//   - a box that is away is no failure: post waits for it (box-call.js), the connection card says so, and its Cancel is one.
// post(goal) answers { ok, reason } (reason: the words of the failure, in the page language). The elements are plain objects in the
// tests: input { value, disabled, setSelectionRange }, line { hidden }, lineText { textContent }, buttons [{ disabled }].
export function composerSender({ input, line, lineText, buttons = () => [], post, head = () => 'Not sent' }) {
  let pending = false;
  let unsent = null;

  function setPending(on) {
    pending = on;
    // a composer the panel turned off (sysop down) keeps its buttons off: the input says so
    for (const b of buttons()) if (b) b.disabled = on || Boolean(input.disabled);
  }

  function hide() {
    unsent = null;
    if (line) line.hidden = true;
    if (lineText) lineText.textContent = '';
  }

  async function send() {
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

  return {
    send: () => send(),
    retry: () => send(),
    edited,
    get pending() { return pending; },
    get unsent() { return unsent; },
  };
}
