"""The Terminal Cockpit's words: both languages, failures worded, a visible disconnect, one key table, and a frame that draws only what changed.

Runs the cockpit's modules under node with the real @xterm/headless of the image (skipped where it is not installed), a fake stdout that
keeps the bytes, and a fake `hc connect` that can be dropped and restored. Nothing reads the source: every check calls the modules.
Run: python3 tests/fast/test_cockpit_words.py
"""
import glob
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

WEB = os.path.join(ROOT, "container", "web", "herdr")
MODULES = [p for p in ("/usr/local/share/swarmbox/herdr-web/node_modules", os.path.join(WEB, "node_modules")) if os.path.isdir(os.path.join(p, "@xterm", "headless"))]

# A fake `hc connect`: hello as a line, then framed JSON-RPC. One terminal, t1; attaching it opens channel 7 and sends a prompt. While
# the file named by FAKE_HC_DOWN exists, a new run exits at once (the daemon is gone).
FAKE_HC = r"""#!/usr/bin/env python3
import json, os, struct, sys
if os.path.exists(os.environ["FAKE_HC_DOWN"]):
    sys.exit(1)
inp, out = sys.stdin.buffer, sys.stdout.buffer
hello = json.loads(inp.readline())
out.write((json.dumps({"jsonrpc": "2.0", "id": hello["id"], "result": {"framed": True}}) + "\n").encode())
out.flush()
TERMS = [{"address": "t1", "name": "shell", "state": "live", "created_ms": 1}]

def frame(ch, kind, body):
    out.write(struct.pack("<IBI", ch, kind, len(body)) + body)
    out.flush()

def reply(rid, result):
    frame(0, 0, json.dumps({"jsonrpc": "2.0", "id": rid, "result": result}).encode())

while True:
    hdr = inp.read(9)
    if len(hdr) < 9:
        break
    ch, kind, n = struct.unpack("<IBI", hdr)
    body = inp.read(n)
    if ch != 0 or kind != 0:
        continue
    req = json.loads(body)
    m = req["method"]
    if m == "events.subscribe":
        reply(req["id"], {"terminals": TERMS, "channel": 0})
    elif m == "terminal.attach":
        reply(req["id"], {"channel": 7, "terminal": "t1"})
        frame(7, 0, b"agent@box:~$ ")
    elif m == "terminal.list":
        reply(req["id"], {"terminals": TERMS})
    else:
        reply(req["id"], {})
"""

