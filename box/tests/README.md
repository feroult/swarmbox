# The tests

Python `unittest` (standard library only) and JavaScript `node:test` (`.mjs`) files, one runner. They are split by what they need, so that the default run is fast and
the slow ones run where their programs are (a container).

```
tests/
  run.sh              the one runner (sh tests/run.sh [loop|commit|smoke|fast|slow|all|e2e|macos] ...)
  fast/               no real herdr-core, browser, Podman or network, no long waits (`.py` and `.mjs`). The default. dev/check.sh and the pre-push hook run it.
  slow/               integration: a pty, Podman, the image. Skips with a message when a program is missing.
  e2e/                whole boxes in nested Podman with the real agents (manual, never in a default run; its README)
../web/tests/fast/    the tests of the pages of the Web Studio (`.py` and `.mjs`): fast ones, collected by this runner as web/fast/... (--area web)
  support/            helpers.py (FakePodman and friends), *_support.py, areas.py, clean_env.py, js_reporter.mjs, fixtures/, reap_run.py, runner.py, macos.list, push.list
```

## When each test runs

| Moment | Command | What runs |
| --- | --- | --- |
| while you work, after each edit | `sh tests/run.sh loop` | what your changes can break, and the guards |
| before a commit | `sh tests/run.sh commit` | all the fast tests but those of `support/push.list` |
| before a merge into `main` or a push of it (`dev/check.sh`, the hook), CI | `sh tests/run.sh fast` | every fast test |
| CI, on every push | `slow` | a pty, Chromium, Podman, the image |
| a slow test you changed, or a red CI to reproduce | `sh dev/test-slow.sh -- --only FILE` | that file |

`support/push.list` names the fast tests that start chains of real processes or need seconds by their nature, as `test_file.py`, `test_file.mjs` or `test_file.py::Class`.
Nothing in it is lost: `fast` runs it, and `loop` does when its area changes. A name there is a debt: first make the test cheap, and
name it only when what it checks needs the real processes.

## Running

```
sh tests/run.sh loop                    # inner loop: the tests that read what you changed + static guards, --fail-fast on by default (--since REF: and what differs from a ref)
sh tests/run.sh commit                  # the fast tests without those of support/push.list
sh tests/run.sh smoke                   # integration suite (alias of `slow`): in a container, see below
sh tests/run.sh --area herdr            # one or more areas (repeatable or comma-separated) + guards
sh tests/run.sh                         # fast, all of it, in parallel (-j: the CPUs up to 8; a larger -j may be given), compact output by default (`-v` for per-file OK lines)
sh tests/run.sh slow                    # slow (3 files at a time): in a container, see below
sh tests/run.sh all                     # fast, then slow
sh tests/run.sh macos                   # the fast files of support/macos.list: what the macOS job runs
sh tests/run.sh --only test_tabs.py     # one `.py` or `.mjs` file, wherever it is (a name that does not exist is an error)
sh tests/run.sh --list | -v | --fail-fast | --repeat 3 | --werror | -j 16 | --timings | --timing 25 | --timeout 600 | --durations 10
python3 tests/fast/test_tabs.py         # one Python file directly (the usual way when you work on it)
sh dev/test-slow.sh                     # slow, in Podman, in the image of dev/test-image/Containerfile (built when missing)
sh dev/test-slow.sh fast                # fast in the same offline, read-only container: the world of a CI runner
sh dev/check.sh                         # shellcheck in parallel with the fast tests in a clean environment (also run by the pre-push hook)
cd ../mobile && npm run check -- --fast # phone app: contract types, TypeScript check and unit tests (`npm run check` also runs expo export)
```

