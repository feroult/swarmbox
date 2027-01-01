# T3 Code as a first-class door to the box

**Stages 0 and 1 are built; the rest is a plan.** Written 2026-12-30 against T3 Code `0.1.19-nightly.20261228.6952` and `47f996f1`. What exists today is in [box/docs/t3.md](../../box/docs/t3.md).

## Goal

Somebody who only ever opens T3 has all of SwarmBox that matters in daily work, and feels one product. The Web Studio, the phone app and the command stay
whole, at the same time, on the same sessions. T3 is the attractive door; it is never the owner of anything.

## The rules

1. **The box decides, the adapter translates.** A rule about worktrees, merges, agents or bots lives in the core or the bots service. `container/t3` holds
   only "what T3 calls this". If the Studio would want it too, it does not belong in the adapter.
2. **Only the public contracts.** The adapter is a client of `box-v1` and `bots-v1` like any other. What it lacks is added to the contract for everybody.
3. **T3's words stay in `container/t3`.** No core file, schema or client names T3.
4. **T3 is not patched.** Settings, its agent protocol (ACP) and its own API are used as they come.
5. **Removing the addon loses nothing** but T3's own view of it. Sessions, worktrees and bots remain.
6. **One owner for each thing.** Worktrees, merges and clean-up belong to the box. T3's equivalents are pointed at the box or left off.

```
 T3 page ── T3 server ──ACP──> adapter (container/t3) ──box-v1──> core ──> agents, worktrees, previews
                    <──its API──        └─────────────bots-v1──> bots (Sysop)
 Studio, phone app, `swarmbox` ─────────────────────── box-v1, bots-v1 ──┘
```

## What was tried

A throw-away T3 with a false agent, 2026-12-30:

| Question | Answer |
|---|---|
| Can a thread that already runs be pointed at a worktree that exists? | **Yes.** `orchestration.dispatchCommand` with `thread.metadata.update` (`branch`, `worktreePath`). The next message resumes the same session with the new folder |
| Does the page follow? | **Yes.** It shows the branch, the folder and "Changes vs main"; the diff panel lists the files of the worktree |
| Do commands of ours show in the `/` menu? | **Yes**, by `available_commands_update`, with their descriptions |
| Does the effort of an agent show? | **Yes**, beside the model, by a config option of the category `thought_level` |
| How does the adapter log in to T3's API? | `t3 auth session issue`, then `/api/auth/websocket-ticket`, then `/ws?wsTicket=...&orchestrationProtocol=2` |

Read in T3's settings, not tried: `worktreesDirectory` says where T3 creates its worktrees; every automatic clean-up of worktrees is off by default.

## Where we are

| Capability | In T3 today | Target |
|---|---|---|
| Sessions and bots, both ways, live | yes | keep |
| Permissions, questions, stop, steer, images, plans, steps | yes | keep |
| Worktree of an agent opened elsewhere | its branch, folder and diff | keep |
| New agent in a worktree | a worktree of the box | keep |
| Two agents in one folder | the box's `worktrees.when` is followed | keep |
| Commit, sync, merge, resolve | commands, with the box's checks | keep |
| Model, mode, effort | chosen in T3 or in the box | keep |
| Context and cost of a session | context meter, with the cost, and `/usage` | keep |
| Commands and skills of the agent | in the `/` menu, one list for all agents | keep |
| Agent not signed in | an error | the link to sign in, in the thread |
| Previews | `/previews` | a link in the thread |
| Administration of the box | no | the Sysop in plain words; a link to the Studio |
| Opening T3 | one address that lets the person in, from Settings or `swarmbox t3`; the install does not offer it | one address, one step |

## The experience

- **First visit.** The install offers T3 as the way in. `swarmbox url` and the Studio give its address with a pairing link. An agent with no login says so in its thread, with the link.
- **New task.** Choose the repository, the agent, its model and effort, "New worktree" or "Current checkout", and write.
- **Somebody is already there.** `ask`: a form, "Own worktree" or "Same folder", before the agent starts. `auto`: a worktree at once. `off`: the same folder.
- **During.** Steps, plans, questions, diff against the base, context used. The same session in the Studio at the same time.
- **The end.** `/merge`: the result, or why not, with the next step. The thread then says where the work went, and points at the repository when its worktree is gone.
- **Everything else.** "Sysop, install Codex", "Sysop, share port 3000": it asks before it acts, as today.

### Commands

| Command | Box call | Says |
|---|---|---|
| `/status` | `worktrees/status` | branch, base, ahead and behind, whether it can merge |
| `/commit` | `worktrees` `commit` | the agent commits |
| `/sync` | `worktrees` `sync` | done, or the conflicts |
| `/resolve` | `worktrees` `resolve` | the agent resolves |
| `/merge [squash] [push]` | `worktrees` `merge` | merged, waiting for the agent, or what blocks it |
| `/previews` | `previews` | the addresses |
| `/usage` | `usage` | tokens and estimate |
| `/studio` | | a link to this session in the Studio |

