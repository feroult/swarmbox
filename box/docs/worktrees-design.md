# Git Worktrees for Multi-Agent Isolation (Design)

Status: **design agreed, implemented alongside [pins-design.md](pins-design.md)**.

## 1. Purpose & Philosophy

When two coding agents work concurrently on the same Git repository, sharing one working tree leads to overwritten edits, `index.lock` races, and mixed commits. SwarmBox solves this with standard Git worktrees managed by the box — **non-intrusive when there is no collision, 1-click intuitive when there is**.

Key principles:
- **Agent-agnostic:** uses pure `git worktree`, so it works identically for every agent of the registry (`claude`, `agy`, `opencode`, and any addon with an `agent/` folder) and plain shells — while passively recognizing worktrees created manually (including `claude --worktree`).
- **Zero forms on creation:** never blocks with branch-naming modals.
- **Zero data loss:** never deletes a worktree with uncommitted changes or unmerged commits without explicit user action, and never leaves the main repository stuck in a conflicted `MERGING` state.

---

## 2. Storage, Branching & Local Files

- **Location:** `~/.local/share/swarmbox/worktrees/<repo-name>/<id>` (`$SB_DATA_DIR/worktrees/`), keeping `~/swarmbox/` clean, avoiding `.gitignore` / build-watcher interference, and surviving `swarmbox reset`.
- **Metadata:** stored in `$SB_DATA_DIR/worktrees/.meta/<id>.json` (`{id, path, repo_root, repo_name, branch, base, created_at}`), never inside the worktree folder, so `git status` remains clean.
- **Branching:** creates a named branch `sb/wt-<short-id>` starting from the active repo's current **`HEAD`** (never detached `HEAD`, so agents can commit, push, and open PRs naturally).
- **Local `.env` files:** by default (`copy_env: true`, toggleable in Settings), copies root-level `.env` and `.env.*` files (`<= 64 KiB`, mode `0600`, excluding `.env.example`, `.env.sample`, `.env.template`). Also honors an optional `.swarmbox-worktree` file in the repo root listing extra relative paths to copy. Heavy dependency directories (`node_modules`, `.venv`, `target`) are never symlinked or copied.

---

## 3. Collision Detection & Interaction (Option 1 — `Ask` / `Auto` / `Off`)

Settings persisted in `$SB_CONFIG_DIR/worktree-prefs.json` (live-editable in Web Studio Settings, no host reset required):
- `mode`: `"ask"` (default) | `"auto"` | `"off"`
- `copy_env`: `true` (default) | `false`

When opening a new agent tab in a Git repo, waking a `PARKED` pin whose saved `cwd` points to a Git repo, or launching an agent (any agent of the registry: `agy`, `claude`, `opencode`, ...) manually inside an interactive shell:
1. Check whether **another live terminal** is already running on the same Git working tree. (`PARKED` pins do **not** count as collisions.)
2. **No collision:** opens directly in that directory with zero prompts.
3. **Collision detected:**
   - **`ask` (default):** in Web Studio, the unified **New agent** popover inspects the folder upfront (`GET /api/worktrees/check`), highlights the active collision inline, and pre-selects **`New worktree`** (toggleable to **`Same folder`** via click or `W`) so its one button (`Start <agent> in a new worktree`, or Enter) launches with no second popup — and when no collision exists in a Git repo, the same inline toggle lets users opt into a new worktree proactively. (Waking a colliding `PARKED` pin uses a compact 2-button popover, and in an interactive shell `swarmbox-worktree guard` prompts `[W] New worktree / [S] Same folder / [C] Cancel`, switches `cwd` to the new worktree, and labels the terminal tab so the topbar Merge button appears immediately.)
   - **`auto`:** immediately creates the isolated worktree and shows a non-blocking status toast (or one-line shell notice).
   - **`off`:** opens directly in the same folder without prompting.

When a `PARKED` pin collides and the user chooses **New worktree**, the new isolated worktree starts a fresh agent session (since `--continue` keys on directory path) while leaving the original folder untouched.

