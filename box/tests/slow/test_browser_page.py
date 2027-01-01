"""The Browser page end to end: the Studio's /browser in a headless Chromium, watching the box's shared Chromium (the worktree's real
swarmbox-browser in shared mode, real Chromium), with pages served by this test on 127.0.0.1.

Each state of the stage and each case a person or an agent can bring about (docs/browser.md, "The Browser page's states"):
no tab, closing tabs (the one on show, the last), an address typed with no tab, a switch, an agent closing the tab on show, the
page's dialogs (answered here or by an agent), the loading bar and Stop, a new window followed, a crashed tab, the browser stopped
under the page, a start that fails, and the page in the Studio's side panel. Every page ends with no error of its own.

What an agent does is done as one: CDP over /box/v1/browser/picture/<target>, opened by the watching page itself (the same pipe the Studio
gives its screencast), or Chromium's /json endpoints through the Studio's routes.

Needs SWARMBOX_TEST_REAL=1, like every browser test: SWARMBOX_TEST_REAL=1 python3 tests/slow/test_browser_page.py
SWARMBOX_TEST_SHOTS=<folder> also saves a screenshot of each state there.
"""
import http.server
import json
import os
import subprocess
import sys
import threading
import time
import unittest
import urllib.error
import urllib.request

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import studio_support  # noqa: E402

REAL = os.environ.get("SWARMBOX_TEST_REAL") == "1"
MISSING = studio_support.missing()
SHOTS = os.environ.get("SWARMBOX_TEST_SHOTS", "")

# the dialog waits 1.5 s: one that opens before the watching page is attached cannot be answered there (its 'blocked' card), and 300 ms was
# less than a slow machine takes to load the page
DIALOG = """<!doctype html><title>dialog</title><body style="font:32px sans-serif">dialog page<script>
setTimeout(() => { const kind = %s; let r;
  if (kind === 'alert') { alert('Hello from the test'); r = 'done'; }
  else if (kind === 'confirm') r = String(confirm('Proceed?'));
  else r = prompt('Your name?', 'Ada');
  document.title = 'answer:' + r; }, 1500);
</script>"""


class Site(http.server.BaseHTTPRequestHandler):
    """/page/<name> (its title and its body are <name>), /slow (answers after 2 s), /dialog/<alert|confirm|prompt>"""

    def do_GET(self):
        if self.path.startswith("/slow"):
            time.sleep(2)
            body = "<!doctype html><title>slow</title><body>slow"
        elif self.path.startswith("/cursor"):
            body = ("<!doctype html><title>cursor</title><body style='margin:0;font:20px sans-serif'>"
                    "<a href='/page/x' style='position:absolute;left:0;top:0;width:200px;height:100px;display:block'>link</a>"
                    "<input style='position:absolute;left:0;top:200px;width:200px;height:60px'>"
                    "<div style='position:absolute;left:0;top:400px;width:200px;height:60px;cursor:grab'>drag</div>")
        elif self.path.startswith("/paste"):
            # the title is what the two fields hold; the second one takes the paste itself, as an editor does
            body = ("<!doctype html><title>paste</title><body><input id=a><input id=b><script>"
                    "const show = () => { document.title = a.value + '|' + b.value; };"
                    "a.oninput = show; b.onpaste = (e) => { e.preventDefault();"
                    " b.value = 'own:' + e.clipboardData.getData('text/plain'); show(); };</script>")
        elif self.path.startswith("/dialog/"):
            body = DIALOG % json.dumps(self.path.rsplit("/", 1)[1])
        else:
            name = self.path.rsplit("/", 1)[1] or "root"
            body = "<!doctype html><title>%s</title><body style='font:40px sans-serif;margin:40px'>%s" % (name, name)
        data = body.encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *a):
        pass


# The watching page's state, as the tests read it
STATE = """(() => {
  const $ = (id) => document.getElementById(id);
  const i = $('b-screen');
  return { view: $('b-stage').dataset.view || '', booting: document.body.classList.contains('booting'),
    img: Boolean(i.getAttribute('src')), card: $('b-state').hidden ? '' : $('b-state-title').textContent,
    tabs: [...document.querySelectorAll('.b-tab .b-title')].map((x) => x.textContent),
    on: document.querySelector('.b-tab.on .b-title')?.textContent || '', url: $('b-url').value,
    dialog: $('b-dialog').hidden ? '' : $('b-dialog-text').textContent, loading: !$('b-progress').hidden,
    stop: $('b-reload').classList.contains('stop'), focus: document.activeElement?.id || '' };
})()"""