A command of the agent with the same name wins, and ours is then `/box-NAME`. The adapter runs its own commands and never sends them to the agent. Built in `container/t3/commands.mjs`. Left out: `/isolate` (move a session to a
worktree), because an agent finds its conversation by the folder; a new thread with "New worktree" does it.

## Settled: one concept for the box and T3

**Agreed 2026-12-31: what the box calls parked is what T3 calls settled.** The order below is built, with the box's own commands. The box may change for it, as long as the Studio stays whole.

### What was found in real use (2026-12-30 and 31)

- The bridge settles a thread when its session is closed, and never reads a settle made in T3.
- It forgets the pair of a closed session. A message in that thread then opens a new agent with no memory, and nothing says so.
- "New worktree" is adopted by the box, but T3 starts it from `origin`, and its page offers the default branch of the repository before the one checked out. One thread began on a `main` two days old while the work was on another branch.
- Model, mode, context, cost, commands and background tasks are in `conversation.live`, and the bridge passes none of them on.
- `worktree clean` holds every worktree that has a parked session.

### The states

| | In the box | In T3 |
|---|---|---|
| Settled: done for now | `parked`, by a person or a client | settled |
| Interrupted: the box restarted | `parked`, by the box | stays in the list |
| Closed: not needed any more | `closed` | archived; the pair is kept |

- `parked` keeps its name in the API and gains its reason. The clients say "Settled" ("Resolvida").
- A message to a settled session wakes it. The core does it, for every client; today each client has to.
- An agent at work is not settled, in a chat or in a terminal: T3 and the chat refuse it already.
- T3's own timers for settling are off. The box knows of the merges it makes itself; T3 only knows of pull requests.
- A message in the thread of a closed session goes on with its conversation: `resume` opens a closed chat again, for every client. Where that cannot be, the thread says that it begins anew.

### The worktrees of what is settled

- One that is merged and has nothing uncommitted may be cleaned while its session stays settled, with its conversation.
- When the session wakes, the box makes the worktree again in the same folder, from its branch, or from its base when the branch is gone. The folder has to be the same: agents find a conversation by it. Proved with the real T3 and the real agents (`tests/e2e/t3.sh`).
- One that is not merged, or has changes, is held as today.
- Cleaning stays something a person asks for, in the box's own assistant. T3's clean-up stays off.

### A worktree made from T3 is like one made in the Studio

- T3's settings: start from the local branch, prefix `sb`. What a person chose there stays.
- When its base is behind the branch of the checkout, the person is asked before the agent starts. The worktree is still empty, so moving it loses nothing.
- A folder changed in T3 is put back: an agent cannot move while it has a conversation.
- A thread of a session that has a worktree is born in it, and is not moved there after its first turn.
- A worktree removed on T3's page is made again by the next message. One merged by a pull request is "landed": the box says that the branch is to be pulled.
- The worktree scripts of a project in T3 run in it, before the agent when T3 waits for them (`tests/e2e/t3_api.sh`).

### A worktree nobody told the box of

The box takes any worktree git knows of a repository, whatever its name, its folder and the program that made it: a later client gets this for nothing.

- One outside the folder of the box is shown with its branch, its changes and its sessions. Its base is the one git or its program wrote down; otherwise it is the branch of the main checkout. The window of the merge names it, and `adopt` records another.
- It is never removed by itself. The clean-up lists it and leaves it; a person removes it by itself.

### How attributes stay the same

The last value both sides had is kept. One side changed: the other takes it. Both changed: that of the box stays. Title and effort work so today; every other attribute uses the same code, and is compared again at every start. Each has four tests: changed in the box, in T3, in both, and while the bridge was away.

T3's pins, tags, order and snooze stay in T3: they are how one person looks at a list.

### What a person of T3 found (2027-01-01)

A day in a test box as a person of T3, and then the other way round. What was wrong, and the rule it left:

- Supervised and Plan were drawn by T3 and ignored by the agents. **A control T3 shows has to hold.** The mode of a session is T3's Permissions. Plan is an option of ours in the menu of the agent: T3 has its own button only for the agents it runs itself, and for any other its page hides it and says "no plan" with each message. Read as a choice, that took a planning agent to full access. What an agent lacks falls to what asks more, never to less.
- A thread made again begins with Full access in T3. It says nothing of the session: the box tells T3, or an agent that asks would be freed by a default.
- "Edit from here" looks like `/clear` to an agent: a new session in the same thread. The words T3 puts before the message tell them apart. Neither is sent to the agent as `/clear`: only Claude Code knows it, and there it also wiped the message that came right after. The thread moves to a new session of the box instead, and the old one is closed.
- T3 removes a worktree by git itself, a moment after the thread. The box cannot stop it, so the work goes to the branch.
- T3 asks an agent for small texts of its own. Without one it shows an error for each new worktree, so the bridge is that agent.