---

## 4. Merge & Conflict Flow

Git 2.47+ in the base image supports `git merge-tree --write-tree`, allowing SwarmBox to dry-run merges **in memory** with zero working-tree mutations.

Tabs running inside a worktree show a branch badge (`⎇ <branch> → <base>`) in the topbar. Clicking it opens a contextual popover whose primary button adapts to live Git state:

1. **Uncommitted changes in worktree:** primary action **`Commit & merge into <base>`** (with the same Squash, Close & remove and after-merge choices as the merge button): it sends the commit prompt into that worktree's tab and queues the merge in the Web Studio server (`worktree-ops.mjs`, `queueMergeAfterCommit`). Each time that agent ends a turn the server reads the worktree status: still dirty waits; clean with commits ahead merges like the merge button; a conflict asks the agent once to merge the base and resolve it, then waits again; a dirty base, a second conflict or nothing ahead stops it. The outcome comes back as a `toast` message on `/ws/events`; a queued merge is shown in the popover with **Cancel merge** and is forgotten after an hour. **`Ask agent to commit`** stays as the commit-only action (the only one while the base has uncommitted changes).
2. **Clean worktree & 0 conflicts (and clean base repo):** primary action **`Merge into <base> & clean`** (1-click merge on `<base>`, closes the tab, removes the worktree and deletes the merged branch), plus secondary actions **`Merge & keep tab`** and **`Open PR`**.
3. **Merge conflict detected:** primary action **`Resolve conflict with agent`** — sends a prompt to the **worktree's own agent** to pull `<base>` into the worktree, resolve conflicts with full context, run tests, and commit. The main repository is never left conflicted. Once committed, the branch is fast-forwardable and flips to the 1-click clean merge state.
4. **Main repository dirty:** blocks local merge cleanly and suggests committing in the main folder first or opening a PR.
5. **Already merged upstream** (`landed_upstream`: the branch's changes are all in the base's upstream, as when GitHub merged its pull request, while the local base is behind): no merge, which would fork main from `origin`; primary action **`Pull <base> from <upstream>`** (`swarmbox-worktree pull`: fetch, then fast-forward only), after which the worktree reads as landed and can be closed. When main cannot fast-forward (commits of its own, another branch checked out, a tracked change) the reason is said in its place.

"Dirty" for the main checkout means a change Git tracks (staged, modified, deleted, unmerged): only that blocks a merge, pull, push or undo there. Untracked files stay where they are through all four; one at a path the operation would write is named and refused (`untracked_in_the_way`). Folders holding only worktrees registered in the repository (an agent's own, such as Claude Code's `.claude/worktrees/agent-*`) are not counted at all, in main or in a worktree. `repo-status` reports untracked files apart (`untracked_count`). While a git popover is open, the server fetches the repository's remote in the background at most once a minute (`swarmbox-worktree fetch`: no prompt, no tty, no auto-maintenance), so "behind origin" and "already in origin" are true; whenever main is behind its upstream and can fast-forward, the popovers offer the same pull.

The prompts these buttons type (commit, resolve, the verify hand-off) are in the box's **language for agents** (Settings → Box → Language → Language with Agents: `Same as interface`, `English` or `Português (Brasil)`), kept in `$SB_CONFIG_DIR/language.json` as `{"ui": ..., "agent": "auto" | "en-US" | "pt-BR", "detected": ...}`. `Same as interface` (`auto`) is the interface's choice (`ui`, [web-terminal.md](web-terminal.md)); when that is `Auto` too, it follows `detected`, the first supported language of the browser that opened the Studio last (the page reports `navigator.languages` with `PATCH /api/language` when it loads); with none, the prompts are in English and ask the agent to keep the conversation's language. Every prompt opens with `[UI action]`, so the agent knows a Web Studio button typed it, not the user, and ends by asking the agent to keep the language the user already writes in that session, using the box's language only when the user has not written yet: a session the user leads in English stays in English even when the box's language is Portuguese, the rule the sysop follows for a `[ui-action]`. The sysop reads the same file at each goal (`swarmbox_sysop/language.py`), so it narrates, asks, and writes to agents in that language too, also for a schedule that runs with no browser open. Only the words for people are translated; the prompts say nothing about the language of commits, code, and docs, which belongs to the project and the agent already takes from it. The catalog is in `agent-language.mjs`; a new language adds a table with every key and the same `{placeholders}` (the tests check the parity) and its code in `AGENT_LOCALES`, `UI_LOCALES` and `LANGUAGE_NAMES` (`public/app/i18n.js`), and `language.py`.

