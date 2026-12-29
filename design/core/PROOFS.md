# What was proved, and how to prove it again

Each stage adds its runs here: the command, when, and what it printed.

## 1. The core, with the six real agents (2026-12-29)

A whole box from this branch in nested Podman, the Web Studio off, each agent with its real login, all six at once. The core is restarted once, when all six have a turn
in progress. The driver speaks `box-v1` only, and every answer is checked against the contract.

```
dev/dev-build.sh --tag swarmbox-test-core1
E2E_IMAGE=swarmbox-test-core1 sh tests/e2e/core_agents.sh
```

"sent twice": the agent had just started and dropped the first message; the core said so (`outcome_unknown`) and the driver sent it again, as a person would.

```
== claude
PASS a chat opens with a message and answers (installed, mode default) 1466 ms
PASS who listened holds the same conversation as who asks (12 messages) 883 ms
PASS it asks before it runs a command, once allowed it does (1 asked) 1952 ms
PASS a turn is stopped  1566 ms
PASS a message waits for the end of the turn, another is taken back  4545 ms
PASS the core falls in the middle of a turn: nothing is lost or told twice  43674 ms
PASS the same session in the terminal and back, with its memory  2875 ms
PASS it closes, with an event  4 ms
PASS a terminal of its own: opened, told, closed  2084 ms
ALL PASS
== codex
PASS a chat opens with a message and answers (installed, mode untrusted) 2404 ms
PASS who listened holds the same conversation as who asks (14 messages) 1289 ms
PASS it asks before it runs a command, once allowed it does (1 asked) 2716 ms
PASS a turn is stopped  1559 ms
PASS a message waits for the end of the turn, another is taken back  6974 ms
PASS the core falls in the middle of a turn: nothing is lost or told twice  39207 ms
PASS the same session in the terminal and back, with its memory  4553 ms
PASS it closes, with an event  2 ms
PASS a terminal of its own: opened, told, closed  2491 ms
ALL PASS
== copilot
PASS a chat opens with a message and answers (installed, mode ask) 6357 ms
PASS who listened holds the same conversation as who asks (14 messages) 1910 ms
PASS it asks before it runs a command, once allowed it does (1 asked) 3690 ms
PASS a turn is stopped  1568 ms
PASS a message waits for the end of the turn, another is taken back  15624 ms
PASS the core falls in the middle of a turn: nothing is lost or told twice  24953 ms
PASS the same session in the terminal and back, with its memory (sent twice) 11873 ms
PASS it closes, with an event  798 ms
PASS a terminal of its own: opened, told, closed  6953 ms
ALL PASS
== grok
PASS a chat opens with a message and answers (installed, mode default) 2455 ms
PASS who listened holds the same conversation as who asks (9 messages) 1413 ms
PASS it asks before it runs a command, once allowed it does (1 asked) 2799 ms
PASS a turn is stopped  1569 ms
PASS a message waits for the end of the turn, another is taken back  12789 ms
PASS the core falls in the middle of a turn: nothing is lost or told twice  33099 ms
PASS the same session in the terminal and back, with its memory  3601 ms
PASS it closes, with an event  1087 ms
PASS a terminal of its own: opened, told, closed  2706 ms
ALL PASS
== opencode
PASS a chat opens with a message and answers (installed, mode ask) 3795 ms
PASS who listened holds the same conversation as who asks (15 messages) 1150 ms
PASS it asks before it runs a command, once allowed it does (1 asked) 3519 ms
PASS a turn is stopped  1571 ms
PASS a message waits for the end of the turn, another is taken back  16449 ms
PASS the core falls in the middle of a turn: nothing is lost or told twice  27643 ms
PASS the same session in the terminal and back, with its memory (sent twice) 9060 ms
PASS it closes, with an event  16 ms
PASS a terminal of its own: opened, told, closed (sent twice) 9699 ms
ALL PASS
== agy
PASS a chat opens with a message and answers (installed, mode null) 4741 ms
PASS who listened holds the same conversation as who asks (9 messages) 2673 ms
PASS it asks before it runs a command, once allowed it does (n/a: it has no mode that asks) 0 ms
PASS a turn is stopped  1571 ms
PASS a message waits for the end of the turn, another is taken back  45023 ms
PASS the core falls in the middle of a turn: nothing is lost or told twice  5046 ms
PASS the same session in the terminal and back, with its memory  6589 ms
PASS it closes, with an event  334 ms
PASS a terminal of its own: opened, told, closed  5041 ms
ALL PASS
```

