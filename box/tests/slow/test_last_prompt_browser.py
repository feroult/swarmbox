"""The last-prompt bar across a dropped terminal socket, an offline terminal, a new page and a woken session (docs/last-prompt.md).

A prompt the agent gets is one the server keeps, and one it never gets is not shown: typed while the tab's PTY socket reconnects, the
keys wait for the socket and so does the prompt; typed while the terminal is offline, the keys are dropped and so is the prompt. A page
opened later shows the server's newest prompt, and a session parked and resumed (a new terminal) keeps its prompts.

The stack (tests/support/studio_support.py) shares nothing with the box it runs in. The agent tab runs a fake `claude` that reads lines
at a `❯ ` prompt and answers `ok: <line>`. The page wraps WebSocket so the test can close the tab's PTY socket, and send its reconnects
to a closed port to keep the terminal offline (its keys are dropped then, never queued). Needs SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh sets it); skips when hc, node, chromium
or node_modules are missing.
"""
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import studio_support  # noqa: E402

REAL = os.environ.get("SWARMBOX_TEST_REAL") == "1"
MISSING = studio_support.missing()
FAKE_CLAUDE = "#!/bin/bash\nwhile IFS= read -r -e -p $'\\xe2\\x9d\\xaf ' l; do echo \"ok: $l\"; done\n"
INIT = r"""
try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); localStorage.setItem('swarmbox-herdr-auth-dismissed', '1'); } catch (_) {}
(() => {
  const Real = window.WebSocket;
  window.__pty = [];
  window.__blockPty = false;
  window.WebSocket = function (url, p) {
    let u = String(url);
    const pty = u.includes('/terminal');
    // refused by the server, as in an outage: an address the page's CSP refuses gives an error and no close, so nothing would try again
    if (pty && window.__blockPty) u = 'ws://' + location.host + '/box/v1/no-such';
    const ws = p === undefined ? new Real(u) : new Real(u, p);
    if (pty) window.__pty.push(ws);
    return ws;
  };
  window.WebSocket.prototype = Real.prototype;
  Object.assign(window.WebSocket, { CONNECTING: 0, OPEN: 1, CLOSING: 2, CLOSED: 3 });
})();
"""
CLOSE_PTY = "window.__pty.filter((w) => w.readyState === 1).forEach((w) => w.close()); true"
# the newest prompt of the list under the clock, opened for the look and closed again
NEWEST = "(() => { const b = document.getElementById('btn-asked'); b.click(); const t = document.querySelector('.ask-hist-text')?.textContent; b.click(); return t; })()"


@unittest.skipUnless(REAL, "starts a real herdr-core and Chromium: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class TheLastPromptKeepsWhatTheAgentGot(unittest.TestCase):
    def setUp(self):
        self.stack = studio_support.StudioStack(tabs=("shell",))
        self.addCleanup(self.stack.stop)
        self.stack.start()
        home = self.stack.env["HOME"]
        fake = os.path.join(home, "fakebin")
        os.makedirs(fake)
        with open(os.path.join(fake, "claude"), "w") as f:
            f.write(FAKE_CLAUDE)
        os.chmod(os.path.join(fake, "claude"), 0o755)
        # /etc/profile would put the box's real claude back on PATH: the stack's login profile puts the fake first
        with open(os.path.join(home, ".bash_profile"), "w") as f:
            f.write("export PATH=%s:%s\n" % (fake, self.stack.env["PATH"]))
        self.addr = self.stack.open("claude", os.path.join(self.stack.dir, "work"))["tab"]
        self.page = self.open_page()
        self.wait(lambda: "\u276f" in self.screen(), "the fake agent's prompt")

    def open_page(self):
        page = self.stack.browser.new_page()
        self.addCleanup(page.close)
        page.add_init_script(INIT)
        page.navigate(self.stack.url + "/")
        page.wait_for("document.querySelector('#btn-asked')?.hidden === false", 15, "the clock of the earlier prompts")
        return page

    def screen(self, addr=None):
        return self.stack._hc("read", addr or self.addr).stdout.decode("utf-8", "replace")

    def prompts(self, addr=None):
        return [p["text"] for p in self.stack.group("screens/asked?session=" + self.stack.session_at(addr or self.addr))["requests"]]

    def wait(self, fn, what, seconds=20):
        if not studio_support.wait_until(fn, seconds, 0.1):
            self.fail("timed out waiting for %s" % what)

    def type_prompt(self, text):
        self.page.eval("document.querySelector('.term-pane[data-addr=%s] textarea').focus(); true" % json.dumps(self.addr))
        self.page.send("Input.insertText", {"text": text})
        self.page.key("Enter")

    def test_a_prompt_typed_while_the_socket_reconnects_reaches_the_agent_and_the_server(self):
        # its reconnect fails once, so the keys are typed with no socket open (well before the terminal is shown offline)
        self.page.eval("window.__blockPty = true; " + CLOSE_PTY)
        self.type_prompt("pedido no blip")
        self.page.eval("window.__blockPty = false; true")
        self.wait(lambda: "ok: pedido no blip" in self.screen(), "the agent's answer")
        self.wait(lambda: self.prompts() == ["pedido no blip"], "the prompt on the server")
        self.page.wait_for("%s === 'pedido no blip'" % NEWEST, 5, "the prompt in the list")

    def test_a_prompt_typed_while_the_terminal_is_offline_is_not_shown_nor_kept(self):
        self.type_prompt("pedido normal")
        self.page.wait_for("%s === 'pedido normal'" % NEWEST, 5, "the first prompt in the list")
        self.page.eval("window.__blockPty = true; " + CLOSE_PTY)
        self.page.wait_for("!!document.querySelector('.term-offline')", 10, "the terminal offline")
        self.type_prompt("pedido offline")
        self.assertEqual(self.page.eval(NEWEST), "pedido normal")
        self.assertEqual(self.prompts(), ["pedido normal"])

    def test_the_stage_has_one_size_on_an_agent_and_on_a_shell(self):
        size = "(() => { const r = document.querySelector('#term-wrap').getBoundingClientRect(); return [r.top, r.height]; })()"
        agent = self.page.eval(size)
        self.page.eval("document.querySelector('.tab-item').dispatchEvent(new MouseEvent('mousedown', { bubbles: true })); true")
        self.page.wait_for("document.querySelector('#btn-asked').hidden", 10, "the shell open: no clock")
        self.assertEqual(self.page.eval(size), agent)
        self.assertEqual(agent[0], self.page.eval("document.querySelector('.topbar').getBoundingClientRect().bottom"), "the top bar is one row")

    def test_a_new_page_and_a_woken_session_show_the_prompts_kept(self):
        self.type_prompt("pedido normal")
        self.wait(lambda: self.prompts() == ["pedido normal"], "the prompt on the server")
        later = self.open_page()
        later.wait_for("%s === 'pedido normal'" % NEWEST, 5, "the prompt in a new page")
        session = self.stack.session_at(self.addr)
        self.stack.do(self.addr, "park")
        self.stack.call("POST", "/box/v1/sessions/%s/actions" % session, {"action": "resume"})
        addr = self.stack.there(session)["tab"]
        self.assertNotEqual(addr, self.addr)
        self.assertEqual(self.prompts(addr), ["pedido normal"])


if __name__ == "__main__":
    unittest.main()