`loop` runs the tests that read what you changed. Each program of a test starts with a small library (`support/reads.c`) that logs the files it opens, the folders it lists and the names it asks about; a test file that passed is remembered with the state of all of them (`support/reads.py`, kept in `~/.cache/swarmbox-tests/`), and runs again only when one is different, or after a failure. The guards (`GUARDS` in `support/areas.py`) always run. So the first loop in a home runs all the fast tests, and after it there is no table to keep up to date, a commit or a change of branch included. What a test stands on beside files (the runner, Python, Node, a switch of the suite) counts too. It does not see the machine (another program, the clock), a program without the C library (esbuild) nor a flaky test: `commit` and `fast` never use it, and always run all their files. With `SWARMBOX_RUNNER_SELECT=areas`, on macOS and where there is no C compiler, it goes by the table instead: `support/areas.py` maps the changed files (uncommitted, or `--since <ref>`) to areas; edits to what everything stands on (`SHARED_INFRA_EXACT`) or to unmapped files run `commit`. Pass `--no-fail-fast` to keep running after a failure. `--area` accepts `addons`, `bots`, `browser`, `chat`, `contracts`, `core`, `gateway`, `guards`, `herdr`, `host`, `mcp`, `models`, `release`, `runner`, `stack`, `start`, `studio-sysop` (the Studio's sysop chat, CSS and words), `sysop`, `t3`, `tabs`, `voice`, `web` (all the tests of the pages), and `worktree`. `--fail-fast` stops scheduling and terminates running jobs on the first failing file.

On a terminal one line says how far the run is (` 58%  120/291 files, 0 failed, 9 s`: the share of the time it is expected to take); a log or a pipe gets none of it. Output is compact by default: passing `OK` lines are suppressed (except files that reaped orphaned processes), failures print the actionable assertion/traceback block with the relative path (`fast/...` or `web/fast/...`) and a copy-pasteable `rerun: sh tests/run.sh --only <relpath>` hint, followed by `TOTAL`, `SKIPPED`, over-budget warnings, and the top-5 slowest files when a run is slow (or `--timings` / `--timing N`). Pass `-v` / `--verbose` (or set `SWARMBOX_TEST_VERBOSE=1`) to print every passing file line and per-file skip reasons.

On Linux the runner forks every fast `.py` and `.mjs` unit directly under a child subreaper (without spawning `reap_run.py` per file): `.py` units share pre-imported stdlib modules (`PREIMPORT` + `gc.freeze`) and are sharded by class or method when their recorded duration exceeds the sharding cap (bounded by `BUDGET_S`); `.mjs` units exec `node` directly. Durations for both `.py` (per class/test) and `.mjs` (file total) are kept in `$XDG_CACHE_HOME/swarmbox-tests/timings.json` (`~/.cache/...`; `SWARMBOX_TEST_TIMINGS=PATH` moves it, `SWARMBOX_TEST_TIMINGS=` turns it off) so the longest units always start first. A file without a history is planned by its size; a class is split by method only when the history names exactly its methods. Delete the file to plan from scratch; a read-only home only loses the plan.

`--werror` runs each Python file as `python3 -W error`; `--github` adds a GitHub annotation for a failed file (CI). Every file runs under a child subreaper (in-process on Linux, `support/reap_run.py` elsewhere), which collects the orphans that end while the tests run, as PID 1 does in a box; when the file ends, the processes it left behind are found by PID (never by name), killed and shown as `reaped N`.
A test that leaks a process is a bug in that test: end children in `addCleanup`.

Targets: `fast` (`box/tests/fast/` + `web/tests/fast/`, ~290 files) runs in parallel, offline, with a read-only root file system, and stays green even under heavy CPU load because tests wait for the effect they check rather than fixed wall-clock sleeps.

**Time is a budget.** A fast file has 2 seconds. The runner names the ones over it at the end, and fails when one takes 4 times that. The files
named in `support/push.list` are not held to it (`fast/test_layout.py` checks that every entry exists and that every fast file belongs to an area). That list has a length it may not
pass. A whole `fast` run says so too when its files together take more than `SUITE_S` (`support/runner.py`): no single file is slow, and the suite is. `dev/check.sh` shows both.

**JavaScript.** A block written in JavaScript has its fast tests in JavaScript: `tests/fast/test_*.mjs` (and `../web/tests/fast/test_*.mjs`), with `node:test`, collected by the same runner
(`sh tests/run.sh --only test_core_rules.mjs` runs one).

**The environment.** Every fast file runs in that of a CI runner (`support/clean_env.py`): no variable of the box or of its agents, an empty home, and a `PATH`
without `hc`, `swarmbox` and the programs of an installed box. So it gives the same answer in a box in use as in CI, and cannot reach the box. A Python file run by
hand cleans itself; a `.mjs` file run with `node` does not: use the runner. A program of the box that a test needs goes in the world of the test.
Nor can it reach the containers of the machine: `podman`, `docker`, `buildah` and `skopeo` are a guard that fails, and the run fails with `REACHED` when a test got past its
fake (a shell that cannot run the fake goes on along `PATH`; that way a fast test once fetched a real image).

## Which folder

A test goes in **fast** when it needs only: python3, sh/bash, the programs in `PATH` that every CI runner has (jq, git, node if the test skips
without it), fake binaries that the test writes (a fake `podman`, a fake `hc`, a fake `claude`), our own scripts as processes, and a
`mktemp` world. No port other than `127.0.0.1` on a free port, no sleep for a clock to run out: inject the clock or shorten the
constant with the environment variable the product reads for tests.

A test goes in **slow** when it needs a real herdr-core, a pty against a real service, Chromium, Podman, the built image, the network, or
a wait that cannot be injected. The rules:

- It must skip, not fail, when the program is missing, with a message that says what to install (`@unittest.skipUnless(shutil.which("hc"), "needs herdr-core")`).
- Anything that starts a real herdr-core or a browser also needs `SWARMBOX_TEST_REAL=1`: only a container sets it (`dev/test-slow.sh`, the
  `browser` job of CI), never a machine with a SwarmBox you use.
- The tests that build the image or install for real are gated by `SWARMBOX_IMAGE_BUILD=1`, `SWARMBOX_TEST_NETWORK=1`,
  `SWARMBOX_REAL_VOICE_INSTALL=1`, `SWARMBOX_TEST_NESTED=1`; CI sets them in its own jobs.
- A slow file may import a fast one (`sys.path` to `../fast`); a fast file never imports a slow one (`fast/test_layout.py` checks it).
  Shared code goes to `support/`.
- **A browser test is the same on a slow machine.** CI has a few busy cores, so: wait for the effect, never for a time (`page.wait_for`, `wait_until`); act on a
  control once the page has wired it, not once it is in the HTML; leave nothing to the next test of the class (`addCleanup`). A wait gives up after
  `PATIENCE_S` at least, whatever it asks for, as it costs nothing when the page is fine; `strict=True` is for a time that is itself the claim.
- A wait that gives up says what the page showed, and saves a picture when `SWARMBOX_TEST_FAILED_SHOTS` names a folder (CI: the `browser-failures` artifact).
- **A test that fails now and then is a bug until shown otherwise**: of the ones found on 2027-01-01, half were bugs of the Studio. Look for the order of events
  that explains it, then write a test that makes that order happen each time. One green run proves nothing: repeat it on one CPU
  (`taskset -c 2 sh dev/test-slow.sh -- --only FILE --repeat 5`), and the suite in CI several times.
- `slow/smoke_image.py` is the image smoke test (not a unittest file, so the runner does not collect it): `SWARMBOX_IMAGE_BUILD=1 python3 tests/slow/smoke_image.py`.

**e2e** is for what costs money or minutes and needs a login: a harness starts its own box, passes the logins without printing them, and is
never part of `all` ([e2e/README.md](e2e/README.md)).

## Adding a test

1. Decide the folder by the rules above; write `tests/fast/test_<area>_<what>.py` (or `slow/`) as a `unittest` file that ends with `unittest.main()`.
2. Start it with the bootstrap that every file has:
   ```python
   import os, sys, unittest
   sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
   sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
   from helpers import ROOT  # noqa: E402
   ```
   (`helpers` brings the clean environment; a file that does not use it has `import clean_env`. `fast/test_layout.py` checks it.)
3. Read "A fast and stable test" below. Fixtures live in `support/fixtures/`; a guard that reads every file of the repository uses `support/repo_scan.py` (one `git ls-files`, each file read once).
4. Name no default name, image repository or version as a literal (read `container/host/DEFAULTS`: `fast/test_guard_names.py` enforces it).
5. Run it alone, with `--werror`, and with `--repeat 3` for anything with processes or timing; then `sh tests/run.sh`.
6. If it must run on macOS (bash 3.2 as `/bin/sh`, a fake podman), add its file name to `support/macos.list`. That list is the only place CI reads.

CI (`.github/workflows/ci.yml`): `linux` runs fast (also in the dash and busybox step) and the slow files that need no gate; `macos` runs `tests/run.sh macos`; `smoke` and
`arm64` build the image and run `slow/smoke_image.py`; the `browser` job runs the whole slow suite with the gate set; `real-addons`
installs the addons for real. `fast/test_workflows.py` keeps both workflows honest.

## A fast and stable test

**In memory first, and one real test for each blind spot.** Call the function, with a fake of what is outside it. What memory cannot show (the
process starts, a signal reaches it, git really merges) gets one test of its own, not one in each file. Starting a program is what costs:

| What a test starts | CPU, about | Instead |
| --- | --- | --- |
| Node | 70 ms | import the module in a `.mjs` test; the pages of the Studio share one Node (`_node_host.mjs`) |
| Python | 30 ms | import it, or `support/run_program.py` (a whole program in this process); asked many times by others: `support/warm.py` |
| git, sh, sed, jq | 1 ms each | nothing for a few; a loop of hundreds is a finding, often about the product |
| a service of the box | seconds | the fakes of its area: `support/*_support.py`, `support/<block>/kit.mjs`; one real start per service |
| an agent of the Chat (its holder and itself) | 80 ms | they live in the test (`support/chat/memory_holder.mjs`); `real: true` where the process is the subject. `slow/test_chat_in_processes.py` runs the same tests with the processes |

**Wait for the effect, never for a duration.** `support/waiting.py` `wait_until(fn, seconds)`, and `until(fn)` of `support/api/kit.mjs`. A pause is only for showing that
something does *not* happen: keep it under half a second (`fast/test_layout.py` checks it), with the clock injected or the constant shortened.

What made tests of this suite fail one time in a hundred:

- The first sign is not the last. A socket file is there before anybody listens (`waiting.listening`), a pid file before its text, the state of a goal before its audit
  line, a cut log before its new content. Wait for the last thing that is written.
- A deadline of the product, shortened to milliseconds, runs out on a loaded machine. Shorten only the one the test is about; leave the others long.
- Who does the work is not fixed (`5` and `5` between two threads): assert the sum. Nor is the order of two processes.
- What a test started and did not end holds a pipe or a port of the next one: `addCleanup`, with the environment that started it. A free port is asked for, not chosen.
- The machine is not the test's: no size of `/tmp`, no program that only your box has.

**Before you commit it:** `sh tests/run.sh --only FILE --repeat 20`, then the same with one core for four of them:
`taskset -c 0,1 sh tests/run.sh --only FILE --repeat 20 -j 8`. And break the product on purpose once: a test that stays green guards nothing.

## The regression ledger

[`regressions.md`](regressions.md) lists the real bugs of version 1 and the test that guards each one (`layer/test_file.py::Class::test`).
`fast/test_layout.py` fails when a test named there no longer exists. When you fix a bug, add the test and one row.

## Coverage is behaviours, not a percentage

What a regression can bring back is the set of distinct behaviours and past bugs. Before you delete or merge a test, know which case it
protects and where that case is checked afterwards (a cheaper test, a table row, or a slow test). `dev/mutate.py` measures it: it applies
about 250 small mutations to the product code (a comparison flipped, a condition negated, an exit code or a constant moved, a call dropped,
`and` swapped with `or`, a case branch that never matches), runs the test files that cover each product file, and records the mutant as
killed or survived. A plan file replays the same mutants against a changed suite:

```
python3 dev/mutate.py plan --out /tmp/plan.json                  # choose the mutants (seed and weights: dev/mutate.py)
python3 dev/mutate.py run --plan /tmp/plan.json --results /tmp/r.jsonl -j 8 --all-tests --confirm --control
python3 dev/mutate.py report --plan /tmp/plan.json --results /tmp/r.jsonl --matrix /tmp/matrix.json
python3 dev/mutate.py tests container/scripts/swarmbox-tabs.py   # which test files cover a product file (it follows the modules of tests/support they import)
python3 dev/mutate.py run --plan P --results R --layer fast       # only the fast files: cheap, run the survivors again with --layer slow
```

A mutant that moved because a comment above it changed length is found again by its line. The plan of the baseline (249 mutants) and
its kill matrices are in the git history (`git show 0a276369:box/docs/history/test-suite-review/mutants-plan.json`); the old suite killed
180 of them and this one kills 217, none lost.

Run it in the test image (it starts real processes through the tests): see the head of `dev/mutate.py` for the `podman run` command.
The review of the suite before the reorganisation (baseline, ledgers, mutants) is in the git history: `git show 0a276369:box/docs/history/test-suite-review/summary.md`.