## Stage 2: the bots, with the Sysop on its real model

`E2E_IMAGE=swarmbox-test-core1 sh tests/e2e/bots_sysop.sh`, 2026-12-29: a whole box in nested Podman, the Sysop on Claude Code with the owner's login, driven by
`bots-v1` only (every answer checked against the contract) and by the addresses of the Studio's panel. The step of the killed engine ran apart, on the same box.
It found two faults, both fixed: a new box said that the Sysop was installed, and an ask went on waiting for a moment after it was answered.

```
PASS a new box says it is not installed, and it works once it is  646 ms
PASS it answers, and who listens gets it word by word and holds the same view as who asks (9 pieces) 4060 ms
PASS it asks before it types in a terminal: refused it does not, allowed it does (asked 1) 10861 ms
PASS what it is told to remember is in its memory and outlives the conversation  8220 ms
PASS a routine is made by words, runs, is paused and ends (every 60 s) 63065 ms
PASS a turn is stopped; another waits for its end  14419 ms
PASS the service of the bots is killed in the middle of a turn: the turn goes on, nothing is lost or told twice  11459 ms
PASS the panel of the Web Studio asks and shows it (127.0.0.1:7681) 2342 ms
PASS the engine is killed in the middle of a turn: the turn ends and says why, the engine comes back, and it answers (failed, lost) 5050 ms
```

Slow suite in its container: 22 files, 0 failed (`tests/slow/test_bots_browser.py` drives the panel of the bot over the real services).

## T3 Code, itself, over the box

`E2E_IMAGE=swarmbox-test-core1 sh tests/e2e/t3.sh`, 2026-12-29: a whole box in nested Podman, the addon `t3` installed from the internet as a person would, the
six agents and the Sysop with their real models and the owner's logins, T3's commands, and T3's own page in a headless Chromium through the preview. It found
three faults, all fixed: only the agent of the last thread could be chosen in T3 (it takes the list of one thread as that of all), an answer cut by the fall of the bridge stayed cut, and
an agent installed later was not known.

```
PASS T3 is not there, then it is installed and works with nothing else to do  8448 ms
PASS the link of pair opens T3 through the preview, and is good for one browser (t3.localhost:7681) 1211 ms
PASS claude: a conversation of another client is a thread of T3, with what comes later  9889 ms
PASS codex: a conversation of another client is a thread of T3, with what comes later  11147 ms
PASS grok: a conversation of another client is a thread of T3, with what comes later  11255 ms
PASS opencode: a conversation of another client is a thread of T3, with what comes later  11521 ms
PASS claude: what is written in T3 is said in the same session, once  2152 ms
PASS codex: what is written in T3 is said in the same session, once  1964 ms
PASS agy: a conversation of another client is a thread of T3, with what comes later  13200 ms
PASS grok: what is written in T3 is said in the same session, once  2925 ms
PASS claude: a permission is asked in T3, and its answer there counts (1 asked) 3028 ms
PASS opencode: what is written in T3 is said in the same session, once  3799 ms
PASS copilot: a conversation of another client is a thread of T3, with what comes later  16649 ms
PASS codex: a permission is asked in T3, and its answer there counts (1 asked) 3603 ms
PASS agy: what is written in T3 is said in the same session, once  3935 ms
PASS agy: a permission is asked in T3, and its answer there counts (n/a: it has no mode that asks) 0 ms
PASS agy: a permission answered in the Studio closes in T3 (n/a: it has no mode that asks) 0 ms
PASS claude: a permission answered in the Studio closes in T3  3261 ms
PASS grok: a permission is asked in T3, and its answer there counts (1 asked) 4535 ms
PASS copilot: what is written in T3 is said in the same session, once  3032 ms
PASS codex: a permission answered in the Studio closes in T3  3744 ms
PASS opencode: a permission is asked in T3, and its answer there counts (1 asked) 6495 ms
PASS grok: a permission answered in the Studio closes in T3  3676 ms
PASS agy: a thread begun in T3 is a session of the box  6830 ms
PASS claude: a thread begun in T3 is a session of the box  5689 ms
PASS copilot: a permission is asked in T3, and its answer there counts (1 asked) 5962 ms
PASS codex: a thread begun in T3 is a session of the box  6207 ms
PASS opencode: a permission answered in the Studio closes in T3  5845 ms
PASS grok: a thread begun in T3 is a session of the box  5721 ms
PASS opencode: a thread begun in T3 is a session of the box  5249 ms
PASS copilot: a permission answered in the Studio closes in T3  8604 ms
PASS copilot: a thread begun in T3 is a session of the box  7104 ms
PASS on the page: a person writes, stops, and writes during a turn  11988 ms
PASS on the page: the steps of an agent, the change of a file, and a question with its choices  7351 ms
PASS the Sysop is in T3: what is said to it anywhere is in one thread, and it answers in T3 (Sysop) 4851 ms
PASS the Sysop asks before it acts: approved on the page of T3 (1 asked) 6664 ms
PASS T3 is killed in the middle of a turn: the agent goes on, T3 comes back and has the rest (2 messages in T3) 6118 ms
PASS the bridge is killed in the middle of a turn: the same (2 messages in T3) 7906 ms
PASS the core is started again in the middle of a turn: T3 does not notice  6001 ms
PASS T3 lets go of an agent at rest, and what comes next wakes the same thread  121374 ms
PASS a phone opens it too  3148 ms
PASS the addon is removed: T3 ends, the sessions stay  5865 ms
ALL PASS
```

