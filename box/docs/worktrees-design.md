# Git Worktrees for Multi-Agent Isolation (Design)

Status: **built**, beside [sessions-design.md](sessions-design.md).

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

## 3. Collision Detection & Interaction (`Ask` / `Auto` / `Off`)

Two settings of the box (Settings, no host reset required):
- `worktrees.when`: `"ask"` (default) | `"auto"` | `"off"`
- `worktrees.copy_env`: `true` (default) | `false`

When opening a new agent tab in a Git repo, resuming a parked session whose folder is in a Git repo, or launching an agent (any agent of the registry: `agy`, `claude`, `opencode`, ...) manually inside an interactive shell:
1. Check whether **another live terminal** is already running on the same Git working tree. (parked sessions do **not** count as collisions.)
2. **No collision:** opens directly in that directory with zero prompts.
3. **Collision detected:**
   - **`ask` (default):** in Web Studio, the unified **New agent** popover inspects the folder upfront (`repositories/check` of the [core](core.md)), highlights the active collision inline, and pre-selects **`New worktree`** (toggleable to **`Same folder`** via click or `W`) so its one button (`Start <agent> in a new worktree`, or Enter) launches with no second popup — and when no collision exists in a Git repo, the same inline toggle lets users opt into a new worktree proactively. (Waking a colliding `PARKED` pin uses a compact 2-button popover, and in an interactive shell `swarmbox-worktree guard` prompts `[W] New worktree / [S] Same folder / [C] Cancel`, switches `cwd` to the new worktree, and labels the terminal tab so the topbar Merge button appears immediately.)
   - **`auto`:** immediately creates the isolated worktree and shows a non-blocking status toast (or one-line shell notice).
   - **`off`:** opens directly in the same folder without prompting.

When a parked session collides and the user chooses **New worktree**, the new isolated worktree starts a fresh agent session (since `--continue` keys on directory path) while leaving the original folder untouched.

---

## 4. Merge & Conflict Flow

Git 2.47+ in the base image supports `git merge-tree --write-tree`, allowing SwarmBox to dry-run merges **in memory** with zero working-tree mutations.

Tabs running inside a worktree show a branch badge (`⎇ <branch> → <base>`) in the topbar. Clicking it opens a contextual popover whose primary button adapts to live Git state:

1. **Uncommitted changes in worktree:** primary action **`Commit & merge into <base>`** (with the same Squash, Close & remove and after-merge choices as the merge button): it sends the commit prompt into that worktree's tab and leaves the merge waiting in the core of the box (`worktrees` `commit` with `then`; `container/core/groups/worktrees.mjs`), which does it with no page open and after a restart too. Each time that agent ends a turn the core reads the worktree status: still dirty waits; clean with commits ahead merges like the merge button; a conflict asks the agent once to merge the base and resolve it, then waits again; a dirty base, a second conflict or nothing ahead stops it. The outcome is an event, `worktree.merged` or `worktree.merge_failed` with its reason; a merge that waits is shown in the popover with **Cancel merge** and is given up after an hour. **`Ask agent to commit`** stays as the commit-only action (the only one while the base has uncommitted changes).
2. **Clean worktree & 0 conflicts (and clean base repo):** primary action **`Merge into <base> & clean`** (1-click merge on `<base>`, closes the tab, removes the worktree and deletes the merged branch), plus secondary actions **`Merge & keep tab`** and **`Open PR`**.
3. **Merge conflict detected:** primary action **`Resolve conflict with agent`** — sends a prompt to the **worktree's own agent** to pull `<base>` into the worktree, resolve conflicts with full context, run tests, and commit. The main repository is never left conflicted. Once committed, the branch is fast-forwardable and flips to the 1-click clean merge state.
4. **Main repository dirty:** blocks local merge cleanly and suggests committing in the main folder first or opening a PR.
5. **Already merged upstream** (`landed_upstream`: the branch's changes are all in the base's upstream, as when GitHub merged its pull request, while the local base is behind): no merge, which would fork main from `origin`; primary action **`Pull <base> from <upstream>`** (`swarmbox repo pull`: fetch, then fast-forward only), after which the worktree reads as landed and can be closed. When main cannot fast-forward (commits of its own, another branch checked out, a tracked change) the reason is said in its place.

"Dirty" for the main checkout means a change Git tracks (staged, modified, deleted, unmerged): only that blocks a merge, pull, push or undo there. Untracked files stay where they are through all four; one at a path the operation would write is named and refused (`untracked_in_the_way`). Folders holding only worktrees registered in the repository (an agent's own, such as Claude Code's `.claude/worktrees/agent-*`) are not counted at all, in main or in a worktree. `repo-status` reports untracked files apart (`untracked_count`). While a git popover is open, the core fetches the repository's remote in the background at most once a minute (`swarmbox repo check`: no prompt, no tty, no auto-maintenance), so "behind origin" and "already in origin" are true; whenever main is behind its upstream and can fast-forward, the popovers offer the same pull.

The prompts these buttons type are in the box's language for agents: [web-terminal.md](web-terminal.md#language).

---

## 5. Lifecycle, Cleanup

