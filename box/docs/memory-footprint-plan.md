# SwarmBox Resident Memory Footprint Optimization Plan

**Goal:** Reduce the live, always-on resident memory footprint of a running SwarmBox container from **~206 MB RSS** (baseline measured after commit `e87e751a`) down to **~60–90 MB RSS** **without hibernation tricks** — keeping all core services actively running, with zero functional, behavioral, reliability, or security regressions.

---

## 1. Current Baseline (Post-`e87e751a`, Live Container)

Measured via `ps -eo pid,user,rss,args --sort=-rss` inside a running SwarmBox container (`Mem: 3.8Gi`, `used: 629Mi`, `available: 3.2Gi`, `Swap: 64Ki`):

| Process | Count | RSS | Notes |
|---|---:|---:|---|
| `node --lite-mode --max-semi-space-size=2 --v8-pool-size=1 .../herdr-web/server.mjs` | 1 | **71.0 MB** | ~45–50 MB file-backed (`node` binary + libs), ~18–25 MB private Anon |
| `python3 -B -m swarmbox_sysop serve --log --dock` | 1 | **31.0 MB** | Main sysop daemon |
| `python3 -S /usr/local/bin/swarmbox-bus serve` | 1 | **20.0 MB** | Event bus daemon (`box/container/scripts/swarmbox-bus.py`, 649 LOC) |
| `python3 -B -m swarmbox_sysop agent` | 1 | **14.0 MB** | Sysop agent worker process |
| `python3 -B -m swarmbox_sysop serve --log --dock --watch` | 1 | **12.0 MB** | Sysop watch process |
| `python3 -S /usr/local/bin/swarmbox-sockact ...` | 1 | **9.3 MB** | Podman socket activator (`box/container/scripts/swarmbox-sockact.py`, 166 LOC) |
| `/bin/bash /usr/local/bin/swarmbox-entrypoint serve` | 5 | **15.9 MB** | Supervisor subshells (`4.1 + 3.1 + 2.9 + 2.9 + 2.9 MB`) |
| `/usr/local/bin/herdr-core serve` + `hold` | 2 | **9.1 MB** | Pinned native binary (`5.8 + 3.3 MB`) |
| `hc connect` (client pipes to `herdr-core`) | 2 | **5.3 MB** | `2.7 + 2.6 MB` |
| `sleep 300`, `sleep infinity`, `/bin/bash -l`, `podman-init`, `catatonit` | 5 | **11.3 MB** | Shell + init helpers |
| **TOTAL (all resident processes)** | **20** | **~206 MB** | |

### Key Structural Finding
- **Web Studio in Node.js is near its runtime floor.** Commit `e87e751a` already cut loaded RSS by ~30 MB (`102 → 71 MB`) and post-GC Anon by ~54% (`46.7 → 21.7 MB`). Further Node-side tweaks (lazy-loading `routes-system.mjs`/`file-preview.mjs` + bundling `server.mjs` with `esbuild`) yield only **~2–5 MB**. Dropping Web Studio below ~60 MB while running requires moving off Node.js to a compiled native binary (Go or Rust).
- **Important build note:** `herdr-core` is an external pinned binary downloaded in `box/Dockerfile` (`herdr-core-linux-{x86_64,aarch64}.tar.gz`), not built from source in this repo. Therefore, native replacements for SwarmBox-owned services should live in this repo (e.g. a single multi-command native binary `swarmboxd` built in a multi-stage `box/Dockerfile` stage) unless explicitly coordinated with `herdr-core` upstream.

---

## 2. Two-Track Execution Plan (Ordered by Risk vs. Payoff)

Execute **Track 1 first** (fast, modular, low-risk PRs yielding **~40–60 MB**), then **Track 2** (phased native migration of Web Studio yielding **~55–65 MB**).

### Track 1 — Native Auxiliary Daemons, Lightweight Supervision & Sysop Consolidation
**Estimated savings: ~40–60 MB RSS** (total box: `206 MB → ~145–165 MB`), **Low–Medium complexity**.

#### Step 1.1 — Replace `5× /bin/bash` Supervisor Subshells with a Single Lightweight Supervisor
- **Current cost:** `~16–20 MB` RSS (`5× /bin/bash /usr/local/bin/swarmbox-entrypoint serve` + `sleep` processes).
- **Files:** `box/container/entrypoint.sh` (734 LOC), `box/Dockerfile`.
- **Target design:**
  - Replace per-service bash subshell `supervise_one` loops with a single lightweight supervisor (either a tiny compiled subcommand `swarmboxd supervise` in Go/Rust at **~1–2 MB RSS**, or `dash`/minimal C supervisor).
  - Preserve exact restart backoff, signal forwarding (`SIGTERM`/`SIGINT`), log routing, PID tracking, and `swarmbox doctor` / health invariants.