### The order

1. Contract, then core: the reason of `parked`, a message that wakes, no parking of an agent at work.
2. Bridge: settled both ways, the pair kept after a close, the conversation that goes on.
3. Worktrees: T3's settings, the question about the base, the clean-up and the folder made again.
4. Studio and phone app: the group and its words.
5. Model, mode, context, cost and commands (stage 2 below).

## The stages

Each one is of use alone and ends with the real T3 in a test box, the Studio open beside it.

### 0. The ground
- `container/t3/server.mjs`: a client of T3's API (login, ticket, reconnect, `dispatch`). The only file that knows that protocol.
- At start it checks the version and that each call answers. What fails is switched off and logged; threads go on by the `t3` command as today.
- The probe above becomes a test with a false agent, run before any change of the pinned version.
- To prove before stage 2: one T3 provider for each agent (see Decisions).

### 1. Worktrees, both ways
- **Box to T3:** a session with a worktree has its thread at that branch and folder. It follows a change, and goes back to the repository when the worktree is removed.
- **T3 to box:** `worktreesDirectory` is the box's folder, so that `scan` adopts what T3 creates. The base must be the branch the person chose, so the contract gains `worktrees` `adopt` (the folder; `base`).
- **Collision:** the core answers it for every client (`repositories/check` with `worktrees.when`); the adapter only draws the form.
- **Clean-up:** T3's stays off. When a session ends and its worktree is gone, its thread goes back to the repository.
- **Names:** a thread and its session have one name, given on either side.
- Done when: an agent made on either side has the same branch and diff in both, and merges from both.

### 2. The controls
- The commands above, and those the agent has (`conversation.live.commands`) in the same menu.
- Model, mode and effort from `conversation.live`, changed by `PATCH /v1/sessions/ID`. A change in the Studio shows in T3.
- Context used by `usage_update`.
- Done when: a task goes from the first message to a pushed merge without leaving T3.

### 3. The front door
- `--with t3` in the first choices of the install; a setting for the client that `swarmbox url` gives first.
- "Open in T3" in the Studio, with a pairing link; "Open in the Studio" from T3.
- Sign-in of an agent in its thread, by the group `logins`.
- Remote: the domain of the previews is set when T3 is installed, or the message says exactly what is missing.
- Done when: a new user, on a clean machine and then on a phone, gets to the first answer without the documentation.

### 4. The rest of the box
- Previews an agent shares are said in its thread. Long jobs show their progress.
- Threads by themselves: T3's fork, side chat, rollback and scheduled tasks, each tried over the box and then supported, or said not to work.
- The Sysop has what it needs to administer from T3, with approvals.
- Done when: every line of "Where we are" is at its target or in "What stays out".

## What the contract gains

Useful to every client, so written in `contracts/box-v1` first, with examples:

- `worktrees` `adopt`: a worktree made by another program, with its base.
- A session moved to a worktree (`/isolate`), refused while a turn runs. The agent's memory of the conversation may not follow the folder: to prove for each agent.
- The answer to "may a new agent start here?" with the setting already applied.

## Risks

| Risk | Answer |
|---|---|
| T3's API is internal and its versions are nightly | pinned version, one file, the probe before each bump, the fall back to the `t3` command |
| T3's own Git and pull request buttons pass by the box's checks | the box reads Git again and never trusts its own memory; said in the guide |
| T3's own providers (Codex, Claude) start agents the box does not see | off at first, as today; said in the guide |
| Two clean-ups remove each other's work | only the box's |
| A second login (the pairing) puts people off | the link from the Studio and the install; the pairing stays, since T3 can run commands |
| The Studio falls behind | rule 1: a feature lands in the core with a test on `box-v1`, then in the clients |

## What stays out

Terminals of the box's sessions, addons, stacks, settings, updates and the gallery of previews stay in the Studio, one link away. T3 has a terminal of its own, whose shells the box does not list.

## Decisions for the owner

1. **One provider for each agent, or one "SwarmBox".** Today the agent takes the place of the model, which leaves no natural place for the real model.
   Agreed 2026-12-30: one for each agent, with its own models, if it is proved and old threads survive.
   Found 2027-01-01: not needed for the models. T3 shows options of the category `model_config` beside the agent, so the model and the mode are there, and no old thread changes.
2. **Default for a new agent from T3.** Agreed: follow `worktrees.when`, so that all clients behave alike.
3. **Which client is offered first.** Agreed: the Studio until stage 3 is done, then T3 as the first choice of a new install.
