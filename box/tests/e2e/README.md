# tests/e2e

The box as a person has it: the image of this checkout in nested Podman, the real programs, the real agents with their real logins, and a real
model behind each. They cost minutes and tokens, so they run by hand, one at a time, on a quiet machine: beside another heavy job they fail for
want of time.

```sh
sh dev/dev-build.sh --tag swarmbox-test-NAME
E2E_IMAGE=swarmbox-test-NAME sh tests/e2e/core_agents.sh claude codex
```

| Harness | What it drives |
|---|---|
| `core_agents.sh [AGENT...]` | the core with each agent, in the Chat and in a terminal ([core.md](../../docs/core.md)) |
| `restart.sh [AGENT...]` | the sessions over two restarts of the box ([sessions-design.md](../../docs/sessions-design.md)) |
| `power.sh [AGENT...]` | what keeps the box awake, messages at a time, a box that was frozen ([power.md](../../docs/power.md)) |
| `worktrees.sh [AGENT AGENT]` | worktrees, merges, a conflict ([worktrees-design.md](../../docs/worktrees-design.md)) |
| `box_admin.sh` | the administration of the box: addons, stacks, containers, settings ([core.md](../../docs/core.md)) |
| `bots_sysop.sh` | the Sysop with a real model, by its API and in the Web Studio ([bots.md](../../docs/bots.md)) |
| `gateway.sh` | a telephone that has only the port ([gateway.md](../../docs/gateway.md)) |
| `previews.sh [AGENT]` | the previews ([previews.md](../../docs/previews.md)) |
| `command.sh [AGENT]` | the command `swarmbox` in the box ([commands.md](../../docs/commands.md)) |
| `studio.sh [AGENT]` | the Web Studio in a real browser on a whole box; with `E2E_WAV` (a WAV file with speech) also the microphone of the page, through the voice of the box, to the Sysop ([web-terminal.md](../../docs/web-terminal.md)) |
| `cockpit.sh [AGENT]` | the terminal cockpit on a real pty ([cockpit.md](../../docs/cockpit.md)) |
| `t3_api.sh [T3]` | what the bridge uses of T3 Code's own API, on the real program, with no box and no model |
| `t3.sh` | T3 Code on the box ([t3.md](../../docs/t3.md)) |

Each is a shell file that brings the box up and a `.mjs` that drives it by its APIs. `sh tests/run.sh e2e` runs them all, one after the other.

## The box of a harness: `tests/support/e2e_box.sh`

- It is a container `swarmbox-test-e2e-*` with a workspace of `mktemp -d`, removed by name at the end. `KEEP=1` leaves both, to look inside.
- The logins are copied from the box the harness runs in, into that workspace. They are never printed. What renews a login is left out where using
  it would end the login of the box we are in.
- `E2E_OPENCODE_MODEL=local/scripted` gives the real OpenCode a model of ours (`tests/support/scripted_model.mjs`): its free ones have a limit of use.
- `E2E_ONLY=words` runs only the steps whose name holds them. `E2E_OUT=1` gives the web port a free port of `127.0.0.1` on this side.
- A box is never frozen with `podman pause` here (nested Podman has no cgroup of its own): its processes are stopped by signals, inside it.

## A Web Studio beside the box: `tests/support/studio_support.py`

To see the pages of this checkout without a whole box (a smoke test, a screenshot), start them with `StudioStack` and do not put a stack together
by hand: one that only changes `HOME` and `XDG_*` still reaches the **live** box, by the sockets in `/tmp/swarmbox` and by `HC_TERMINAL_SOCKET`.

```python
import sys; sys.path.insert(0, "tests/support")
import studio_support

print(studio_support.missing())          # None, or what to install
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

It is one short folder of `mktemp -d` (a socket's path must stay under 107 bytes) with an environment made from nothing, a private herdr-core, the
blocks of this checkout on sockets of that folder, fakes for the other `swarmbox-*` programs, and a headless Chromium that reaches nothing but
`127.0.0.1`. `stop()` ends each process by its PID and fails when one is left. `tests/slow/test_studio_browser.py` is the smoke test built on it.