# An agent's CDP commands on one tab, in order, over its socket through the Studio; the answers, in order. The socket stays open
# between calls (as an agent's MCP server keeps its own), so what the agent enabled before an event still holds when it comes.
AGENT = """(async () => {
  const target = %s, cmds = %s;
  window.__agents = window.__agents || {};
  let a = window.__agents[target];
  if (!a) {
    const ws = new WebSocket(`ws://${location.host}/box/v1/browser/picture/${target}`);
    await new Promise((ok, no) => { ws.onopen = ok; ws.onerror = () => no(new Error('no socket')); });
    a = window.__agents[target] = { ws, seq: 0, waits: new Map() };
    ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.id && a.waits.has(m.id)) { a.waits.get(m.id)(m); a.waits.delete(m.id); } };
  }
  const out = [];
  for (const [method, params] of cmds) {
    const id = ++a.seq;
    out.push(await new Promise((ok) => {
      const t = setTimeout(() => ok({ timeout: true }), 4000);
      a.waits.set(id, (m) => { clearTimeout(t); ok(m); });
      a.ws.send(JSON.stringify({ id, method, params: params || {} }));
    }));
  }
  return out;
})()"""


@unittest.skipUnless(REAL, "starts a real herdr-core and two Chromiums: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class BrowserPage(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.site = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Site)
        cls.site_thread = threading.Thread(target=cls.site.serve_forever, daemon=True)
        cls.site_thread.start()
        cls.base = "http://127.0.0.1:%d" % cls.site.server_address[1]
        cls.stack = studio_support.StudioStack(tabs=("alpha",), shared_browser=True)
        try:
            cls.stack.start()
        except BaseException:
            cls.stack.stop()
            cls.site.shutdown()
            raise

    @classmethod
    def tearDownClass(cls):
        try:
            cls.stack.stop()
        finally:
            cls.site.shutdown()
            cls.site.server_close()

    # --- helpers -------------------------------------------------------------------------------------------------------------------

    def tabs(self):
        return self.stack.group("browser").get("tabs", [])

    def open_tab(self, path):
        """A tab with a page of the test site; its id"""
        return self.stack.act("browser", "open_tab", self.base + path)["result"]["tab"]["id"]

    def reset(self, *names):
        """Chromium with exactly these tabs open (pages of the test site), in this order; the ids, in the same order"""
        self.stack.act("browser", "start")
        for t in self.tabs():
            self.stack.act("browser", "close_tab", t["id"])
        ids = [self.open_tab("/page/" + n) for n in names]
        for i, n in enumerate(names):
            studio_support.wait_until(lambda n=n: any(t["title"] == n for t in self.tabs()), 10)
        return ids

    def open_page(self, path="/browser", width=1280, height=800, init=None):
        page = self.stack.browser.new_page(width, height, False)
        self.addCleanup(page.close)
        page.add_init_script("try { localStorage.setItem('swarmbox-herdr-tour-seen', '1');"
                             " localStorage.removeItem('swarmbox-browser-tab-order'); } catch (_) {}")
        if init:
            page.add_init_script(init)
        page.navigate(self.stack.url + path)
        self.page = page
        return page

    def state(self, page=None):
        return (page or self.page).eval(STATE)

    def until(self, what, pred, seconds=10, page=None):
        last = [None]

        def probe():
            last[0] = self.state(page)
            return pred(last[0])
        if not studio_support.wait_until(probe, max(seconds, studio_support.PATIENCE_S), 0.05):
            self.fail("timed out waiting for %s; last state: %r\n%s" % (what, last[0], (page or self.page).story()))
        return last[0]

    def live(self, title, page=None):
        return self.until("%r live" % title, lambda s: s["view"] == "live" and s["img"] and s["on"] == title and not s["booting"],
                          page=page)

    def agent(self, target, *cmds):
        return self.page.eval(AGENT % (json.dumps(target), json.dumps([list(c) for c in cmds])), timeout=30)

    def click(self, selector, page=None):
        (page or self.page).eval("document.querySelector(%s).click(), true" % json.dumps(selector))

    def shot(self, name, page=None):
        if SHOTS:
            os.makedirs(SHOTS, exist_ok=True)
            time.sleep(0.4)   # past the page's fade-in
            (page or self.page).screenshot(os.path.join(SHOTS, name + ".png"))

    def no_errors(self, page=None, allow=()):
        errors = [e for e in (page or self.page).errors if not any(a in e for a in allow)]
        self.assertEqual(errors, [], "the page reported errors")

    # --- the states --------------------------------------------------------------------------------------------------------------

    def test_no_tab_shows_a_card_whose_button_opens_a_tab_ready_for_an_address(self):
        self.reset()
        self.open_page()
        s = self.until("the empty card", lambda s: s["view"] == "empty" and not s["booting"])
        self.assertEqual((s["card"], s["img"], s["tabs"]), ("No tab open", False, []))
        self.shot("empty")
        self.click("#b-state-act")
        s = self.until("a new tab", lambda s: s["view"] == "live" and s["tabs"] == ["New tab"])
        self.assertEqual(s["focus"], "b-url", "a new tab waits for an address")
        self.no_errors()

    def test_closing_the_tab_on_show_moves_to_its_neighbour_and_closing_the_last_leaves_no_image(self):
        self.reset("A", "B", "C")
        self.open_page()
        self.until("three tabs", lambda s: len(s["tabs"]) == 3)
        self.page.eval("[...document.querySelectorAll('.b-tab')].find((t) => t.textContent.includes('A')).querySelector('.b-pick').click(), true")
        self.live("A")
        order = self.state()["tabs"]
        self.page.eval("document.querySelector('.b-tab.on .b-x').click(), true")
        s = self.live("B")   # the one to its right
        self.assertEqual(s["tabs"], [x for x in order if x != "A"], "the strip kept its order")
        time.sleep(2.5)   # a refresh of the list, whose order is Chromium's by last use
        self.assertEqual(self.state()["tabs"], [x for x in order if x != "A"])
        self.page.eval("[...document.querySelectorAll('.b-tab')].find((t) => !t.classList.contains('on')).querySelector('.b-x').click(), true")
        self.until("one tab left", lambda s: s["tabs"] == ["B"] and s["on"] == "B")
        self.page.eval("document.querySelector('.b-tab.on .b-x').click(), true")
        s = self.until("the empty card", lambda s: s["view"] == "empty")
        self.assertFalse(s["img"], "the image of the closed tab stayed")
        self.no_errors(allow=("/box/v1/browser/picture/",))     # asked of a tab at the moment it closed: Chromium says 500

    def test_an_address_typed_with_no_tab_open_opens_one_there(self):
        self.reset()
        self.open_page()
        self.until("the empty card", lambda s: s["view"] == "empty")
        self.page.eval("(() => { const u = document.getElementById('b-url'); u.value = %s;"
                       " u.form.requestSubmit(); return true; })()" % json.dumps(self.base + "/page/typed"))
        self.live("typed")
        self.no_errors()

    def test_a_switch_keeps_the_last_image_dimmed_until_the_other_tab_is_drawn(self):
        self.reset("A", "B")
        self.open_page()
        self.until("two tabs", lambda s: len(s["tabs"]) == 2 and s["view"] == "live" and s["img"])
        start = self.state()["on"]
        other = [t for t in self.state()["tabs"] if t != start][0]
        self.page.eval("[...document.querySelectorAll('.b-tab')].find((t) => !t.classList.contains('on')).querySelector('.b-pick').click(), true")
        s = self.state()
        self.assertEqual((s["view"], s["img"]), ("switching", True), "the stage went blank during the switch")
        self.shot("switching")
        s = self.live(other)
        self.assertIn("/page/" + other, s["url"])
        self.no_errors()

    def test_an_agent_closing_the_tab_on_show_moves_the_page_to_another(self):
        ids = self.reset("A", "B")
        self.open_page()
        s = self.until("a tab live", lambda s: s["view"] == "live" and len(s["tabs"]) == 2)
        shown = s["on"]
        target = ids[["A", "B"].index(shown)]
        urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:%d/json/close/%s" % (self.stack.browser_port, target)), timeout=10)
        self.live("B" if shown == "A" else "A")
        self.no_errors()

    def test_the_page_dialogs_show_here_and_their_answer_reaches_the_page(self):
        self.reset("A")
        self.open_page()
        self.live("A")      # it looks before the dialog comes: one that was up already is shown to nobody (the next test but one)
        self.page.eval("document.getElementById('b-url').value = %s; document.getElementById('b-url').form.requestSubmit(), true"
                       % json.dumps(self.base + "/dialog/confirm"))
        s = self.until("the confirm", lambda s: s["dialog"] == "Proceed?")
        self.assertEqual(self.page.eval("document.getElementById('b-dialog-title').textContent"),
                         "127.0.0.1:%d says" % self.site.server_address[1])
        self.assertFalse(self.page.eval("document.getElementById('b-dialog-cancel').hidden"))
        self.shot("dialog")
        self.click("#b-dialog-ok")
        studio_support.wait_until(lambda: any(t["title"] == "answer:true" for t in self.tabs()), 10)
        self.assertTrue(any(t["title"] == "answer:true" for t in self.tabs()), "OK did not reach the page")
        # a prompt: the text typed here is the answer
        self.page.eval("document.getElementById('b-url').value = %s; document.getElementById('b-url').form.requestSubmit(), true"
                       % json.dumps(self.base + "/dialog/prompt"))
        self.until("the prompt", lambda s: s["dialog"] == "Your name?")
        self.page.eval("document.getElementById('b-dialog-input').value = 'Grace', true")
        self.click("#b-dialog-ok")
        self.assertTrue(studio_support.wait_until(lambda: any(t["title"] == "answer:Grace" for t in self.tabs()), 10))
        self.assertEqual(self.state()["dialog"], "")
        self.no_errors()

    def test_a_dialog_an_agent_answers_goes_away_here(self):
        ids = self.reset("A")
        self.open_page()
        self.live("A")
        self.agent(ids[0], ("Page.enable",), ("Page.navigate", {"url": self.base + "/dialog/alert"}))   # attached before the dialog
        self.until("the alert", lambda s: s["dialog"] == "Hello from the test")
        self.assertTrue(self.page.eval("document.getElementById('b-dialog-cancel').hidden"), "an alert has no Cancel")
        r = self.agent(ids[0], ("Page.handleJavaScriptDialog", {"accept": True}))
        self.assertNotIn("error", r[0], r)
        self.until("the alert to go", lambda s: s["dialog"] == "")
        self.assertTrue(studio_support.wait_until(lambda: any(t["title"] == "answer:done" for t in self.tabs()), 10))
        self.no_errors()

    def test_a_page_held_by_a_dialog_from_before_says_so_and_reload_frees_it(self):
        self.reset()
        self.open_tab("/dialog/alert")
        time.sleep(1.5)   # the alert is up before anybody watches: Chromium shows it to no session that comes later
        self.open_page()
        s = self.until("the held card", lambda s: s["view"] == "blocked" and not s["booting"])
        self.assertEqual((s["card"], s["img"]), ("The page is waiting", False))
        self.shot("blocked")
        self.click("#b-state-act")
        # reloaded: the page runs again and opens its alert again, this time to a page that watches
        self.until("the alert, shown this time", lambda s: s["dialog"] == "Hello from the test")
        self.click("#b-dialog-ok")
        self.until("the page live", lambda s: s["view"] == "live" and s["dialog"] == "" and s["img"])
        self.no_errors()

    def test_the_pointer_takes_the_cursor_of_what_is_under_it_in_the_page(self):
        self.reset()
        self.open_tab("/cursor")
        self.open_page()
        self.live("cursor")
        for y, want in ((50, "pointer"), (230, "text"), (430, "grab"), (700, "default")):
            # the image's point that is (100, y) in the page
            self.page.eval("""(() => { const i = document.getElementById('b-screen'), r = i.getBoundingClientRect();
              const x = r.left + 100 * r.width / i.offsetWidth, y = r.top + %d * r.height / i.offsetHeight;
              i.dispatchEvent(new PointerEvent('pointermove', { clientX: x, clientY: y, pointerType: 'mouse', bubbles: true }));
              return true; })()""" % y)
            got = self.page.wait_for("(() => { const c = document.getElementById('b-screen').style.cursor;"
                                     " return c === %s ? c : ''; })()" % json.dumps(want), 5, "the %s cursor" % want)
            self.assertEqual(got, want)
        self.no_errors()

    def test_cmd_v_and_ctrl_v_paste_this_devices_text_into_the_page(self):
        self.reset()
        target = self.open_tab("/paste")
        self.open_page()
        self.live("paste")

        def press(key, command, mod):
            k = {"key": key, "code": "Key" + key.upper(), "windowsVirtualKeyCode": ord(key.upper()), "modifiers": mod}
            self.page.send("Input.dispatchKeyEvent", dict(k, type="rawKeyDown", commands=[command]))
            self.page.send("Input.dispatchKeyEvent", dict(k, type="keyUp"))

        # the clipboard of the watching device, filled from its own address bar
        self.page.eval("(() => { const u = document.getElementById('b-url'); u.focus(); u.value = 'ol\u00e1 1+1'; u.select(); return true; })()")
        press("c", "copy", 2)
        for field, mod, want in (("a", 4, 'ol\u00e1 1+1|'), ("b", 2, 'ol\u00e1 1+1|own:ol\u00e1 1+1')):   # 4 is Cmd, 2 is Ctrl
            self.agent(target, ("Runtime.evaluate", {"expression": "document.getElementById('%s').focus()" % field}))
            self.page.eval("document.getElementById('b-screen').focus(), true")
            press("v", "paste", mod)
            ok = studio_support.wait_until(lambda: any(t["title"] == want for t in self.tabs()), 10)
            self.assertTrue(ok, "wanted %r, the tabs are %r" % (want, self.tabs()))
            self.assertEqual(self.state()["focus"], "b-screen", "the page keeps the keys after a paste")
        self.no_errors()

    def test_fit_to_this_screen_takes_the_size_back_from_another_viewer_and_the_log_says_so(self):
        target = self.reset("A")[0]
        self.open_page()
        self.live("A")

        def size():
            r = self.agent(target, ("Runtime.evaluate", {"expression": "innerWidth + 'x' + innerHeight", "returnByValue": True}))
            return r[0]["result"]["result"]["value"]
        mine = size()
        log = os.path.join(self.stack.env["XDG_STATE_HOME"], "swarmbox", "core", "traces", "browser.log")

        def lines(event):
            try:
                with open(log) as f:
                    return [x for x in f if " %s " % event in x and "tab=" + target[:8] in x]
            except OSError:
                return []
        self.assertTrue(studio_support.wait_until(lambda: lines("fit"), 10), "the first size is logged")
        # a screenshot of the watching page that is under way sets its own size again as it ends: the other viewer insists until it holds
        # (another width each time, since Chromium ignores a size sent twice)
        widths = iter(range(500, 600))

        def taken():
            if not size().startswith("5"):
                self.agent(target, ("Emulation.setDeviceMetricsOverride",
                                    {"width": next(widths), "height": 400, "deviceScaleFactor": 1, "mobile": False}))
            return any("x400@1" in x for x in lines("change") + lines("fit"))   # fit: it came while the page was being sized
        self.assertTrue(studio_support.wait_until(taken, 15, 0.3), "the change is logged")
        self.click("#b-opts")
        self.shot("options")
        self.click("#b-refit")
        self.assertTrue(self.page.eval("document.getElementById('b-pop').hidden"), "the menu closes")
        self.assertTrue(studio_support.wait_until(lambda: size() == mine, 10), "the size came back")
        self.live("A")
        self.assertTrue(studio_support.wait_until(lambda: lines("refitted"), 10))
        self.assertIn("x400@1", lines("refit")[-1])
        self.assertIn("page=%s@1" % mine, lines("refitted")[-1])
        self.assertNotIn("127.0.0.1", lines("refit")[-1])
        self.no_errors()

    def test_the_address_bar_draws_no_outline_when_focused(self):
        self.reset("A")
        self.open_page()
        self.live("A")
        self.page.eval("document.getElementById('b-url').focus(), true")
        self.page.key("Tab", "shift")
        self.page.key("Tab")   # by the keyboard, where :focus-visible applies
        self.assertEqual(self.page.eval("document.activeElement.id"), "b-url")
        self.assertEqual(self.page.eval("getComputedStyle(document.getElementById('b-url')).outlineStyle"), "none")
        self.no_errors()

    def test_loading_shows_a_bar_and_reload_turns_into_stop(self):
        self.reset("A")
        self.open_page()
        self.live("A")
        self.page.eval("document.getElementById('b-url').value = %s; document.getElementById('b-url').form.requestSubmit(), true"
                       % json.dumps(self.base + "/slow"))
        s = self.until("the loading bar", lambda s: s["loading"], 5)
        self.assertTrue(s["stop"], "Reload did not turn into Stop")
        self.shot("loading")
        s = self.until("the end of the load", lambda s: not s["loading"] and s["on"] == "slow", 10)
        self.assertFalse(s["stop"])
        self.no_errors()

    def test_a_new_window_the_page_opens_is_followed(self):
        ids = self.reset("A")
        self.open_page()
        self.live("A")
        self.agent(ids[0], ("Runtime.evaluate", {"expression": "window.open(%s), 1" % json.dumps(self.base + "/page/popup"),
                                                 "userGesture": True}))
        s = self.live("popup")
        self.assertEqual(sorted(s["tabs"]), ["A", "popup"])
        self.no_errors()

    def test_a_crashed_tab_says_so_and_reload_brings_it_back(self):
        ids = self.reset("A")
        self.open_page()
        self.live("A")
        self.agent(ids[0], ("Page.crash",))
        s = self.until("the crashed card", lambda s: s["view"] == "crashed")
        self.assertEqual((s["card"], s["img"]), ("This tab crashed", False))
        self.shot("crashed")
        self.click("#b-state-act")
        self.live("A")
        self.no_errors()

    def test_the_browser_stopped_under_the_page_comes_back_by_itself(self):
        self.reset("A")
        self.open_page()
        self.live("A")
        subprocess.run([os.path.join(self.stack.dir, "bin", "swarmbox-browser"), "stop"], env=self.stack.env, cwd=self.stack.dir, timeout=30,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        # a new Chromium, with its own blank tab
        self.until("the browser back", lambda s: s["view"] == "live" and s["tabs"] == ["New tab"], 30)
        self.no_errors(allow=("/box/v1/browser/picture/",))   # the socket to the stopped browser failing is the case itself

    def test_a_start_that_fails_offers_to_try_again(self):
        self.reset("A")
        fail = """(() => { window.__fail = true; const real = window.fetch.bind(window);
          window.fetch = (url, opts = {}) => (window.__fail && String(url) === '/box/v1/browser/actions'
            ? Promise.resolve(new Response(JSON.stringify({ error: { code: 'browser_start_failed', message: 'Chromium did not start', retryable: false, request_id: null } }),
                { status: 502, headers: { 'X-SwarmBox-Instance': 'fake' } }))
            : real(url, opts)); })()"""
        page = self.open_page(init=fail)
        s = self.until("the failed card", lambda s: s["view"] == "failed" and not s["booting"])
        self.assertEqual((s["card"], s["img"]), ("The browser did not start", False))
        self.shot("failed")
        page.eval("window.__fail = false, true")
        self.click("#b-state-act")
        self.live("A")
        self.no_errors(allow=("502",))

    def test_in_the_studio_panel_it_opens_from_the_dock_and_closes_with_its_x_and_with_escape(self):
        self.reset("A")
        page = self.open_page("/", 1600, 900)
        page.wait_for("!!document.querySelector('.studio-dock-status [data-panel=\"browser\"]')", 15, "the dock")
        # the button is in the page's HTML, a plain link until the Studio has started: the list of tabs says it has
        page.wait_for("!!document.querySelector('#sidebar-tabs .tab-item')", 15, "the Studio started")
        frame = "document.getElementById('page-panel-frame').contentDocument"
        opened = "!document.getElementById('page-panel-backdrop').classList.contains('hidden')"
        for how in ("x", "escape"):
            page.eval("document.querySelector('.studio-dock-status [data-panel=\"browser\"]').click(), true")
            page.wait_for("%s && %s?.getElementById('b-stage')?.dataset.view === 'live'" % (opened, frame), 15, "the panel live")
            self.assertTrue(page.eval("getComputedStyle(document.querySelector('.page-panel-head')).display === 'none'"),
                            "the panel kept a head of its own over the page's")
            if how == "x":
                self.shot("panel", page)
                page.eval("%s.getElementById('b-close').click(), true" % frame)
            else:
                page.eval("%s.getElementById('b-url').blur(); %s.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })),"
                          " true" % (frame, frame))
            page.wait_for("!(%s)" % opened, 5, "the panel to close by %s" % how)
        self.no_errors(page, allow=("/voice/v1",))   # the Studio asks for the voice addon, which this stack has not


if __name__ == "__main__":
    unittest.main()