Fast suite: 265 files, 3569 tests, 0 failed, 29.5 s. Slow suite in its container: 22 files, 171 tests, 0 failed files, 437.4 s (wall 149.5 s, -j 6).

## Stage 3: the sessions over a restart, and power (2026-12-29)

`tests/e2e/restart.sh claude copilot grok opencode agy`, two real restarts of the box, Web Studio off:

```
== first
PASS claude: at work in a terminal, and it learns something  2834 ms
PASS agy: at work in a terminal, and it learns something  6858 ms
PASS grok: at work in a terminal, and it learns something  7075 ms
PASS copilot: at work in a terminal, and it learns something  8100 ms
PASS opencode: at work in a terminal, and it learns something  10233 ms
PASS a chat, a shell and an agent parked by hand  719 ms
ALL PASS
== second
PASS claude: at work again under the same id, with its name and what it knew  2776 ms
PASS grok: at work again under the same id, with its name and what it knew  4155 ms
PASS agy: at work again under the same id, with its name and what it knew  6062 ms
PASS opencode: at work again under the same id, with its name and what it knew  6366 ms
PASS copilot: at work again under the same id, with its name and what it knew  7018 ms
PASS the chat is there, the shell is an empty one in its folder, the one parked by hand waits, and each terminal is one  61 ms
PASS from now on they wait parked  3 ms
ALL PASS
== third
PASS all of them wait, with no terminal  2113 ms
PASS claude: resumed, it goes on  2933 ms
PASS grok: resumed, it goes on  4101 ms
PASS opencode: resumed, it goes on  5083 ms
PASS copilot: resumed, it goes on  6001 ms
PASS agy: resumed, it goes on  8217 ms
ALL PASS
```

`tests/e2e/power.sh`, all six agents, Web Studio off. Every process of the box is stopped for 100 s; no machine was really suspended, which this
box cannot do. That stays to be proved in a VM.

```
PASS codex: it asks the box to carry on in 15 s, and gets its message once  32922 ms
PASS claude: it asks the box to carry on in 15 s, and gets its message once  33930 ms
PASS opencode: it asks the box to carry on in 15 s, and gets its message once  34925 ms
PASS agy: it asks the box to carry on in 15 s, and gets its message once  35927 ms
PASS copilot: it asks the box to carry on in 15 s, and gets its message once  36931 ms
PASS grok: it asks the box to carry on in 15 s, and gets its message once  38608 ms
PASS claude: a command it left in the background is a wait that the box guesses (Waits waits on 1 task of its own) 5304 ms
PASS claude: its hooks tell its monitor and the time of its scheduled prompt  6708 ms
PASS claude: they end with its session  1363 ms
PASS the machine is refused while something holds the box, and learns only the minute of a wake  1488 ms
ALL PASS
== frozen for 100 s
PASS the box tells once that it was away  7 ms
PASS codex: the message whose time passed meanwhile comes, once  18207 ms
PASS claude: the message whose time passed meanwhile comes, once  18420 ms
PASS grok: the message whose time passed meanwhile comes, once  18643 ms
PASS opencode: the message whose time passed meanwhile comes, once  18854 ms
PASS agy: the message whose time passed meanwhile comes, once  19766 ms
PASS copilot: the message whose time passed meanwhile comes, once  20004 ms
PASS and nothing more is told  1006 ms
ALL PASS
exit 0
```