HARNESS = r"""
import fs from 'node:fs';
import { Cockpit } from './cockpit.mjs';
import { TABLES, LOCALES, missingKeys, resolveLocale, setBotName, setLocale, t } from './cockpit-i18n.mjs';
import { KEYS, helpEntries } from './cockpit-keys.mjs';
import { handleAltKey, handlePrefixKey, handleStdin } from './cockpit-input.mjs';
import { getRunDir, wordFailure } from './cockpit-session.mjs';
import { HerdrClient } from './hc-client.mjs';
import xt from '@xterm/headless';

setBotName('Ana');   // the name the bots service gives
const out = {};
const tick = (ms) => new Promise((r) => setTimeout(r, ms));
const until = async (fn, ms = 8000) => {
  for (let i = 0; i < ms / 20; i++) { if (fn()) return true; await tick(20); }
  return false;
};
const stdin = () => ({ on() {}, off() {}, setRawMode() {}, resume() {} });
const fakeOut = (W, H) => ({ bytes: '', writes: 0, write(s) { this.bytes += s; this.writes += 1; }, columns: W, rows: H, on() {}, off() {} });
const screen = async (bytes, W, H) => {
  const v = new xt.Terminal({ cols: W, rows: H, allowProposedApi: true });
  await new Promise((r) => v.write(bytes, r));
  return Array.from({ length: H }, (_, y) => v.buffer.active.getLine(y).translateToString(true));
};
const TERMS = [
  { address: 't1', name: 'shell', state: 'live', status: { state: 'idle' } },
  { address: 't2', name: 'claude', state: 'live', status: { state: 'working', progress: 40, msg: 'tests' } },
];
const cockpit = (W, H, hc = null) => {
  const stdout = fakeOut(W, H);
  const c = new Cockpit({ stdin: stdin(), stdout, hc: hc || { on() {}, listSnapshot() { return TERMS; }, call: async () => ({}) } });
  c.scheduleRender = () => {};
  c.terminals = TERMS.slice();
  c.activeAddr = 't1';
  c.themeName = 'catppuccin';
  return { c, stdout };
};
const SYSOPS = {
  offline: { up: false, state: 'off', steps: [], blocked: [], pending: null },
  ready: { up: true, state: 'idle', steps: [], blocked: [], pending: null },
  pending: { up: true, state: 'allow?', steps: [], blocked: [], pending: { mode: 'approve', text: 'run tests', tab: 't1', deadline: Date.now() / 1000 + 30 } },
  sending: { up: true, state: 'sending', steps: [], blocked: [], pending: { mode: 'veto', tab: 't2' } },
  blocked: { up: true, state: 'idle', steps: [{ kind: 'goal', text: 'x' }], blocked: [{ name: 'claude', terminal: 't2', msg: 'Allow edit?' }], pending: null },
};

// 1. every state of every renderer, in both languages: no key is missing, and the help lists the whole table
for (const loc of LOCALES) {
  setLocale(loc);
  for (const [name, sysop] of Object.entries(SYSOPS)) {
    for (const [W, H] of [[80, 24], [124, 40], [30, 8]]) {
      const { c, stdout } = cockpit(W, H);
      c.sysop = sysop;
      c.render();
      c.prefixMode = true; c.prevRows = []; c.render();
      c.prefixMode = false; c.focus = 'goal'; c.prevRows = []; c.render();
      c.focus = 'terminal'; c.scrollOffset = 3; c.prevRows = []; c.render();
      c.helpOpen = true; c.prevRows = []; c.render();
      c.hcDown = true; c.helpOpen = false; c.prevRows = []; c.render();
    }
  }
  for (const what of ['fail.attach', 'fail.shell', 'fail.new_tab', 'fail.close', 'fail.goal', 'fail.sysop']) {
    for (const raw of ['hc disconnected', 'no such terminal', 'swarmbox-tabs: no_backend', 'spawn x ENOENT', 'nothing is waiting for you', 'something odd']) wordFailure(what, raw);
  }
}
setLocale('en-US');
out.missing = [...missingKeys];
out.tables = Object.fromEntries(LOCALES.map((l) => [l, Object.fromEntries(Object.entries(TABLES[l]).map(([k, v]) => [k, (v.match(/\{\w+\}/g) || []).sort()]))]));
out.keyLabels = KEYS.flatMap((k) => [k.label, `${k.label}_short`]);

// 2. the language: the box's choice, else the terminal's locale
const home = process.env.HOME;
const langDir = `${home}/lang/swarmbox`;
fs.mkdirSync(langDir, { recursive: true });
const env = (extra) => ({ HOME: home, XDG_CONFIG_HOME: `${home}/lang`, ...extra });
fs.writeFileSync(`${langDir}/settings.json`, JSON.stringify({ values: { 'language.people': 'pt-BR' }, env: {} }));
out.lang = { chosen: resolveLocale(env({ LANG: 'en_US.UTF-8' })) };
fs.writeFileSync(`${langDir}/settings.json`, JSON.stringify({ values: { 'language.people': 'auto' }, env: {} }));
out.lang.autoPt = resolveLocale(env({ LANG: 'pt_BR.UTF-8' }));
out.lang.lcAllWins = resolveLocale(env({ LC_ALL: 'C.UTF-8', LANG: 'pt_BR.UTF-8' }));
out.lang.messages = resolveLocale(env({ LC_MESSAGES: 'pt_PT', LANG: 'en_US' }));
out.lang.none = resolveLocale(env({}));

// 3. failures as sentences
out.fail = {
  daemon: wordFailure('fail.attach', new Error('herdr-core is not connected')),
  tab: wordFailure('fail.close', new Error('no such terminal: t9')),
  tabs: wordFailure('fail.goal', 'swarmbox-sysop: swarmbox-tabs exited 3'),
  unknown: wordFailure('fail.sysop', 'a strange thing went wrong in a deep place, '.repeat(4) + 'END'),
};
setLocale('pt-BR');
out.fail.pt = wordFailure('fail.attach', new Error('hc disconnected'));
setLocale('en-US');
{
  const { c } = cockpit(100, 30);
  const bot = { id: 'ana', name: 'Ana', blocks: ['conversation'], installed: true };
  c.bots.panel = () => ({ ...SYSOPS.ready, bot, sessions: [] });
  c.sysop = { ...c.bots.panel(), pending: { id: 'p1' } };
  const refuses = (code) => { c.bots.ask = async () => { throw Object.assign(new Error('no'), { code }); }; };
  refuses('already_answered');
  await c._sysopAction('approve');
  out.fail.late = c.toast;
  await c._sysopAction('approve');   // nothing waits any more
  out.fail.action = c.toast;
  refuses('unavailable');
  bot.installed = false;
  c.goalDraft = 'run the tests';
  await c._submitGoal();
  out.fail.goal = c.toast;
}

// 4. one key table: each listed key does something in cockpit-input.mjs, and nothing it handles is missing from the table
const spy = () => {
  const calls = [];
  const base = { calls, helpOpen: false, prevRows: [], focus: 'terminal', scrollOffset: 0, closed: false, prefixMode: false,
    stream: { write: () => calls.push('write') }, scheduleRender() {}, shutdown: () => calls.push('shutdown'),
    layout: () => ({ pane: { h: 20 } }) };
  return new Proxy(base, { get(o, k) {
    if (k in o) return o[k];
    if (typeof k === 'string' && k.startsWith('_')) return () => calls.push(k);
    return undefined;
  } });
};
const prefixDoes = (ch) => { const c = spy(); handlePrefixKey(c, ch.charCodeAt(0)); return c.calls.length > 0 || c.helpOpen; };
const altDoes = (ch) => { const c = spy(); return handleAltKey(c, ch) === true && c.calls.length > 0; };
const all = Array.from({ length: 0x7f }, (_, i) => String.fromCharCode(i)).filter((ch) => ch !== '\x00');
out.keys = {
  prefixListed: KEYS.flatMap((k) => k.prefix || []).filter((ch) => !prefixDoes(ch)),
  prefixUnlisted: all.filter((ch) => prefixDoes(ch) && !KEYS.some((k) => (k.prefix || []).includes(ch))),
  altListed: KEYS.flatMap((k) => k.alt || []).filter((ch) => !altDoes(ch) || !altDoes(ch.toUpperCase())),
  altUnlisted: all.filter((ch) => altDoes(ch) && !KEYS.some((k) => (k.alt || []).includes(ch.toLowerCase()))),
  seqListed: KEYS.flatMap((k) => k.seq || []).filter((s) => { const c = spy(); handleStdin(c, Buffer.from(s)); return !c.calls.includes('_scroll'); }),
};

// 5. the footer and the help come from the table; the help never cuts silently
{
  const { c, stdout } = cockpit(124, 40);
  c.sysop = SYSOPS.ready;
  c.helpOpen = true;
  c.render();
  const rows = await screen(stdout.bytes, 124, 40);
  out.helpTall = helpEntries().filter(([, label]) => !rows.some((r) => r.includes(label))).map(([, l]) => l);
  const s = cockpit(80, 12);
  s.c.sysop = SYSOPS.ready;
  s.c.helpOpen = true;
  s.c.render();
  out.helpShort = (await screen(s.stdout.bytes, 80, 12)).join('\n');
  const w = cockpit(120, 20);
  w.c.sysop = SYSOPS.ready;
  w.c.helpOpen = true;
  w.c.render();
  const wide = await screen(w.stdout.bytes, 120, 20);
  out.helpWide = { missing: helpEntries().filter(([, label]) => !wide.some((r) => r.includes(label))).length, more: wide.some((r) => r.includes('more:')) };
  const f = cockpit(200, 30);
  f.c.sysop = SYSOPS.ready;
  f.c.render();
  out.footer = (await screen(f.stdout.bytes, 200, 30))[29];
  f.c.prefixMode = true;
  f.c.render();
  out.prefixFooter = (await screen(f.stdout.bytes, 200, 30))[29];
}

// 6. too small: one centered line, in both languages
out.tiny = {};
for (const loc of LOCALES) {
  setLocale(loc);
  const { c, stdout } = cockpit(30, 8);
  c.render();
  out.tiny[loc] = (await screen(stdout.bytes, 30, 8)).filter((r) => r.trim());
}
setLocale('en-US');

// 7. the drawing: a blank past the end of a line, zero bytes when nothing changed, the Closed toast, SB_RUN_DIR
{
  const { c, stdout } = cockpit(100, 20);
  c.sysop = SYSOPS.ready;
  c.sidebarPref = false; c.sysopPref = false;
  const term = new xt.Terminal({ cols: 20, rows: 10, allowProposedApi: true });   // narrower than the pane for a moment
  await new Promise((r) => term.write('xxxxxxxxxxxxxxxxxxxZ', r));
  c.xterm = term;
  c.render();
  const row = (await screen(stdout.bytes, 100, 20))[1];
  out.emptyCell = row.trimEnd();
  const before = stdout.writes;
  c.render();
  c.render();
  out.idleWrites = stdout.writes - before;
  await new Promise((r) => term.write('\r\n', r));   // the cursor moved, no row changed
  c.render();
  out.cursorWrites = stdout.writes - before;
}
{
  const calls = [];
  const { c } = cockpit(100, 30, { on() {}, listSnapshot() { return TERMS; }, call: async (m) => { calls.push(m); return {}; } });
  c.activeAddr = 't2';
  await c._closeActiveTab();
  out.closed = c.toast;
}
process.env.SB_RUN_DIR = `${home}/sb-run`;
out.runDir = getRunDir();

// 8. the daemon goes and comes back (fake hc): a bar, one refusal toast, then "Reconnected" and the tab attached again
{
  const down = process.env.FAKE_HC_DOWN;
  const hc = new HerdrClient(process.env.FAKE_HC_BIN, { quiet: true, reconnectMs: 30 });
  const stdout = fakeOut(100, 30);
  const c = new Cockpit({ stdin: stdin(), stdout, hc });
  const toasts = [];
  const setToast = c.setToast.bind(c);
  c.setToast = (msg, ...rest) => { toasts.push(msg); return setToast(msg, ...rest); };
  await c.start();
  out.dc = { attached: await until(() => c.stream && !c.stream.refusing && c.xterm) };
  fs.writeFileSync(down, '');
  hc.proc.kill('SIGKILL');
  out.dc.down = await until(() => c.hcDown === true);
  await tick(50);
  c.prevRows = [];
  c.render();
  const rows = await screen(stdout.bytes, 100, 30);
  out.dc.bar = rows.find((r) => r.includes(t('pane.reconnecting'))) || '';
  c._onStdin(Buffer.from('l'));
  c._onStdin(Buffer.from('s'));
  out.dc.refused = toasts.filter((m) => m === t('toast.refused')).length;
  fs.unlinkSync(down);
  out.dc.back = await until(() => toasts.includes(t('toast.reconnected')));
  out.dc.reattached = await until(() => c.stream && !c.stream.refusing && c.attachedAddr === 't1');
  out.dc.downAfter = c.hcDown;
  c.shutdown(null);
}
// exit only once the line is written: process.exit() cuts a pipe write still in flight (at 8 KiB)
process.stdout.write(JSON.stringify(out) + "\n", () => process.exit(0));
"""


