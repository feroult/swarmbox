# tests/e2e

The manual harnesses with the real `claude` and the long soak (`sh tests/run.sh e2e` runs every `*.sh` here). The first ones (`e2e_sysop`,
`e2e_voice`, `soak_v1`) drove a real tmux and ttyd and went away with tmux: herdr is the only multiplexer of the box. New harnesses for herdr-core
and the Herdr Web Studio go here.

## A Web Studio beside the box: use `tests/support/studio_support.py`

To see the worktree's Web Studio in a browser (a smoke test, a screenshot, a harness), start it with `StudioStack` and do not
put one together by hand: a stack that only changes `HOME` and `XDG_*` still reaches the **live** box. Its server talks to the live
sysop through the default bus socket `/tmp/swarmbox/bus.sock` and the `swarmbox-sysop` shim on `PATH`, and its `hc` follows the
caller's `HC_TERMINAL_SOCKET` to the live herdr-core. A click on a Sysop suggestion then sends a real goal to the live sysop.

```python
import sys; sys.path.insert(0, "tests/support")
import studio_support

print(studio_support.missing())          # None, or what to install (hc, node, chromium, the Studio's node_modules)
stack = studio_support.StudioStack(tabs=("alpha", "beta")).start()
try:
    page = stack.browser.new_page(390, 844, mobile=True)     # or 1280, 860
    page.navigate(stack.url + "/")
    page.wait_for("!!document.querySelector('#terminal .xterm')")
    page.screenshot("/tmp/claude-1000/studio.png")
    print(page.errors)                    # uncaught exceptions, console.error, failed requests
finally:
    stack.stop()                          # raises if a process of the stack outlived it
```

What it does, so that a harness that needs more (a real sysop, an agent) keeps the same rules:

- One short folder from `mktemp -d` (herdr-core's socket, `$XDG_RUNTIME_DIR/herdr-core/default.sock`, must stay under 107 bytes:
  the Claude Code scratchpad path is too long).
- An environment built from nothing, never a copy of the caller's: `HOME`, every `XDG_*`, `SB_RUN_DIR`, `SB_BUS_SOCKET` and
  `SB_STATE_DIR` (`$XDG_STATE_HOME/swarmbox`: the Studio derives its state folder from `XDG_STATE_HOME`) inside the folder; no
  `HC_TERMINAL_SOCKET`, `HC_SCOPE` or `HC_TERMINAL_ID`; `PATH` is a private folder, then `/usr/bin:/bin`.
- Every `swarmbox-*` program the Studio runs is a fake that exits 127, by name on that `PATH` and through each
  `SWARMBOX_TEST_*_BIN` (`SWARMBOX_TEST_SYSOP_BIN` first of all). The usage ledger and the box status are the worktree's own scripts,
  pointed at the stack's empty folders; local models are "not installed".
- A private `hc server start` in that environment, checked through `/proc/<pid>/environ` (its `XDG_RUNTIME_DIR` is the stack's);
  the tabs are plain `bash --noprofile --norc` terminals.
- The worktree's `container/web/herdr/server.mjs` from a folder of links (the `.mjs` files and `public` of the worktree; `node_modules`,
  `fonts` and `vendor` from the worktree after `npm ci`, else the image's `/usr/local/share/swarmbox/herdr-web`), run with
  `node --preserve-symlinks --preserve-symlinks-main ... -p <free port> -i 127.0.0.1`. Its environment is checked the same way and
  must not name `/tmp/swarmbox`.
- Headless Chromium driven over `--remote-debugging-pipe`: no debugging port, no websocket library, and every host but 127.0.0.1
  resolves to nothing. Never the personal browser behind the Chrome DevTools MCP server.
- `stop()` ends Chromium and the server by PID, runs `hc server stop` in the stack's environment, kills what is left whose
  environment names the folder (`hc server stop` can leave the core behind; the live core is never named there) and fails when
  anything survives.

`tests/slow/test_studio_browser.py` is the smoke test built on it (a desk and a phone size, every Settings section, Ctrl+K, Alt+U,
Alt+P, `/usage`, `/previews`). It starts a real herdr-core and a browser, so it runs only with `SWARMBOX_TEST_REAL=1`:
`sh dev/test-slow.sh` sets it, and on a development box `SWARMBOX_TEST_REAL=1 python3 tests/slow/test_studio_browser.py`. A failed
check keeps a screenshot (in `$SWARMBOX_TEST_SHOTS`, else a temporary folder named in the failure).