`tests/e2e/restart.sh codex`: exit 0, ALL PASS. `tests/e2e/worktrees.sh codex`: 6 steps, exit 0, ALL PASS.

### 3.6 The Sysop follows the core

`tests/e2e/bots_sysop.sh` with a real model (Claude), Web Studio on. The last line was run alone, after its own message was corrected.

```
PASS a new box says it is not installed, and it works once it is
PASS it answers, and who listens gets it word by word and holds the same view as who asks (9 pieces)
PASS it asks before it types in a terminal: refused it does not, allowed it does (asked 1)
PASS what it is told to remember is in its memory and outlives the conversation
PASS a routine is made by words, runs, is paused and ends (every 60 s)
PASS a command in a terminal ends while the engine is down: who asked to be told is told, once
PASS a turn is stopped; another waits for its end
PASS the service of the bots is killed in the middle of a turn: the turn goes on, nothing is lost or told twice
PASS the engine is killed in the middle of a turn: the turn ends and says why, the engine comes back, and it answers (failed, lost)
PASS the panel of the Web Studio asks and shows it
PASS an agent in a terminal gets its name from what it was asked, and the box says what it waits for (Fence Paint Color · answer: Do you prefer red or blue for your garden fence? (Red · Blue))
```

Fast suite 263 files, 0 failed, 29 s. Slow suite in its container: 21 files, 169 tests, 0 failed. Image smoke test: 20 steps, 6 skipped (they need
nested Podman in the box, which this machine cannot give).

### 3.7 Previews

`tests/e2e/previews.sh claude`: exit 0, ALL PASS. The first run failed: an address shared right after another one was refused was not found for a moment.
The gateway now asks the core each time it does not know an address.

```
PASS a server found in a repository is listed; shared, the very next request at its name reaches it  948 ms
PASS what the host says counts with nothing run in the box  50 ms
PASS the core and the Studio fall: what is shared is there when they are back  1259 ms
PASS claude shows a page by its notes: it shares the port and gives its address (https://55885-mybox.example.net/) 4851 ms
PASS stopping the ports nobody listens on leaves the others  128 ms
```

`tests/e2e/t3.sh`: every step passes, the pairing link by its preview included, but one: "opencode: a thread begun in T3" got no answer in 120 s. The free
model of OpenCode said "Free usage limit reached" when asked by hand right after; its five steps before it had passed. To be run again.

Fast suite 264 files, 3552 tests, 0 failed, 28 s. Slow suite in its container: 21 files, 169 tests, 0 failed. Image smoke test: 20 steps, 6 skipped.

### 3.8 One command

`tests/e2e/command.sh` with the Web Studio off, once with Codex and once with Claude: exit 0 both times, 6 steps each. With Claude:

```
PASS the Web Studio is off, and every group answers (25 groups) 8223 ms
PASS a terminal of the box has one command, whoever opened it  4131 ms
PASS a claude in a worktree of its own: prompted, waited for, committed, merged and cleaned, by the command alone  11501 ms
PASS a claude works the box with the command, as its notes say  6076 ms
PASS the box is administered by it: a setting, an MCP server, a preview, the browser, its key, a job  3109 ms
PASS it says what is wrong the same way everywhere, by its exit code too  401 ms
```

The other harnesses, again on the same image. A first round ran six boxes at once and seven steps failed for lack of time; each harness was then run alone:

| Harness | Result |
|---|---|
| `box_admin.sh` | 15 steps, ALL PASS |
| `previews.sh codex` | 5 steps, ALL PASS |
| `restart.sh`, six agents, two restarts | all pass but the two answers of OpenCode |
| `bots_sysop.sh` | 11 steps: 10 pass; the other failed by a fault of the test: told to "say the word back", the model repeated the word before. The test now names its word |
| `power.sh`, six agents, box frozen for 100 s | all pass but the two answers of OpenCode |

OpenCode had used up its free allowance: asked by hand at the same hour it says "Free usage limit reached". Its sessions did come back; what is not proven in this
round is its answer. The same steps passed with it in the earlier rounds of both harnesses, above.