@unittest.skipUnless(shutil.which("node") and shutil.which("python3") and MODULES, "node or @xterm/headless is not installed")
class CockpitWordsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="swarmbox-test-cockpit-words.")
        for f in glob.glob(os.path.join(WEB, "*.mjs")):
            shutil.copy(f, cls.tmp)
        os.symlink(MODULES[0], os.path.join(cls.tmp, "node_modules"))
        with open(os.path.join(cls.tmp, "harness.mjs"), "w", encoding="utf-8") as f:
            f.write(HARNESS)
        home = os.path.join(cls.tmp, "home")
        os.mkdir(home)
        hc = os.path.join(cls.tmp, "hc")
        with open(hc, "w", encoding="utf-8") as f:
            f.write(FAKE_HC)
        os.chmod(hc, 0o755)
        env = {k: v for k, v in os.environ.items() if not k.startswith(("LC_", "LANG", "SWARMBOX_", "SB_"))}
        env.update(HOME=home, XDG_CONFIG_HOME=os.path.join(home, "config"), XDG_DATA_HOME=os.path.join(home, "data"),
                   XDG_STATE_HOME=os.path.join(home, "state"), SB_RUN_DIR=os.path.join(cls.tmp, "run"),
                   SB_BUS_SOCKET=os.path.join(cls.tmp, "bus.sock"), FAKE_HC_BIN=hc, FAKE_HC_DOWN=os.path.join(cls.tmp, "hc-down"))
        r = subprocess.run(["node", "harness.mjs"], cwd=cls.tmp, env=env, capture_output=True, text=True, timeout=90)
        if r.returncode != 0:
            raise RuntimeError(r.stdout + r.stderr)
        cls.out = json.loads(r.stdout.strip().splitlines()[-1])

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, True)

    def test_both_tables_have_the_same_keys_and_placeholders_and_every_key_used_exists(self):
        en, pt = self.out["tables"]["en-US"], self.out["tables"]["pt-BR"]
        self.assertEqual(sorted(en), sorted(pt))
        self.assertEqual({k: v for k, v in en.items() if pt[k] != v}, {})
        self.assertEqual(self.out["missing"], [])
        self.assertEqual([k for k in self.out["keyLabels"] if k not in en], [])

    def test_the_language_is_the_box_choice_else_the_terminal_locale(self):
        self.assertEqual(self.out["lang"], {"chosen": "pt-BR", "autoPt": "pt-BR", "lcAllWins": "en-US", "messages": "pt-BR", "none": "en-US"})

    def test_known_failures_get_their_own_words_and_an_unknown_one_a_short_tail(self):
        f = self.out["fail"]
        self.assertEqual(f["daemon"], "Could not show this tab. The terminals are not reachable; the cockpit is reconnecting, try again in a moment.")
        self.assertEqual(f["tab"], "Could not close the tab. That tab is gone; pick another one in the tab list.")
        self.assertIn("swarmbox-tabs failed", f["tabs"])
        self.assertTrue(f["unknown"].startswith("Ana did not take it. Error: …"), f["unknown"])
        self.assertTrue(f["unknown"].endswith("END"))
        self.assertLessEqual(len(f["unknown"]) - len("Ana did not take it. Error: "), 48)
        self.assertTrue(f["pt"].startswith("Não deu para mostrar esta aba. Os terminais não respondem"), f["pt"])
        self.assertEqual(f["action"], "Ana did not take it. Nothing is waiting for a decision.")
        self.assertEqual(f["goal"], "The goal was not sent. Ana is not installed; swarmbox addon list says what is.")
        self.assertTrue(f["late"].startswith("Ana did not take it. "), f["late"])

    def test_every_listed_key_does_something_and_no_handled_key_is_unlisted(self):
        self.assertEqual(self.out["keys"], {"prefixListed": [], "prefixUnlisted": [], "altListed": [], "altUnlisted": [], "seqListed": []})

    def test_the_footer_and_the_help_come_from_the_table_and_the_help_never_cuts_silently(self):
        self.assertEqual(self.out["helpTall"], [])
        self.assertIn("… 14 more: make the terminal taller", self.out["helpShort"])
        self.assertEqual(self.out["helpWide"], {"missing": 0, "more": False})   # two columns at 120×20
        self.assertEqual(self.out["footer"].strip(), "^A prefix · ^A ? help · Alt+1-9 tab · Alt+N shell · Alt+B tabs · Alt+S bot · Alt+G goal · Alt+T theme · ^A d/q detach")
        for word in ("X stop", "v veto", "q detach", "C agent"):
            self.assertIn(word.split()[0], self.out["prefixFooter"])
        self.assertIn("X stop", self.out["prefixFooter"])

    def test_below_40x12_the_frame_is_one_centered_line_in_both_languages(self):
        self.assertEqual([r.strip() for r in self.out["tiny"]["en-US"]], ["Needs 40×12, now 30×8"])
        self.assertEqual([r.strip() for r in self.out["tiny"]["pt-BR"]], ["Precisa de 40×12, tem 30×8"])
        r = self.out["tiny"]["en-US"][0]
        self.assertLessEqual(abs(len(r) - len(r.lstrip()) - (30 - len(r.strip())) // 2), 1)

    def test_a_cell_past_the_line_is_blank_and_an_idle_render_writes_nothing(self):
        self.assertEqual(self.out["emptyCell"].strip(), "xxxxxxxxxxxxxxxxxxxZ")
        self.assertEqual(self.out["idleWrites"], 0)
        self.assertEqual(self.out["cursorWrites"], 1)

    def test_the_closed_toast_names_the_tab_and_the_run_dir_reads_sb_run_dir(self):
        self.assertEqual(self.out["closed"], "Closed claude")
        self.assertTrue(self.out["runDir"].endswith("/sb-run"))

    def test_a_dropped_daemon_shows_a_bar_refuses_keys_once_and_says_when_it_is_back(self):
        dc = self.out["dc"]
        self.assertTrue(dc["attached"] and dc["down"], dc)
        self.assertIn("Reconnecting to the terminals…", dc["bar"])
        self.assertEqual(dc["refused"], 1)
        self.assertTrue(dc["back"] and dc["reattached"], dc)
        self.assertFalse(dc["downAfter"])


if __name__ == "__main__":
    unittest.main()