- **Target RSS:** `~1–2 MB` (**-14 to -18 MB**).
- **Verification:** `sh tests/run.sh`, entrypoint/supervision fast tests, nested Podman container boot + restart-on-crash E2E test.

#### Step 1.2 — Port `swarmbox-sockact` (166 LOC) & `swarmbox-bus` (649 LOC) to Native Binary (`swarmboxd`)
- **Current cost:** `9.3 MB + 20.0 MB = 29.3 MB` RSS (two resident Python interpreters).
- **Files:** `box/container/scripts/swarmbox-sockact.py`, `box/container/scripts/swarmbox-bus.py`, `box/Dockerfile`.
- **Target design:**
  - Introduce a single static/slim native binary (Go or Rust — pick one language and standardize on it for Track 1 and Track 2) built in a multi-stage `box/Dockerfile` builder stage, exposing CLI subcommands (`swarmbox-sockact` and `swarmbox-bus` as symlinks or thin dispatchers to `swarmboxd`).
  - Keep 100% wire/socket/CLI compatibility with existing Python tests (`box/tests/fast/test_bus*.py`, `box/tests/fast/test_sockact*.py`).
  - Optionally allow `swarmboxd` to run `supervise` + `sockact` + `bus` in a single process to share base RSS.
- **Target RSS:** `~3–5 MB` total (**-24 to -26 MB**).
- **Verification:** All existing bus & sockact fast tests run against the native binary + nested Podman Podman-socket-activation E2E test.

#### Step 1.3 — Audit & Consolidate `swarmbox_sysop` Python Processes (`31 + 14 + 12 = 57 MB`)
- **Current cost:** `57.0 MB` RSS across 3 separate `python3 -B -m swarmbox_sysop` processes (`serve --log --dock`, `agent`, `serve --log --dock --watch`).
- **Files:** `box/container/addons/sysop/`.
- **Tasks:**
  1. Measure `/proc/<pid>/smaps_rollup` (`RSS`, `PSS`, `Anonymous`) for all 3 processes to separate shared Python pages from private heap.
  2. Audit top-level imports in `serve`, `--watch`, and `agent` (move heavy/rarely-used imports lazy, similar to commit `4d46d4d3`).
  3. Evaluate collapsing `--watch` (and/or `agent` supervision loop) into `serve` using threads/`asyncio` or a single process with clean crash isolation, eliminating duplicate Python interpreter heaps (`~10–14 MB` anon per extra interpreter).
  4. Apply `MALLOC_ARENA_MAX=2` / `MALLOC_TRIM_THRESHOLD_=131072` if glibc arena retention is observed.
- **Target RSS:** `~25–35 MB` (**-20 to -30 MB**).
- **Verification:** All `test_sysop_*.py` fast & slow tests + nested Podman live sysop E2E check.

---

### Track 2 — Native Web Studio Backend (Replacing Node.js `herdr-web`)
**Estimated savings: ~55–65 MB RSS** (total box: `~145 MB → ~60–90 MB`), **Medium–High complexity** (de-risked by existing black-box HTTP/WS test suite).

#### Why It Is Safe to Migrate
The existing test suite (`box/tests/fast/test_web_*.py`, `test_herdr_*.py`, `test_pty_bridge.py`, `test_mobile_*.py`, `test_sysop_live_web.py`, `test_previews*.py`, `test_long_session.py`, plus `box/tests/slow/test_studio_*.py`) validates Web Studio **black-box over HTTP and WebSocket**. It acts as an executable specification for the native server.

#### Architecture & Language Choice
- Use the **same native language** chosen in Track 1 (Go or Rust) inside `swarmboxd` (or `herdr-web-native`) so the container build only maintains one native toolchain.
  - **Rust** pros: lowest possible RSS (`~6–12 MB`, zero GC), `alacritty_terminal` / `vte` for server-side VT emulation (replacing `@xterm/headless`), `tokio` + `hyper`/`axum` + `tokio-tungstenite`.
  - **Go** pros: fastest implementation velocity for ~20k LOC of HTTP/JSON/WS/proxy code, `~12–18 MB` RSS (tunable via `GOMEMLIMIT` / `GOGC`), stdlib `net/http` + `crypto/ed25519` + `net/http/httputil.ReverseProxy`; VT emulation via `vt10x`/similar or ring-buffer replay.
- Keep the **frontend build (`public/dist/*.js`) unchanged** — `esbuild` stays build-time-only in `box/Dockerfile` and is pruned from the final image.