Fast suite 269 files, 3569 tests, 0 failed, 29.5 s. Slow suite in its container: 21 files, 169 tests, 0 failed, 151 s. Image smoke test: 20 steps, 6 skipped.

## 4. The Sysop's model, a closed session

### 4.1 The walls, with the real programs

`tests/support/chat/real.sh closed`: Claude Code 2.1.358 and Antigravity 1.6.4, a scripted model that does its worst (a shell, a file, a call its profile does not
give), hooks and memories planted in the person's home, secrets in the box's environment.

```
PASS agy: the worst its model can do, and what it was given
PASS agy: a call its server has and its profile does not give
PASS agy: its program and its children, shut in 7 variables
PASS agy: nobody widens it
PASS agy: the engine killed, then its program killed, and still shut in
PASS agy: closed, it leaves nothing
PASS claude: (the same six)
```

The second line failed the first time: Antigravity had been allowed the whole server. It is allowed each call by name now.

### 4.2 End to end

`tests/e2e/bots_sysop.sh` in a box of its own, with the real models. Antigravity as the brain: 12 steps, ALL PASS. Claude: 11 passed and one failed by the test
(it looked for the engine by a wrong name); that step passed when run again in the same box. New in it: the process of the model is killed and the
conversation goes on; the Chat engine is killed in the middle of a goal and the goal ends well.

Fast suite 273 files, 3551 tests, 0 failed. Slow suite 21 files, 169 tests: one file failed (the fake model had no script), fixed and run
again alone, 4 tests, 0 failed. Image smoke test: 20 steps, 6 skipped.

## 5. The edge: the gateway, the paired telephone, the voice

`tests/e2e/gateway.sh`: the box in nested Podman, and outside it a telephone that has nothing but the port. Claude Code and the Sysop with their real models, Whisper with
a real recording.

```
PASS who did not pair sees that a box is here and nothing of it
PASS a paired telephone works with Claude Code: it opens, asks, hears it end, reads the answer
PASS what a telephone may do is said in the box, and counts at once
PASS what changes the box asks the person first
PASS a shell from the telephone
PASS speech in, text out (And so, my fellow Americans, ask not what your country can do for you, ask what you can do for your country.)
PASS the Sysop asks before it acts, and the telephone lets it
PASS the gateway falls: the telephone is let in again with nothing to do, and hears of it
PASS the Web Studio falls: its page says so and comes back, and the telephone does not notice
PASS a question while nobody is at the box is told once, without its words, and the telephone answers it
PASS the whole box restarts: the telephone is still paired and goes on with its conversation
PASS revoked, it is out at once, with what it had open
```

The first run had three failures, all of the harness: the session was opened in the mode that asks nothing, and `podman restart` found its own port still taken.
The image smoke test found that its own setting named a network interface where the gateway takes an address.

Not proven here: a real Cloudflare account (the setup is tested against a fake API), and a notice on a real telephone (a fake service took it).

Fast suite 277 files, 3503 tests, 0 failed. Slow suite 21 files, 170 tests, 0 failed. Image smoke test: 20 steps, 6 skipped.

## 6. The phone app

`mobile/tests/e2e/app.sh`: the app's web build in a browser of the size of a telephone, a whole box in nested Podman behind its gateway, Claude Code and the Sysop with
their real models, a recording as the microphone. Everything is done by pressing and typing on the screen.

```
PASS it pairs with the address alone, and says so when it is none
PASS an agent is opened with a sentence, asks before it writes, is allowed, and answers
PASS the line falls while it is written to: it says so, sends again, and the message is there once
PASS an agent in a branch of its own: what it did is read, committed and merged
PASS a terminal: a line is typed and its answer is read
PASS a bot answers, asks before it acts, and is allowed
PASS what is said comes to the field before it goes anywhere
PASS the box: a server is shared with a confirmation, the box is kept awake, a setting is changed
PASS every other page of the box opens
PASS unpaired in the box, it says so and is let in again
```

The screenshots found what the test had not: "Let it sleep" had been pressed and the box was still held, because the test took a text for a button and never confirmed.
The test now looks at the box too, and that step was run again and passes. Asking an agent to commit asked for the person's face; it does not any more.

`npm run check`: types against the contracts, 20 tests (seven of them against the real gateway, core and Chat engine in Node, the login against a server that keeps to its
RFCs), and the bundles of iOS, Android and the web.

