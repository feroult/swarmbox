# `swarmbox-tasks`: a proposed definition

A proposal for discussion. None of it is implemented.

A **task** is a request you leave and come back to review. One agent works on it, in a worktree of its own. Nothing reaches the
base branch without your approval.

## Examples

**A group, put together step by step.** Nothing starts until you say it is ready.

```sh
cd ~/shop-api
swarmbox-tasks group new "Shop fixes" --limit 2        # answers: g3

swarmbox-tasks add -g g3 "Fix the cart total" \
  -d "With more than one unit the total ignores the quantity. See src/cart.py." \
  --check "3 units of 10.00 add up to 30.00" \
  --check "The total has two decimals" \
  --test "pytest tests/test_cart.py"

swarmbox-tasks add -g g3 "Paginate the product list" -a codex
swarmbox-tasks add -g g3               # no title: opens the form in the editor

swarmbox-tasks list -g g3
swarmbox-tasks ready -g g3             # now it may start
```

**A single task**, queued at once:

```sh
swarmbox-tasks add "Update the API docs"
swarmbox-tasks add --draft "Think about the cache"     # only kept, open
```

**Follow and decide:**

```sh
swarmbox-tasks
swarmbox-tasks show 12
swarmbox-tasks diff 12
swarmbox-tasks reply 12 "Round to two decimals"
swarmbox-tasks approve 12
```

**An agent that is already open picks one up:**

```sh
swarmbox-tasks take                    # the next one it may take
swarmbox-tasks take 12
```

## The task

| Field | Option | |
|---|---|---|
| Title | the text of `add` | required, one line |
| Description | `-d TEXT` | context, where to look, what to leave alone. `-d -` reads stdin |
| Criteria | `--check TEXT`, repeatable | what must be true for the task to be met |
| Test | `--test COMMAND` | run by the box in the worktree; exit 0 passes |
| Assignee | `-a` | see "Who does it" |
| Repository | `-r DIR` | the one of the current folder |
| Base | `--base BRANCH` | the repository's current branch |
| Group | `-g GROUP`, its ID or name | none |

Everything but the title is optional. All of it goes into the request the agent gets.

`add` with no title and `edit ID` open the same form in the editor, and `add - < task.md` reads it. It is plain Markdown:

```markdown
# Fix the cart total

With more than one unit the total ignores the quantity.
See src/cart.py.

- [ ] 3 units of 10.00 add up to 30.00
- [ ] The total has two decimals

test: pytest tests/test_cart.py
```

### Was it met?

Two different things, which the review never mixes:

- **The test is a fact.** The box runs it and keeps the result and the commit it ran on.
- **A criterion is the agent's claim.** It answers each one with evidence: `check 1 "covered by test_total"`. The user confirms it in
  the review.

`done` needs an answer to every criterion and a passing test. An agent that cannot get there uses `check 2 --not-met "reason"` or
`ask`. `approve` refuses a failed test unless given `--anyway`.

## Commands

### Prepare

| Command | What it does |
|---|---|
| `group new NAME [--limit N] [-d TEXT]` | A new group, in preparation |
| `group [list]`, `group show GROUP` | The groups, with phase, progress and limit |
| `group edit GROUP [--name] [--limit] [-d]` | Changes a group |
| `group forget GROUP` | Drops a group with no open task from the list |
| `add [options] TITLE...` | A new task. Several titles make several, all or none |
| `edit ID [options]` | Changes a task that has not started |
| `assign ID WHO` | Sets the assignee of a task that has not started |
| `move ID --first` or `--before ID` | Changes the order |

With several titles, each needs a space in it, so forgotten quotes are a clear error and not several tasks. `-d`, `--check` and
`--test` take a single title.

### Release

| Command | What it does |
|---|---|
| `ready ID...` or `ready -g GROUP` | May start |
| `hold ID...` or `hold -g GROUP` | Back to preparation. Nothing new starts; what runs goes on |
| `limit [N] [-g GROUP]` | Shows or sets how many work at once |

### Follow and decide

| Command | What it does |
|---|---|
| `list [-g GROUP] [-r REPO] [--all]` | What is open. The default with no arguments |
| `show ID` | The form, state, criteria with evidence, test, report and history |
| `diff ID` | The changes, and the commit they belong to |
| `reply ID TEXT` or `--pick N` | Answers a question, or asks for changes in a review |
| `approve ID [--at COMMIT] [--anyway]` | Merges into the base, locally, and removes the worktree. Never pushes |
| `undo ID` | Undoes that approval |
| `discard ID [--yes]` | Ends it without a merge; deletes worktree, branch and commits |
| `retry ID` | Queues a failed task again, in a new worktree |
| `forget ID` | Drops an ended task from the list |
| `wait ID...` | Waits until each needs you or ends; for scripts |

### For the agent

| Command | What it does |
|---|---|
| `take [ID] [-g GROUP]` | Takes a task; answers with its form and the folder to work in |
| `check N TEXT` or `check N --not-met TEXT` | Answers criterion N |
| `done [REPORT]` | Finished: to review |
| `done --no-changes REPORT` | Finished, and the task asked for no code change |
| `ask QUESTION [--option TEXT]...` | Needs a decision |
| `drop REASON` | Gives the task back |

Only `take` has an ID: the others know their tab (`HC_TERMINAL_ID`), and a tab holds one task at a time. `done` refuses at once, and
says what is missing: uncommitted changes, no commit, an unanswered criterion, a failing test.

### For the Studio

`tick` looks at the tasks, resumes what was cut short and starts the next ones.

## Who does it