---

## 5. Lifecycle, Cleanup & Pin Symmetry

| Tab state on close (`✕`) | Behavior |
| :--- | :--- |
| **Manual pin** (`swarmbox pins add`, no `auto`) | Becomes **`PARKED`** in the sidebar; worktree and branch stay intact until the pin is removed. |
| **Automatic pin or none, clean & 0 commits ahead** | The `auto` pin is removed with the tab, then the worktree and its empty `sb/wt-*` branch are removed (zero clutter, zero popup). |
| **Automatic pin or none, dirty or commits ahead** | In Web Studio, `✕` first opens the worktree popover in closing mode: commit, merge (always cleaning up), or **`Close & keep worktree`**; Esc cancels. A kept worktree closes the tab without deleting anything and surfaces under **`Pending worktrees (N)`** in the sidebar with 1-click **Reopen** or **Remove**. |

Every agent tab has an automatic pin while it is open (see [pins-design.md](pins-design.md)), so the last two rows are the usual case; a worktree tab open when the box stops comes back on boot or as `PARKED`.

**Cleanup assistant.** `swarmbox-worktree cleanup [REPO_DIR] [--days N] [--yes] [--table]` sweeps what the rows above leave behind. It lists every managed worktree with its size on disk and marks one for removal when it is **merged** (its `HEAD` is already in its base) or **idle** (no commit, checkout or reset for `N` days, 14 by default) and nothing holds it: no uncommitted or untracked change, no open tab (agent or shell) inside it, no pin (open or `PARKED`), and not the current directory. If `swarmbox-tabs` cannot list the tabs, every worktree is held. Local `sb/*` branches that no worktree checks out and that are already in the base are listed too. It is a dry run unless `--yes` is given. A merged worktree goes with its `sb/*` branch. An idle unmerged worktree goes but keeps its branch, so no commit is lost. `git worktree remove` runs without `--force`, so a worktree that changed after the scan is refused, not discarded.

---

## 6. Minimal Sysop Integration

Keeping Sysop prompts lean and compliant with [addons-design.md](addons-design.md):
- **`list_tabs`** adds `"worktree": {"branch", "base", "repo", "path"}` only for tabs inside a worktree.
- **`open_tab`** gains one optional boolean parameter `worktree`.
- **One host capability (`swarmbox-worktree`)** exposed via one compact MCP action `worktree(tab, action, clean?)` (`action`: `status` | `merge` | `remove`): `status` is read-only; `merge` and `remove` pass through the Sysop risk policy.

---

## 7. Recap (returning after hours away)

`swarmbox-worktree recap [REPO_DIR] [--since EPOCH] [--peek] [--text]` summarizes each managed worktree since the user last looked:
the agents open in it (from `swarmbox-tabs list`), the commits newer than the mark and the files they touched, the last `verify`
result, uncommitted changes and how far it is ahead of its base. Worktrees with no new commit and no new verify run are *quiet* and
share one line in `--text`.

- **The mark** is `$XDG_DATA_HOME/swarmbox/recap-seen.json` (`{"seen_at": epoch}`); each recap moves it to now, except with `--peek`
  or `--since`. The first recap looks back 24 hours.
- **Test status** is the last `swarmbox-worktree verify` run in that worktree, kept as `last_verify` (`ok`, `exit_code`, `cmd`, `at`,
  `head`) in its record under `.meta/`; it is flagged `stale` once HEAD moves past the commit it ran on. Tests an agent runs by hand
  are not seen.