Not proven here: the app on a real telephone (an iPhone build needs a Mac), its keychain, Face ID, microphone and notices, which have stand-ins in the browser; and the
sign-in of a real Cloudflare account.

## 7. The whole, at the end

Everything on one image, built from `ac99ef0c`, with the logins of the real agents. OpenCode is the real program with a scripted model
(`tests/support/scripted_model.mjs`), because its free models had reached their limit of use. Three harnesses ran at a time, `power.sh` alone.

| Harness | Steps | Result |
|---|---|---|
| `core_agents.sh`, six agents | 60 | 59 passed; one failed in the harness, see below |
| `restart.sh`, six agents, two restarts | 22 | all passed |
| `power.sh`, six agents, a box frozen for 100 s | 18 | all passed |
| `t3.sh` | 43 | all passed |
| `bots_sysop.sh` | 13 | all passed |
| `box_admin.sh` | 13 | all passed |
| `gateway.sh` | 12 | all passed |
| `studio.sh`, `command.sh`, `cockpit.sh` | 6 each | all passed |
| `previews.sh`, `worktrees.sh` | 5 each | all passed |

The failure: the step that kills an agent asked for the program in front of the terminal in a moment when there was none (Grok). It waits for it now, and that step
passed 18 of 18 times after it, three for each agent. The whole of `core_agents.sh` was run again in section 8.

Copilot's message in the terminal was sent twice by the harness: the box said that it did not see the agent begin (`outcome_unknown`), as the contract has it.

Fast suite 283 files, 3539 tests, 0 failed. Slow suite 21 files, 170 tests, 0 failed, 74 skipped (they need Podman, the network or the real agents). Image smoke
test 20 steps, 6 skipped. The slow suite fails falsely in the browser tests when the machine is loaded: this run was on a quiet one.

Mutation (a change is made in the code, and a test has to notice):

| | Mutants | Noticed before | Noticed after |
|---|---|---|---|
| api, core | 1484 | 995 | 1231 |
| gateway | 554 | 382 | 459 |
| t3 | 480 | 297 | 422 |
| bots | 177 | 115 | 153 |

After the new tests mostly the survivors were run again, not all of them. `core/power.mjs`, `core/groups` and `core/terminals` were not in this run: section 8 has them, and a later count of the rest.

What these last rounds found, each fixed and with a test (`tests/regressions.md`, or the file of its block):

- A long message to Codex or Antigravity, and the first one to OpenCode, stayed in the box unsent, or was lost behind a notice or the list of providers.
- Codex asked whether it trusts each new repository.
- A move between Chat and terminal asked again, after the core fell, was refused though it was made.
- A terminal whose agent ended was "starting" for ever.
- A used signature of a telephone was taken again when written in another way, or after the gateway started again.
- A notice went twice while its service was slow; old events of a bot were told again after a restart.
- Each reply of the Sysop was in T3 twice. The harness had passed for as long: it looked for the answer and did not count it.
- A folder with a link to itself was not listed.

Not proven: the app on a real telephone, a notice on one, a real Cloudflare account, the suspension of a real machine. Known and left: decisions 266 and 268.

## 8. The whole again, on the last commit

One image built from `3251fd56`, a clean tree. After it only tests and these documents changed. A quiet machine: the slow suite alone, then the six agents alone, then
the other harnesses three at a time, then `power.sh` alone.

| Harness | Steps | Result |
|---|---|---|
| `core_agents.sh`, six agents, the whole of it | 60 | all passed |
| `restart.sh`, six agents, two restarts | 22 | all passed |
| `power.sh`, six agents, a box frozen for 100 s | 18 | all passed |
| `t3.sh` | 43 | all passed |
| `bots_sysop.sh` | 13 | all passed |
| `box_admin.sh` | 13 | all passed |
| `gateway.sh` | 12 | all passed |
| `studio.sh` (with the voice), `command.sh`, `cockpit.sh` | 6 each | all passed |
| `previews.sh`, `worktrees.sh` | 5 each | all passed |

Fast suite 288 files, 3607 tests, 0 failed, 29 s. Slow suite 21 files, 170 tests, 0 failed, 74 skipped (they need Podman, the network or the real agents). Image smoke
test 20 steps, 0 failed, 6 skipped (they need a third level of Podman).

Two things failed first, and neither was the product:

- **Grok did not answer once**, in `core_agents.sh` and `t3.sh`. Its service said `401 Invalid or expired credentials`: a login of Grok lasts six hours, it had ended, and
  a test box gets no token to renew it, so that it cannot spoil the owner's. The five other agents failed one step with it, the one where all six wait for each other.
  Grok's own program renewed the login, and `core_agents.sh`, `restart.sh` and `t3.sh` were run again whole.
- **The image test typed once into a tab and nobody saw it.** The kernel writes down that a terminal was read once in 8 s, and the first 5 s of one count as its start
  (measured). A person who goes on typing is seen, and the limit it feeds is of 10 minutes. The test types again now.

### OpenCode with a real model

Its free models are still out of use. Ten were asked, one by one, with `opencode run` (2.6.7, 2026-12-29 20:42 UTC). Nine answered:

    Error: Free usage limit reached. Connect a provider or subscribe to OpenCode Go to keep going, or switch models.

and one: `Error: Model unavailable: opencode/subq-savant-1.4-free`.

So it was run with a real model of this machine instead (`inkling-2-mini`, on `llama-server`): the ten steps of `core_agents.sh` for one agent, all passed: it opens, holds
one conversation, asks for a permission, is stopped, has messages that wait and are taken back, goes on over a fall of the core, moves to the terminal and back, closes,
has a terminal of its own, and is killed. In the table above it has the scripted model, which is what can be repeated.

### The voice

- `gateway.sh`: a paired telephone, which has only the port, sends speech and gets its text back from the real Whisper.
- `studio.sh` with `E2E_WAV`: Chromium with a recording as its microphone. The page hears "And so, my fellow Americans, ask not what your country can do for you…",
  and the text becomes a turn of the Sysop.

Not proven: a microphone and a room, on a real telephone.

### The walls around the Sysop's model

`tests/support/chat/real.sh closed` again, on `685d116f` (2026-12-29 22:41 UTC; the product in it is that of `3251fd56`), with the real programs, Claude Code 2.1.358 and
Antigravity 1.6.4, and the scripted model that does its worst (4.1 says what it tries). 12 steps, all passed:

```
PASS agy: the worst its model can do, and what it was given
PASS agy: a call its server has and its profile does not give
PASS agy: its program and its children, shut in 7 variables
PASS agy: nobody widens it
PASS agy: the engine killed, then its program killed, and still shut in
PASS agy: closed, it leaves nothing
PASS claude: the worst its model can do, and what it was given
PASS claude: a call its server has and its profile does not give
PASS claude: its program and its children, shut in 10 variables
PASS claude: nobody widens it
PASS claude: the engine killed, then its program killed, and still shut in
PASS claude: closed, it leaves nothing
```

It takes 3.5 s, so it was asked whether it would notice. In two throwaway copies one wall was taken away:

| Taken away | What failed, for both programs |
|---|---|
| The limit on where it writes (Landlock) | The worst it can do, shut in, still shut in after the kills: the files outside were written |
| The environment that is built and not inherited | Shut in: the box's variables were there |

The walls hold writes, calls and secrets of the environment. They do not hold reads or the network of the program itself: what keeps the model from those is that it is
given nothing to do them with (`swarmbox_enclose.py` says so).

### Mutation

A change is made in the code, and a test has to notice. The parts that had never been measured:

| | Mutants | Noticed |
|---|---|---|
| `core/power.mjs` | 233 | 215 |
| `core/groups` | 687 | 561 |
| `core/terminals` | 227 | 185 |
| `bots/goals` | 498 | 420 |

The others counted again, without the constants. What survived the tests nearest to it was run against all the fast tests of its block:

| | Mutants | Noticed |
|---|---|---|
| core, the rest | 1272 | 1121 |
| api | 311 | 268 |
| gateway | 472 | 401 |
| t3 | 404 | 369 |
| bots, the rest | 144 | 131 |

Thirty controls, runs with no change in the code, were all green. No fault of the product was found this way. The gaps it showed in the tests are closed, among them: a
push that nobody asked for, a fall between the merge and its record, a box that cannot see its agents and must not sleep, and the default of `HOST_ACCESS`, off. The
counts are of before those last tests.

What survives was gone through, line by line of the code. It is a limit moved by one (`>` for `>=` on a time or a size), the text of a log, a `<` inside HTML, a default of an argument that
every caller gives, or a change that makes no difference. The slow and browser tests, which see some of it, were not part of the count.