#### Phased Migration (Strangler Fig — Zero Big-Bang Risk)
1. **Phase 2.1 — Core HTTP Server, Static Assets & Previews Proxy**
   - Port `http-utils.mjs` (streaming + pre-compressed `.br`/`.gz` sidecars + ETag/304/HEAD + strict path/symlink security), `previews-proxy.mjs`, `previews-gallery.mjs`, and `routes-system.mjs` (`/api/files/*`, `/api/tabs`, `/api/usage`, admin ops).
   - Pass: `test_web_static_cache.py`, `test_web_server.py`, `test_herdr_file_preview.py`, `test_previews.py`, `test_previews_gallery.py`.
2. **Phase 2.2 — `hc` Protocol Client, Session Hub & PTY WebSocket Bridge**
   - Port `hc-client.mjs`, `session-hub.mjs`, and `pty-bridge.mjs` (DEC 2026 sync coalescing, backpressure credits, viewport ownership, OSC 7501 handling).
   - Replace `@xterm/headless` server-side state serialization with a native VT state machine (or verified equivalent for reconnect + mobile terminal snapshots).
   - Pass: `test_pty_bridge.py`, `test_pty_size_log.py`, `test_herdr_backend.py`, `test_long_session.py`, `test_studio_memory.py`, `test_studio_browser.py`.
3. **Phase 2.3 — Sysop Store & Live Event Tail**
   - Port `sysop-store.mjs` (stat-keyed caches, backward JSONL tail-read, incremental `.delta` compaction, idle tail release) and `studio-watching.mjs`.
   - Pass: `test_sysop_live_web.py`, `test_sysop_long_loop.py`, `test_context_web.py`.
4. **Phase 2.4 — Mobile API Stack (`/m/v1/*` + Mobile WS)**
   - Port `routes-mobile.mjs`, `mobile-events.mjs`, `mobile-auth.mjs` (Ed25519/pairing), `mobile-journal.mjs`, `attention-engine.mjs`, and remaining `mobile-*.mjs` modules while preserving fail-closed `/m/` routing.
   - Pass: `test_mobile_web.py`, `test_mobile_events.py`, `test_mobile_terminal_stream.py`.
5. **Phase 2.5 — Cutover & Node.js Runtime Removal from Web Studio**
   - Switch `box/container/scripts/mux/herdr.sh:mux_web_run` to launch the native binary directly.
   - Remove `node_modules` / runtime JS server files from `/usr/local/share/swarmbox/herdr-web` (keeping only built `public/` + `vendor/` + `fonts/` + `.br`/`.gz` sidecars).

---

## 3. Target Footprint Summary (All Services Running Live)

| Component | Current RSS | Target RSS | Savings |
|---|---:|---:|---:|
| Web Studio (`herdr-web`) | 71.0 MB | ~10–18 MB | **-53 to -61 MB** |
| `swarmbox_sysop` (3× Python) | 57.0 MB | ~25–35 MB | **-22 to -32 MB** |
| `swarmbox-bus` + `swarmbox-sockact` | 29.3 MB | ~3–5 MB | **-24 to -26 MB** |
| 5× `bash` supervisors + `sleep`s | ~19.7 MB | ~1–2 MB | **-17 to -19 MB** |
| `herdr-core` + `hc connect` + shell/init | ~29.0 MB | ~20–25 MB | **-4 to -9 MB** |
| **TOTAL (live box)** | **~206 MB** | **~60–85 MB** | **-120 to -146 MB (-58% to -71%)** |

---

## 4. Non-Negotiable Safety & Verification Rules for Every PR

1. **Never touch a live box**: name all test containers/images `swarmbox-test-*` and remove them by exact name; use `mktemp -d`; bind test services to `127.0.0.1` on random high ports; never run `pkill`, `killall`, or `hc` against the running daemon.
2. **One heavy job at a time** (Podman image builds, slow suites).
3. **Full fast suite green** (`cd box && sh tests/run.sh`) before every merge.
4. **Nested Podman E2E verification** after each milestone:
   - Build product image (`cd box && sh dev/dev-build.sh --tag swarmbox-test-mem-e2e`), boot a `swarmbox-test-*` container, run live HTTP/WS/bus/sockact/sysop functional checks, record `/proc/<pid>/smaps_rollup` (`RSS`, `PSS`, `Anonymous`) before & after, and remove test container + image by exact name.
   - Run relevant slow tests via `cd box && sh dev/test-slow.sh slow -- --only ...`.
5. **Changelog**: add a fragment under `box/changelog.d/` for each user-visible milestone.
