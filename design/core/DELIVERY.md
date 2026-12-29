# Planned and implemented

Section 4 of [arquitetura.html](arquitetura.html), step by step: what was planned, when it was to be called ready, the commits, and the proof. The runs are in
[PROOFS.md](PROOFS.md), the choices in [DECISIONS.md](DECISIONS.md). The branch is `refactor/core`; nothing of it is on GitHub or in `main`.

| Step, and "ready when" | State | Commits | Proof |
|---|---|---|---|
| **1. The facade.** A journal on disk, unique ids, `swarmbox-core` with sessions, conversations and events; the test of the boundaries. *Ready: a test client lists, opens, sends and follows with the Studio off* | Done | `81d3b49b` `c679a901` `cd18acda` `7445d7a4`, then `319fb097` `e9d3c01b` | `core_agents.sh` with the Studio off, six real agents (PROOFS 1 and 8). The core killed at each point between writing and telling: `test_core_fall.mjs` |
| **2. The Sysop.** `bots-v1`, the Sysop as the only bot; Studio and cockpit stop opening its files; `m-v1` and the old app leave. *Ready: the store of the Studio reads no disk* | Done; that store no longer exists | `b494cf19` `ad1935de` `4d71e596` `1d1947a8` `2cb3b1b7` `ca42da91` | `bots_sysop.sh` with a real model; `test_bots_*.mjs`; the boundary guard |
| **T3.** The bridge on the two APIs. *Ready: the cases of the PoC pass both ways* | Done | `2d1f5b06` `91811f80` `d9c49e15`, one reply once: `ac99ef0c` | `t3.sh`, 43 steps with T3 itself, on its page and by its commands |
| **3. The core owns the box.** Wakes, pins, merges that wait, usage, long jobs, administration, settings leave the Studio; the sentinel leaves the Sysop; one owner of the power; one command. *Ready: all of it with `WEB=0`, and a VM really suspended comes back losing and repeating nothing* | Done with `WEB=0`. **The real VM is not proven** | jobs, settings, usage `9cd8099f`; worktrees, merges `c9d4c74d`; restart `48a79c45`; power `1c3611f0`; sentinel `51ed3600`; previews `6842fa34`; command `441b7a21` `1444ab44`, `9569e8bb` | `box_admin.sh`, `worktrees.sh`, `restart.sh`, `previews.sh`, `command.sh`. `power.sh` stops every process for 100 s and tells the message that came due once; that is not a suspended machine |
| **The Sysop's model** on the engine of the Chat, in a closed profile; its own engine leaves. *Ready: the same tests of isolation* | Done, for Claude Code and Antigravity | `d5e38d30` `d3cfae87` `f2f85668` | `tests/support/chat/real.sh closed`: the real programs against a model that does its worst, 12 of 12 on the last commit, and it fails when a wall is taken away (PROOFS 4.1 and 8); `test_core_closed.mjs`, `test_sysop_model*.py`. A kernel without Landlock: it does not start (decision 129) |
| **4. The edge.** The gateway has the port, identity, pairing, notices and previews; the voice gives text back. *Ready: a paired device uses the API away from home* | Done; **away from home was not tried through a real tunnel** | `584a7c36` `c311e838` `73bbf70a`, one signature once: `02d2690a` | `gateway.sh`: a telephone that has nothing but the port, speech to text with the real Whisper. `studio.sh` with `E2E_WAV`: the microphone of the page to the Sysop |
| **The new app.** *Ready: you operate the box from the phone without the Studio* | **On hold, by the owner.** What there is runs on the API | `fc089aa3` | `app.sh`, ten steps, in its web build only (PROOFS 6). No real telephone |
| **5. Clean-up.** Terminals and cockpit through the core; one registry of agents; folders apart; the bus leaves. *Ready: the list of violations is empty* | Done | registry, Chat block `c1d3b62f`; terminals `78d63b31`; files `2c9dc971`; Studio `f0cf66ec` `7a6b248e`; cockpit `7b88b734`; bus `1b2ff160` | The boundary guard has no exception left; `cockpit.sh`, `studio.sh`; `test_core_rooms.mjs`, `test_core_wire.mjs`; in the trial that decided it (branch `poc/core-terminal`) a key took 1.2 ms through the core against 1.0 before |

## The corners that are covered

- **Falls.** The core, the Chat engine, the bots, the Sysop's engine, the gateway, the Studio, T3 and its bridge are each killed in the middle of a turn: nothing is lost, nothing is told or said twice.
- **The same request again.** One that is asked again after a fall is done once; where nobody can know, the answer is `outcome_unknown` and nothing is repeated.
- **A merge.** That it merges is on disk before it does. A conflict, a base with changes of its own, a branch that landed by another way, an agent that closed: each is told with its reason, and no work goes away.
- **An agent that ended.** What stands there is a shell: it runs nothing that was written for the agent.
- **The first message** to an agent still drawing, one whose model is not there, one behind a notice or a question of trust.
- **Several clients on a terminal**, each of its own size; a slow one; one that leaves and comes back.
- **The door.** A signature written in another way, or used before a restart; a device revoked with things open; what changes the box asks the person first.
- **A person who answers elsewhere.** A permission answered in the Studio closes in T3, and the other way round.

## Out, or fragile, and why it is safe to leave

| What | Why it is safe |
|---|---|
| A machine really suspended | The rules go by the clock of the wall and are tested on both sides of each limit; the freeze shows the same jump. If a host behaves otherwise, a message that is an hour late is dropped and not said twice |
| A real tunnel, a real telephone, its notices | The gateway trusts the signature and not where a request comes from, so a tunnel gives nobody more. A telephone that gets no notice still sees everything when it opens |
| The app | On hold. The box does not depend on it |
| OpenCode's free models | Out of use for now (PROOFS 8). The program is the real one, with a real model of this machine and with a scripted one |
| An agent whose login ended and cannot be renewed: Grok tries again by itself for more than two minutes, and the box says that it works | Nothing is lost, and it can be stopped. With its own login, which has the token to renew, Grok renews it alone |
| 266: T3's agent process killed in the instant it is written to may lack its last words | Only what T3 shows. The conversation is whole in the box, and in every other client |
| 268: a page of T3 left open that connects again counts as one visit | The box stays awake as long as it does after any visit (10 minutes when it is `balanced`), once for each time the page connects again. It never sleeps earlier for it |
| 129: no Landlock, no Sysop | It refuses to start and says why. The other way would give its model a way to write |
| The box has two journals, `box-v1` and `bots-v1`, with no order between them | Each is whole by itself, and no client needs an order of the two |
| No way back to the old box | Decided: no compatibility. A new box is made beside the old one, which stays as it is |