| Tab state on close (`✕`) | Behavior |
| :--- | :--- |
| **Clean, 0 commits ahead** | The worktree and its empty `sb/wt-*` branch are removed with the last session in it (zero clutter, zero popup). |
| **Dirty or commits ahead** | In Web Studio, `✕` first opens the worktree popover in closing mode: commit, merge (always cleaning up), or **`Close & keep worktree`**; Esc cancels. A kept worktree closes the tab without deleting anything and surfaces under **`Pending worktrees (N)`** in the sidebar with 1-click **Reopen** or **Remove**. |
| **Parked** (instead of closed) | The worktree and its branch stay, held by the parked session until it is dismissed. |

A worktree tab open when the box stops comes back at its start, or parked ([sessions-design.md](sessions-design.md)).

**Worktrees made elsewhere.** Any worktree git knows of a repository of the box is listed (`outside`), whatever its name, its folder and the program that made it, with its branch, its
changes and its sessions. Nothing is written down for it. Its base is the one its program noted in git's config (`branch.<name>.…merge-base`, as `gh` and editors do), else the branch of the
main checkout; `adopt` records another. The box never removes it by itself: not when its last session ends, not after a merge, not in the cleanup, and `merge_all` leaves it out. `remove` does,
when a person asks for that one. The Studio shows one with nobody in it only when something in it waits.

**A cleaned worktree comes back.** A session keeps its folder when its worktree goes. The next message, or its resume, makes the worktree again in the same path, since agents know a conversation by
its folder. So a worktree where every session is settled does not hold the cleanup once it is merged; one that is not merged does.

**Cleanup assistant.** `swarmbox worktree clean [REPO_DIR] [--days N] [--yes] [--table]` sweeps what the rows above leave behind. It lists every managed worktree with its size on disk and marks one for removal when it is **merged** (its `HEAD` is already in its base) or **idle** (no commit, checkout or reset for `N` days, 14 by default) and nothing holds it: no uncommitted or untracked change, no open tab (agent or shell) inside it, no pin (open or `PARKED`), and not the current directory. If `swarmbox-tabs` cannot list the tabs, every worktree is held. Local `sb/*` branches that no worktree checks out and that are already in the base are listed too. It is a dry run unless `--yes` is given. A merged worktree goes with its `sb/*` branch. An idle unmerged worktree goes but keeps its branch, so no commit is lost. `git worktree remove` runs without `--force`, so a worktree that changed after the scan is refused, not discarded.

---

## 6. Minimal Sysop Integration

The sysop's MCP server ([sysop.md](sysop.md)) adds little:
- **`box_state`** lists each folder with its agents and its `pending_worktrees`.
- **`tab`** with `action: open` takes an optional boolean `worktree: true`, which opens the agent in a new worktree.
- **`worktree`** (`action`: `status` | `merge` | `remove`, `target`: a live tab or a pending worktree, `clean` for merge) calls
  `swarmbox-worktree`: `status` is read-only; `merge` and `remove` pass through the sysop's risk policy.

---

## 7. Recap (returning after hours away)

`swarmbox worktree list [REPO_DIR] [--since EPOCH] [--peek] [--text]` summarizes each managed worktree since the user last looked:
the agents open in it (from `swarmbox session list`), the commits newer than the mark and the files they touched, the last `verify`
result, uncommitted changes and how far it is ahead of its base. Worktrees with no new commit and no new verify run are *quiet* and
share one line in `--text`.

- **The mark** is `$XDG_DATA_HOME/swarmbox/recap-seen.json` (`{"seen_at": epoch}`); each recap moves it to now, except with `--peek`
  or `--since`. The first recap looks back 24 hours.
- **Test status** is the last `swarmbox repo verify` run in that worktree, kept as `last_verify` (`ok`, `exit_code`, `cmd`, `at`,
  `head`) in its record under `.meta/`; it is flagged `stale` once HEAD moves past the commit it ran on. Tests an agent runs by hand
  are not seen.

---

## 8. The command

`swarmbox-worktree` (JSON on stdout; exit 1 on a failure, 2 on a usage error) is what the Web Studio, the shell guard and the sysop call.
Besides `create`, `status`, `merge`, `remove`, `cleanup`, `repo-status`, `fetch`, `pull`, `verify`, `recap` and `guard` above:

| Subcommand | What it does |
| :--- | :--- |
| `inspect DIR` | whether a folder is in a Git repository and in a worktree, with its paths and `HEAD` |
| `list [REPO_DIR]` | the managed worktrees |
| `diff PATH [--base REF] [--file FILE]` | the unified diff of a worktree's branch against its base |
| `sync PATH [--base REF] [--rebase]` | brings a clean worktree up to its base by merge or rebase; aborts cleanly on a conflict, and refuses while another Git operation is in progress there |
| `push DIR [--stream]` | pushes the current branch to its upstream (or `origin`); `--stream` passes Git's progress and the pre-push hook's output as they come |
| `undo-merge DIR` | undoes the last merge SwarmBox made in that repository, only while `HEAD` has not moved and the tree is clean |
| `adopt PATH [--base REF] [--onto BRANCH]` | a worktree another program made becomes one of the box, with the branch it goes back to; under the worktree root it also gets the local files of a new one. `--onto`: nobody worked in it yet, and it begins at that branch (`not_empty` otherwise) |
| `restore PATH --repo DIR --branch NAME [--base REF]` | a worktree that was cleaned, again in the same folder: from its branch, or from its base when the branch is gone |
| `scan` | every folder under the worktree root: the worktrees Git knows (one without a record gets one back) and the orphans it does not |
| `remove-orphan PATH` | deletes one orphan folder found by `scan` |

