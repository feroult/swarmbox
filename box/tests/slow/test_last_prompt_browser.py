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
import urllib.request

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
    const pty = u.includes('/ws/pty/');
    // refused by the server, as in an outage: an address the page's CSP refuses gives an error and no close, so nothing would try again
    if (pty && window.__blockPty) u = 'ws://' + location.host + '/ws/no-such';
    const ws = p === undefined ? new Real(u) : new Real(u, p);
    if (pty) window.__pty.push(ws);
    return ws;
  };
  window.WebSocket.prototype = Real.prototype;
  Object.assign(window.WebSocket, { CONNECTING: 0, OPEN: 1, CLOSING: 2, CLOSED: 3 });
})();
"""
CLOSE_PTY = "window.__pty.filter((w) => w.readyState === 1).forEach((w) => w.close()); true"
BAR = "document.querySelector('#ask-text').textContent"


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
        self.tab = self.api("POST", "/api/tabs", {"preset": "agent", "agent": "claude", "cwd": os.path.join(self.stack.dir, "work"),
                                                  "worktree_choice": "same", "context": False})
        self.addr = self.tab["address"]
        self.page = self.open_page()
        self.wait(lambda: "\u276f" in self.screen(), "the fake agent's prompt")

    def api(self, method, path, body=None):
        req = urllib.request.Request(self.stack.url + path, method=method, headers={"Content-Type": "application/json"},
                                     data=json.dumps(body).encode() if body is not None else None)
        with urllib.request.urlopen(req, timeout=15) as r:
            raw = r.read()
            return json.loads(raw) if raw else None

    def open_page(self):
        page = self.stack.browser.new_page()
        self.addCleanup(page.close)
        page.add_init_script(INIT)
        page.navigate(self.stack.url + "/")
        page.wait_for("!!document.querySelector('#ask-bar') && document.querySelector('#ask-bar').dataset.blank === '0'", 15, "the last-prompt bar")
        return page

    def screen(self, addr=None):
        return self.stack._hc("read", addr or self.addr).stdout.decode("utf-8", "replace")

    def prompts(self, addr=None):
        return [p["text"] for p in self.api("GET", "/api/tabs/%s/prompts" % (addr or self.addr))["prompts"]]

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
        self.page.wait_for("%s === 'pedido no blip'" % BAR, 5, "the prompt in the bar")

    def test_a_prompt_typed_while_the_terminal_is_offline_is_not_shown_nor_kept(self):
        self.type_prompt("pedido normal")
        self.page.wait_for("%s === 'pedido normal'" % BAR, 5, "the first prompt in the bar")
        self.page.eval("window.__blockPty = true; " + CLOSE_PTY)
        self.page.wait_for("!!document.querySelector('.term-offline')", 10, "the terminal offline")
        self.type_prompt("pedido offline")
        self.assertEqual(self.page.eval(BAR), "pedido normal")
        self.assertEqual(self.prompts(), ["pedido normal"])

    def test_a_new_page_and_a_woken_session_show_the_prompts_kept(self):
        self.type_prompt("pedido normal")
        self.wait(lambda: self.prompts() == ["pedido normal"], "the prompt on the server")
        later = self.open_page()
        later.wait_for("%s === 'pedido normal'" % BAR, 5, "the prompt in a new page")
        self.api("DELETE", "/api/tabs/%s?park=1" % self.addr)
        parked = [s for s in self.api("GET", "/box/v1/sessions")["sessions"] if s["state"] == "parked"]
        addr = self.api("POST", "/api/sessions/%s/resume" % parked[0]["id"], {"worktree_choice": "same"})["terminal"]["address"]
        self.assertNotEqual(addr, self.addr)
        self.assertEqual(self.prompts(addr), ["pedido normal"])


if __name__ == "__main__":
    unittest.main()