| Assignee | When there is room |
|---|---|
| none given | the box opens the default agent |
| `claude`, `codex`, ... | the box opens an agent of that kind |
| `t5`, a tab | the box hands it to that agent once it is free |
| `none` | the box opens nobody; it waits for a `take` |

- **One taker.** Ownership is written in a transaction; the second gets `taken`.
- `take` gives a **ready** task, in queue order, not reserved to another tab or kind, and only within the limit (`no_room`).
- The task gets its own worktree even when the agent was open elsewhere.
- A tab the box opened closes with the task. A tab that was already there stays.
- `drop` puts it back to `open`. With commits already made, the worktree stays and the next one goes on from there.

## Groups

Tasks of one piece of work, from any repository. A task is in one group at most.

| Phase | When | Its tasks |
|---|---|---|
| in preparation | new, or after `hold` | open; none starts |
| ready | after `ready` | queued, in order |
| running, done | derived from the tasks | |

A task added to a ready group is queued at once, or stays open with `--draft`. There is no approving a group: that is per task.

## IDs and relations

A task is a number, `12`; a group is `g3`. Both are per box and never reused. (`t5` is already a tab.) Every task keeps:

- its group, and who made it: the user, the Sysop with its goal, or an agent's tab
- who it was meant for, and who took it
- repository, base, branch (`sb/task-12`) and worktree
- the commit under review and the merge commit
- criteria, evidence, the test's result, and a history with time and author

The tab carries the label `swarmbox.task=12`.

All of it is exposed **by the command** (`show 12 --json`, `group show g3 --json`, `list --all --json`), never by reading the
database. That JSON is the versioned contract.

## Limit

`limit 3` is the box's, from 1 to 8, 2 by default. `limit 1 -g g3` is the group's.

1. A task starts when both the box **and** its group have room.
2. There is one queue. When the first is held by its group, the next that can start does.
3. Only work takes a place. A question and a review do not.
4. A task you answer goes on at once, even over the limit for a moment.
5. Lowering the limit stops nobody.
6. Agents opened by hand do not count, unless they took a task.

## States

`open → ready → starting → running ⇄ needs_you → review → approving → approved`, and `discarded`, `failed`.

| State | Who moves it on |
|---|---|
| `open` | the user or the Sysop, with `ready` |
| `ready` | the box, or an agent with `take` |
| `starting`, `approving` | the box |
| `running` | the agent, with `done` or `ask` |
| `needs_you` | the user, with `reply` |
| `review` | the user, with `approve`, `reply` or `discard` |
| `approved` | the end; `undo` goes back to `review` |
| `failed` | the user, with `retry` |

- No state is set by hand: each step is an action. "Approved" always means the user approved it.
- `starting` and `approving` are written **before** acting, so after a crash `tick` knows what was under way.
- An agent that stops without `done` goes to `review`, marked "stopped without saying so". This is today's detection, as a fallback.
- After a restart in mid-turn a task stays `running`. If its agent does not go on, it becomes `needs_you`, not `review`.

## Who may do what

| | User | Sysop | Agent | Box |
|---|---|---|---|---|
| Create, edit, order, assign | yes | yes | yes | |
| `ready`, `hold` | yes | when asked to run it | only what it created | |
| Take, report, ask | | | only its own task | |
| Start the next, resume | | | | yes |
| Reply | yes | when asked | | |
| Approve, undo, discard | yes | with the user's confirmation | | |

The limits on agents prevent mistakes. They are **not** a security barrier: an agent with the repository can run `git` itself.

## Approving

Refusals change nothing: `moved` (commits after what you saw), `dirty`, `conflict`, `dirty_base`, `secrets_found`,
`scan_unavailable` (a scan that did not run is never "clean"), `test_failed` and `test_not_run`, `from_agent`.

The Studio sends `--at` with the commit of the diff on screen. `undo` works while the approval is the last merge and the base has not
moved.

## Output

Text by default, `--json` on every command. A failure is `{"err": CODE, "msg": TEXT}`, as in `swarmbox-tabs`. Exit codes: 0 done, 1
refused or failed, 2 usage, 4 no herdr-core, 5 timeout.

## Architecture

```
Studio ──────────────────┐
Sysop (its `task` tool) ─┼─► swarmbox-tasks ─► swarmbox-worktree, swarmbox-tabs, swarmbox-pins
people, scripts, agents ─┘        │
                                  └─ ~/.local/state/swarmbox/tasks.db (SQLite)
```

- **All the rules are in the command.** `/api/tasks` and the Sysop's tool only run it.
- **SQLite** comes with Python, and `swarmbox-usage` uses it already. Every change is a transaction.
- **A start checks the state in the same transaction**, so a discarded task never starts.
- **A start can be repeated.** The branch and the tab's label carry the ID, so `tick` finds what was already made.
- **The Studio's server moves the queue.** It runs `tick` when an agent changes state, when a task changes, and every few seconds
  while a task is open. No browser is needed. `swarmbox power wake` works in a similar way: the command records, the server acts.

### What the other commands need

| Command | |
|---|---|
| `swarmbox-tabs open` | `--label KEY=VALUE` |
| `swarmbox-worktree create` | open a branch that already exists, for `undo` |
| `swarmbox-worktree merge` | `--expect COMMIT` |
| `swarmbox-worktree verify` | run in the worktree; today it runs in the main checkout |
| secret scan | `swarmbox-secrets`, from `lucas/secrets-before-push` |

## Possible order

1. The form, groups with `ready` and `hold`, `-a` by kind, `done`, `check`, `ask`, `approve`, `reply`, `discard`, `retry`, `forget`,
   `limit`, `tick`.
2. `take`, `drop`, `assign` to a tab, `undo`, `move`, `wait`.
3. `add --after ID`: starts once another task is approved, with its code.
